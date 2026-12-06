class_name News
extends RefCounted
## Новости. Решения «редакции» принимает НАСТОЯЩАЯ нейросеть NewsNet, обученная на Python (tools/train_news.py, numpy):
## 165 входных признаков -> tanh(256) -> tanh(192) -> 95 выходов (охват, важность, угол подачи, стиль, издание,
## как назвать героя, эпитет, советы зрителям, продолжения, влияние на мир). Игра НЕ обучает сеть, а читает
## data/news_weights.bin и data/news_meta.json. Слова берутся из банка фраз data/news_bank.json (tools/news_bank.py),
## падежи стран — из data/news_forms.json. Тексты собирает этот файл: слоты, род героя и страны, числа.
##
## Любой модуль игры вызывает News.emit(g, "вид_события", {поля}) — модуль сам соберёт признаки, спросит сеть,
## напишет заметку, добавит её в ленту g.feed и применит последствия (страх, слава, паника, розыск, подражатели…).

const CRIME := ["brawl", "assault", "murder", "attempted_murder", "arson", "theft", "robbery", "fraud", "cyberattack", "doxxing", "cyberbullying",
	"drugs", "bribery", "vandalism", "terror", "bioterror", "sabotage", "kidnapping", "extortion", "prison_escape", "draft_evasion"]
const KMAP := {"драка": "brawl", "избиение": "assault", "убийство": "murder", "покушение на убийство": "attempted_murder", "хулиганство": "vandalism",
	"кража": "theft", "ограбление": "robbery", "кибератака": "cyberattack", "торговля наркотиками": "drugs", "хранение наркотиков": "drugs",
	"вандализм/нарушение порядка": "vandalism", "доксинг": "doxxing", "травля/кибербуллинг": "cyberbullying", "поджог": "arson",
	"биотерроризм": "bioterror", "терроризм/мятеж": "terror", "терроризм": "terror", "дача взятки": "bribery", "уклонение от призыва": "draft_evasion",
	"мошенничество": "fraud", "вымогательство": "extortion", "похищение": "kidnapping", "диверсия": "sabotage", "побег из тюрьмы": "prison_escape"}
const CNOUN := {"brawl": ["хулиган", "хулиганка"], "assault": ["нападавший", "нападавшая"], "murder": ["убийца", "убийца"], "attempted_murder": ["преступник", "преступница"],
	"arson": ["поджигатель", "поджигательница"], "theft": ["вор", "воровка"], "robbery": ["грабитель", "грабительница"], "fraud": ["мошенник", "мошенница"],
	"cyberattack": ["хакер", "хакер"], "doxxing": ["хакер", "хакер"], "cyberbullying": ["тролль", "тролль"], "drugs": ["наркоторговец", "наркоторговка"],
	"bribery": ["взяточник", "взяточница"], "vandalism": ["вандал", "вандалка"], "terror": ["террорист", "террористка"], "bioterror": ["биотеррорист", "биотеррористка"],
	"sabotage": ["диверсант", "диверсантка"], "kidnapping": ["похититель", "похитительница"], "extortion": ["вымогатель", "вымогательница"],
	"prison_escape": ["беглец", "беглянка"], "draft_evasion": ["уклонист", "уклонистка"]}
const VROLE := {"mother": [["мать", "мать", "матери"], ["мать", "мать", "матери"]], "father": [["отец", "отца", "отца"], ["отец", "отца", "отца"]],
	"sibling": [["брат", "брата", "брата"], ["сестра", "сестру", "сестры"]], "partner": [["супруг", "супруга", "супруга"], ["супруга", "супругу", "супруги"]],
	"friend": [["друг", "друга", "друга"], ["подруга", "подругу", "подруги"]], "neighbor": [["сосед", "соседа", "соседа"], ["соседка", "соседку", "соседки"]],
	"classmate": [["одноклассник", "одноклассника", "одноклассника"], ["одноклассница", "одноклассницу", "одноклассницы"]],
	"coworker": [["коллега", "коллегу", "коллеги"], ["коллега", "коллегу", "коллеги"]], "teacher": [["учитель", "учителя", "учителя"], ["учительница", "учительницу", "учительницы"]]}
const AGE_B := [[0, 14], [14, 18], [18, 30], [30, 50], [50, 65], [65, 200]]
## фоновые новости: вид, вес, область (0 местная, 1 национальная, 2 как придётся), вред
const BG := [["sport", 3.0, 2, 0.0], ["tech", 2.0, 2, 0.0], ["econ_data", 2.0, 1, 0.0], ["weather", 2.0, 0, 0.3], ["culture", 2.0, 2, 0.0], ["celeb_scandal", 1.5, 1, 0.0],
	["theft", 1.4, 0, 0.1], ["robbery", 1.0, 0, 0.5], ["assault", 1.0, 0, 0.6], ["murder", 1.0, 0, 1.0], ["fraud", 0.8, 1, 0.1], ["cyberattack", 0.5, 1, 0.1],
	["drugs", 0.6, 0, 0.2], ["vandalism", 0.4, 0, 0.1], ["bribery", 0.5, 1, 0.0], ["arson", 0.4, 0, 0.7], ["kidnapping", 0.25, 0, 0.7], ["terror", 0.03, 1, 1.0],
	["award", 1.0, 2, 0.0], ["discovery", 0.8, 2, 0.0], ["invention", 0.6, 2, 0.0], ["film", 0.8, 2, 0.0], ["game", 0.5, 2, 0.0], ["book", 0.6, 2, 0.0],
	["album", 0.6, 2, 0.0], ["sport_title", 0.8, 2, 0.0], ["viral", 0.6, 2, 0.0], ["app", 0.3, 2, 0.0], ["ipo", 0.4, 1, 0.0], ["bankruptcy", 0.6, 1, 0.0],
	["donation", 0.5, 2, 0.0], ["lottery", 0.7, 0, 0.0], ["business_launch", 0.6, 0, 0.0], ["hero", 0.6, 0, 0.0], ["accident", 1.0, 0, 0.6], ["death", 0.7, 2, 0.2],
	["marriage", 0.5, 2, 0.0], ["divorce", 0.3, 2, 0.0], ["birth", 0.3, 2, 0.0], ["illness", 0.4, 2, 0.2], ["cure", 0.3, 2, 0.0], ["protest", 0.5, 1, 0.3],
	["law", 0.6, 1, 0.0], ["decree", 0.4, 1, 0.0], ["take_office", 0.4, 1, 0.0], ["pol_scandal", 0.6, 1, 0.0], ["sanctions", 0.15, 2, 0.0], ["local_conflict", 0.1, 2, 0.6]]

static var ok := false
static var D := 0
static var H1 := 0
static var H2 := 0
static var NO := 0
static var W1 := PackedFloat32Array()
static var B1 := PackedFloat32Array()
static var W2 := PackedFloat32Array()
static var B2 := PackedFloat32Array()
static var W3 := PackedFloat32Array()
static var B3 := PackedFloat32Array()
static var FIX: Dictionary = {}
static var HEAD: Dictionary = {}
static var L: Dictionary = {}
static var BANK: Dictionary = {}
static var FORMS: Dictionary = {}
static var bg_total := 0.0
static var touched := 0       # сколько преступлений зафиксировано (для проверки «преступление уже породило новость»)
static var emitted := 0       # сколько заметок опубликовано за всё время (для проверки «действие уже породило новость»)


