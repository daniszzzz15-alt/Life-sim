#!/usr/bin/env python3
"""Каталог действий + обучение нейросети «понимания действий» (версия 2).

Источники:  tools/lexicon_base.txt, tools/lexicon.txt  — отдельные действия;
            tools/grammar.txt                          — шаблоны «глагол + объект» (тысячи фраз);
            data/countries.json                        — поездки в любую страну мира;
            tools/eval_set.txt                         — независимый тест (в обучении НЕ участвует).
Результат:  data/nn_weights.bin + data/nn_meta.json    — веса и служебные данные сети,
            data/phrases.json                          — каталог для распознавания и подсказок в игре.

Вход сети: текст -> хэш-признаки (слова, символьные 3-5-граммы, префиксы слов, биграммы) -> 2048 -> tanh(HID) -> 20 чисел (0..1).
Эти 20 чисел — «вектор действия» (насилие, незаконность, риск, усилие, заметность, доход, расход, доброта, враждебность,
обучение, здоровье, веселье, техника, творчество, тело, бизнес, вещества, политика, медицина, нереальность).

Запуск:   python3 tools/train_nn.py            # финальное обучение на всём каталоге + экспорт
          python3 tools/train_nn.py --eval     # честная проверка: часть действий скрыта от обучения целиком
"""
import argparse, glob, json, math, os, random, re, struct, sys, time
import numpy as np
import scipy.sparse as sp

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data")
AK = ["H", "IL", "RK", "EF", "VIS", "GAIN", "COST", "KIND", "HOST", "LRN", "HEA", "FUN", "TEC", "CRE", "PHY", "BIZ",
      "SUB", "POL", "MED", "ABS"]
K = len(AK)
IX = {k: i for i, k in enumerate(AK)}
D = 2048
MOD = 1000003
STEM = 5

# ------------------------------------------------------------------ текст и признаки (ДОЛЖНЫ совпадать с scripts/nn.gd)



# Объединяем близкие названия категорий для окна «Идеи»
CAT_MERGE = {
    "Быт и дом": "Еда и быт", "Деньги и финансы": "Деньги и бизнес", "Покупки": "Деньги и бизнес",
    "Добро": "Добро и помощь", "Добро и благотворительность": "Добро и помощь", "Добро и отношения": "Добро и помощь",
    "Здоровье и медицина": "Тело и здоровье", "Здоровье и самочувствие": "Тело и здоровье", "Спорт и тело": "Тело и здоровье",
    "Конфликты и антисоциальное поведение": "Конфликты",
    "Невозможное и странное (игра реагирует, но ничего не выходит)": "Невозможное",
    "Учёба и наука": "Наука и медицина", "Школа и учёба": "Образование",
    "Отношения": "Отношения и семья", "Отношения и общение": "Отношения и семья",
    "Преступления": "Преступления и насилие", "Насилие и катастрофы": "Преступления и насилие",
    "Работа": "Работа и карьера", "Творчество": "Музыка и творчество",
    "Техника и IT": "Интернет и технологии", "Досуг": "Хобби и досуг", "Хобби, игры и развлечения": "Хобби и досуг",
}

def norm(text):
    t = text.lower().replace("ё", "е")
    return re.sub(r"[^0-9a-zа-я]+", " ", t).strip()


def h_str(s, salt):
    h = 5381
    for ch in s:
        h = (h * 33 + ord(ch)) % MOD
    return (h + salt * 104729) % D


LEMMA_RULES = [("лись", "ться"), ("лась", "ться"), ("лся", "ться"), ("ла", "ть"), ("ли", "ть"), ("ло", "ть"), ("л", "ть"),
               ("ает", "ать"), ("ают", "ать"), ("аю", "ать"), ("яет", "ять"), ("яют", "ять"), ("яю", "ять"), ("ит", "ить"),
               ("ишь", "ить")]


def lemma(w, known):
    """грубая «лемматизация» глаголов: написал -> написать (только если такая форма есть в таблице слов)"""
    for suf, rep in LEMMA_RULES:
        if w.endswith(suf) and len(w) - len(suf) >= 3:
            c = w[:-len(suf)] + rep
            if c in known:
                return c
            break
    return w


def prep(text):
    known = emb().w2r
    return [lemma(w, known) for w in norm(text).split()]


