class_name PresNet
## Президентская нейросеть: текст указа/закона/речи + состояние страны (32 числа) -> кадр из 120 чисел (tools/pres_spec.py).
## Обучена заранее на Python (tools/train_pres.py), здесь только готовые веса data/pres_weights.bin: никакого обучения при запуске.
## Текст -> слова -> числа в «корзины» n0..n9, страны в «ccc» -> хэш-признаки + плотные числа Navec + состояние страны -> 512 -> 256 -> 120.
## ВАЖНО: разбор текста — точная копия tools/pres_text.py (паритет проверяет tools/qa_pres.gd).

const LABELS := {
	"tax_income": "налоги на граждан", "tax_business": "налоги на бизнес", "sp_health": "медицина", "sp_edu": "образование", "sp_police": "полиция и спецслужбы",
	"sp_mil": "армия", "sp_welfare": "пенсии и пособия", "sp_infra": "инфраструктура и наука", "sp_env": "экология", "nationalize": "госконтроль экономики",
	"trade_open": "свобода торговли", "press_free": "свобода слова", "assembly_free": "свобода собраний", "surveillance": "слежка", "repression": "репрессии",
	"democracy": "демократия", "border_open": "открытость границ", "punishment_harsh": "строгость наказаний", "drugs_lib": "свобода веществ", "guns_lib": "свобода оружия",
	"religion_state": "роль религии", "social_lib": "либеральные нравы", "anticorruption": "борьба с коррупцией", "conscription": "призыв", "labor_rights": "права работников",
	"health_mandate": "карантин и прививки", "env_reg": "экологические нормы", "propaganda": "пропаганда", "money_print": "печатание денег", "bureaucracy": "госаппарат",
	"edu_control": "контроль над школами",
	"tax_consumption": "НДС и акцизы", "tax_property": "налог на недвижимость и богатство", "tax_carbon": "углеродный налог", "interest_rate": "ключевая ставка",
	"price_control": "контроль цен", "capital_control": "контроль капитала", "subsidy_business": "субсидии бизнесу", "sp_agri": "сельское хозяйство", "sp_science": "наука и ИИ",
	"sp_housing": "жильё", "sp_transport": "транспорт", "sp_culture": "культура и спорт", "energy_green": "зелёная энергетика", "energy_fossil": "нефть, газ и уголь",
	"pension_age": "пенсионный возраст", "school_years": "длина школы", "uni_free": "бесплатный вуз", "health_universal": "всеобщая медицина", "family_policy": "поддержка семей",
	"work_week": "короткая рабочая неделя", "unemp_benefit": "пособие по безработице", "data_privacy": "защита данных", "ai_reg": "регулирование ИИ", "sin_tax": "налоги на вредное",
	"citizenship": "лёгкость гражданства", "decentralize": "права регионов", "courts_indep": "независимость судов", "term_limits": "ограничение сроков", "police_reform": "реформа полиции",
	"arms_export": "торговля оружием", "tax_enforcement": "сбор налогов", "digital_gov": "цифровое государство", "emergency_prep": "готовность к катастрофам",
	"r_curfew": "комендантский час / запрет выходить", "r_ban": "запрет", "r_force": "принуждение", "r_confiscate": "изъятие имущества", "r_expel": "депортация",
	"r_detain": "аресты", "r_kill": "расстрелы / убийства", "r_benefit": "льготы и деньги",
	"pen_fine": "штраф", "pen_prison": "тюрьма", "pen_corporal": "телесные наказания", "pen_death": "расстрел нарушителей",
	"g_children": "дети", "g_teens": "подростки", "g_youth": "молодёжь", "g_adults": "взрослые", "g_elderly": "пожилые", "g_women": "женщины", "g_men": "мужчины",
	"g_ethnic": "нацменьшинства", "g_religious": "верующие", "g_opposition": "оппозиция", "g_media": "журналисты", "g_rich": "богатые", "g_poor": "бедные",
	"g_migrants": "мигранты", "g_criminals": "преступники", "g_security": "силовики", "g_officials": "чиновники", "g_workers": "рабочие", "g_sick": "больные", "g_everyone": "все граждане",
	"f_war": "война", "f_nuke": "ядерный удар", "f_peace": "мир", "f_alliance": "союз", "f_sanction": "санкции", "f_aid": "помощь и дружба", "f_annex": "аннексия",
	"f_spy": "шпионаж и диверсии", "f_nuke_prog": "ядерная программа",
	"p_enrich": "личное обогащение", "p_pardon": "помилование", "p_resign": "отставка", "p_term": "удержание власти", "p_referendum": "референдум", "p_assassinate": "устранение человека",
	"goal_gdp": "цель: экономика", "goal_life": "цель: здоровье", "goal_crime": "цель: порядок", "goal_happy": "цель: счастье", "goal_pop": "цель: население", "goal_unemp": "цель: занятость",
	"goal_tech": "цель: технологии", "magnitude": "масштаб", "coherent": "осмысленность"}

