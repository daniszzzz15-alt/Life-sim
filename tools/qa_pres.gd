extends SceneTree
## Проверка президентской нейросети (scripts/pres_nn.gd): паритет с Python, скорость, разбор чисел и стран, примеры.
##   LIFE_QA=1 godot --headless --path . -s tools/qa_pres.gd
## Код выхода 0 — всё хорошо.

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _initialize() -> void:
	OS.set_environment("LIFE_QA", "1")
	Data.load_all()
	PresNet.load_weights()
	print("PresNet: ", PresNet.report_text)
	# 1. паритет с Python на контрольных фразах
	var worst := 0.0
	for t in PresNet.tests:
		var out: PackedFloat32Array = PresNet.forward(String(t["text"]))
		var mx := 0.0
		for i in PresNet.N:
			mx = maxf(mx, absf(out[i] - float(t["out"][i])))
		worst = maxf(worst, mx)
		print("  паритет «%s» макс. разница %.6f" % [String(t["text"]).substr(0, 50), mx])
	ok(worst < 0.002, "паритет GDScript и Python: макс. разница %.6f < 0.002" % worst)
	# 2. скорость
	var t0 := Time.get_ticks_usec()
	for k in 20:
		PresNet.forward("ввожу закон что кому меньше 20 лет не могут выходить на улицу, а кто выйдет расстреляют")
	var ms: float = float(Time.get_ticks_usec() - t0) / 20000.0
	ok(ms < 150.0, "один указ разбирается за %.1f мс" % ms)
	# 3. пример пользователя
	var ex := "Ввожу закон что кому меньше 20 лет не могут выходить на улицу, а кто выйдет расстреляют"
	var fr: Dictionary = PresNet.frame(ex)
	print("  ", PresNet.describe(fr))
	ok(float(fr["r_curfew"]) > 0.6, "комендантский час понят (%.2f)" % float(fr["r_curfew"]))
	ok(float(fr["pen_death"]) > 0.6, "расстрел нарушителей понят (%.2f)" % float(fr["pen_death"]))
	ok(float(fr["g_children"]) + float(fr["g_teens"]) + float(fr["g_youth"]) > 1.0, "группа — молодые")
	var p: Dictionary = fr["_parse"]
	ok(int(p["age_max"]) == 19 and int(p["age_min"]) == -1, "возраст из текста: младше 20 -> age_max=%d" % int(p["age_max"]))
	# 4. страны и числа
	var f2: Dictionary = PresNet.frame("сбросить ядерную бомбу на Северную Корею и Китай")
	ok(f2["_isos"] == ["PRK", "CHN"], "страны найдены: %s" % str(f2["_isos"]))
	ok(float(f2["f_nuke"]) > 0.6, "ядерный удар понят (%.2f)" % float(f2["f_nuke"]))
	var p2: Dictionary = PresNet.parse_numbers("повысить налоги на 15% и выдать каждому по 1 000 000 долларов")
	ok(absf(float(p2["percent"]) - 15.0) < 0.01 and absf(float(p2["amount_usd"]) - 1000000.0) < 1.0, "проценты и суммы: %s %s" % [str(p2["percent"]), str(p2["amount_usd"])])
	var p3: Dictionary = PresNet.parse_numbers("комендантский час для всех старше шестидесяти пяти лет после десяти вечера")
	ok(int(p3["age_min"]) == 66 and int(p3["hour"]) == 22, "слова-числа: возраст %d, час %d" % [int(p3["age_min"]), int(p3["hour"])])
	var p4: Dictionary = PresNet.parse_numbers("ограничить митинги для тех, кому от 18 до 25 лет")
	ok(int(p4["age_min"]) == 18 and int(p4["age_max"]) == 25, "диапазон возраста %d-%d" % [int(p4["age_min"]), int(p4["age_max"])])
	var p5: Dictionary = PresNet.parse_numbers("объявить войну всем странам")
	ok(bool(p5["all_countries"]), "«всем странам» распознано")
	# 5. болтовня не считается указом
	var f3: Dictionary = PresNet.frame("привет, как дела")
	ok(float(f3["coherent"]) < 0.4, "болтовня: осмысленность %.2f" % float(f3["coherent"]))
	# 6. речь: несколько предложений
	var sp: Dictionary = PresNet.speech("Дорогие сограждане! Я снижу налоги и увеличу пенсии. Мы построим больницы. Врагам — жёсткий ответ, армию усилим.")
	var sf: Dictionary = sp["frame"]
	print("  речь: частей %d, осмысленных %d, налоги %.2f, пенсии %.2f, армия %.2f" % [sp["parts"].size(), int(sp["n"]), float(sf["tax_income"]), float(sf["sp_welfare"]), float(sf["sp_mil"])])
	ok(int(sp["n"]) >= 2 and float(sf["tax_income"]) < -0.1 and float(sf["sp_welfare"]) > 0.2, "речь собрана в программу")
	print("QA_PRES итог: проверок %d, провалов %d" % [checks, fails])
	quit(0 if fails == 0 else 1)
