extends SceneTree
## Долгая «игра» на случайных действиях: много жизней подряд, на каждом шаге проверяются инварианты.
##   LIFE_QA=1 godot --headless --path . -s tools/qa_fuzz.gd -- <жизней> <seed> <действий в месяц> [президент 0..1] [админ 0..1]
## Ошибки скриптов Godot видны в выводе (ищите «SCRIPT ERROR»); перед каждым действием печатается строка «ACT:» — так видно виновника.

var issues := {}
var pool: Array = []
var pol_pool: Array = []
var speeches: Array = []
var acts_done := 0
var months_done := 0
var verbose_acts := true


func _initialize() -> void:
	OS.set_environment("LIFE_QA", "1")
	Save.dir = "user://qa_saves/"
	var a := OS.get_cmdline_user_args()
	var lives: int = int(a[0]) if a.size() > 0 else 10
	var sd: int = int(a[1]) if a.size() > 1 else 1
	var pace: int = int(a[2]) if a.size() > 2 else 3
	var p_pres: float = float(a[3]) if a.size() > 3 else 0.3
	var p_adm: float = float(a[4]) if a.size() > 4 else 0.15
	seed(sd)
	Data.load_all()
	TinyNet.load_weights()
	_load_pools()
	var t0 := Time.get_ticks_msec()
	var ages: Array = []
	var causes: Dictionary = {}
	for i in lives:
		var g := _life(i, pace, p_pres, p_adm)
		ages.append(g.p.age_years())
		causes[g.p.death_cause if g.over else "жив"] = int(causes.get(g.p.death_cause if g.over else "жив", 0)) + 1
	var dt: float = float(Time.get_ticks_msec() - t0) / 1000.0
	print("FUZZ жизней %d, месяцев %d, действий %d, %.0f с (%.1f мс/мес); возраст ср. %.0f" % [lives, months_done, acts_done, dt, 1000.0 * dt / maxf(months_done, 1), _avg(ages)])
	print("FUZZ исходы: ", causes)
	for k in issues:
		print("FUZZ ПРОБЛЕМА x%d: %s" % [int(issues[k]), k])
	print("FUZZ итог: проблем %d видов" % issues.size())
	quit(0 if issues.is_empty() else 1)


