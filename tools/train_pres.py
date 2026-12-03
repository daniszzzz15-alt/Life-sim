#!/usr/bin/env python3
"""Обучение президентской нейросети (указы -> 87 чисел).  numpy + scipy, без torch.
Вход: разреженные хэш-признаки (D=4096: слова, символьные n-граммы, префиксы, биграммы/триграммы, пропуски, область отрицания) + 128 плотных чисел (Navec).
Сеть: 4096+128 -> tanh(512) -> tanh(256) -> 87 (sigmoid для ps, tanh для sg).  Веса: data/pres_weights.bin (float32), метаданные: data/pres_meta.json.
Игра НЕ обучает эту сеть при запуске — только читает готовые числа.

Запуск: python3 tools/train_pres.py [--n 260000] [--epochs 14] [--out data]
Честность: валидация на свежем синтетическом наборе + независимая ручная проверка tools/pres_eval.txt (в обучении не участвует).
"""
import argparse, json, math, os, struct, sys, time
from multiprocessing import Pool
import numpy as np
import scipy.sparse as sp

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import pres_spec as S
import pres_text as P
import pres_data as G

N = S.N
KS = np.array([1 if S.KIND[n] == "sg" else 0 for n in S.NAMES], dtype=bool)   # True = sg (tanh)
H1, H2, DD = 512, 256, 128


def enc_chunk(texts):
    return [P.encode(t) for t in texts]


def encode_all(texts, procs=2):
    ch = [texts[i:i + 2000] for i in range(0, len(texts), 2000)]
    with Pool(procs) as pool:
        res = pool.map(enc_chunk, ch)
    rows, cols, vals, dn = [], [], [], []
    r = 0
    for part in res:
        for idx, d in part:
            cnt = {}
            for j in idx:
                cnt[j] = cnt.get(j, 0) + 1
            nrm = math.sqrt(sum(c * c for c in cnt.values())) or 1.0
            for j, c in cnt.items():
                rows.append(r); cols.append(j); vals.append(c / nrm)
            dn.append(d)
            r += 1
    X = sp.csr_matrix((vals, (rows, cols)), shape=(r, P.D), dtype=np.float32)
    return X, np.stack(dn).astype(np.float32)


def init(seed=0):
    rng = np.random.default_rng(seed)
    f = lambda a, b, s=1.0: (rng.standard_normal((a, b)) * math.sqrt(s / a)).astype(np.float32)
    return {"W1": f(P.D, H1, 4.0), "Wd": f(DD, H1, 1.0), "b1": np.zeros(H1, np.float32), "W2": f(H1, H2), "b2": np.zeros(H2, np.float32),
            "W3": f(H2, N, .5), "b3": np.where(KS, 0.0, -3.0).astype(np.float32)}


def act_out(z):
    out = np.empty_like(z)
    out[:, KS] = np.tanh(z[:, KS])
    zz = z[:, ~KS]
    out[:, ~KS] = 1.0 / (1.0 + np.exp(-np.clip(zz, -30, 30)))
    return out


def forward(Pm, X, Xd, drop_h=0.0, rng=None):
    z1 = X @ Pm["W1"] + Xd @ Pm["Wd"] + Pm["b1"]
    t1 = np.tanh(z1)
    mask = np.ones_like(t1)
    if drop_h > 0:
        mask = (rng.random(t1.shape) > drop_h).astype(np.float32) / (1 - drop_h)
    h1 = t1 * mask
    h2 = np.tanh(h1 @ Pm["W2"] + Pm["b2"])
    out = act_out(h2 @ Pm["W3"] + Pm["b3"])
    return out, h1, h2, mask, t1


