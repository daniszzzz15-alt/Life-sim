class_name World
extends RefCounted
## Живой мир: экономика, войны, мировая война, пандемии (с борьбой людей против вируса), катастрофы, новости.

const VNAMES := ["Кассандра", "Мидас", "Феникс", "Аврора", "Гидра", "Тритон", "Орфей", "Икар", "Борей", "Атлант", "Эхо", "Зенит"]

var year := 2026
var month := 0
var cycle := 0.0
var recession := 0
var tension := 0.15
var ww_months := 0            # >0 идёт мировая война (осталось месяцев)
var ww_count := 0
var wars: Dictionary = {}     # iso -> интенсивность 0..1
var pandemics: Array = []
var news: Array = []          # все новости {y,m,t}
var fresh: Array = []         # новости этого месяца {t, imp}
var pop := 8.2e9
var births_year := 0.0
var deaths_year := 0.0
var war_start_base := 0.0015
var disaster_now: Dictionary = {}   # {iso, kind, sev}
var nuke := false
var nuke_m := 0
var evq: Array = []           # структурные события месяца для новостей (scripts/news.gd): {kind, iso, ...}
var sub_total: Dictionary = {}


func setup() -> void:
	Data.reset_dynamic()
	wars.clear()
	var n := 0
	for c in Data.countries:
		if float(c["war"]) > 0.0:
			wars[String(c["iso"])] = float(c["war"])
			n += 1
	var frac := float(n) / float(Data.countries.size())
	war_start_base = frac * (1.0 / 60.0) / maxf(1.0 - frac, 0.1) * 1.6
	sub_total.clear()
	for c in Data.countries:
		var sb := String(c["sub"])
		sub_total[sb] = int(sub_total.get(sb, 0)) + 1
	pop = Data.world_pop


func push(t: String, imp: bool = false) -> void:
	fresh.append({"t": t, "imp": imp})
	news.append({"y": year, "m": month, "t": t})
	if news.size() > 120:
		news.pop_front()


func ev(kind: String, extra: Dictionary = {}) -> void:
	## записывает структурное событие мира; Sim передаст его в News.month, нейросеть новостей решит, что сообщить
	var e := {"kind": kind}
	for k in extra:
		e[k] = extra[k]
	evq.append(e)
	if evq.size() > 60:
		evq.pop_front()


func cn(iso: String) -> String:
	return String(Data.by_iso[iso]["ru"]) if Data.by_iso.has(iso) else iso


func war_of(iso: String) -> float:
	var w: float = float(wars.get(iso, 0.0))
	if ww_months > 0:
		w = maxf(w, 0.35 + 0.4 * float(Data.by_iso[iso]["integrity"] < 0.5) + (0.25 if iso in Data.SUPERPOWERS else 0.0))
	return w


func tick(player_iso: String) -> void:
	fresh.clear()
	month += 1
	if month >= 12:
		month = 0
		year += 1
		_year_tick()
	# --- экономика
	cycle = cycle * 0.96 + 0.11 * U.gauss()
	if recession > 0:
		recession -= 1
		if recession == 0:
			push("Мировая экономика выходит из рецессии.", true)
			ev("recovery", {"scope": "world", "affected": 1.0e9, "iso": "USA"})
	elif cycle < -1.15 and randf() < 0.25:
		recession = 10 + randi() % 22
		cycle = -0.6
		push("Мировой экономический кризис: падают рынки, растёт безработица.", true)
		ev("recession", {"scope": "world", "affected": 2.0e9, "iso": "USA"})
	# --- войны
	_wars_month(player_iso)
	# --- пандемии
	_pandemics_month(player_iso)
	# --- катастрофы
	_disasters(player_iso)
	# --- население мира
	pop += (births_per_month() - deaths_per_month())
	births_year += births_per_month()
	deaths_year += deaths_per_month()


func births_per_month() -> float:
	return 131.3e6 / 12.0 * pow(0.997, float(year - 2026))


func deaths_per_month() -> float:
	return 62.0e6 / 12.0 * (1.0 + 0.004 * float(year - 2026))


func econ_factor() -> float:
	## множитель доходов: <1 в кризис
	var f := 1.0 + 0.05 * cycle
	if recession > 0:
		f -= 0.10
	if ww_months > 0:
		f -= 0.25
	return clampf(f, 0.4, 1.2)


func _year_tick() -> void:
	for c in Data.countries:
		var d: Dictionary = c
		var g := 0.012 + 0.03 * (1.0 - float(d["wealth"])) + 0.012 * U.gauss() + 0.012 * cycle
		g -= 0.06 * float(wars.get(String(d["iso"]), 0.0))
		if ww_months > 0:
			g -= 0.05
		d["gdp_pc"] = maxf(150.0, float(d["gdp_pc"]) * (1.0 + g))
		Data.derive(d)
		# крупные страны меняются медленно: продолжительность жизни растёт ~0.15 года в год
		d["le"] = minf(float(d["le"]) + 0.12, 90.0)