const UNITS := {"ноль": 0, "нуля": 0, "нулю": 0, "два": 2, "две": 2, "двух": 2, "двум": 2, "двумя": 2, "три": 3, "трех": 3, "трем": 3, "тремя": 3, "четыре": 4, "четырех": 4, "четырем": 4, "четырьмя": 4,
	"пять": 5, "пяти": 5, "пятью": 5, "шесть": 6, "шести": 6, "шестью": 6, "семь": 7, "семи": 7, "семью": 7, "восемь": 8, "восьми": 8, "восемью": 8, "девять": 9, "девяти": 9, "девятью": 9,
	"десять": 10, "десяти": 10, "десятью": 10, "одиннадцать": 11, "одиннадцати": 11, "двенадцать": 12, "двенадцати": 12, "тринадцать": 13, "тринадцати": 13, "четырнадцать": 14, "четырнадцати": 14,
	"пятнадцать": 15, "пятнадцати": 15, "шестнадцать": 16, "шестнадцати": 16, "семнадцать": 17, "семнадцати": 17, "восемнадцать": 18, "восемнадцати": 18, "девятнадцать": 19, "девятнадцати": 19,
	"двадцать": 20, "двадцати": 20, "тридцать": 30, "тридцати": 30, "сорок": 40, "сорока": 40, "пятьдесят": 50, "пятидесяти": 50, "шестьдесят": 60, "шестидесяти": 60,
	"семьдесят": 70, "семидесяти": 70, "восемьдесят": 80, "восьмидесяти": 80, "девяносто": 90, "девяноста": 90, "сто": 100, "ста": 100, "двести": 200, "двухсот": 200, "триста": 300, "трехсот": 300,
	"четыреста": 400, "четырехсот": 400, "пятьсот": 500, "пятисот": 500, "шестьсот": 600, "шестисот": 600, "семьсот": 700, "семисот": 700, "восемьсот": 800, "восьмисот": 800, "девятьсот": 900, "девятисот": 900}
const MULT := {"тысяча": 1000, "тысячу": 1000, "тысячи": 1000, "тысяч": 1000, "тыс": 1000, "миллион": 1000000, "миллиона": 1000000, "миллионов": 1000000, "млн": 1000000,
	"миллиард": 1000000000, "миллиарда": 1000000000, "миллиардов": 1000000000, "млрд": 1000000000}
const BUCKETS := [10, 14, 18, 25, 35, 50, 65, 100, 1000]
const WORLD_WORDS := ["все страны", "всем странам", "всех стран", "весь мир", "всему миру", "всем миром", "всех соседей", "всем соседям", "всех врагов", "всем врагам", "всех недругов", "каждую страну", "каждой стране", "всех подряд", "недружественные страны", "недружественным странам"]

static var ready_ := false
static var D := 4096
static var H1 := 512
static var H2 := 256
static var DD := 128
static var N := 120
static var CC := 32
static var MOD := 1000003
static var STEM := 5
static var NAMES := PackedStringArray()
static var SG := PackedByteArray()                 # 1 = знаковое (tanh), 0 = 0..1 (сигмоида)
static var IX: Dictionary = {}
static var W1 := PackedFloat32Array()
static var Wd := PackedFloat32Array()
static var Wc := PackedFloat32Array()
static var Wc2 := PackedFloat32Array()
static var ctx_names: Array = []
static var ctx_mid := PackedFloat32Array()      # «типичное» состояние страны (среднее обучающих примеров)
static var ctx_now := PackedFloat32Array()      # текущее состояние страны (ставит Polity.sync_ctx)
static var B1 := PackedFloat32Array()
static var W2 := PackedFloat32Array()
static var B2 := PackedFloat32Array()
static var W3 := PackedFloat32Array()
static var B3 := PackedFloat32Array()
static var negators: Dictionary = {}
static var breakers: Dictionary = {}
static var dir_up: Array = []
static var dir_down: Array = []
static var tests: Array = []
static var report_text := ""
static var ent_iso: Array = []                     # страны: ISO
static var ent_words: Array = []                   # страны: слова названия
static var by3: Dictionary = {}                    # первые 3 буквы -> [[индекс страны, слово]]
static var _re_thousands: RegEx = null


