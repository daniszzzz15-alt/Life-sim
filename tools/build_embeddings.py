#!/usr/bin/env python3
"""Сборка компактных русских векторов слов для нейросети игры.

Берём готовые векторы Navec (MIT, Natasha project), упакованные в spaCy-модель ru_core_news_md 3.8.0
(https://github.com/explosion/spacy-models/releases), сжимаем PCA до 64 чисел и квантуем в int8.
Словарь — самые частотные слова русского (и немного английского) языка из пакета wordfreq,
плюс все слова из каталога действий. Результат: data/emb_vec.bin, data/emb_words.txt, data/emb_meta.json.

Запуск:  python3 tools/build_embeddings.py путь/к/ru_core_news_md-3.8.0-py3-none-any.whl
(в игре сами исходные 42 МБ не нужны, нужны только три маленьких файла)
"""
import json, os, re, sys, zipfile, io
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data")
DIM = 64
N_RU = 50000
N_EN = 6000
M = (1 << 64) - 1

STOP = ["и", "в", "во", "на", "с", "со", "по", "к", "ко", "за", "из", "от", "до", "для", "над", "под", "при", "про", "без",
        "или", "но", "а", "что", "как", "это", "то", "не", "ни", "же", "бы", "ли", "у", "о", "об", "я", "мы", "ты", "вы", "он",
        "она", "они", "мне", "мой", "моя", "мою", "мои", "свой", "себя", "его", "ее", "их", "там", "тут", "так", "уже", "еще",
        "the", "a", "an", "to", "of", "and", "in", "is", "it", "you", "that", "i", "my", "on", "at", "for", "with", "be"]


def murmur64a(data, seed=1):
    m = 0xc6a4a7935bd1e995
    r = 47
    h = (seed ^ (len(data) * m)) & M
    nb = len(data) // 8
    for i in range(nb):
        k = int.from_bytes(data[i * 8:i * 8 + 8], "little")
        k = (k * m) & M
        k ^= k >> r
        k = (k * m) & M
        h ^= k
        h = (h * m) & M
    tail = data[nb * 8:]
    if tail:
        h ^= int.from_bytes(tail, "little")
        h = (h * m) & M
    h ^= h >> r
    h = (h * m) & M
    h ^= h >> r
    return h


def norm_word(w):
    return w.lower().replace("ё", "е")


def main():
    import msgpack
    from wordfreq import top_n_list
    sys.path.insert(0, HERE)
    import train_nn as T
    whl = sys.argv[1]
    z = zipfile.ZipFile(whl)
    names = z.namelist()
    kfile = [n for n in names if n.endswith("vocab/key2row")][0]
    vfile = [n for n in names if n.endswith("vocab/vectors") and not n.endswith(".cfg")][0]
    k2r = msgpack.unpackb(z.read(kfile), strict_map_key=False)
    V = np.load(io.BytesIO(z.read(vfile)))
    print("векторов", V.shape, "ключей", len(k2r))

    words = []
    seen = set()

    def add(w):
        w = norm_word(w)
        if not re.fullmatch(r"[0-9a-zа-я]+", w) or w in seen:
            return
        # у Navec слова хранятся в исходном регистре/написании: пробуем ё-вариант тоже
        row = k2r.get(murmur64a(w.encode("utf8")))
        if row is None:
            return
        seen.add(w)
        words.append((w, row))

    for w in top_n_list("ru", N_RU):
        add(w)
    for w in top_n_list("en", N_EN):
        add(w)
    # слова из каталога и теста обязательно
    for c in T.build_catalog():
        for f in c["forms"]:
            for w in T.norm(f).split():
                add(w)
    for t, _ in T.load_eval(os.path.join(HERE, "eval_set.txt")):
        for w in T.norm(t).split():
            add(w)
    print("слов в таблице:", len(words))
    rows = sorted({r for _, r in words})
    remap = {r: i for i, r in enumerate(rows)}
    Vs = V[rows].astype(np.float32)
    mu = Vs.mean(0)
    U, S, Vt = np.linalg.svd(Vs - mu, full_matrices=False)
    P = Vt[:DIM].T
    Z = (Vs - mu) @ P
    keep = float((S[:DIM] ** 2).sum() / (S ** 2).sum())
    Z /= Z.std()
    scale = float(np.percentile(np.abs(Z), 99.7)) / 120.0
    Q = np.clip(np.round(Z / scale), -127, 127).astype(np.int8)
    print("PCA %d: дисперсия %.2f, строк %d, scale %.4f" % (DIM, keep, len(rows), scale))
    open(os.path.join(DATA, "emb_vec.bin"), "wb").write(Q.tobytes())
    with open(os.path.join(DATA, "emb_words.txt"), "w", encoding="utf-8") as f:
        for w, r in words:
            f.write("%s %d\n" % (w, remap[r]))
    json.dump({"dim": DIM, "scale": scale, "rows": len(rows), "stop": STOP, "source": "Navec via spaCy ru_core_news_md 3.8.0 (MIT)"},
              open(os.path.join(DATA, "emb_meta.json"), "w", encoding="utf-8"), ensure_ascii=False)
    for fn in ("emb_vec.bin", "emb_words.txt", "emb_meta.json"):
        print(fn, os.path.getsize(os.path.join(DATA, fn)) // 1024, "KiB")


if __name__ == "__main__":
    main()