# ------------------------------------------------------------ войны
func _wars_month(player_iso: String) -> void:
	var sup_wars := 0
	var by_sub: Dictionary = {}
	for iso in wars:
		var sub := String(Data.by_iso[iso]["sub"])
		by_sub[sub] = int(by_sub.get(sub, 0)) + 1
		if iso in Data.SUPERPOWERS:
			sup_wars += 1
	var ended: Array = []
	for iso in wars:
		var inten: float = float(wars[iso])
		inten = clampf(inten + 0.05 * U.gauss(), 0.1, 1.0)
		wars[iso] = inten
		if ww_months == 0 and randf() < (1.0 / (60.0 + 30.0 * (1.0 - inten))) * (1.0 + float(wars.size()) / 45.0):
			ended.append(iso)
	for iso in ended:
		wars.erase(iso)
		ev("war_end", {"iso": iso, "scope": "world" if iso in Data.SUPERPOWERS else "national", "affected": 1.0e6})
		if iso == player_iso:
			push("Война в вашей стране (%s) закончилась. Подписано перемирие." % cn(iso), true)
		elif randf() < 0.25:
			push("Конфликт в стране %s завершён." % cn(iso))
	for c in Data.countries:
		var iso := String(c["iso"])
		if wars.has(iso):
			continue
		var sub := String(c["sub"])
		var nb: float = float(int(by_sub.get(sub, 0))) / maxf(1.0, float(sub_total.get(sub, 1)))
		var fw: float = (1.8 - float(c["wealth"])) * (1.6 - float(c["integrity"]))
		var popf: float = clampf((log(maxf(float(c["pop"]), 1.0)) / log(10.0) - 4.5) / 2.5, 0.05, 1.3)
		var p: float = war_start_base * fw * fw / 2.6 * popf * (1.0 + 2.0 * nb) * clampf(1.0 - float(wars.size()) / 70.0, 0.05, 1.0)
		if iso in Data.SUPERPOWERS:
			p *= 0.15
		if randf() < p:
			wars[iso] = 0.3 + randf() * 0.4
			ev("local_conflict", {"iso": iso, "tiso": iso, "scope": "national", "deaths": pow(10.0, 1.0 + 3.0 * randf()), "affected": 1.0e5 + 2.0e6 * randf(), "sev": 0.6})
			if iso == player_iso:
				push("В вашей стране началась война (%s)!" % cn(iso), true)
			else:
				push("Вспыхнул вооружённый конфликт: %s." % cn(iso))
	# напряжённость между державами: редкие кризисы, часть из них перерастает в мировую войну
	tension = clampf(tension * 0.96, 0.05, 1.6)
	if nuke_m > 0:
		nuke_m -= 1
	if ww_months > 0:
		ww_months -= 1
		if ww_months == 0:
			tension = 0.1
			push("Мировая война окончена. Мир подсчитывает потери.", true)
			ev("ww_end", {"scope": "world", "iso": "USA", "deaths": 3.0e7 + 4.0e7 * randf(), "affected": 2.0e9})
			for c in Data.countries:
				c["gdp_pc"] = float(c["gdp_pc"]) * 0.8
				Data.derive(c)
	elif randf() < 1.0 / (12.0 * 50.0) * (1.0 + 0.3 * float(sup_wars)):
		tension = 0.5 + 0.4 * randf()
		if randf() < 0.3:
			push("Дипломатический кризис между великими державами перерос в открытую войну.", true)
			ev("dip_crisis", {"scope": "world", "iso": "USA", "sev": 0.9})
			start_world_war()
		else:
			push("Дипломатический кризис между великими державами: войну удалось предотвратить.", true)
			ev("dip_crisis", {"scope": "world", "iso": "USA", "sev": 0.5})


func start_world_war() -> void:
	ww_months = 30 + randi() % 48
	ww_count += 1
	push("НАЧАЛАСЬ МИРОВАЯ ВОЙНА: крупнейшие державы вступили в открытый конфликт.", true)
	ev("ww_start", {"scope": "world", "iso": "USA", "deaths": 1.0e6, "affected": 3.0e9, "sev": 1.0})
	if randf() < 0.08:
		nuke = true
		nuke_m = ww_months + 24
		push("Применено ядерное оружие. Мир погружается в хаос.", true)
		ev("nuke_strike", {"scope": "world", "iso": "RUS", "tiso": "USA", "deaths": 2.0e5 + 3.0e6 * randf(), "affected": 5.0e7, "sev": 1.0})