def feats(text):
    words = prep(text)
    idx = []
    for w in words:
        idx.append(h_str("w" + w, 1))
        pw = "<" + w + ">"
        for n, salt in ((3, 3), (4, 4), (5, 6)):
            for i in range(len(pw) - n + 1):
                idx.append(h_str(pw[i:i + n], salt))
        for n, salt in ((4, 7), (5, 8), (6, 9)):
            if len(w) >= n:
                idx.append(h_str("^" + w[:n], salt))
    for a, b in zip(words, words[1:]):
        idx.append(h_str(a + " " + b, 5))
        idx.append(h_str(a[:STEM] + " " + b[:STEM], 10))
    return idx


def stem(w):
    return w[:STEM]


class Emb:
    """Сжатые векторы слов (data/emb_*): слово -> строка таблицы; незнакомая форма -> по первым 5 буквам."""

    def __init__(self):
        meta = json.load(open(os.path.join(DATA, "emb_meta.json"), encoding="utf-8"))
        self.dim = meta["dim"]
        self.stop = set(meta["stop"])
        Q = np.fromfile(os.path.join(DATA, "emb_vec.bin"), dtype=np.int8).reshape(-1, self.dim)
        self.V = Q.astype(np.float32) * np.float32(meta["scale"])
        self.w2r, self.pref = {}, {}
        for line in open(os.path.join(DATA, "emb_words.txt"), encoding="utf-8"):
            w, r = line.split()
            r = int(r)
            self.w2r.setdefault(w, r)
            if len(w) >= STEM:
                self.pref.setdefault(w[:STEM], r)

    def row(self, w):
        r = self.w2r.get(w)
        if r is None and len(w) >= STEM:
            r = self.pref.get(w[:STEM])
        return r

    def dense(self, text):
        rows = [self.row(w) for w in prep(text) if w not in self.stop]
        rows = [r for r in rows if r is not None]
        if not rows:
            return np.zeros(2 * self.dim, dtype=np.float32)
        m = self.V[rows]
        return np.concatenate([m.mean(0), m.max(0)]).astype(np.float32)


EMB = None


def emb():
    global EMB
    if EMB is None:
        EMB = Emb()
    return EMB


# ------------------------------------------------------------------ разбор каталога
TOK = re.compile(r"^([A-Z]{1,4})([=+\-])(.+)$")


def parse_tokens(s):
    """'COST=.3 HEA-.2 id=pet note=Текст' -> (ops, extras)"""
    ops, extras = [], {}
    m = re.search(r"\b(note|msg)=(.*)$", s)
    if m:
        extras[m.group(1)] = m.group(2).strip()
        s = s[:m.start()]
    for t in s.split():
        mm = TOK.match(t)
        if mm and mm.group(1) in IX:
            ops.append((mm.group(1), mm.group(2), float(mm.group(3))))
        elif "=" in t:
            k, v = t.split("=", 1)
            extras[k] = v
    return ops, extras


def apply_ops(d, ops):
    d = dict(d)
    for k, op, v in ops:
        if op == "=":
            d[k] = v
        elif op == "+":
            d[k] = d.get(k, 0.0) + v
        else:
            d[k] = d.get(k, 0.0) - v
    return d


def to_vec(d):
    v = np.zeros(K, dtype=np.float32)
    for k, x in d.items():
        v[IX[k]] = (x + 1.0) / 2.0 if k == "HEA" else min(1.0, max(0.0, x))
    if "HEA" not in d:
        v[IX["HEA"]] = 0.5
    else:
        v[IX["HEA"]] = min(1.0, max(0.0, v[IX["HEA"]]))
    return v


def auto_cat(d):
    g = lambda k: d.get(k, 0.0)
    if g("ABS") >= .5: return "Невозможное"
    if g("IL") >= .6 or g("H") >= .5: return "Преступления и насилие"
    if g("HOST") >= .5: return "Конфликты"
    if g("SUB") >= .5: return "Вещества"
    if g("POL") >= .5: return "Политика и общество"
    if g("MED") >= .5: return "Здоровье и медицина"
    if g("TEC") >= .6: return "Техника и IT"
    if g("BIZ") >= .5 or g("GAIN") >= .5: return "Деньги и бизнес"
    if g("LRN") >= .5: return "Учёба и наука"
    if g("CRE") >= .6: return "Творчество"
    if g("PHY") >= .5: return "Спорт и тело"
    if g("KIND") >= .5: return "Добро и отношения"
    if g("FUN") >= .5: return "Досуг"
    return "Прочее"


def parse_spec(s):
    ops, extras = parse_tokens(s)
    return apply_ops({}, ops), extras