static func load_all() -> bool:
	if ok:
		return true
	var mt: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/news_meta.json"))
	if typeof(mt) != TYPE_DICTIONARY:
		return false
	D = int(mt["D"])
	H1 = int(mt["H1"])
	H2 = int(mt["H2"])
	NO = int(mt["NOUT"])
	FIX.clear()
	var feats: Array = mt["feats"]
	for i in feats.size():
		FIX[String(feats[i])] = i
	HEAD = mt["heads"]
	L = {}
	for k in ["frames", "styles", "outlets", "nmodes", "epithets", "advice", "follow", "impact", "stages", "kinds", "ak"]:
		L[k] = mt[k]
	var f := FileAccess.open("res://data/news_weights.bin", FileAccess.READ)
	if f == null:
		return false
	W1 = f.get_buffer(D * H1 * 4).to_float32_array()
	B1 = f.get_buffer(H1 * 4).to_float32_array()
	W2 = f.get_buffer(H1 * H2 * 4).to_float32_array()
	B2 = f.get_buffer(H2 * 4).to_float32_array()
	W3 = f.get_buffer(H2 * NO * 4).to_float32_array()
	B3 = f.get_buffer(NO * 4).to_float32_array()
	f.close()
	var bk: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/news_bank.json"))
	var fm: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/news_forms.json"))
	if typeof(bk) != TYPE_DICTIONARY or typeof(fm) != TYPE_DICTIONARY:
		return false
	BANK = bk
	FORMS = fm
	bg_total = 0.0
	for r in BG:
		bg_total += float(r[1])
	ok = true
	return true


# ------------------------------------------------------------------ состояние в Sim
static func state(g: Sim) -> Dictionary:
	var s: Dictionary = g.news_state
	var d := {"nick": "", "panic": 0.0, "copycat": 0.0, "manhunt_m": 0, "spot_m": 0, "spot_lvl": 0, "sat": 0, "kc": {}, "rank": {}, "fol": [], "fl": 0, "n": 0}
	for k in d:
		if not s.has(k):
			s[k] = d[k]
	return s


# ------------------------------------------------------------------ признаки (зеркало news_spec.featurize)
static func _l10(x: float) -> float:
	return log(maxf(x, 1.0)) / log(10.0)       # аргумент всегда ≥ 1; отрицательная сумма не должна давать NaN


static func features(ev: Dictionary) -> PackedFloat32Array:
	var f := PackedFloat32Array()
	f.resize(D)
	f[int(FIX["k_" + String(ev["kind"])])] = 1.0
	f[int(FIX["st_" + String(ev.get("stage", "none"))])] = 1.0
	var gdp := maxf(300.0, float(ev.get("gdp_pc", 8000.0)))
	var vic := float(ev.get("victims", 0))
	var prior := float(ev.get("prior", 0))
	f[int(FIX["sev"])] = clampf(float(ev.get("sev", 0.0)), 0.0, 1.0)
	f[int(FIX["log_vic"])] = clampf(log(1.0 + vic) / log(2.0) / 7.0, 0.0, 1.0)
	f[int(FIX["prior"])] = clampf(log(1.0 + prior) / log(2.0) / 4.0, 0.0, 1.0)
	f[int(FIX["serial"])] = 1.0 if prior >= 2.0 else 0.0
	f[int(FIX["mass"])] = 1.0 if vic >= 4.0 else 0.0
	f[int(FIX["loot"])] = clampf(_l10(1.0 + float(ev.get("loot", 0.0)) / gdp) / 4.0, 0.0, 1.0)
	f[int(FIX["amt"])] = clampf(_l10(1.0 + float(ev.get("amount", 0.0))) / 12.0, 0.0, 1.0)
	f[int(FIX["deaths"])] = clampf(_l10(1.0 + float(ev.get("deaths", 0.0))) / 9.0, 0.0, 1.0)
	f[int(FIX["affected"])] = clampf(_l10(1.0 + float(ev.get("affected", 0.0))) / 10.0, 0.0, 1.0)
	f[int(FIX["success"])] = clampf(float(ev.get("success", 0.5)), 0.0, 1.0)
	f[int(FIX["novelty"])] = clampf(float(ev.get("novelty", 0.3)), 0.0, 1.0)
	f[int(FIX["scope_" + String(ev.get("scope", "local"))])] = 1.0
	f[int(FIX["who_" + String(ev.get("who", "third"))])] = 1.0
	f[int(FIX["minors"])] = 1.0 if int(ev.get("minors", 0)) != 0 else 0.0
	var age := float(ev.get("a_age", 30.0))
	for i in AGE_B.size():
		if age >= float(AGE_B[i][0]) and age < float(AGE_B[i][1]):
			f[int(FIX["age_%d" % i])] = 1.0
	f[int(FIX["a_fem"])] = 1.0 if int(ev.get("a_fem", 0)) != 0 else 0.0
	f[int(FIX["role_" + String(ev.get("a_role", "other"))])] = 1.0
	f[int(FIX["a_fame"])] = clampf(float(ev.get("a_fame", 0.0)) / 100.0, 0.0, 1.0)
	f[int(FIX["a_infamy"])] = clampf(float(ev.get("a_infamy", 0.0)) / 100.0, 0.0, 1.0)
	f[int(FIX["a_wanted"])] = clampf(float(ev.get("a_wanted", 0.0)), 0.0, 1.0)
	f[int(FIX["a_nw"])] = clampf(_l10(1.0 + maxf(0.0, float(ev.get("a_nw", 0.0)))) / 12.0, 0.0, 1.0)
	f[int(FIX["a_rank"])] = clampf(float(ev.get("a_rank", 0.0)), 0.0, 1.0)
	f[int(FIX["order"])] = clampf(float(ev.get("order", 0.5)), 0.0, 1.0)
	f[int(FIX["wealth"])] = clampf(float(ev.get("wealth", 0.5)), 0.0, 1.0)
	f[int(FIX["integrity"])] = clampf(float(ev.get("integrity", 0.5)), 0.0, 1.0)
	f[int(FIX["harsh"])] = clampf(float(ev.get("harsh", 1.0)) / 4.0, 0.0, 1.0)
	f[int(FIX["press"])] = clampf(float(ev.get("press", 0.5)), 0.0, 1.0)
	f[int(FIX["war"])] = clampf(float(ev.get("war", 0.0)), 0.0, 1.0)
	f[int(FIX["tension"])] = clampf(float(ev.get("tension", 0.15)) / 1.6, 0.0, 1.0)
	f[int(FIX["recession"])] = 1.0 if int(ev.get("recession", 0)) != 0 else 0.0
	f[int(FIX["pandemic"])] = clampf(float(ev.get("pandemic", 0.0)), 0.0, 1.0)
	f[int(FIX["pop"])] = clampf((_l10(maxf(float(ev.get("pop", 1.0e7)), 1.0)) - 4.0) / 5.0, 0.0, 1.0)
	f[int(FIX["sat"])] = clampf(float(ev.get("sat", 0.0)) / 8.0, 0.0, 1.0)
	var vec: Variant = ev.get("vec", null)
	if vec != null:
		var ak: Array = L["ak"]
		for i in ak.size():
			f[int(FIX["v_" + String(ak[i])])] = clampf(float(vec[i]), 0.0, 1.0)
	for i in D:
		if is_nan(f[i]) or is_inf(f[i]):
			f[i] = 0.0
	return f


