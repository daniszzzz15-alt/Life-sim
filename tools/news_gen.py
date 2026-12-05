"""Синтетическая «редакция»: генератор событий и правила, по которым опытная редакция решает, что и как показать.

NewsNet учится на парах (событие -> решения редакции). Решения заданы здесь формулами, зависящими от десятков факторов
сразу (тяжесть, число жертв, серийность, стадия дела, известность героя, богатство, страна, свобода прессы, война,
конкуренция за внимание), поэтому сеть учит гладкую функцию и умеет работать с сочетаниями, которых не видела.
Метки мягкие (вероятности), а не жёсткие классы: так сеть учит неопределённость редакционных решений.
Честно: правила придуманы автором, а не извлечены из реальных СМИ.
"""
import json, math, os
import numpy as np
import news_spec as S

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

_C = None


def countries():
    global _C
    if _C is None:
        cs = json.load(open(os.path.join(ROOT, "data", "countries.json"), encoding="utf-8"))
        for c in cs:
            gdp = c["gdp_pc"]
            wealth = min(1.0, max(0.0, (math.log10(max(gdp, 300.0)) - 2.4) / 2.7))
            integ = min(0.97, max(0.05, c["cpi"] / 100.0))
            c["wealth"] = wealth
            c["integrity"] = integ
            c["order"] = min(0.95, max(0.1, 0.12 + 0.55 * integ + 0.25 * wealth))
            c["harsh"] = min(4.0, max(0.3, c["prison"] / 150.0))
        _C = cs
    return _C


def sm(x, tau=1.0):
    x = np.asarray(x, dtype=np.float64) / tau
    x = x - x.max()
    e = np.exp(x)
    return e / e.sum()


def sig(x):
    return 1.0 / (1.0 + math.exp(-x))


def clip(x, lo=0.0, hi=1.0):
    return lo if x < lo else (hi if x > hi else x)


def ncdf(x):
    return 0.5 * (1.0 + math.erf(x / math.sqrt(2.0)))


# --------------------------------------------------------------------------------------------- выборка событий
CRIME_STAGE_P = {"committed": .36, "wanted": .12, "arrested": .2, "trial": .08, "convicted": .11, "acquitted": .03, "escaped": .06, "released": .04}
SERIAL_KINDS = {"murder", "assault", "arson", "robbery", "kidnapping", "attempted_murder", "terror", "cyberattack", "fraud"}


def sample_ctx(rng):
    cs = countries()
    c = cs[rng.integers(len(cs))]
    integ, wealth = c["integrity"], c["wealth"]
    press = clip(0.12 + 0.72 * (0.55 * integ + 0.45 * wealth) + 0.12 * rng.normal())
    war = c.get("war", 0.0) if rng.random() < 0.9 else rng.random()
    return {"order": c["order"], "wealth": wealth, "integrity": integ, "harsh": c["harsh"], "press": press,
            "war": clip(war * (0.5 + 0.8 * rng.random())), "tension": clip(rng.beta(1.5, 6) * 1.6, 0, 1.6),
            "recession": 1 if rng.random() < 0.13 else 0, "pandemic": clip(rng.beta(0.5, 4) * (rng.random() < 0.18)),
            "pop": c["pop"], "gdp_pc": c["gdp_pc"], "sat": float(min(8, rng.poisson(1.6)))}


ARCH = {  # архетипы вектора действия игрока: (индексы, диапазоны)
    "violent": {"H": (.5, 1), "IL": (.5, 1), "HOST": (.4, 1), "RK": (.5, 1), "VIS": (.1, .9)},
    "crime": {"IL": (.55, 1), "GAIN": (.4, 1), "RK": (.4, 1), "VIS": (.0, .6), "TEC": (0, .8)},
    "creative": {"CRE": (.5, 1), "VIS": (.3, 1), "FUN": (.3, .9), "EF": (.4, 1)},
    "sport": {"PHY": (.6, 1), "HEA": (.4, .9), "VIS": (.2, .9), "EF": (.5, 1)},
    "social": {"KIND": (.4, 1), "VIS": (.2, .8), "FUN": (.2, .8)},
    "study": {"LRN": (.6, 1), "EF": (.4, .9), "TEC": (.2, 1)},
    "biz": {"BIZ": (.5, 1), "GAIN": (.3, 1), "COST": (.2, 1), "VIS": (.1, .8)},
    "politics": {"POL": (.5, 1), "VIS": (.5, 1), "EF": (.4, 1)},
    "medical": {"MED": (.6, 1), "LRN": (.5, 1), "KIND": (.3, 1)},
    "impossible": {"ABS": (.7, 1), "VIS": (.2, 1), "COST": (.3, 1)},
    "weird": {"VIS": (.5, 1), "RK": (.3, 1), "FUN": (.4, 1), "ABS": (.0, .4)},
    "plain": {"EF": (.0, .4), "FUN": (.1, .5)},
}


def sample_vec(rng):
    arch = list(ARCH)[rng.integers(len(ARCH))]
    v = [float(np.clip(rng.beta(1, 8), 0, 1)) * 0.5 for _ in S.AK]
    for n, (lo, hi) in ARCH[arch].items():
        v[S.AK.index(n)] = lo + (hi - lo) * rng.random()
    return v, arch