def load_lexicon(path, default_cat):
    out, cat = [], default_cat
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if not line.strip():
            continue
        if line.startswith("#"):
            c = line[1:].strip()
            if c == "@auto":
                cat = None
            elif c and not c.startswith(("Словарь", "Вектор", "HOST", "Параметры", "costx", "Основной")):
                cat = c
            continue
        if "||" not in line:
            continue
        seg = [x.strip() for x in line.split("||")]
        forms = [f.strip() for f in seg[0].split("|") if f.strip()]
        spec, extras = parse_spec(seg[1])
        for e in seg[2:]:
            _, ex = parse_tokens(e)
            extras.update(ex)
            if e.startswith("do=") or e.startswith("id=") or e.startswith("age="):
                pass
        out.append({"forms": forms, "spec": spec, "extras": extras, "cat": cat or auto_cat(spec), "src": "lex"})
    return out


def acc_name(name):
    def one(w):
        if w.isupper() or "-" in w or "’" in w or len(w) < 4:
            return w
        if w.endswith("ия"): return w[:-2] + "ию"
        if w.endswith("ья"): return w[:-2] + "ью"
        if w.endswith("ая"): return w[:-2] + "ую"
        if w.endswith("яя"): return w[:-2] + "юю"
        if w.endswith("я"): return w[:-1] + "ю"
        if w.endswith("а"): return w[:-1] + "у"
        return w
    return " ".join(one(w) for w in name.split())


def load_grammar(path):
    lists, tmpls, cur = {}, [], None
    mode = None
    for line in open(path, encoding="utf-8"):
        line = line.rstrip("\n")
        if not line.strip() or line.startswith("#"):
            continue
        if line.startswith("@list"):
            cur = line.split()[1]
            lists[cur] = []
            mode = "list"
            continue
        if line.startswith("@tmpl"):
            mode = "tmpl"
            continue
        if mode == "list":
            forms, _, tok = line.partition("~")
            ops, extras = parse_tokens(tok)
            lists[cur].append(([f.strip() for f in forms.split("|") if f.strip()], ops, extras))
        elif mode == "tmpl":
            seg = [x.strip() for x in line.split("||")]
            tf = [f.strip() for f in seg[0].split("|") if f.strip()]
            spec, extras = parse_spec(seg[1])
            cat = "Прочее"
            for e in seg[2:]:
                if e.startswith("cat="):
                    cat = e[4:]
                else:
                    _, ex = parse_tokens(e)
                    extras.update(ex)
            tmpls.append((tf, spec, extras, cat))
    out = []
    for tf, spec, extras, cat in tmpls:
        slot = re.search(r"\{(\w+)\}", tf[0]).group(1)
        for item_forms, ops, iex in lists[slot]:
            d = apply_ops(spec, ops)
            ex = dict(extras)
            ex.update(iex)
            for it in item_forms:
                out.append({"forms": [t.replace("{%s}" % slot, it) for t in tf], "spec": d, "extras": ex, "cat": cat, "src": "gram"})
    return out


def load_travel():
    import json as _j
    cs = _j.load(open(os.path.join(DATA, "countries.json"), encoding="utf-8"))
    out = []
    spec = {"COST": .6, "FUN": .9, "LRN": .3, "EF": .3}
    for c in cs:
        a = acc_name(c["ru"])
        out.append({"forms": ["поехать в " + a, "съездить в " + a, "полететь в " + a, "посетить " + a, "слетать в " + a],
                    "spec": spec, "extras": {"trip": c["iso"]}, "cat": "Путешествия", "src": "trip"})
    return out


def load_eval(path):
    rows = []
    for line in open(path, encoding="utf-8"):
        if "||" not in line or line.startswith("#"):
            continue
        t, s = line.split("||", 1)
        d, _ = parse_spec(s.strip())
        rows.append((t.strip(), to_vec(d)))
    return rows