# ------------------------------------------------------------------ нейросеть
static func forward(f: PackedFloat32Array) -> PackedFloat32Array:
	var h1 := B1.duplicate()
	for i in D:
		var x: float = f[i]
		if x == 0.0:
			continue
		var base := i * H1
		for j in H1:
			h1[j] += x * W1[base + j]
	for j in H1:
		h1[j] = tanh(h1[j])
	var h2 := B2.duplicate()
	for i in H1:
		var x2: float = h1[i]
		var base2 := i * H2
		for j in H2:
			h2[j] += x2 * W2[base2 + j]
	for j in H2:
		h2[j] = tanh(h2[j])
	var z := B3.duplicate()
	for i in H2:
		var x3: float = h2[i]
		var base3 := i * NO
		for j in NO:
			z[j] += x3 * W3[base3 + j]
	for hn in HEAD:
		var a := int(HEAD[hn][0])
		var b := int(HEAD[hn][1])
		if String(HEAD[hn][2]) == "softmax":
			var mx: float = z[a]
			for j in range(a, b):
				mx = maxf(mx, z[j])
			var s := 0.0
			for j in range(a, b):
				z[j] = exp(z[j] - mx)
				s += z[j]
			for j in range(a, b):
				z[j] /= s
		else:
			for j in range(a, b):
				z[j] = 1.0 / (1.0 + exp(-z[j]))
	return z


static func _sample(p: PackedFloat32Array, a: int, b: int, sharp: float = 1.0, mul: PackedFloat32Array = PackedFloat32Array()) -> int:
	var tot := 0.0
	for i in range(a, b):
		var w: float = pow(maxf(p[i], 1e-6), sharp)
		if mul.size() == b - a:
			w *= mul[i - a]
		tot += w
	var r := randf() * tot
	for i in range(a, b):
		var w2: float = pow(maxf(p[i], 1e-6), sharp)
		if mul.size() == b - a:
			w2 *= mul[i - a]
		r -= w2
		if r <= 0.0:
			return i - a
	return b - a - 1


static func decide(ev: Dictionary) -> Dictionary:
	var p := forward(features(ev))
	var d := {}
	var hd := HEAD
	d["p"] = p
	var ca := int(hd["cov"][0])
	d["cov"] = _sample(p, ca, int(hd["cov"][1]), 2.0)
	d["imp"] = p[int(hd["imp"][0])]
	d["frame"] = String(L["frames"][_sample(p, int(hd["frame"][0]), int(hd["frame"][1]), 1.5)])
	var outlet_i := _sample(p, int(hd["outlet"][0]), int(hd["outlet"][1]), 1.5)
	d["outlet"] = String(L["outlets"][outlet_i])
	var sbo: Array = BANK["style_by_outlet"][String(d["outlet"])]
	var mul := PackedFloat32Array()
	for x in sbo:
		mul.append(pow(float(x), 0.6))
	d["style"] = String(L["styles"][_sample(p, int(hd["style"][0]), int(hd["style"][1]), 1.2, mul)])
	d["nmode"] = String(L["nmodes"][_sample(p, int(hd["nmode"][0]), int(hd["nmode"][1]), 1.5)])
	d["epithet"] = String(L["epithets"][_sample(p, int(hd["epithet"][0]), int(hd["epithet"][1]), 1.5)])
	var adv: Array = []
	var aa := int(hd["advice"][0])
	for i in L["advice"].size():
		if p[aa + i] > 0.5:
			adv.append(String(L["advice"][i]))
	d["advice"] = adv
	var fol: Array = []
	var fa := int(hd["follow"][0])
	for i in L["follow"].size():
		if p[fa + i] > 0.5:
			fol.append(String(L["follow"][i]))
	d["follow"] = fol
	var imp := {}
	var ia := int(hd["impact"][0])
	for i in L["impact"].size():
		imp[String(L["impact"][i])] = p[ia + i]
	d["impact"] = imp
	return d


# ------------------------------------------------------------------ сборка текста
static func _cap(s: String) -> String:
	if s == "":
		return s
	return s.substr(0, 1).to_upper() + s.substr(1)


static func _pl(n: int, one: String, few: String, many: String) -> String:
	var m100 := n % 100
	var m10 := n % 10
	if m100 >= 11 and m100 <= 14:
		return many
	if m10 == 1:
		return one
	if m10 >= 2 and m10 <= 4:
		return few
	return many


static func _num(x: float) -> String:
	if x >= 1.0e6:
		return ("%.1f" % (x / 1.0e6)).replace(".0", "").replace(".", ",") + " млн"
	if x >= 1.0e3:
		return "%d тыс." % int(round(x / 1.0e3))
	return str(int(x))


static func _slot(tok: String, c: Dictionary) -> String:
	if tok.contains("|"):
		var a := tok.split("|")
		return a[mini(int(c.get("vf", 0)), a.size() - 1)]
	var up := false
	if tok.ends_with("^"):
		up = true
		tok = tok.trim_suffix("^")
	var v := String(c.get(tok, ""))
	return _cap(v) if up else v


static func fill(tpl: String, c: Dictionary) -> String:
	var out := ""
	var i := 0
	var n := tpl.length()
	while i < n:
		var ch := tpl[i]
		if ch == "{":
			var j := tpl.find("}", i)
			if j < 0:
				out += ch
				i += 1
				continue
			out += _slot(tpl.substr(i + 1, j - i - 1), c)
			i = j + 1
		elif ch == "<":
			var j2 := tpl.find(">", i)
			if j2 < 0:
				out += ch
				i += 1
				continue
			var alts := tpl.substr(i + 1, j2 - i - 1).split("|")
			var idx := int(c.get("cg", 0)) if alts.size() == 4 else int(c.get("af", 0))
			out += alts[mini(idx, alts.size() - 1)]
			i = j2 + 1
		else:
			out += ch
			i += 1
	return out.replace("  ", " ").strip_edges()


static func _forms(iso: String) -> Dictionary:
	if FORMS.has(iso):
		return FORMS[iso]
	return {"nom": iso, "gen": iso, "loc": "в " + iso, "acc": iso, "ins": iso, "gd": "m"}


static func _age_adj(age: int, fem: bool, case_: int) -> String:
	## «34-летний/летняя»; case_: 0 им., 1 вин. (одушевл.), 2 род.
	if fem:
		return "%d-летн%s" % [age, ["яя", "юю", "ей"][case_]]
	return "%d-летн%s" % [age, ["ий", "его", "его"][case_]]


static func _desc(age: int, fem: bool) -> String:
	var d: Dictionary = BANK["desc"]
	var key := "adult"
	if age < 10:
		key = "child"
	elif age < 14:
		key = "kid"
	elif age < 18:
		key = "teen"
	elif age < 30:
		key = "young"
	elif age >= 65:
		key = "senior"
	return String(d[key][1 if fem else 0])


static func initials(name: String) -> String:
	var parts := name.split(" ", false)
	var out := ""
	for pt in parts:
		if String(pt) != "":
			out += String(pt).substr(0, 1).to_upper() + ". "
	return out.strip_edges()


static func nick_of(g: Sim) -> String:
	var s := state(g)
	if String(s["nick"]) == "":
		s["nick"] = String(U.pick(BANK["nicks"]))
	return String(s["nick"])


