class_name Save
extends RefCounted
## Сохранение и загрузка всей игры (Sim + Person + Npc + World + динамика стран из Data).
##
## Формат файла user://life_save_<слот>.dat:  var #1 — заголовок (словарь, читается без распаковки тела),
## var #2 — тело: PackedByteArray = zstd(var_to_bytes(дерево)).  Объекты игры (Person, Npc, World, Sim) пишутся
## РЕФЛЕКСИЕЙ по всем script-переменным, поэтому новые поля, добавленные позже в эти классы, сохраняются сами.
## Состояние можно хранить только простых типов (числа, строки, Array, Dictionary, Packed*, Vector2…) и
## объектов этих четырёх классов. Callable/Signal/прочие объекты пропускаются (см. Save.warnings).

const VERSION := 1
const SLOTS := ["slot1", "slot2", "slot3", "auto"]
const MAGIC := "LIFESIM"

## папка сохранений (для тестов можно подменить, например "user://qa_saves/")
static var dir := "user://"
static var last_error := ""
static var warnings: Array = []

# контекст кодирования/декодирования
static var _ids: Dictionary = {}      # instance_id -> номер объекта в файле
static var _objs: Dictionary = {}     # номер объекта -> созданный объект (при чтении)
static var _next := 0


# ------------------------------------------------------------------ публичный API
static func path_of(slot: String, ext: String = "dat") -> String:
	return dir.path_join("life_save_%s.%s" % [slot, ext])


static func valid_slot(slot: String) -> bool:
	if slot == "":
		return false
	for ch in slot:
		if not ((ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_"):
			return false
	return true


static func write(g: Sim, slot: String) -> bool:
	last_error = ""
	warnings.clear()
	if g == null or g.p == null or g.w == null:
		last_error = "Нет игры для сохранения."
		return false
	if not valid_slot(slot):
		last_error = "Недопустимое имя слота: «%s»." % slot
		return false
	if not g.decisions.is_empty():
		last_error = "Сначала примите открытое решение — его нельзя сохранить."
		return false
	_ensure_dir()
	var tree := {"sim": _enc(g, true), "countries": _countries_state()}
	var raw: PackedByteArray = var_to_bytes(tree)
	var body: PackedByteArray = raw.compress(FileAccess.COMPRESSION_ZSTD)
	var head := _header(g)
	head["raw_size"] = raw.size()
	var final_path := path_of(slot)
	var tmp_path := path_of(slot, "tmp")
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		last_error = "Не удалось создать файл (%s)." % error_string(FileAccess.get_open_error())
		return false
	f.store_var(head)
	f.store_var(body)
	var ferr := f.get_error()
	f.close()
	if ferr != OK:
		last_error = "Ошибка записи: %s." % error_string(ferr)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		return false
	# проверка: заголовок читается из свежего файла
	if _read_header_from(tmp_path).is_empty():
		last_error = "Записанный файл не прошёл проверку."
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))
		return false
	var gf := ProjectSettings.globalize_path(final_path)
	var gb := ProjectSettings.globalize_path(path_of(slot, "bak"))
	var gt := ProjectSettings.globalize_path(tmp_path)
	var had_old := FileAccess.file_exists(final_path)
	if had_old:
		DirAccess.rename_absolute(gf, gb)      # старое сохранение остаётся копией, пока новое не встало на место
	var rerr := DirAccess.rename_absolute(gt, gf)
	if rerr != OK:
		if had_old:
			DirAccess.rename_absolute(gb, gf)
		last_error = "Не удалось заменить файл: %s." % error_string(rerr)
		return false
	return true


static func autosave(g: Sim) -> bool:
	return write(g, "auto")


static func read(slot: String) -> Sim:
	last_error = ""
	warnings.clear()
	if not valid_slot(slot):
		last_error = "Недопустимое имя слота: «%s»." % slot
		return null
	var s: Sim = _read_file(path_of(slot))
	if s == null and FileAccess.file_exists(path_of(slot, "bak")):
		var err1 := last_error
		s = _read_file(path_of(slot, "bak"))
		if s != null:
			warnings.append("Основной файл повреждён (%s) — загружена резервная копия." % err1)
	return s


static func list_slots() -> Array:
	var out: Array = []
	for slot in SLOTS:
		var h: Dictionary = _read_header_from(path_of(slot))
		var row := {"slot": slot, "exists": not h.is_empty(), "name": "", "age_years": 0, "country": "", "year": 0, "office": 0,
			"money": 0.0, "alive": true, "saved_at": 0, "saved_at_text": "", "job": ""}
		if not h.is_empty():
			for k in ["name", "age_years", "country", "year", "office", "money", "alive", "saved_at", "job"]:
				row[k] = h.get(k, row[k])
			row["saved_at_text"] = _time_text(int(h.get("saved_at", 0)))
		out.append(row)
	return out


