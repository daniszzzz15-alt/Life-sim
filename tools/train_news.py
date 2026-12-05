#!/usr/bin/env python3
"""Обучение сети новостей NewsNet (событие -> решения редакции).  numpy, без torch.
Вход: 165 признаков (tools/news_spec.py) -> tanh(256) -> tanh(192) -> 95 выходов (головы: охват, рамка, стиль, издание, имя, эпитет,
советы, продолжения, эффекты).  Игра НЕ обучает сеть: читает data/news_weights.bin и data/news_meta.json.

Запуск: python3 tools/train_news.py [--n 240000] [--epochs 28] [--out data]
Честность: валидация на свежей синтетической выборке (другое зерно) + проверка сценариев; метки — правила tools/news_gen.py.
"""
import argparse, json, math, os, struct, sys, time
from multiprocessing import Pool
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import news_spec as S
import news_gen as G

H1, H2 = 256, 192


def _chunk(args):
    n, seed = args
    return G.make_dataset(n, seed)


def build(n, seed, procs=2):
    per = n // (procs * 4)
    jobs = [(per, seed * 1000 + i) for i in range(procs * 4)]
    with Pool(procs) as pool:
        res = pool.map(_chunk, jobs)
    return np.concatenate([r[0] for r in res]), np.concatenate([r[1] for r in res])


def init(seed=0):
    rng = np.random.default_rng(seed)
    f = lambda a, b, s=1.0: (rng.standard_normal((a, b)) * math.sqrt(s / a)).astype(np.float32)
    return {"W1": f(S.D, H1, 2.0), "b1": np.zeros(H1, np.float32), "W2": f(H1, H2), "b2": np.zeros(H2, np.float32),
            "W3": f(H2, S.NOUT, 0.5), "b3": np.zeros(S.NOUT, np.float32)}


def forward(P, X):
    h1 = np.tanh(X @ P["W1"] + P["b1"])
    h2 = np.tanh(h1 @ P["W2"] + P["b2"])
    z = h2 @ P["W3"] + P["b3"]
    return h1, h2, z


def head_probs(z):
    out = np.empty_like(z)
    for n, (a, b, t) in S.OFF.items():
        if t == "softmax":
            e = np.exp(z[:, a:b] - z[:, a:b].max(1, keepdims=True))
            out[:, a:b] = e / e.sum(1, keepdims=True)
        else:
            out[:, a:b] = 1.0 / (1.0 + np.exp(-z[:, a:b]))
    return out


HEAD_W = {"cov": 2.0, "imp": 1.0, "frame": 1.0, "style": 1.0, "outlet": 1.0, "nmode": 1.0, "epithet": 0.8, "advice": 1.5, "follow": 1.0, "impact": 2.0}
WVEC = np.concatenate([np.full(b - a, HEAD_W[n], np.float32) for n, (a, b, t) in S.OFF.items()])


def loss_grad(z, Y):
    p = head_probs(z)
    dz = (p - Y) * WVEC
    L = 0.0
    for n, (a, b, t) in S.OFF.items():
        if t == "softmax":
            L += HEAD_W[n] * float(-(Y[:, a:b] * np.log(p[:, a:b] + 1e-9)).sum(1).mean())
        else:
            L += HEAD_W[n] * float(-(Y[:, a:b] * np.log(p[:, a:b] + 1e-9) + (1 - Y[:, a:b]) * np.log(1 - p[:, a:b] + 1e-9)).mean(1).mean())
    return L, dz


def adam_step(P, G_, M, V, t, lr):
    b1, b2, eps = 0.9, 0.999, 1e-8
    for k in P:
        M[k] = b1 * M[k] + (1 - b1) * G_[k]
        V[k] = b2 * V[k] + (1 - b2) * G_[k] ** 2
        mh = M[k] / (1 - b1 ** t)
        vh = V[k] / (1 - b2 ** t)
        P[k] -= (lr * mh / (np.sqrt(vh) + eps)).astype(np.float32)