static func _actor_str(ev: Dictionary, dec: Dictionary, g: Sim) -> String:
	var a: Dictionary = ev.get("actor", {})
	var fem := bool(a.get("female", false))
	var age := int(a.get("age", 30))
	var kind := String(ev["kind"])
	var known := bool(ev.get("known", true))
	var mode := String(dec.get("nmode", "full"))
	var crime := kind in CRIME
	if crime and age < 18 and mode != "nick":
		mode = "anon"           # несовершеннолетних правонарушителей СМИ не называют
	if not known and mode != "nick":
		mode = "anon"
	var serial := int(ev.get("prior", 0)) >= 2
	var role := String(ev.get("a_role", "other"))
	var noun := ""
	if crime:
		noun = String(CNOUN[kind][1 if fem else 0])
		if kind == "murder" and serial:
			noun = "серийная убийца" if fem else "маньяк"
	else:
		var rn: Array = BANK["role_noun"].get(role, ["", ""])
		noun = String(rn[1 if fem else 0])
		if role in ["worker", "other"] and randf() < 0.7:
			noun = ""
	var epi := String(dec.get("epithet", ""))
	var epi_s := ""
	if epi != "" and epi != "обычный" and not (epi == "молодой" and age < 30) and not (epi == "пожилой" and age < 60) and not (epi == "бывший" and not (role in ["official", "leader", "criminal", "owner"])):
		var ef: Array = BANK["epithet"].get(epi, [epi, epi])
		epi_s = String(ef[1 if (fem and age >= 10) else 0]) + " "
	if mode == "full" and noun == "" and epi_s != "":
		noun = "человек"
	match mode:
		"anon":
			if not known:
				var un := "неизвестная" if fem else "неизвестный"
				return un + (" " + noun if (crime and noun != "") else "")
			var core := noun if (crime and noun != "") else _desc(age, fem)
			var ag := ""
			if age >= 10 and randf() < 0.55:
				ag = _age_adj(age, fem, 0) + " "
			return epi_s + ag + core
		"initials":
			var ini := initials(String(a.get("name", "Н. Н.")))
			var head := noun if noun != "" else _desc(age, fem)
			return head + " " + ini
		"nick":
			var nk := nick_of(g) if g != null else "Тень"
			return (noun + " " if noun != "" else "") + "«" + nk + "»"
		_:
			return epi_s + (noun + " " if noun != "" else "") + String(a.get("name", "неизвестный"))


static func _victim_forms(ev: Dictionary, dec: Dictionary) -> Array:
	var v: Dictionary = ev.get("victim", {})
	var fem := bool(v.get("female", false))
	var age := int(v.get("age", 30))
	var role := String(v.get("role", ""))
	if VROLE.has(role):
		return VROLE[role][1 if fem else 0]
	var bank_v: Dictionary = BANK["victim"]
	var key := "adult"
	if age < 10:
		key = "child"
	elif age < 14:
		key = "kid"
	elif age < 18:
		key = "teen"
	elif age < 30:
		key = "young"
	elif age >= 65:
		key = "senior"
	var base: Array = bank_v[key]["f" if fem else "m"]
	if age >= 14 and randf() < 0.5:
		var f2 := fem
		return [_age_adj(age, f2, 0) + " " + String(base[0]), _age_adj(age, f2, 1) + " " + String(base[1]), _age_adj(age, f2, 2) + " " + String(base[2])]
	return base


static func _ctx(ev: Dictionary, dec: Dictionary, g: Sim) -> Dictionary:
	var c := {}
	var kind := String(ev["kind"])
	var K: Dictionary = BANK["kinds"][kind]
	var iso := String(ev.get("iso", ""))
	var cf := _forms(iso)
	c["C"] = cf["nom"]
	c["Cg"] = cf["gen"]
	c["Cl"] = cf["loc"]
	c["Ca"] = cf["acc"]
	c["Ci"] = cf["ins"]
	c["cg"] = maxi("mfnp".find(String(cf.get("gd", "m"))), 0)
	var tiso := String(ev.get("tiso", ""))
	if tiso == "" or not FORMS.has(tiso):
		var ks: Array = FORMS.keys()
		tiso = String(U.pick(ks))
		if tiso == iso:
			tiso = String(U.pick(ks))
	var tf := _forms(tiso)
	c["T"] = tf["nom"]
	c["Tg"] = tf["gen"]
	c["Tl"] = tf["loc"]
	c["Ta"] = tf["acc"]
	c["Ti"] = tf["ins"]
	c["n"] = K["n"]
	c["N"] = _cap(String(K["n"]))
	c["ng"] = K["g"]
	c["npre"] = K["pre"]
	var a: Dictionary = ev.get("actor", {})
	c["af"] = 1 if bool(a.get("female", false)) else 0
	c["A"] = _actor_str(ev, dec, g)
	var vf: Array = _victim_forms(ev, dec)
	c["V"] = vf[0]
	c["Va"] = vf[1]
	c["Vg"] = vf[2]
	c["vf"] = 1 if bool(ev.get("victim", {}).get("female", false)) else 0
	var vic := int(ev.get("victims", 1))
	c["VICN"] = "%d %s" % [maxi(vic, 1), _pl(maxi(vic, 1), "человек", "человека", "человек")]
	var dd := float(ev.get("deaths", 0.0))
	if dd < 20.0:
		c["DEAD"] = "%d %s" % [int(maxf(dd, 1.0)), _pl(int(maxf(dd, 1.0)), "человек", "человека", "человек")]
	else:
		c["DEAD"] = "около %s человек" % _num(dd)
	c["M"] = U.money(maxf(float(ev.get("amount", 0.0)), float(ev.get("loot", 0.0)))).replace(".0 ", " ")
	var yt := String(ev.get("years_text", ""))
	if yt == "":
		var mo := int(ev.get("months", 0))
		if mo >= 24:
			var yy := int(round(float(mo) / 12.0))
			yt = "%d %s лишения свободы" % [yy, _pl(yy, "год", "года", "лет")]
		elif mo > 0:
			yt = "%d мес. лишения свободы" % mo
		else:
			yt = "реальный срок"
	c["YEARS"] = yt
	c["TURNOUT"] = "%d%%" % int(ev.get("turnout", 55 + randi() % 30))
	c["PLACE"] = String(U.pick(BANK["places"]))
	var nk := nick_of(g) if g != null else "Тень"
	c["NICK"] = nk
	c["NICKQ"] = nk
	c["serial"] = int(ev.get("prior", 0)) >= 2
	var evx := fill(String(U.pick(K["evx"])), c)
	c["evx"] = evx
	var eva := fill(String(U.pick(K["ev"])), c) if String(ev.get("who", "third")) != "victim" else evx
	c["evA"] = eva
	return c


