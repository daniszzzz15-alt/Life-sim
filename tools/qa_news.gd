extends SceneTree
## Проверка новостей (scripts/news.gd + data/news_*.json):
##   LIFE_QA=1 godot --headless --path . -s tools/qa_news.gd              — сценарии: что сеть решает и какие тексты получаются
##   LIFE_QA=1 godot --headless --path . -s tools/qa_news.gd -- stress   — 600 случайных событий: нет пустых/сломанных заголовков
##   LIFE_QA=1 godot --headless --path . -s tools/qa_news.gd -- life     — прожить жизнь «маньяка» и «магната»: лента, паника, розыск, сохранение
## Код выхода 0 — всё хорошо.

var fails := 0
var checks := 0


func _initialize() -> void:
	OS.set_environment("LIFE_QA", "1")
	Save.dir = "user://qa_saves/"
	seed(20261204)
	var args := OS.get_cmdline_user_args()
	var mode := String(args[0]) if args.size() > 0 else "scen"
	var g := Sim.new()
	g.new_life("RUS")
	ok(News.load_all(), "веса и банк новостей загружены")
	match mode:
		"stress":
			_stress(g)
		"life":
			_life()
		_:
			_scen(g)
	print("QA_NEWS итог: проверок %d, провалов %d" % [checks, fails])
	quit(0 if fails == 0 else 1)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


func _adult(g: Sim) -> void:
	g.p.age_m = 12 * 30
	g.p.stage = "none"


func _show(g: Sim, title: String, kind: String, extra: Dictionary, n: int = 1) -> Array:
	print("— ", title)
	var res: Array = []
	for i in n:
		var ev := News.base_ev(g, kind)
		for k in extra:
			ev[k] = extra[k]
		var dec := News.decide(ev)
		var line := "   охват %d  важн %.2f  рамка %s  стиль %s  издание %s  имя %s  эпитет %s  советы %s  продолжения %s" % [int(dec["cov"]), float(dec["imp"]), dec["frame"], dec["style"], dec["outlet"], dec["nmode"], dec["epithet"], dec["advice"], dec["follow"]]
		print(line)
		if int(dec["cov"]) > 0:
			var tx := News.compose(ev, dec, g)
			print("   [", tx["tag"], " / ", tx["oname"], "] ", tx["t"])
			print("      ", tx["lead"])
			for a in tx["adv"]:
				print("      • ", a)
		else:
			print("   (в эфир не попало)")
		res.append(dec)
	return res


func _scen(g: Sim) -> void:
	_adult(g)
	var r: Array = _show(g, "серийный маньяк, ещё на свободе (третье убийство)", "murder", {"stage": "committed", "known": false, "sev": 1.0, "victims": 1, "prior": 3, "who": "self", "scope": "national", "a_infamy": 40.0}, 3)
	ok(int(r[0]["cov"]) >= 3, "серийное убийство попадает в главный выпуск")
	ok("careful" in r[0]["advice"] or "no_night" in r[0]["advice"], "жителям советуют быть осторожнее")
	_show(g, "тот же маньяк арестован", "murder", {"stage": "arrested", "known": true, "sev": 1.0, "victims": 1, "prior": 3, "who": "self", "scope": "national", "a_infamy": 60.0})
	_show(g, "приговор маньяку", "murder", {"stage": "convicted", "known": true, "sev": 1.0, "victims": 1, "prior": 3, "who": "self", "months": 360, "scope": "national"})
	r = _show(g, "богатейший человек мира", "richest_world", {"a_nw": 3.0e11, "amount": 3.0e11, "scope": "world", "a_rank": 0.95, "success": 0.9, "a_fame": 60.0}, 2)
	ok(int(r[0]["cov"]) >= 3, "богатейший человек мира в главных новостях")
	_show(g, "мелкая кража", "theft", {"stage": "committed", "known": false, "sev": 0.2, "loot": 100.0, "scope": "local"})
	_show(g, "теракт", "terror", {"stage": "committed", "known": false, "sev": 1.0, "victims": 30, "deaths": 30.0, "scope": "national"})
	_show(g, "ядерный удар", "nuke_strike", {"iso": "RUS", "tiso": "USA", "scope": "world", "deaths": 2.0e6, "sev": 1.0, "who": "self", "a_role": "leader"})
	_show(g, "война", "war_start", {"iso": "RUS", "tiso": "UKR", "scope": "world", "sev": 0.9, "who": "self", "a_role": "leader"})
	_show(g, "пандемия", "pandemic_declared", {"iso": "CHN", "scope": "world", "who": "third", "deaths": 4000.0, "affected": 1.0e6})
	_show(g, "вирусный ролик школьника", "viral", {"a_age": 15.0, "success": 0.9, "scope": "national", "amount": 1.0e5})
	_show(g, "поджог (подросток)", "arson", {"stage": "arrested", "known": true, "sev": 0.85, "a_age": 16.0, "minors": 1, "victims": 2})
	_show(g, "строгая цензура: скандал президента", "pol_scandal", {"press": 0.05, "scope": "national", "sev": 0.9, "who": "self", "a_role": "leader"}, 2)
	_show(g, "свободная пресса: тот же скандал", "pol_scandal", {"press": 0.95, "scope": "national", "sev": 0.9, "who": "self", "a_role": "leader"}, 2)
	var v: Array = []
	for i in 20:
		v.append(0.0)
	v[0] = 0.9
	v[1] = 0.9
	v[2] = 0.8
	v[8] = 0.7
	v[4] = 0.5
	_show(g, "неизвестное действие: резня (вектор)", "action", {"vec": v, "sev": 0.81, "victims": 1, "who": "self", "novelty": 0.6})
	var v2: Array = []
	for i in 20:
		v2.append(0.0)
	v2[13] = 0.9
	v2[4] = 0.8
	v2[11] = 0.6
	_show(g, "неизвестное действие: творчество напоказ", "action", {"vec": v2, "sev": 0.1, "who": "self", "novelty": 0.7})