def build_catalog():
    base = load_lexicon(os.path.join(HERE, "lexicon_base.txt"), None)
    lex = load_lexicon(os.path.join(HERE, "lexicon.txt"), "Прочее")
    lex += load_lexicon(os.path.join(HERE, "verbs.txt"), "Глаголы")
    gram = load_grammar(os.path.join(HERE, "grammar.txt"))
    trip = load_travel()
    v3 = []
    for fn in sorted(glob.glob(os.path.join(HERE, "lexicon_v3*.txt"))):
        v3 += load_lexicon(fn, "Прочее")
    cat = base + lex + gram + trip + v3      # позднее определение главнее: v3 — самое точное (с обработчиками id=…)
    for c in cat:
        c["vec"] = to_vec(c["spec"])
    # одна и та же формулировка не должна жить в двух действиях: оставляем в последнем (иначе игра может найти старое, без обработчика)
    owner = {}
    for i, c in enumerate(cat):
        for f in c["forms"]:
            owner[norm(f)] = i
    out = []
    for i, c in enumerate(cat):
        forms = [f for f in c["forms"] if owner[norm(f)] == i]
        if forms:
            c = dict(c)
            c["forms"] = forms
            out.append(c)
    # убираем дубли по первой форме (позднее определение главнее)
    seen = {}
    for c in out:
        seen[norm(c["forms"][0])] = c
    return list(seen.values())


# ------------------------------------------------------------------ обучающие данные
MODS = json.load(open(os.path.join(DATA, "modifiers.json"), encoding="utf-8"))
MOD_WORDS = [s for m in MODS["mods"] for s in m["s"] if not s.startswith("=")]
FILL = MODS["fillers"]
OBJ = ["маму", "папу", "брата", "друга", "учителя", "соседа", "начальника", "собаку", "сестру", "одноклассника", "прохожего",
       "коллегу", "бабушку", "девушку", "парня", "незнакомца", "в школе", "ночью", "с другом", "сегодня", "в городе",
       "для всех", "в одиночку", "вчера", "утром", "после работы", "на выходных", "дома", "на улице", "в парке"]
ENDS = ["", "а", "у", "ы", "и", "е", "ой", "ом", "ть", "л", "ла", "ет", "ют", "ать", "ил", "ила", "ю", "ешь", "ая", "ую", "ых", "ым", "ся", "ть"]


def augment(text, rnd, strong=True):
    ws = text.split()
    if strong:
        out = []
        for w in ws:
            if len(w) > 5 and rnd.random() < 0.5:
                w = w[:-rnd.randint(1, 3)] + rnd.choice(ENDS)
            out.append(w)
        ws = out
    t = " ".join(ws)
    r = rnd.random()
    if r < 0.18:
        t = rnd.choice(FILL) + " " + t
    elif r < 0.3:
        t = t + " " + rnd.choice(OBJ)
    elif r < 0.36:
        t = rnd.choice(MOD_WORDS) + " " + t
    if strong and rnd.random() < 0.12 and len(t) > 5:  # опечатка
        i = rnd.randrange(len(t))
        t = t[:i] + t[i + 1:]
    return t


def to_sparse(idx_lists, drop=0.0, rnd=None):
    rows, cols, vals = [], [], []
    for r, idx in enumerate(idx_lists):
        if drop > 0 and rnd is not None:
            kept = [j for j in idx if rnd.random() > drop] or idx
        else:
            kept = idx
        cnt = {}
        for j in kept:
            cnt[j] = cnt.get(j, 0) + 1
        n = math.sqrt(sum(c * c for c in cnt.values())) or 1.0
        for j, c in cnt.items():
            rows.append(r)
            cols.append(j)
            vals.append(c / n)
    return sp.csr_matrix((vals, (rows, cols)), shape=(len(idx_lists), D), dtype=np.float32)


def make_pool(concepts, reps, seed, weight_lex=2):
    rnd = random.Random(seed)
    texts, Y = [], []
    for c in concepts:
        r = reps * (weight_lex if c["src"] == "lex" else 1)
        for _ in range(r):
            f = rnd.choice(c["forms"])
            texts.append(augment(f, rnd, strong=rnd.random() < 0.7))
            Y.append(c["vec"])
    return texts, np.stack(Y)


# ------------------------------------------------------------------ сеть
def sigm(x):
    return 1.0 / (1.0 + np.exp(-x))


def init(hid, seed=0):
    rng = np.random.default_rng(seed)
    W1 = (rng.standard_normal((D, hid)) * 0.05).astype(np.float32)
    Wd = (rng.standard_normal((2 * emb().dim, hid)) * 0.12).astype(np.float32)
    b1 = np.zeros(hid, dtype=np.float32)
    W2 = (rng.standard_normal((hid, K)) * 0.15).astype(np.float32)
    b2 = np.zeros(K, dtype=np.float32)
    return [W1, Wd, b1, W2, b2]


def forward(P, X, Xd):
    W1, Wd, b1, W2, b2 = P
    h = np.tanh(X @ W1 + Xd @ Wd + b1)
    return sigm(h @ W2 + b2)


