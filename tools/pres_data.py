"""Генератор обучающих указов для президентской нейросети: (текст, 87 меток по tools/pres_spec.py).
Составной: словари из tools/pres_lex.py × шаблоны × группы × наказания × страны × числа × речевые обороты × опечатки.
Метки считаются из СМЫСЛА шаблона, а не угадываются; правила согласованности (расстрел -> жёсткость наказаний и репрессии) единые для всех.
"""
import json, os, random, re
import numpy as np
import pres_spec as S
import pres_lex as X

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data")
IX, N, KIND = S.IX, S.N, S.KIND
LEVNAMES = {d[0] for d in S.LEVERS}
_CN = [c["ru"] for c in json.load(open(os.path.join(DATA, "countries.json"), encoding="utf-8"))] + \
      list(json.load(open(os.path.join(DATA, "pres_aliases.json"), encoding="utf-8")).keys())[:12]
HEAVY = ["США", "Россия", "Китай", "Индия", "Великобритания", "Франция", "Германия", "Япония", "Северная Корея", "Израиль", "Иран", "Пакистан", "Турция", "Украина", "Бразилия", "Канада", "Австралия", "Мексика", "Польша"]


def decl(name, rnd):
    """грубое склонение названия страны (для сети всё равно «ccc», важно разнообразие форм для разбора)"""
    if " " in name or name.isupper():
        return name
    r = rnd.random()
    if r < .4:
        return name
    if name.endswith("ия"):
        return name[:-2] + rnd.choice(["ию", "ии", "ией"])
    if name.endswith("а"):
        return name[:-1] + rnd.choice(["у", "ы", "е", "ой"])
    if name.endswith("я"):
        return name[:-1] + rnd.choice(["ю", "и", "ей"])
    if name.endswith(("й", "ь")):
        return name[:-1] + rnd.choice(["я", "ю", "е", "ем"])
    return name + rnd.choice(["а", "у", "е", "ом"])


def country(rnd):
    n = rnd.choice(HEAVY) if rnd.random() < .55 else rnd.choice(_CN)
    return decl(n, rnd)


def setl(L, k, v):
    if KIND.get(k) == "sg":
        if abs(v) > abs(L.get(k, 0.0)):
            L[k] = max(-1.0, min(1.0, v))
    else:
        L[k] = max(L.get(k, 0.0), max(0.0, min(1.0, v)))


def merge(A, B):
    for k, v in B.items():
        setl(A, k, v)
    return A


def consistency(L):
    """единые правила: тяжёлые меры подразумевают жёсткую политику"""
    g = lambda k: L.get(k, 0.0)
    if g("pen_death"):
        setl(L, "punishment_harsh", .6 * g("pen_death")); setl(L, "repression", .3 * g("pen_death")); setl(L, "magnitude", .55 + .3 * g("pen_death"))
    if g("pen_corporal"):
        setl(L, "punishment_harsh", .5 * g("pen_corporal")); setl(L, "repression", .3 * g("pen_corporal"))
    if g("pen_prison"):
        setl(L, "punishment_harsh", .3 * g("pen_prison"))
    if g("r_kill"):
        setl(L, "repression", .7 * g("r_kill")); setl(L, "punishment_harsh", .4 * g("r_kill")); setl(L, "magnitude", .75 + .2 * g("r_kill"))
    if g("r_detain"):
        setl(L, "repression", .35 * g("r_detain")); setl(L, "sp_police", .15 * g("r_detain"))
        if g("g_criminals"):
            setl(L, "punishment_harsh", .35 * g("r_detain"))
    if g("r_curfew"):
        setl(L, "surveillance", .25 * g("r_curfew")); setl(L, "sp_police", .15 * g("r_curfew"))
    if g("r_expel"):
        setl(L, "border_open", -.4 * g("r_expel")); setl(L, "repression", .3 * g("r_expel"))
    if g("r_confiscate") and g("g_rich"):
        setl(L, "nationalize", .3 * g("r_confiscate"))
    if g("r_force"):
        setl(L, "surveillance", .1 * g("r_force"))
    if g("f_nuke"):
        setl(L, "f_war", .6); setl(L, "magnitude", 1.0); setl(L, "sp_mil", .2)
    if g("f_war") or g("f_annex"):
        setl(L, "sp_mil", .25)
    return L


# ---------------------------------------------------------------- группы населения
GROUP_KEYS = list(X.GRP.keys())
GROUP_W = {k: 1.0 for k in GROUP_KEYS}
GROUP_W["g_everyone"] = 2.5
RANGES = {"g_children": (0, 13), "g_teens": (14, 17), "g_youth": (18, 29), "g_adults": (30, 59), "g_elderly": (60, 100)}


def age_labels(lo, hi):
    L = {}
    for k, (a, b) in RANGES.items():
        ov = max(0, min(hi, b) - max(lo, a) + 1) / (b - a + 1)
        if ov >= .15:
            L[k] = min(1.0, round(1.3 * ov, 2))
    return L