def sample_event(rng, kind=None):
    ks = S.KINDS
    k = S.KIND[kind] if kind else ks[rng.integers(len(ks))]
    grp = k["grp"]
    ev = sample_ctx(rng)
    ev["kind"] = k["id"]
    ev["stage"] = "none"
    ev["scope"] = "local"
    ev["who"] = "third"
    ev["victims"] = 0
    ev["prior"] = 0
    ev["loot"] = 0.0
    ev["amount"] = 0.0
    ev["deaths"] = 0.0
    ev["affected"] = 0.0
    ev["success"] = float(rng.beta(2, 2))
    ev["novelty"] = float(rng.beta(1.5, 3))
    ev["minors"] = 0
    ev["a_age"] = float(np.clip(rng.normal(34, 14), 8, 90))
    ev["a_fem"] = int(rng.random() < 0.45)
    ev["a_role"] = S.ROLES[rng.integers(len(S.ROLES))]
    ev["a_fame"] = float(min(100.0, rng.exponential(9.0)))
    ev["a_infamy"] = float(min(100.0, rng.exponential(5.0)))
    ev["a_wanted"] = 0.0
    gdp = ev["gdp_pc"]
    ev["a_nw"] = float(gdp * math.exp(rng.normal(0.3, 1.3)))
    h = k["harm"]
    ev["sev"] = float(np.clip(rng.beta(2, 2) * (0.6 + 0.5 * h) + 0.25 * h, 0, 1))
    if grp == "crime":
        ev["a_role"] = rng.choice(["criminal", "worker", "student", "other", "owner", "retired"], p=[.34, .26, .16, .17, .04, .03])
        ev["who"] = rng.choice(S.WHO, p=[.5, .07, .43])
        ev["stage"] = rng.choice(list(CRIME_STAGE_P), p=list(CRIME_STAGE_P.values()))
        ev["a_age"] = float(np.clip(rng.normal(30, 11), 12, 80))
        ev["a_fem"] = int(rng.random() < (0.12 if h > 0.5 else 0.3))
        ev["scope"] = rng.choice(S.SCOPES, p=[.72, .24, .04] if h > 0.6 else [.94, .06, 0])
        if h >= 0.9:
            ev["sev"] = float(0.88 + 0.12 * rng.random())
        if h > 0.5:
            ev["victims"] = int(rng.choice([1, 1, 1, 1, 2, 3, 5, 9, 20, 60], p=[.3, .2, .12, .08, .08, .06, .06, .04, .04, .02]) if k["id"] in ("terror", "bioterror", "arson") else rng.choice([1, 1, 1, 2, 3, 6], p=[.5, .2, .1, .1, .06, .04]))
        elif rng.random() < 0.3:
            ev["victims"] = int(rng.integers(1, 3))
        ev["prior"] = int(rng.choice([0, 0, 0, 0, 1, 2, 3, 5, 9], p=[.45, .2, .08, .05, .06, .06, .05, .03, .02]) if k["id"] in S_SER() else rng.choice([0, 1, 2], p=[.8, .12, .08]))
        if k["id"] in ("theft", "robbery", "fraud", "extortion", "bribery", "cyberattack", "drugs"):
            ev["loot"] = float(gdp * math.exp(rng.normal(0.2, 1.8)))
            ev["amount"] = ev["loot"]
        ev["a_wanted"] = float(rng.random()) if ev["stage"] in ("wanted", "escaped") else float(rng.random() * 0.2)
        ev["a_fame"] = float(min(100.0, rng.exponential(5.0)))
        ev["a_infamy"] = float(min(100.0, rng.exponential(8.0) + 6.0 * ev["prior"]))
        if rng.random() < 0.06:
            ev["minors"] = 1
            ev["a_age"] = float(rng.uniform(10, 17.9))
            ev["a_role"] = "student"
    elif grp == "money":
        ev["who"] = rng.choice(S.WHO, p=[.62, 0, .38])
        ev["a_role"] = rng.choice(["owner", "worker", "celeb", "official", "other"], p=[.5, .2, .1, .08, .12])
        ev["a_age"] = float(np.clip(rng.normal(44, 13), 18, 85))
        nw = {"millionaire": 1.0e6 * (1 + 2 * rng.random()), "billionaire": 1.0e9 * (1 + 4 * rng.random()),
              "richest_country": 10 ** rng.uniform(5.5, 10.5), "richest_world": 10 ** rng.uniform(11.2, 11.95)}.get(k["id"])
        if nw is None:
            nw = gdp * math.exp(rng.normal(1.5, 1.5))
        ev["a_nw"] = float(nw)
        ev["amount"] = float(nw * rng.uniform(0.01, 0.5)) if k["id"] in ("donation", "lottery", "ipo", "bankruptcy") else float(nw)
        ev["scope"] = "world" if k["id"] == "richest_world" else ("national" if k["id"] in ("richest_country", "billionaire", "ipo") else rng.choice(S.SCOPES, p=[.8, .18, .02]))
        ev["a_fame"] = float(min(100.0, rng.exponential(14.0)))
        ev["a_infamy"] = float(min(100.0, rng.exponential(4.0)))
    elif grp == "fame":
        ev["who"] = rng.choice(S.WHO, p=[.6, 0, .4])
        ev["a_role"] = rng.choice(["celeb", "worker", "student", "other", "owner"], p=[.3, .2, .2, .2, .1])
        ev["a_age"] = float(np.clip(rng.normal(30, 12), 12, 80))
        ev["scope"] = rng.choice(S.SCOPES, p=[.55, .33, .12])
        ev["a_fame"] = float(min(100.0, rng.exponential(20.0)))
        ev["amount"] = float(gdp * math.exp(rng.normal(1.0, 1.6)))
    elif grp == "politics":
        ev["who"] = rng.choice(S.WHO, p=[.3, 0, .7])
        ev["a_role"] = rng.choice(["leader", "official", "criminal", "other"], p=[.55, .3, .05, .1])
        ev["a_age"] = float(np.clip(rng.normal(55, 11), 25, 90))
        ev["scope"] = rng.choice(S.SCOPES, p=[.1, .62, .28])
        ev["a_fame"] = float(min(100.0, 30 + rng.exponential(25.0)))
        if k["id"] in ("war_start", "nuke_strike", "coup", "annexation", "emergency", "assassination", "protest"):
            ev["deaths"] = float(10 ** rng.uniform(0, 6.5)) if k["id"] != "nuke_strike" else float(10 ** rng.uniform(4.5, 8))
            ev["affected"] = ev["deaths"] * float(rng.uniform(5, 200))
        if k["id"] in ("nuke_strike", "war_start", "ww_start"):
            ev["scope"] = "world"
    elif grp == "world":
        ev["who"] = "third"
        ev["scope"] = rng.choice(S.SCOPES, p=[.15, .45, .4])
        ev["a_role"] = "other"
        ev["a_fame"] = 0.0
        ev["a_infamy"] = 0.0
        if k["id"] in ("disaster", "local_conflict", "pandemic_start", "pandemic_declared", "ww_start", "ww_end"):
            ev["deaths"] = float(10 ** rng.uniform(0, 6.8) * (30 if k["id"] in ("ww_start", "ww_end") else 1))
            ev["affected"] = ev["deaths"] * float(rng.uniform(5, 500))
        else:
            ev["affected"] = float(10 ** rng.uniform(5, 9.5))
    elif grp == "life":
        ev["who"] = rng.choice(S.WHO, p=[.5, .08, .42])
        ev["a_role"] = rng.choice(["celeb", "worker", "other", "retired", "student"], p=[.2, .3, .2, .15, .15])
        ev["a_age"] = float(np.clip(rng.normal(40, 20), 3, 95))
        ev["a_fame"] = float(min(100.0, rng.exponential(12.0)))
        if k["id"] in ("accident", "death", "hero", "victim") and rng.random() < 0.3:
            ev["victims"] = int(rng.integers(1, 6))
        if rng.random() < 0.1:
            ev["minors"] = 1
            ev["a_age"] = float(rng.uniform(2, 17.9))
    else:  # generic
        ev["a_role"] = rng.choice(S.ROLES)
        ev["scope"] = rng.choice(S.SCOPES, p=[.6, .35, .05])
        ev["who"] = "self" if k["id"] in ("action",) else rng.choice(S.WHO, p=[.1, 0, .9])
        if k["id"] == "action":
            v, arch = sample_vec(rng)
            ev["vec"] = v
            vv = dict(zip(S.AK, v))
            ev["sev"] = float(max(vv["H"] * vv["IL"], 0.7 * vv["IL"] * vv["VIS"], 0.6 * vv["POL"] * vv["VIS"], 0.5 * vv["H"]))
            ev["novelty"] = float(rng.beta(1.2, 2.5) if arch != "weird" and arch != "impossible" else rng.beta(3, 1.5))
            ev["victims"] = 1 if vv["H"] > 0.85 else 0
            ev["a_age"] = float(np.clip(rng.normal(28, 12), 8, 80))
    ev["a_rank"] = clip(math.log10(1.0 + ev["a_nw"] / max(gdp, 300.0)) / 6.0)
    if ev["a_age"] < 18:
        ev["a_role"] = "student" if rng.random() < 0.8 else ev["a_role"]
        if grp == "crime":
            ev["minors"] = 1
    if "vec" not in ev and rng.random() < 0.0:
        pass
    return ev