static func load_weights() -> void:
	if ready_:
		return
	TinyNet.load_weights()
	var meta: Dictionary = TinyNet._json("res://data/pres_meta.json")
	D = int(meta["D"]); H1 = int(meta["H1"]); H2 = int(meta["H2"]); DD = int(meta["DD"]); N = int(meta["N"]); CC = int(meta.get("C", 0)); MOD = int(meta["MOD"]); STEM = int(meta["STEM"])
	NAMES = PackedStringArray(meta["names"])
	SG.resize(N)
	for i in N:
		SG[i] = 1 if String(meta["kinds"][i]) == "sg" else 0
		IX[NAMES[i]] = i
	for w in meta["negators"]:
		negators[String(w)] = true
	for w in meta["breakers"]:
		breakers[String(w)] = true
	dir_up = meta["dir_up"]
	dir_down = meta["dir_down"]
	ctx_names = meta.get("ctx_names", [])
	ctx_mid.resize(CC)
	var cm: Array = meta.get("ctx_mid", [])
	for i in CC:
		ctx_mid[i] = float(cm[i]) if i < cm.size() else 0.0
	ctx_now = ctx_mid.duplicate()
	tests = meta.get("tests", [])
	report_text = String(meta.get("report", ""))
	var f := FileAccess.open("res://data/pres_weights.bin", FileAccess.READ)
	W1 = f.get_buffer(D * H1 * 4).to_float32_array()
	Wd = f.get_buffer(DD * H1 * 4).to_float32_array()
	Wc = f.get_buffer(CC * H1 * 4).to_float32_array()
	B1 = f.get_buffer(H1 * 4).to_float32_array()
	W2 = f.get_buffer(H1 * H2 * 4).to_float32_array()
	Wc2 = f.get_buffer(CC * H2 * 4).to_float32_array()
	B2 = f.get_buffer(H2 * 4).to_float32_array()
	W3 = f.get_buffer(H2 * N * 4).to_float32_array()
	B3 = f.get_buffer(N * 4).to_float32_array()
	_re_thousands = RegEx.create_from_string("(\\d)[ ,](\\d{3})(?!\\d)")
	_load_countries()
	ready_ = true


static func _load_countries() -> void:
	var al: Variant = TinyNet._json("res://data/pres_aliases.json")
	var pairs: Array = []
	for c in Data.countries:
		pairs.append([String(c["iso"]), String(c["ru"])])
	if al is Dictionary:
		for k in al:
			pairs.append([String(al[k]), String(k)])
	for p in pairs:
		var ws := PackedStringArray()
		for w in norm(String(p[1])).split(" ", false):
			if w.length() >= 3:
				ws.append(w)
		var ei: int = ent_iso.size()
		ent_iso.append(String(p[0]))
		ent_words.append(ws)
		for r in ws:
			var k3: String = r.substr(0, 3)
			if not by3.has(k3):
				by3[k3] = []
			by3[k3].append([ei, r])


# ------------------------------------------------------------------ текст
static func norm(text: String) -> String:
	var t: String = text.to_lower().replace("ё", "е").replace("%", " процентов ").replace("$", " долларов ")
	if _re_thousands != null:
		for _i in 3:
			t = _re_thousands.sub(t, "$1$2", true)
	var out := ""
	var prev_space := true
	for i in t.length():
		var cp: int = t.unicode_at(i)
		var ok: bool = (cp >= 48 and cp <= 57) or (cp >= 97 and cp <= 122) or (cp >= 0x430 and cp <= 0x44F)
		if ok:
			out += t[i]
			prev_space = false
		elif not prev_space:
			out += " "
			prev_space = true
	return out.strip_edges()


static func _isdigit(w: String) -> bool:
	if w.is_empty():
		return false
	for i in w.length():
		var cp: int = w.unicode_at(i)
		if cp < 48 or cp > 57:
			return false
	return true


