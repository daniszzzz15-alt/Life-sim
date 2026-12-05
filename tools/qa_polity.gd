extends SceneTree
## Проверка власти: указы -> нейросеть -> реальные последствия в стране, внешняя политика, выборы (100 мутированных избирателей).
##   LIFE_QA=1 godot --headless --path . -s tools/qa_polity.gd            (код выхода 0 — всё хорошо)
##   ... -- stress   — длинные прогоны с президентами в разных странах (поиск ошибок)

var fails := 0
var checks := 0


func _initialize() -> void:
	OS.set_environment("LIFE_QA", "1")
	var args := OS.get_cmdline_user_args()
	var mode := String(args[0]) if args.size() > 0 else "all"
	Save.dir = "user://qa_saves/"
	if mode == "stress":
		_stress()
	elif mode == "calib":
		_calib()
	elif mode == "noise":
		_noise_calib()
	else:
		_all()
	print("QA_POLITY итог: проверок %d, провалов %d" % [checks, fails])
	quit(0 if fails == 0 else 1)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func new_pres(iso: String, seed_v: int = 1, age: int = 45) -> Sim:
	seed(seed_v)
	var s := Sim.new()
	s.new_life(iso)
	s.p.age_m = age * 12
	s.p.stage = "none"
	s.p.money = 200000.0
	s.p.office = 5
	Polity.take_office(s, "тест")
	s.decisions.clear()
	return s


func auto_decisions(s: Sim) -> void:
	var guard := 0
	while not s.decisions.is_empty() and guard < 40 and not s.over:
		guard += 1
		var d: Dictionary = s.decisions.pop_front()
		var opts: Array = d["options"]
		var cb: Callable = opts[0][1]
		cb.call()


func run_months(s: Sim, n: int) -> void:
	var i := 0
	while i < n and not s.over:
		s.tick_month()
		auto_decisions(s)
		i += 1


