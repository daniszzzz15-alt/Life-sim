class_name TinyNet
extends RefCounted
## «Нейросеть понимания действий» (версия 2). Любой текст -> вектор действия из 20 чисел.
##
## Конвейер:
##  1. память опыта (точная фраза, которую игра уже видела в деле);
##  2. разбор: убираем «я хочу/пожалуйста», находим модификаторы («тайно», «сильно», «дорогой»), отрицание, сумму («5000 долларов»);
##  3. лемматизация глаголов (написал -> написать), хэш-признаки слов/символов/префиксов + русские векторы слов (Navec, 64 числа);
##  4. сеть: (2048 хэш-признаков + 128 чисел векторов слов) -> 256 нейронов -> 20 чисел; веса из tools/train_nn.py;
##  5. каталог: поиск ближайших действий (~1500 действий, ~7500 формулировок) — если нашлось, их вектор смешивается с ответом сети;
##  6. правила по основам слов — запасной слой для самых опасных/важных действий;
##  7. онлайн-обучение: результат в мире (арест, заработок, травма) делает шаг SGD, а память сохраняется между запусками игры.
## Все константы признаков и порядок весов совпадают с tools/train_nn.py.

const AK := ["H", "IL", "RK", "EF", "VIS", "GAIN", "COST", "KIND", "HOST", "LRN", "HEA", "FUN", "TEC", "CRE", "PHY",
	"BIZ", "SUB", "POL", "MED", "ABS"]
const K := 20
const MEMORY_PATH := "user://life_nn_memory.json"
const LEMMA_RULES := [["лись", "ться"], ["лась", "ться"], ["лся", "ться"], ["ла", "ть"], ["ли", "ть"], ["ло", "ть"], ["л", "ть"],
	["ает", "ать"], ["ают", "ать"], ["аю", "ать"], ["яет", "ять"], ["яют", "ять"], ["яю", "ять"], ["ит", "ить"], ["ишь", "ить"]]

static var ready_ := false
static var D := 2048
static var HID := 256
static var DD := 128
static var MOD := 1000003
static var STEM := 5
static var W1 := PackedFloat32Array()
static var WD := PackedFloat32Array()
static var B1 := PackedFloat32Array()
static var W2 := PackedFloat32Array()
static var B2 := PackedFloat32Array()
static var tests: Array = []
static var report_text := ""
static var memory: Dictionary = {}     # текст -> вектор, подтверждённый опытом
static var learn_steps := 0
# --- векторы слов
static var EDIM := 64
static var ESCALE := 0.03
static var EVEC := PackedByteArray()
static var w2r: Dictionary = {}
static var pref: Dictionary = {}
static var stop: Dictionary = {}
# --- модификаторы
static var fillers: Array = []
static var negations: Array = []
static var mods: Array = []
static var currencies: Array = []
# --- каталог
static var cats: Array = []
static var ents: Array = []            # {n, f, nf, v, x, c}
static var form_ent := PackedInt32Array()
static var form_stems: Array = []
static var form_w := PackedFloat32Array()
static var form_norm := PackedStringArray()
static var inv_idx: Dictionary = {}
static var idf: Dictionary = {}
static var idf_unknown := 8.0
static var n_forms := 0


static func idx(name: String) -> int:
	return AK.find(name)


# ------------------------------------------------------------------ загрузка
static func _json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("нет файла " + path)
		return null
	return JSON.parse_string(f.get_as_text())