# ------------------------------------------------------------ пандемии
func _new_pandemic(player_iso: String) -> void:
	var lethal := randf() < 0.12
	var pa := {
		"id": "pan%d" % pandemics.size() + str(year),
		"name": "Вирус «%s-%02d»" % [String(U.pick(VNAMES)), year % 100],
		"r0": clampf(exp(0.9 + 0.35 * U.gauss()), 1.6, 7.0),
		"ifr": clampf(exp(-5.3 + 0.8 * U.gauss() + (1.6 if lethal else 0.0)), 0.0008, 0.25),
		"I": {}, "R": {}, "vax": {}, "ctrl": {},
		"progress": 0.0, "ready": false, "ended": false, "eradicated": false, "declared": false,
		"deaths": 0.0, "cases": 0.0, "boost": 0.0, "born_y": year, "ready_y": 0, "half": false, "countries": 0,
	}
	var src: Dictionary = Data.pick_birth_country()
	pa["I"][String(src["iso"])] = 3e-6
	pa["origin"] = String(src["iso"])
	pandemics.append(pa)
	if String(src["iso"]) == player_iso:
		push("В вашей стране зафиксирована вспышка неизвестного вируса.", true)
	ev("pandemic_start", {"iso": String(src["iso"]), "scope": "world" if randf() < 0.3 else "national", "affected": 1.0e4})


func active_pandemics() -> Array:
	var out: Array = []
	for pa in pandemics:
		if not bool(pa["ended"]):
			out.append(pa)
	return out


func _pandemics_month(player_iso: String) -> void:
	if randf() < 1.0 / (12.0 * 28.0) * (2.0 if ww_months > 0 else 1.0) and active_pandemics().size() < 2:
		_new_pandemic(player_iso)
	for pa in active_pandemics():
		_pandemic_step(pa, player_iso)


func _pandemic_step(pa: Dictionary, player_iso: String) -> void:
	var gam := 1.2
	var dt := 0.25
	var tot_i := 0.0
	var wtot := 0.0
	var sub_i: Dictionary = {}
	for c in Data.countries:
		var iso := String(c["iso"])
		var ii: float = float(pa["I"].get(iso, 0.0))
		tot_i += ii * float(c["pop"])
		wtot += float(c["pop"])
		sub_i[String(c["sub"])] = float(sub_i.get(String(c["sub"]), 0.0)) + ii
	var g_i: float = tot_i / wtot
	var aware: float = clampf(float(pa["deaths"]) / 3.0e6 + g_i * 40.0, 0.0, 1.0)
	var border: float = 0.5 if bool(pa["declared"]) else 1.0
	var new_deaths := 0.0
	var new_cases := 0.0
	var n_inf := 0
	for c in Data.countries:
		var iso := String(c["iso"])
		var ii: float = float(pa["I"].get(iso, 0.0))
		var rr: float = float(pa["R"].get(iso, 0.0))
		var vx: float = float(pa["vax"].get(iso, 0.0))
		if ii <= 0.0:
			var pimp: float = (g_i * 6.0 + float(sub_i.get(String(c["sub"]), 0.0)) * 0.05) * border
			if randf() < pimp:
				ii = 2e-6
			else:
				continue
		var ifr: float = float(pa["ifr"]) * (1.7 - 0.8 * float(c["health_acc"]))
		var ctrl: float = float(pa["ctrl"].get(iso, 0.0))
		var target := 0.0
		if ii > 0.0004 or aware > 0.3:
			target = clampf(0.12 + 0.5 * float(c["order"]) + 0.15 * float(c["wealth"]), 0.0, 0.75) * clampf(ii / 0.002 + aware * 0.6, 0.0, 1.0)
		ctrl += (target - ctrl) * 0.35
		pa["ctrl"][iso] = ctrl
		var sus: float = maxf(0.0, 1.0 - rr - ii)
		for s in 4:
			var beta: float = float(pa["r0"]) * gam * (1.0 - ctrl)
			var d_new: float = beta * sus * ii * dt
			var d_out: float = gam * ii * dt
			var dead: float = d_out * ifr
			ii = maxf(ii + d_new - d_out, 0.0)
			rr += d_out - dead
			sus = maxf(0.0, 1.0 - rr - ii)
			new_cases += d_new * float(c["pop"])
			new_deaths += dead * float(c["pop"])
		if bool(pa["ready"]):
			vx = minf(0.9, vx + 0.05 * float(c["health_acc"]) * (0.4 + 0.6 * float(c["order"])))
			rr = maxf(rr, vx * 0.92)
		if ii < 1e-8:
			ii = 0.0
		else:
			n_inf += 1
		pa["I"][iso] = ii
		pa["R"][iso] = minf(rr, 0.98)
		pa["vax"][iso] = vx
	pa["countries"] = n_inf
	pa["cases"] = float(pa["cases"]) + new_cases
	pa["deaths"] = float(pa["deaths"]) + new_deaths
	deaths_year += new_deaths
	pop -= new_deaths
	if not bool(pa["declared"]) and n_inf >= 6:
		pa["declared"] = true
		push("ВОЗ объявила ПАНДЕМИЮ: %s. Страны закрывают границы." % pa["name"], true)
		ev("pandemic_declared", {"iso": String(pa["origin"]), "scope": "world", "deaths": maxf(float(pa["deaths"]), 100.0), "affected": maxf(float(pa["cases"]), 1.0e5), "sev": 0.8})
	# вакцина: исследования ускоряются, когда мир напуган
	if not bool(pa["ready"]):
		var rate: float = 0.010 + 0.05 * aware + 0.04 * float(pa["boost"])
		pa["progress"] = float(pa["progress"]) + rate
		if float(pa["progress"]) >= 0.5 and not bool(pa["half"]):
			pa["half"] = true
			push("Учёные сообщают: вакцина от «%s» прошла клинические испытания." % pa["name"], true)
		if float(pa["progress"]) >= 1.0:
			pa["ready"] = true
			pa["ready_y"] = year
			push("Вакцина от «%s» одобрена. Начинается массовая вакцинация." % pa["name"], true)
			ev("vaccine", {"iso": String(pa["origin"]), "scope": "world", "affected": 5.0e8, "sev": 0.7, "success": 0.9})
	# конец
	if n_inf == 0:
		pa["ended"] = true
		pa["eradicated"] = bool(pa["ready"])
		push("«%s» побеждён: новых случаев больше нет. Всего погибло ~%s." % [pa["name"], U.big(float(pa["deaths"]))], true)
		ev("pandemic_over", {"iso": String(pa["origin"]), "scope": "world", "deaths": float(pa["deaths"]), "affected": float(pa["cases"]), "success": 0.9})
	elif year - int(pa["born_y"]) >= 10:
		pa["ended"] = true
		push("«%s» стал эндемичным, как сезонный грипп." % pa["name"])


