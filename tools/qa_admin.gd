extends SceneTree
## Проверка админ-меню (scripts/admin.gd):  LIFE_QA=1 godot --headless --path . -s tools/qa_admin.gd
## Код выхода 0 — всё хорошо.

var fails := 0
var checks := 0


func _initialize() -> void:
	OS.set_environment("LIFE_QA", "1")
	Save.dir = "user://qa_saves/"
	seed(20261206)
	_all()
	print("QA_ADMIN итог: проверок %d, провалов %d" % [checks, fails])
	quit(0 if fails == 0 else 1)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _life(iso: String = "FRA", age: int = 20) -> Sim:
	var g := Sim.new()
	g.new_life(iso)
	g.p.age_m = 12 * age
	g.p.stage = "none"
	g.p.in_school = false
	g.p.ap = 4
	g.decisions.clear()
	return g


func _all() -> void:
	print("— деньги")
	var g := _life()
	var m0: float = g.p.money
	Admin.run(g, "m1m")
	ok(g.p.money >= m0 + 1e6 - 1.0, "+$1 млн: %s" % U.money(g.p.money))
	Admin.run(g, "m1t")
	ok(g.p.money >= 1e12, "+$1 трлн: %s" % U.money(g.p.money))
	ok(U.money(1.5e12).ends_with("трлн"), "формат триллионов: " + U.money(1.5e12))
	g.p.debt = 5000.0
	g.p.flags["debt_rate"] = 0.1
	Admin.run(g, "debt0")
	ok(g.p.debt == 0.0 and not g.p.flags.has("debt_rate"), "долги списаны")
	ok(bool(g.p.flags.get("admin", false)), "жизнь помечена меткой «админ»")
	g.tick_month()
	ok(g.p.money > 0.0, "игра идёт дальше после читов")
	print("— репутация и тело")
	g.p.rep["infamy"] = 60.0
	g.p.rep["fear"] = 50.0
	Admin.run(g, "rep_clean")
	ok(float(g.p.rep["infamy"]) == 0.0 and float(g.p.rep["fear"]) == 0.0, "позор и страх стёрты")
	Admin.run(g, "rep_good")
	ok(float(g.p.rep["respect"]) == 100.0 and float(g.p.rep["fame"]) == 100.0 and float(g.p.rep["trust"]) == 100.0, "репутация на максимум")
	g.p.health = 10.0
	g.p.conditions.append({"id": "flu", "name": "грипп", "kind": "disease", "sev": 0.5, "months": 3, "chronic": false})
	Admin.run(g, "heal")
	ok(g.p.health == 100.0 and g.p.conditions.is_empty(), "здоровье 100, болезни убраны")
	Admin.run(g, "skills")
	var all100 := true
	for k in Admin.SKILLS:
		all100 = all100 and float(g.p.skills[k]) == 100.0
	ok(all100, "все навыки 100")
	Admin.run(g, "ap")
	ok(g.p.ap >= 10, "очки действий: %d" % g.p.ap)
	print("— закон")
	g.p.record = 0.8
	g.p.wanted = 0.9
	g.p.jail_months = 24
	Admin.run(g, "clean_law")
	ok(g.p.record == 0.0 and g.p.wanted == 0.0 and g.p.jail_months == 0, "судимость, розыск и тюрьма стёрты")
	print("— бессмертие")
	Admin.run(g, "god")
	ok(bool(g.p.flags["god"]), "бессмертие включено")
	g.die("тест")
	ok(not g.over and g.p.alive, "в бессмертии die() не убивает")
	Admin.run(g, "god")
	g.die("тест")
	ok(g.over and not g.p.alive, "после выключения смерть работает")
	ok(g.summary_text().contains("админ-меню"), "в итогах жизни есть пометка про админ-меню")
	print("— президент")
	var g2 := _life("FRA", 20)
	var r: String = Admin.run(g2, "president")
	ok(Polity.is_pres(g2), "стал президентом: " + r)
	Admin.run(g2, "support")
	ok(float(g2.pol["approval"]) == 100.0 and float(g2.pol["unrest"]) == 0.0, "максимальная поддержка")
	g2.pol["infl"] = 0.7
	g2.pol["debt"] = 2.0
	Admin.run(g2, "econ_fix")
	ok(float(g2.pol["infl"]) == 0.0 and float(g2.pol["debt"]) <= 0.3, "экономика починена")
	Admin.run(g2, "dictator")
	ok(bool(g2.pol["dictator"]), "диктатура включена")
	var n0: int = int(g2.pol["nukes"])
	Admin.run(g2, "nukes")
	ok(int(g2.pol["nukes"]) == n0 + 100, "боеголовки +100")
	for i in 14:
		g2.tick_month()
	ok(Polity.is_pres(g2) and not g2.over, "годовая игра президентом после читов идёт без сбоев")
	var d: Dictionary = Polity.decree(g2, "Снизить налоги и поднять ключевую ставку.")
	ok(bool(d["ok"]), "указы работают")
	Admin.run(g2, "resign")
	ok(not Polity.is_pres(g2) and g2.p.office == 0, "отставка")
	var g3 := _life("FRA", 8)
	ok(Admin.run(g3, "president").contains("Слишком молоды"), "ребёнка президентом не сделать")
	var by0: int = g3.p.birth_year
	var npc_ages: Array = []
	for n in g3.p.npcs:
		npc_ages.append(float(n.age))
	Admin.run(g3, "adult30")
	ok(g3.p.age_years() == 30, "повзрослел до 30")
	ok(g3.p.birth_year == g3.w.year - 30 and g3.p.birth_year < by0, "год рождения пересчитан под возраст 30")
	var older := 0
	for i in g3.p.npcs.size():
		if i < npc_ages.size() and (float(g3.p.npcs[i].age) > float(npc_ages[i]) + 20.0 or not g3.p.npcs[i].alive):
			older += 1
	ok(older == npc_ages.size() and older > 0, "близкие повзрослели вместе с игроком (или умерли от старости)")
	Admin.run(g3, "rename", "[b]Имя[/b]\n[color=red]")
	ok(not g3.p.name.contains("[") and g3.p.name.length() <= 40, "в имени нет квадратных скобок (BBCode)")
	Acts.submit(g3, "пойти гулять [table=2][cell]x[/cell] [img]res://icon.svg[/img] [url=x]ссылка[/url]")
	var bad_log := 0
	for e in g3.log:
		if String(e["t"]).contains("[table") or String(e["t"]).contains("[img") or String(e["t"]).contains("[url"):
			bad_log += 1
	ok(bad_log == 0, "BBCode из текста игрока не попадает в журнал")
	Admin.run(g3, "president")
	ok(Polity.is_pres(g3), "после взросления стал президентом")
	print("— переезд, мир, имя")
	var g4 := _life("FRA", 25)
	Admin.run(g4, "president")
	var old_iso: String = g4.p.iso
	Admin.run(g4, "move", "JPN")
	ok(g4.p.iso == "JPN" and String(g4.c["iso"]) == "JPN" and not Polity.is_pres(g4), "переезд в Японию, пост президента оставлен")
	ok(Admin.run(g4, "move", "XXX") == "Нет такой страны.", "несуществующая страна")
	Admin.run(g4, "rename", "Тестер")
	ok(g4.p.name == "Тестер", "переименование")
	var pn: int = g4.w.pandemics.size()
	Admin.run(g4, "pandemic")
	ok(g4.w.pandemics.size() == pn + 1, "пандемия началась")
	Admin.run(g4, "ww")
	ok(g4.w.ww_months > 0, "мировая война началась")
	Admin.run(g4, "peace")
	ok(g4.w.ww_months == 0, "мир во всём мире")
	for i in 6:
		g4.tick_month()
	ok(not g4.over or g4.p.alive == false, "мир после мировых событий считается дальше")
	print("— сохранение сохраняет метки")
	Save.write(g4, "qa_admin")
	var back: Sim = Save.read("qa_admin")
	ok(back != null and bool(back.p.flags.get("admin", false)), "метка «админ» после загрузки")
	Save.delete("qa_admin")
	print("— разделы")
	for sec in Admin.sections(g4):
		for it in sec["items"]:
			if String(it[0]) in ["president", "resign", "move", "rename"]:
				continue
			var gx := _life("USA", 30)
			var out: String = Admin.run(gx, String(it[0]))
			ok(out != "" and out != "Неизвестная команда.", "команда «%s» → %s" % [String(it[0]), out])
