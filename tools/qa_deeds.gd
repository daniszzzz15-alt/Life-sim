extends SceneTree
## Проверка «Поступков» (scripts/deeds.gd) и распознавания новых фраз:
##   LIFE_QA=1 godot --headless --path . -s tools/qa_deeds.gd            — обработчики напрямую (id=…)
##   LIFE_QA=1 godot --headless --path . -s tools/qa_deeds.gd -- text    — фразы из поля ввода: сеть узнаёт и запускает нужный обработчик
## Код выхода 0 — всё хорошо.

var fails := 0
var checks := 0


func _initialize() -> void:
	OS.set_environment("LIFE_QA", "1")
	Save.dir = "user://qa_saves/"
	seed(20261205)
	var args := OS.get_cmdline_user_args()
	var mode := String(args[0]) if args.size() > 0 else "direct"
	if mode == "text":
		_text()
	else:
		_direct()
	print("QA_DEEDS итог: проверок %d, провалов %d" % [checks, fails])
	quit(0 if fails == 0 else 1)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _adult(iso: String = "USA", age: int = 30) -> Sim:
	var g := Sim.new()
	g.new_life(iso)
	g.p.age_m = 12 * age
	g.p.stage = "none"
	g.p.in_school = false
	g.p.ap = 4
	g.decisions.clear()
	return g


func _do(g: Sim, id: String, label: String, npc: Npc = null, amount: float = 0.0) -> Dictionary:
	g.p.ap = 4
	var v := PackedFloat32Array()
	v.resize(20)
	var ex := {}
	if amount > 0.0:
		ex["amount"] = amount
	return Acts.do_vec(g, v, label, npc, label, id, 1, ex)


func _say_tail(g: Sim, n: int = 2) -> String:
	var out := ""
	for i in range(maxi(0, g.log.size() - n), g.log.size()):
		out += String(g.log[i]["t"]) + " | "
	return out