static func compose(ev: Dictionary, dec: Dictionary, g: Sim) -> Dictionary:
	var kind := String(ev["kind"])
	var K: Dictionary = BANK["kinds"][kind]
	var c := _ctx(ev, dec, g)
	var stage := String(ev.get("stage", "none"))
	var frame := String(dec["frame"])
	var style := String(dec["style"])
	var known := bool(ev.get("known", true))
	var hl := ""
	var lead := ""
	var spec: Array = []
	for sp in BANK["special"]:
		if String(sp["k"]) != kind:
			continue
		var w: Dictionary = sp["when"]
		if w.has("serial") and bool(w["serial"]) != bool(c["serial"]):
			continue
		if w.has("stage") and not (stage in w["stage"]):
			continue
		if w.has("min_amount") and maxf(float(ev.get("amount", 0.0)), float(ev.get("loot", 0.0))) < float(w["min_amount"]):
			continue
		if w.has("min_affected") and float(ev.get("affected", 0.0)) < float(w["min_affected"]):
			continue
		spec.append(sp)
	var crime := kind in CRIME
	if not spec.is_empty() and randf() < 0.85:
		var s2: Dictionary = U.pick(spec)
		hl = fill(String(U.pick(s2["hl"])), c)
		lead = fill(String(U.pick(s2["lead"])), c)
	elif crime and BANK["stage_hl"].has(stage) and randf() < 0.85:
		hl = fill(String(U.pick(BANK["stage_hl"][stage])), c)
		lead = fill(String(U.pick(BANK["stage_lead"][stage])), c)
	else:
		var use_actor: bool = known and String(dec["nmode"]) != "anon" and String(ev.get("who", "third")) != "victim" and not K["ev"].is_empty() and randf() < 0.6
		var tbl: Dictionary = BANK["style_hl_actor"] if use_actor else BANK["style_hl"]
		hl = fill(String(U.pick(tbl[style])), c)
	if lead == "":
		if crime and BANK["stage_lead"].has(stage) and randf() < 0.7:
			lead = fill(String(U.pick(BANK["stage_lead"][stage])), c)
		elif BANK["lead"].has(frame) and randf() < 0.65:
			lead = fill(String(U.pick(BANK["lead"][frame])), c)
	var det := fill(String(U.pick(K["det"])), c) if not K["det"].is_empty() else ""
	var det_ok := stage in ["none", "committed", "wanted"] or not crime
	if det != "" and ((lead == "") or (det_ok and spec.is_empty() and randf() < 0.8)):
		lead = (lead + " " + det).strip_edges()
	hl = _cap(hl)
	var adv: Array = []
	for ad in dec["advice"]:
		if adv.size() >= 3:
			break
		if BANK["advice"].has(ad):
			adv.append(fill(String(U.pick(BANK["advice"][ad])), c))
	var oname := String(U.pick(BANK["outlet_names"][String(dec["outlet"])]))
	return {"t": hl, "lead": lead, "adv": adv, "outlet": String(dec["outlet"]), "oname": oname, "tag": String(BANK["outlet_tag"][String(dec["outlet"])]), "ctx": c}


# ------------------------------------------------------------------ событие из состояния игры
static func _role_of(g: Sim) -> String:
	var p := g.p
	if Polity.is_pres(g):
		return "leader"
	if p.office > 0:
		return "official"
	if p.stage in ["school", "college", "uni", "grad"]:
		return "student"
	if p.record > 0.3 or p.gang or p.wanted > 0.2:
		return "criminal"
	if not p.businesses.is_empty():
		return "owner"
	if float(p.rep["fame"]) >= 40.0:
		return "celeb"
	if not p.job.is_empty():
		return "worker"
	if p.age_years() >= 65:
		return "retired"
	return "other"


static func ctx_of(g: Sim, iso: String) -> Dictionary:
	## признаки среды для страны iso (для игрока — с учётом свободы прессы президента)
	var c: Dictionary = Data.by_iso[iso] if Data.by_iso.has(iso) else g.c
	var integ := float(c["integrity"])
	var wealth := float(c["wealth"])
	var press := clampf(0.12 + 0.72 * (0.55 * integ + 0.45 * wealth), 0.0, 1.0)
	if iso == g.p.iso and Polity.is_pres(g):
		press = clampf(press + 0.6 * Polity.lev(g, "press_free"), 0.0, 1.0)
	var pan := 0.0
	for pa in g.w.active_pandemics():
		pan = maxf(pan, g.w.pandemic_i(pa, iso))
	return {"order": float(c["order"]), "wealth": wealth, "integrity": integ, "harsh": float(c["harsh"]), "press": press,
		"war": clampf(g.w.war_of(iso), 0.0, 1.0), "tension": g.w.tension, "recession": 1 if g.w.recession > 0 else 0,
		"pandemic": clampf(pan * 40.0, 0.0, 1.0), "pop": float(c["pop"]), "gdp_pc": float(c["gdp_pc"]), "iso": iso}


static func base_ev(g: Sim, kind: String) -> Dictionary:
	var p := g.p
	var s := state(g)
	var ev := ctx_of(g, p.iso)
	ev["kind"] = kind
	ev["stage"] = "none"
	ev["scope"] = "local"
	ev["who"] = "self"
	ev["victims"] = 0
	ev["prior"] = 0
	ev["loot"] = 0.0
	ev["amount"] = 0.0
	ev["deaths"] = 0.0
	ev["affected"] = 0.0
	ev["success"] = 0.6
	ev["novelty"] = 0.3
	ev["minors"] = 1 if p.age_years() < 18 and kind in CRIME else 0
	ev["a_age"] = float(p.age_years())
	ev["a_fem"] = 1 if p.female else 0
	ev["a_role"] = _role_of(g)
	ev["a_fame"] = float(p.rep["fame"])
	ev["a_infamy"] = float(p.rep["infamy"])
	ev["a_wanted"] = p.wanted
	var nw := g.net_worth()
	ev["a_nw"] = maxf(nw, 0.0)
	ev["a_rank"] = clampf(_l10(1.0 + maxf(nw, 0.0) / maxf(float(g.c["gdp_pc"]), 300.0)) / 6.0, 0.0, 1.0)
	ev["sev"] = 0.3
	ev["sat"] = mini(8, int(s["sat"]))
	ev["known"] = true
	ev["actor"] = {"name": p.name, "female": p.female, "age": p.age_years(), "role": ev["a_role"]}
	return ev


static func actor_from_name(name: String) -> Dictionary:
	## пол по русскому окончанию фамилии/имени (для кандидатов, у которых хранится только строка)
	var parts := name.split(" ", false)
	var last := String(parts[parts.size() - 1]) if parts.size() > 0 else ""
	var fem := last.ends_with("а") or last.ends_with("я") or last.ends_with("ова") or last.ends_with("ева")
	return {"name": name, "female": fem, "age": 55}


static func _npc_dict(n: Npc) -> Dictionary:
	if n == null:
		return {}
	return {"name": n.name, "female": n.female, "age": int(n.age), "role": n.role}


