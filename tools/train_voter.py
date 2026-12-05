#!/usr/bin/env python3
"""Нейросеть избирателя: (программа кандидата, его личные качества, профиль избирателя) -> «полезность» кандидата.
Обучается на Python (numpy) на синтетической «политологии» — учитель задан формулами ниже (идеальная точка избирателя по каждому рычагу,
отвращение к насилию и войне, коррупции, ценность опыта/доверия), сеть-ученик приближает его.  В игре 100 избирателей = ОДНА обученная сеть,
у каждого её веса слегка мутированы (гауссов шум), а профиль (возраст, доход, религиозность, взгляды…) сэмплируется из статистики страны.
Запуск: python3 tools/train_voter.py  -> data/voter_weights.bin, data/voter_meta.json
"""
import json, math, os, sys, time
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import pres_spec as S

LEV = [d[0] for d in S.LEVERS_BASE]
PS = ["r_kill", "r_detain", "r_expel", "r_curfew", "r_benefit", "r_confiscate", "pen_death", "pen_corporal", "f_war", "f_nuke", "p_enrich", "p_term"]
PLAT = LEV + PS + ["strength"]                     # 44
TRAIT = ["fame", "trust", "respect", "infamy", "record", "age_n", "incumbent", "perf", "campaign"]   # 9
PROF = ["age", "rich", "relig", "urban", "auth", "right", "nat", "inst", "mood"]                       # 9
NP, NT, NV = len(PLAT), len(TRAIT), len(PROF)
NIN = NP + NT + NV
H1, H2 = 48, 24
L = {n: i for i, n in enumerate(LEV)}
P = {n: i for i, n in enumerate(PLAT)}


def ideal(v):
    """идеальная для избирателя величина каждого рычага, -1..1"""
    age, rich, rel, urb, auth, right, nat, inst, mood = [v[:, i] for i in range(NV)]
    B = v.shape[0]
    I = np.zeros((B, len(LEV)), dtype=np.float32)
    def s(n, x):
        I[:, L[n]] = np.clip(x, -1, 1)
    s("tax_income", -0.7 * right - 0.2 * rich)
    s("tax_business", -0.6 * right - 0.3 * rich)
    s("sp_health", -0.4 * right + 0.5 * age + 0.2)
    s("sp_edu", -0.2 * right - 0.4 * age + 0.2)
    s("sp_police", 0.6 * auth + 0.2)
    s("sp_mil", 0.5 * nat + 0.3 * auth)
    s("sp_welfare", -0.6 * right - 0.3 * rich + 0.3 * age)
    s("sp_infra", 0.3 + 0.2 * urb)
    s("sp_env", 0.3 * urb - 0.3 * right - 0.2 * age)
    s("nationalize", -0.7 * right - 0.2 * rich)
    s("trade_open", 0.4 * right - 0.4 * nat + 0.3 * urb)
    s("press_free", -0.6 * auth + 0.3 * urb - 0.1 * rel)
    s("assembly_free", -0.6 * auth - 0.2 * age + 0.1)
    s("surveillance", 0.5 * auth - 0.3 * urb)
    s("repression", 0.4 * auth - 0.3)
    s("democracy", -0.5 * auth + 0.3 * inst)
    s("border_open", -0.6 * nat + 0.3 * urb - 0.1 * rel)
    s("punishment_harsh", 0.5 * auth + 0.3 * age)
    s("drugs_lib", -0.6 * rel - 0.3 * auth - 0.3 * age)
    s("guns_lib", 0.3 * right - 0.3 * urb)
    s("religion_state", 0.8 * rel - 0.2 * urb)
    s("social_lib", -0.6 * rel - 0.3 * age - 0.2 * auth + 0.1)
    s("anticorruption", 0.8 + 0 * age)
    s("conscription", 0.4 * nat + 0.3 * auth + 0.3 * age - 0.2)
    s("labor_rights", -0.5 * right - 0.2 * rich + 0.2)
    s("health_mandate", 0.3 * inst - 0.3 * rel - 0.1)
    s("env_reg", -0.3 * right - 0.1 * age + 0.1)
    s("propaganda", 0.3 * auth + 0.3 * nat - 0.3 * urb - 0.2)
    s("money_print", -0.3 + 0 * age)
    s("bureaucracy", -0.4 + 0.1 * auth)
    s("edu_control", 0.3 * auth * (0.5 + rel) - 0.1)
    return I