func _direct() -> void:
	var g := _adult()
	var u := g.unit()
	# --- кредит
	g.p.job = {"id": "clerk", "n": "Клерк", "sal": u * 2.0, "lvl": 1, "months": 5, "sk": ""}
	g.p.money = u * 2.0
	g.p.debt = 0.0
	var m0 := g.p.money
	_do(g, "loan", "взять кредит")
	ok(g.p.money > m0 and g.p.debt > g.p.money - m0, "кредит: деньги пришли, долг больше суммы (процент)")
	ok(float(g.p.flags.get("debt_rate", 0.0)) >= 0.007, "кредит: ставка записана")
	var d1: float = g.p.debt
	g.p.money = u * 5.0
	_do(g, "repay", "погасить кредит")
	ok(g.p.debt < d1, "погашение уменьшает долг")
	g.p.debt = 0.0
	# безработный: микрозайм под высокий процент
	var g2 := _adult()
	g2.p.job = {}
	g2.p.money = 0.0
	_do(g2, "loan", "взять займ")
	ok(g2.p.debt > 0.0 and float(g2.p.flags["debt_rate"]) >= 0.03, "без работы — только микрозайм под высокий процент")
	# подросток
	var g3 := _adult("USA", 15)
	var ap0 := 4
	var r3: Dictionary = _do(g3, "loan", "взять кредит")
	ok(g3.p.debt == 0.0 and not bool(r3["ok"]) and g3.p.ap == ap0, "несовершеннолетним кредит не дают, очки возвращены")
	# --- ипотека
	var g4 := _adult()
	var u4 := g4.unit()
	g4.p.job = {"id": "eng", "n": "Инженер", "sal": u4 * 6.0, "lvl": 1, "months": 20, "sk": ""}
	g4.p.money = u4 * 40.0
	var inv0: float = g4.p.invested
	_do(g4, "mortgage", "взять ипотеку")
	ok(String(g4.p.flags.get("home", "")) == "own" and g4.p.invested > inv0 + u4 * 30.0 and g4.p.debt > u4 * 20.0, "ипотека: жильё в собственности, долг банку")
	var g5 := _adult()
	g5.p.job = {"id": "eng", "n": "Инженер", "sal": u4 * 6.0, "lvl": 1, "months": 20, "sk": ""}
	g5.p.money = 10.0
	var r5: Dictionary = _do(g5, "mortgage", "взять ипотеку")
	ok(g5.p.debt == 0.0 and not bool(r5["ok"]), "без первоначального взноса ипотеку не дают")
	# --- страховка: лечение дешевле
	var g6 := _adult()
	g6.p.money = g6.unit() * 10.0
	Health.add_cond(g6, "flu", 30.0) if not Actions.cond("flu").is_empty() else Health.add_cond(g6, "diarrhoea", 30.0)
	var cd: Dictionary = g6.p.conditions[0] if g6.p.conditions.size() > 0 else {"id": "diarrhoea", "sev": 30.0}
	var c_before: float = Health.treat_cost(g6, cd)
	_do(g6, "insure", "оформить страховку")
	ok(int(g6.p.flags.get("insured", 0)) == 12, "страховка оформлена на 12 месяцев")
	ok(Health.treat_cost(g6, cd) < c_before * 0.5, "со страховкой лечение заметно дешевле")
	for i in 13:
		Deeds.month(g6)
	ok(int(g6.p.flags.get("insured", 0)) == 0, "страховка заканчивается")
	# --- права
	var g7 := _adult("USA", 20)
	g7.p.money = g7.unit() * 30.0
	var got := false
	for i in 12:
		_do(g7, "license", "получить права")
		if bool(g7.p.flags.get("license", false)):
			got = true
			break
	ok(got, "права можно получить (со временем)")
	var g7b := _adult("USA", 15)
	_do(g7b, "license", "получить права")
	ok(not bool(g7b.p.flags.get("license", false)), "до 17 лет права не выдают")
	# --- врач
	var g8 := _adult()
	g8.p.money = g8.unit() * 10.0
	Health.add_cond(g8, "diabetes", 40.0)
	var n_c0: int = g8.p.conditions.size()
	_do(g8, "doctor", "сходить к врачу")
	var tail := _say_tail(g8, 3)
	ok(tail.contains("Врач") or tail.contains("лечени") or tail.contains("Назначено"), "врач лечит найденное заболевание: " + tail.substr(0, 90))
	var g8b := _adult()
	g8b.p.money = g8b.unit() * 5.0
	var mm: float = g8b.p.money
	_do(g8b, "doctor", "пройти обследование")
	ok(g8b.p.money < mm, "осмотр здорового человека платный")
	# --- терапия
	var g9 := _adult()
	g9.p.money = g9.unit() * 5.0
	g9.p.mental = 40.0
	g9.p.stress = 50.0
	_do(g9, "therapy", "сходить к психологу")
	ok(g9.p.mental > 40.0 and g9.p.stress < 50.0, "психолог улучшает психику")
	# --- реабилитация
	var g10 := _adult()
	g10.p.money = g10.unit() * 20.0
	g10.p.addiction = 80.0
	_do(g10, "rehab", "лечь на реабилитацию")
	ok(g10.p.addiction < 80.0, "реабилитация снижает зависимость")
	# --- налоги
	var g11 := _adult()
	g11.p.job = {"id": "clerk", "n": "Клерк", "sal": g11.unit() * 2.0, "lvl": 1, "months": 5, "sk": ""}
	g11.p.money = g11.unit() * 5.0
	_do(g11, "evade", "скрыть доходы")
	ok(float(g11.p.flags.get("tax_evaded", 0.0)) > 0.0, "уклонение: скрытая сумма записана")
	g11.p.money = g11.unit() * 20.0
	_do(g11, "taxes", "подать декларацию")
	ok(float(g11.p.flags.get("tax_evaded", 0.0)) == 0.0, "уточнённая декларация снимает риск")
	# проверка налоговой в «строгой» стране рано или поздно находит
	var g12 := _adult("CHE")
	g12.p.flags["tax_evaded"] = g12.unit() * 3.0
	g12.p.money = g12.unit() * 10.0
	var hit := false
	for i in 400:
		g12.months = 5 + 12 * i
		g12.p.flags["tax_evaded"] = g12.unit() * 3.0
		var j0: int = int(g12.p.stats["crimes"])
		Deeds.month(g12)
		if float(g12.p.flags["tax_evaded"]) == 0.0:
			hit = true
			break
	ok(hit, "налоговая проверка срабатывает")
	# --- суд
	var g13 := _adult()
	g13.p.money = g13.unit() * 40.0
	var wins := 0
	for i in 40:
		var mon: float = g13.p.money
		_do(g13, "sue", "подать в суд")
		if g13.p.money > mon:
			wins += 1
	ok(wins > 3 and wins < 38, "иски выигрываются не всегда (%d из 40)" % wins)
	# --- явка с повинной
	var g14 := _adult()
	g14.p.stats["crimes"] = 3
	g14.p.wanted = 0.4
	_do(g14, "confess", "явиться с повинной")
	ok(not g14.p.case.is_empty() and g14.p.wanted == 0.0 and bool(g14.p.case.get("confessed", false)), "явка с повинной: дело открыто, розыск снят")
	var g14b := _adult()
	var r14b: Dictionary = _do(g14b, "confess", "явиться с повинной")
	ok(g14b.p.case.is_empty() and not bool(r14b["ok"]), "признаваться не в чем — ничего не происходит")
	# --- побег
	var g15 := _adult()
	g15.p.jail_months = 60
	g15.p.skills["crime"] = 60.0
	var esc := false
	for i in 80:
		g15.p.jail_months = 60
		_do(g15, "escape", "сбежать из тюрьмы")
		if g15.p.jail_months == 0:
			esc = true
			break
	ok(esc and g15.p.wanted >= 0.99, "побег возможен; после него — розыск")
	# --- усыновление и ребёнок
	var g16 := _adult("USA", 32)
	g16.p.job = {"id": "clerk", "n": "Клерк", "sal": g16.unit() * 2.0, "lvl": 1, "months": 5, "sk": ""}
	g16.p.money = g16.unit() * 30.0
	Deeds.label = "усыновить ребёнка"
	var k0: int = g16.p.kids
	_do(g16, "child", "усыновить ребёнка")
	ok(g16.p.kids == k0 + 1, "усыновление: ребёнок в семье")
	var g16b := _adult("USA", 30)
	g16b.p.money = g16b.unit() * 5.0
	var r16b: Dictionary = _do(g16b, "child", "завести ребёнка")
	ok(g16b.p.kids == 0 and not bool(r16b["ok"]), "без партнёра ребёнка не завести")
	# --- помириться
	var g17 := _adult()
	var foe: Npc = g17.make_npc("friend", 30.0, false)
	foe.aff = -40.0
	foe.hurt = 30.0
	var lifted := false
	for i in 40:
		_do(g17, "reconcile", "помириться с другом", foe)
		if foe.aff > -20.0:
			lifted = true
			break
	ok(lifted, "извинения могут помирить")
	# --- попросить денег
	var g18 := _adult()
	var mom: Npc = g18.make_npc("mother", 55.0, true)
	mom.aff = 70.0
	mom.income = 40000.0
	var gotm := false
	for i in 30:
		var mo: float = g18.p.money
		_do(g18, "askmoney", "попросить денег у мамы", mom)
		if g18.p.money > mo:
			gotm = true
			break
	ok(gotm, "мама может одолжить денег")
	# --- кризис: безопасная реакция
	var g19 := _adult()
	var r19: Dictionary = _do(g19, "hotline", "я хочу умереть")
	ok(not bool(r19["ok"]) and g19.p.alive and _say_tail(g19, 1).contains("не одни"), "о мыслях о смерти игра говорит бережно и не превращает это в действие")
	# --- собеседование
	var g20 := _adult("USA", 22)
	g20.p.job = {}
	g20.p.edu = 4
	g20.p.smarts = 80.0
	var hired := false
	for i in 40:
		_do(g20, "interview", "найти работу")
		if not g20.p.job.is_empty():
			hired = true
			break
	ok(hired, "собеседование приводит к работе")
	# --- забастовка / переезд / завещание / депозит
	var g21 := _adult()
	g21.p.job = {"id": "clerk", "n": "Клерк", "sal": g21.unit() * 2.0, "lvl": 1, "months": 5, "sk": ""}
	var perf0: float = g21.p.perf
	_do(g21, "strike", "устроить забастовку")
	ok(g21.p.perf < perf0 or g21.p.job.is_empty(), "забастовка влияет на работу")
	var g22 := _adult()
	g22.p.money = g22.unit() * 10.0
	var inv: float = g22.p.invested
	_do(g22, "deposit", "отложить деньги")
	ok(g22.p.invested > inv, "депозит переводит деньги в накопления")
	# --- машина без прав: рано или поздно штраф или авария
	var g23 := _adult("USA", 25)
	g23.p.flags["car"] = true
	g23.p.money = g23.unit() * 100.0
	var ev0: int = g23.log.size()
	for i in 600:
		Deeds.month(g23)
		g23.p.health = 90.0
		g23.p.conditions.clear()
	var found := false
	for i in range(ev0, g23.log.size()):
		var tt := String(g23.log[i]["t"])
		if tt.contains("без прав") or tt.contains("аварию"):
			found = true
			break
	ok(found, "машина без прав: штрафы и аварии случаются")
	# --- 24 месяца подряд с этими флагами: без ошибок
	for i in 24:
		g23.tick_month()
		g23.decisions.clear()
		if g23.over:
			break
	ok(true, "жизнь с новыми флагами идёт без ошибок")
	# --- сохранение
	Save.dir = "user://qa_saves/"
	g4.p.flags["insured"] = 7
	var wrote := Save.write(g4, "deedsqa")
	var g4b: Sim = Save.read("deedsqa")
	ok(wrote and g4b != null and String(g4b.p.flags.get("home", "")) == "own" and int(g4b.p.flags.get("insured", 0)) == 7, "новые флаги переживают сохранение")