static func load_weights() -> void:
	if ready_:
		return
	var meta: Dictionary = _json("res://data/nn_meta.json")
	D = int(meta["D"])
	HID = int(meta["HID"])
	DD = int(meta["DD"])
	MOD = int(meta["MOD"])
	STEM = int(meta["STEM"])
	tests = meta["tests"]
	report_text = String(meta.get("report", ""))
	var f := FileAccess.open("res://data/nn_weights.bin", FileAccess.READ)
	W1 = f.get_buffer(D * HID * 4).to_float32_array()
	WD = f.get_buffer(DD * HID * 4).to_float32_array()
	B1 = f.get_buffer(HID * 4).to_float32_array()
	W2 = f.get_buffer(HID * K * 4).to_float32_array()
	B2 = f.get_buffer(K * 4).to_float32_array()
	# векторы слов
	var em: Dictionary = _json("res://data/emb_meta.json")
	EDIM = int(em["dim"])
	ESCALE = float(em["scale"])
	for s in em["stop"]:
		stop[String(s)] = true
	EVEC = FileAccess.get_file_as_bytes("res://data/emb_vec.bin")
	var txt: String = FileAccess.get_file_as_string("res://data/emb_words.txt")
	for line in txt.split("\n", false):
		var sp: int = line.find(" ")
		if sp < 0:
			continue
		var w: String = line.substr(0, sp)
		var r: int = int(line.substr(sp + 1))
		if not w2r.has(w):
			w2r[w] = r
		if w.length() >= STEM:
			var pw: String = w.substr(0, STEM)
			if not pref.has(pw):
				pref[pw] = r
	# модификаторы
	var md: Dictionary = _json("res://data/modifiers.json")
	for x in md["fillers"]:
		fillers.append(norm(String(x)))
	fillers.sort_custom(func(a, b): return String(a).length() > String(b).length())
	for x in md["negations"]:
		negations.append(String(x))
	mods = md["mods"]
	currencies = md["currencies"]
	ready_ = true
	_build_catalog()
	_load_memory()


static func _build_catalog() -> void:
	var js: Dictionary = _json("res://data/phrases.json")
	cats = js["cats"]
	var df: Dictionary = {}
	for e in js["e"]:
		var forms: PackedStringArray = String(e[0]).split("|")
		var vec := PackedFloat32Array()
		vec.resize(K)
		for i in K:
			vec[i] = float(e[1][i]) / 100.0
		var ex: Dictionary = e[2] if typeof(e[2]) == TYPE_DICTIONARY else {}
		var ei: int = ents.size()
		ents.append({"n": forms[0], "f": forms, "v": vec, "x": ex, "c": int(e[3])})
		for fm in forms:
			var fid: int = form_ent.size()
			form_ent.append(ei)
			form_norm.append(norm(fm))
			var st: PackedStringArray = _stems(prep(fm))
			form_stems.append(st)
			for s in st:
				df[s] = int(df.get(s, 0)) + 1
				if not inv_idx.has(s):
					inv_idx[s] = PackedInt32Array()
				var arr: PackedInt32Array = inv_idx[s]
				arr.append(fid)
				inv_idx[s] = arr
	n_forms = form_ent.size()
	for s in df:
		idf[s] = log(1.0 + float(n_forms) / float(df[s]))
	idf_unknown = log(1.0 + float(n_forms))
	form_w.resize(n_forms)
	for fid in n_forms:
		var sw := 0.0
		for s in form_stems[fid]:
			sw += float(idf[s])
		form_w[fid] = sw


# ------------------------------------------------------------------ текст
static func norm(text: String) -> String:
	var t := text.to_lower().replace("ё", "е")
	var out := ""
	var prev_space := true
	for i in t.length():
		var cp := t.unicode_at(i)
		var ok := (cp >= 48 and cp <= 57) or (cp >= 97 and cp <= 122) or (cp >= 0x430 and cp <= 0x44F)
		if ok:
			out += t[i]
			prev_space = false
		elif not prev_space:
			out += " "
			prev_space = true
	return out.strip_edges()


static func lemma(w: String) -> String:
	for r in LEMMA_RULES:
		var suf: String = r[0]
		if w.ends_with(suf) and w.length() - suf.length() >= 3:
			var c: String = w.substr(0, w.length() - suf.length()) + String(r[1])
			if w2r.has(c):
				return c
			break
	return w


static func prep(text: String) -> PackedStringArray:
	var res := PackedStringArray()
	for w in norm(text).split(" ", false):
		res.append(lemma(w))
	return res


static func _stems(words: PackedStringArray) -> PackedStringArray:
	var res := PackedStringArray()
	for w in words:
		if w.length() < 2 or stop.has(w) or w.is_valid_int():
			continue
		var s: String = w.substr(0, STEM)
		if not res.has(s):
			res.append(s)
	return res


static func hstr(s: String, salt: int) -> int:
	var h := 5381
	for i in s.length():
		h = (h * 33 + s.unicode_at(i)) % MOD
	return (h + salt * 104729) % D


