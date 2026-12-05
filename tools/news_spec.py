"""Контракт сети новостей NewsNet: что она видит на входе и какие решения «редакции» выдаёт на выходе.

Сеть обучается на Python (tools/train_news.py), игра (scripts/news.gd) только читает веса.
Имена признаков и голов НЕ переименовывать: порядок входа и выходов хранится в data/news_meta.json.

Событие -> вектор FEATS -> NewsNet -> решения:
  cov      охват: 0 не покажут, 1 местная лента, 2 национальные новости, 3 главный выпуск ТВ, 4 мировая срочная новость
  imp      важность 0..1 (для сортировки ленты)
  frame    угол подачи (12 рамок)
  style    стиль заголовка (8)
  outlet   какое СМИ рассказывает (6)
  nmode    как назвать человека: аноним / инициалы / полное имя / прозвище
  epithet  эпитет героя (24)
  advice   призывы к зрителям (16, мультиметка): «будьте осторожны», «не выходите вечером»...
  follow   какие продолжения будут (10, мультиметка)
  impact   как новость меняет мир и репутацию (9 чисел 0..1)
"""
import math

# --------------------------------------------------------------------------------------------- справочники
FRAMES = ["crime", "tragedy", "scandal", "mystery", "praise", "economy", "politics", "human", "safety", "security", "health", "culture"]
STYLES = ["report", "shock", "official", "question", "quote", "number", "human", "analytic"]
OUTLETS = ["state", "indep", "tabloid", "intl", "social", "business"]
NMODES = ["anon", "initials", "full", "nick"]
EPITHETS = ["жестокий", "неуловимый", "загадочный", "скандальный", "богатейший", "молодой", "талантливый", "влиятельный",
            "опасный", "дерзкий", "хладнокровный", "известный", "пожилой", "бывший", "тихий", "странный", "отважный",
            "щедрый", "амбициозный", "скромный", "эксцентричный", "обычный", "разыскиваемый", "легендарный"]
ADVICE = ["careful", "no_night", "lock_doors", "report", "avoid_area", "protect_savings", "passwords", "beware_scam",
          "vaccinate", "masks", "stay_home", "evacuate", "donate", "calm", "witnesses", "avoid_crowds"]
FOLLOW = ["manhunt", "police_stmt", "trial", "memorial", "reaction", "gov_resp", "documentary", "rumors", "experts", "fundraiser"]
IMPACT = ["fame", "fear", "infamy", "respect", "panic", "manhunt", "copycat", "econ", "heat"]
STAGES = ["none", "committed", "wanted", "arrested", "trial", "convicted", "acquitted", "escaped", "released"]
SCOPES = ["local", "national", "world"]
WHO = ["self", "victim", "third"]
ROLES = ["student", "worker", "owner", "official", "leader", "criminal", "celeb", "retired", "other"]
AGES = [(0, 14), (14, 18), (18, 30), (30, 50), (50, 65), (65, 200)]
AK = ["H", "IL", "RK", "EF", "VIS", "GAIN", "COST", "KIND", "HOST", "LRN", "HEA", "FUN", "TEC", "CRE", "PHY", "BIZ", "SUB", "POL", "MED", "ABS"]