static func delete(slot: String) -> void:
	if not valid_slot(slot):
		return
	for ext in ["dat", "bak", "tmp"]:
		var pth := path_of(slot, ext)
		if FileAccess.file_exists(pth):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(pth))


static func has_any() -> bool:
	for slot in SLOTS:
		if not _read_header_from(path_of(slot)).is_empty():
			return true
	return false


static func last_slot() -> String:
	var best := ""
	var best_t := -1
	for r in list_slots():
		if bool(r["exists"]) and int(r["saved_at"]) >= best_t:
			best_t = int(r["saved_at"])
			best = String(r["slot"])
	return best


# ------------------------------------------------------------------ чтение файла
static func _read_file(path: String) -> Sim:
	if not FileAccess.file_exists(path):
		last_error = "Файл сохранения не найден."
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		last_error = "Не удалось открыть файл."
		return null
	var head = _next_var(f)
	if typeof(head) != TYPE_DICTIONARY or String(head.get("magic", "")) != MAGIC:
		last_error = "Это не файл сохранения (или он повреждён)."
		return null
	if int(head.get("version", 0)) > VERSION:
		last_error = "Сохранение сделано более новой версией игры."
		return null
	var body = _next_var(f)
	f.close()
	if typeof(body) != TYPE_PACKED_BYTE_ARRAY:
		last_error = "Тело сохранения повреждено."
		return null
	var raw: PackedByteArray = (body as PackedByteArray).decompress(int(head.get("raw_size", 0)), FileAccess.COMPRESSION_ZSTD)
	if raw.is_empty():
		last_error = "Не удалось распаковать сохранение."
		return null
	var tree = bytes_to_var(raw)
	if typeof(tree) != TYPE_DICTIONARY or not tree.has("sim"):
		last_error = "Содержимое сохранения повреждено."
		return null
	Data.load_all()
	TinyNet.load_weights()
	var before := _countries_state()          # при неудаче вернём страны как были: идущая игра не должна пострадать
	_restore_countries(tree.get("countries", {}))
	_objs.clear()
	var sim = _dec(tree["sim"])
	_objs.clear()
	if not (sim is Sim) or sim.p == null or sim.w == null:
		last_error = "В сохранении нет игры."
		_restore_countries(before)
		return null
	var s: Sim = sim
	s.decisions = []
	# страна игрока — та самая запись Data (а не копия)
	var iso := String(s.p.iso)
	if Data.by_iso.has(iso):
		s.c = Data.by_iso[iso]
	else:
		last_error = "В сохранении неизвестная страна «%s»." % iso
		_restore_countries(before)
		return null
	return s


static func _read_header_from(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var head = _next_var(f)
	f.close()
	if typeof(head) != TYPE_DICTIONARY or String(head.get("magic", "")) != MAGIC:
		return {}
	return head


## Следующая переменная файла (store_var) без ошибок движка на мусоре/обрезанном файле: сначала проверяем длину.
static func _next_var(f: FileAccess) -> Variant:
	var pos := f.get_position()
	if f.get_length() - pos < 5:
		return null
	var n := f.get_32()
	if n <= 0 or n > f.get_length() - f.get_position():
		return null
	f.seek(pos)
	return f.get_var(false)


static func _header(g: Sim) -> Dictionary:
	var iso := String(g.p.iso)
	var cn := String(Data.by_iso[iso]["ru"]) if Data.by_iso.has(iso) else iso
	return {"magic": MAGIC, "version": VERSION, "saved_at": int(Time.get_unix_time_from_system()), "name": g.p.name,
		"age_years": g.p.age_years(), "iso": iso, "country": cn, "year": g.w.year, "month": g.w.month, "office": g.p.office,
		"money": g.p.money, "alive": g.p.alive and not g.over, "job": String(g.p.job.get("n", "")), "months": g.months}


static func _time_text(unix: int) -> String:
	if unix <= 0:
		return ""
	var bias_min := int(Time.get_time_zone_from_system().get("bias", 0))
	var d := Time.get_datetime_dict_from_unix_time(unix + bias_min * 60)
	return "%02d.%02d.%04d %02d:%02d" % [d["day"], d["month"], d["year"], d["hour"], d["minute"]]


static func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))


# ------------------------------------------------------------------ динамика стран (Data.countries меняются в игре)
static func _countries_state() -> Dictionary:
	var out := {}
	for d in Data.countries:
		out[String(d["iso"])] = (d as Dictionary).duplicate(true)
	return out