static func feats(words: PackedStringArray) -> Array:
	var res: Array = []
	for w in words:
		res.append(hstr("w" + w, 1))
		var pw := "<" + w + ">"
		for ns in [[3, 3], [4, 4], [5, 6]]:
			var n: int = ns[0]
			for i in range(0, pw.length() - n + 1):
				res.append(hstr(pw.substr(i, n), int(ns[1])))
		for ns in [[4, 7], [5, 8], [6, 9]]:
			if w.length() >= int(ns[0]):
				res.append(hstr("^" + w.substr(0, int(ns[0])), int(ns[1])))
	for i in range(0, words.size() - 1):
		res.append(hstr(words[i] + " " + words[i + 1], 5))
		res.append(hstr(words[i].substr(0, STEM) + " " + words[i + 1].substr(0, STEM), 10))
	return res


static func _row(w: String) -> int:
	if w2r.has(w):
		return int(w2r[w])
	if w.length() >= STEM:
		var p: String = w.substr(0, STEM)
		if pref.has(p):
			return int(pref[p])
	return -1


static func dense(words: PackedStringArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(2 * EDIM)
	var mx := PackedFloat32Array()
	mx.resize(EDIM)
	var n := 0
	for w in words:
		if stop.has(w):
			continue
		var r: int = _row(w)
		if r < 0:
			continue
		var base: int = r * EDIM
		for j in EDIM:
			var x: float = float(EVEC.decode_s8(base + j)) * ESCALE
			out[j] += x
			if n == 0 or x > mx[j]:
				mx[j] = x
		n += 1
	if n > 0:
		for j in EDIM:
			out[j] /= float(n)
			out[EDIM + j] = mx[j]
	return out


# ------------------------------------------------------------------ сеть
static func _hidden(words: PackedStringArray) -> Array:
	## возвращает [h, cnt, inv, dn]
	var cnt: Dictionary = {}
	for j in feats(words):
		cnt[j] = float(cnt.get(j, 0.0)) + 1.0
	var n2 := 0.0
	for j in cnt:
		n2 += float(cnt[j]) * float(cnt[j])
	var inv := 1.0 / sqrt(maxf(n2, 1.0))
	var dn: PackedFloat32Array = dense(words)
	var h := PackedFloat32Array()
	h.resize(HID)
	for k in HID:
		h[k] = B1[k]
	for j in cnt:
		var v: float = float(cnt[j]) * inv
		var base: int = int(j) * HID
		for k in HID:
			h[k] += v * W1[base + k]
	for j in DD:
		var x: float = dn[j]
		if x == 0.0:
			continue
		var base2: int = j * HID
		for k in HID:
			h[k] += x * WD[base2 + k]
	for k in HID:
		h[k] = tanh(h[k])
	return [h, cnt, inv, dn]


static func _out(h: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(K)
	for o in K:
		var s: float = B2[o]
		for k in HID:
			s += h[k] * W2[k * K + o]
		out[o] = 1.0 / (1.0 + exp(-s))
	return out


static func forward_words(words: PackedStringArray) -> PackedFloat32Array:
	load_weights()
	var hh: Array = _hidden(words)
	return _out(hh[0])


static func forward(text: String) -> PackedFloat32Array:
	return forward_words(prep(text))


static func learn(text: String, target: PackedFloat32Array, lr: float = 0.06) -> void:
	## один шаг градиентного спуска (онлайн-обучение на опыте игрока)
	load_weights()
	var words: PackedStringArray = _core_words(text)
	var hh: Array = _hidden(words)
	var h: PackedFloat32Array = hh[0]
	var cnt: Dictionary = hh[1]
	var inv: float = hh[2]
	var dn: PackedFloat32Array = hh[3]
	var y: PackedFloat32Array = _out(h)
	var step := lr * 0.5
	var d_out := PackedFloat32Array()
	d_out.resize(K)
	for o in K:
		d_out[o] = y[o] - target[o]
	var d_h := PackedFloat32Array()
	d_h.resize(HID)
	for k in HID:
		var g := 0.0
		for o in K:
			g += d_out[o] * W2[k * K + o]
		d_h[k] = g * (1.0 - h[k] * h[k])
	for k in HID:
		for o in K:
			W2[k * K + o] -= step * d_out[o] * h[k]
	for o in K:
		B2[o] -= step * d_out[o]
	for j in cnt:
		var v: float = float(cnt[j]) * inv
		var base: int = int(j) * HID
		for k in HID:
			W1[base + k] -= step * d_h[k] * v
	for j in DD:
		var x: float = dn[j]
		if x == 0.0:
			continue
		var base2: int = j * HID
		for k in HID:
			WD[base2 + k] -= step * 0.3 * d_h[k] * x
	for k in HID:
		B1[k] -= step * d_h[k]
	learn_steps += 1


# ------------------------------------------------------------------ разбор текста: модификаторы, отрицание, суммы
static func parse(text: String) -> Dictionary:
	var amt: Dictionary = _parse_amount(text)
	var t: String = " " + norm(String(amt["rest"])) + " "
	for f in fillers:
		var pat: String = " " + String(f) + " "
		for _i in 2:
			t = t.replace(pat, " ")
	var negated := false
	var toks: PackedStringArray = t.strip_edges().split(" ", false)
	if toks.size() > 1 and negations.has(toks[0]):
		negated = true
		toks.remove_at(0)
	t = " " + " ".join(toks) + " "
	var found: Array = []
	for m in mods:
		var hit := false
		for s in m["s"]:
			var st: String = String(s)
			if st.begins_with("="):
				var pat2: String = " " + st.substr(1) + " "
				if t.contains(pat2):
					t = t.replace(pat2, " ")
					hit = true
			elif st.contains(" "):
				var pat3: String = " " + st + " "
				if t.contains(pat3):
					t = t.replace(pat3, " ")
					hit = true
			else:
				var ws: PackedStringArray = t.strip_edges().split(" ", false)
				var keep := PackedStringArray()
				for w in ws:
					if w.begins_with(st):
						hit = true
					else:
						keep.append(w)
				if keep.size() != ws.size():
					t = " " + " ".join(keep) + " "
		if hit:
			found.append(m)
	var core: String = t.strip_edges()
	if core == "":
		core = norm(text)
	return {"core": core, "negated": negated, "mods": found, "amount": float(amt["amount"]), "currency": bool(amt["currency"])}


static func _core_words(text: String) -> PackedStringArray:
	return prep(String(parse(text)["core"]))


static func _parse_amount(raw: String) -> Dictionary:
	## «5000 долларов», «$300», «2 млн руб», «10к» -> сумма в долларах
	var toks: PackedStringArray = raw.to_lower().replace(",", ".").split(" ", false)
	for i in toks.size():
		var t: String = toks[i]
		var sym := ""
		for sy in ["$", "€", "₽", "£"]:
			if t.contains(sy):
				sym = sy
				t = t.replace(sy, "")
		var j := 0
		while j < t.length() and (t[j] >= "0" and t[j] <= "9" or (t[j] == "." and j > 0 and j < t.length() - 1)):
			j += 1
		if j == 0:
			continue
		var val: float = float(t.substr(0, j))
		var rest: String = t.substr(j)
		var mult := 1.0
		var used: Array = [i]
		var k: int = i + 1
		if rest == "к" or rest == "k":
			mult = 1000.0
			rest = ""
		elif rest.begins_with("млрд") or rest.begins_with("миллиард"):
			mult = 1.0e9
			rest = ""
		elif rest.begins_with("млн") or rest.begins_with("миллион"):
			mult = 1.0e6
			rest = ""
		elif rest.begins_with("тыс"):
			mult = 1000.0
			rest = ""
		elif rest == "" and k < toks.size():
			var nx: String = toks[k]
			if nx.begins_with("млрд") or nx.begins_with("миллиард"):
				mult = 1.0e9
			elif nx.begins_with("млн") or nx.begins_with("миллион"):
				mult = 1.0e6
			elif nx.begins_with("тыс"):
				mult = 1000.0
			if mult > 1.0:
				used.append(k)
				k += 1
		var rate := 0.0
		var cur_word := rest
		if cur_word == "" and k < toks.size():
			cur_word = toks[k]
			var is_cur := false
			for c in currencies:
				for s in c["s"]:
					if cur_word.begins_with(String(s)):
						is_cur = true
			if is_cur:
				used.append(k)
			else:
				cur_word = ""
		if sym != "":
			cur_word = sym
		if cur_word != "":
			for c in currencies:
				for s in c["s"]:
					if cur_word.begins_with(String(s)):
						rate = float(c["rate"])
		if rate <= 0.0 and mult > 1.0:
			rate = 1.0
		if rate <= 0.0:
			continue
		var rest_toks := PackedStringArray()
		for q in toks.size():
			if not used.has(q):
				rest_toks.append(toks[q])
		return {"amount": val * mult * rate, "currency": cur_word != "", "rest": " ".join(rest_toks)}
	return {"amount": 0.0, "currency": false, "rest": raw}


# ------------------------------------------------------------------ каталог: поиск и подсказки
static func match_catalog(words: PackedStringArray) -> Dictionary:
	var st: PackedStringArray = _stems(words)
	if st.is_empty():
		return {"score": 0.0, "ent": -1}
	var inw := 0.0
	var common: Dictionary = {}
	for s in st:
		var w: float = float(idf.get(s, idf_unknown))
		inw += w
		if inv_idx.has(s):
			for fid in inv_idx[s]:
				common[fid] = float(common.get(fid, 0.0)) + w
	var best := 0.0
	var bf := -1
	for fid in common:
		var sc: float = 2.0 * float(common[fid]) / (float(form_w[fid]) + inw)
		if sc > best:
			best = sc
			bf = int(fid)
	if bf < 0:
		return {"score": 0.0, "ent": -1}
	return {"score": best, "ent": int(form_ent[bf])}


static func known_ratio(words: PackedStringArray) -> float:
	var n := 0
	var k := 0
	for w in words:
		if w.length() < 2 or stop.has(w) or w.is_valid_int():
			continue
		n += 1
		if _row(w) >= 0:
			k += 1
	return float(k) / float(n) if n > 0 else 0.0


static func suggest(text: String, limit: int = 8) -> Array:
	## подсказки при вводе: формулировки каталога, начинающиеся с набранного (потом — содержащие все слова)
	load_weights()
	var n: String = norm(text)
	if n.length() < 2:
		return []
	var pre: String = n + (" " if text.ends_with(" ") else "")
	var hits: Array = []
	var seen: Dictionary = {}
	for fid in n_forms:
		if String(form_norm[fid]).begins_with(pre):
			var disp: String = String(ents[form_ent[fid]]["f"][_form_pos(fid)])
			if not seen.has(disp):
				seen[disp] = true
				hits.append(disp)
	hits.sort_custom(func(a, b): return String(a).length() < String(b).length() or (String(a).length() == String(b).length() and String(a) < String(b)))
	if hits.size() < limit:
		var qs: PackedStringArray = n.split(" ", false)
		var extra: Array = []
		for fid in n_forms:
			var fn: String = form_norm[fid]
			var ok := true
			for q in qs:
				if q.length() >= 3 and not (" " + fn).contains(" " + q.substr(0, mini(q.length(), 5))):
					ok = false
					break
			if ok and not fn.begins_with(pre):
				var disp2: String = String(ents[form_ent[fid]]["f"][_form_pos(fid)])
				if not seen.has(disp2):
					seen[disp2] = true
					extra.append(disp2)
					if extra.size() >= 40:
						break
		extra.sort_custom(func(a, b): return String(a).length() < String(b).length())
		hits.append_array(extra)
	return hits.slice(0, limit)


static func _form_pos(fid: int) -> int:
	## номер формы внутри действия (формы одного действия идут подряд)
	var e: int = form_ent[fid]
	var i: int = fid
	var pos := 0
	while i > 0 and form_ent[i - 1] == e:
		i -= 1
		pos += 1
	return pos


static func cat_items(ci: int) -> Array:
	var res: Array = []
	for e in ents:
		if int(e["c"]) == ci:
			res.append(String(e["n"]))
	return res


# ------------------------------------------------------------------ главная функция
## текст -> {vec, base, conf, rule, known, entry, core, negated, mods, amount, currency}
## base — вектор до применения модификаторов (его и учит онлайн-обучение), vec — с модификаторами.
static func understand(text: String) -> Dictionary:
	load_weights()
	var key := norm(text)
	var ps: Dictionary = parse(text)
	var words: PackedStringArray = prep(String(ps["core"]))
	var mc: Dictionary = match_catalog(words)
	var sc: float = float(mc["score"])
	var entry: Dictionary = {}
	if sc >= 0.5 and int(mc["ent"]) >= 0:
		entry = ents[int(mc["ent"])]
	var rule := ""
	var vec := PackedFloat32Array()
	var from_memory := memory.has(key)
	if from_memory:
		vec = PackedFloat32Array(memory[key])
		rule = "опыт"
	else:
		var nn: PackedFloat32Array = forward_words(words)
		vec = PackedFloat32Array(nn)
		var cat_w := 0.0
		if entry.size() > 0:
			cat_w = clampf((sc - 0.4) / 0.45, 0.0, 1.0) * 0.9
		# запасной слой: старые правила по основам слов для самых важных действий
		var stem_hit := ""
		for w2 in String(ps["core"]).split(" ", false):
			for st in Actions.STEMS:
				if w2.begins_with(String(st)):
					stem_hit = String(st)
					break
			if stem_hit != "":
				break
		if entry.size() > 0 and (cat_w >= 0.7 or stem_hit == ""):
			var cv: PackedFloat32Array = entry["v"]
			for i in K:
				vec[i] = cv[i] * cat_w + nn[i] * (1.0 - cat_w)
			rule = "каталог: «%s»" % String(entry["n"])
		elif stem_hit != "":
			# слабое совпадение с каталогом проигрывает надёжному правилу («сжечь школу» не должно стать «сжечь флаг»)
			var rv: PackedFloat32Array = Actions.vec_of(String(Actions.STEMS[stem_hit]))
			for i in K:
				vec[i] = rv[i] * 0.75 + nn[i] * 0.25
			rule = "правило «%s»" % stem_hit
			entry = {}
	var base := PackedFloat32Array(vec)
	var mnames: Array = []
	if not from_memory:
		for m in ps["mods"]:
			mnames.append(String(m["n"]))
			for kk in m["d"]:
				var ix: int = AK.find(String(kk))
				if ix < 0 or ix == 10:
					continue
				var spec: String = String(m["d"][kk])
				if spec.begins_with("*"):
					vec[ix] = clampf(vec[ix] * float(spec.substr(1)), 0.0, 1.0)
				else:
					vec[ix] = clampf(vec[ix] + float(spec.trim_prefix("+")), 0.0, 1.0)
	var mx := 0.0
	for i in K:
		if i != 10:
			mx = maxf(mx, vec[i])
	var conf: float = 0.15 + 0.5 * known_ratio(words)
	conf = maxf(conf, 0.2 + 0.5 * mx)
	if from_memory:
		conf = 0.95
	elif entry.size() > 0:
		conf = maxf(conf, 0.55 + 0.45 * sc)
	elif rule != "":
		conf = maxf(conf, 0.85)
	return {"vec": vec, "base": base, "conf": clampf(conf, 0.0, 1.0), "rule": rule, "known": rule != "", "entry": entry,
		"core": String(ps["core"]), "negated": bool(ps["negated"]), "mods": mnames, "amount": float(ps["amount"]),
		"currency": bool(ps["currency"])}


static func describe(vec: PackedFloat32Array) -> String:
	var names := {"H": "насилие", "IL": "незаконность", "RK": "риск", "EF": "усилие", "VIS": "заметность",
		"GAIN": "доход", "COST": "расходы", "KIND": "доброта", "HOST": "враждебность", "LRN": "обучение",
		"FUN": "веселье", "TEC": "техника", "CRE": "творчество", "PHY": "тело", "BIZ": "бизнес",
		"SUB": "вещества", "POL": "политика", "MED": "медицина", "ABS": "нереальность"}
	var pairs: Array = []
	for i in K:
		var k: String = AK[i]
		if k != "HEA":
			pairs.append([vec[i], names[k]])
	pairs.sort_custom(func(a, b): return a[0] > b[0])
	var parts: Array = []
	for i in 4:
		if pairs[i][0] > 0.3:
			parts.append("%s %d%%" % [pairs[i][1], int(pairs[i][0] * 100.0)])
	return ", ".join(parts) if not parts.is_empty() else "ничего особенного"


# ------------------------------------------------------------------ память между запусками
static func remember(key: String, vec: PackedFloat32Array) -> void:
	memory[key] = vec
	while memory.size() > 300:
		memory.erase(memory.keys()[0])
	save_memory()


static func _persist_ok() -> bool:
	return OS.get_environment("LIFE_QA") == ""


static func save_memory() -> void:
	if not _persist_ok():
		return
	var d: Dictionary = {}
	for k in memory:
		var arr: Array = []
		for x in memory[k]:
			arr.append(snappedf(float(x), 0.01))
		d[k] = arr
	var f := FileAccess.open(MEMORY_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))


static func _load_memory() -> void:
	if not _persist_ok() or not FileAccess.file_exists(MEMORY_PATH):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(MEMORY_PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return
	var keys: Array = d.keys()
	for ki in keys.size():
		var k: String = String(keys[ki])
		var arr: Array = d[k]
		if arr.size() != K:
			continue
		var v := PackedFloat32Array()
		for x in arr:
			v.append(float(x))
		memory[k] = v
		if ki >= keys.size() - 30:
			learn(k, v, 0.03)       # недавний опыт слегка подтягивает и сами веса (старый — только точная память)