def S_SER():
    return SERIAL_KINDS


# --------------------------------------------------------------------------------------------- решения редакции
GOV_NEG = {"pol_scandal", "protest", "coup", "term_ext", "default", "bribery", "assassination", "emergency", "decree", "law"}
ONGOING = {"pandemic_start", "pandemic_declared", "disaster", "ww_start", "emergency", "war_start", "local_conflict", "bioterror",
           "terror", "recession", "default", "nuke_strike", "protest", "coup", "sanctions"}
VIRAL = {"viral", "followers", "cyberbullying", "doxxing", "cyberattack"}
STAGE_BONUS = {"none": 0.0, "committed": 0.0, "wanted": 0.10, "arrested": 0.03, "trial": 0.0, "convicted": 0.04, "acquitted": 0.05, "escaped": 0.2, "released": 0.0}
NEWS_TH = [0.20, 0.40, 0.62, 0.88]
STYLE_BY_OUTLET = {  # априорные привычки изданий (строки: outlet; столбцы: STYLES)
    "state": [.3, .02, .35, .02, .08, .1, .08, .05],
    "indep": [.22, .03, .05, .1, .15, .1, .12, .23],
    "tabloid": [.1, .4, .02, .2, .12, .05, .1, .01],
    "intl": [.35, .03, .1, .05, .1, .22, .05, .1],
    "social": [.1, .25, .01, .12, .3, .05, .12, .05],
    "business": [.2, .02, .08, .06, .06, .3, .03, .25],
}
EPI_ID = {n: i for i, n in enumerate(S.EPITHETS)}