static func _restore_countries(saved) -> void:
	if typeof(saved) != TYPE_DICTIONARY:
		return
	for iso in saved:
		if not Data.by_iso.has(iso):
			continue
		var d: Dictionary = Data.by_iso[iso]       # тот же объект, на который ссылаются Data.countries и by_iso
		var s: Dictionary = saved[iso]
		d.clear()
		for k in s:
			var v = s[k]
			d[k] = v.duplicate(true) if (v is Array or v is Dictionary) else v
		# Сохранённые значения (в том числе производные) возвращаем как есть — иначе правка gdp_pc без Data.derive
		# после загрузки «починилась» бы сама и игра пошла иначе. Data.derive лишь добирает недостающие производные ключи.
		if s.has("gdp_pc") and s.has("cpi") and s.has("prison") and s.has("sub") and s.has("iso"):
			var tmp: Dictionary = s.duplicate(true)
			Data.derive(tmp)
			for k in tmp:
				if not d.has(k):
					d[k] = tmp[k]


# ------------------------------------------------------------------ кодирование рефлексией
static func _script_props(o: Object) -> Array:
	var out: Array = []
	for pr in o.get_property_list():
		if (int(pr["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE) != 0:
			out.append(String(pr["name"]))
	return out


static func _class_of(o: Object) -> String:
	if o is Sim:
		return "Sim"
	if o is Person:
		return "Person"
	if o is Npc:
		return "Npc"
	if o is World:
		return "World"
	return ""


static func _make(cn: String) -> Object:
	match cn:
		"Sim":
			return Sim.new()
		"Person":
			return Person.new()
		"Npc":
			return Npc.new()
		"World":
			return World.new()
	return null


static func _enc(v, top: bool = false):
	if top:
		_ids.clear()
		_next = 0
	match typeof(v):
		TYPE_OBJECT:
			if v == null:
				return null
			var cn := _class_of(v)
			if cn == "":
				warnings.append("Пропущен объект %s" % str(v))
				return null
			var key: int = (v as Object).get_instance_id()
			if _ids.has(key):
				return {"__ref": _ids[key]}
			var oid := _next
			_next += 1
			_ids[key] = oid
			var out := {"__c": cn, "__id": oid}
			for pn in _script_props(v):
				var val = v.get(pn)
				if cn == "Sim" and pn == "c":
					out["c"] = {"__country": String((val as Dictionary).get("iso", ""))}
				elif cn == "Sim" and pn == "decisions":
					out[pn] = []
				else:
					out[pn] = _enc(val)
			return out
		TYPE_DICTIONARY:
			var d := {}
			for k in v:
				d[k] = _enc(v[k])
			return d
		TYPE_ARRAY:
			var a: Array = []
			a.resize(v.size())
			for i in v.size():
				a[i] = _enc(v[i])
			return a
		TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			warnings.append("Пропущено значение типа %d" % typeof(v))
			return null
	return v


static func _dec(v):
	match typeof(v):
		TYPE_DICTIONARY:
			if v.has("__ref"):
				return _objs.get(int(v["__ref"]), null)
			if v.has("__c"):
				var o: Object = _make(String(v["__c"]))
				if o == null:
					return null
				_objs[int(v["__id"])] = o
				var have: Array = _script_props(o)
				for pn in v:
					if pn == "__c" or pn == "__id":
						continue
					if not have.has(pn):
						warnings.append("Поле «%s» больше не существует в %s" % [pn, v["__c"]])
						continue
					if String(v["__c"]) == "Sim" and pn == "c":
						continue            # перепривяжется к Data.by_iso после загрузки
					_assign(o, String(pn), _dec(v[pn]))
				return o
			var d := {}
			for k in v:
				d[k] = _dec(v[k])
			return d
		TYPE_ARRAY:
			var a: Array = []
			a.resize(v.size())
			for i in v.size():
				a[i] = _dec(v[i])
			return a
	return v


static func _assign(o: Object, pn: String, val) -> void:
	## присваивает с учётом типизированных контейнеров и приведением int<->float
	var cur = o.get(pn)
	if typeof(cur) == TYPE_FLOAT and typeof(val) == TYPE_INT:
		val = float(val)
	elif typeof(cur) == TYPE_INT and typeof(val) == TYPE_FLOAT:
		val = int(val)
	elif typeof(cur) == TYPE_ARRAY and typeof(val) == TYPE_ARRAY:
		(cur as Array).assign(val)
		return
	elif typeof(cur) == TYPE_DICTIONARY and typeof(val) == TYPE_DICTIONARY:
		(cur as Dictionary).clear()
		(cur as Dictionary).merge(val)
		return
	o.set(pn, val)