static func number_spans(words: PackedStringArray) -> Array:
	## [[начало, конец, значение]] — числа цифрами и словами
	var res: Array = []
	var i := 0
	var n: int = words.size()
	while i < n:
		var w: String = words[i]
		if _isdigit(w):
			var v: float = float(w)
			var j: int = i + 1
			if j < n and MULT.has(words[j]):
				v *= float(MULT[words[j]])
				j += 1
			res.append([i, j, v])
			i = j
			continue
		if UNITS.has(w) or MULT.has(w):
			var total := 0.0
			var cur := 0.0
			var last := 1.0e12
			var lastm := 1.0e12
			var j2: int = i
			while j2 < n:
				var x: String = words[j2]
				if UNITS.has(x):
					var key: float = maxf(float(UNITS[x]), 1.0)
					if key >= last:
						break
					cur += float(UNITS[x])
					last = key
					j2 += 1
				elif MULT.has(x):
					var m: float = float(MULT[x])
					if m >= lastm:
						break
					total += (cur if cur != 0.0 else 1.0) * m
					cur = 0.0
					last = 1.0e12
					lastm = m
					j2 += 1
				else:
					break
			if j2 > i:
				res.append([i, j2, total + cur])
				i = j2
				continue
		i += 1
	return res


static func bucket(v: float) -> int:
	for k in BUCKETS.size():
		if v < float(BUCKETS[k]):
			return k
	return 9


static func _hit(w2: String, r: String) -> float:
	if absi(w2.length() - r.length()) > 3:
		return 0.0
	var cp := 0
	while cp < mini(w2.length(), r.length()) and w2[cp] == r[cp]:
		cp += 1
	var adj: bool = r.length() >= 5 and (r.ends_with("ая") or r.ends_with("яя") or r.ends_with("ый") or r.ends_with("ий") or r.ends_with("ой"))
	var need: int = mini(r.length(), maxi(3 if adj else 4, r.length() - 3))
	if cp >= need and cp >= w2.length() - 3:
		return float(cp) + 1.0 / (1.0 + float(absi(w2.length() - r.length())))
	return 0.0


static func find_countries(words: PackedStringArray) -> Dictionary:
	## -> {mask: Array[bool], isos: Array[String]}
	var cand: Dictionary = {}
	for pos in words.size():
		var w: String = words[pos]
		if w.length() < 3 or (w.unicode_at(0) >= 48 and w.unicode_at(0) <= 57):
			continue
		var lst: Variant = by3.get(w.substr(0, 3))
		if lst == null:
			continue
		for pr in lst:
			var ei: int = int(pr[0])
			var r: String = String(pr[1])
			var h: float = _hit(w, r)
			if h > 0.0:
				if not cand.has(ei):
					cand[ei] = {}
				var d: Dictionary = cand[ei]
				if not d.has(r) or float(d[r][0]) < h:
					d[r] = [h, pos]
	var good: Array = []
	for ei in cand:
		var ws: PackedStringArray = ent_words[ei]
		var d2: Dictionary = cand[ei]
		var okc: bool = ws.size() > 0
		var tot := 0.0
		var poss: Array = []
		for r in ws:
			if not d2.has(r):
				okc = false
				break
			tot += float(d2[r][0])
			poss.append(int(d2[r][1]))
		if okc:
			good.append({"tot": tot, "ei": int(ei), "poss": poss})
	good.sort_custom(func(a, b): return float(a["tot"]) > float(b["tot"]) or (float(a["tot"]) == float(b["tot"]) and int(a["ei"]) < int(b["ei"])))
	var mask: Array = []
	mask.resize(words.size())
	mask.fill(false)
	var found: Array = []
	for g in good:
		var clash := false
		for p in g["poss"]:
			if mask[int(p)]:
				clash = true
				break
		if clash:
			continue
		var mn := 1 << 30
		for p in g["poss"]:
			mask[int(p)] = true
			mn = mini(mn, int(p))
		found.append([mn, ent_iso[int(g["ei"])]])
	found.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	var isos: Array = []
	for f in found:
		isos.append(String(f[1]))
	return {"mask": mask, "isos": isos}