def newsworth(ev):
    k = S.KIND[ev["kind"]]
    kid, grp = k["id"], k["grp"]
    sev = ev["sev"]
    lv = math.log2(1.0 + ev["victims"]) / 7.0
    s = k["base"]
    if kid == "action":
        vv = dict(zip(S.AK, ev["vec"]))
        s = 0.03 + 0.62 * max(vv["H"] * vv["IL"], 0.8 * vv["IL"] * vv["VIS"], 0.7 * vv["POL"] * vv["VIS"], 0.5 * vv["H"] * vv["VIS"])
        s += 0.12 * (ev["novelty"] - 0.3) + 0.08 * vv["CRE"] * vv["VIS"] + 0.08 * vv["PHY"] * vv["VIS"]
        if vv["ABS"] > 0.6:
            s *= 0.3
    else:
        s += 0.30 * (sev - 0.5) * (0.4 + k["harm"])
    s += 0.22 * lv * (1 if k["harm"] > 0.2 else 0.3)
    prior = ev["prior"]
    if kid in SERIAL_KINDS and prior >= 2:
        s += 0.22 + 0.04 * min(prior, 5)
    if ev["victims"] >= 4:
        s += 0.12
    s += STAGE_BONUS[ev["stage"]] * (1.0 + (1.0 if prior >= 2 else 0.0))
    s += 0.25 * ev["a_fame"] / 100.0 + (0.12 * ev["a_infamy"] / 100.0 if grp == "crime" else 0.0)
    if kid in ("richest_country", "richest_world", "billionaire", "millionaire"):
        s += 0.15 * ev["a_rank"]
    s += 0.25 * clip(math.log10(1.0 + ev["loot"] / max(ev["gdp_pc"], 300.0)) / 4.0)
    s += 0.35 * clip(math.log10(1.0 + ev["deaths"]) / 9.0) + 0.25 * clip(math.log10(1.0 + ev["affected"]) / 10.0)
    s += {"local": 0.0, "national": 0.08, "world": 0.22}[ev["scope"]]
    if grp in ("fame",):
        s += 0.35 * (ev["success"] - 0.4)
    s += 0.18 * (ev["novelty"] - 0.3)
    s -= 0.20 * ev["sat"] / 8.0 * (1.0 if s < 0.9 else 0.4)
    s += 0.1 * ev["war"] * (1 if grp == "politics" else 0)
    if kid in GOV_NEG and ev["press"] < 0.4:
        s -= 0.32 * (0.4 - ev["press"]) / 0.4 * (1.0 if ev["who"] != "self" else 0.5)
    if ev["minors"]:
        s -= 0.05
    return s


def cov_dist(s, sigma=0.07):
    cum = [ncdf((t - s) / sigma) for t in NEWS_TH]
    p = [cum[0], cum[1] - cum[0], cum[2] - cum[1], cum[3] - cum[2], 1.0 - cum[3]]
    return np.array(p)


def frame_dist(ev, s):
    k = S.KIND[ev["kind"]]
    sc = np.zeros(len(S.FRAMES))
    for f, w in k["fr"].items():
        sc[S.FRAMES.index(f)] += w
    F = S.FRAMES.index
    serial = ev["prior"] >= 2 and ev["kind"] in SERIAL_KINDS
    open_case = ev["stage"] in ("committed", "wanted", "escaped")
    if serial and open_case:
        sc[F("safety")] += 0.9
        sc[F("mystery")] += 0.5
    if ev["stage"] in ("arrested", "convicted", "trial"):
        sc[F("crime")] += 0.25
    if k["val"] < 0:
        sc[F("scandal")] += 0.8 * ev["a_fame"] / 100.0 + 0.5 * ev["a_rank"] * (k["grp"] == "money")
    if k["val"] > 0 and ev["success"] > 0.6:
        sc[F("praise")] += 0.4
    if ev["who"] == "victim":
        sc[F("human")] += 0.5
        sc[F("tragedy")] += 0.25
    if ev["minors"]:
        sc[F("human")] += 0.3
    if ev["pandemic"] > 0.3 and k["grp"] == "world":
        sc[F("health")] += 0.2
    if ev["war"] > 0.5 and k["grp"] == "politics":
        sc[F("security")] += 0.3
    if ev["kind"] == "action":
        vv = dict(zip(S.AK, ev["vec"]))
        sc[F("crime")] += 1.2 * vv["IL"] * (vv["H"] + vv["GAIN"]) / 2
        sc[F("culture")] += 1.0 * (vv["CRE"] + vv["PHY"]) / 2
        sc[F("politics")] += 1.2 * vv["POL"]
        sc[F("economy")] += 1.0 * vv["BIZ"]
        sc[F("health")] += 1.0 * vv["MED"]
        sc[F("mystery")] += 0.8 * vv["ABS"] + 0.5 * ev["novelty"]
        sc[F("human")] += 0.6 * vv["KIND"]
    return sm(sc, 0.35)