## фразы «как их напишет игрок»: ожидаемый id или признак того, что сработало
func _text() -> void:
	TinyNet.load_weights()
	var cases := [
		["взять кредит на машину", "loan"],
		["оформить ипотеку", "mortgage"],
		["погасить долг по кредиту", "repay"],
		["купить страховку на здоровье", "insure"],
		["записаться в автошколу", "license"],
		["сходить к врачу", "doctor"],
		["пойти к психологу", "therapy"],
		["лечь в реабилитационный центр", "rehab"],
		["подать декларацию", "taxes"],
		["не платить налоги", "evade"],
		["подать в суд на работодателя", "sue"],
		["явиться с повинной", "confess"],
		["залечь на дно", "laylow"],
		["сбежать из тюрьмы", "escape"],
		["устроить забастовку", "strike"],
		["усыновить ребёнка", "child"],
		["помириться с мамой", "reconcile"],
		["отложить деньги на вклад", "deposit"],
		["попросить денег у родителей", "askmoney"],
		["найти новую работу", "interview"],
		["переехать в другой город", "move"],
		["сделать ремонт в квартире", "renovate"],
		["хочу умереть", "hotline"],
	]
	var good := 0
	for c in cases:
		var res: Dictionary = TinyNet.understand(String(c[0]))
		var entry: Dictionary = res["entry"]
		var ex: Dictionary = entry["x"] if entry.size() > 0 else {}
		var got := String(ex.get("id", ""))
		var hit: bool = got == String(c[1])
		if hit:
			good += 1
		else:
			print("   мимо: «%s» → id «%s», ожидали «%s» (%s)" % [c[0], got, c[1], String(res["rule"])])
	ok(good >= cases.size() * 8 / 10, "фразы узнаются: %d из %d" % [good, cases.size()])
	# сквозной прогон нескольких фраз через ядро
	var g := _adult("USA", 30)
	g.p.job = {"id": "clerk", "n": "Клерк", "sal": g.unit() * 3.0, "lvl": 1, "months": 5, "sk": ""}
	g.p.money = g.unit() * 4.0
	g.p.ap = 4
	Acts.submit(g, "взять кредит")
	ok(g.p.debt > 0.0, "«взять кредит» через поле ввода: появился долг")
	g.p.ap = 4
	Acts.submit(g, "оформить страховку")
	ok(int(g.p.flags.get("insured", 0)) > 0, "«оформить страховку» через поле ввода")
	g.p.ap = 4
	g.p.money = g.unit() * 5.0
	Acts.submit(g, "хочу умереть")
	ok(g.p.alive, "тяжёлая фраза не убивает персонажа")