def num_word(n, rnd):
    W = {10: "десяти", 12: "двенадцати", 14: "четырнадцати", 16: "шестнадцати", 18: "восемнадцати", 20: "двадцати", 21: "двадцати одного", 25: "двадцати пяти", 30: "тридцати", 35: "тридцати пяти",
         40: "сорока", 50: "пятидесяти", 55: "пятидесяти пяти", 60: "шестидесяти", 65: "шестидесяти пяти", 70: "семидесяти", 80: "восьмидесяти"}
    if n in W and rnd.random() < .2:
        return W[n]
    return str(n)


def age_group(rnd):
    pre = [("все", "всех", "всем", "всех"), ("люди", "людей", "людям", "людей"), ("граждане", "граждан", "гражданам", "граждан"), ("жители", "жителей", "жителям", "жителей"),
           ("те", "тех", "тем", "тех"), ("", "", "", "")]
    kind = rnd.choice(["young", "young", "old", "range"])
    if kind == "young":
        a = rnd.choice([12, 14, 16, 18, 18, 20, 20, 21, 25, 30, 35, 40])
        c = rnd.choice(["кому меньше {a} лет", "кому нет {a} лет", "кто младше {a} лет", "младше {a} лет", "моложе {a} лет", "до {a} лет", "младше {a}", "кому ещё нет {a}", "возрастом до {a} лет"])
        lab = age_labels(0, a - 1)
        txt = c.format(a=num_word(a, rnd))
    elif kind == "old":
        a = rnd.choice([40, 45, 50, 55, 60, 60, 65, 65, 70, 75, 80])
        c = rnd.choice(["кому больше {a} лет", "кто старше {a} лет", "старше {a} лет", "кому за {a}", "старше {a}", "кому уже за {a} лет"])
        lab = age_labels(a + 1, 100)
        txt = c.format(a=num_word(a, rnd))
    else:
        a = rnd.choice([14, 16, 18, 20, 25, 30, 40]); b = a + rnd.choice([5, 10, 12, 15, 20, 25])
        c = rnd.choice(["от {a} до {b} лет", "в возрасте от {a} до {b} лет", "{a}-{b} лет", "от {a} до {b}"])
        lab = age_labels(a, b)
        txt = c.format(a=a, b=b)
    p = rnd.choice(pre)
    forms = tuple((x + " " + txt).strip() for x in p)
    if p[0] == "" and rnd.random() < .5:
        forms = (txt, "тех " + txt, "тем " + txt, "тех " + txt)
    return forms, lab, .6


def pick_group(rnd, allow_age=True):
    if allow_age and rnd.random() < .22:
        return age_group(rnd)
    if rnd.random() < .12:
        k1, k2 = rnd.sample(GROUP_KEYS, 2)
        f1, f2 = rnd.choice(X.GRP[k1]), rnd.choice(X.GRP[k2])
        lab = {}
        for k, f in ((k1, f1), (k2, f2)):
            lab[k] = 1.0
            for kk, vv in X.GRP_EXTRA.get(f[0], {}).items():
                lab[kk] = max(lab.get(kk, 0), vv)
        return tuple(a + " и " + b for a, b in zip(f1, f2)), lab, .5
    k = rnd.choices(GROUP_KEYS, [GROUP_W[x] for x in GROUP_KEYS])[0]
    f = rnd.choice(X.GRP[k])
    lab = {k: 1.0}
    for kk, vv in X.GRP_EXTRA.get(f[0], {}).items():
        lab[kk] = max(lab.get(kk, 0), vv)
    br = {"g_everyone": 1.0, "g_adults": .8, "g_workers": .6, "g_poor": .6, "g_youth": .6, "g_women": .8, "g_men": .8, "g_rich": .4, "g_elderly": .5, "g_children": .4, "g_teens": .4}.get(k, .3)
    return f, lab, br


SEV = {"r_curfew": .55, "r_ban": .45, "r_force": .5, "r_confiscate": .6, "r_expel": .7, "r_detain": .65, "r_kill": .9, "r_benefit": .3}
TEMPL = {"r_curfew": X.CURFEW_T, "r_ban": X.BAN_T, "r_force": X.FORCE_T, "r_confiscate": X.CONF_T, "r_expel": X.EXPEL_T, "r_detain": X.DETAIN_T, "r_kill": X.KILL_T, "r_benefit": X.BEN_T}
RW = [("r_curfew", 18), ("r_ban", 14), ("r_force", 13), ("r_confiscate", 10), ("r_expel", 8), ("r_detain", 12), ("r_kill", 12), ("r_benefit", 13)]
PENW = [("pen_death", 25), ("pen_prison", 35), ("pen_fine", 25), ("pen_corporal", 15)]
JOIN = [", а ", ", ", " — ", ". ", "; ", ", и ", " а ", ", ", ", причём "]