static func tokens(text: String) -> Dictionary:
	## -> {tok: PackedStringArray, isos: Array, nums: Array[float], words: PackedStringArray, spans: Array}
	load_weights()
	var words: PackedStringArray = norm(text).split(" ", false)
	var spans: Array = number_spans(words)
	var ow: PackedStringArray = words.duplicate()
	var nums: Array = []
	for sp in spans:
		ow[int(sp[0])] = "n%d" % bucket(float(sp[2]))
		for k in range(int(sp[0]) + 1, int(sp[1])):
			ow[k] = ""
		nums.append(float(sp[2]))
	var w2 := PackedStringArray()
	for w in ow:
		if w != "":
			w2.append(w)
	var cf: Dictionary = find_countries(w2)
	var mask: Array = cf["mask"]
	var tok := PackedStringArray()
	for i in w2.size():
		var w: String = w2[i]
		if mask[i]:
			if tok.is_empty() or tok[tok.size() - 1] != "ccc":
				tok.append("ccc")
		elif w.length() == 2 and w[0] == "n" and w.unicode_at(1) >= 48 and w.unicode_at(1) <= 57:
			tok.append(w)
		else:
			tok.append(TinyNet.lemma(w))
	return {"tok": tok, "isos": cf["isos"], "nums": nums, "words": words, "spans": spans}


static func _special(w: String) -> bool:
	return w == "ccc" or (w.length() == 2 and w[0] == "n" and w.unicode_at(1) >= 48 and w.unicode_at(1) <= 57)


static func _hs(s: String, salt: int) -> int:
	var h := 5381
	for i in s.length():
		h = (h * 33 + s.unicode_at(i)) % MOD
	return (h + salt * 104729) % D


static func _starts(w: String, lst: Array) -> bool:
	for p in lst:
		if w.begins_with(String(p)):
			return true
	return false


static func feats(tok: PackedStringArray) -> Array:
	var idx: Array = []
	var n: int = tok.size()
	for w in tok:
		idx.append(_hs("w" + w, 1))
		if _special(w):
			continue
		var pw := "<" + w + ">"
		for ns in [[3, 3], [4, 4], [5, 6]]:
			var k: int = ns[0]
			for i in range(0, pw.length() - k + 1):
				idx.append(_hs(pw.substr(i, k), int(ns[1])))
		for ns in [[4, 7], [5, 8], [6, 9]]:
			if w.length() >= int(ns[0]):
				idx.append(_hs("^" + w.substr(0, int(ns[0])), int(ns[1])))
	var st := PackedStringArray()
	for w in tok:
		st.append(w if _special(w) else w.substr(0, STEM))
	for i in range(0, n - 1):
		idx.append(_hs(tok[i] + " " + tok[i + 1], 5))
		idx.append(_hs(st[i] + " " + st[i + 1], 10))
		if i + 2 < n:
			idx.append(_hs(st[i] + " " + st[i + 1] + " " + st[i + 2], 11))
			idx.append(_hs(st[i] + " _ " + st[i + 2], 13))
	var neg_left := 0
	for i in n:
		var w: String = tok[i]
		if negators.has(w):
			neg_left = 3
			continue
		if breakers.has(w):
			neg_left = 0
		if neg_left > 0:
			idx.append(_hs("neg" + w, 12))
			idx.append(_hs("neg" + st[i], 14))
			neg_left -= 1
	if n > 0:
		idx.append(_hs("first" + st[0], 15))
	# направление изменения × предмет
	var dirs: Array = []
	for i in n:
		var w: String = tok[i]
		if _special(w):
			continue
		var d := 0
		if _starts(w, dir_up):
			d = 1
		elif _starts(w, dir_down):
			d = -1
		if d != 0:
			for k in range(maxi(0, i - 2), i):
				if negators.has(tok[k]):
					d = -d
					break
			dirs.append([i, d])
	var dset: Dictionary = {}
	for dd in dirs:
		dset[int(dd[0])] = true
	for q in dirs.size():
		var i: int = int(dirs[q][0])
		var d: int = int(dirs[q][1])
		var lo: int = maxi(0, i - 3)
		if q > 0:
			lo = maxi(lo, int(dirs[q - 1][0]) + 1)
		var hi: int = mini(n, i + 9)
		if q + 1 < dirs.size():
			hi = mini(hi, int(dirs[q + 1][0]))
		var tag: String = "U" if d > 0 else "D"
		for j in range(lo, hi):
			if j == i or dset.has(j) or _special(tok[j]) or tok[j].length() < 4 or TinyNet.stop.has(tok[j]):
				continue
			if j < i:
				idx.append(_hs("b" + tag + st[j], 17))
			else:
				idx.append(_hs("a" + tag + st[j], 16))
		idx.append(_hs("dir" + tag, 18))
	return idx