func pandemic_i(pa: Dictionary, iso: String) -> float:
	return float(pa["I"].get(iso, 0.0))


# ------------------------------------------------------------ катастрофы
func _disasters(player_iso: String) -> void:
	disaster_now = {}
	if randf() > 0.55:
		return
	var c: Dictionary = Data.countries[randi() % Data.countries.size()]
	var kinds := ["землетрясение", "наводнение", "ураган", "засуха", "лесные пожары", "извержение вулкана", "оползни"]
	var k: String = String(U.pick(kinds))
	var sev: float = clampf(exp(-1.2 + 0.9 * U.gauss()), 0.05, 1.5)
	var iso := String(c["iso"])
	disaster_now = {"iso": iso, "kind": k, "sev": sev}
	ev("disaster", {"iso": iso, "scope": "world" if sev > 1.0 else "national", "deaths": pow(10.0, 1.0 + 3.0 * sev), "affected": pow(10.0, 3.5 + 2.5 * sev), "sev": clampf(sev, 0.0, 1.0)})
	if iso == player_iso:
		push("%s в вашей стране (%s)!" % [k.capitalize(), cn(iso)], true)
	elif sev > 0.8:
		push("%s: %s пострадала от стихии." % [k.capitalize(), cn(iso)])


func status_lines() -> Array:
	var out: Array = []
	out.append("Население мира: %s" % U.big(pop))
	out.append("Экономика: %s" % ("мировой кризис" if recession > 0 else ("подъём" if cycle > 0.5 else ("спад" if cycle < -0.5 else "стабильна"))))
	if ww_months > 0:
		out.append("МИРОВАЯ ВОЙНА (осталось ~%d мес.)" % ww_months)
	else:
		out.append("Напряжённость между державами: %d%%" % int(tension * 100.0 / 1.0))
	out.append("Стран с войной: %d" % wars.size())
	for pa in active_pandemics():
		out.append("%s: ~%s больных, вакцина %d%%%s, погибло ~%s" % [pa["name"], U.big(_pan_sick(pa)), int(clampf(float(pa["progress"]), 0.0, 1.0) * 100.0), " (раздаётся)" if bool(pa["ready"]) else "", U.big(float(pa["deaths"]))])
	return out


func _pan_sick(pa: Dictionary) -> float:
	var t := 0.0
	for iso in pa["I"]:
		t += float(pa["I"][iso]) * float(Data.by_iso[iso]["pop"])
	return t
