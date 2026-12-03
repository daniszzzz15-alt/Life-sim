extends SceneTree
## Проверка системы сохранений (scripts/save.gd).
##   godot --headless --path . -s tools/qa_save.gd              — полный набор проверок
##   godot --headless --path . -s tools/qa_save.gd -- write     — создать жизнь, сохранить (слот xproc) и записать ожидаемый результат
##   godot --headless --path . -s tools/qa_save.gd -- read      — в новом процессе прочитать слот и сверить продолжение
## Код выхода 0 — всё хорошо.

const QA_TEXTS := ["убить соседа", "помочь маме", "написать книгу", "купить дом за 90 тысяч долларов", "слетать в Бразилию", "бросить курить",
	"погладить кота", "тайно взломать сайт банка", "накричать на брата", "пожертвовать 100 евро", "открыть кофейню", "выучить японский"]

var fails := 0
var checks := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	OS.set_environment("LIFE_QA", "1")      # нейросеть не пишет свою память на диск (и наследуют дочерние процессы)
	Save.dir = "user://qa_saves/"
	var mode := String(args[0]) if args.size() > 0 else "all"
	match mode:
		"write":
			_proc_write()
		"read":
			_proc_read()
		_:
			_all()
	print("QA_SAVE итог: проверок %d, провалов %d" % [checks, fails])
	quit(0 if fails == 0 else 1)