func _avg(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += float(x)
	return s / maxf(a.size(), 1)


func _load_pools() -> void:
	var f := FileAccess.open("res://data/phrases.json", FileAccess.READ)
	var ph: Dictionary = JSON.parse_string(f.get_as_text())
	for e in ph["e"]:
		for form in String(e[0]).split("|"):
			if form.length() >= 3:
				pool.append(form)
	for fn in ["res://tools/eval_set.txt", "res://tools/pres_eval.txt"]:
		var ff := FileAccess.open(fn, FileAccess.READ)
		if ff == null:
			continue
		while not ff.eof_reached():
			var ln := ff.get_line()
			if ln.begins_with("#") or ln.strip_edges() == "":
				continue
			var t := ln.split("||")[0].strip_edges()
			if t.length() >= 3:
				if fn.ends_with("pres_eval.txt"):
					pol_pool.append(t)
				else:
					pool.append(t)
	speeches = ["Бороться с коррупцией. Повысить пенсии. Снизить налоги для малого бизнеса.", "Усилить армию и полицию, закрыть границы.", "Бесплатная медицина и образование для всех, налог на богатых.",
		"Всё будет хорошо.", "", "а"]
	print("FUZZ пулы: действий %d, указов %d" % [pool.size(), pol_pool.size()])


func flag(what: String) -> void:
	if not issues.has(what):
		print("FUZZ! первое появление: ", what)
	issues[what] = int(issues.get(what, 0)) + 1


func _fin(x: float) -> bool:
	return not is_nan(x) and not is_inf(x)


func _check(g: Sim, ctx: String) -> void:
	var p: Person = g.p
	for k in ["health", "happy", "mental", "smarts", "looks", "fit", "stress", "addiction", "wanted", "record"]:
		var v: float = float(p.get(k))
		if not _fin(v):
			flag("%s не число (%s)" % [k, ctx])
		elif k in ["health", "happy", "mental", "smarts", "looks", "fit", "stress", "addiction"] and (v < -0.5 or v > 100.5):
			flag("%s вне 0..100 (%s)" % [k, ctx.left(30)])
		elif k in ["wanted", "record"] and (v < -0.01 or v > 1.01):
			flag("%s вне 0..100 (%s)" % [k, ctx.left(30)])
	for k in ["money", "debt", "invested"]:
		var v2: float = float(p.get(k))
		if not _fin(v2) or absf(v2) > 1e18:
			flag("%s не число или огромно: %s (%s)" % [k, str(v2), ctx.left(40)])
	if p.debt < -0.5:
		flag("долг отрицательный: %.1f (%s)" % [p.debt, ctx.left(40)])
	if p.age_m < 0:
		flag("отрицательный возраст")
	if p.ap < 0:
		flag("очки действий < 0 (%s)" % ctx.left(40))
	for k in p.rep:
		var v3: float = float(p.rep[k])
		if not _fin(v3) or v3 < -0.5 or v3 > 100.5:
			if not issues.has("репутация %s = %s (%s)" % [k, str(v3), ctx.left(40)]):
				print("FUZZ! rep до: ", rep_before, " после: ", p.rep, " money=", p.money, " debt=", p.debt)
			flag("репутация %s = %s (%s)" % [k, str(v3), ctx.left(40)])
	for n in p.npcs:
		for k2 in ["aff", "fear", "trust", "respect"]:
			if not _fin(float(n.get(k2))):
				flag("у знакомого %s не число" % k2)
	for k in ["gdp_pc", "pop", "le", "unemp", "hom", "cpi"]:
		if g.c.has(k) and (not _fin(float(g.c[k])) or float(g.c[k]) < 0.0):
			flag("страна %s: %s" % [k, str(g.c[k])])
	if Polity.is_pres(g):
		for k in ["approval", "unrest", "army", "elite", "legit", "debt", "infl"]:
			var v4: float = float(g.pol[k])
			if not _fin(v4):
				flag("pol.%s не число (%s)" % [k, ctx.left(40)])
			elif k in ["approval", "unrest", "army", "elite", "legit"] and (v4 < -0.5 or v4 > 100.5):
				flag("pol.%s вне 0..100: %.1f" % [k, v4])
		for k5 in g.pol["lev"]:
			if not _fin(float(g.pol["lev"][k5])):
				flag("рычаг %s не число" % k5)
	if g.log.size() > 700:
		flag("журнал растёт без границ: %d" % g.log.size())
	if p.alive and g.over:
		flag("игра окончена, но жив")
	if not p.alive and not g.over:
		flag("мёртв, но игра идёт")


func _resolve(g: Sim) -> void:
	var guard := 0
	while not g.decisions.is_empty() and guard < 40 and not g.over:
		guard += 1
		var d: Dictionary = g.decisions.pop_front()
		var opts: Array = d["options"]
		if opts.is_empty():
			flag("решение без вариантов: " + String(d["title"]))
			continue
		var i: int = randi() % opts.size() if String(d["title"]) != "Вы родились" else 0
		print("ACT: решение «%s» → %d" % [String(d["title"]), i])
		(opts[i][1] as Callable).call()
	if guard >= 40:
		flag("решения не заканчиваются")
	if not g.over and g.decisions.is_empty() and Elect.pending(g):
		print("ACT: выборы")
		Elect.submit(g, String(speeches[randi() % speeches.size()]))


func _text(g: Sim) -> String:
	var r := randf()
	var t := ""
	if r < 0.55:
		t = String(pool[randi() % pool.size()])
	elif r < 0.7:
		t = "%s и %s" % [pool[randi() % pool.size()], pool[randi() % pool.size()]]
	elif r < 0.8:
		t = "%s на %d долларов" % [pool[randi() % pool.size()], [0, 1, 50, 5000, 99999999, 1000000000000][randi() % 6]]
	elif r < 0.86 and not g.p.npcs.is_empty():
		var n: Npc = g.p.npcs[randi() % g.p.npcs.size()]
		t = "%s %s" % [pool[randi() % pool.size()], n.name]
	elif r < 0.9:
		var base: String = String(pool[randi() % pool.size()])
		var k: int = randi() % maxi(base.length(), 1)
		t = base.left(k) + base.substr(k + 1)
	elif r < 0.94:
		var cs: Array = Data.countries
		t = ["поехать в ", "переехать в ", "эмигрировать в "][randi() % 3] + String(cs[randi() % cs.size()]["ru"])
	else:
		t = ["", " ", "!!!", "а".repeat(400), "😀", "[b]x[/b][color=red]", "%s %d", "\n\n", "'; DROP TABLE", "не не не не", "-5000 долларов", "0", "1e999 рублей", "ё"][randi() % 13]
	return t


var rep_before: Dictionary = {}


func _act(g: Sim) -> void:
	var p: Person = g.p
	rep_before = p.rep.duplicate()
	var r := randf()
	acts_done += 1
	if Polity.is_pres(g) and r < 0.5:
		var t: String = String(pol_pool[randi() % pol_pool.size()]) if randf() < 0.85 else _text(g)
		print("ACT: УКАЗ %s" % t.left(120))
		if Polity.looks_political(t, g):
			var d: Dictionary = Polity.decree(g, t)
			if not d.has("ok"):
				flag("decree без ok")
		else:
			Acts.submit(g, t)
		return
	if r < 0.8:
		var t2: String = _text(g)
		print("ACT: ТЕКСТ %s" % t2.left(120))
		Acts.submit(g, t2)
	elif r < 0.9:
		var ms: Array = Actions.menu()
		var m: Dictionary = ms[randi() % ms.size()]
		print("ACT: МЕНЮ %s" % String(m["id"]))
		Acts.do_menu(g, String(m["id"]))
	elif not p.npcs.is_empty():
		var so: Array = Actions.social()
		var s: Dictionary = so[randi() % so.size()]
		var n: Npc = p.npcs[randi() % p.npcs.size()]
		print("ACT: СОЦ %s → %s" % [String(s["id"]), n.name])
		Acts.do_social(g, n, String(s["id"]))


func _scramble(g: Sim) -> void:
	## крайние, но допустимые состояния: так игра выглядит после админ-меню, долгих болезней, потерь
	var p: Person = g.p
	var r := randi() % 14
	var what := ""
	match r:
		0:
			p.money = 0.0
			what = "деньги 0"
		1:
			p.money = 1.0e15
			what = "деньги 1e15"
		2:
			p.debt = 1.0e12
			p.money = 0.0
			what = "долг 1e12"
		3:
			p.jail_months = 60
			p.wanted = 1.0
			what = "тюрьма"
		4:
			p.npcs.clear()
			p.partner_id = -1
			what = "нет знакомых"
		5:
			for n in p.npcs:
				n.alive = false
			what = "все знакомые мертвы"
		6:
			p.job = {}
			p.businesses.clear()
			what = "без работы"
		7:
			p.health = 1.0
			p.mental = 1.0
			p.stress = 100.0
			what = "здоровье 1"
		8:
			p.ap = 0
			what = "очков 0"
		9:
			p.kids = 12
			what = "12 детей"
		10:
			p.rep["fame"] = 100.0
			p.rep["infamy"] = 100.0
			p.wanted = 1.0
			what = "слава и позор 100"
		11:
			p.conditions.clear()
			p.addiction = 100.0
			what = "зависимость"
		12:
			p.flags["insured"] = 0
			p.flags.erase("debt_rate")
			what = "сброс флагов"
		13:
			p.record = 1.0
			p.case = {}
			what = "судимость"
	print("ACT: ВСТРЯСКА %s" % what)


func _roundtrip(g: Sim) -> Sim:
	## сохранить и загрузить: жизнь должна продолжиться с тем же состоянием
	print("ACT: сохранение/загрузка")
	if not Save.write(g, "slot1"):
		flag("Save.write вернул false")
		return g
	var g2: Sim = Save.read("slot1")
	if g2 == null:
		flag("Save.read вернул null")
		return g
	var same := true
	for k in ["age_m", "money", "debt", "health", "happy", "smarts", "ap", "office", "edu"]:
		if absf(float(g.p.get(k)) - float(g2.p.get(k))) > 0.01:
			flag("после загрузки отличается %s: %s → %s" % [k, str(g.p.get(k)), str(g2.p.get(k))])
			same = false
	if g.p.npcs.size() != g2.p.npcs.size():
		flag("после загрузки другое число знакомых")
	if Polity.is_pres(g) != Polity.is_pres(g2):
		flag("после загрузки изменился статус президента")
	elif Polity.is_pres(g):
		if g.pol["laws"].size() != g2.pol["laws"].size():
			flag("после загрузки другое число законов")
		for k in ["approval", "unrest", "army", "legit", "debt", "infl"]:
			if absf(float(g.pol[k]) - float(g2.pol[k])) > 0.01:
				flag("после загрузки отличается pol.%s" % k)
	if g.p.flags.size() != g2.p.flags.size():
		flag("после загрузки другое число флагов: %d → %d" % [g.p.flags.size(), g2.p.flags.size()])
	if g.log.size() != g2.log.size():
		flag("после загрузки другой размер журнала")
	return g2


func _life(idx: int, pace: int, p_pres: float, p_adm: float) -> Sim:
	var g := Sim.new()
	g.new_life("")
	print("FUZZ жизнь %d: %s, %s" % [idx, g.p.name, g.cn()])
	var want_pres: bool = randf() < p_pres
	var want_adm: bool = randf() < p_adm
	var max_m := 1300
	var m := 0
	if OS.get_environment("LIFE_GOD") != "":
		Admin.run(g, "god")                  # бессмертие: проверяем возраст далеко за 100 лет
		max_m = int(OS.get_environment("LIFE_GOD"))
	while not g.over and m < max_m:
		_resolve(g)
		if g.over:
			break
		if want_adm and m % 37 == 5:
			var ids: Array = []
			for sec in Admin.sections(g):
				for it in sec["items"]:
					if not String(it[0]) in ["resign", "ww", "god"]:
						ids.append(String(it[0]))
			var id: String = String(ids[randi() % ids.size()])
			print("ACT: АДМИН %s" % id)
			Admin.run(g, id)
		if want_pres and g.p.age_years() >= 30 and not Polity.is_pres(g) and m % 12 == 0 and randf() < 0.5:
			print("ACT: АДМИН president")
			Admin.run(g, "president")
		for k in pace:
			if g.over or not g.decisions.is_empty():
				break
			if g.p.ap > 0 or Polity.is_pres(g):
				_act(g)
				_check(g, "после действия")
		_resolve(g)
		if g.over:
			break
		if randf() < 0.04 and g.decisions.is_empty():
			_scramble(g)
		if m > 0 and m % 150 == 0 and g.decisions.is_empty():
			g = _roundtrip(g)
		print("ACT: месяц %d (%d лет)" % [m, g.p.age_years()])
		g.advance(1)
		months_done += 1
		m += 1
		_check(g, "после месяца")
	if g.over:
		var st: String = g.summary_text()
		if st.length() < 50:
			flag("итог жизни пустой")
	return g