static func emit(g: Sim, kind: String, extra: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	## главный вход: событие об игроке/его окружении/стране -> нейросеть -> заметка в ленте
	if not load_all() or g == null or g.p == null:
		return {}
	var ev := base_ev(g, kind)
	for k in extra:
		ev[k] = extra[k]
	return publish(g, ev, opts)


static func publish(g: Sim, ev: Dictionary, opts: Dictionary = {}) -> Dictionary:
	if not load_all():
		return {}
	var s := state(g)
	ev["sat"] = mini(8, int(s["sat"]))
	var dec := decide(ev)
	var cov := int(dec["cov"])
	if cov <= 0:
		return {}
	var tx := compose(ev, dec, g)
	var about_me := String(ev.get("who", "third")) in ["self", "victim"]
	var story := {"y": g.w.year, "m": g.w.month, "age_m": g.p.age_m, "t": tx["t"], "lead": tx["lead"], "adv": tx["adv"], "outlet": tx["outlet"], "oname": tx["oname"],
		"tag": tx["tag"], "cov": cov, "imp": float(dec["imp"]), "frame": dec["frame"], "style": dec["style"], "kind": ev["kind"], "stage": ev.get("stage", "none"),
		"me": about_me, "iso": ev.get("iso", g.p.iso), "id": _next_id(g)}
	emitted += 1
	g.feed.append(story)
	_trim(g)
	if cov >= 2:
		s["sat"] = int(s["sat"]) + 1
	if bool(opts.get("nolog", false)) == false and ((about_me and cov >= 1) or cov >= 3):
		g.say("ТВ: %s" % String(story["t"]), "news")
	apply_impact(g, ev, dec)
	_schedule_follow(g, ev, dec, story)
	return story


# ------------------------------------------------------------------ последствия новости
static func _next_id(g: Sim) -> int:
	var s := state(g)
	s["n"] = int(s["n"]) + 1
	return int(s["n"])


static func _trim(g: Sim) -> void:
	while g.feed.size() > 150:
		g.feed.pop_front()


static func apply_impact(g: Sim, ev: Dictionary, dec: Dictionary) -> void:
	var p := g.p
	var s := state(g)
	var imp: Dictionary = dec["impact"]
	var cov := int(dec["cov"])
	var mine := String(ev.get("who", "third")) in ["self", "victim"]
	var self_w := 1.0 if String(ev.get("who", "third")) == "self" else (0.4 if mine else 0.0)
	if self_w > 0.0:
		p.rep["fame"] = clampf(float(p.rep["fame"]) + 22.0 * float(imp["fame"]) * self_w, 0.0, 100.0)
		p.rep["fear"] = clampf(float(p.rep["fear"]) + 16.0 * float(imp["fear"]) * self_w, 0.0, 100.0)
		p.rep["infamy"] = clampf(float(p.rep["infamy"]) + 14.0 * float(imp["infamy"]) * self_w, 0.0, 100.0)
		p.rep["respect"] = clampf(float(p.rep["respect"]) + 14.0 * float(imp["respect"]) * self_w, 0.0, 100.0)
		if float(imp["infamy"]) > 0.4:
			p.rep["trust"] = clampf(float(p.rep["trust"]) - 8.0 * float(imp["infamy"]), 0.0, 100.0)
	var pan := float(imp["panic"])
	var here := String(ev.get("iso", p.iso)) == p.iso
	if pan > 0.08 and (here or String(ev.get("scope", "local")) == "world"):
		s["panic"] = minf(1.0, float(s["panic"]) + pan * (0.5 if here else 0.25))
	var cc := float(imp["copycat"])
	if cc > 0.08 and here:
		s["copycat"] = minf(1.0, float(s["copycat"]) + cc * 0.6)
	var mh := float(imp["manhunt"])
	if mh > 0.15 and self_w > 0.0 and String(ev.get("stage", "none")) in ["committed", "wanted", "escaped", "none"] and String(ev["kind"]) in CRIME:
		s["manhunt_m"] = maxi(int(s["manhunt_m"]), 2 + int(mh * 8.0))
		g.say("Полиция усилила поиски после выпуска новостей.", "crime")
	var ec := float(imp["econ"]) - 0.5
	if absf(ec) > 0.08 and cov >= 3 and p.invested > 0.0:
		p.invested *= 1.0 + clampf(ec * 0.06, -0.04, 0.04)
	var heat := float(imp["heat"])
	if heat > 0.1 and Polity.is_pres(g) and self_w > 0.0:
		g.pol["approval"] = clampf(float(g.pol["approval"]) - 9.0 * heat, 0.0, 100.0)
		g.pol["unrest"] = clampf(float(g.pol["unrest"]) + 4.0 * heat, 0.0, 100.0)
	if String(ev["kind"]) in ["millionaire", "billionaire", "richest_country", "richest_world"] and self_w > 0.0:
		var lv: int = int({"millionaire": 1, "billionaire": 2, "richest_country": 3, "richest_world": 4}[String(ev["kind"])])
		s["spot_lvl"] = maxi(int(s["spot_lvl"]), lv)
		s["spot_m"] = maxi(int(s["spot_m"]), 6 + 6 * lv)


static func detect_bonus(g: Sim, violent: bool) -> float:
	## общество знает о происшествии: розыск и бдительность повышают шанс раскрытия
	var s := state(g)
	var d := 0.2 * minf(1.0, float(int(s["manhunt_m"])) / 6.0)
	if violent:
		d += 0.12 * float(s["panic"])
	return d


static func street_factor(g: Sim) -> float:
	## множитель уличной преступности для игрока-жертвы: подражатели повышают, паника (бдительность) снижает
	var s := state(g)
	return clampf(1.0 + 1.6 * float(s["copycat"]) - 0.3 * float(s["panic"]), 0.5, 3.0)


# ------------------------------------------------------------------ продолжения
static func _slim(ev: Dictionary) -> Dictionary:
	var e := {}
	for k in ["kind", "stage", "iso", "tiso", "actor", "victim", "victims", "prior", "who", "known", "amount", "loot", "deaths", "a_role", "a_age", "a_fem", "months", "years_text", "turnout"]:
		if ev.has(k):
			e[k] = ev[k]
	return e


static func _schedule_follow(g: Sim, ev: Dictionary, dec: Dictionary, story: Dictionary) -> void:
	var s := state(g)
	var arr: Array = s["fol"]
	for f in dec["follow"]:
		if arr.size() > 40:
			break
		arr.append({"due": g.months + 1 + randi() % 4, "f": f, "ev": _slim(ev), "cov": maxi(1, int(dec["cov"]) - 1), "imp": float(story["imp"]) * 0.7, "outlet": dec["outlet"], "nm": dec["nmode"], "epi": dec["epithet"]})


static func _follow_ok(g: Sim, f: Dictionary) -> bool:
	var ev: Dictionary = f["ev"]
	var p := g.p
	if String(ev.get("who", "third")) != "self" or not (String(ev.get("kind", "")) in CRIME):
		return true
	var open_case := p.case.is_empty() and p.jail_months <= 0
	match String(f["f"]):
		"manhunt", "police_stmt", "documentary", "rumors":
			return open_case and String(ev.get("stage", "none")) in ["committed", "wanted", "escaped"]
		"trial":
			return not p.case.is_empty() or String(ev.get("stage", "none")) == "arrested"
	return true


static func _process_follow(g: Sim) -> void:
	var s := state(g)
	var keep: Array = []
	for fd in s["fol"]:
		var f: Dictionary = fd
		if int(f["due"]) > g.months:
			keep.append(f)
			continue
		if not _follow_ok(g, f):
			continue
		var ev: Dictionary = f["ev"]
		var dec := {"nmode": f.get("nm", "full"), "epithet": f.get("epi", ""), "advice": [], "frame": "human", "style": "report", "outlet": f.get("outlet", "state")}
		var c := _ctx(ev, dec, g)
		var hl := fill(String(U.pick(BANK["follow_hl"][String(f["f"])])), c)
		var lead := fill(String(U.pick(BANK["follow"][String(f["f"])])), c)
		var oname := String(U.pick(BANK["outlet_names"][String(f.get("outlet", "state"))]))
		var story := {"y": g.w.year, "m": g.w.month, "age_m": g.p.age_m, "t": _cap(hl), "lead": lead, "adv": [], "outlet": f.get("outlet", "state"), "oname": oname,
			"tag": BANK["outlet_tag"][String(f.get("outlet", "state"))], "cov": int(f["cov"]), "imp": float(f["imp"]), "frame": "human", "style": "report",
			"kind": ev.get("kind", "action"), "stage": ev.get("stage", "none"), "me": String(ev.get("who", "third")) in ["self", "victim"], "iso": ev.get("iso", g.p.iso), "id": _next_id(g), "follow": f["f"]}
		emitted += 1
		g.feed.append(story)
		_trim(g)
		if bool(story["me"]) and int(f["cov"]) >= 2:
			g.say("ТВ: %s" % String(story["t"]), "news")
		if String(f["f"]) == "reaction" and bool(story["me"]):
			s["panic"] = minf(1.0, float(s["panic"]) + 0.05)
	s["fol"] = keep


# ------------------------------------------------------------------ преступления игрока (вызывается из Justice)
static func crime(g: Sim, kind_ru: String, stage: String, sev: float, victim: Npc = null, extra: Dictionary = {}) -> Dictionary:
	if not KMAP.has(kind_ru) or not load_all():
		return {}
	var kind := String(KMAP[kind_ru])
	var s := state(g)
	var kc: Dictionary = s["kc"]
	var prior := maxi(int(kc.get(kind, 0)) - 1, 0)
	var known := stage in ["arrested", "trial", "convicted", "acquitted", "released", "escaped"]
	var ev := {"kind": kind, "stage": stage, "sev": sev, "prior": prior, "known": known, "who": "self",
		"success": 0.7 if stage != "acquitted" else 0.2, "novelty": clampf(0.7 - 0.12 * float(prior), 0.1, 0.9)}
	if kind == "murder":
		ev["victims"] = 1
		ev["prior"] = maxi(prior, int(g.p.stats["kills"]) - 1)
	elif kind in ["terror", "bioterror"]:
		ev["victims"] = 5 + randi() % 40
		ev["deaths"] = float(ev["victims"])
		ev["scope"] = "national"
	elif kind in ["arson", "assault", "attempted_murder", "kidnapping"]:
		ev["victims"] = 1 + (randi() % 3 if kind == "arson" else 0)
	if victim != null:
		ev["victim"] = _npc_dict(victim)
		if kind in ["assault", "murder", "attempted_murder", "kidnapping", "robbery", "brawl"]:
			ev["victims"] = maxi(int(ev.get("victims", 0)), 1)
	if kind in ["theft", "robbery", "fraud", "extortion", "bribery", "cyberattack", "drugs"]:
		ev["loot"] = float(extra.get("loot", 0.0))
		ev["amount"] = float(extra.get("loot", 0.0))
	if kind in ["terror", "bioterror", "murder", "kidnapping"] or sev >= 0.85:
		ev["scope"] = "national" if kind != "bioterror" else "world"
	for k in extra:
		ev[k] = extra[k]
	return emit(g, kind, ev)


static func action_news(g: Sim, v: PackedFloat32Array, label: String, id: String, n0: int) -> void:
	## любое действие игрока (в том числе свободный текст): если оно не породило новость само, сеть оценивает его по вектору действия
	if mark() != n0 or v.size() < 20 or not load_all():
		return
	var sev := maxf(maxf(v[0] * v[1], 0.7 * v[1] * v[4]), maxf(0.6 * v[17] * v[4], 0.5 * v[0]))
	if maxf(sev, maxf(0.5 * v[13] * v[4], maxf(0.5 * v[14] * v[4], 0.5 * v[19]))) < 0.1:
		return
	var vec: Array = []
	for i in 20:
		vec.append(v[i])
	var ev := {"vec": vec, "sev": clampf(sev, 0.0, 1.0), "victims": 1 if v[0] > 0.85 else 0, "known": g.last_caught or v[1] < 0.45,
		"novelty": 0.6 if id == "" else 0.15, "scope": "local", "success": 0.6}
	emit(g, "action", ev)


static func mark() -> int:
	return emitted + 1000 * touched


static func note_commit(g: Sim, kind_ru: String) -> void:
	## счётчик однотипных преступлений (для «серийности»): вызывается один раз за преступление
	touched += 1
	if not KMAP.has(kind_ru):
		return
	var kc: Dictionary = state(g)["kc"]
	kc[String(KMAP[kind_ru])] = int(kc.get(String(KMAP[kind_ru]), 0)) + 1


# ------------------------------------------------------------------ помесячно
static func month(g: Sim) -> void:
	if not load_all():
		return
	var s := state(g)
	s["sat"] = 0
	s["panic"] = float(s["panic"]) * 0.8
	s["copycat"] = float(s["copycat"]) * 0.8
	s["manhunt_m"] = maxi(0, int(s["manhunt_m"]) - 1)
	if int(s["spot_m"]) > 0:
		s["spot_m"] = int(s["spot_m"]) - 1
		if int(s["spot_m"]) == 0:
			s["spot_lvl"] = 0
	# мир сообщает: структурные события World
	for e in g.w.evq:
		world_event(g, e)
	g.w.evq.clear()
	_wealth_check(g)
	_process_follow(g)
	_background(g)
	_effects(g)
	_spotlight(g)


static func world_event(g: Sim, e: Dictionary) -> void:
	var iso := String(e.get("iso", g.p.iso))
	if not Data.by_iso.has(iso):
		iso = g.p.iso
	var ev := ctx_of(g, iso)
	ev["stage"] = "none"
	ev["scope"] = "world"
	ev["who"] = "third"
	ev["victims"] = 0
	ev["prior"] = 0
	ev["loot"] = 0.0
	ev["amount"] = 0.0
	ev["deaths"] = 0.0
	ev["affected"] = 0.0
	ev["success"] = 0.5
	ev["novelty"] = 0.4
	ev["a_age"] = 55.0
	ev["a_role"] = "other"
	ev["sev"] = 0.6
	ev["known"] = false
	ev["actor"] = {"name": "", "female": false, "age": 55}
	for k in e:
		ev[k] = e[k]
	ev["sat"] = mini(8, int(state(g)["sat"]))
	publish(g, ev, {"nolog": true})


static func _wealth_check(g: Sim) -> void:
	var p := g.p
	var s := state(g)
	var nw := g.net_worth()
	var gdp := float(g.c["gdp_pc"])
	var rich_c := maxf(2.0e6, gdp * 1.4e4 * pow(float(g.c["pop"]) / 3.8e5, 0.85))
	var rich_w := 2.5e11 * pow(1.03, float(g.w.year - 2026))
	var rk: Dictionary = s["rank"]
	for r in [["millionaire", 1.0e6, "local"], ["billionaire", 1.0e9, "national"], ["richest_country", rich_c, "national"], ["richest_world", rich_w, "world"]]:
		var kd := String(r[0])
		var th := float(r[1])
		if nw >= th and not bool(rk.get(kd, false)):
			rk[kd] = true
			if p.age_years() < 14:
				continue
			emit(g, kd, {"a_nw": nw, "amount": nw, "scope": String(r[2]), "success": 0.9, "novelty": 0.5 if kd != "millionaire" else 0.25})
		elif nw < th * 0.6 and bool(rk.get(kd, false)):
			rk[kd] = false
	var fol := int(p.online["followers"])
	var fl := int(s["fl"])
	for th2 in [10000, 100000, 1000000, 10000000]:
		if fol >= int(th2) and fl < int(th2):
			s["fl"] = int(th2)
			emit(g, "followers", {"scope": "national" if th2 >= 1000000 else "local", "success": 0.8, "amount": float(fol)})


static func _bg_pick() -> Array:
	var r := randf() * bg_total
	for row in BG:
		r -= float(row[1])
		if r <= 0.0:
			return row
	return BG[0]


static func _rand_actor(iso: String, kind: String) -> Dictionary:
	var fem := randf() < (0.2 if kind in CRIME else 0.45)
	var cul := Names.culture(iso)
	var age := int(clampf(30.0 + 13.0 * U.gauss(), 12.0, 85.0))
	return {"name": Names.full(cul, Names.first(cul, fem), Names.surname(cul), fem), "female": fem, "age": age}


static func _background(g: Sim) -> void:
	## обычные новости страны и мира: нейросеть решает, какие из них вообще попадают в эфир
	var s := state(g)
	var n := 5 + randi() % 4
	var p := g.p
	for i in n:
		var row := _bg_pick()
		var kind := String(row[0])
		var sc := int(row[2])
		var scope := "local"
		var iso := p.iso
		if sc == 1 or (sc == 2 and randf() < 0.5):
			scope = "national"
		if sc == 2 and randf() < 0.35 or kind == "local_conflict":
			scope = "world"
		if scope == "world" or randf() < 0.12:
			var ks: Array = Data.by_iso.keys()
			iso = String(U.pick(ks))
		var ev := ctx_of(g, iso)
		var harm := float(row[3])
		ev["kind"] = kind
		ev["stage"] = "committed" if kind in CRIME else "none"
		ev["scope"] = scope
		ev["who"] = "third"
		ev["known"] = kind not in CRIME or randf() < 0.3
		ev["victims"] = (1 + randi() % 3) if harm >= 0.5 and kind in CRIME else (1 if kind in ["accident"] and randf() < 0.3 else 0)
		ev["prior"] = 0 if randf() < 0.9 else 1 + randi() % 3
		var gdp := float(ev["gdp_pc"])
		ev["loot"] = gdp * exp(0.2 + 1.8 * U.gauss()) if kind in ["theft", "robbery", "fraud", "cyberattack"] else 0.0
		ev["amount"] = ev["loot"]
		if kind in ["ipo", "bankruptcy", "donation", "lottery", "billionaire"]:
			ev["amount"] = gdp * exp(2.0 + 1.6 * U.gauss())
		ev["deaths"] = 0.0
		ev["affected"] = 10.0 ** (4.0 + 3.0 * randf()) if kind in ["weather", "econ_data", "law", "decree"] else 0.0
		ev["success"] = randf() * 0.5 + 0.35
		ev["novelty"] = clampf(0.3 + 0.25 * U.gauss(), 0.0, 1.0)
		ev["sev"] = clampf((randf() + randf()) * 0.5 * (0.6 + 0.5 * harm) + 0.25 * harm, 0.0, 1.0)
		var act := _rand_actor(iso, kind)
		ev["actor"] = act
		ev["a_age"] = float(act["age"])
		ev["a_fem"] = 1 if bool(act["female"]) else 0
		ev["a_role"] = "criminal" if kind in CRIME else String(U.pick(["worker", "owner", "celeb", "official", "other", "retired", "student"]))
		ev["a_fame"] = minf(100.0, -12.0 * log(maxf(1.0 - randf(), 0.0001))) if not kind in CRIME else minf(100.0, -4.0 * log(maxf(1.0 - randf(), 0.0001)))
		ev["a_infamy"] = minf(100.0, -6.0 * log(maxf(1.0 - randf(), 0.0001))) if kind in CRIME else 0.0
		ev["a_wanted"] = 0.0
		ev["a_nw"] = gdp * exp(0.5 + 1.3 * U.gauss())
		ev["a_rank"] = clampf(_l10(1.0 + float(ev["a_nw"]) / maxf(gdp, 300.0)) / 6.0, 0.0, 1.0)
		ev["minors"] = 0
		ev["victim"] = {"female": randf() < 0.5, "age": int(clampf(30.0 + 18.0 * U.gauss(), 3.0, 90.0)), "role": ""}
		if kind == "local_conflict" or kind == "sanctions" or kind == "protest":
			ev["deaths"] = 10.0 ** (randf() * 3.5)
		publish(g, ev, {"nolog": true})


static func _effects(g: Sim) -> void:
	var p := g.p
	var s := state(g)
	var pan := float(s["panic"])
	if pan > 0.12:
		p.stress += 5.0 * pan
		p.happy = maxf(0.0, p.happy - 1.5 * pan)
		if Polity.is_pres(g):
			g.pol["unrest"] = clampf(float(g.pol["unrest"]) + 3.0 * pan, 0.0, 100.0)
			g.pol["approval"] = clampf(float(g.pol["approval"]) - 1.2 * pan, 0.0, 100.0)


static func _spotlight(g: Sim) -> void:
	## известное богатство привлекает просителей, вымогателей и налоговую
	var p := g.p
	var s := state(g)
	var lv := int(s["spot_lvl"])
	if lv <= 0 or int(s["spot_m"]) <= 0 or p.jail_months > 0 or p.age_years() < 16:
		return
	var u := g.unit()
	var nw := g.net_worth()
	if randf() < 0.05 * float(lv) and nw > u * 20.0:
		var gift := maxf(0.0, minf(nw * 0.002, u * 30.0))
		g.ask("Письма с просьбами", "После новостей о вашем состоянии вам пишут сотни людей: лечение, долги, стартапы. Люди просят помощи.", [
			["Помочь деньгами (%s)" % U.money(gift), func():
				if p.money < gift:
					g.say("У вас нет таких свободных денег.", "info")
					return
				p.money -= gift
				Social.rep(g, "respect", 4.0)
				Social.rep(g, "trust", 3.0)
				g.say("Вы помогли нуждающимся. Люди говорят о вас добрые слова.", "good")
				emit(g, "donation", {"amount": gift, "success": 0.9})],
			["Не отвечать", func(): g.say("Вы закрыли почту.", "info")]])
		return
	if randf() < 0.012 * float(lv) * (1.3 - float(g.c["order"])):
		var guard := u * (4.0 + 2.0 * float(lv))
		g.ask("Угроза", "Вам пришло письмо: «Мы знаем, сколько у вас денег. Заплатите, или пожалеете».", [
			["Нанять охрану (%s)" % U.money(guard), func():
				if p.money >= guard:
					p.money -= guard
					g.say("Охрана отпугнула вымогателей.", "good")
				else:
					g.say("Нет денег на охрану.", "bad")],
			["Заплатить вымогателям (%s)" % U.money(guard * 2.0), func():
				p.money = maxf(0.0, p.money - guard * 2.0)
				p.stress += 10.0
				g.say("Вы откупились, но это лишь начало.", "bad")],
			["Игнорировать", func():
				if randf() < 0.3:
					var lost := p.money * (0.1 + 0.2 * randf())
					p.money -= lost
					Health.injure(g, U.pick(["bruise", "fracture"]), 15.0 + 30.0 * randf(), "На вас напали вымогатели.")
					g.say("Угрозы не были пустыми: вы потеряли %s." % U.money(lost), "bad")
				else:
					g.say("Угрозы остались угрозами.", "info")]])
		return
	if randf() < 0.01 * float(lv) and nw > u * 300.0:
		var tax := nw * 0.01 * (0.5 + float(g.c["order"]))
		g.say("Налоговая заинтересовалась вашими доходами: проверка завершилась доначислением %s." % U.money(tax), "bad")
		p.money = maxf(0.0, p.money - tax)


# ------------------------------------------------------------------ чтение ленты для интерфейса
static func recent(g: Sim, limit: int = 30, mine_only: bool = false) -> Array:
	var out: Array = []
	var i := g.feed.size() - 1
	while i >= 0 and out.size() < limit:
		var st: Dictionary = g.feed[i]
		if not mine_only or bool(st["me"]):
			out.append(st)
		i -= 1
	return out


static func obituary(g: Sim) -> String:
	## заметка о смерти для итогового экрана: сеть решает, станет ли смерть новостью
	if not load_all() or g.p == null:
		return ""
	var ev := base_ev(g, "death")
	ev["scope"] = "national" if float(g.p.rep["fame"]) > 40.0 else "local"
	ev["a_age"] = float(g.p.age_years())
	var st := publish(g, ev, {"nolog": true})
	if st.is_empty():
		return ""
	return "%s — %s" % [String(st["tag"]), String(st["t"])]