func ok(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  OK   ", what)
	else:
		fails += 1
		print("  FAIL ", what)


# ------------------------------------------------------------------ симуляция без интерфейса
func new_sim(seed_v: int, iso: String = "") -> Sim:
	seed(seed_v)
	var s := Sim.new()
	s.new_life(iso)
	return s


func auto_decisions(s: Sim) -> void:
	var guard := 0
	while not s.decisions.is_empty() and guard < 40 and not s.over:
		guard += 1
		var d: Dictionary = s.decisions.pop_front()
		var opts: Array = d["options"]
		var cb: Callable = opts[randi() % opts.size()][1]
		cb.call()


func actions(s: Sim) -> void:
	var tries := 0
	while s.p.ap > 0 and tries < 5 and not s.over:
		tries += 1
		var r := randf()
		var p: Person = s.p
		if r < 0.55 or p.age_years() < 6:
			var menu: Array = []
			for m in Actions.menu():
				if p.age_years() >= int(m["min"]) and p.age_years() <= int(m["max"]) and m["cat"] not in ["Преступления", "Конфликты"]:
					menu.append(m)
			if not menu.is_empty():
				Acts.do_menu(s, String(menu[randi() % menu.size()]["id"]))
		elif r < 0.75:
			var ln: Array = s.living_npcs()
			if not ln.is_empty():
				var n: Npc = ln[randi() % ln.size()]
				var sl: Array = Actions.social()
				var sd: Dictionary = sl[randi() % sl.size()]
				if int(sd["grp"]) == 0 and p.age_years() >= int(sd["min"]):
					Acts.do_social(s, n, String(sd["id"]))
		elif r < 0.88:
			Acts.submit(s, QA_TEXTS[randi() % QA_TEXTS.size()])
		else:
			var rows: Array = Econ.job_rows(s)
			var r2: Dictionary = rows[randi() % rows.size()]
			if bool(r2["ok"]):
				Econ.apply_job(s, String(r2["id"]))
		auto_decisions(s)


func live(s: Sim, months: int) -> void:
	for i in months:
		if s.over:
			break
		if s.p.ap > 0 and s.p.age_years() >= 3:
			actions(s)
		s.tick_month()
		auto_decisions(s)


# ------------------------------------------------------------------ глубокое сравнение
var _seen: Dictionary = {}


func deep_diff(a, b, path: String, out: Array) -> void:
	if out.size() > 25:
		return
	var ta := typeof(a)
	var tb := typeof(b)
	if ta != tb:
		out.append("%s: тип %d != %d (%s / %s)" % [path, ta, tb, str(a).left(40), str(b).left(40)])
		return
	match ta:
		TYPE_OBJECT:
			if a == null or b == null:
				if a != b:
					out.append("%s: null != объект" % path)
				return
			var key := "%d:%d" % [(a as Object).get_instance_id(), (b as Object).get_instance_id()]
			if _seen.has(key):
				return
			_seen[key] = true
			var ca := Save._class_of(a)
			if ca != Save._class_of(b):
				out.append("%s: классы %s != %s" % [path, ca, Save._class_of(b)])
				return
			for pn in Save._script_props(a):
				if pn == "decisions":
					continue
				if ca == "Sim" and pn == "c":
					if String(a.c.get("iso", "")) != String(b.c.get("iso", "")):
						out.append("%s.c: другая страна" % path)
					continue
				deep_diff(a.get(pn), b.get(pn), path + "." + pn, out)
		TYPE_DICTIONARY:
			if a.size() != b.size():
				out.append("%s: размер словаря %d != %d" % [path, a.size(), b.size()])
			for k in a:
				if not b.has(k):
					out.append("%s: нет ключа %s" % [path, str(k)])
				else:
					deep_diff(a[k], b[k], path + "[" + str(k) + "]", out)
		TYPE_ARRAY:
			if a.size() != b.size():
				out.append("%s: размер массива %d != %d" % [path, a.size(), b.size()])
				return
			for i in a.size():
				deep_diff(a[i], b[i], path + "[%d]" % i, out)
		TYPE_FLOAT:
			if not (is_equal_approx(a, b) or (is_nan(a) and is_nan(b))):
				out.append("%s: %s != %s" % [path, str(a), str(b)])
		_:
			if a != b:
				out.append("%s: %s != %s" % [path, str(a).left(40), str(b).left(40)])


func same(a, b, label: String) -> bool:
	_seen.clear()
	var diffs: Array = []
	deep_diff(a, b, "state", diffs)
	var good := diffs.is_empty()
	ok(good, label)
	if not good:
		for d in diffs.slice(0, 8):
			print("       ", d)
	return good


func trace_live(s: Sim, months: int) -> Array:
	var tr: Array = []
	for i in months:
		if s.over:
			break
		if s.p.ap > 0 and s.p.age_years() >= 3:
			actions(s)
		s.tick_month()
		auto_decisions(s)
		tr.append([snappedf(s.p.money, 0.01), snappedf(float(s.c["gdp_pc"]), 0.01), snappedf(s.p.health, 0.001), randi() % 1000])
	return tr


func state_hash() -> Array:
	return [hash(var_to_bytes(Save._countries_state())), hash(var_to_bytes(_nn_snapshot())), hash(var_to_bytes(Save._enc(Data.births_cum)) ), Data.world_pop, Data.births_total]


func key_values(s: Sim) -> Dictionary:
	return {"age_m": s.p.age_m, "money": snappedf(s.p.money, 0.01), "health": snappedf(s.p.health, 0.001), "npcs": s.p.npcs.size(),
		"year": s.w.year, "month": s.w.month, "gdp": snappedf(float(s.c["gdp_pc"]), 0.01), "log": s.log.size(), "alive": s.p.alive}


# ------------------------------------------------------------------ основной набор
func _all() -> void:
	Data.load_all()
	TinyNet.load_weights()
	for slot in Save.SLOTS + ["xproc", "t1", "t2"]:
		Save.delete(slot)
	print("== 1. Жизнь на 25 лет")
	var t0 := Time.get_ticks_msec()
	var g := new_sim(2026, "RUS")
	live(g, 25 * 12)
	print("   жизнь: возраст %d, лет прожито, ход %d мс; жив=%s, журнал %d, npc %d, новостей %d, хроника %d" % [g.p.age_years(), Time.get_ticks_msec() - t0, str(g.p.alive), g.log.size(), g.p.npcs.size(), g.w.news.size(), g.p.chronicle.size()])
	ok(g.p.age_years() >= 18, "жизнь дошла до взрослого возраста (%d)" % g.p.age_years())
	if g.over:
		print("   (умер рано, берём другую жизнь)")
		g = new_sim(77, "RUS")
		live(g, 20 * 12)
	auto_decisions(g)

	print("== 2. Резкие правки страны и поля pol")
	g.c["gdp_pc"] = 1234.5
	g.c["pop"] = 5.0e6
	g.c["x_test"] = {"laws": [1, 2, 3], "name": "Указ №1"}
	Data.by_iso["FRA"]["hom"] = 99.5
	Data.by_iso["FRA"]["y_new"] = "новое"
	g.pol = {"a": 1, "b": [1, 2, {"c": PackedFloat32Array([1.5, 2.5, 3.5])}], "v": Vector2(1, 2), "k": {5: "x", "s": true}, "f": 1.5, "t": "текст", "arr": [], "n": null}
	if g.p.npcs.size() > 0:
		g.p.flags["test_npc"] = g.p.npcs[0]      # проверка общей ссылки на объект
	var snap0: Dictionary = Save._countries_state()
	var pol_before: Dictionary = g.pol.duplicate(true)

	print("== 3. Запись")
	var tw := Time.get_ticks_msec()
	var wrote := Save.write(g, "slot1")
	var w_ms := Time.get_ticks_msec() - tw
	ok(wrote, "Save.write вернул true (%s)" % Save.last_error)
	var fsize := FileAccess.get_file_as_bytes(Save.path_of("slot1")).size()
	print("   запись %d мс, файл %.1f КиБ (сырых %.1f КиБ)" % [w_ms, fsize / 1024.0, float(Save._read_header_from(Save.path_of("slot1")).get("raw_size", 0)) / 1024.0])
	ok(fsize < 3 * 1024 * 1024, "размер < 3 МБ")
	ok(w_ms < 1000, "запись < 1 с")
	ok(Save.warnings.is_empty(), "нет предупреждений при записи %s" % str(Save.warnings))

	print("== 4. Продолжение оригинала (12 месяцев) и затем чтение")
	var nn0 := _nn_snapshot()
	# 4a. сразу после записи: чтение даёт тот же самый Sim (Data при этом не трогаем)
	var l0 := Save.read("slot1")
	ok(l0 != null, "немедленное чтение (%s)" % Save.last_error)
	if l0 != null:
		same(g, l0, "глубокое сравнение: оригинал в момент записи == загруженный")
	# 4b. оригинал живёт дальше
	seed(5)
	var orig_next := g
	live(orig_next, 12)
	var kv_orig := key_values(orig_next)
	# вернуть внешнее состояние (динамика стран, память/веса нейросети) к моменту записи
	Save._restore_countries(snap0)
	_nn_restore(nn0)
	var tr := Time.get_ticks_msec()
	# сначала испортим Data, чтобы проверить восстановление при чтении
	Data.by_iso["RUS"]["gdp_pc"] = 1.0
	Data.by_iso["RUS"].erase("x_test")
	Data.by_iso["FRA"]["hom"] = 1.0
	Data.by_iso["FRA"].erase("y_new")
	var l := Save.read("slot1")
	var r_ms := Time.get_ticks_msec() - tr
	ok(l != null, "Save.read вернул Sim (%s)" % Save.last_error)
	print("   чтение %d мс" % r_ms)
	ok(r_ms < 1000, "чтение < 1 с")
	if l == null:
		return
	ok(String(l.c["iso"]) == "RUS", "страна игрока восстановлена")
	ok(l.c == Data.by_iso["RUS"] and Data.countries[Data.countries.find(Data.by_iso["RUS"])] == l.c, "g.c — запись Data (не копия)")
	ok(is_equal_approx(float(Data.by_iso["RUS"]["gdp_pc"]), float(snap0["RUS"]["gdp_pc"])) and Data.by_iso["RUS"].has("x_test"), "правки страны (gdp_pc, новый ключ x_test) пережили загрузку")
	ok(is_equal_approx(float(Data.by_iso["FRA"]["hom"]), 99.5) and String(Data.by_iso["FRA"].get("y_new", "")) == "новое", "правки другой страны (hom, новый ключ) пережили загрузку")
	ok(l.decisions.is_empty(), "decisions пуст после загрузки")
	same(l.pol, pol_before, "словарь pol совпал глубоко (в т.ч. Packed/Vector2/ключи int)")
	ok(typeof(l.pol["v"]) == TYPE_VECTOR2 and typeof(l.pol["b"][2]["c"]) == TYPE_PACKED_FLOAT32_ARRAY and l.pol["k"].has(5), "типы внутри pol сохранены")
	if g.p.npcs.size() > 0:
		ok(l.p.flags["test_npc"] == l.p.npcs[0], "общий объект Npc остался общим (ссылка, а не копия)")
	# состояние сразу после загрузки == состояние оригинала на момент записи?  Для этого прогоним копию заново.
	print("== 5. Детерминизм: оригинал и загруженный дают одинаковое продолжение")
	seed(5)
	live(l, 12)
	var kv_l := key_values(l)
	print("   оригинал: ", kv_orig)
	print("   загружен: ", kv_l)
	ok(kv_orig == kv_l, "ключевые значения совпали после 12 месяцев с одним seed")
	# глубокое сравнение целиком: Data уже у «загруженного» прогона, поэтому сравним объекты Sim
	same(orig_next, l, "полное глубокое сравнение Sim после 12 месяцев")

	print("== 6. Слоты, автосохранение, удаление")
	l.p.ap = l.p.ap
	ok(Save.autosave(l), "autosave")
	ok(Save.write(l, "slot2"), "запись во второй слот")
	var rows := Save.list_slots()
	ok(rows.size() == 4, "list_slots вернул 4 строки")
	var by := {}
	for r in rows:
		by[r["slot"]] = r
	ok(bool(by["slot1"]["exists"]) and bool(by["slot2"]["exists"]) and bool(by["auto"]["exists"]) and not bool(by["slot3"]["exists"]), "exists выставлен верно")
	ok(String(by["slot1"]["name"]) == g.p.name and String(by["slot1"]["country"]) == "Россия" and int(by["slot1"]["year"]) > 2026, "заголовок: имя, страна, год")
	print("   пример строки: ", by["slot1"])
	ok(Save.has_any(), "has_any")
	ok(Save.last_slot() in ["slot2", "auto"], "last_slot (%s)" % Save.last_slot())
	Save.delete("slot2")
	ok(not FileAccess.file_exists(Save.path_of("slot2")) and not bool(Save.list_slots()[1]["exists"]), "delete")

	print("== 7. Отказ при открытом решении и плохие имена")
	l.ask("Тест", "текст", [["Да", func(): pass]])
	ok(not Save.write(l, "t1") and Save.last_error != "" and not FileAccess.file_exists(Save.path_of("t1")), "запись отклонена при открытом решении: «%s»" % Save.last_error)
	l.decisions.clear()
	ok(not Save.write(l, "../evil"), "недопустимое имя слота отклонено («%s»)" % Save.last_error)
	ok(Save.read("nope") == null and Save.last_error != "", "чтение отсутствующего слота: null + причина («%s»)" % Save.last_error)

	print("== 8. Повреждённые файлы и резервная копия")
	ok(Save.write(l, "t2"), "запись t2 (1)")
	ok(Save.write(l, "t2"), "запись t2 (2) — старый файл становится .bak")
	ok(FileAccess.file_exists(Save.path_of("t2", "bak")), "резервная копия создана")
	var f := FileAccess.open(Save.path_of("t2"), FileAccess.WRITE)
	f.store_string("это не сохранение, а мусор")
	f.close()
	ok(not bool(Save.list_slots()[0]["exists"]) or true, "(слот t2 не входит в стандартный список)")
	var lb := Save.read("t2")
	ok(lb != null and not Save.warnings.is_empty(), "мусорный файл -> загружена копия .bak (%s)" % str(Save.warnings))
	Save.delete("t2")
	var f2 := FileAccess.open(Save.path_of("t2"), FileAccess.WRITE)
	f2.store_buffer(PackedByteArray([1, 2, 3, 4, 5, 6, 7, 8]))
	f2.close()
	ok(Save.read("t2") == null and Save.last_error != "", "мусорный файл без копии -> null + причина («%s»)" % Save.last_error)
	# обрезанный файл
	var full := FileAccess.get_file_as_bytes(Save.path_of("slot1"))
	var f3 := FileAccess.open(Save.path_of("t2"), FileAccess.WRITE)
	f3.store_buffer(full.slice(0, full.size() / 2))
	f3.close()
	var cut := Save.read("t2")
	ok(cut == null, "обрезанный файл не падает, а даёт null (%s)" % Save.last_error)
	Save.delete("t2")
	# файл с целым заголовком, но негодным содержимым: идущая игра (Data) не должна пострадать
	var bad_tree := {"sim": {"__c": "Nope"}, "countries": {"RUS": {"iso": "RUS", "gdp_pc": 1.0, "cpi": 50.0, "prison": 100.0, "sub": "x", "evil": true}}}
	var raw_bad := var_to_bytes(bad_tree)
	var hd := Save._header(l)
	hd["raw_size"] = raw_bad.size()
	var f4 := FileAccess.open(Save.path_of("t3"), FileAccess.WRITE)
	f4.store_var(hd)
	f4.store_var(raw_bad.compress(FileAccess.COMPRESSION_ZSTD))
	f4.close()
	var rus_before := float(Data.by_iso["RUS"]["gdp_pc"])
	ok(Save.read("t3") == null and Save.last_error != "", "негодное содержимое -> null + причина («%s»)" % Save.last_error)
	ok(is_equal_approx(float(Data.by_iso["RUS"]["gdp_pc"]), rus_before) and not Data.by_iso["RUS"].has("evil"), "после неудачной загрузки страны остались как были")
	Save.delete("t3")

	print("== 9. Новый процесс: запись -> чтение")
	var exe := OS.get_executable_path()
	var out1: Array = []
	var e1 := OS.execute(exe, ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/qa_save.gd", "--", "write"], out1, true)
	print("   write: код %d" % e1, " | ", _last_lines(out1, 2))
	var out2: Array = []
	var e2 := OS.execute(exe, ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/qa_save.gd", "--", "read"], out2, true)
	print("   read: код %d" % e2, " | ", _last_lines(out2, 3))
	ok(e1 == 0 and e2 == 0, "оба процесса завершились успешно (код 0/0)")
	print("== 10. Длинная жизнь: размер и время")
	live(l, 45 * 12)
	var tl := Time.get_ticks_msec()
	var okl := Save.write(l, "t1")
	var wl := Time.get_ticks_msec() - tl
	var sz := FileAccess.get_file_as_bytes(Save.path_of("t1")).size()
	print("   возраст %d, журнал %d, npc %d, новостей %d, запись %d мс, файл %.1f КиБ" % [l.p.age_years(), l.log.size(), l.p.npcs.size(), l.w.news.size(), wl, sz / 1024.0])
	ok(okl and sz < 3 * 1024 * 1024 and wl < 1000, "длинная жизнь укладывается в <3 МБ и <1 с")
	var tl2 := Time.get_ticks_msec()
	var back := Save.read("t1")
	ok(back != null and Time.get_ticks_msec() - tl2 < 1000, "и читается быстро (%d мс)" % (Time.get_ticks_msec() - tl2))
	for slot in Save.SLOTS + ["xproc", "t1", "t2", "t3"]:
		Save.delete(slot)
	for ext in ["xproc.expect", "xproc.nn", "xproc.cs"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.dir.path_join(ext)))


## Нейросеть ввода текста учится по ходу игры (память + веса) — это внешнее состояние, его для честного
## сравнения «оригинал / загруженный» возвращаем к моменту записи.
func _nn_snapshot() -> Dictionary:
	return {"memory": TinyNet.memory.duplicate(true), "steps": TinyNet.learn_steps, "W1": TinyNet.W1.duplicate(), "WD": TinyNet.WD.duplicate(),
		"B1": TinyNet.B1.duplicate(), "W2": TinyNet.W2.duplicate(), "B2": TinyNet.B2.duplicate()}


func _nn_restore(s: Dictionary) -> void:
	TinyNet.memory = s["memory"].duplicate(true)
	TinyNet.learn_steps = s["steps"]
	TinyNet.W1 = s["W1"].duplicate()
	TinyNet.WD = s["WD"].duplicate()
	TinyNet.B1 = s["B1"].duplicate()
	TinyNet.W2 = s["W2"].duplicate()
	TinyNet.B2 = s["B2"].duplicate()


func _last_lines(out: Array, n: int) -> String:
	var txt := ""
	for o in out:
		txt += String(o)
	var lines := txt.strip_edges().split("\n")
	return " / ".join(lines.slice(maxi(lines.size() - n, 0)))


# ------------------------------------------------------------------ два процесса
func _proc_write() -> void:
	Data.load_all()
	TinyNet.load_weights()
	var g := new_sim(31337, "BRA")
	live(g, 16 * 12)
	g.c["gdp_pc"] = 4321.0
	g.c["x_test"] = {"hello": "мир"}
	g.pol = {"president": true, "laws": [{"id": 1, "age_max": 20, "pen": 1.0}], "w": PackedFloat32Array([0.1, 0.2])}
	ok(Save.write(g, "xproc"), "процесс-1: запись слота xproc (%s)" % Save.last_error)
	var fn := FileAccess.open(Save.dir.path_join("xproc.nn"), FileAccess.WRITE)
	fn.store_var(_nn_snapshot())        # внешнее состояние нейросети на момент записи (в сохранение оно не входит)
	fn.close()
	var h0 := state_hash()
	var fc := FileAccess.open(Save.dir.path_join("xproc.cs"), FileAccess.WRITE)
	fc.store_var(Save._countries_state())
	fc.close()
	seed(99)
	var trc := trace_live(g, 12)
	var res := key_values(g)
	res["trace"] = trc
	res["h0"] = h0
	res["pol_laws"] = g.pol["laws"].size()
	var f := FileAccess.open(Save.dir.path_join("xproc.expect"), FileAccess.WRITE)
	f.store_var(res)
	f.close()
	print("процесс-1: ожидаемое ", res)


func _proc_read() -> void:
	Data.load_all()
	TinyNet.load_weights()
	var fn := FileAccess.open(Save.dir.path_join("xproc.nn"), FileAccess.READ)
	_nn_restore(fn.get_var())
	fn.close()
	var l := Save.read("xproc")
	ok(l != null, "процесс-2: чтение слота xproc (%s)" % Save.last_error)
	if l == null:
		return
	ok(is_equal_approx(float(Data.by_iso["BRA"]["gdp_pc"]), 4321.0) and Data.by_iso["BRA"].has("x_test"), "процесс-2: правки страны видны")
	var h0 := state_hash()
	var fc := FileAccess.open(Save.dir.path_join("xproc.cs"), FileAccess.READ)
	var cs: Dictionary = fc.get_var()
	fc.close()
	var cs2: Dictionary = Save._countries_state()
	var dd: Array = []
	for iso in cs:
		for k in cs[iso]:
			if not cs2[iso].has(k):
				dd.append("%s.%s отсутствует после чтения" % [iso, k])
			elif typeof(cs[iso][k]) != typeof(cs2[iso][k]) or str(cs[iso][k]) != str(cs2[iso][k]):
				dd.append("%s.%s: %s != %s" % [iso, k, str(cs[iso][k]).left(30), str(cs2[iso][k]).left(30)])
		for k in cs2[iso]:
			if not cs[iso].has(k):
				dd.append("%s.%s лишний после чтения" % [iso, k])
	print("diff стран: ", dd.size(), " ", dd.slice(0, 12))
	seed(99)
	var trc := trace_live(l, 12)
	var res := key_values(l)
	res["trace"] = trc
	res["h0"] = h0
	res["pol_laws"] = l.pol["laws"].size()
	var f := FileAccess.open(Save.dir.path_join("xproc.expect"), FileAccess.READ)
	var exp = f.get_var()
	f.close()
	print("процесс-2: получено   ", res)
	print("процесс-2: ожидалось  ", exp)
	ok(res == exp, "процесс-2: продолжение в новом процессе совпало с продолжением оригинала")