def outlet_dist(ev, s, fd):
    k = S.KIND[ev["kind"]]
    F = S.FRAMES.index
    press = ev["press"]
    sc = np.zeros(len(S.OUTLETS))
    sc[0] = 1.3 * (1 - press) + 0.4 * (k["grp"] == "politics") + 0.2 * (1 if s > 0.6 else 0)
    sc[1] = 1.1 * press + 0.25 * (k["grp"] == "politics") + 0.2 * fd[F("scandal")]
    sc[2] = 0.5 + 1.0 * (fd[F("crime")] + fd[F("scandal")] + fd[F("mystery")]) + 0.5 * ev["a_fame"] / 100.0 + 0.2 * (ev["sev"] > 0.7)
    sc[3] = 0.25 + 1.3 * (ev["scope"] == "world") + 0.5 * (s > 0.8)
    sc[4] = 0.3 + 1.0 * (ev["kind"] in VIRAL) + 0.4 * (ev["a_age"] < 30) + 0.5 * (ev["kind"] in ("viral", "followers"))
    sc[5] = 0.1 + 1.6 * fd[F("economy")] + 0.4 * (k["grp"] == "money")
    return sm(sc, 0.55)


def style_dist(ev, s, od, fd):
    F = S.FRAMES.index
    p = np.zeros(len(S.STYLES))
    for i, o in enumerate(S.OUTLETS):
        p += od[i] * np.array(STYLE_BY_OUTLET[o])
    p = p.copy()
    st = S.STYLES.index
    p[st("shock")] *= 0.5 + 1.5 * ev["sev"] * (1 if S.KIND[ev["kind"]]["val"] < 0 else 0.3)
    p[st("official")] *= 0.6 + 1.2 * (ev["stage"] in ("arrested", "trial", "convicted", "wanted")) + 0.8 * (ev["kind"] in ("decree", "law", "election", "take_office"))
    p[st("number")] *= 0.5 + 2.0 * clip(math.log10(1 + ev["deaths"]) / 6.0) + 2.0 * clip(math.log10(1 + ev["amount"]) / 10.0) + 1.0 * (ev["victims"] >= 3)
    p[st("human")] *= 0.5 + 1.5 * (fd[F("human")] + fd[F("praise")]) + 0.8 * (ev["who"] == "victim")
    p[st("analytic")] *= 0.5 + 1.2 * (fd[F("politics")] + fd[F("economy")] + fd[F("security")])
    p[st("question")] *= 0.5 + 1.4 * (ev["stage"] in ("wanted", "escaped", "committed")) + 1.0 * fd[F("mystery")]
    p[st("quote")] *= 0.6 + 1.0 * (ev["who"] == "victim") + 0.8 * (ev["kind"] in ("protest", "disaster", "terror"))
    return p / p.sum()


def nmode_dist(ev, s):
    k = S.KIND[ev["kind"]]
    sc = np.zeros(4)  # anon, initials, full, nick
    press = ev["press"]
    serial = ev["prior"] >= 2 and ev["kind"] in SERIAL_KINDS
    grp = k["grp"]
    if grp == "crime":
        st = ev["stage"]
        if st in ("committed",):
            sc += [1.2, 0.0, 0.0, 0.2 + 1.3 * serial + 0.5 * (ev["sev"] > 0.85 and ev["victims"] >= 2)]
        elif st in ("wanted", "escaped"):
            sc += [0.4, 0.5 * press + 0.2, 0.3 + 0.6 * (1 - press), 0.2 + 1.2 * serial + 0.3 * (ev["sev"] > 0.8)]
        elif st == "arrested":
            sc += [0.5 * ev["minors"], 0.6 * press + 0.3, 0.5 * (1 - press) + 0.6 * ev["a_fame"] / 100.0 + 0.3 * (ev["sev"] > 0.8), 0.4 * serial]
        elif st == "trial":
            sc += [0.3 * ev["minors"], 0.5 * press + 0.2, 0.7 * (1 - press) + 0.4, 0.3 * serial]
        elif st in ("convicted",):
            sc += [0.1, 0.1, 1.2, 0.6 * serial]
        elif st in ("acquitted", "released"):
            sc += [0.5, 0.7 * press, 0.6, 0.0]
        else:
            sc += [0.5, 0.3, 0.3, 0.0]
    elif k["id"] in ("victim", "illness", "death", "accident", "birth"):
        sc += [0.4, 0.5 * press, 0.9, 0.0]
    else:
        sc += [0.1, 0.1, 1.3, 0.0]
    if ev["minors"]:
        sc += [2.2, 0.8, -1.8, -1.0]
    if ev["a_fame"] > 40:
        sc[2] += 0.5
    return sm(sc, 0.45)