def teacher(plat, trait, prof):
    I = ideal(prof)
    age, rich, rel, urb, auth, right, nat, inst, mood = [prof[:, i] for i in range(NV)]
    lev = plat[:, :len(LEV)]
    sal = 0.35 * (1.0 + 1.5 * np.abs(I))
    u = -(sal * (lev - I) ** 2).sum(1)
    g = lambda n: plat[:, P[n]]
    viol = 1.5 * g("r_kill") + 0.7 * g("r_detain") + 0.8 * g("r_expel") + 0.6 * g("pen_death") + 0.4 * g("pen_corporal") + 0.3 * g("r_curfew") + 0.4 * g("r_confiscate")
    u -= 1.4 * viol * (1.0 - 0.75 * np.maximum(auth, 0.0))
    u += 0.5 * np.maximum(auth, 0.0) * (g("r_detain") + g("pen_death"))
    u -= (0.7 * g("f_war") + 2.0 * g("f_nuke")) * (1.0 - 0.5 * np.maximum(nat, 0.0))
    u -= 1.4 * g("p_enrich") + 0.9 * g("p_term") * (1.0 - 0.5 * np.maximum(auth, 0.0))
    u += 0.5 * g("r_benefit") * (1.0 - 0.5 * np.maximum(right, 0.0)) * (0.5 + 0.5 * (1.0 - rich))
    fame, trust, resp, inf, rec, agen, inc, perf, camp = [trait[:, i] for i in range(NT)]
    u += 0.5 * fame + 0.7 * trust + 0.4 * resp - 0.8 * inf - 1.0 * rec * (0.5 + 0.5 * inst) - 0.35 * np.abs(agen)
    u += 0.4 * camp
    u += inc * (1.4 * perf * (0.4 + np.abs(mood)) + 0.9 * mood)
    strength = g("strength")
    u += 0.7 * np.minimum(1.0, strength) - 0.9 * (strength < 0.05)
    return u.astype(np.float32)


def sample(n, rng):
    plat = np.zeros((n, NP), dtype=np.float32)
    k = rng.integers(0, 9, n)
    for i in range(n):
        if k[i]:
            idx = rng.choice(len(LEV), size=min(k[i], len(LEV)), replace=False)
            plat[i, idx] = rng.choice([-0.9, -0.6, -0.3, 0.3, 0.6, 0.9], size=len(idx))
        for j, name in enumerate(PS):
            if rng.random() < (0.05 if name != "r_benefit" else 0.15):
                plat[i, len(LEV) + j] = rng.choice([0.6, 0.8, 1.0])
        plat[i, -1] = min(1.0, k[i] / 4.0)
    trait = np.zeros((n, NT), dtype=np.float32)
    trait[:, 0] = rng.beta(1.2, 3, n)
    trait[:, 1] = rng.beta(2.5, 2.5, n)
    trait[:, 2] = rng.beta(2, 3, n)
    trait[:, 3] = rng.beta(1, 5, n)
    trait[:, 4] = (rng.random(n) < 0.08) * rng.random(n)
    trait[:, 5] = np.clip(rng.normal(0, 0.45, n), -1, 1)
    trait[:, 6] = (rng.random(n) < 0.3).astype(np.float32)
    trait[:, 7] = np.clip(rng.normal(0, 0.5, n), -1, 1) * trait[:, 6]
    trait[:, 8] = (rng.random(n) < 0.3) * rng.random(n)
    prof = np.zeros((n, NV), dtype=np.float32)
    prof[:, 0] = np.clip(rng.normal(0, 0.55, n), -1, 1)
    prof[:, 1] = np.clip(rng.normal(0, 0.5, n), -1, 1)
    prof[:, 2] = rng.beta(2, 2, n)
    prof[:, 3] = rng.random(n)
    prof[:, 4] = np.clip(rng.normal(0, 0.5, n), -1, 1)
    prof[:, 5] = np.clip(rng.normal(0, 0.55, n), -1, 1)
    prof[:, 6] = np.clip(rng.normal(0, 0.5, n), -1, 1)
    prof[:, 7] = rng.random(n)
    prof[:, 8] = np.clip(rng.normal(0, 0.5, n), -1, 1)
    return plat, trait, prof


def mlp(P_, x):
    h1 = np.tanh(x @ P_["W1"] + P_["b1"])
    h2 = np.tanh(h1 @ P_["W2"] + P_["b2"])
    return (h2 @ P_["W3"] + P_["b3"])[:, 0], h1, h2