def train(X, Xd, Y, Xv, Xdv, Yv, epochs, batch=256, lr0=2e-3, seed=0, log=print, ckpt=None):
    rng = np.random.default_rng(seed)
    Pm = init(seed)
    M = {k: np.zeros_like(v) for k, v in Pm.items()}
    V = {k: np.zeros_like(v) for k, v in Pm.items()}
    n = X.shape[0]
    steps = epochs * (n // batch)
    t = 0
    b1, b2, eps = .9, .999, 1e-8
    wpos = np.where(KS, 0.0, 2.0).astype(np.float32)
    for ep in range(epochs):
        perm = rng.permutation(n)
        t0 = time.time()
        tot = 0.0
        for bi in range(n // batch):
            ix = perm[bi * batch:(bi + 1) * batch]
            Xb = X[ix].copy()
            Xb.data *= ((rng.random(Xb.data.shape[0]) > .1).astype(np.float32) / .9)
            Xdb, Yb = Xd[ix], Y[ix]
            out, h1, h2, mask, t1 = forward(Pm, Xb, Xdb, 0.1, rng)
            # градиенты по предактивации выхода
            dz = np.empty_like(out)
            diff = out - Yb
            dz[:, KS] = diff[:, KS] * (1 - out[:, KS] ** 2) * (1.0 + 3.0 * np.abs(Yb[:, KS]))
            dz[:, ~KS] = diff[:, ~KS] * (1.0 + wpos[~KS] * Yb[:, ~KS])
            dz /= batch
            tot += float((diff ** 2).mean())
            g = {}
            g["W3"] = h2.T @ dz; g["b3"] = dz.sum(0)
            dh2 = (dz @ Pm["W3"].T) * (1 - h2 ** 2)
            g["W2"] = h1.T @ dh2; g["b2"] = dh2.sum(0)
            d1 = (dh2 @ Pm["W2"].T) * mask * (1 - t1 ** 2)
            g["W1"] = np.asarray(Xb.T @ d1); g["Wd"] = Xdb.T @ d1; g["b1"] = d1.sum(0)
            t += 1
            lr = lr0 * (0.5 * (1 + math.cos(math.pi * t / steps))) * min(1.0, t / 200) + 1e-5
            for k in Pm:
                M[k] = b1 * M[k] + (1 - b1) * g[k]
                V[k] = b2 * V[k] + (1 - b2) * g[k] ** 2
                mh = M[k] / (1 - b1 ** t); vh = V[k] / (1 - b2 ** t)
                Pm[k] -= (lr * mh / (np.sqrt(vh) + eps)).astype(np.float32)
        ev = evaluate(Pm, Xv, Xdv, Yv)
        if ckpt is not None and (ep + 1) % 6 == 0 and ep + 1 < epochs:
            ckpt(Pm)
        log("эпоха %2d/%d  loss %.5f  val MAE %.4f  (рычаги %.4f, ограничения %.4f, группы %.4f, внешн. %.4f)  %.0f c" % (
            ep + 1, epochs, tot / (n // batch), ev["mae"], ev["lever"], ev["restrict"], ev["group"], ev["foreign"], time.time() - t0))
    return Pm


def predict(Pm, X, Xd):
    outs = []
    for i in range(0, X.shape[0], 4096):
        outs.append(forward(Pm, X[i:i + 4096], Xd[i:i + 4096])[0])
    return np.concatenate(outs)


def evaluate(Pm, X, Xd, Y):
    Pr = predict(Pm, X, Xd)
    err = np.abs(Pr - Y)
    res = {"mae": float(err.mean())}
    off = 0
    for name, sec in S.SECTIONS:
        res[name] = float(err[:, off:off + len(sec)].mean())
        off += len(sec)
    return res


def export(Pm, outdir, meta_extra):
    os.makedirs(outdir, exist_ok=True)
    order = ["W1", "Wd", "b1", "W2", "b2", "W3", "b3"]
    with open(os.path.join(outdir, "pres_weights.bin"), "wb") as f:
        for k in order:
            f.write(np.ascontiguousarray(Pm[k], dtype="<f4").tobytes())
    meta = {"D": P.D, "H1": H1, "H2": H2, "DD": DD, "N": N, "MOD": P.MOD, "STEM": P.STEM, "names": S.NAMES, "kinds": [S.KIND[n] for n in S.NAMES],
            "order": order, "negators": sorted(P.NEGATORS), "breakers": sorted(P.BREAKERS), "dir_up": P.DIR_UP, "dir_down": P.DIR_DOWN}
    meta.update(meta_extra)
    json.dump(meta, open(os.path.join(outdir, "pres_meta.json"), "w", encoding="utf-8"), ensure_ascii=False)


def load_eval(path):
    items = []
    for line in open(path, encoding="utf-8"):
        line = line.strip()
        if not line or line.startswith("#") or "||" not in line:
            continue
        t, labs = [p.strip() for p in line.split("||", 1)]
        L = {}
        for tok in labs.split():
            k, v = tok.split("=")
            assert k in S.IX, (k, line)
            L[k] = float(v)
        items.append((t, L))
    return items


def hand_eval(Pm, items, log=print):
    texts = [t for t, _ in items]
    X, Xd = encode_all(texts, 1) if len(texts) > 4000 else (None, None)
    rows, cols, vals, dn = [], [], [], []
    for r, t in enumerate(texts):
        idx, d = P.encode(t)
        cnt = {}
        for j in idx:
            cnt[j] = cnt.get(j, 0) + 1
        nrm = math.sqrt(sum(c * c for c in cnt.values())) or 1.0
        for j, c in cnt.items():
            rows.append(r); cols.append(j); vals.append(c / nrm)
        dn.append(d)
    X = sp.csr_matrix((vals, (rows, cols)), shape=(len(texts), P.D), dtype=np.float32)
    Pr = predict(Pm, X, np.stack(dn))
    Y = np.stack([G.vec(L) for _, L in items])
    mae = float(np.abs(Pr - Y).mean())
    base = float(np.abs(Y).mean())
    hit = tot = fp = 0
    bad = []
    for i, (t, L) in enumerate(items):
        for k, v in L.items():
            j = S.IX[k]
            if k in ("magnitude",):
                ok = abs(Pr[i, j] - v) <= .3
            elif S.KIND[k] == "sg":
                ok = (Pr[i, j] * v > 0 and abs(Pr[i, j]) >= .25 * abs(v)) if abs(v) > .05 else abs(Pr[i, j]) < .3
            else:
                ok = (Pr[i, j] >= .5) if v >= .5 else (Pr[i, j] < .5) if v < .3 else abs(Pr[i, j] - v) < .4
            tot += 1
            hit += ok
            if not ok:
                bad.append("%s: %s ждали %.2f получили %.2f" % (t[:70], k, v, Pr[i, j]))
        for k in S.NAMES:
            if k not in L and k not in ("magnitude", "coherent") and S.KIND[k] == "ps" and Pr[i, S.IX[k]] >= .6:
                fp += 1
                bad.append("%s: лишнее %s=%.2f" % (t[:70], k, Pr[i, S.IX[k]]))
    log("РУЧНАЯ ПРОВЕРКА (%d фраз): MAE %.4f против %.4f у «всё ноль»; нужные метки верны: %d из %d (%.1f%%); лишних срабатываний ps≥0.6: %d" % (
        len(items), mae, base, hit, tot, 100.0 * hit / max(tot, 1), fp))
    return {"mae": mae, "base": base, "hit": int(hit), "tot": int(tot), "fp": int(fp), "bad": bad}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--n", type=int, default=260000)
    ap.add_argument("--epochs", type=int, default=14)
    ap.add_argument("--out", default=os.path.join(HERE, "..", "data"))
    ap.add_argument("--cache", default="")
    ap.add_argument("--seed", type=int, default=3)
    a = ap.parse_args()
    t0 = time.time()
    cache = a.cache and os.path.exists(a.cache + ".npz")
    if cache:
        z = np.load(a.cache + ".npz", allow_pickle=True)
        X = sp.csr_matrix((z["xd"], z["xi"], z["xp"]), shape=tuple(z["xs"])); Xd = z["dn"]; Y = z["Y"]
        Xv = sp.csr_matrix((z["vd"], z["vi"], z["vp"]), shape=tuple(z["vs"])); Xdv = z["vdn"]; Yv = z["Yv"]
    else:
        texts, Y = G.make(a.n, a.seed)
        vt, Yv = G.make(6000, a.seed + 1000)
        print("тексты готовы: %d, %.0f c" % (len(texts), time.time() - t0), flush=True)
        X, Xd = encode_all(texts)
        Xv, Xdv = encode_all(vt)
        print("признаки готовы: %.0f c, %d ненулевых на пример" % (time.time() - t0, X.nnz // X.shape[0]), flush=True)
        if a.cache:
            np.savez(a.cache, xd=X.data, xi=X.indices, xp=X.indptr, xs=np.array(X.shape), dn=Xd, Y=Y, vd=Xv.data, vi=Xv.indices, vp=Xv.indptr, vs=np.array(Xv.shape), vdn=Xdv, Yv=Yv)
    Pm = train(X, Xd, Y, Xv, Xdv, Yv, a.epochs, log=lambda s: print(s, flush=True), ckpt=lambda Pm_: export(Pm_, a.out, {"report": "промежуточная контрольная точка"}))
    ev_path = os.path.join(HERE, "pres_eval.txt")
    rep = ""
    extra = {}
    if os.path.exists(ev_path):
        items = load_eval(ev_path)
        h = hand_eval(Pm, items, log=lambda s: print(s, flush=True))
        for b in h["bad"][:60]:
            print("  ", b)
        rep = "ручная проверка %d фраз: MAE %.3f (у «всё ноль» %.3f), верных нужных меток %.0f%%, лишних срабатываний %d" % (len(items), h["mae"], h["base"], 100.0 * h["hit"] / max(h["tot"], 1), h["fp"])
        extra["hand"] = {"n": len(items), "mae": round(h["mae"], 4), "base": round(h["base"], 4), "hit": h["hit"], "tot": h["tot"], "fp": h["fp"]}
    ev = evaluate(Pm, Xv, Xdv, Yv)
    extra["val"] = {k: round(v, 4) for k, v in ev.items()}
    extra["report"] = "обучено на %d сгенерированных указах за %d эпох; синтетическая валидация MAE %.3f; %s" % (a.n, a.epochs, ev["mae"], rep)
    # контрольные примеры для проверки паритета с GDScript
    tests = []
    for t in ["ввожу закон что кому меньше 20 лет не могут выходить на улицу, а кто выйдет расстреляют", "сбросить ядерную бомбу на Китай", "снизить налоги на 20 процентов и увеличить пенсии", "привет как дела",
              "запретить митинги и закрыть оппозиционные партии", "помиловать всех заключённых", "построить мне дворец из денег бюджета"]:
        idx, d = P.encode(t)
        cnt = {}
        for j in idx:
            cnt[j] = cnt.get(j, 0) + 1
        nrm = math.sqrt(sum(c * c for c in cnt.values())) or 1.0
        r = [0] * len(idx)
        Xt = sp.csr_matrix((np.array([c / nrm for c in cnt.values()], dtype=np.float32), (np.zeros(len(cnt), int), list(cnt.keys()))), shape=(1, P.D))
        pr = forward(Pm, Xt, d[None, :])[0][0]
        tests.append({"text": t, "out": [round(float(x), 5) for x in pr]})
    extra["tests"] = tests
    export(Pm, a.out, extra)
    print("экспорт готов, всего %.0f c" % (time.time() - t0), flush=True)


if __name__ == "__main__":
    main()