def train(texts_Y, hid, epochs, lr0=3e-3, batch=512, seed=0, drop_in=0.15, drop_h=0.1, log=True, val=None):
    texts, Y = texts_Y
    rnd = random.Random(seed + 11)
    idx_lists = [feats(t) for t in texts]
    XD = np.stack([emb().dense(t) for t in texts])
    P = init(hid, seed)
    m = [np.zeros_like(p) for p in P]
    v = [np.zeros_like(p) for p in P]
    rng = np.random.default_rng(seed + 5)
    n = len(texts)
    step = 0
    t0 = time.time()
    for ep in range(epochs):
        lr = lr0 * (0.5 * (1 + math.cos(math.pi * ep / epochs)) * 0.9 + 0.1)
        perm = rng.permutation(n)
        tot = 0.0
        for s in range(0, n, batch):
            bi = perm[s:s + batch]
            X = to_sparse([idx_lists[i] for i in bi], drop=drop_in, rnd=rnd)
            Xd = XD[bi].copy()
            y = Y[bi]
            # «модальный дропаут»: иногда прячем хэш-признаки или векторы слов, чтобы сеть умела опираться на оба источника
            r = rng.random(len(bi))
            kill_s = r < 0.15
            kill_d = (r >= 0.15) & (r < 0.25)
            if kill_s.any():
                X = sp.diags((~kill_s).astype(np.float32)) @ X
            Xd[kill_d] = 0.0
            W1, Wd, b1, W2, b2 = P
            h = np.tanh(X @ W1 + Xd @ Wd + b1)
            mask = (rng.random(h.shape) > drop_h).astype(np.float32) / (1 - drop_h)
            hd = h * mask
            out = sigm(hd @ W2 + b2)
            d_out = (out - y) / len(bi)
            tot += float(np.abs(out - y).mean()) * len(bi)
            gW2 = hd.T @ d_out + 1e-5 * W2
            gb2 = d_out.sum(0)
            d_h = (d_out @ W2.T) * mask * (1 - h * h)
            gW1 = np.asarray(X.T @ d_h) + 1e-6 * W1
            gWd = Xd.T @ d_h + 1e-5 * Wd
            gb1 = d_h.sum(0)
            step += 1
            for i, g in enumerate((gW1, gWd, gb1, gW2, gb2)):
                m[i] = 0.9 * m[i] + 0.1 * g
                v[i] = 0.999 * v[i] + 0.001 * g * g
                mh = m[i] / (1 - 0.9 ** step)
                vh = v[i] / (1 - 0.999 ** step)
                P[i] -= (lr * mh / (np.sqrt(vh) + 1e-8)).astype(np.float32)
        if log and (ep % 10 == 0 or ep == epochs - 1):
            msg = "  epoch %3d  train MAE %.4f  (%.0fs)" % (ep, tot / n, time.time() - t0)
            if val is not None:
                msg += "  | " + val(P)
            print(msg, flush=True)
    return P


# ------------------------------------------------------------------ метрики
def active(Y):
    A = (Y >= 0.35)
    A[:, IX["HEA"]] = np.abs(Y[:, IX["HEA"]] - 0.5) >= 0.2
    return A


def f1(P, Y):
    a, b = active(P), active(Y)
    tp = (a & b).sum()
    return 2 * tp / max(1, a.sum() + b.sum())


def report(name, Pred, Y, base_vec):
    mae = float(np.abs(Pred - Y).mean())
    bmae = float(np.abs(base_vec[None, :] - Y).mean())
    return "%s: MAE %.3f (база %.3f), F1 «что задействовано» %.2f" % (name, mae, bmae, f1(Pred, Y))


def encode(texts):
    return to_sparse([feats(t) for t in texts]), np.stack([emb().dense(t) for t in texts])


