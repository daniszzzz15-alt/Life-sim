class_name Sim
extends RefCounted
## Ядро симуляции: состояние жизни, рождение по статистике, помесячный ход, журнал, решения.

var p: Person
var w: World
var c: Dictionary = {}
var log: Array = []
var decisions: Array = []
var over := false
var months := 0
var birth_chance := 0.0
var month_money := 0.0
var last_month_gain := 0.0
var seen_news := 0
var last_caught := false
var pol: Dictionary = {}      # состояние власти и страны игрока (scripts/polity.gd); только простые типы
var feed: Array = []          # лента новостей (scripts/news.gd): заметки {t, lead, adv, outlet, cov, imp, me, …}
var news_state: Dictionary = {}   # паника, подражатели, розыск, «прожектор» богатства, продолжения


func say(t: String, k: String = "info") -> void:
	log.append({"t": t, "k": k, "a": p.age_years() if p != null else 0})
	if log.size() > 600:
		log.pop_front()


func ask(title: String, text: String, options: Array) -> void:
	decisions.append({"title": title, "text": text, "options": options})


func unit() -> float:
	## типичный месячный доход на душу в стране проживания (USD): «единица масштаба цен»
	return maxf(float(c["gdp_pc"]) / 12.0, 12.0)


func cn(iso: String = "") -> String:
	return w.cn(iso if iso != "" else p.iso)


func country(iso: String) -> Dictionary:
	return Data.by_iso[iso]


func war_here() -> float:
	return w.war_of(p.iso)


# ------------------------------------------------------------------ рождение
func new_life(force_iso: String = "") -> void:
	Data.load_all()
	TinyNet.load_weights()
	w = World.new()
	w.setup()
	p = Person.new()
	p.prof.resize(TinyNet.K)
	log.clear()
	decisions.clear()
	pol = Polity.blank()
	feed = []
	news_state = {}
	over = false
	months = 0
	c = Data.by_iso[force_iso] if force_iso != "" else Data.pick_birth_country()
	var iso := String(c["iso"])
	p.iso = iso
	p.born_iso = iso
	birth_chance = Data.births_share(iso)
	p.female = randf() < 100.0 / 205.0
	var cul := Names.culture(iso)
	var sn := Names.surname(cul)
	p.name = Names.full(cul, Names.first(cul, p.female), sn, p.female)
	p.birth_year = w.year
	w.month = randi() % 12
	var wealth: float = c["wealth"]
	# семья: логнормальное неравенство вокруг среднего дохода страны
	var z := U.gauss()
	p.family_income = float(c["gdp_pc"]) * 2.4 * exp(0.85 * z)
	p.family_q = U.sig(1.7 * z)
	# гены
	p.g_ath = clampf(50.0 + 16.0 * U.gauss(), 5.0, 98.0)
	p.g_charm = clampf(50.0 + 16.0 * U.gauss(), 5.0, 98.0)
	p.g_will = clampf(50.0 + 16.0 * U.gauss(), 5.0, 98.0)
	p.g_aggr = clampf(40.0 + 17.0 * U.gauss(), 2.0, 98.0)
	p.g_emp = clampf(50.0 + 16.0 * U.gauss(), 5.0, 98.0)
	p.g_health = clampf(50.0 + 16.0 * U.gauss(), 5.0, 98.0)
	p.smarts = clampf(50.0 + 14.0 * U.gauss() + (wealth - 0.5) * 6.0, 5.0, 98.0)
	p.looks = clampf(50.0 + 16.0 * U.gauss(), 5.0, 98.0)
	p.health = clampf(80.0 + 0.12 * p.g_health + 3.0 * U.gauss(), 40.0, 100.0)
	p.happy = 70.0
	p.mental = 85.0
	# осложнения при родах: чаще там, где слабая медицина
	var comp := 0.03 + 0.09 * (1.0 - float(c["health_acc"]))
	if randf() < comp:
		p.health -= 14.0
		p.note("Роды прошли с осложнениями.")
		Health.add_cond(self, "malnutrition", 20.0, "Недоношенность")
	var e0: float = float(c["le"])
	var sx = c.get("le_f" if p.female else "le_m", null)
	if sx != null and float(sx) > 30.0:
		e0 = float(sx)
	p.flags["e0"] = e0
	p.flags["b"] = Data.calib_b(float(p.flags["e0"]))
	p.flags["imr"] = Data.imr_of(float(p.flags["e0"]))
	p.stage = "baby"
	# родители
	var mother := make_npc("mother", 18.0 + randf() * 20.0, true, sn)
	mother.aff = 70.0
	mother.trust = 80.0
	var father := make_npc("father", 20.0 + randf() * 22.0, false, sn)
	father.aff = 55.0 + 15.0 * randf()
	father.trust = 70.0
	if randf() < 0.1 + 0.12 * (1.0 - wealth):
		father.tags.append("absent")
		father.aff = 20.0
	for par in [mother, father]:
		par.aggr = clampf(0.28 + 0.15 * U.gauss(), 0.02, 0.98)
		par.income = p.family_income * (0.55 if par == mother else 0.8)
		var drink_p := 0.10 + (0.12 if String(c["sub"]) in ["Eastern Europe", "Northern Europe", "Central Asia"] else 0.0) \
			- (0.08 if String(c["sub"]) in ["Northern Africa", "Western Asia"] else 0.0) + 0.1 * (1.0 - p.family_q)
		if randf() < drink_p:
			par.tags.append("drinks")
			par.aggr = clampf(par.aggr + 0.2, 0.0, 1.0)
	# братья и сёстры
	var nsib: int = clampi(U.poisson(maxf(float(c["tfr"]) - 1.0, 0.2) * 0.9), 0, 8)
	for i in nsib:
		var sb := make_npc("sibling", clampf(mother.age - 18.0 - randf() * 8.0, 0.0, 30.0) if randf() < 0.5 else maxf(0.0, randf() * (mother.age - 18.0)), randf() < 0.49, sn)
		sb.aff = 50.0
	# сосед
	var nb := make_npc("neighbor", 30.0 + randf() * 30.0, randf() < 0.5)
	nb.aff = 10.0
	p.note("Родился(лась): %s, %s." % [cn(), "девочка" if p.female else "мальчик"])
	say("Вы родились. Страна: %s. Это %s %s." % [cn(), "девочка" if p.female else "мальчик", p.name], "good")
	var inc_txt := "очень бедная" if p.family_q < 0.15 else ("небогатая" if p.family_q < 0.4 else ("средняя" if p.family_q < 0.7 else ("обеспеченная" if p.family_q < 0.93 else "очень богатая")))
	say("Семья: %s. Родители: %s и %s%s. Братьев и сестёр: %d." % [inc_txt, mother.name, father.name, " (отец живёт отдельно)" if "absent" in father.tags else "", nsib])
	p.ap = 0