def epithet_dist(ev, s):
    k = S.KIND[ev["kind"]]
    kid = k["id"]
    sev = ev["sev"]
    serial = ev["prior"] >= 2 and kid in SERIAL_KINDS
    crime = k["grp"] == "crime"
    sc = np.zeros(len(S.EPITHETS))
    E = EPI_ID
    sc[E["жестокий"]] = 1.4 * crime * k["harm"] * sev
    sc[E["неуловимый"]] = 1.2 * (ev["stage"] in ("wanted", "escaped")) + 0.7 * serial
    sc[E["загадочный"]] = 0.8 * S.KIND[kid]["fr"].get("mystery", 0) + 0.3 * ev["novelty"]
    sc[E["скандальный"]] = 0.9 * S.KIND[kid]["fr"].get("scandal", 0) * (1 if ev["a_fame"] > 20 else 0.5)
    sc[E["богатейший"]] = 1.5 * (kid in ("richest_country", "richest_world", "billionaire")) + 0.6 * ev["a_rank"]
    sc[E["молодой"]] = 1.0 * (ev["a_age"] < 30) + 0.4 * (ev["a_age"] < 22)
    sc[E["талантливый"]] = 1.2 * (k["grp"] == "fame") * ev["success"]
    sc[E["влиятельный"]] = 1.0 * (ev["a_role"] in ("leader", "official")) + 0.5 * ev["a_fame"] / 100.0
    sc[E["опасный"]] = 1.0 * crime * sev * (1 if ev["stage"] != "convicted" else 0.5)
    sc[E["дерзкий"]] = 1.0 * (kid in ("robbery", "cyberattack", "prison_escape", "theft")) + 0.3 * crime
    sc[E["хладнокровный"]] = 1.0 * (kid in ("murder", "terror", "bioterror", "attempted_murder")) + 0.6 * serial
    sc[E["известный"]] = 1.2 * ev["a_fame"] / 100.0
    sc[E["пожилой"]] = 1.4 * (ev["a_age"] >= 65)
    sc[E["бывший"]] = 0.9 * (ev["stage"] in ("released", "convicted"))
    sc[E["тихий"]] = 0.9 * serial * (ev["a_fame"] < 20)
    sc[E["странный"]] = 0.8 * ev["novelty"] + 0.6 * (kid == "action")
    sc[E["отважный"]] = 1.6 * (kid == "hero")
    sc[E["щедрый"]] = 1.6 * (kid == "donation")
    sc[E["амбициозный"]] = 1.0 * (kid in ("business_launch", "ipo", "take_office", "app", "invention"))
    sc[E["скромный"]] = 1.0 * (kid in ("millionaire", "billionaire", "donation")) * (ev["a_fame"] < 25)
    sc[E["эксцентричный"]] = 0.9 * ev["novelty"] * (ev["a_rank"] > 0.5)
    sc[E["обычный"]] = 0.6 + 0.8 * (ev["a_fame"] < 10) * (1 - ev["novelty"])
    sc[E["разыскиваемый"]] = 1.3 * (ev["stage"] in ("wanted", "escaped")) + 0.5 * ev["a_wanted"]
    sc[E["легендарный"]] = 1.0 * (kid in ("sport_title", "award", "richest_world")) * (ev["a_fame"] / 100.0 + 0.3)
    return sm(sc, 0.5)


def advice_p(ev, s, cov):
    k = S.KIND[ev["kind"]]
    p = np.zeros(len(S.ADVICE))
    A = S.ADVICE.index
    serial = ev["prior"] >= 2 and ev["kind"] in SERIAL_KINDS
    open_case = ev["stage"] in ("committed", "wanted", "escaped")
    ongoing = (open_case if k["grp"] == "crime" else (ev["kind"] in ONGOING)) and ev["stage"] not in ("arrested", "convicted", "trial", "released", "acquitted")
    if k["grp"] == "crime" and ev["stage"] in ("none",):
        ongoing = True
    if ev["kind"] == "action":
        vv = dict(zip(S.AK, ev["vec"]))
        ongoing = vv["H"] * vv["IL"] > 0.45 and ev["stage"] in ("none", "committed", "wanted", "escaped")
    reach = clip((cov - 1.2) / 2.0)  # советы дают только когда история дошла до национальных новостей
    force = ongoing * reach * (0.35 + 0.65 * ev["sev"])
    for a in k["adv"]:
        p[A(a)] = force
    if ev["kind"] == "action":
        vv = dict(zip(S.AK, ev["vec"]))
        if vv["H"] > 0.6 and vv["IL"] > 0.5:
            for a in ("careful", "witnesses"):
                p[A(a)] = force
        if vv["IL"] > 0.6 and vv["GAIN"] > 0.5:
            p[A("lock_doors")] = force * 0.8
    if serial and open_case:
        p[A("careful")] = max(p[A("careful")], reach * 0.95)
        p[A("no_night")] = max(p[A("no_night")], reach * 0.9)
        p[A("lock_doors")] = max(p[A("lock_doors")], reach * 0.85)
        p[A("witnesses")] = max(p[A("witnesses")], reach * 0.9)
        p[A("report")] = max(p[A("report")], reach * 0.7)
        p[A("avoid_area")] = max(p[A("avoid_area")], reach * 0.4)
    if ev["kind"] in ("murder", "robbery", "assault", "kidnapping") and open_case and ev["victims"] >= 1:
        p[A("avoid_area")] = max(p[A("avoid_area")], force * 0.5)
    if cov >= 3.2 and ev["sev"] > 0.7 and k["harm"] > 0.5:
        p[A("calm")] = max(p[A("calm")], 0.5 * clip((cov - 3) / 1.0))
    if ev["kind"] in ("bribery", "default", "sanctions", "recession", "fraud") and cov >= 2.2:
        p[A("protect_savings")] = max(p[A("protect_savings")], 0.55 * reach)
    if ev["kind"] in ("pandemic_declared", "pandemic_start", "vaccine"):
        p[A("vaccinate")] = max(p[A("vaccinate")], reach * (0.9 if ev["kind"] == "vaccine" else 0.6))
        p[A("masks")] = max(p[A("masks")], reach * 0.7 * (ev["kind"] != "vaccine"))
    if ev["kind"] == "disaster":
        p[A("donate")] = max(p[A("donate")], reach * 0.6)
    return np.clip(p, 0, 0.97)