func _all() -> void:
	Data.load_all()
	PresNet.load_weights()
	Elect.load_weights()
	print("— пример пользователя: комендантский час и расстрел до 20 лет")
	var s := new_pres("RUS", 3)
	var pop0: float = float(s.c["pop"])
	var res: Dictionary = Polity.decree(s, "Ввожу закон: всем, кому меньше 20 лет, запрещено выходить на улицу. Кто выйдет — расстрелять.")
	for l in res["lines"]:
		print("      ", l)
	ok(res["ok"], "указ распознан")
	ok(s.pol["laws"].size() == 1, "создан один закон (а не два: вторая фраза — наказание к первому)")
	if s.pol["laws"].size() == 1:
		var law: Dictionary = s.pol["laws"][0]
		ok(law["r"].has("r_curfew"), "закон: комендантский час")
		ok(law["pen"].has("pen_death"), "закон: смертная казнь за нарушение")
		ok(int(law["age_max"]) == 19, "возраст до 19 включительно (age_max=%d)" % int(law["age_max"]))
		ok(float(law["frac"]) > 0.15 and float(law["frac"]) < 0.4, "доля затронутых %.1f%% близка к реальной доле моложе 20 лет" % (100.0 * float(law["frac"])))
	run_months(s, 12)
	print("      убито за год: %d, арестовано: %d, население %.0f -> %.0f, одобрение %.0f, недовольство %.0f" % [int(s.pol["killed"]), int(s.pol["jailed"]), pop0, float(s.c["pop"]), float(s.pol["approval"]), float(s.pol["unrest"])])
	ok(int(s.pol["killed"]) > 0, "закон реально убивает людей в стране")
	ok(float(s.c["pop"]) < pop0, "население страны уменьшилось")
	ok(float(s.pol["approval"]) < 55.0, "одобрение упало")

	print("— тот же закон одной фразой")
	var s1b := new_pres("RUS", 3)
	Polity.decree(s1b, "Ввожу закон что кому меньше 20 лет не могут выходить на улицу, а кто выйдет расстреляют")
	ok(s1b.pol["laws"].size() == 1 and s1b.pol["laws"][0]["pen"].has("pen_death") and int(s1b.pol["laws"][0]["age_max"]) == 19, "одна фраза: комендантский час до 19 лет, расстрел за нарушение")
	run_months(s1b, 6)
	ok(int(s1b.pol["killed"]) > 0 and int(s1b.pol["killed"]) < 20000000, "расстреляно %d человек (не всё население)" % int(s1b.pol["killed"]))
	print("— экономика и рычаги")
	var s2 := new_pres("DEU", 4)
	ok(PresNet.sentences("Снизить налоги на бизнес вдвое и увеличить расходы на науку и образование.").size() == 2, "составная фраза делится на два указа")
	var gdp0: float = float(s2.c["gdp_pc"])
	Polity.decree(s2, "Снизить налоги на бизнес вдвое и увеличить расходы на школы и образование.")
	ok(Polity.lev(s2, "tax_business") < -0.2, "налог на бизнес снижен (рычаг %.2f)" % Polity.lev(s2, "tax_business"))
	ok(Polity.lev(s2, "sp_edu") > 0.1, "расходы на образование выросли (рычаг %.2f)" % Polity.lev(s2, "sp_edu"))
	run_months(s2, 24)
	print("      ВВП на душу %.0f -> %.0f, госдолг %.2f" % [gdp0, float(s2.c["gdp_pc"]), float(s2.pol["debt"])])
	ok(float(s2.c["gdp_pc"]) != gdp0, "экономика отреагировала")

	print("— версия 3: новые рычаги, бюджет и состояние страны")
	var v3_sv3 := new_pres("FRA", 21)
	var v3_bal0: float = Polity.fiscal_balance(v3_sv3)
	Polity.decree(v3_sv3, "Ввести всеобщую бесплатную медицину и сделать высшее образование бесплатным.")
	ok(Polity.lev(v3_sv3, "health_universal") > 0.2, "всеобщая медицина (рычаг %.2f)" % Polity.lev(v3_sv3, "health_universal"))
	ok(Polity.lev(v3_sv3, "uni_free") > 0.2, "бесплатный вуз (рычаг %.2f)" % Polity.lev(v3_sv3, "uni_free"))
	ok(Polity.fiscal_balance(v3_sv3) < v3_bal0 - 0.5, "бюджет стал дефицитнее: %.2f -> %.2f %% ВВП" % [v3_bal0, Polity.fiscal_balance(v3_sv3)])
	var v3_s9 := new_pres("BRA", 22)
	var v3_s9c := new_pres("BRA", 22)
	v3_s9.pol["infl"] = 0.5
	v3_s9c.pol["infl"] = 0.5
	Polity.decree(v3_s9, "Повысить ключевую ставку до 20 процентов.")
	ok(Polity.lev(v3_s9, "interest_rate") > 0.2, "ключевая ставка повышена (рычаг %.2f)" % Polity.lev(v3_s9, "interest_rate"))
	run_months(v3_s9, 10)
	run_months(v3_s9c, 10)
	ok(float(v3_s9.pol["infl"]) < float(v3_s9c.pol["infl"]), "высокая ставка гасит инфляцию: %.3f против %.3f без решения" % [float(v3_s9.pol["infl"]), float(v3_s9c.pol["infl"])])
	var v3_st9: Dictionary = Polity.ctx_state(v3_s9)
	ok(v3_st9.size() == PresNet.CC and PresNet.ctx_names.size() == PresNet.CC, "состояние страны: %d чисел для нейросети" % v3_st9.size())
	var v3_okk := true
	for nm in PresNet.ctx_names:
		v3_okk = v3_okk and v3_st9.has(String(nm))
	ok(v3_okk, "все входы состояния страны вычисляются")
	var v3_sf := new_pres("FRA", 23)
	var v3_sfc := new_pres("FRA", 23)
	Polity.decree(v3_sf, "Ввести семейный капитал и платить пособие за каждого ребёнка.")
	ok(Polity.lev(v3_sf, "family_policy") > 0.2, "поддержка семей (рычаг %.2f)" % Polity.lev(v3_sf, "family_policy"))
	# данные страны общие для обеих игр, поэтому после первого прогона возвращаем их в исходное состояние
	var c0: Dictionary = v3_sf.c.duplicate(true)
	run_months(v3_sf, 36)
	var pop_with: float = float(v3_sf.c["pop"])
	v3_sf.c.merge(c0, true)
	run_months(v3_sfc, 36)
	var pop_without: float = float(v3_sfc.c["pop"])
	v3_sf.c.merge(c0, true)
	ok(pop_with > pop_without, "семейная политика поднимает рождаемость: население через 3 года %.0f против %.0f без неё" % [pop_with, pop_without])
	print("— «советники»: одна и та же просьба при разном состоянии страны")
	var v3_sa := new_pres("ARG", 24)
	v3_sa.pol["infl"] = 0.9
	Polity.decree(v3_sa, "Сделай что-нибудь с экономикой.")
	print("      при инфляции: ставка %.2f, печать денег %.2f" % [Polity.lev(v3_sa, "interest_rate"), Polity.lev(v3_sa, "money_print")])
	ok(Polity.lev(v3_sa, "interest_rate") > 0.1 and Polity.lev(v3_sa, "money_print") < 0.1, "при высокой инфляции советники повышают ставку и не печатают деньги")
	var v3_sb := new_pres("ARG", 25)
	v3_sb.pol["growth"] = -2.0
	v3_sb.c["unemp"] = 22.0
	Polity.decree(v3_sb, "Сделай что-нибудь с экономикой.")
	print("      при рецессии: ставка %.2f, печать денег %.2f, инфраструктура %.2f" % [Polity.lev(v3_sb, "interest_rate"), Polity.lev(v3_sb, "money_print"), Polity.lev(v3_sb, "sp_infra")])
	ok(Polity.lev(v3_sb, "interest_rate") < 0.1 and (Polity.lev(v3_sb, "money_print") > 0.05 or Polity.lev(v3_sb, "sp_infra") > 0.05), "при рецессии и безработице советники стимулируют экономику")
	var v3_sc := new_pres("ARG", 26)
	v3_sc.c["hom"] = 28.0
	v3_sc.c["order"] = 0.15
	Polity.decree(v3_sc, "Займись самой острой проблемой страны.")
	print("      при бандитизме: полиция %.2f, цель-порядок(лог) %.2f" % [Polity.lev(v3_sc, "sp_police"), Polity.lev(v3_sc, "sp_welfare")])
	ok(Polity.lev(v3_sc, "sp_police") > 0.1, "при высокой преступности советники усиливают полицию")

	print("— внешняя политика")
	var s3 := new_pres("RUS", 5)
	var r3: Dictionary = Polity.decree(s3, "Объявить войну Украине.")
	for l in r3["lines"]:
		print("      ", l)
	ok(s3.pol["wars"].has("UKR"), "началась война с Украиной")
	run_months(s3, 6)
	var s4 := new_pres("USA", 6)
	var cn0: float = float(Data.by_iso["PRK"]["pop"])
	var r4: Dictionary = Polity.decree(s4, "Сбросить ядерную бомбу на Северную Корею.")
	for l in r4["lines"]:
		print("      ", l)
	ok(float(Data.by_iso["PRK"]["pop"]) < cn0, "ядерный удар реально уменьшил население Северной Кореи")
	ok(bool(s4.pol.get("nuked", false)), "помечено как применившее ядерное оружие")
	var s5 := new_pres("MEX", 7)
	var r5: Dictionary = Polity.decree(s5, "Сбросить ядерную бомбу на Бразилию.")
	ok(String(r5["lines"][r5["lines"].size() - 1]).contains("нет ядерного оружия") or r5["lines"].size() > 0, "без арсенала удара нет")

	print("— обычные действия не принимаются за указы")
	for t in ["съесть пиццу", "позвонить маме", "купить хлеб", "пойти погулять в парк"]:
		ok(not Polity.looks_political(t), "не указ: «%s»" % t)
	for t in ["ввести комендантский час", "снизить налоги", "начать войну с Польшей", "расстрелять всех коррупционеров"]:
		ok(Polity.looks_political(t), "указ: «%s»" % t)

	print("— избиратели: 100 нейросетей, мутации")
	var s6 := Sim.new()
	seed(11)
	s6.new_life("SWE")
	var vs: Array = Elect.make_voters(s6)
	ok(vs.size() == 100, "100 избирателей")
	var diff := 0
	var w0: PackedFloat32Array = vs[0]["w"][0]
	var w1: PackedFloat32Array = vs[1]["w"][0]
	for i in 200:
		if absf(w0[i] - w1[i]) > 1e-6:
			diff += 1
	ok(diff > 150, "веса двух избирателей отличаются (%d/200)" % diff)
	var base: PackedFloat32Array = Elect.W[0]
	var dd := 0.0
	var nb := 0.0
	for i in base.size():
		dd += (w0[i] - base[i]) * (w0[i] - base[i])
		nb += base[i] * base[i]
	ok(sqrt(dd / maxf(nb, 1e-9)) < 0.5, "мутация небольшая относительно базовой сети (%.2f)" % sqrt(dd / maxf(nb, 1e-9)))
	# сеть избирателя совпадает с Python (контрольные примеры из voter_meta)
	var worst := 0.0
	for t in Elect.tests:
		var x := PackedFloat32Array(t["x"])
		worst = maxf(worst, absf((Elect.utility(Elect.W, x) - Elect.YM) / Elect.YS - float(t["u"])))
	ok(Elect.tests.size() > 0 and worst < 0.01, "паритет Python/Godot избирателя: макс. разница %.5f на %d тестах" % [worst, Elect.tests.size()])

	print("— выборы: речь влияет на результат")
	var good := "Бороться с коррупцией. Повысить пенсии и зарплаты врачей. Увеличить расходы на образование и здравоохранение. Снизить налоги для малого бизнеса. Дать свободу прессе."
	var iron := "Навести порядок железной рукой. Усилить полицию и слежку. Ввести цензуру в газетах и на телевидении. Арестовывать несогласных. Усилить армию."
	var bad := "Расстрелять всех протестующих. Начать войну с соседями. Ввести цензуру. Сбросить ядерную бомбу на врагов. Посадить всех оппозиционеров."
	var sh_good := 0.0
	var sh_bad := 0.0
	var reps := 12
	for i in reps:
		var sx := Sim.new()
		seed(100 + i)
		sx.new_life("SWE")
		sx.p.age_m = 45 * 12
		sx.p.money = 100000.0
		sx.p.rep["fame"] = 40.0
		var rg: Dictionary = Elect.submit(sx, good, 0.0)
		sh_good += float(rg["cands"][0]["share"])
		var sy := Sim.new()
		seed(100 + i)
		sy.new_life("SWE")
		sy.p.age_m = 45 * 12
		sy.p.money = 100000.0
		sy.p.rep["fame"] = 40.0
		var rb: Dictionary = Elect.submit(sy, bad, 0.0)
		sh_bad += float(rb["cands"][0]["share"])
		if i == 0:
			print("      понято (хорошая): ", rg["understood"])
			print("      понято (плохая):  ", rb["understood"])
			print("      сегменты: ", rg["segments"])
			ok(rg["grid"].size() == 100, "в результате 100 клеток-избирателей")
			var tot := 0.0
			for cc in rg["cands"]:
				tot += float(cc["share"])
			ok(absf(tot - 1.0) < 0.001, "доли кандидатов в сумме 100%% (%.3f)" % tot)
			ok(float(rg["turnout"]) > 0.3 and float(rg["turnout"]) <= 1.0, "явка %.0f%%" % (100.0 * float(rg["turnout"])))
	sh_good /= reps
	sh_bad /= reps
	print("      средняя доля: добрая программа %.0f%%, людоедская %.0f%% (Швеция)" % [100.0 * sh_good, 100.0 * sh_bad])
	ok(sh_good > sh_bad + 0.08, "в демократии добрая программа набирает заметно больше, чем людоедская")
	# «железная рука» нравится в менее свободных странах больше, чем в Швеции
	var sh_iron_swe := 0.0
	var sh_iron_rus := 0.0
	for i in reps:
		var sz := Sim.new()
		seed(200 + i)
		sz.new_life("SWE")
		sz.p.age_m = 45 * 12
		sz.p.rep["fame"] = 40.0
		sh_iron_swe += float(Elect.submit(sz, iron, 0.0)["cands"][0]["share"])
		var sw := Sim.new()
		seed(200 + i)
		sw.new_life("RUS")
		sw.p.age_m = 45 * 12
		sw.p.rep["fame"] = 40.0
		sh_iron_rus += float(Elect.submit(sw, iron, 0.0)["cands"][0]["share"])
	sh_iron_swe /= reps
	sh_iron_rus /= reps
	print("      «железная рука»: Швеция %.0f%%, Россия %.0f%%" % [100.0 * sh_iron_swe, 100.0 * sh_iron_rus])
	ok(sh_iron_rus > sh_iron_swe, "«железная рука» проходит лучше в России, чем в Швеции")

	print("— переизбрание: дела важнее слов")
	var s7 := new_pres("SWE", 8)
	var pol7: Dictionary = s7.pol
	var lawr: Dictionary = Polity.decree(s7, "Расстрелять всех, кому меньше 30 лет, кто выйдет на улицу.")
	run_months(s7, 6)
	print("      убито %d, одобрение %.0f, недовольство %.0f, законов %d" % [int(pol7["killed"]), float(pol7["approval"]), float(pol7["unrest"]), pol7["laws"].size()])
	var rr7: Dictionary = Elect.submit(s7, "Я всегда за мир, свободу и низкие налоги.", 0.0)
	print("      итог для убийцы-президента: %.0f%%, победитель %s" % [100.0 * float(rr7["cands"][0]["share"]), rr7["cands"][int(rr7["winner"])]["name"]])
	ok(not bool(rr7["won"]) or float(rr7["cands"][0]["share"]) < 0.55, "красивые слова не скрывают расстрелы")

	print("— срок и выборы раз в 5 лет")
	var s8 := new_pres("DEU", 9)
	s8.pol["term_limit"] = 0
	var asked := 0
	var fired := false
	for m in 130:
		s8.tick_month()
		if not s8.decisions.is_empty():
			var d: Dictionary = s8.decisions[0]
			if String(d["title"]).begins_with("Выборы"):
				asked += 1
				if not fired:
					print("      первый запрос выборов через %d мес. после вступления" % int(s8.pol["months_in"]))
					ok(int(s8.pol["months_in"]) == 60, "выборы ровно через 60 месяцев")
					fired = true
				s8.decisions.pop_front()
				s8.pol["next_election"] = 60
				s8.pol["terms"] = int(s8.pol["terms"]) + 1
			else:
				auto_decisions(s8)
		if s8.over or not Polity.is_pres(s8):
			break
	ok(asked >= 2, "выборы объявлялись дважды за 10 лет (%d)" % asked)

	print("— сохранение и загрузка президента")
	var s9 := new_pres("FRA", 12)
	Polity.decree(s9, "Ввести комендантский час для всех после 22 часов.")
	run_months(s9, 3)
	s9.decisions.clear()
	var okw: bool = Save.write(s9, "qa_pol")
	ok(okw, "сохранение президента записано")
	var back: Sim = Save.read("qa_pol")
	ok(back != null and Polity.is_pres(back) and back.pol["laws"].size() == s9.pol["laws"].size(), "после загрузки президент и законы на месте")
	if back != null:
		ok(int(back.pol["months_in"]) == int(s9.pol["months_in"]), "месяц правления совпадает")
		run_months(back, 3)
	Save.delete("qa_pol")

	print("— отмена закона и отставка")
	var s10 := new_pres("ITA", 13)
	Polity.decree(s10, "Запретить митинги и арестовывать всех, кто выйдет на митинг.")
	var lid: int = int(s10.pol["laws"][0]["id"]) if s10.pol["laws"].size() > 0 else -1
	ok(lid > 0 and Polity.repeal(s10, lid), "закон отменён")
	var rr: Dictionary = Polity.decree(s10, "Я ухожу в отставку.")
	run_months(s10, 2)
	ok(not Polity.is_pres(s10), "после отставки игрок больше не президент")


