#!/usr/bin/env python3
"""Обучение президентской нейросети (указ + состояние страны -> N чисел).  numpy + scipy, без torch.
Вход: разреженные хэш-признаки (D=4096: слова, символьные n-граммы, префиксы, биграммы/триграммы, пропуски, область отрицания) + 128 плотных чисел (Navec)
+ 32 числа «состояние страны» (инфляция, безработица, долг, война, недовольство, ...).
Сеть: 4096+128+32 -> tanh(512) -> tanh(256) -> N=120 (sigmoid для ps, tanh для sg).  Веса: data/pres_weights.bin (float32), метаданные: data/pres_meta.json.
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
CC = S.C


def enc_chunk(texts):
    """кодирует кусок текстов сразу в разреженную матрицу (иначе списки индексов съедают всю память)"""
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
    X = sp.csr_matrix((np.array(vals, dtype=np.float32), (np.array(rows, dtype=np.int32), np.array(cols, dtype=np.int32))), shape=(len(texts), P.D), dtype=np.float32)
    return X, np.stack(dn).astype(np.float32)


def encode_all(texts, procs=2):
    ch = [texts[i:i + 2000] for i in range(0, len(texts), 2000)]
    with Pool(procs) as pool:
        res = pool.map(enc_chunk, ch)
    X = sp.vstack([r[0] for r in res], format="csr", dtype=np.float32)
    return X, np.concatenate([r[1] for r in res])


def init(seed=0):
    rng = np.random.default_rng(seed)
    f = lambda a, b, s=1.0: (rng.standard_normal((a, b)) * math.sqrt(s / a)).astype(np.float32)
    return {"W1": f(P.D, H1, 4.0), "Wd": f(DD, H1, 1.0), "b1": np.zeros(H1, np.float32), "W2": f(H1, H2), "b2": np.zeros(H2, np.float32),
            "Wc": f(CC, H1, 2.0), "Wc2": f(CC, H2, 1.0), "W3": f(H2, N, .5), "b3": np.where(KS, 0.0, -3.0).astype(np.float32)}


def act_out(z):
    out = np.empty_like(z)
    out[:, KS] = np.tanh(z[:, KS])
    zz = z[:, ~KS]
    out[:, ~KS] = 1.0 / (1.0 + np.exp(-np.clip(zz, -30, 30)))
    return out


def forward(Pm, X, Xd, Cx, drop_h=0.0, rng=None):
    z1 = X @ Pm["W1"] + Xd @ Pm["Wd"] + Cx @ Pm["Wc"] + Pm["b1"]
    t1 = np.tanh(z1)
    mask = np.ones_like(t1)
    if drop_h > 0:
        mask = (rng.random(t1.shape) > drop_h).astype(np.float32) / (1 - drop_h)
    h1 = t1 * mask
    h2 = np.tanh(h1 @ Pm["W2"] + Cx @ Pm["Wc2"] + Pm["b2"])
    out = act_out(h2 @ Pm["W3"] + Pm["b3"])
    return out, h1, h2, mask, t1


def load_bin(path):
    """читает веса, записанные export() (для дообучения с прежних весов)"""
    shapes = [("W1", (P.D, H1)), ("Wd", (DD, H1)), ("Wc", (CC, H1)), ("b1", (H1,)), ("W2", (H1, H2)), ("Wc2", (CC, H2)), ("b2", (H2,)), ("W3", (H2, N)), ("b3", (N,))]
    flat = np.fromfile(path, dtype=np.float32)
    out, o = {}, 0
    for k, sh in shapes:
        n_ = int(np.prod(sh))
        out[k] = flat[o:o + n_].reshape(sh).copy()
        o += n_
    assert o == flat.size, (o, flat.size)
    return out


def train(X, Xd, Cx, Y, Xv, Xdv, Cv, Yv, epochs, batch=256, lr0=2e-3, seed=0, log=print, ckpt=None, init_p=None):
    rng = np.random.default_rng(seed)
    Pm = init_p if init_p is not None else init(seed)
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
            Xdb, Yb, Cb = Xd[ix], Y[ix], Cx[ix]
            out, h1, h2, mask, t1 = forward(Pm, Xb, Xdb, Cb, 0.1, rng)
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
            g["W2"] = h1.T @ dh2; g["b2"] = dh2.sum(0); g["Wc2"] = Cb.T @ dh2
            d1 = (dh2 @ Pm["W2"].T) * mask * (1 - t1 ** 2)
            g["W1"] = np.asarray(Xb.T @ d1); g["Wd"] = Xdb.T @ d1; g["Wc"] = Cb.T @ d1; g["b1"] = d1.sum(0)
            t += 1
            lr = lr0 * (0.5 * (1 + math.cos(math.pi * t / steps))) * min(1.0, t / 200) + 1e-5
            for k in Pm:
                M[k] = b1 * M[k] + (1 - b1) * g[k]
                V[k] = b2 * V[k] + (1 - b2) * g[k] ** 2
                mh = M[k] / (1 - b1 ** t); vh = V[k] / (1 - b2 ** t)
                Pm[k] -= (lr * mh / (np.sqrt(vh) + eps)).astype(np.float32)
        ev = evaluate(Pm, Xv, Xdv, Cv, Yv)
        if ckpt is not None and (ep + 1) % 6 == 0 and ep + 1 < epochs:
            ckpt(Pm)
        log("эпоха %2d/%d  loss %.5f  val MAE %.4f  (рычаги %.4f, ограничения %.4f, группы %.4f, внешн. %.4f)  %.0f c" % (
            ep + 1, epochs, tot / (n // batch), ev["mae"], ev["lever"], ev["restrict"], ev["group"], ev["foreign"], time.time() - t0))
    return Pm


def predict(Pm, X, Xd, Cx):
    outs = []
    for i in range(0, X.shape[0], 4096):
        outs.append(forward(Pm, X[i:i + 4096], Xd[i:i + 4096], Cx[i:i + 4096])[0])
    return np.concatenate(outs)


def evaluate(Pm, X, Xd, Cx, Y):
    Pr = predict(Pm, X, Xd, Cx)
    err = np.abs(Pr - Y)
    res = {"mae": float(err.mean())}
    off = 0
    for name, sec in S.SECTIONS:
        res[name] = float(err[:, off:off + len(sec)].mean())
        off += len(sec)
    return res


def export(Pm, outdir, meta_extra):
    os.makedirs(outdir, exist_ok=True)
    order = ["W1", "Wd", "Wc", "b1", "W2", "Wc2", "b2", "W3", "b3"]
    with open(os.path.join(outdir, "pres_weights.bin"), "wb") as f:
        for k in order:
            f.write(np.ascontiguousarray(Pm[k], dtype="<f4").tobytes())
    meta = {"D": P.D, "H1": H1, "H2": H2, "DD": DD, "N": N, "C": CC, "ctx_names": S.CTX, "MOD": P.MOD, "STEM": P.STEM, "names": S.NAMES, "kinds": [S.KIND[n] for n in S.NAMES],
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


def mid_ctx():
    import random
    rnd = random.Random(7)
    return np.mean([G.ctx_vec(G.sample_ctx(rnd)) for _ in range(300)], axis=0).astype(np.float32)


def enc_texts(texts):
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
    return X, np.stack(dn).astype(np.float32)


def hand_eval(Pm, items, log=print):
    texts = [t for t, _ in items]
    X, Xd = enc_texts(texts)
    Cm = np.tile(mid_ctx(), (len(texts), 1))
    Pr = predict(Pm, X, Xd, Cm)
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


def ctx_eval(Pm, log=print):
    import pres_eval_ctx as E
    texts = [t for t, _, _ in E.CASES]
    X, Xd = enc_texts(texts)
    Cx = np.stack([G.ctx_vec(c) for _, c, _ in E.CASES])
    Pr = predict(Pm, X, Xd, Cx)
    ok = tot = 0
    for i, (t, c, want) in enumerate(E.CASES):
        res = []
        for k, sgn in want.items():
            v = float(Pr[i, S.IX[k]])
            good = v * sgn > .12
            ok += good
            tot += 1
            res.append("%s=%+.2f%s" % (k, v, "" if good else " ✗"))
        log("  [%s] %s -> %s" % ("; ".join("%s=%.2f" % (kk, c[kk]) for kk in ("recession", "infl", "debt", "crime", "pandemic", "war", "corruption", "unrest", "le", "tfr") if (c[kk] > .5 and kk != "le" and kk != "tfr") or (kk in ("le", "tfr") and c[kk] < .2)) or "спокойно", t, " ".join(res)))
    log("ПРОВЕРКА «СОВЕТНИКОВ» по состоянию страны: %d из %d верных знаков" % (ok, tot))
    return ok, tot


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--n", type=int, default=260000)
    ap.add_argument("--epochs", type=int, default=14)
    ap.add_argument("--out", default=os.path.join(HERE, "..", "data"))
    ap.add_argument("--cache", default="")
    ap.add_argument("--seed", type=int, default=3)
    ap.add_argument("--init", default="", help="дообучить с готовых весов (pres_weights.bin)")
    ap.add_argument("--lr", type=float, default=2e-3)
    a = ap.parse_args()
    t0 = time.time()
    cache = a.cache and os.path.exists(a.cache + ".npz")
    if cache:
        z = np.load(a.cache + ".npz", allow_pickle=True)
        X = sp.csr_matrix((z["xd"], z["xi"], z["xp"]), shape=tuple(z["xs"])); Xd = z["dn"]; Y = z["Y"]
        Xv = sp.csr_matrix((z["vd"], z["vi"], z["vp"]), shape=tuple(z["vs"])); Xdv = z["vdn"]; Yv = z["Yv"]
        Cx = z["Cx"]; Cv = z["Cv"]
    else:
        texts, Y, Cx = G.make(a.n, a.seed)
        vt, Yv, Cv = G.make(6000, a.seed + 1000)
        print("тексты готовы: %d, %.0f c" % (len(texts), time.time() - t0), flush=True)
        X, Xd = encode_all(texts)
        Xv, Xdv = encode_all(vt)
        print("признаки готовы: %.0f c, %d ненулевых на пример" % (time.time() - t0, X.nnz // X.shape[0]), flush=True)
        if a.cache:
            np.savez(a.cache, xd=X.data, xi=X.indices, xp=X.indptr, xs=np.array(X.shape), dn=Xd, Y=Y, vd=Xv.data, vi=Xv.indices, vp=Xv.indptr, vs=np.array(Xv.shape), vdn=Xdv, Yv=Yv, Cx=Cx, Cv=Cv)
    Pm = train(X, Xd, Cx, Y, Xv, Xdv, Cv, Yv, a.epochs, lr0=a.lr, init_p=(load_bin(a.init) if a.init else None), seed=(a.seed + 5 if a.init else 0), log=lambda s: print(s, flush=True), ckpt=lambda Pm_: export(Pm_, a.out, {"report": "промежуточная контрольная точка"}))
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
    cok, ctot = ctx_eval(Pm, log=lambda s_: print(s_, flush=True))
    extra["ctx_eval"] = {"ok": int(cok), "tot": int(ctot)}
    extra["ctx_mid"] = [round(float(x), 5) for x in mid_ctx()]
    ev = evaluate(Pm, Xv, Xdv, Cv, Yv)
    extra["val"] = {k: round(v, 4) for k, v in ev.items()}
    extra["report"] = "обучено на %d сгенерированных указах за %d эпох; синтетическая валидация MAE %.3f; %s" % (a.n, a.epochs, ev["mae"], rep)
    # контрольные примеры для проверки паритета с GDScript
    tests = []
    import pres_eval_ctx as E
    mc = mid_ctx()
    cases = [(t, mc) for t in ["ввожу закон что кому меньше 20 лет не могут выходить на улицу, а кто выйдет расстреляют", "сбросить ядерную бомбу на Китай", "снизить налоги на 20 процентов и увеличить пенсии", "привет как дела",
                               "запретить митинги и закрыть оппозиционные партии", "помиловать всех заключённых", "построить мне дворец из денег бюджета", "повысить ключевую ставку и запретить вывоз денег"]]
    cases += [(E.CASES[0][0], G.ctx_vec(E.CASES[0][1])), (E.CASES[1][0], G.ctx_vec(E.CASES[1][1])), (E.CASES[3][0], G.ctx_vec(E.CASES[3][1]))]
    for t, cv in cases:
        Xt, Xdt = enc_texts([t])
        pr = forward(Pm, Xt, Xdt, np.asarray(cv, dtype=np.float32)[None, :])[0][0]
        tests.append({"text": t, "ctx": [round(float(x), 5) for x in cv], "out": [round(float(x), 5) for x in pr]})
    extra["tests"] = tests
    export(Pm, a.out, extra)
    print("экспорт готов, всего %.0f c" % (time.time() - t0), flush=True)


if __name__ == "__main__":
    main()