def main():
    rng = np.random.default_rng(11)
    t0 = time.time()
    N = 240000
    pl, tr, pf = sample(N, rng)
    X = np.concatenate([pl, tr, pf], 1)
    Y = teacher(pl, tr, pf)
    ym, ys = float(Y.mean()), float(Y.std())
    Yn = (Y - ym) / ys
    pl2, tr2, pf2 = sample(20000, rng)
    Xv = np.concatenate([pl2, tr2, pf2], 1)
    Yv = (teacher(pl2, tr2, pf2) - ym) / ys
    f = lambda a, b: (rng.standard_normal((a, b)) * math.sqrt(1.0 / a)).astype(np.float32)
    P_ = {"W1": f(NIN, H1) * 1.5, "b1": np.zeros(H1, np.float32), "W2": f(H1, H2), "b2": np.zeros(H2, np.float32), "W3": f(H2, 1), "b3": np.zeros(1, np.float32)}
    M = {k: np.zeros_like(v) for k, v in P_.items()}
    V = {k: np.zeros_like(v) for k, v in P_.items()}
    epochs, batch = 60, 256
    steps = epochs * (N // batch)
    t = 0
    for ep in range(epochs):
        perm = rng.permutation(N)
        for bi in range(N // batch):
            ix = perm[bi * batch:(bi + 1) * batch]
            x, y = X[ix], Yn[ix]
            out, h1, h2 = mlp(P_, x)
            d = (out - y)[:, None] * 2.0 / batch
            g = {"W3": h2.T @ d, "b3": d.sum(0)}
            dh2 = (d @ P_["W3"].T) * (1 - h2 ** 2)
            g["W2"] = h1.T @ dh2; g["b2"] = dh2.sum(0)
            dh1 = (dh2 @ P_["W2"].T) * (1 - h1 ** 2)
            g["W1"] = x.T @ dh1; g["b1"] = dh1.sum(0)
            t += 1
            lr = 3e-3 * 0.5 * (1 + math.cos(math.pi * t / steps)) + 1e-5
            for k in P_:
                M[k] = .9 * M[k] + .1 * g[k]
                V[k] = .999 * V[k] + .001 * g[k] ** 2
                P_[k] -= (lr * (M[k] / (1 - .9 ** t)) / (np.sqrt(V[k] / (1 - .999 ** t)) + 1e-8)).astype(np.float32)
        if ep % 10 == 9 or ep == epochs - 1:
            pv = mlp(P_, Xv)[0]
            r2 = 1 - float(((pv - Yv) ** 2).mean() / Yv.var())
            print("эпоха %d  R² на новых примерах %.4f  (%.0f c)" % (ep + 1, r2, time.time() - t0), flush=True)
    pv = mlp(P_, Xv)[0]
    r2 = 1 - float(((pv - Yv) ** 2).mean() / Yv.var())
    # устойчивость к мутации: как меняется ответ, если веса сдвинуть на 12% от их разброса
    sig = {k: float(P_[k].std()) for k in P_}
    drift = []
    for s in range(20):
        Pm = {k: P_[k] + (rng.standard_normal(P_[k].shape) * sig[k] * 0.12).astype(np.float32) for k in P_}
        drift.append(float(np.corrcoef(mlp(Pm, Xv)[0], pv)[0, 1]))
    print("корреляция ответов мутанта с оригиналом (σ=12%%): среднее %.3f, мин %.3f" % (np.mean(drift), np.min(drift)))
    out_dir = os.path.join(HERE, "..", "data")
    with open(os.path.join(out_dir, "voter_weights.bin"), "wb") as fh:
        for k in ["W1", "b1", "W2", "b2", "W3", "b3"]:
            fh.write(np.ascontiguousarray(P_[k], dtype="<f4").tobytes())
    # контрольные примеры для паритета
    tests = []
    for i in range(5):
        tests.append({"x": [round(float(v), 5) for v in Xv[i]], "u": round(float(mlp(P_, Xv[i:i + 1])[0][0]), 5)})
    meta = {"plat": PLAT, "trait": TRAIT, "prof": PROF, "nin": NIN, "h1": H1, "h2": H2, "ymean": ym, "ystd": ys, "mutate": 0.12, "tests": tests,
            "report": "сеть избирателя (%d→%d→%d→1) обучена на %d синтетических примерах; R² на новых примерах %.3f; ответы мутантов (σ=12%%) коррелируют с оригиналом %.2f" % (NIN, H1, H2, N, r2, np.mean(drift)),
            "sig": [sig[k] for k in ["W1", "b1", "W2", "b2", "W3", "b3"]]}
    json.dump(meta, open(os.path.join(out_dir, "voter_meta.json"), "w", encoding="utf-8"), ensure_ascii=False)
    print(meta["report"])


if __name__ == "__main__":
    main()