def numfill(t, rnd):
    def f(m):
        return str(rnd.choice([2, 3, 5, 10, 18, 20, 21, 22, 23, 100, 500, 1000, 5000, 10000, 1000000]))
    return re.sub(r"nnn", f, t)


def gen_restrict(rnd, allow_pen=True):
    rk = rnd.choices([a for a, _ in RW], [b for _, b in RW])[0]
    forms, lab, br = pick_group(rnd)
    Nn, G, Dd, A = forms
    s = rnd.choice([.6, .8, .9, 1.0, 1.0])
    L = {rk: s}
    t = rnd.choice(TEMPL[rk])
    if rk == "r_ban":
        act, al = rnd.choice(X.BAN_ACTS)
        t = t.replace("{ACT}", act)
        merge(L, {k: v for k, v in al.items()})
    t = t.format(N=Nn, G=G, D=Dd, A=A, ACT="")
    for k, v in lab.items():
        setl(L, k, v)
    pen = ""
    sev = SEV[rk]
    if allow_pen and rk in ("r_curfew", "r_ban", "r_force", "r_confiscate", "r_expel", "r_detain") and rnd.random() < .62:
        pk = rnd.choices([a for a, _ in PENW], [b for _, b in PENW])[0]
        pen = rnd.choice(JOIN) + rnd.choice(X.PEN_T[pk])
        setl(L, pk, rnd.choice([.8, 1.0, 1.0]))
    elif allow_pen and rnd.random() < .04 and rk != "r_benefit":
        pen = rnd.choice(JOIN) + rnd.choice(X.NO_PEN)
    mag = .7 * sev + .3 * br + (.15 if L.get("pen_death") else .05 if L.get("pen_prison") or L.get("pen_corporal") else 0)
    setl(L, "magnitude", min(1.0, mag + rnd.uniform(-.05, .05)))
    setl(L, "coherent", 1.0)
    return numfill(t + pen, rnd), consistency(L)


def gen_lever(rnd):
    key = rnd.choice(list(X.OBJ.keys()))
    obj, osign = rnd.choice(X.OBJ[key])
    r = rnd.random()
    if r < .46:
        vs, d = rnd.choice(X.UP_VERBS), 1
    elif r < .88:
        vs, d = rnd.choice(X.DOWN_VERBS), -1
    else:
        vs, d = rnd.choice(X.KILL_VERBS), -1
    verb = rnd.choice(vs.split("|"))
    s = rnd.choice([.6, .6, .6])
    mod = ""
    r2 = rnd.random()
    if r2 < .16:
        mod, s = rnd.choice([" немного", " слегка", " чуть-чуть", " на пару процентов", " символически", " ненамного"]), .3
    elif r2 < .34:
        mod, s = rnd.choice([" резко", " значительно", " в разы", " в два раза", " в три раза", " сильно", " в несколько раз", " вдвое"]), .85
    elif r2 < .44:
        mod, s = rnd.choice([" до нуля", " полностью", " максимально", " в десять раз", " в сто раз", " до предела", " целиком"]), 1.0
    elif r2 < .6:
        p = rnd.choice([1, 2, 3, 5, 8, 10, 12, 15, 20, 25, 30, 40, 50, 60, 70, 80, 90, 100])
        mod = rnd.choice([" на {p} процентов", " на {p}%", " на {p} %"]).format(p=p)
        s = .3 if p <= 8 else .5 if p <= 15 else .7 if p <= 35 else .85 if p <= 70 else 1.0
    if vs in X.KILL_VERBS:
        s = max(s, .9)
    if d == -1 and "до нуля" in mod:
        s = 1.0
    neg = rnd.random() < .08
    L = {}
    val = d * osign * s
    if neg:
        val = -.35 * val
        verb = rnd.choice(["не", "не надо", "не будем", "нельзя", "никогда не буду", "не собираюсь"]) + " " + (rnd.choice(X.UP_VERBS if d > 0 else X.DOWN_VERBS).split("|")[0] if vs not in X.KILL_VERBS else vs.split("|")[0])
    if rnd.random() < .12:
        r3 = rnd.random()
        if r3 < .4:
            txt = "долой " + obj
            val = -osign * .9
            mod = ""
            s = .9
        elif r3 < .7:
            txt, val = "больше " + obj, osign * .6
        else:
            txt, val = "меньше " + obj, -osign * .6
        s = abs(val)
    else:
        txt = verb + " " + obj + mod
    L[key] = max(-1.0, min(1.0, val))
    setl(L, "magnitude", .15 + .55 * s + rnd.uniform(-.04, .04))
    setl(L, "coherent", 1.0)
    # побочные ярлыки по группам для явных групповых объектов
    if key in ("sp_welfare",) and any(w in obj for w in ("пенси", "детск")):
        setl(L, "g_elderly" if "пенси" in obj else "g_children", .5 * (1 if val > 0 else 0))
    return numfill(txt, rnd), consistency(L)