# ------------------------------------------------------------------ главная часть
def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--eval", action="store_true")
    ap.add_argument("--hid", type=int, default=128)
    ap.add_argument("--epochs", type=int, default=40)
    ap.add_argument("--reps", type=int, default=16)
    ap.add_argument("--seed", type=int, default=0)
    a = ap.parse_args()

    cat = build_catalog()
    n_lex = sum(1 for c in cat if c["src"] == "lex")
    n_gram = sum(1 for c in cat if c["src"] == "gram")
    n_trip = sum(1 for c in cat if c["src"] == "trip")
    n_forms = sum(len(c["forms"]) for c in cat)
    print("действий: %d (словарь %d, грамматика %d, страны %d), фраз-форм: %d" % (len(cat), n_lex, n_gram, n_trip, n_forms))
    ev = load_eval(os.path.join(HERE, "eval_set.txt"))
    ev_texts = [t for t, _ in ev]
    ev_Y = np.stack([y for _, y in ev])
    Xev, Dev = encode(ev_texts)
    # «чистый» тест: без фраз, где встречается слово из списка глаголов verbs.txt (его я писал, уже видя тест)
    vstems = set()
    for line in open(os.path.join(HERE, "verbs.txt"), encoding="utf-8"):
        if "||" in line and not line.startswith("#"):
            for w in norm(line.split("||")[0]).split():
                vstems.add(stem(lemma(w, emb().w2r)))
    clean = [i for i, t in enumerate(ev_texts) if not any(stem(w) in vstems for w in prep(t))]

    if a.eval:
        rnd = random.Random(123)
        test, train_c = [], []
        for c in cat:
            if c["src"] != "trip" and rnd.random() < 0.12:
                test.append(c)
            else:
                train_c.append(c)
        Yall = np.stack([c["vec"] for c in train_c])
        base = Yall.mean(0)
        tt, tY = [], []
        for c in test:
            for f in c["forms"]:
                tt.append(f)
                tY.append(c["vec"])
        tY = np.stack(tY)
        Xt, Dt = encode(tt)
        print("скрыто от обучения целиком: %d действий (%d фраз)" % (len(test), len(tt)))
        pool = make_pool(train_c, a.reps, a.seed)

        def val(P):
            pe = forward(P, Xev, Dev)
            return (report("скрытые действия", forward(P, Xt, Dt), tY, base) + " | " + report("тест вручную", pe, ev_Y, base)
                    + " | " + report("чистый тест (%d)" % len(clean), pe[clean], ev_Y[clean], base))

        P = train(pool, a.hid, a.epochs, seed=a.seed, val=val)
        print(val(P))
        return

    pool = make_pool(cat, a.reps, a.seed)
    Yall = np.stack([c["vec"] for c in cat])
    base = Yall.mean(0)

    def val(P):
        pe = forward(P, Xev, Dev)
        return report("тест вручную", pe, ev_Y, base) + " | " + report("чистый тест (%d)" % len(clean), pe[clean], ev_Y[clean], base)

    P = train(pool, a.hid, a.epochs, seed=a.seed, val=val)
    final_report = val(P)
    print(final_report)

    # ---- экспорт
    W1, Wd, b1, W2, b2 = [p.astype(np.float32) for p in P]
    with open(os.path.join(DATA, "nn_weights.bin"), "wb") as f:
        for arr in (W1, Wd, b1, W2, b2):  # порядок важен: так читает scripts/nn.gd
            f.write(arr.astype("<f4").tobytes())
    vocab = set()
    for c in cat:
        for fm in c["forms"]:
            for w in norm(fm).split():
                vocab.add(stem(w))
    tests = []
    for t in ["убить соседа", "построить ракету", "взломать пентагон", "обнять маму", "приготовить рагу", "купить хлеб",
              "выучить суахили", "сжечь школу", "купить яхту", "завести кошку", "украл у бабушки телефон", "организовал митинг против власти"]:
        o = forward(P, *encode([t]))[0]
        tests.append({"text": t, "out": [round(float(x), 5) for x in o]})
    meta = {"D": D, "HID": a.hid, "K": K, "DD": 2 * emb().dim, "MOD": MOD, "STEM": STEM, "ak": AK, "vocab": sorted(vocab), "tests": tests,
            "report": final_report}
    json.dump(meta, open(os.path.join(DATA, "nn_meta.json"), "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    # каталог для игры
    for c in cat:
        c["cat"] = CAT_MERGE.get(c["cat"], c["cat"])
    cats = sorted({c["cat"] for c in cat})
    ents = []
    for c in cat:
        ex = {k: v for k, v in c["extras"].items() if v != ""}
        ents.append(["|".join(c["forms"]), [int(round(float(x) * 100)) for x in c["vec"]], ex if ex else 0, cats.index(c["cat"])])
    json.dump({"cats": cats, "e": ents}, open(os.path.join(DATA, "phrases.json"), "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    for fn in ("nn_weights.bin", "nn_meta.json", "phrases.json"):
        print("saved", fn, os.path.getsize(os.path.join(DATA, fn)) // 1024, "KiB")


if __name__ == "__main__":
    main()
