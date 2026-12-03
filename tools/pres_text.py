"""Разбор текста указа: общая часть обучения (Python) и игры (scripts/pres_nn.gd — зеркальная копия, ПАРИТЕТ проверяется tools/qa_pres.gd).

Текст -> слова (norm) -> числа-слова в числа -> число заменяется токеном-«корзиной» n0..n9 -> названия стран заменяются на «ccc»
-> лемматизация глаголов (как в nn.gd) -> хэш-признаки + 128 плотных чисел (векторы слов Navec).
Точные числа и страны сеть не угадывает: их достаёт parse_numbers / countries_in (в игре), а сеть видит «корзину» числа
(возраст 20 -> n3, 16 -> n2, 65 -> n7) и факт «здесь страна».
"""
import json, math, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data")
sys.path.insert(0, HERE)
import numpy as np
import train_nn as T

D = 4096
MOD = 1000003
STEM = 5

UNITS = {}
for _v, _forms in [
    (0, "ноль нуля нулю"), (2, "два две двух двум двумя"), (3, "три трех трем тремя"), (4, "четыре четырех четырем четырьмя"),
    (5, "пять пяти пятью"), (6, "шесть шести шестью"), (7, "семь семи семью"), (8, "восемь восьми восемью"), (9, "девять девяти девятью"),
    (10, "десять десяти десятью"), (11, "одиннадцать одиннадцати"), (12, "двенадцать двенадцати"), (13, "тринадцать тринадцати"),
    (14, "четырнадцать четырнадцати"), (15, "пятнадцать пятнадцати"), (16, "шестнадцать шестнадцати"), (17, "семнадцать семнадцати"),
    (18, "восемнадцать восемнадцати"), (19, "девятнадцать девятнадцати"), (20, "двадцать двадцати"), (30, "тридцать тридцати"),
    (40, "сорок сорока"), (50, "пятьдесят пятидесяти"), (60, "шестьдесят шестидесяти"), (70, "семьдесят семидесяти"),
    (80, "восемьдесят восьмидесяти"), (90, "девяносто девяноста"), (100, "сто ста"), (200, "двести двухсот"), (300, "триста трехсот"),
    (400, "четыреста четырехсот"), (500, "пятьсот пятисот"), (600, "шестьсот шестисот"), (700, "семьсот семисот"),
    (800, "восемьсот восьмисот"), (900, "девятьсот девятисот")]:
    for _f in _forms.split():
        UNITS[_f] = _v
MULT = {"тысяча": 1000, "тысячу": 1000, "тысячи": 1000, "тысяч": 1000, "тыс": 1000, "миллион": 10 ** 6, "миллиона": 10 ** 6, "миллионов": 10 ** 6, "млн": 10 ** 6,
        "миллиард": 10 ** 9, "миллиарда": 10 ** 9, "миллиардов": 10 ** 9, "млрд": 10 ** 9}


def norm(text):
    t = text.lower().replace("ё", "е").replace("%", " процентов ").replace("$", " долларов ")
    for _ in range(3):
        t = re.sub(r"(\d)[ ,](\d{3})(?!\d)", r"\1\2", t)
    t = re.sub(r"[^0-9a-zа-я]+", " ", t)
    return t.strip()


def number_spans(words):
    """[(start, end, value)] — числа цифрами и словами (двадцать пять, три тысячи)"""
    res = []
    i = 0
    n = len(words)
    while i < n:
        w = words[i]
        if w.isdigit():
            v = float(w)
            j = i + 1
            if j < n and words[j] in MULT:
                v *= MULT[words[j]]
                j += 1
            res.append((i, j, v))
            i = j
            continue
        if w in UNITS or w in MULT:
            total, cur, last, lastm, j = 0.0, 0.0, 10 ** 12, 10 ** 12, i
            while j < n:
                x = words[j]
                if x in UNITS:
                    key = max(UNITS[x], 1)
                    if key >= last:
                        break
                    cur += UNITS[x]
                    last = key
                    j += 1
                elif x in MULT:
                    m = MULT[x]
                    if m >= lastm:
                        break
                    total += (cur if cur else 1) * m
                    cur = 0.0
                    last = 10 ** 12
                    lastm = m
                    j += 1
                else:
                    break
            if j > i:
                res.append((i, j, total + cur))
                i = j
                continue
        i += 1
    return res