def follow_p(ev, s, cov, fd):
    k = S.KIND[ev["kind"]]
    F = S.FRAMES.index
    p = np.zeros(len(S.FOLLOW))
    o = S.FOLLOW.index
    serial = ev["prior"] >= 2 and ev["kind"] in SERIAL_KINDS
    crime = k["grp"] == "crime"
    open_case = ev["stage"] in ("committed", "wanted", "escaped", "none")
    reach = clip((cov - 0.8) / 2.5)
    p[o("manhunt")] = crime * open_case * reach * (0.35 + 0.65 * ev["sev"]) * (1.0 if serial else 0.7)
    p[o("police_stmt")] = crime * reach * 0.8
    p[o("trial")] = crime * (ev["stage"] in ("arrested", "trial")) * reach * (0.4 + 0.6 * ev["sev"])
    p[o("memorial")] = (ev["victims"] >= 1 or ev["deaths"] > 0) * clip(fd[F("tragedy")] * 1.4) * reach * 0.8
    p[o("reaction")] = clip(0.2 + 0.7 * s) * reach * (k["grp"] in ("politics", "crime", "world") or ev["kind"] in ("richest_world",))
    p[o("gov_resp")] = reach * clip(fd[F("safety")] + fd[F("security")] + fd[F("politics")]) * (0.4 + 0.5 * s)
    p[o("documentary")] = clip(0.6 * (s - 0.55) + 0.5 * serial + 0.2 * ev["a_fame"] / 100.0) * reach
    p[o("rumors")] = reach * clip(fd[F("mystery")] * 1.2 + 0.4 * (ev["stage"] in ("wanted", "escaped")))
    p[o("experts")] = reach * clip(fd[F("economy")] + fd[F("health")] + fd[F("security")] + fd[F("politics")]) * 0.6
    p[o("fundraiser")] = reach * clip(fd[F("tragedy")] + 0.6 * fd[F("human")]) * (ev["deaths"] > 0 or ev["victims"] > 0 or ev["kind"] in ("illness", "disaster")) * 0.7
    return np.clip(p, 0, 0.97)


def impact(ev, s, cov, fd, advp, od):
    k = S.KIND[ev["kind"]]
    F = S.FRAMES.index
    c = cov / 4.0
    neg = max(0.0, -k["val"])
    pos = max(0.0, k["val"])
    serial = ev["prior"] >= 2 and ev["kind"] in SERIAL_KINDS
    selfw = 1.0 if ev["who"] == "self" else 0.0
    open_case = ev["stage"] in ("committed", "wanted", "escaped", "none")
    ongoing = 1.0 if (open_case and (k["grp"] == "crime" or ev["kind"] in ONGOING)) else 0.0
    out = np.zeros(len(S.IMPACT))
    I = S.IMPACT.index
    if ev["kind"] == "action":
        vv = dict(zip(S.AK, ev["vec"]))
        neg = clip(vv["H"] * vv["IL"] * 1.1)
        pos = clip(0.7 * (vv["CRE"] + vv["PHY"] + vv["KIND"] + vv["MED"]) * vv["VIS"])
        harm = vv["H"]
    else:
        harm = k["harm"]
    out[I("fame")] = clip(c * (0.15 + 0.6 * pos + 0.35 * neg * (ev["a_fame"] / 100.0 + 0.3 * serial)) * (0.3 + 0.7 * selfw) * (0.5 + 0.5 * ev["novelty"]))
    out[I("fear")] = clip(c * neg * (0.2 + 0.8 * harm) * (0.45 + 0.55 * ev["sev"]) * (0.5 + 0.6 * ongoing + 0.5 * serial) * (0.4 + 0.6 * selfw))
    out[I("infamy")] = clip(c * neg * (0.35 + 0.65 * ev["sev"]) * selfw * (0.6 + 0.4 * (ev["stage"] in ("arrested", "convicted", "trial", "wanted"))))
    out[I("respect")] = clip(c * pos * 0.85 * (0.3 + 0.7 * selfw) * (0.5 + 0.5 * ev["success"]) - 0.15 * out[I("infamy")])
    out[I("panic")] = clip(c * harm * (0.25 + 0.75 * max(serial, ev["victims"] >= 4, ev["kind"] in ("terror", "bioterror", "nuke_strike", "ww_start", "pandemic_declared"))) * ongoing * (0.4 + 0.6 * ev["sev"]))
    out[I("manhunt")] = clip(c * (k["grp"] == "crime" or ev["kind"] == "action") * ongoing * (0.3 + 0.7 * ev["sev"]) * (0.5 + 0.5 * ev["order"]) * (0.5 + 0.5 * max(serial, harm)))
    out[I("copycat")] = clip(c * harm * (ev["kind"] in ("murder", "terror", "arson", "robbery", "cyberattack", "assault", "kidnapping", "action")) * (0.3 + 0.7 * ev["novelty"]) * (0.3 + 0.7 * od[S.OUTLETS.index("tabloid")]) * 0.8)
    econ_rel = fd[F("economy")]
    out[I("econ")] = clip(0.5 + 0.5 * k["val"] * c * clip(econ_rel * 1.4) * (0.5 + 0.5 * ev["sev"]))
    out[I("heat")] = clip(c * (ev["kind"] in GOV_NEG or fd[F("scandal")] > 0.3) * (0.3 + 0.7 * ev["press"]) * (0.3 + 0.7 * ev["sev"]) * (0.4 + 0.6 * fd[F("scandal")] + 0.4 * fd[F("politics")]) * (0.5 + 0.5 * selfw))
    return out