# --------------------------------------------------------------------------------------------- виды событий
# id, группа, база «новостности» 0..1, окраска -1..+1, вред 0..1, рамки "кадр:вес,...", советы при тяжёлом случае
_K = """
brawl|crime|.18|-.4|.3|crime:1,safety:.3|
assault|crime|.32|-.6|.6|crime:1,safety:.5,tragedy:.2|careful
murder|crime|.62|-.9|1.0|crime:1,tragedy:.8,safety:.6|careful,no_night,witnesses
attempted_murder|crime|.45|-.8|.8|crime:1,safety:.5|careful,witnesses
arson|crime|.5|-.8|.7|crime:1,tragedy:.6,safety:.4|careful,witnesses
theft|crime|.1|-.3|.1|crime:1|lock_doors
robbery|crime|.35|-.6|.5|crime:1,safety:.6|careful,lock_doors,report
fraud|crime|.3|-.5|.1|crime:.7,economy:.8,scandal:.4|beware_scam,protect_savings
cyberattack|crime|.4|-.6|.1|crime:.6,economy:.5,mystery:.4|passwords
doxxing|crime|.22|-.5|.1|crime:.6,scandal:.6|passwords
cyberbullying|crime|.15|-.5|.1|crime:.5,human:.6,safety:.2|
drugs|crime|.3|-.5|.2|crime:1,safety:.4|careful
bribery|crime|.35|-.6|0|scandal:1,politics:.5,crime:.4|
vandalism|crime|.12|-.3|.1|crime:1|
terror|crime|.95|-1|1.0|crime:.7,security:1,tragedy:.9,safety:.8|careful,avoid_crowds,witnesses,calm
bioterror|crime|1.0|-1|1.0|security:1,health:.8,safety:.9|careful,stay_home,calm,masks
sabotage|crime|.55|-.7|.4|security:.8,crime:.7,economy:.3|report
kidnapping|crime|.65|-.9|.7|crime:1,safety:.7,mystery:.5|careful,report,witnesses
extortion|crime|.4|-.6|.3|crime:1,scandal:.4|report
prison_escape|crime|.55|-.7|.4|crime:.8,safety:.9,mystery:.3|careful,lock_doors,report
draft_evasion|crime|.15|-.2|0|politics:.6,crime:.5|
millionaire|money|.12|.6|0|economy:.6,praise:.5,human:.3|
billionaire|money|.45|.4|0|economy:1,praise:.4,scandal:.3|
richest_country|money|.6|.3|0|economy:1,praise:.4,scandal:.3|
richest_world|money|.85|.3|0|economy:1,scandal:.4,praise:.4|
bankruptcy|money|.25|-.7|0|economy:1,human:.4|
business_launch|money|.1|.6|0|economy:.8,praise:.5|
ipo|money|.45|.5|0|economy:1,praise:.4|
donation|money|.3|.9|0|praise:1,human:.6|
lottery|money|.3|.7|0|human:1,praise:.4|
viral|fame|.2|.3|0|culture:.7,human:.5|
followers|fame|.15|.5|0|culture:1,praise:.4|
film|fame|.3|.6|0|culture:1,praise:.6|
game|fame|.25|.6|0|culture:1,praise:.5,economy:.3|
book|fame|.2|.6|0|culture:1,praise:.5|
album|fame|.25|.6|0|culture:1,praise:.5|
app|fame|.2|.5|0|culture:.6,economy:.6,praise:.4|
invention|fame|.45|.8|0|praise:1,culture:.5,economy:.4|
discovery|fame|.5|.8|0|praise:.9,culture:.7,health:.3|
award|fame|.35|.9|0|praise:1,culture:.5|
sport_title|fame|.4|.9|0|praise:1,culture:.4|
take_office|politics|.35|.2|0|politics:1,praise:.2|
election|politics|.75|.1|0|politics:1|
decree|politics|.55|0|0|politics:1,scandal:.2|
law|politics|.5|0|0|politics:1|
referendum|politics|.6|0|0|politics:1|
coup|politics|.95|-.9|.7|politics:1,security:.8,tragedy:.3|calm,avoid_crowds
assassination|politics|.9|-1|1.0|crime:.5,politics:1,tragedy:.7,mystery:.6|calm
pol_scandal|politics|.7|-.7|0|scandal:1,politics:.7|
term_ext|politics|.7|-.5|0|politics:1,scandal:.5|
war_start|politics|.9|-1|.9|security:1,tragedy:.6,politics:.5|calm,avoid_crowds
war_end|politics|.8|.8|0|security:.8,politics:.7,praise:.5|
nuke_strike|politics|1.0|-1|1.0|security:1,tragedy:1,health:.3|calm,evacuate,stay_home
nuke_test|politics|.8|-.7|.2|security:1,politics:.6|calm
annexation|politics|.85|-.7|.6|security:1,politics:.8|
sanctions|politics|.6|-.5|0|politics:1,economy:.8|protect_savings
default|politics|.8|-.9|0|economy:1,politics:.5|protect_savings,calm
protest|politics|.5|-.4|.3|politics:1,safety:.4,human:.3|avoid_crowds
emergency|politics|.75|-.8|.4|security:.8,politics:.8,safety:.6|stay_home,calm
pandemic_start|world|.5|-.8|.5|health:1,safety:.5|masks,careful
pandemic_declared|world|.95|-.95|.7|health:1,safety:.6|masks,stay_home,vaccinate,calm
vaccine|world|.7|.8|0|health:1,praise:.5|vaccinate
pandemic_over|world|.7|.9|0|health:1,praise:.4|
disaster|world|.55|-.9|.9|tragedy:1,safety:.8|evacuate,donate,calm
recession|world|.7|-.8|0|economy:1,politics:.3|protect_savings,calm
recovery|world|.5|.7|0|economy:1,praise:.3|
ww_start|world|1.0|-1|1.0|security:1,tragedy:.7,politics:.4|calm,avoid_crowds
ww_end|world|.95|.9|0|security:.8,praise:.5,politics:.4|
dip_crisis|world|.65|-.6|.1|politics:1,security:.8|calm
local_conflict|world|.4|-.8|.7|security:1,tragedy:.6|
marriage|life|.2|.8|0|human:1,culture:.5|
divorce|life|.15|-.3|0|human:.8,scandal:.6|
birth|life|.12|.8|0|human:1|
death|life|.35|-.8|.2|tragedy:1,human:.8|
illness|life|.25|-.7|.2|human:1,health:.7|
cure|life|.3|.8|0|health:1,praise:.7,human:.5|
accident|life|.3|-.8|.6|tragedy:1,safety:.5|
hero|life|.35|.9|0|praise:1,human:.9|
victim|life|.12|-.6|.3|crime:.8,human:.6|
action|generic|.1|0|0|mystery:.6,culture:.4,human:.3|
sport|generic|.15|.5|0|culture:.8,praise:.5|
tech|generic|.2|.5|0|culture:.5,economy:.7|
econ_data|generic|.2|0|0|economy:1|
weather|generic|.12|-.2|.3|safety:.8,tragedy:.2|
culture|generic|.12|.5|0|culture:1|
celeb_scandal|generic|.25|-.5|0|scandal:1,human:.4|
"""