func make_npc(role: String, age: float, female: bool, surname: String = "", foreign_iso: String = "") -> Npc:
	var n := Npc.new()
	var cul := Names.culture(foreign_iso if foreign_iso != "" else p.iso)
	var sn := surname if surname != "" else Names.surname(cul)
	n.name = Names.full(cul, Names.first(cul, female), sn, female)
	n.role = role
	n.age = age
	n.female = female
	n.aggr = clampf(0.3 + 0.15 * U.gauss(), 0.0, 1.0)
	n.tech = clampf(0.2 + 0.2 * U.gauss() - age * 0.002, 0.0, 1.0)
	n.aff = 20.0 + 10.0 * randf()
	n.trust = 50.0
	n.income = float(c["gdp_pc"]) * exp(0.7 * U.gauss()) * (0.0 if age < 16.0 else 1.0)
	return p.add_npc(n)


func npcs_by_role(role: String) -> Array:
	var out: Array = []
	for n in p.npcs:
		if n.alive and n.role == role:
			out.append(n)
	return out


func living_npcs() -> Array:
	var out: Array = []
	for n in p.npcs:
		if n.alive:
			out.append(n)
	return out


# ------------------------------------------------------------------ ход времени
func tick_month() -> void:
	if over:
		return
	p.age_m += 1
	months += 1
	last_month_gain = 0.0
	var old_money: float = p.money
	w.tick(p.iso)
	for n in w.fresh:
		if bool(n["imp"]):
			say(String(n["t"]), "world")
	p.ap = 0 if p.age_m < 36 else (3 if p.age_m < 72 else 4)
	if p.jail_months > 0:
		p.ap = 2
	if p.health < 25.0:
		p.ap = maxi(p.ap - 1, 1 if p.age_m >= 36 else 0)
	if p.age_m % 12 == 0:
		say("Вам исполнилось %d." % p.age_years(), "birthday")
		if p.age_years() > 0 and p.age_years() % 10 == 0:
			p.note("Отметил(а) %d-летие." % p.age_years())
	Health.month(self)
	if over:
		return
	Life.month(self)
	if over:
		return
	Justice.month(self)
	Social.month(self)
	Econ.month(self)
	if over:
		return
	Polity.month(self)
	if over:
		return
	Elect.month(self)
	if over:
		return
	Events.month(self)
	Deeds.month(self)
	News.month(self)
	_drift()
	last_month_gain = p.money - old_money
	p.stats["max_money"] = maxf(float(p.stats["max_money"]), p.money + p.invested)
	p.fun_m *= 0.8
	p.stress = clampf(p.stress * 0.85, 0.0, 100.0)