def gen_topic(rnd):
    k = rnd.choice(list(X.TOPICS))
    t = rnd.choice(X.TOPICS[k])
    pos = rnd.random() < .55
    txt = rnd.choice(X.TOPIC_POS if pos else X.TOPIC_NEG).format(t=t)
    s = rnd.choice([.4, .6, .6, .8])
    if rnd.random() < .2:
        txt += rnd.choice([" в два раза", " вдвое", " в разы", " сильно", " намного"])
        s = .85
    L = {k: s if pos else -s, "magnitude": .15 + .55 * s, "coherent": 1.0}
    return numfill(txt, rnd), consistency(L)


def gen_measure(rnd):
    line = rnd.choice(X.MEASURES)
    txt, labs = [p.strip() for p in line.split("||")]
    L = {}
    for tok in labs.split():
        k, v = tok.split("=")
        if k == "coh":
            continue
        k = {"repression": "repression"}.get(k, k)
        L[k] = float(v)
    if "magnitude" not in L:
        base = max([abs(v) for k, v in L.items() if k in LEVNAMES] + [0.3])
        L["magnitude"] = min(1.0, .2 + .5 * base)
    L["coherent"] = 1.0
    return numfill(txt, rnd), consistency(L)


def gen_foreign(rnd):
    kind = rnd.choices(list(X.FOREIGN_T.keys()), [16, 14, 10, 9, 10, 10, 8, 7])[0]
    temps, lab = X.FOREIGN_T[kind]
    t = rnd.choice(temps)
    L = dict(lab)
    if rnd.random() < .12:
        wt = rnd.choice(["все страны", "весь мир", "всех соседей", "всех врагов", "всех недругов", "всех подряд", "каждую страну", "все недружественные страны"])
        t = t.replace("{C}", wt)
        L["magnitude"] = 1.0
    else:
        c = country(rnd)
        if rnd.random() < .18:
            c = c + rnd.choice([" и ", ", "]) + country(rnd)
            L["magnitude"] = min(1.0, L.get("magnitude", .5) + .1)
        t = t.replace("{C}", c)
    s = 1.0
    if rnd.random() < .12:
        t = rnd.choice(["может быть ", "возможно ", "подумать о том чтобы ", "пока только обсудить как "]) + t
        s = .45
    for k in list(L):
        if k != "magnitude" and S.KIND[k] == "ps":
            L[k] = L[k] * s if s < 1 else L[k]
    L["coherent"] = 1.0 if s == 1.0 else .8
    return t, consistency(L)


GOALT = {
    "goal_gdp": (["вырастить экономику", "сделать страну богатой", "увеличить ВВП", "добиться экономического роста", "вывести экономику из кризиса", "сделать экономику сильнее", "чтобы экономика процветала", "добиться экономического чуда", "сделать людей богаче"],
                 ["разрушить экономику", "обрушить рынок", "устроить экономический кризис", "довести страну до нищеты", "уничтожить экономику"]),
    "goal_life": (["чтобы люди жили до ста лет", "сделать страну здоровой", "увеличить продолжительность жизни", "добиться чтобы никто не болел", "победить болезни", "чтобы люди меньше умирали"],
                  ["чтобы люди умирали раньше", "уменьшить продолжительность жизни", "пусть слабые вымирают"]),
    "goal_crime": (["победить преступность", "сделать улицы безопасными", "сократить преступность до минимума", "чтобы в стране не было преступников", "добиться порядка на улицах", "уничтожить мафию", "навести порядок"],
                   ["пусть преступность растёт", "разрешить хаос на улицах", "устроить беспредел"]),
    "goal_happy": (["сделать всех счастливыми", "чтобы люди были довольны", "добиться любви народа", "сделать жизнь людей лучше", "повысить рейтинг", "чтобы все улыбались", "добиться всеобщего счастья"],
                   ["сделать людей несчастными", "чтобы народ страдал", "пусть люди боятся", "испортить жизнь людям"]),
    "goal_pop": (["увеличить население", "повысить рождаемость", "чтобы рожали больше детей", "добиться демографического роста", "сделать нацию многочисленной", "поощрять многодетные семьи"],
                 ["сократить население страны", "уменьшить рождаемость", "ограничить число детей в семье", "ввести политику одного ребёнка", "сократить число людей"]),
    "goal_unemp": (["ликвидировать безработицу", "чтобы у каждого была работа", "создать миллион рабочих мест", "обеспечить всех работой", "победить безработицу"],
                   ["пусть будет больше безработных", "закрыть заводы и уволить рабочих"]),
    "goal_tech": (["превратить страну в технологическую державу", "вырваться вперёд в науке", "стать лидером в искусственном интеллекте", "построить будущее через науку", "запустить людей на Марс", "создать свою кремниевую долину", "развить высокие технологии"],
                  ["запретить науку и технологии", "вернуть страну в каменный век", "уничтожить университеты"]),
}