def _parse():
    out = []
    for ln in _K.strip().splitlines():
        a = ln.split("|")
        fr = {}
        for part in a[5].split(","):
            if part:
                k, v = part.split(":")
                fr[k] = float(v)
        out.append({"id": a[0], "grp": a[1], "base": float(a[2]), "val": float(a[3]), "harm": float(a[4]), "fr": fr,
                    "adv": [x for x in a[6].split(",") if x]})
    return out


KINDS = _parse()
KIND_IDS = [k["id"] for k in KINDS]
KIND = {k["id"]: k for k in KINDS}

# --------------------------------------------------------------------------------------------- признаки
SCALARS = ["sev", "log_vic", "prior", "serial", "mass", "loot", "amt", "deaths", "affected", "success", "novelty"]
CTX = ["order", "wealth", "integrity", "harsh", "press", "war", "tension", "recession", "pandemic", "pop", "sat"]
PERS = ["a_fame", "a_infamy", "a_wanted", "a_nw", "a_rank"]

FEATS = ([f"k_{k}" for k in KIND_IDS] + [f"st_{s}" for s in STAGES] + SCALARS +
         [f"scope_{s}" for s in SCOPES] + [f"who_{w}" for w in WHO] + ["minors"] +
         [f"age_{i}" for i in range(len(AGES))] + ["a_fem"] + [f"role_{r}" for r in ROLES] + PERS + CTX +
         [f"v_{n}" for n in AK])
D = len(FEATS)
FIX = {n: i for i, n in enumerate(FEATS)}

# --------------------------------------------------------------------------------------------- выходы
HEADS = [("cov", 5, "softmax"), ("imp", 1, "sigmoid"), ("frame", len(FRAMES), "softmax"), ("style", len(STYLES), "softmax"),
         ("outlet", len(OUTLETS), "softmax"), ("nmode", len(NMODES), "softmax"), ("epithet", len(EPITHETS), "softmax"),
         ("advice", len(ADVICE), "sigmoid"), ("follow", len(FOLLOW), "sigmoid"), ("impact", len(IMPACT), "sigmoid")]
NOUT = sum(h[1] for h in HEADS)
OFF = {}
_o = 0
for _n, _s, _t in HEADS:
    OFF[_n] = (_o, _o + _s, _t)
    _o += _s