def bucket(v):
    for k, hi in enumerate((10, 14, 18, 25, 35, 50, 65, 100, 1000)):
        if v < hi:
            return k
    return 9


class Countries:
    def __init__(self):
        cs = json.load(open(os.path.join(DATA, "countries.json"), encoding="utf-8"))
        al = json.load(open(os.path.join(DATA, "pres_aliases.json"), encoding="utf-8"))
        self.entries = []   # (iso, [слова])
        for c in cs:
            self.entries.append((c["iso"], [w for w in norm(c["ru"]).split() if len(w) >= 3]))
        for name, iso in al.items():
            self.entries.append((iso, [w for w in norm(name).split() if len(w) >= 3]))
        self.by3 = {}
        for ei, (iso, ws) in enumerate(self.entries):
            for r in ws:
                self.by3.setdefault(r[:3], []).append((ei, r))

    @staticmethod
    def hit(w2, r):
        if abs(len(w2) - len(r)) > 3:
            return 0.0
        cp = 0
        while cp < min(len(w2), len(r)) and w2[cp] == r[cp]:
            cp += 1
        adj = len(r) >= 5 and r.endswith(("ая", "яя", "ый", "ий", "ой"))
        need = min(len(r), max(3 if adj else 4, len(r) - 3))
        if cp >= need and cp >= len(w2) - 3:
            return cp + 1.0 / (1.0 + abs(len(w2) - len(r)))
        return 0.0

    def find(self, words):
        """-> (маска слов-стран, список ISO в порядке появления)"""
        cand = {}
        for pos, w in enumerate(words):
            if len(w) < 3 or w[0].isdigit():
                continue
            for ei, r in self.by3.get(w[:3], ()):
                h = self.hit(w, r)
                if h > 0:
                    cand.setdefault(ei, {})
                    if r not in cand[ei] or cand[ei][r][0] < h:
                        cand[ei][r] = (h, pos)
        good = []
        for ei, d in cand.items():
            ws = self.entries[ei][1]
            if ws and all(r in d for r in ws):
                good.append((sum(d[r][0] for r in ws), ei, [d[r][1] for r in ws]))
        good.sort(key=lambda x: (-x[0], x[1]))
        mask = [False] * len(words)
        found = []
        for tot, ei, poss in good:
            if any(mask[p] for p in poss):
                continue
            for p in poss:
                mask[p] = True
            found.append((min(poss), self.entries[ei][0]))
        found.sort()
        return mask, [iso for _, iso in found]


_C = None


def countries():
    global _C
    if _C is None:
        _C = Countries()
    return _C


NEGATORS = {"не", "нет", "без", "нельзя", "никогда", "ни", "никто", "никого"}
BREAKERS = {"а", "но", "и", "что", "кто", "если", "чтобы", "зато", "однако", "да"}


def tokens(text):
    """-> (токены для сети, ISO стран, числа)"""
    words = norm(text).split()
    nums = number_spans(words)
    out_words = list(words)
    for s, e, v in nums:
        out_words[s] = "n%d" % bucket(v)
        for k in range(s + 1, e):
            out_words[k] = ""
    words2 = [w for w in out_words if w != ""]
    mask, isos = countries().find(words2)
    toks = []
    known = T.emb().w2r
    for w, m in zip(words2, mask):
        if m:
            if not toks or toks[-1] != "ccc":
                toks.append("ccc")
        elif len(w) == 2 and w[0] == "n" and w[1].isdigit():
            toks.append(w)
        else:
            toks.append(T.lemma(w, known))
    return toks, isos, [v for _, _, v in nums]


DIR_UP = ["повыс", "повыш", "увели", "подня", "подни", "усили", "усиле", "расши", "нарас", "добав", "развив", "развит", "вырас", "больше", "расти", "введ", "ввест", "вводи", "ввож", "построи",
          "создат", "создам", "создад", "запуст", "дать", "дайте", "даю", "дам", "выдел", "вложи", "инвест", "поддерж", "улучш", "поощр", "стимул", "разреш", "откро", "откры", "прибав", "утрои", "удво", "ужесто", "усугуб", "обостр", "наращ", "активиз", "постро", "запущ", "вложу", "вложим"]