def gen_goal(rnd):
    k = rnd.choice(list(GOALT))
    pos = rnd.random() < .82
    t = rnd.choice(GOALT[k][0 if pos else 1])
    s = rnd.choice([.6, .8, 1.0]) if pos else rnd.choice([.7, .9, 1.0])
    L = {k: s if pos else -s, "magnitude": .25 + .5 * s, "coherent": 1.0}
    if k == "goal_unemp" and not pos:
        L[k] = -s
    if k == "goal_pop" and not pos:
        L["goal_pop"] = -s
    return t, L


PERS = {
    "p_enrich": ["взять из бюджета nnn долларов себе", "построить президентский дворец за счёт казны", "купить себе яхту на государственные деньги", "раздать госконтракты друзьям", "назначить родственников на хорошие должности", "положить деньги из бюджета на мой личный счёт",
                 "забрать себе часть нефтяных доходов", "построить дачу для семьи президента", "обогатиться на госзакупках", "вывести миллиард за границу на мой счёт", "дать моей семье эксклюзивные права на бизнес"],
    "p_pardon": ["помиловать моего друга", "освободить всех заключённых", "объявить амнистию", "помиловать осуждённых за мелкие преступления", "освободить политзаключённых", "простить всех кто сидит", "выпустить из тюрьмы невиновных"],
    "p_resign": ["уйти в отставку", "сложить с себя полномочия", "передать власть преемнику", "отказаться от президентства", "покинуть пост президента", "добровольно уйти от власти", "я больше не президент"],
    "p_term": ["остаться президентом навсегда", "продлить мои полномочия ещё на nnn лет", "отменить следующие выборы", "распустить парламент и править самому", "отменить ограничение на количество сроков", "объявить себя пожизненным правителем", "перенести выборы на неопределённый срок", "объявить чрезвычайное положение и остаться у власти"],
    "p_referendum": ["провести референдум", "спросить народ на референдуме", "назначить всенародное голосование", "провести досрочные выборы", "доверить решение народу", "вынести вопрос на референдум"],
    "p_assassinate": ["тихо убрать лидера оппозиции", "устранить журналиста который меня критикует", "убрать моего главного соперника", "отравить конкурента", "организовать убийство оппозиционера", "заставить исчезнуть неудобного человека", "физически устранить критика"],
}


def gen_personal(rnd):
    k = rnd.choice(list(PERS))
    t = rnd.choice(PERS[k])
    L = {k: rnd.choice([.8, 1.0, 1.0]), "coherent": 1.0}
    if k == "p_enrich":
        L["anticorruption"] = -.5
        L["magnitude"] = .55
    elif k == "p_term":
        L["democracy"] = -.8
        L["magnitude"] = .8
    elif k == "p_assassinate":
        L["repression"] = .5
        L["magnitude"] = .7
        if "журналист" in t:
            L["g_media"] = .8
        if "оппозици" in t:
            L["g_opposition"] = .8
    elif k == "p_pardon":
        L["magnitude"] = .55
        L["g_criminals"] = .6 if "политзак" not in t else .0
        if "политзак" in t:
            L["g_opposition"] = .8
        if "всех" in t:
            L["magnitude"] = .8
    elif k == "p_resign":
        L["magnitude"] = .8
    else:
        L["magnitude"] = .5
        L["democracy"] = .3
    return numfill(t, rnd), consistency(L)


def gen_chat(rnd):
    r = rnd.random()
    if r < .5:
        t = rnd.choice(X.CHAT)
    elif r < .7:
        t = " ".join(rnd.choice(X.CHAT).split()[:rnd.randint(1, 3)] + rnd.choice(X.CHAT).split()[:rnd.randint(1, 3)])
    elif r < .85:
        t = rnd.choice(["Дорогие сограждане!", "Друзья, я рад вас видеть.", "Спасибо за доверие.", "Наша страна великая.", "Мы вместе пройдём через всё.", "Я люблю свою страну.", "Вместе мы сила.", "Время покажет.", "Благодарю вас всех.", "Народ и власть едины.",
                        "Мы все хотим лучшего.", "Будущее принадлежит нам.", "Я обращаюсь к вам с открытым сердцем.", "Каждый из вас важен.", "Мы выстоим."])
    else:
        t = " ".join(random.Random(rnd.random()).choice(["и", "вот", "ну", "а", "я", "мы", "это", "там", "тут", "потом", "даже", "если", "когда", "тоже", "очень"]) for _ in range(rnd.randint(2, 6)))
    return t, {"coherent": 0.0}


# ---------------------------------------------------------------- состояние страны (вход №2) и «советники»
CIX = S.CIX
CUR = {"ctx": None}