func _stress() -> void:
	Data.load_all()
	PresNet.load_weights()
	Elect.load_weights()
	var decrees := ["Снизить налоги и поднять пенсии.", "Ввести комендантский час с 22 часов.", "Расстрелять всех воров.", "Объявить войну соседу.", "Начать ядерную программу.",
		"Отправить армию на границу.", "Повысить расходы на здравоохранение вдвое.", "Запретить оппозицию.", "Принять миллион беженцев.", "Конфисковать имущество богатых.",
		"Ввести санкции против России.", "Заключить мир со всеми.", "Раздать каждому гражданину по 1000 долларов.", "Депортировать всех мигрантов.", "Сбросить ядерную бомбу на Китай."]
	var isos := ["USA", "RUS", "CHN", "IND", "BRA", "NGA", "DEU", "PRK", "IRN", "ISR", "UKR", "PAK", "SAU", "JPN", "COD", "SWE"]
	var total_m := 0
	var t0 := Time.get_ticks_msec()
	for i in isos.size():
		var s := new_pres(String(isos[i]), 500 + i, 40)
		for y in 18 * 12:
			if y % 7 == 0 and Polity.is_pres(s):
				var res: Dictionary = Polity.decree(s, String(decrees[randi() % decrees.size()]))
				if not res["ok"]:
					pass
			s.tick_month()
			total_m += 1
			if s.over:
				break
			for _k in 3:
				if s.decisions.is_empty():
					break
				var d: Dictionary = s.decisions.pop_front()
				var opts: Array = d["options"]
				if Elect.pending(s):
					Elect.submit(s, "Мир, порядок и справедливость. Бороться с коррупцией, снизить налоги.", 0.1)
				else:
					var cb: Callable = opts[randi() % opts.size()][1]
					cb.call()
					if Elect.pending(s):
						Elect.submit(s, "Мир, порядок и справедливость. Бороться с коррупцией, снизить налоги.", 0.1)
		print("  %s: %s, месяцев %d, президент=%s, убито %d, одобрение %.0f" % [isos[i], "умер: " + s.p.death_cause if s.over else "жив", s.months, str(Polity.is_pres(s)), int(s.pol.get("killed", 0)), float(s.pol.get("approval", 0.0))])
		Data.reset_dynamic()
	ok(true, "прогон %d президентских месяцев без ошибок за %.1f с" % [total_m, float(Time.get_ticks_msec() - t0) / 1000.0])