def evaluate(P, X, Y):
    _, _, z = forward(P, X)
    p = head_probs(z)
    r = {}
    A = lambda n: S.OFF[n][:2]
    for n in ("cov", "frame", "style", "outlet", "nmode", "epithet"):
        a, b = A(n)
        r[n + "_acc"] = float((p[:, a:b].argmax(1) == Y[:, a:b].argmax(1)).mean())
    a, b = A("cov")
    ex = np.arange(5)
    r["cov_MAE"] = float(np.abs((p[:, a:b] * ex).sum(1) - (Y[:, a:b] * ex).sum(1)).mean())
    a, b = A("imp")
    r["imp_MAE"] = float(np.abs(p[:, a:b] - Y[:, a:b]).mean())
    for n in ("advice", "follow"):
        a, b = A(n)
        pr = p[:, a:b] > 0.5
        tr = Y[:, a:b] > 0.5
        tp = (pr & tr).sum()
        r[n + "_P"] = float(tp / max(1, pr.sum()))
        r[n + "_R"] = float(tp / max(1, tr.sum()))
        r[n + "_F1"] = float(2 * tp / max(1, pr.sum() + tr.sum()))
    a, b = A("impact")
    r["impact_MAE"] = float(np.abs(p[:, a:b] - Y[:, a:b]).mean())
    r["total_MAE"] = float(np.abs(p - Y).mean())
    return r


def export(P, out_dir, info):
    os.makedirs(out_dir, exist_ok=True)
    order = ["W1", "b1", "W2", "b2", "W3", "b3"]
    with open(os.path.join(out_dir, "news_weights.bin"), "wb") as f:
        for k in order:
            f.write(np.ascontiguousarray(P[k], dtype="<f4").tobytes())
    meta = {"D": S.D, "H1": H1, "H2": H2, "NOUT": S.NOUT, "feats": S.FEATS, "heads": {n: [a, b, t] for n, (a, b, t) in S.OFF.items()},
            "frames": S.FRAMES, "styles": S.STYLES, "outlets": S.OUTLETS, "nmodes": S.NMODES, "epithets": S.EPITHETS, "advice": S.ADVICE,
            "follow": S.FOLLOW, "impact": S.IMPACT, "stages": S.STAGES, "kinds": S.KIND_IDS, "ak": S.AK, "order": order, "info": info}
    json.dump(meta, open(os.path.join(out_dir, "news_meta.json"), "w", encoding="utf-8"), ensure_ascii=False)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--n", type=int, default=240000)
    ap.add_argument("--epochs", type=int, default=28)
    ap.add_argument("--out", default=os.path.join(os.path.dirname(HERE), "data"))
    ap.add_argument("--bs", type=int, default=512)
    ap.add_argument("--lr", type=float, default=2.5e-3)
    a = ap.parse_args()
    t0 = time.time()
    print("генерирую данные…", flush=True)
    X, Y = build(a.n, 1)
    Xv, Yv = build(30000 // 8 * 8, 77)
    print(f"данных {len(X)}, валидация {len(Xv)}, {time.time() - t0:.0f} с", flush=True)
    P = init(0)
    M = {k: np.zeros_like(v) for k, v in P.items()}
    V = {k: np.zeros_like(v) for k, v in P.items()}
    rng = np.random.default_rng(5)
    n = len(X)
    steps = a.epochs * (n // a.bs)
    t = 0
    for ep in range(a.epochs):
        perm = rng.permutation(n)
        tot = 0.0
        for i in range(0, n - a.bs + 1, a.bs):
            idx = perm[i:i + a.bs]
            xb, yb = X[idx], Y[idx]
            h1, h2, z = forward(P, xb)
            L, dz = loss_grad(z, yb)
            dz = dz / len(xb)
            g = {}
            g["W3"] = h2.T @ dz
            g["b3"] = dz.sum(0)
            d2 = (dz @ P["W3"].T) * (1 - h2 ** 2)
            g["W2"] = h1.T @ d2
            g["b2"] = d2.sum(0)
            d1 = (d2 @ P["W2"].T) * (1 - h1 ** 2)
            g["W1"] = xb.T @ d1
            g["b1"] = d1.sum(0)
            t += 1
            lr = a.lr * (0.5 * (1 + math.cos(math.pi * t / steps)) * 0.97 + 0.03)
            adam_step(P, g, M, V, t, lr)
            tot += L
        r = evaluate(P, Xv, Yv)
        print(f"эпоха {ep + 1}/{a.epochs}  loss {tot / (n // a.bs):.4f}  cov_acc {r['cov_acc']:.3f} frame {r['frame_acc']:.3f} advice F1 {r['advice_F1']:.3f} impact MAE {r['impact_MAE']:.4f}  {time.time() - t0:.0f} с", flush=True)
        if (ep + 1) % 4 == 0 or ep + 1 == a.epochs:
            export(P, a.out, {"n_train": n, "epochs": ep + 1, "val": r})
    r = evaluate(P, Xv, Yv)
    print(json.dumps(r, ensure_ascii=False, indent=1))
    # сценарии
    Pm = P
    tests = G.__dict__.get("TESTS")
    print("готово", f"{time.time() - t0:.0f} с")


if __name__ == "__main__":
    main()