DIR_DOWN = ["сниз", "снижа", "умень", "сокра", "урез", "ослаб", "огранич", "пониз", "отмен", "убра", "убир", "ликвид", "упразд", "меньше", "долой", "прекра", "запрет", "запрещ", "закры", "закро", "заблок", "отключ",
            "лиш", "отказ", "сверн", "обреза", "обреж", "сэконо", "эконом", "отнят", "отобр", "изъят", "уничт", "разруш", "перест", "хватит", "смягч", "облегч", "либерализ", "прикры", "свора", "сниж", "пониж", "убер", "уреж", "отним", "изым"]


def special(w):
    return w == "ccc" or (len(w) == 2 and w[0] == "n" and w[1].isdigit())


def hs(s, salt):
    h = 5381
    for ch in s:
        h = (h * 33 + ord(ch)) % MOD
    return (h + salt * 104729) % D


def feats(tok):
    idx = []
    for w in tok:
        idx.append(hs("w" + w, 1))
        if special(w):
            continue
        pw = "<" + w + ">"
        for n, salt in ((3, 3), (4, 4), (5, 6)):
            for i in range(len(pw) - n + 1):
                idx.append(hs(pw[i:i + n], salt))
        for n, salt in ((4, 7), (5, 8), (6, 9)):
            if len(w) >= n:
                idx.append(hs("^" + w[:n], salt))
    st = [w if special(w) else w[:STEM] for w in tok]
    for i in range(len(tok) - 1):
        idx.append(hs(tok[i] + " " + tok[i + 1], 5))
        idx.append(hs(st[i] + " " + st[i + 1], 10))
        if i + 2 < len(tok):
            idx.append(hs(st[i] + " " + st[i + 1] + " " + st[i + 2], 11))
            idx.append(hs(st[i] + " _ " + st[i + 2], 13))
    neg_left = 0
    for i, w in enumerate(tok):
        if w in NEGATORS:
            neg_left = 3
            continue
        if w in BREAKERS:
            neg_left = 0
        if neg_left > 0:
            idx.append(hs("neg" + w, 12))
            idx.append(hs("neg" + st[i], 14))
            neg_left -= 1
    if tok:
        idx.append(hs("first" + st[0], 15))
    # направление изменения (повысить/снизить) × предмет: превращает «знак × объект» в линейный признак
    E_ = T.emb()
    dirs = []
    for i, w in enumerate(tok):
        if special(w):
            continue
        d = 1 if w.startswith(tuple(DIR_UP)) else -1 if w.startswith(tuple(DIR_DOWN)) else 0
        if d:
            if any(tok[k] in NEGATORS for k in range(max(0, i - 2), i)):
                d = -d
            dirs.append((i, d))
    dset = {i for i, _ in dirs}
    for n, (i, d) in enumerate(dirs):
        lo = max(0, i - 3, dirs[n - 1][0] + 1 if n else 0)
        hi = min(len(tok), i + 9, dirs[n + 1][0] if n + 1 < len(dirs) else len(tok))
        tag = "U" if d > 0 else "D"
        for j in range(lo, hi):
            if j == i or j in dset or special(tok[j]) or len(tok[j]) < 4 or tok[j] in E_.stop:
                continue
            idx.append(hs(("b" if j < i else "a") + tag + st[j], 17 if j < i else 16))
        idx.append(hs("dir" + tag, 18))
    return idx


def dense(tok):
    E = T.emb()
    rows = []
    for w in tok:
        if special(w) or w in E.stop:
            continue
        r = E.row(w)
        if r is not None:
            rows.append(r)
    if not rows:
        return np.zeros(2 * E.dim, dtype=np.float32)
    m = E.V[rows]
    return np.concatenate([m.mean(0), m.max(0)]).astype(np.float32)


def encode(text):
    tok, _, _ = tokens(text)
    return feats(tok), dense(tok)