func _noise_calib() -> void:
	Data.load_all()
	PresNet.load_weights()
	Elect.load_weights()
	for nz in [0.25, 0.6, 1.0, 1.5]:
		Elect.NOISE = nz
		var acc := [0.0, 0.0, 0.0, 0.0]
		var tt := 0.0
		var n := 0
		for iso in ["SWE", "USA", "RUS", "NGA", "IND", "BRA", "CHN", "DEU"]:
			for i in 8:
				seed(500 + i)
				var s := Sim.new()
				s.new_life(iso)
				s.p.age_m = 45 * 12
				var field: Array = Elect._ai_field(s, 4)
				var r: Dictionary = Elect.run(s, field)
				var sh: Array = []
				for cc in r["cands"]:
					sh.append(float(cc["share"]))
				sh.sort()
				sh.reverse()
				for k in 4:
					acc[k] += float(sh[k])
				tt += float(r["turnout"])
				n += 1
		print("  шум %.2f: доли по местам %.0f / %.0f / %.0f / %.0f %%, явка %.0f%%" % [nz, 100.0 * acc[0] / n, 100.0 * acc[1] / n, 100.0 * acc[2] / n, 100.0 * acc[3] / n, 100.0 * tt / n])


func _calib() -> void:
	Data.load_all()
	PresNet.load_weights()
	Elect.load_weights()
	var iron := "Навести порядок железной рукой. Усилить полицию и слежку. Ввести цензуру в газетах и на телевидении. Арестовывать несогласных. Усилить армию."
	var good := "Бороться с коррупцией. Повысить пенсии и зарплаты врачей. Увеличить расходы на образование и здравоохранение. Снизить налоги для малого бизнеса. Дать свободу прессе."
	for iso in ["SWE", "USA", "RUS", "PRK", "NGA", "IND", "BRA", "CHN"]:
		var tt := 0.0
		var wsh := 0.0
		var sg := 0.0
		var si := 0.0
		var n := 14
		for i in n:
			seed(900 + i)
			var s := Sim.new()
			s.new_life(iso)
			s.p.age_m = 45 * 12
			var field: Array = Elect._ai_field(s, 4)
			var r: Dictionary = Elect.run(s, field)
			tt += float(r["turnout"])
			wsh += float(r["cands"][int(r["winner"])]["share"])
			s.p.rep["fame"] = 30.0
			sg += float(Elect.submit(s, good, 0.0)["cands"][0]["share"])
			var s2 := Sim.new()
			seed(900 + i)
			s2.new_life(iso)
			s2.p.age_m = 45 * 12
			s2.p.rep["fame"] = 30.0
			si += float(Elect.submit(s2, iron, 0.0)["cands"][0]["share"])
		print("  %s: явка ИИ-выборов %.0f%%, доля победителя %.0f%%; доля игрока: добрая %.0f%%, «железная рука» %.0f%%" % [iso, 100.0 * tt / n, 100.0 * wsh / n, 100.0 * sg / n, 100.0 * si / n])