def _clip(x, lo=0.0, hi=1.0):
    return lo if x < lo else (hi if x > hi else x)


def featurize(ev):
    """Событие (словарь) -> вектор признаков. Зеркало News.features() в scripts/news.gd."""
    f = [0.0] * D
    f[FIX["k_" + ev["kind"]]] = 1.0
    f[FIX["st_" + ev.get("stage", "none")]] = 1.0
    gdp = max(300.0, ev.get("gdp_pc", 8000.0))
    vic = float(ev.get("victims", 0))
    prior = float(ev.get("prior", 0))
    f[FIX["sev"]] = _clip(ev.get("sev", 0.0))
    f[FIX["log_vic"]] = _clip(math.log2(1.0 + vic) / 7.0)
    f[FIX["prior"]] = _clip(math.log2(1.0 + prior) / 4.0)
    f[FIX["serial"]] = 1.0 if prior >= 2 else 0.0
    f[FIX["mass"]] = 1.0 if vic >= 4 else 0.0
    f[FIX["loot"]] = _clip(math.log10(1.0 + ev.get("loot", 0.0) / gdp) / 4.0)
    f[FIX["amt"]] = _clip(math.log10(1.0 + ev.get("amount", 0.0)) / 12.0)
    f[FIX["deaths"]] = _clip(math.log10(1.0 + ev.get("deaths", 0.0)) / 9.0)
    f[FIX["affected"]] = _clip(math.log10(1.0 + ev.get("affected", 0.0)) / 10.0)
    f[FIX["success"]] = _clip(ev.get("success", 0.5))
    f[FIX["novelty"]] = _clip(ev.get("novelty", 0.3))
    f[FIX["scope_" + ev.get("scope", "local")]] = 1.0
    f[FIX["who_" + ev.get("who", "third")]] = 1.0
    f[FIX["minors"]] = 1.0 if ev.get("minors", 0) else 0.0
    age = ev.get("a_age", 30.0)
    for i, (lo, hi) in enumerate(AGES):
        if lo <= age < hi:
            f[FIX[f"age_{i}"]] = 1.0
    f[FIX["a_fem"]] = 1.0 if ev.get("a_fem", 0) else 0.0
    f[FIX["role_" + ev.get("a_role", "other")]] = 1.0
    f[FIX["a_fame"]] = _clip(ev.get("a_fame", 0.0) / 100.0)
    f[FIX["a_infamy"]] = _clip(ev.get("a_infamy", 0.0) / 100.0)
    f[FIX["a_wanted"]] = _clip(ev.get("a_wanted", 0.0))
    f[FIX["a_nw"]] = _clip(math.log10(1.0 + max(0.0, ev.get("a_nw", 0.0))) / 12.0)
    f[FIX["a_rank"]] = _clip(ev.get("a_rank", 0.0))
    f[FIX["order"]] = _clip(ev.get("order", 0.5))
    f[FIX["wealth"]] = _clip(ev.get("wealth", 0.5))
    f[FIX["integrity"]] = _clip(ev.get("integrity", 0.5))
    f[FIX["harsh"]] = _clip(ev.get("harsh", 1.0) / 4.0)
    f[FIX["press"]] = _clip(ev.get("press", 0.5))
    f[FIX["war"]] = _clip(ev.get("war", 0.0))
    f[FIX["tension"]] = _clip(ev.get("tension", 0.15) / 1.6)
    f[FIX["recession"]] = 1.0 if ev.get("recession", 0) else 0.0
    f[FIX["pandemic"]] = _clip(ev.get("pandemic", 0.0))
    f[FIX["pop"]] = _clip((math.log10(max(ev.get("pop", 1e7), 1.0)) - 4.0) / 5.0)
    f[FIX["sat"]] = _clip(ev.get("sat", 0.0) / 8.0)
    vec = ev.get("vec")
    if vec:
        for i, n in enumerate(AK):
            f[FIX["v_" + n]] = _clip(float(vec[i]))
    return f


if __name__ == "__main__":
    print("видов событий:", len(KINDS), " признаков:", D, " выходов:", NOUT)
    for n, (a, b, t) in OFF.items():
        print(f"  {n:8s} {a:3d}..{b:3d} {t}")