func advance(n: int) -> int:
	## проигрывает до n месяцев; останавливается на решении, смерти. Возвращает сколько прошло.
	var done := 0
	while done < n and not over and decisions.is_empty():
		tick_month()
		done += 1
	return done


func _drift() -> void:
	## профиль действий медленно меняет личность: то, что вы делаете, делает вас
	var pr := p.prof
	if pr.size() < TinyNet.K:
		return
	p.g_aggr = clampf(p.g_aggr + 0.35 * (pr[0] * 1.0 + pr[8] * 0.8 - 0.25) - 0.02 * (p.g_aggr - 40.0) * 0.1, 0.0, 100.0)
	p.g_emp = clampf(p.g_emp + 0.25 * (pr[7] - 0.18) - 0.15 * pr[0], 0.0, 100.0)
	p.g_will = clampf(p.g_will + 0.12 * (pr[3] - 0.25), 0.0, 100.0)
	p.g_charm = clampf(p.g_charm + 0.1 * (pr[4] - 0.2), 0.0, 100.0)


func learn_profile(vec: PackedFloat32Array, weight: float = 1.0) -> void:
	var a := 0.025 * weight
	for i in TinyNet.K:
		p.prof[i] = p.prof[i] * (1.0 - a) + vec[i] * a


# ------------------------------------------------------------------ смерть и итоги
func die(cause: String) -> void:
	if over:
		return
	if bool(p.flags.get("god", false)):
		## админ-бессмертие (scripts/admin.gd)
		p.health = 100.0
		say("[админ] Бессмертие: вы пережили «%s»." % cause, "info")
		return
	if cause.length() > 1 and cause.substr(1, 1) != cause.substr(1, 1).to_upper():
		cause = cause.substr(0, 1).to_lower() + cause.substr(1)     # «Пневмония» и «рак» — один стиль
	p.alive = false
	p.death_cause = cause
	p.death_year = w.year
	over = true
	decisions.clear()
	p.note("Умер(ла): %s." % cause)
	say("Вы умерли. Причина: %s." % cause, "bad")
	p.flags["obit"] = News.obituary(self)


func mood_word(x: float) -> String:
	if x > 80.0:
		return "отлично"
	if x > 60.0:
		return "хорошо"
	if x > 40.0:
		return "так себе"
	if x > 20.0:
		return "плохо"
	return "ужасно"


func net_worth() -> float:
	var t: float = p.money + p.invested - p.debt
	for b in p.businesses:
		t += float(b["value"])
	return t


func summary_text() -> String:
	var s := "[b]%s[/b]\n" % p.name
	s += "Прожито лет: %d  (%d – %d)\n" % [p.age_years(), p.birth_year, w.year]
	s += "Страна рождения: %s  (шанс родиться там: 1 из %s)\n" % [w.cn(p.born_iso), U.big(1.0 / maxf(birth_chance, 1e-9))]
	if p.iso != p.born_iso:
		s += "Умер(ла) в стране: %s\n" % cn()
	s += "Причина смерти: [b]%s[/b]\n" % p.death_cause
	if bool(p.flags.get("admin", false)):
		s += "[color=#ffa24d]В этой жизни использовалось админ-меню.[/color]\n"
	s += "\n"
	var e0: float = float(p.flags.get("e0", 70.0))
	s += "Ожидаемая продолжительность жизни там при рождении: %.0f лет.\n" % e0
	s += "Состояние: %s,  максимум за жизнь: %s\n" % [U.money(net_worth()), U.money(float(p.stats["max_money"]))]
	s += "Образование: %s. Профессия в конце: %s\n" % [Life.edu_name(p.edu), String(p.job.get("n", "нет"))]
	s += "Преступлений: %d, арестов: %d, убийств: %d, драк: %d\n" % [p.stats["crimes"], p.stats["arrests"], p.stats["kills"], p.stats["fights"]]
	s += "Детей: %d. Проектов завершено: %d. Болезней: %d.\n" % [p.kids, p.stats["projects_done"], p.stats["diseases"]]
	s += "Репутация: страх %d, уважение %d, доверие %d, известность %d\n\n" % [p.rep["fear"], p.rep["respect"], p.rep["trust"], p.rep["fame"]]
	s += "[b]Главные события:[/b]\n"
	var shown := 0
	for ch in p.chronicle:
		s += "• " + String(ch) + "\n"
		shown += 1
		if shown > 38:
			s += "…\n"
			break
	return s