static func dense(tok: PackedStringArray) -> PackedFloat32Array:
	var words := PackedStringArray()
	for w in tok:
		if not _special(w):
			words.append(w)
	return TinyNet.dense(words)


# ------------------------------------------------------------------ сеть
static func set_ctx(v: PackedFloat32Array) -> void:
	## состояние страны для следующих разборов (32 числа в порядке ctx_names); пустое -> типичное
	load_weights()
	ctx_now = v.duplicate() if v.size() == CC else ctx_mid.duplicate()


static func forward_tokens(tok: PackedStringArray, ctx: PackedFloat32Array = PackedFloat32Array()) -> PackedFloat32Array:
	var cx: PackedFloat32Array = ctx if ctx.size() == CC else ctx_now
	var cnt: Dictionary = {}
	for j in feats(tok):
		cnt[j] = float(cnt.get(j, 0.0)) + 1.0
	var n2 := 0.0
	for j in cnt:
		n2 += float(cnt[j]) * float(cnt[j])
	var inv: float = 1.0 / sqrt(maxf(n2, 1.0))
	var dn: PackedFloat32Array = dense(tok)
	var h := PackedFloat32Array()
	h.resize(H1)
	for k in H1:
		h[k] = B1[k]
	for j in cnt:
		var v: float = float(cnt[j]) * inv
		var base: int = int(j) * H1
		for k in H1:
			h[k] += v * W1[base + k]
	for j in DD:
		var x: float = dn[j]
		if x == 0.0:
			continue
		var base2: int = j * H1
		for k in H1:
			h[k] += x * Wd[base2 + k]
	for j in CC:
		var xc: float = cx[j]
		if xc == 0.0:
			continue
		var base5: int = j * H1
		for k in H1:
			h[k] += xc * Wc[base5 + k]
	for k in H1:
		h[k] = tanh(h[k])
	var h2 := PackedFloat32Array()
	h2.resize(H2)
	for m in H2:
		h2[m] = B2[m]
	for j in CC:
		var xc2: float = cx[j]
		if xc2 == 0.0:
			continue
		var base6: int = j * H2
		for m in H2:
			h2[m] += xc2 * Wc2[base6 + m]
	for k in H1:
		var hk: float = h[k]
		var base3: int = k * H2
		for m in H2:
			h2[m] += hk * W2[base3 + m]
	for m in H2:
		h2[m] = tanh(h2[m])
	var out := PackedFloat32Array()
	out.resize(N)
	for o in N:
		out[o] = B3[o]
	for m in H2:
		var hm: float = h2[m]
		var base4: int = m * N
		for o in N:
			out[o] += hm * W3[base4 + o]
	for o in N:
		if SG[o] == 1:
			out[o] = tanh(out[o])
		else:
			out[o] = 1.0 / (1.0 + exp(-clampf(out[o], -30.0, 30.0)))
	return out


static func forward(text: String, ctx: PackedFloat32Array = PackedFloat32Array()) -> PackedFloat32Array:
	load_weights()
	var tk: Dictionary = tokens(text)
	return forward_tokens(tk["tok"], ctx)


static func _to_frame(out: PackedFloat32Array) -> Dictionary:
	var fr: Dictionary = {}
	for i in N:
		fr[NAMES[i]] = out[i]
	return fr


static func frame(text: String) -> Dictionary:
	## один указ -> {имя: число}; плюс служебное «_isos», «_nums», «_text»
	load_weights()
	var tk: Dictionary = tokens(text)
	var fr: Dictionary = _to_frame(forward_tokens(tk["tok"]))
	var p: Dictionary = parse_numbers(text, tk)
	fr["_isos"] = tk["isos"]
	fr["_nums"] = tk["nums"]
	fr["_text"] = text
	fr["_parse"] = p
	return fr


static func sentences(text: String) -> PackedStringArray:
	var res := PackedStringArray()
	var cur := ""
	for i in text.length():
		var ch: String = text[i]
		if ch == "\n" or ch == "!" or ch == "?" or ch == ";" or (ch == "." and not (i > 0 and i + 1 < text.length() and text[i - 1].is_valid_int() and text[i + 1].is_valid_int())):
			if cur.strip_edges().length() >= 3:
				res.append_array(_split_clauses(cur.strip_edges()))
			cur = ""
		else:
			cur += ch
	if cur.strip_edges().length() >= 3:
		res.append_array(_split_clauses(cur.strip_edges()))
	return res


const CONJ := ["и", "а", "но", "плюс", "также", "еще", "затем", "потом"]