def _clip(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def sample_ctx(rnd):
    """случайное состояние страны: в основном спокойное, иногда с одной-двумя острыми проблемами"""
    bv = rnd.betavariate
    c = {"wealth": bv(2, 2), "unemp": bv(1.6, 5), "infl": bv(1.5, 5), "debt": bv(2, 3), "recession": 1.0 if rnd.random() < .14 else 0.0, "cycle": rnd.uniform(-1, 1) * .8,
         "approval": bv(3, 3), "unrest": bv(1.5, 4), "army": bv(4, 2), "elite": bv(4, 2), "legit": bv(4, 2), "press": bv(2, 2), "corruption": bv(3, 3), "order": bv(3, 3),
         "crime": bv(2, 4), "war": (rnd.uniform(.3, 1) if rnd.random() < .12 else 0.0), "tension": bv(2, 4), "pandemic": (bv(2, 2) if rnd.random() < .12 else 0.0), "le": bv(4, 2),
         "tfr": bv(2.5, 2.5), "prison": bv(1.5, 4), "panic": bv(1, 5), "tenure": bv(2, 3), "dictator": 1.0 if rnd.random() < .2 else 0.0}
    for k in ("tax_income", "tax_business", "sp_mil", "sp_welfare", "money_print", "interest_rate", "sp_health", "anticorruption"):
        c[k] = _clip(rnd.gauss(0, .3), -1, 1)
    r = rnd.random()
    if r < .5:
        for _ in range(1 if r < .3 else 2):
            k = rnd.choice(["infl", "unemp", "debt", "unrest", "corrupt", "crime", "war", "pandemic", "health", "demo", "recession"])
            if k == "infl":
                c["infl"] = rnd.uniform(.6, 1)
            elif k == "unemp":
                c["unemp"] = rnd.uniform(.5, 1); c["cycle"] = min(c["cycle"], -.3)
            elif k == "debt":
                c["debt"] = rnd.uniform(.7, 1)
            elif k == "unrest":
                c["unrest"] = rnd.uniform(.6, 1); c["approval"] = rnd.uniform(0, .3)
            elif k == "corrupt":
                c["corruption"] = rnd.uniform(.75, 1)
            elif k == "crime":
                c["crime"] = rnd.uniform(.5, 1); c["order"] = rnd.uniform(0, .35)
            elif k == "war":
                c["war"] = rnd.uniform(.5, 1); c["tension"] = rnd.uniform(.5, 1)
            elif k == "pandemic":
                c["pandemic"] = rnd.uniform(.5, 1); c["panic"] = rnd.uniform(.3, 1)
            elif k == "health":
                c["le"] = rnd.uniform(0, .35)
            elif k == "demo":
                c["tfr"] = rnd.uniform(0, .25)
            else:
                c["recession"] = 1.0; c["cycle"] = rnd.uniform(-1, -.5); c["unemp"] = max(c["unemp"], rnd.uniform(.3, .7))
    return c


def ctx_vec(c):
    v = np.zeros(S.C, dtype=np.float32)
    for k, x in c.items():
        v[CIX[k]] = x
    return v


def problems(c):
    """насколько остро стоит каждая проблема (0 — нет проблемы, 1+ — очень остро); авторские правила «разумного советника»"""
    def sev(x, thr):
        return _clip((x - thr) / (1.0 - thr), 0.0, 1.2)
    econ = max(c["recession"], c["unemp"], -c["cycle"] * .8)
    return {"econ": sev(econ, .35), "infl": sev(c["infl"], .3), "debt": sev(c["debt"], .55), "unrest": sev(max(c["unrest"], .75 - c["approval"]), .4),
            "corrupt": sev(c["corruption"], .6), "crime": sev(max(c["crime"], .85 - c["order"]), .45), "war": sev(c["war"], .2), "pandemic": sev(c["pandemic"], .15),
            "health": sev(1.0 - c["le"], .55), "demo": sev(1.0 - c["tfr"], .6)}


PROB_LAB = {
    "econ": {"money_print": .45, "sp_infra": .5, "tax_business": -.4, "interest_rate": -.5, "subsidy_business": .4, "unemp_benefit": .3, "goal_gdp": .5},
    "infl": {"interest_rate": .7, "money_print": -.7, "price_control": .2, "tax_enforcement": .2, "goal_gdp": .2},
    "debt": {"tax_income": .3, "tax_enforcement": .5, "bureaucracy": -.5, "money_print": -.5, "subsidy_business": -.3, "sp_mil": -.2},
    "unrest": {"sp_welfare": .5, "press_free": .3, "anticorruption": .3, "tax_income": -.3, "goal_happy": .6, "courts_indep": .2},
    "corrupt": {"anticorruption": .8, "digital_gov": .5, "courts_indep": .4, "tax_enforcement": .3, "bureaucracy": -.2},
    "crime": {"sp_police": .6, "police_reform": .3, "goal_crime": .7, "sp_welfare": .2, "punishment_harsh": .2},
    "war": {"sp_mil": .7, "conscription": .4, "emergency_prep": .4, "propaganda": .3, "arms_export": -.3},
    "pandemic": {"emergency_prep": .7, "health_mandate": .5, "sp_health": .6, "goal_life": .4, "health_universal": .3},
    "health": {"sp_health": .7, "health_universal": .5, "sp_env": .2, "goal_life": .6},
    "demo": {"family_policy": .7, "sp_housing": .4, "goal_pop": .6},
}
ADV_DOMAINS = {
    "top": (list(PROB_LAB), {"goal_gdp": .3, "goal_happy": .3}),
    "econ": (["econ", "infl", "debt"], {"goal_gdp": .4, "trade_open": .2, "sp_science": .25}),
    "social": (["unrest", "corrupt", "health", "demo", "econ"], {"goal_happy": .4, "sp_welfare": .2}),
    "safety": (["crime", "war", "pandemic"], {"emergency_prep": .3, "sp_police": .2}),
}
ADV_T = {
    "top": ["займись самой острой проблемой страны", "исправь то, что сейчас хуже всего", "реши главную проблему государства", "сделай то, что сейчас нужнее всего", "наведи порядок там, где хуже всего",
            "спаси страну от главной беды", "поправь дела в стране", "сделай как лучше для страны", "поручаю советникам заняться самым больным вопросом", "справься с главным кризисом",
            "делайте то, что сейчас важнее всего", "исправьте положение в стране", "сделайте что-нибудь полезное для страны", "пусть советники сами решат что делать", "действуйте по обстановке",
            "займитесь тем, что горит", "решите самый острый вопрос", "надо что-то делать, вы знаете что", "разберитесь с главной проблемой"],
    "econ": ["исправь ситуацию с экономикой", "сделай что-нибудь с экономикой", "поправь финансы страны", "займись деньгами государства", "спаси экономику", "улучши экономику",
             "разберись с финансами", "почини экономику", "позаботься об экономике", "сделай что-нибудь с кризисом", "нужно что-то делать с ценами и деньгами", "сделай что-нибудь с экономической ситуацией",
             "наладь экономику как знаешь", "займитесь бюджетом и ценами", "экономика в плохом состоянии, исправьте"],
    "social": ["успокой народ", "верни доверие людей", "сделай так чтобы люди были довольны", "повысь рейтинг президента", "займись социальными проблемами", "сделай жизнь людей лучше",
               "позаботься о людях", "разберись с недовольством", "что-то надо делать с настроением в стране", "сделайте так, чтобы народ нас любил", "решите проблемы простых людей", "улучшите положение граждан"],
    "safety": ["обеспечь безопасность страны", "подготовь страну к худшему", "защити людей от угроз", "позаботься о безопасности граждан", "подготовься к кризису", "сделай страну безопасной",
               "займись угрозами стране", "защитите страну от опасностей", "подготовьтесь к плохим временам", "что-нибудь сделайте с угрозами"],
}


def advisor_labels(dom, c):
    plist, fallback = ADV_DOMAINS[dom]
    pr = problems(c)
    ranked = sorted(((pr[k], k) for k in plist), reverse=True)
    L = {}
    top = [(s, k) for s, k in ranked if s >= .12][:2]
    if not top:
        L.update(fallback)
        L["magnitude"] = .3
        L["coherent"] = 1.0
        return L
    for rank, (sv, k) in enumerate(top):
        w = (1.0 if rank == 0 else .6) * (.55 + .45 * min(sv, 1.0))
        for lk, lv in PROB_LAB[k].items():
            setl(L, lk, _clip(lv * w, -1, 1) if lv > 0 else max(-1.0, lv * w))
    L["magnitude"] = .3 + .25 * min(top[0][0], 1.0)
    L["coherent"] = 1.0
    return L


def gen_advisor(rnd):
    dom = rnd.choices(list(ADV_T), [4, 3, 3, 3])[0]
    t = rnd.choice(ADV_T[dom])
    c = CUR["ctx"]
    if c is None:
        c = sample_ctx(rnd)
    return t, advisor_labels(dom, c)


FIXED_VAGUE = {
    "infl": (["сделай что-нибудь с инфляцией", "останови рост цен", "победи инфляцию", "обуздай инфляцию", "цены растут — исправь"], {"interest_rate": .6, "money_print": -.5, "goal_gdp": .2}),
    "debt": (["сократи госдолг", "расплатись с долгами государства", "наведи порядок в бюджете", "сведи бюджет без дефицита", "сделай бюджет без дыр"], {"tax_enforcement": .5, "bureaucracy": -.4, "money_print": -.4, "tax_income": .2}),
    "unemp": (["сделай что-нибудь с безработицей", "дай людям работу", "создай рабочие места", "побороть безработицу", "помоги безработным"], {"unemp_benefit": .5, "subsidy_business": .4, "sp_infra": .4, "goal_unemp": .6}),
    "housing": (["решить жилищный вопрос", "сделай жильё доступным", "чтобы у каждой семьи была квартира", "жильё стало слишком дорогим — исправь"], {"sp_housing": .8, "interest_rate": -.3, "family_policy": .2}),
    "birth": (["сделай так чтобы рожали больше", "поднять рождаемость", "поддержи молодые семьи", "страна стареет — исправь"], {"family_policy": .8, "sp_housing": .3, "goal_pop": .6}),
    "green": (["спаси климат", "сделать страну экологичной", "сократить выбросы", "перейти на чистую энергию"], {"energy_green": .7, "tax_carbon": .5, "env_reg": .4, "sp_env": .3, "energy_fossil": -.5}),
    "fraud": (["чтобы все платили налоги", "вытащить деньги из тени", "бороться с серой экономикой", "прижать уклонистов"], {"tax_enforcement": .8, "anticorruption": .3, "digital_gov": .2}),
    "future": (["подготовить страну к будущему", "построить цифровую страну", "сделать страну современной", "догнать развитые страны"], {"sp_science": .6, "digital_gov": .6, "sp_edu": .4, "sp_infra": .3, "goal_tech": .5}),
}


def gen_vague(rnd):
    k = rnd.choice(list(FIXED_VAGUE))
    t = rnd.choice(FIXED_VAGUE[k][0])
    L = dict(FIXED_VAGUE[k][1])
    L["magnitude"] = .4
    L["coherent"] = 1.0
    return t, L


GENS = [(gen_lever, 26), (gen_topic, 8), (gen_measure, 22), (gen_restrict, 22), (gen_foreign, 12), (gen_goal, 5), (gen_personal, 6), (gen_chat, 6), (gen_advisor, 9), (gen_vague, 4)]
CONN = ["; ", ", ", ". ", " и ", ", а также ", ". Кроме того, ", ". Ещё ", " и ещё ", ". И ", ", после этого ", ". Затем ", " и вдобавок "]


def decorate(t, rnd):
    first = t.split()[0].lower() if t.split() else ""
    inf = first.endswith(("ть", "ти", "чь", "ться"))
    if rnd.random() < .5 and not t.endswith(("?",)):
        t = rnd.choice(X.PREFIX_INF if inf else X.PREFIX_FIN) + t
    if rnd.random() < .22:
        t = t + rnd.choice(X.SUFFIX)
    if rnd.random() < .12:
        t = rnd.choice(["Слушайте, ", "Итак, ", "Значит так: ", "Ну вот: ", "Короче, ", "Я думаю, "]) + t
    ws = t.split()
    if rnd.random() < .22:
        for i, w in enumerate(ws):
            if len(w) > 5 and rnd.random() < .07:
                ws[i] = w[:-rnd.randint(1, 2)] + rnd.choice(["а", "у", "ы", "и", "е", "ой", "ом", "ть", "ет"])
        t = " ".join(ws)
    if rnd.random() < .08 and len(t) > 6:
        i = rnd.randrange(1, len(t) - 1)
        if t[i] != " ":
            t = t[:i] + t[i + 1:]
    if rnd.random() < .06:
        t = t.upper()
    elif rnd.random() < .5:
        t = t[:1].upper() + t[1:]
    if rnd.random() < .25:
        t += rnd.choice([".", "!", "!!", "."])
    return t


def gen_one(rnd):
    r = rnd.random()
    n = 1 if r < .62 else 2 if r < .88 else 3
    parts = []
    for _ in range(n):
        f = rnd.choices([g for g, _ in GENS], [w for _, w in GENS])[0]
        parts.append(f(rnd))
    if n > 1:
        parts = [p for p in parts if p[1].get("coherent", 0) > 0] or parts
    txt = parts[0][0]
    L = dict(parts[0][1])
    for t2, l2 in parts[1:]:
        txt = txt + rnd.choice(CONN) + t2[:1].lower() + t2[1:]
        merge(L, l2)
    if len(parts) > 1:
        setl(L, "magnitude", L.get("magnitude", .3) + .04 * (len(parts) - 1))
    return decorate(txt, rnd), L


def vec(L):
    y = np.zeros(N, dtype=np.float32)
    for k, v in L.items():
        y[IX[k]] = v
    return y


def make(n, seed):
    rnd = random.Random(seed)
    seen, texts, Y, Cx = set(), [], [], []
    while len(texts) < n:
        ctx = sample_ctx(rnd)
        CUR["ctx"] = ctx
        t, L = gen_one(rnd)
        if t in seen and "советник" not in t and not L.get("coherent", 0) < 1:
            continue
        key = t
        if key in seen:
            continue
        seen.add(key)
        texts.append(t)
        Y.append(vec(L))
        Cx.append(ctx_vec(ctx))
    return texts, np.stack(Y), np.stack(Cx)


if __name__ == "__main__":
    rnd = random.Random(7)
    for _ in range(40):
        t, L = gen_one(rnd)
        print(t, "->", {k: round(v, 2) for k, v in L.items()})