def label(ev, rng=None, noise=True):
    """Все решения редакции (мягкие метки) для события. Возвращает вектор длины S.NOUT."""
    s = newsworth(ev)
    cd = cov_dist(s)
    cov_exp = float((cd * np.arange(5)).sum())
    fd = frame_dist(ev, s)
    od = outlet_dist(ev, s, fd)
    sd = style_dist(ev, s, od, fd)
    nd = nmode_dist(ev, s)
    ed = epithet_dist(ev, s)
    ap = advice_p(ev, s, cov_exp)
    fp = follow_p(ev, s, cov_exp, fd)
    im = impact(ev, s, cov_exp, fd, ap, od)
    imp = clip(s / 1.1)
    return np.concatenate([cd, [imp], fd, sd, od, nd, ed, ap, fp, im]).astype(np.float32)


def make_dataset(n, seed=0, per_kind=None):
    rng = np.random.default_rng(seed)
    X = np.zeros((n, S.D), np.float32)
    Y = np.zeros((n, S.NOUT), np.float32)
    for i in range(n):
        ev = sample_event(rng)
        X[i] = S.featurize(ev)
        Y[i] = label(ev)
    return X, Y


# --------------------------------------------------------------------------------------------- сценарии для проверки
def scenario(**kw):
    base = {"order": .6, "wealth": .6, "integrity": .6, "harsh": 1.0, "press": .6, "war": 0.0, "tension": .15, "recession": 0, "pandemic": 0.0,
            "pop": 3e7, "gdp_pc": 12000, "sat": 1, "stage": "none", "scope": "local", "who": "self", "victims": 0, "prior": 0, "loot": 0.0, "amount": 0.0,
            "deaths": 0.0, "affected": 0.0, "success": 0.5, "novelty": 0.3, "minors": 0, "a_age": 32, "a_fem": 0, "a_role": "other",
            "a_fame": 5, "a_infamy": 5, "a_wanted": 0.0, "a_nw": 20000.0, "sev": 0.5}
    base.update(kw)
    base["a_rank"] = clip(math.log10(1.0 + base["a_nw"] / max(base["gdp_pc"], 300.0)) / 6.0)
    return base


def describe(y):
    o = S.OFF
    g = lambda n: y[o[n][0]:o[n][1]]
    cov = g("cov")
    return {"охват": f"{int(np.argmax(cov))} (ожид. {float((cov*np.arange(5)).sum()):.2f})", "важность": round(float(g('imp')[0]), 2),
            "рамка": S.FRAMES[int(np.argmax(g('frame')))], "стиль": S.STYLES[int(np.argmax(g('style')))],
            "издание": S.OUTLETS[int(np.argmax(g('outlet')))], "имя": S.NMODES[int(np.argmax(g('nmode')))],
            "эпитет": S.EPITHETS[int(np.argmax(g('epithet')))],
            "советы": [S.ADVICE[i] for i, v in enumerate(g('advice')) if v > .4], "продолжения": [S.FOLLOW[i] for i, v in enumerate(g('follow')) if v > .35],
            "эффект": {S.IMPACT[i]: round(float(v), 2) for i, v in enumerate(g('impact')) if (v > .15 and S.IMPACT[i] != 'econ') or (S.IMPACT[i] == 'econ' and abs(v - .5) > .08)}}


if __name__ == "__main__":
    tests = {
        "маньяк (4-е убийство, не пойман)": scenario(kind="murder", stage="committed", sev=1.0, victims=1, prior=3, a_infamy=40, sat=1),
        "обычная кража кошелька": scenario(kind="theft", stage="committed", sev=0.15, loot=80, sat=2),
        "ограбление банка (пойман)": scenario(kind="robbery", stage="arrested", sev=.7, loot=900000, a_infamy=30),
        "богатейший человек мира": scenario(kind="richest_world", a_nw=6e11, a_fame=60, scope="world", a_role="owner"),
        "стал миллионером": scenario(kind="millionaire", a_nw=1.2e6, a_role="worker"),
        "президент: ядерный удар": scenario(kind="nuke_strike", sev=1.0, deaths=2e6, scope="world", a_role="leader", a_fame=80, sat=2),
        "пандемия объявлена": scenario(kind="pandemic_declared", sev=.7, deaths=5e4, affected=3e7, scope="world", who="third", pandemic=0.6),
        "драка школьников": scenario(kind="brawl", stage="committed", sev=.25, minors=1, a_age=15, a_role="student"),
        "кибератака на банки": scenario(kind="cyberattack", stage="committed", sev=.7, loot=2e7, scope="national"),
        "вирусный пост": scenario(kind="viral", success=.9, a_fame=15, novelty=.8, a_age=19),
        "фильм-хит": scenario(kind="film", success=.95, a_fame=40, scope="national"),
        "терракт": scenario(kind="terror", stage="committed", sev=1.0, victims=20, scope="national"),
        "тот же маньяк при цензуре": scenario(kind="murder", stage="committed", sev=1.0, victims=1, prior=3, press=.1, a_infamy=40),
    }
    for t, ev in tests.items():
        print(t, "->", describe(label(ev)))