static func _infinitive(w: String) -> bool:
	## инфинитив («снизить») или обещание от первого лица («снижу», «увеличим», «построю»)
	if w.length() < 5:
		return false
	if w.ends_with("ть") or w.ends_with("ти") or w.ends_with("чь"):
		return true
	if w.ends_with("ю") or w.ends_with("им") or w.ends_with("ем") or w.ends_with("ём"):
		return true
	return w.ends_with("у") and w[w.length() - 2] in "жчшщ"


static func _split_clauses(s: String) -> PackedStringArray:
	## «Снизить налоги и увеличить расходы на науку» -> два указа: «и/запятая + глагол изменения» начинает новую часть
	var words: PackedStringArray = s.split(" ", false)
	var res := PackedStringArray()
	var cur: PackedStringArray = PackedStringArray()
	var has_dir := false
	var i := 0
	while i < words.size():
		var w: String = words[i]
		var wl: String = norm(w)
		var cut := false
		var skip := 0
		if has_dir and cur.size() >= 2 and wl != "":
			if wl in CONJ and i + 1 < words.size():
				var nx: String = norm(words[i + 1])
				if _infinitive(nx) and (_starts(nx, dir_up) or _starts(nx, dir_down)):
					cut = true
					skip = 1
			elif words[i - 1].ends_with(",") and _infinitive(wl) and (_starts(wl, dir_up) or _starts(wl, dir_down)):
				cut = true
		if cut:
			res.append(" ".join(cur).trim_suffix(",").strip_edges())
			cur = PackedStringArray()
			has_dir = false
			i += skip
			continue
		cur.append(w)
		if wl != "" and (_starts(wl, dir_up) or _starts(wl, dir_down)):
			has_dir = true
		i += 1
	if cur.size() > 0:
		res.append(" ".join(cur).trim_suffix(",").strip_edges())
	return res


static func orders(text: String, min_coherent: float = 0.5) -> Array:
	## текст из нескольких предложений -> список осмысленных указов (кадров) по порядку
	var res: Array = []
	for s in sentences(text):
		var fr: Dictionary = frame(s)
		if float(fr["coherent"]) >= min_coherent:
			res.append(fr)
	return res


static func speech(text: String) -> Dictionary:
	## речь/программа кандидата -> суммарный кадр (рычаги складываются и режутся до ±1, остальное — максимум) + части
	var parts: Array = []
	var agg: Dictionary = {}
	for nm in NAMES:
		agg[nm] = 0.0
	var ncoh := 0
	for s in sentences(text):
		var fr: Dictionary = frame(s)
		var coh: float = float(fr["coherent"])
		parts.append({"text": s, "coherent": coh, "frame": fr})
		if coh < 0.5:
			continue
		ncoh += 1
		for nm in NAMES:
			if nm == "coherent":
				continue
			var v: float = float(fr[nm])
			if SG[IX[nm]] == 1:
				agg[nm] = clampf(float(agg[nm]) + v, -1.0, 1.0)
			else:
				agg[nm] = maxf(float(agg[nm]), v)
	agg["coherent"] = 1.0 if ncoh > 0 else 0.0
	return {"frame": agg, "parts": parts, "n": ncoh}