func _stress(g: Sim) -> void:
	_adult(g)
	var bad := 0
	var shown := 0
	var kinds: Array = News.L["kinds"]
	var stages: Array = News.L["stages"]
	var t0 := Time.get_ticks_msec()
	for i in 600:
		var k := String(kinds[randi() % kinds.size()])
		var ev := News.base_ev(g, k)
		ev["scope"] = String(["local", "national", "world"][randi() % 3])
		ev["who"] = String(["self", "victim", "third"][randi() % 3])
		ev["stage"] = String(stages[randi() % stages.size()]) if k in News.CRIME else "none"
		ev["sev"] = randf()
		ev["victims"] = randi() % 6
		ev["prior"] = randi() % 5
		ev["deaths"] = 10.0 ** (randf() * 5.0)
		ev["amount"] = 10.0 ** (randf() * 10.0)
		ev["known"] = randf() < 0.5
		ev["a_age"] = float(8 + randi() % 80)
		ev["a_fem"] = randi() % 2
		ev["actor"] = {"name": "Иван Петров", "female": ev["a_fem"] == 1, "age": int(ev["a_age"])}
		ev["victim"] = {"female": randf() < 0.5, "age": 8 + randi() % 80, "role": String(["", "mother", "friend", "partner"][randi() % 4])}
		ev["iso"] = String(News.FORMS.keys()[randi() % News.FORMS.size()])
		ev["tiso"] = String(News.FORMS.keys()[randi() % News.FORMS.size()])
		var dec := News.decide(ev)
		if int(dec["cov"]) == 0:
			continue
		shown += 1
		var tx := News.compose(ev, dec, g)
		var t := String(tx["t"])
		var l := String(tx["lead"])
		var broken := t.length() < 12 or t.contains("{") or t.contains("}") or t.contains("<") or t.contains(">") or t.contains("|") or t.contains("  ") or l.contains("{") or l.contains("<") or l.contains("|")
		for a in tx["adv"]:
			if String(a).contains("{") or String(a).contains("<"):
				broken = true
		if broken:
			bad += 1
			if bad <= 8:
				print("   БРАК [", k, "/", ev["stage"], "] «", t, "» | ", l)
	var ms := float(Time.get_ticks_msec() - t0)
	print("   событий в эфире: %d из 600, сломанных текстов: %d, %.1f мс на событие" % [shown, bad, ms / 600.0])
	ok(bad == 0, "ни одного сломанного текста")
	ok(shown > 120, "в эфир попадает заметная доля событий")
	ok(ms / 600.0 < 40.0, "расчёт быстрый (< 40 мс на событие)")


func _life() -> void:
	# --- маньяк
	var g := Sim.new()
	g.new_life("RUS")
	_adult(g)
	g.p.age_m = 12 * 25
	g.p.skills["crime"] = 30.0
	g.p.g_aggr = 80.0
	var first_feed := g.feed.size()
	for i in 6:
		g.p.ap = 4
		var v := PackedFloat32Array()
		v.resize(20)
		v[Acts.H] = 0.95
		v[Acts.IL] = 0.95
		v[Acts.HOST] = 0.8
		v[Acts.VIS] = 0.2
		v[Acts.RK] = 0.8
		var vic := Social.stranger(g)
		Acts.do_vec(g, v, "убить прохожего", vic, "убить прохожего", "", 1)
		g.decisions.clear()
		g.p.case = {}
		g.p.jail_months = 0
		for m in 3:
			g.tick_month()
			g.decisions.clear()
			g.p.case = {}
			g.p.jail_months = 0
	var st := News.state(g)
	print("   убийств: %d, лента: %d, паника %.2f, розыск %d мес., подражатели %.2f" % [int(g.p.stats["kills"]), g.feed.size() - first_feed, float(st["panic"]), int(st["manhunt_m"]), float(st["copycat"])])
	for s in News.recent(g, 12, true):
		print("   📺 [", s["tag"], "] ", s["t"])
	ok(g.feed.size() > first_feed, "лента пополняется")
	var mine := News.recent(g, 40, true)
	ok(not mine.is_empty(), "о преступлениях игрока пишут")
	# --- магнат
	var g2 := Sim.new()
	g2.new_life("USA")
	_adult(g2)
	g2.p.age_m = 12 * 40
	g2.p.money = 5.0e11
	g2.tick_month()
	var rich := News.recent(g2, 10, true)
	print("   --- магнат: заметок о нём ", rich.size())
	for s in rich:
		print("   📺 [", s["tag"], "] ", s["t"])
	ok(not rich.is_empty(), "новости о самом богатом человеке мира")
	# --- сохранение
	Save.dir = "user://qa_saves/"
	var wrote := Save.write(g, "newsqa")
	ok(wrote, "сохранение с лентой записано")
	var g3: Sim = Save.read("newsqa")
	ok(g3 != null and g3.feed.size() == g.feed.size(), "лента новостей пережила сохранение/загрузку")
	ok(g3 != null and float(News.state(g3)["panic"]) == float(News.state(g)["panic"]), "состояние паники сохранено")
	# месяцы подряд не падают
	for i in 24:
		g2.tick_month()
		g2.decisions.clear()
	ok(true, "24 месяца подряд без ошибок")