# ------------------------------------------------------------------ числа из текста (точные значения, которых сеть не видит)
static func parse_numbers(text: String, tk: Dictionary = {}) -> Dictionary:
	## age_min/age_max (-1 = нет), percent, amount_usd, factor, years, hour, isos, all_countries
	if tk.is_empty():
		tk = tokens(text)
	var words: PackedStringArray = tk["words"]
	var spans: Array = tk["spans"]
	var r := {"age_min": -1, "age_max": -1, "percent": -1.0, "amount_usd": -1.0, "factor": -1.0, "years": -1.0, "hour": -1, "isos": tk["isos"], "all_countries": false}
	var lt: String = " " + " ".join(words) + " "
	for w in WORLD_WORDS:
		if lt.contains(" " + w + " "):
			r["all_countries"] = true
			break
	var si := 0
	while si < spans.size():
		var sp: Array = spans[si]
		var s: int = int(sp[0])
		var e: int = int(sp[1])
		var v: float = float(sp[2])
		var nxt: String = words[e] if e < words.size() else ""
		var prv: Array = []
		for k in range(maxi(0, s - 3), s):
			prv.append(words[k])
		var yrs: bool = nxt.begins_with("лет") or nxt.begins_with("год") or nxt.begins_with("летн")
		var younger: bool = prv.has("меньше") or prv.has("младше") or prv.has("моложе") or prv.has("ниже") or (prv.has("до") and yrs)
		var older: bool = prv.has("старше") or prv.has("свыше") or (prv.has("за") and (prv.has("кому") or prv.has("кто"))) or (prv.has("больше") and (prv.has("кому") or prv.has("кто")))
		# диапазон «от 18 до 30 лет», «20-30 лет»
		var rng_end := -1.0
		if si + 1 < spans.size() and int(spans[si + 1][0]) - e <= 1:
			var mid: String = words[e] if e < int(spans[si + 1][0]) else ""
			if mid == "до" or mid == "" or mid == "по":
				var e2: int = int(spans[si + 1][1])
				var after: String = words[e2] if e2 < words.size() else ""
				if after.begins_with("лет") or after.begins_with("год") or prv.has("от") or prv.has("возрасте"):
					rng_end = float(spans[si + 1][2])
		if rng_end >= 0.0 and (yrs or true) and v <= 120.0 and rng_end <= 120.0:
			r["age_min"] = int(v)
			r["age_max"] = int(rng_end)
			si += 2
			continue
		if nxt.begins_with("процент"):
			r["percent"] = v
		elif nxt.begins_with("доллар") or nxt.begins_with("долл") or nxt.begins_with("евро"):
			r["amount_usd"] = v
		elif nxt.begins_with("рубл"):
			r["amount_usd"] = v / 90.0
		elif nxt.begins_with("раз") and (prv.has("в") or prv.has("вдвое")):
			r["factor"] = v
		elif nxt.begins_with("час"):
			var hh: int = int(v)
			if lt.contains("вечера") and hh < 12:
				hh += 12
			r["hour"] = hh
		elif (nxt.begins_with("вечер") or nxt == "ночи" or nxt == "утра" or nxt == "дня") and v <= 24.0:
			var h2: int = int(v)
			if nxt.begins_with("вечер") and h2 < 12:
				h2 += 12
			elif nxt == "ночи" and h2 == 12:
				h2 = 0
			elif nxt == "дня" and h2 < 12:
				h2 += 12
			r["hour"] = h2
		elif yrs and v <= 120.0 and younger:
			r["age_max"] = int(v) - 1
		elif yrs and v <= 120.0 and older:
			r["age_min"] = int(v) + 1
		elif younger and v <= 120.0 and nxt == "":
			r["age_max"] = int(v) - 1
		elif older and v <= 120.0 and nxt == "":
			r["age_min"] = int(v) + 1
		elif yrs:
			r["years"] = v
		elif nxt.begins_with("месяц"):
			r["years"] = v / 12.0
		elif v >= 100.0 and float(r["amount_usd"]) < 0.0 and (prv.has("по") or prv.has("выдать") or prv.has("дать") or prv.has("штраф") or prv.has("выплатить")):
			r["amount_usd"] = v
		si += 1
	return r


static func top(fr: Dictionary, prefix: String, thr: float = 0.35) -> Array:
	## сильные метки раздела: [[имя, значение]] по убыванию модуля
	var res: Array = []
	for nm in NAMES:
		if nm.begins_with(prefix) and absf(float(fr[nm])) >= thr:
			res.append([nm, float(fr[nm])])
	res.sort_custom(func(a, b): return absf(float(a[1])) > absf(float(b[1])))
	return res


static func describe(fr: Dictionary) -> String:
	## короткое объяснение «как я понял указ»
	var parts: PackedStringArray = PackedStringArray()
	for nm in NAMES:
		if nm == "magnitude" or nm == "coherent" or nm.begins_with("g_"):
			continue
		var v: float = float(fr[nm])
		var is_sg: bool = SG[IX[nm]] == 1
		if is_sg and absf(v) >= 0.3:
			parts.append("%s %s" % [LABELS[nm], ("↑" if v > 0 else "↓")])
		elif not is_sg and v >= 0.5:
			parts.append(String(LABELS[nm]))
	var gs: PackedStringArray = PackedStringArray()
	for nm in NAMES:
		if nm.begins_with("g_") and float(fr[nm]) >= 0.45:
			gs.append(String(LABELS[nm]))
	var s: String = ", ".join(parts)
	if gs.size() > 0:
		s += " | кого касается: " + ", ".join(gs)
	return s
