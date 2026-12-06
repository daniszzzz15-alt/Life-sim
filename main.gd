extends Control
## Интерфейс «Жизни»: шапка, шкалы слева, журнал в центре, вкладки справа, ввод любого действия снизу.

const BG := Color("0e1420")
const PANEL := Color("151d2e")
const PANEL2 := Color("1b2640")
const ACC := Color("4cc3a0")
const TXT := Color("dfe6f2")
const DIM := Color("8a96ad")
const KIND_COL := {"info": "#c9d3e6", "good": "#6fe0a4", "bad": "#ff7b7b", "crime": "#ffa24d", "money": "#f2d466",
	"world": "#6cc8ff", "nn": "#c39bff", "act": "#9fb8ff", "birthday": "#ffe27a", "news": "#ffd27a"}

var g: Sim
var log_idx := 0
var log_rt: RichTextLabel
var input: LineEdit
var sug_list: ItemList
var sug_sel := -1
var ideas: Control
var ideas_cat: OptionButton
var ideas_q: LineEdit
var ideas_list: ItemList
var ideas_count: Label
var tabs: TabContainer
var tab_box: Dictionary = {}
var bar_nodes: Dictionary = {}
var head_name: Label
var head_info: Label
var head_money: Label
var left_text: RichTextLabel
var overlay: Control
var overlay_panel: VBoxContainer
var intro: Control
var country_pick: OptionButton
var countries_sorted: Array = []
var sel_npc := -1
var emi_pick: OptionButton
var news_mine := false
var people_list: ItemList
var people_act: VBoxContainer
var end_shown := false
var qa_mode := ""
var elect_te: TextEdit
var elect_preview: RichTextLabel
var elect_spend: OptionButton
var elect_warn: Label
var power_log: Array = []
var menu_status: Label
var admin_mode := false          # включается в ☰ Меню; показывает вкладку «Админ»
var admin_msg := ""
var admin_pick: OptionButton
var admin_name: LineEdit
const SETTINGS_PATH := "user://life_settings.cfg"
const CAND_COL := [Color("4cc3a0"), Color("ff8a5c"), Color("6cc8ff"), Color("c39bff"), Color("f2d466")]
const SPEND := [0.0, 0.05, 0.15, 0.30]


func _ready() -> void:
	Data.load_all()
	TinyNet.load_weights()
	_load_settings()
	_build_theme()
	_build_ui()
	_apply_admin_tab()
	_show_intro()
	qa_mode = OS.get_environment("LIFE_QA")
	if qa_mode == "nn":
		_qa_nn()
		get_tree().quit()
		return
	if qa_mode == "stress":
		_qa_stress()
	elif qa_mode != "":
		_qa_run()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE and g != null and not g.over and g.decisions.is_empty() and not Elect.pending(g) and intro == null and not ideas.visible:
		if overlay.visible:
			overlay.visible = false
		else:
			_open_menu()
		return
	if k != null and k.pressed and not k.echo and g != null and not g.over and not overlay.visible and not ideas.visible and (intro == null):
		if k.keycode == KEY_SPACE and not input.has_focus():
			_advance(1)
		elif k.keycode == KEY_ENTER and not input.has_focus():
			input.grab_focus()


func _build_theme() -> void:
	var th := Theme.new()
	th.default_font_size = 15
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL2
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	th.set_stylebox("normal", "Button", sb)
	var sbh: StyleBoxFlat = sb.duplicate()
	sbh.bg_color = Color("2a3b63")
	th.set_stylebox("hover", "Button", sbh)
	var sbp: StyleBoxFlat = sb.duplicate()
	sbp.bg_color = ACC.darkened(0.3)
	th.set_stylebox("pressed", "Button", sbp)
	var sbd: StyleBoxFlat = sb.duplicate()
	sbd.bg_color = Color("141b2c")
	th.set_stylebox("disabled", "Button", sbd)
	th.set_color("font_color", "Button", TXT)
	th.set_color("font_disabled_color", "Button", Color("56627a"))
	th.set_color("font_color", "Label", TXT)
	var sbl := StyleBoxFlat.new()
	sbl.bg_color = Color("0b101b")
	sbl.set_corner_radius_all(6)
	sbl.content_margin_left = 8
	sbl.content_margin_right = 8
	sbl.content_margin_top = 4
	sbl.content_margin_bottom = 4
	th.set_stylebox("normal", "LineEdit", sbl)
	th.set_stylebox("focus", "LineEdit", sbl)
	th.set_color("font_color", "LineEdit", TXT)
	th.set_stylebox("panel", "PanelContainer", _flat(PANEL, 8))
	var tp := _flat(PANEL, 8)
	th.set_stylebox("panel", "TabContainer", tp)
	var tsel := _flat(PANEL2, 6)
	th.set_stylebox("tab_selected", "TabContainer", tsel)
	th.set_stylebox("tab_unselected", "TabContainer", _flat(Color("101827"), 6))
	th.set_stylebox("tab_hovered", "TabContainer", _flat(Color("22304f"), 6))
	th.set_color("font_selected_color", "TabContainer", ACC)
	th.set_color("font_unselected_color", "TabContainer", DIM)
	th.set_color("font_hovered_color", "TabContainer", TXT)
	th.set_font_size("font_size", "TabContainer", 13)
	theme = th


func _flat(c: Color, r: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	return s


func _lab(t: String, size: int = 15, col: Color = TXT) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _btn(t: String, cb: Callable, dis: bool = false) -> Button:
	var b := Button.new()
	b.text = t
	b.disabled = dis
	b.pressed.connect(cb)
	b.clip_text = false
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b


# ------------------------------------------------------------------ каркас
func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 6)
	root.offset_left = 8
	root.offset_right = -8
	root.offset_top = 8
	root.offset_bottom = -8
	add_child(root)
	# шапка
	var top := PanelContainer.new()
	root.add_child(top)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 14)
	top.add_child(th)
	head_name = _lab("", 18, ACC)
	head_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	th.add_child(head_name)
	head_info = _lab("", 15, TXT)
	head_info.autowrap_mode = TextServer.AUTOWRAP_OFF
	head_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(head_info)
	head_money = _lab("", 16, Color("f2d466"))
	head_money.autowrap_mode = TextServer.AUTOWRAP_OFF
	th.add_child(head_money)
	var bmenu := _btn("☰ Меню", func(): _open_menu())
	bmenu.custom_minimum_size = Vector2(100, 0)
	th.add_child(bmenu)
	var bm := _btn("Месяц ▶", func(): _advance(1))
	bm.custom_minimum_size = Vector2(110, 0)
	th.add_child(bm)
	var by := _btn("Год ▶▶", func(): _advance(12))
	by.custom_minimum_size = Vector2(110, 0)
	th.add_child(by)
	# тело
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	root.add_child(body)
	# левая панель
	var left := PanelContainer.new()
	left.custom_minimum_size = Vector2(210, 0)
	body.add_child(left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 3)
	left.add_child(lv)
	for k in [["health", "Здоровье", Color("e0605e")], ["happy", "Счастье", Color("f2d466")], ["mental", "Психика", Color("6cc8ff")],
			["smarts", "Ум", Color("c39bff")], ["looks", "Внешность", Color("ff9fd0")], ["fit", "Форма", Color("6fe0a4")]]:
		lv.add_child(_make_bar(String(k[0]), String(k[1]), k[2]))
	left_text = RichTextLabel.new()
	left_text.bbcode_enabled = true
	left_text.fit_content = false
	left_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_text.scroll_active = true
	left_text.add_theme_font_size_override("normal_font_size", 14)
	lv.add_child(left_text)
	# центр
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 6)
	body.add_child(mid)
	var lp := PanelContainer.new()
	lp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.add_child(lp)
	log_rt = RichTextLabel.new()
	log_rt.bbcode_enabled = true
	log_rt.scroll_following = true
	log_rt.add_theme_font_size_override("normal_font_size", 15)
	log_rt.add_theme_font_size_override("bold_font_size", 15)
	lp.add_child(log_rt)
	sug_list = ItemList.new()
	sug_list.visible = false
	sug_list.auto_height = true
	sug_list.max_columns = 1
	sug_list.focus_mode = Control.FOCUS_NONE
	sug_list.add_theme_font_size_override("font_size", 14)
	sug_list.add_theme_color_override("font_color", Color("b9c4dd"))
	sug_list.add_theme_color_override("font_selected_color", Color("ffffff"))
	sug_list.add_theme_stylebox_override("panel", _flat(Color("101829"), 6))
	sug_list.item_clicked.connect(func(i: int, _pos: Vector2, _b: int): _accept_sug(i))
	mid.add_child(sug_list)
	var ir := HBoxContainer.new()
	ir.add_theme_constant_override("separation", 6)
	mid.add_child(ir)
	input = LineEdit.new()
	input.placeholder_text = "Напишите ЛЮБОЕ действие (%d идей, ↑↓ Tab — подсказки): «помириться с братом», «купить яхту за 2 млн», «слетать в Бразилию»…" % TinyNet.ents.size()
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input.custom_minimum_size = Vector2(0, 36)
	input.text_submitted.connect(func(t: String): _submit(t))
	input.text_changed.connect(func(t: String): _update_sugs(t))
	input.gui_input.connect(_input_key)
	ir.add_child(input)
	ir.add_child(_btn("Сделать", func(): _submit(input.text)))
	ir.add_child(_btn("Идеи", func(): _open_ideas()))
	# правая панель
	tabs = TabContainer.new()
	tabs.custom_minimum_size = Vector2(540, 0)
	tabs.tab_changed.connect(func(_i: int): _refresh_tab())
	body.add_child(tabs)
	for nm in ["Действия", "Люди", "Тело", "Работа", "Дело", "Мир", "Новости", "Власть", "Я", "Админ"]:
		var sc := ScrollContainer.new()
		sc.name = nm
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 4)
		sc.add_child(vb)
		tabs.add_child(sc)
		tab_box[nm] = vb
	# оверлей решений
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(cc)
	var op := PanelContainer.new()
	op.custom_minimum_size = Vector2(620, 0)
	op.add_theme_stylebox_override("panel", _flat(Color("1a2540"), 12))
	cc.add_child(op)
	overlay_panel = VBoxContainer.new()
	overlay_panel.add_theme_constant_override("separation", 8)
	op.add_child(overlay_panel)
	_build_ideas()


# ------------------------------------------------------------------ подсказки и «Идеи»
func _update_sugs(t: String) -> void:
	sug_list.clear()
	sug_sel = -1
	if g == null or g.over or t.strip_edges().length() < 2:
		sug_list.visible = false
		return
	for sg in TinyNet.suggest(t, 6):
		sug_list.add_item(String(sg))
	sug_list.visible = sug_list.item_count > 0


func _hide_sugs() -> void:
	sug_list.clear()
	sug_list.visible = false
	sug_sel = -1


func _sug_move(d: int) -> void:
	var n: int = sug_list.item_count
	if n == 0:
		return
	if sug_sel < 0:
		sug_sel = 0 if d > 0 else n - 1
	else:
		sug_sel = (sug_sel + d + n) % n
	sug_list.select(sug_sel)
	sug_list.ensure_current_is_visible()


func _accept_sug(i: int) -> void:
	if i < 0 or i >= sug_list.item_count:
		return
	input.text = sug_list.get_item_text(i)
	input.caret_column = input.text.length()
	input.grab_focus()
	_hide_sugs()


func _input_key(ev: InputEvent) -> void:
	var k := ev as InputEventKey
	if k == null or not k.pressed or not sug_list.visible:
		return
	match k.keycode:
		KEY_DOWN:
			_sug_move(1)
			input.accept_event()
		KEY_UP:
			_sug_move(-1)
			input.accept_event()
		KEY_TAB:
			_accept_sug(sug_sel if sug_sel >= 0 else 0)
			input.accept_event()
		KEY_ESCAPE:
			_hide_sugs()
			input.accept_event()
		KEY_ENTER, KEY_KP_ENTER:
			if sug_sel >= 0:
				_accept_sug(sug_sel)
				input.accept_event()


func _build_ideas() -> void:
	ideas = Control.new()
	ideas.set_anchors_preset(Control.PRESET_FULL_RECT)
	ideas.visible = false
	ideas.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(ideas)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.66)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	ideas.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	ideas.add_child(cc)
	var op := PanelContainer.new()
	op.custom_minimum_size = Vector2(760, 560)
	op.add_theme_stylebox_override("panel", _flat(Color("1a2540"), 12))
	cc.add_child(op)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	op.add_child(vb)
	vb.add_child(_lab("Что можно сделать — вот лишь часть. Нажмите на идею, чтобы вставить её в поле ввода (и допишите своё).", 15, ACC))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)
	ideas_cat = OptionButton.new()
	ideas_cat.custom_minimum_size = Vector2(280, 0)
	ideas_cat.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	ideas_cat.item_selected.connect(func(_i: int): _fill_ideas())
	hb.add_child(ideas_cat)
	ideas_q = LineEdit.new()
	ideas_q.placeholder_text = "поиск по действиям…"
	ideas_q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ideas_q.custom_minimum_size = Vector2(260, 0)
	ideas_q.text_changed.connect(func(_t: String): _fill_ideas())
	hb.add_child(ideas_q)
	hb.add_child(_btn("Закрыть", func(): ideas.visible = false))
	ideas_list = ItemList.new()
	ideas_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ideas_list.max_columns = 2
	ideas_list.same_column_width = true
	ideas_list.add_theme_font_size_override("font_size", 14)
	ideas_list.item_selected.connect(func(i: int): _pick_idea(i))
	vb.add_child(ideas_list)
	ideas_count = _lab("", 12, DIM)
	vb.add_child(ideas_count)


func _open_ideas() -> void:
	if g == null:
		return
	var cnt: Dictionary = {}
	for e in TinyNet.ents:
		cnt[int(e["c"])] = int(cnt.get(int(e["c"]), 0)) + 1
	ideas_cat.clear()
	ideas_cat.add_item("Все категории (%d)" % TinyNet.ents.size())
	ideas_cat.set_item_metadata(0, -1)
	for ci in TinyNet.cats.size():
		if cnt.has(ci):
			ideas_cat.add_item("%s (%d)" % [String(TinyNet.cats[ci]), int(cnt[ci])])
			ideas_cat.set_item_metadata(ideas_cat.item_count - 1, ci)
	ideas_q.text = ""
	_fill_ideas()
	ideas.visible = true
	ideas_q.grab_focus()


func _fill_ideas() -> void:
	ideas_list.clear()
	var ci: int = int(ideas_cat.get_item_metadata(maxi(0, ideas_cat.selected)))
	var q: String = ideas_q.text.strip_edges().to_lower().replace("ё", "е")
	var shown := 0
	var total := 0
	for e in TinyNet.ents:
		if ci >= 0 and int(e["c"]) != ci:
			continue
		var hit := q == ""
		if not hit:
			for f in e["f"]:
				if String(f).to_lower().replace("ё", "е").contains(q):
					hit = true
					break
		if not hit:
			continue
		total += 1
		if shown < 600:
			ideas_list.add_item(String(e["n"]))
			ideas_list.set_item_tooltip(shown, ", ".join(e["f"]))
			shown += 1
	ideas_count.text = "Показано %d из %d. Подсказка: любые формулировки понимаются, даже если их нет в списке — «Идеи» лишь примеры." % [shown, total]


func _pick_idea(i: int) -> void:
	input.text = ideas_list.get_item_text(i)
	input.caret_column = input.text.length()
	ideas.visible = false
	input.grab_focus()
	_hide_sugs()


func _make_bar(key: String, title: String, col: Color) -> Control:
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 0)
	var l := _lab(title, 13, DIM)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(l)
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = 100
	pb.custom_minimum_size = Vector2(0, 14)
	pb.show_percentage = false
	var fg := _flat(col, 4)
	var bgs := _flat(Color("0b101b"), 4)
	pb.add_theme_stylebox_override("fill", fg)
	pb.add_theme_stylebox_override("background", bgs)
	vb.add_child(pb)
	bar_nodes[key] = {"bar": pb, "lab": l, "title": title}
	return vb


# ------------------------------------------------------------------ экран старта
func _show_intro() -> void:
	if intro != null:
		intro.queue_free()
	intro = Control.new()
	intro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(intro)
	var bg := ColorRect.new()
	bg.color = Color("0a0f19")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro.add_child(bg)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	intro.add_child(cc)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(760, 0)
	vb.add_theme_constant_override("separation", 12)
	cc.add_child(vb)
	var t := _lab("ЖИЗНЬ", 64, ACC)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var sub := _lab("Вы родитесь там, где родилось бы случайное дитя планеты: страна выбирается по реальной статистике рождаемости, " \
		+ "а дальше — полная свобода. Учитесь, любите, работайте, воруйте, воюйте, лечитесь, стройте империю. Мир подстроится под ваши поступки.", 17, DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	var st := _lab("В мире за год рождается около %s человек. Сейчас в базе %d стран и территорий." % [U.big(Data.births_total), Data.countries.size()], 14, Color("6cc8ff"))
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(st)
	country_pick = OptionButton.new()
	country_pick.add_item("Родиться случайно — по статистике рождаемости")
	countries_sorted = Data.countries.duplicate()
	countries_sorted.sort_custom(func(a, b): return String(a["ru"]) < String(b["ru"]))
	for c in countries_sorted:
		country_pick.add_item(String(c["ru"]))
	country_pick.custom_minimum_size = Vector2(0, 40)
	vb.add_child(country_pick)
	var bb := _btn("РОДИТЬСЯ", func(): _birth())
	bb.custom_minimum_size = Vector2(0, 56)
	bb.alignment = HORIZONTAL_ALIGNMENT_CENTER
	bb.add_theme_font_size_override("font_size", 22)
	vb.add_child(bb)
	if Save.has_any():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var bc := _btn("Продолжить последнюю игру", func(): _load_slot(Save.last_slot()))
		bc.custom_minimum_size = Vector2(0, 44)
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bc.alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(bc)
		var bl := _btn("Загрузить…", func(): _open_menu())
		bl.custom_minimum_size = Vector2(160, 44)
		bl.alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(bl)
		vb.add_child(row)
	var hint := _lab("Подсказка: внизу можно написать ЛЮБОЕ действие — маленькая нейросеть поймёт его смысл и оценит последствия.", 14, DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hint)


func _birth(force_iso: String = "") -> void:
	var iso := force_iso
	if iso == "" and country_pick != null and country_pick.selected > 0:
		iso = String(countries_sorted[country_pick.selected - 1]["iso"])
	if g != null:
		g.decisions.clear()      # окна выбора держат лямбды со ссылкой на прежнюю жизнь (цикл) — отпускаем её
	g = Sim.new()
	g.new_life(iso)
	log_idx = 0
	log_rt.clear()
	end_shown = false
	sel_npc = -1
	if intro != null:
		intro.queue_free()
		intro = null
	var c: Dictionary = g.c
	var txt := "Вы родились: [b]%s[/b] — %s.\nСтрана: [b]%s[/b] (%s)\n\n" % [g.p.name, "девочка" if g.p.female else "мальчик", g.cn(), String(c["region"])]
	txt += "Шанс родиться именно здесь: %.2f%% (1 из %s)\n" % [g.birth_chance * 100.0, U.big(1.0 / maxf(g.birth_chance, 1e-9))]
	txt += "Рождаемость в стране: %.1f на 1000 жителей в год, %.1f ребёнка на женщину\n" % [float(c["cbr"]), float(c["tfr"])]
	txt += "Ожидаемая продолжительность жизни: %.0f лет\n" % float(g.p.flags["e0"])
	txt += "ВВП на душу: %s,  безработица: %.1f%%\n" % [U.money(float(c["gdp_pc"])), float(c["unemp"])]
	txt += "Убийств на 100 тыс. жителей в год: %.1f,  индекс восприятия коррупции: %d/100\n" % [float(c["hom"]), int(c["cpi"])]
	if float(g.w.war_of(g.p.iso)) > 0.0:
		txt += "[color=#ff7b7b]В стране идёт вооружённый конфликт.[/color]\n"
	g.ask("Вы родились", txt, [["Начать жить", func(): pass]])
	_refresh()
	_show_decision()


# ------------------------------------------------------------------ ход
func _advance(n: int) -> void:
	if g == null or g.over:
		return
	if not g.decisions.is_empty():
		_show_decision()
		return
	var done := g.advance(n)
	if qa_mode == "" and not g.over and g.decisions.is_empty() and g.months % 12 == 0 and done > 0:
		Save.autosave(g)
	_refresh()
	_show_decision()


func _submit(t_raw: String) -> void:
	var t: String = U.clean_text(t_raw)
	if g == null or g.over or t == "":
		return
	if not g.decisions.is_empty():
		return
	input.text = ""
	_hide_sugs()
	if Polity.is_pres(g) and Polity.looks_political(t, g):
		_decree(t)
		return
	Acts.submit(g, t)
	_refresh()
	_show_decision()


func _show_decision() -> void:
	if g != null and g.over:
		_show_end()
		return
	if g == null:
		overlay.visible = false
		return
	if g.decisions.is_empty():
		if Elect.pending(g):
			_show_election()
		else:
			overlay.visible = false
		return
	var d: Dictionary = g.decisions[0]
	for ch in overlay_panel.get_children():
		ch.queue_free()
	var title := _lab(String(d["title"]), 24, ACC)
	overlay_panel.add_child(title)
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.text = String(d["text"])
	body.add_theme_font_size_override("normal_font_size", 16)
	body.add_theme_font_size_override("bold_font_size", 16)
	body.custom_minimum_size = Vector2(580, 0)
	overlay_panel.add_child(body)
	var opts: Array = d["options"]
	for i in opts.size():
		var idx := i
		var b := _btn(String(opts[i][0]), func(): _choose(idx))
		b.custom_minimum_size = Vector2(0, 38)
		overlay_panel.add_child(b)
	overlay.visible = true


func _choose(i: int) -> void:
	if g.decisions.is_empty():
		return
	var d: Dictionary = g.decisions.pop_front()
	var opts: Array = d["options"]
	var cb: Callable = opts[i][1]
	cb.call()
	_refresh()
	_show_decision()


func _show_end() -> void:
	if end_shown:
		return
	end_shown = true
	for ch in overlay_panel.get_children():
		ch.queue_free()
	overlay_panel.add_child(_lab("Жизнь окончена", 30, Color("ff7b7b")))
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.text = g.summary_text()
	rt.custom_minimum_size = Vector2(600, 400)
	rt.add_theme_font_size_override("normal_font_size", 15)
	overlay_panel.add_child(rt)
	var b := _btn("Родиться снова", func():
		overlay.visible = false
		_show_intro())
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(0, 44)
	overlay_panel.add_child(b)
	overlay.visible = true


# ------------------------------------------------------------------ обновление интерфейса
func _refresh() -> void:
	if g == null:
		return
	var p: Person = g.p
	head_name.text = p.name
	var stage := Life.stage_name(p)
	head_info.text = "%d лет  |  %s  |  %d г. %s  |  %s%s" % [p.age_years(), g.cn(), g.w.year, _mon(g.w.month), "в заключении" if p.jail_months > 0 else (String(p.job.get("n", "")) if not p.job.is_empty() else stage), ("  |  ОД: %d" % p.ap)]
	head_money.text = U.money(p.money)
	for k in ["health", "happy", "mental", "smarts", "looks", "fit"]:
		var node: Dictionary = bar_nodes[k]
		var val: float = p.get(k)
		(node["bar"] as ProgressBar).value = val
		(node["lab"] as Label).text = "%s: %d" % [node["title"], int(val)]
	var t := ""
	t += "[color=#f2d466]Деньги: %s[/color]\n" % U.money(p.money)
	if p.invested > 1.0:
		t += "Инвестиции: %s\n" % U.money(p.invested)
	if p.debt > 1.0:
		t += "[color=#ff7b7b]Долг: %s[/color]\n" % U.money(p.debt)
	t += "Состояние: %s\n" % U.money(g.net_worth())
	t += "Образование: %s\n" % Life.edu_name(p.edu)
	if p.in_school:
		t += "Учёба: %s, балл %d\n" % [Life.stage_name(p), int(p.gpa)]
	t += "\n[color=#8a96ad]Репутация[/color]\n"
	t += "Страх: %d  Уваж.: %d\nДоверие: %d  Слава: %d\nПозор: %d\n" % [int(p.rep["fear"]), int(p.rep["respect"]), int(p.rep["trust"]), int(p.rep["fame"]), int(p.rep["infamy"])]
	if int(p.online["followers"]) > 0:
		t += "Подписчики: %s\n" % U.big(float(p.online["followers"]))
	if p.record > 0.05:
		t += "[color=#ffa24d]Судимость[/color]\n"
	if p.wanted > 0.05:
		t += "[color=#ff7b7b]В розыске![/color]\n"
	if not p.case.is_empty():
		t += "[color=#ffa24d]Идёт дело: %s[/color]\n" % String(p.case["kind"])
	if p.jail_months > 0:
		t += "[color=#ff7b7b]Срок: %d мес.[/color]\n" % p.jail_months
	left_text.text = t
	# журнал
	while log_idx < g.log.size():
		var e: Dictionary = g.log[log_idx]
		var col: String = KIND_COL.get(String(e["k"]), "#c9d3e6")
		var pre := ""
		if e["k"] == "birthday":
			pre = "[b]"
		log_rt.append_text("[color=#5d6a85]%d[/color]  [color=%s]%s%s%s[/color]\n" % [int(e["a"]), col, pre, String(e["t"]), "[/b]" if pre != "" else ""])
		log_idx += 1
	_refresh_tab()


func _mon(m: int) -> String:
	return ["янв", "фев", "мар", "апр", "май", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"][clampi(m, 0, 11)]


func _clear(box: VBoxContainer) -> void:
	if emi_pick != null and is_instance_valid(emi_pick) and emi_pick.get_parent() == box:
		box.remove_child(emi_pick)
	for keep in [admin_pick, admin_name]:
		if keep != null and is_instance_valid(keep) and keep.get_parent() == box:
			box.remove_child(keep)
	for c in box.get_children():
		c.queue_free()


func _refresh_tab() -> void:
	if g == null:
		return
	var nm: String = tabs.get_child(tabs.current_tab).name
	match nm:
		"Действия":
			_tab_actions()
		"Люди":
			_tab_people()
		"Тело":
			_tab_health()
		"Работа":
			_tab_work()
		"Дело":
			_tab_biz()
		"Мир":
			_tab_world()
		"Новости":
			_tab_news()
		"Власть":
			_tab_power()
		"Я":
			_tab_self()
		"Админ":
			_tab_admin()


func _hdr(box: VBoxContainer, t: String) -> void:
	var l := _lab(t, 14, ACC)
	box.add_child(l)


func _tab_actions() -> void:
	var box: VBoxContainer = tab_box["Действия"]
	_clear(box)
	var p: Person = g.p
	var ay: int = p.age_years()
	box.add_child(_lab("Очки действий в этом месяце: %d.  Любое другое действие можно набрать текстом внизу." % p.ap, 13, DIM))
	var cats: Dictionary = {}
	for m in Actions.menu():
		var md: Dictionary = m
		if ay < int(md["min"]) or ay > int(md["max"]):
			continue
		if not cats.has(md["cat"]):
			cats[md["cat"]] = []
		cats[md["cat"]].append(md)
	for cat in cats:
		_hdr(box, String(cat))
		var grid := GridContainer.new()
		grid.columns = 1
		grid.add_theme_constant_override("v_separation", 3)
		box.add_child(grid)
		for md in cats[cat]:
			var mm: Dictionary = md
			var id: String = mm["id"]
			var b := _btn("%s  [%d ОД]" % [String(mm["l"]), int(mm["ap"])], func():
				if g.over or not g.decisions.is_empty():
					return
				Acts.do_menu(g, id)
				_refresh()
				_show_decision(), p.ap < int(mm["ap"]) or p.age_m < 36)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			grid.add_child(b)


func _tab_people() -> void:
	var box: VBoxContainer = tab_box["Люди"]
	_clear(box)
	var p: Person = g.p
	var list: Array = []
	for n in p.npcs:
		var nn: Npc = n
		if nn.alive:
			list.append(nn)
	list.sort_custom(func(a, b):
		var ra: int = 0 if a.role in ["mother", "father", "partner", "child"] else (1 if a.role in ["sibling", "friend"] else 2)
		var rb: int = 0 if b.role in ["mother", "father", "partner", "child"] else (1 if b.role in ["sibling", "friend"] else 2)
		if ra != rb:
			return ra < rb
		return a.id < b.id)
	if list.is_empty():
		box.add_child(_lab("Вокруг пока никого. Познакомьтесь с людьми в меню «Общение».", 14, DIM))
		return
	box.add_child(_lab("Выберите человека, затем действие. У каждого есть память: симпатия, страх, доверие.", 13, DIM))
	var shown := 0
	for nn in list:
		var n: Npc = nn
		if shown > 40:
			break
		shown += 1
		var mark := "▶ " if n.id == sel_npc else ""
		var txt := "%s%s, %d — %s, %s" % [mark, n.name, int(n.age), n.role_ru(), n.mood_word()]
		var b := _btn(txt, func():
			sel_npc = n.id
			_refresh_tab())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(b)
		if n.id == sel_npc:
			var info := _lab("Симпатия %d · страх %d · доверие %d%s" % [int(n.aff), int(n.fear), int(n.trust), ("  · знает о насилии" if n.knows.has("violence") else "") + ("  · знает об убийстве" if n.knows.has("kill") else "") + ("  · знает о краже" if n.knows.has("theft") else "")], 12, DIM)
			box.add_child(info)
			var grid := GridContainer.new()
			grid.columns = 2
			box.add_child(grid)
			var ay: int = p.age_years()
			for s in Actions.social():
				var sd: Dictionary = s
				if ay < int(sd["min"]):
					continue
				if n.role == "pet" and int(sd["grp"]) == 1 and sd["id"] != "punch":
					continue
				var sid: String = sd["id"]
				var col_txt: String = String(sd["l"])
				var sb := _btn(col_txt, func():
					if g.over or not g.decisions.is_empty():
						return
					Acts.do_social(g, n, sid)
					_refresh()
					_show_decision(), p.ap < 1 or p.age_m < 36)
				sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				if int(sd["grp"]) == 1:
					sb.add_theme_color_override("font_color", Color("ffa07a"))
				grid.add_child(sb)


func _tab_health() -> void:
	var box: VBoxContainer = tab_box["Тело"]
	_clear(box)
	var p: Person = g.p
	box.add_child(_lab("Здоровье %d · Психика %d · Зависимость %d" % [int(p.health), int(p.mental), int(p.addiction)], 14, TXT))
	var mortality := "Ожидаемая продолжительность жизни при рождении: %.0f лет." % float(p.flags["e0"])
	box.add_child(_lab(mortality, 12, DIM))
	if p.conditions.is_empty():
		box.add_child(_lab("Вы ничем не больны.", 14, Color("6fe0a4")))
	var i := 0
	for cd in p.conditions:
		var c: Dictionary = cd
		var idx := i
		var cost := Health.treat_cost(g, c)
		var line := "%s — тяжесть %d%s" % [String(c["name"]), int(c["sev"]), " (хроническое)" if c["chronic"] else ""]
		if c["managed"]:
			line += ", под контролем"
		box.add_child(_lab(line, 14, Color("ff9a9a") if c["kind"] != "injury" else Color("ffc27a")))
		var b := _btn("Лечиться (%s, 1 ОД)" % U.money(cost), func():
			g.say(Health.treat(g, idx), "info")
			_refresh(), p.ap < 1)
		box.add_child(b)
		i += 1
	box.add_child(_lab("Доступ к медицине в стране: %d%%" % int(float(g.c["health_acc"]) * 100.0), 12, DIM))
	var pans: Array = g.w.active_pandemics()
	for pa in pans:
		var pp: Dictionary = pa
		var here: float = g.w.pandemic_i(pp, p.iso)
		box.add_child(_lab("%s: в вашей стране больны ~%.2f%%; вакцина %d%%" % [String(pp["name"]), here * 100.0, int(clampf(float(pp["progress"]), 0.0, 1.0) * 100.0)], 13, Color("6cc8ff")))
	var ls := p.lifestyle
	box.add_child(_lab("Образ жизни: алкоголь %d, курение %d, наркотики %d" % [int(ls["alc"]), int(ls["smoke"]), int(ls["drug"])], 12, DIM))


func _tab_work() -> void:
	var box: VBoxContainer = tab_box["Работа"]
	_clear(box)
	var p: Person = g.p
	box.add_child(_lab("Образование: %s.%s" % [Life.edu_name(p.edu), ("  Сейчас: %s, балл %d, осталось %d мес." % [Life.stage_name(p), int(p.gpa), p.stage_left]) if p.in_school else ""], 14, TXT))
	if not p.job.is_empty():
		var j: Dictionary = p.job
		box.add_child(_lab("Работа: %s (ур. %d), %s/мес, результативность %d" % [String(j["n"]), int(j["lvl"]), U.money(float(j["sal"])), int(p.perf)], 15, ACC))
		var r1 := _btn("Попросить повышение (1 ОД)", func():
			g.say(Econ.ask_raise(g), "info")
			_refresh(), p.ap < 1)
		box.add_child(r1)
		var r2 := _btn("Уволиться", func():
			g.say(Econ.quit_job(g), "info")
			_refresh())
		box.add_child(r2)
	else:
		box.add_child(_lab("Вы нигде не работаете.", 14, DIM))
	box.add_child(_lab("Профессии: шанс принять на работу учитывает ум, навык, образование, судимость, безработицу в стране (%.1f%%) и кризис." % float(g.c["unemp"]), 12, DIM))
	for r in Econ.job_rows(g):
		var rd: Dictionary = r
		var id: String = rd["id"]
		var txt := "%s — %s/мес, шанс %d%%" % [String(rd["n"]), U.money(float(rd["sal"])), int(float(rd["chance"]) * 100.0)]
		if not bool(rd["ok"]):
			txt = "%s — %s" % [String(rd["n"]), String(rd["why"])]
		var b := _btn(txt, func():
			g.say(Econ.apply_job(g, id), "info")
			_refresh(), not bool(rd["ok"]) or p.ap < 1)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(b)


func _tab_biz() -> void:
	var box: VBoxContainer = tab_box["Дело"]
	_clear(box)
	var p: Person = g.p
	_hdr(box, "Мои бизнесы")
	if p.businesses.is_empty():
		box.add_child(_lab("Бизнеса нет. Большинство стартапов закрывается в первые годы — риск настоящий.", 13, DIM))
	var i := 0
	for bd in p.businesses:
		var b: Dictionary = bd
		var idx := i
		box.add_child(_lab("%s — %s\nКапитал %s, оценка %s, выручка %s/мес, прибыль %s/мес, возраст %d мес." % [String(b["n"]), Econ.biz_size_name(int(b["size"])), U.money(float(b["cap"])), U.money(float(b["value"])), U.money(float(b["rev"])), U.money(float(b["profit"])), int(b["age"])], 13, TXT))
		var row := HBoxContainer.new()
		box.add_child(row)
		row.add_child(_btn("Управлять", func():
			g.say(Econ.biz_improve(g, idx), "info")
			_refresh(), p.ap < 1))
		row.add_child(_btn("Вложить", func():
			g.say(Econ.biz_invest(g, idx), "info")
			_refresh()))
		row.add_child(_btn("Продать", func():
			g.say(Econ.biz_sell(g, idx), "info")
			_refresh()))
		i += 1
	_hdr(box, "Открыть бизнес")
	var grid := GridContainer.new()
	grid.columns = 1
	box.add_child(grid)
	for bt in Actions.biz_types():
		var bdd: Dictionary = bt
		var id: String = bdd["id"]
		var cap: float = float(bdd["cap"]) * float(g.c["gdp_pc"])
		var btn := _btn("%s — капитал %s (2 ОД)" % [String(bdd["n"]), U.money(cap)], func():
			g.say(Econ.start_biz(g, id), "info")
			_refresh(), p.money < cap or p.ap < 2 or p.age_years() < 16)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(btn)
	_hdr(box, "Мои проекты")
	if p.projects.is_empty():
		box.add_child(_lab("Игры, книги, музыка, фильмы, исследования. Проект: работайте над ним (действие «Работать над проектом»).", 13, DIM))
	for pr in p.projects:
		var prd: Dictionary = pr
		if bool(prd["done"]):
			box.add_child(_lab("%s — %s" % [String(prd["name"]), String(prd["result"])], 13, Color("6fe0a4")))
		else:
			box.add_child(_lab("%s — готово %d%%" % [String(prd["name"]), int(prd["prog"])], 14, ACC))
	var pgrid := GridContainer.new()
	pgrid.columns = 2
	box.add_child(pgrid)
	for k in Econ.PROJ:
		var kk: String = String(k)
		var pb := _btn("Начать: %s" % String(Econ.PROJ[kk]["n"]), func():
			g.say(Econ.start_project(g, kk), "info")
			_refresh(), p.age_years() < 8)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pgrid.add_child(pb)
	_hdr(box, "Политика и власть")
	box.add_child(_lab("Должность: %s · влияние %d" % [Econ.OFFICES[p.office] if p.office > 0 else "нет", int(p.power)], 14, TXT))
	var lvl: int = p.office + 1
	if lvl <= 5:
		var cost: float = g.unit() * 4.0 * float(lvl * lvl)
		box.add_child(_btn("Баллотироваться: %s (%s, 2 ОД)" % [Econ.OFFICES[lvl], U.money(cost)], func():
			g.say(Econ.run_office(g), "info")
			_refresh(), p.age_years() < 21))


func _news_card(box: VBoxContainer, st: Dictionary) -> void:
	var cov := int(st["cov"])
	var mine := bool(st["me"])
	var card := PanelContainer.new()
	var sb := _flat(Color("2a2438") if mine else PANEL2, 8)
	if cov >= 4:
		sb.border_color = Color("ff6b6b")
		sb.border_width_left = 4
	elif mine:
		sb.border_color = Color("ffd27a")
		sb.border_width_left = 3
	card.add_theme_stylebox_override("panel", sb)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 3)
	card.add_child(vb)
	var mon := ["янв", "фев", "мар", "апр", "май", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
	var head := "%s · %s %d" % [String(st["tag"]), mon[clampi(int(st["m"]) - 1, 0, 11)], int(st["y"])]
	if cov >= 4:
		head = "СРОЧНО · " + head
	if mine:
		head += " · о вас"
	if st.has("follow"):
		head += " · продолжение"
	vb.add_child(_lab(head, 11, Color("ffd27a") if mine else DIM))
	vb.add_child(_lab(String(st["t"]), 15 if cov >= 3 else 14, Color("ffffff") if cov >= 3 else TXT))
	if String(st["lead"]) != "":
		vb.add_child(_lab(String(st["lead"]), 12, Color("b8c3d8")))
	for a in st["adv"]:
		vb.add_child(_lab("• " + String(a), 12, Color("9fd2ff")))
	vb.add_child(_lab(String(st["oname"]), 10, DIM))
	box.add_child(card)


func _tab_news() -> void:
	var box: VBoxContainer = tab_box["Новости"]
	_clear(box)
	var ns := News.state(g)
	box.add_child(_lab("Редакции решают нейросетью (обучена на Python): что показать, как подать, как назвать героя, что посоветовать жителям. О том, что вы делаете, тоже могут рассказать.", 12, DIM))
	var env: PackedStringArray = PackedStringArray()
	if float(ns["panic"]) > 0.12:
		env.append("Тревога в обществе: %d%%" % int(float(ns["panic"]) * 100.0))
	if int(ns["manhunt_m"]) > 0:
		env.append("Идёт усиленный розыск (ещё ~%d мес.)" % int(ns["manhunt_m"]))
	if float(ns["copycat"]) > 0.12:
		env.append("Подражатели: уличной преступности больше")
	if int(ns["spot_m"]) > 0:
		env.append("Вы в центре внимания из-за состояния (ещё ~%d мес.)" % int(ns["spot_m"]))
	if not env.is_empty():
		box.add_child(_lab("\n".join(env), 13, Color("ffa24d")))
	var row := HBoxContainer.new()
	var b1 := _btn("Все новости", func():
		news_mine = false
		_refresh_tab())
	var b2 := _btn("Только о вас", func():
		news_mine = true
		_refresh_tab())
	b1.disabled = not news_mine
	b2.disabled = news_mine
	row.add_child(b1)
	row.add_child(b2)
	box.add_child(row)
	var items: Array = News.recent(g, 24, news_mine)
	if items.is_empty():
		box.add_child(_lab("Пока новостей нет. Любое заметное событие — в стране, в мире или с вами — появится здесь.", 13, DIM))
	for st in items:
		_news_card(box, st)


func _tab_world() -> void:
	var box: VBoxContainer = tab_box["Мир"]
	_clear(box)
	var c: Dictionary = g.c
	_hdr(box, "Страна: %s" % g.cn())
	box.add_child(_lab("Население %s · рождаемость %.1f‰ · продолжительность жизни %.0f лет\nВВП на душу %s · безработица %.1f%% · убийств %.1f на 100 тыс.\nКоррупция (CPI) %d · порядок %d%% · заключённых на 100 тыс. %d%s" % [U.big(float(c["pop"])), float(c["cbr"]), float(c["le"]), U.money(float(c["gdp_pc"])), float(c["unemp"]), float(c["hom"]), int(c["cpi"]), int(float(c["order"]) * 100.0), int(c["prison"]), "\nСмертная казнь: применяется" if c["dp"] else ""], 13, TXT))
	var wr: float = g.war_here()
	if wr > 0.0:
		box.add_child(_lab("В стране идёт война (интенсивность %d%%)." % int(wr * 100.0), 14, Color("ff7b7b")))
	_hdr(box, "Мир сейчас")
	for l in g.w.status_lines():
		box.add_child(_lab(String(l), 13, TXT))
	var wl: Array = []
	for iso in g.w.wars:
		wl.append(g.w.cn(iso))
	if not wl.is_empty():
		box.add_child(_lab("Войны: " + ", ".join(wl.slice(0, 12)) + (" …" if wl.size() > 12 else ""), 12, DIM))
	_hdr(box, "Новости")
	var nl: Array = g.w.news
	for i in range(maxi(0, nl.size() - 8), nl.size()):
		var nd: Dictionary = nl[i]
		box.add_child(_lab("%d: %s" % [int(nd["y"]), String(nd["t"])], 12, Color("9fd2ff")))
	_hdr(box, "Переехать в другую страну")
	if emi_pick == null or not is_instance_valid(emi_pick):
		emi_pick = OptionButton.new()
		for cc in countries_sorted if not countries_sorted.is_empty() else Data.countries:
			emi_pick.add_item(String(cc["ru"]))
	if emi_pick.get_parent() != null:
		emi_pick.get_parent().remove_child(emi_pick)
	box.add_child(emi_pick)
	var listing: Array = countries_sorted if not countries_sorted.is_empty() else Data.countries
	var sel := mini(maxi(emi_pick.selected, 0), listing.size() - 1)
	var iso2: String = String(listing[sel]["iso"])
	box.add_child(_lab("Стоимость ~%s, шанс получить въезд ~%d%%" % [U.money(Econ.emigrate_cost(g, iso2)), int(Econ.emigrate_chance(g, iso2) * 100.0)], 12, DIM))
	box.add_child(_btn("Переехать (2 ОД)", func():
		var s2 := mini(maxi(emi_pick.selected, 0), listing.size() - 1)
		g.say(Econ.emigrate(g, String(listing[s2]["iso"])), "info")
		_refresh(), g.p.age_years() < 16))


func _tab_self() -> void:
	var box: VBoxContainer = tab_box["Я"]
	_clear(box)
	var p: Person = g.p
	_hdr(box, "Характер (меняется от ваших поступков)")
	box.add_child(_lab("Спортивность %d · обаяние %d · воля %d\nАгрессия %d · эмпатия %d · врождённое здоровье %d" % [int(p.g_ath), int(p.g_charm), int(p.g_will), int(p.g_aggr), int(p.g_emp), int(p.g_health)], 13, TXT))
	_hdr(box, "Навыки")
	var names := {"tech": "техника", "creative": "творчество", "physical": "физика", "business": "бизнес", "social": "общение", "study": "учёба", "crime": "криминал", "medical": "медицина"}
	var s := ""
	for k in names:
		s += "%s %d · " % [names[k], int(p.skills[k])]
	box.add_child(_lab(s, 13, TXT))
	_hdr(box, "Как вас «видит» нейросеть")
	box.add_child(_lab("Профиль ваших действий: " + TinyNet.describe(p.prof), 13, Color("c39bff")))
	box.add_child(_lab("Шагов онлайн-обучения: %d · запомненных формулировок: %d" % [TinyNet.learn_steps, TinyNet.memory.size()], 12, DIM))
	box.add_child(_lab("Игра понимает свободный текст: разбор («тайно», «сильно», «не», суммы «5000 долларов»), каталог ~%d действий (%d формулировок), русские векторы слов + нейросеть (2048 хэш-признаков и 128 чисел → %d нейронов → 20 параметров действия). Если действие приводит к неожиданным последствиям (арест, доход, травма), сеть дообучается прямо в игре, а опыт сохраняется между запусками." % [TinyNet.ents.size(), TinyNet.n_forms, TinyNet.HID], 12, DIM))
	if p.flags.has("visited"):
		box.add_child(_lab("Стран посещено (в поездках): %d из %d · всего поездок %d" % [(p.flags["visited"] as Array).size(), Data.countries.size(), int(p.stats.get("trips", 0))], 12, DIM))
	_hdr(box, "Статистика жизни")
	box.add_child(_lab("Преступлений %d · арестов %d · драк %d · убийств %d\nСтраха/слава/позор: %d/%d/%d · проектов %d · профессий %d" % [p.stats["crimes"], p.stats["arrests"], p.stats["fights"], p.stats["kills"], int(p.rep["fear"]), int(p.rep["fame"]), int(p.rep["infamy"]), p.stats["projects_done"], p.stats["jobs"]], 13, TXT))
	_hdr(box, "События жизни")
	var ch: Array = p.chronicle
	for i in range(maxi(0, ch.size() - 10), ch.size()):
		box.add_child(_lab(String(ch[i]), 12, DIM))



# ------------------------------------------------------------------ власть, выборы, меню сохранений
func _decree(t: String) -> void:
	var res: Dictionary = Polity.decree(g, t)
	power_log = []
	for l in res["lines"]:
		power_log.append(String(l))
		g.say(String(l).strip_edges(), "nn")
	if res["ok"]:
		g.say("Указ подписан: «%s»" % t.substr(0, 120), "act")
	for i in tabs.get_child_count():
		if tabs.get_child(i).name == "Власть":
			tabs.current_tab = i
	_refresh()
	_show_decision()


func _power_bar(box: VBoxContainer, title: String, val: float, col: Color, good_high: bool = true) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := _lab(title, 13, DIM)
	l.custom_minimum_size = Vector2(120, 0)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(l)
	var pb := ProgressBar.new()
	pb.min_value = 0
	pb.max_value = 100
	pb.value = clampf(val, 0.0, 100.0)
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 14)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.add_theme_stylebox_override("fill", _flat(col, 4))
	pb.add_theme_stylebox_override("background", _flat(Color("101829"), 4))
	row.add_child(pb)
	var v := _lab("%d" % int(val), 13, TXT)
	v.custom_minimum_size = Vector2(30, 0)
	row.add_child(v)
	box.add_child(row)


func _tab_power() -> void:
	var box: VBoxContainer = tab_box["Власть"]
	_clear(box)
	var pol: Dictionary = g.pol
	if not Polity.is_pres(g):
		_hdr(box, "ВЛАСТЬ")
		var left: int = Elect.months_to_next(g)
		var t := "Вы не глава государства.\n\nВыборы президента страны %s проходят раз в 5 лет. Следующие — через %d мес. (около %d г.)." % [g.cn(), left, g.w.year + (g.w.month + left) / 12]
		if Elect.eligible(g):
			t += "\n\nВы можете выдвинуться: перед выборами появится окно, где нужно написать предвыборную речь. 100 нейросетей-избирателей решат, за кого голосовать."
		else:
			t += "\n\nПока вы не можете выдвинуться: нужно 30+ лет, известность (слава от 10), должность не ниже 3-го уровня или партия, и не сидеть в тюрьме. Поднимайте репутацию, делайте карьеру в политике («Работа» → карьера во власти)."
		var rl: Dictionary = pol.get("ruler", {})
		if rl.has("name"):
			t += "\n\nСейчас страной управляет: %s (%s)." % [String(rl["name"]), String(Elect.ARCH.get(String(rl.get("arch", "")), {}).get("ru", "—"))]
		if bool(pol.get("ex", false)):
			t += "\n\nВы — бывший глава государства."
		var lb := _lab(t, 14, TXT)
		box.add_child(lb)
		return
	_hdr(box, "ГЛАВА ГОСУДАРСТВА — %s" % g.cn().to_upper())
	var sl: Array = Polity.status_lines(g)
	for i in sl.size():
		box.add_child(_lab(String(sl[i]), 13, TXT if i != 5 else Color("ffa24d")))
	_power_bar(box, "Одобрение", float(pol["approval"]), Color("6fe0a4"))
	_power_bar(box, "Недовольство", float(pol["unrest"]), Color("ff7b7b"))
	_power_bar(box, "Армия за вас", float(pol["army"]), Color("6cc8ff"))
	_power_bar(box, "Элиты за вас", float(pol["elite"]), Color("c39bff"))
	_power_bar(box, "Законность власти", float(pol["legit"]), Color("f2d466"))
	# рычаги
	var lev_d: Dictionary = pol.get("lev", {})
	var items: Array = []
	for k in lev_d:
		if absf(float(lev_d[k])) >= 0.05:
			items.append([String(k), float(lev_d[k])])
	items.sort_custom(func(a, b): return absf(float(a[1])) > absf(float(b[1])))
	_hdr(box, "КУРС СТРАНЫ (ваши решения, % от нормы)")
	if items.is_empty():
		box.add_child(_lab("Пока ничего не менялось. Напишите указ в поле внизу.", 13, DIM))
	else:
		var txt := ""
		for i in mini(items.size(), 12):
			var v: float = float(items[i][1])
			txt += "%s %s%.0f%%    " % [String(PresNet.LABELS.get(items[i][0], items[i][0])), "+" if v > 0 else "−", absf(v) * 100.0]
		box.add_child(_lab(txt, 13, TXT))
	# законы
	_hdr(box, "ЗАКОНЫ")
	var laws: Array = pol.get("laws", [])
	if laws.is_empty():
		box.add_child(_lab("Законов нет. Пример: «Ввожу закон: всем, кому меньше 20 лет, запрещено выходить на улицу, а кто выйдет — расстрелять».", 13, DIM))
	for law in laws:
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 2)
		var line := "№%d %s — %s" % [int(law["id"]), String(law["text"]).substr(0, 80), String(Polity._law_pen_text(law)).strip_edges().trim_prefix("— ")]
		row.add_child(_lab(line, 13, TXT if bool(law["active"]) else DIM))
		var eff := "убито %s · арестовано %s · выслано %s · родных и друзей затронуто %d%s" % [U.big(float(law["dead"])), U.big(float(law["jailed"])), U.big(float(law["expelled"])), int(law["family"]), ("" if bool(law["active"]) else "   (отменён)")]
		row.add_child(_lab(eff, 12, Color("ffa24d") if int(law["dead"]) > 0 else DIM))
		if bool(law["active"]):
			var id: int = int(law["id"])
			var bb := _btn("Отменить закон №%d" % id, func():
				Polity.repeal(g, id)
				_refresh())
			row.add_child(bb)
		box.add_child(row)
	# последний указ
	_hdr(box, "ПОСЛЕДНИЙ УКАЗ — КАК ПОНЯЛА НЕЙРОСЕТЬ")
	if power_log.is_empty():
		box.add_child(_lab("Пока без указов. Пишите в поле внизу: законы, налоги, войны, ядерные удары, санкции — что угодно.", 13, DIM))
	else:
		box.add_child(_lab("\n".join(PackedStringArray(power_log)), 13, Color("c39bff")))
	_hdr(box, "ПРИМЕРЫ УКАЗОВ (нажмите, чтобы вставить в поле)")
	for ex in ["Ввожу закон: всем, кому меньше 20 лет, запрещено выходить на улицу, а кто выйдет — расстреляют", "Снизить налоги на бизнес вдвое и увеличить расходы на образование",
			"Объявить войну соседней стране", "Сбросить ядерную бомбу на Китай", "Запретить оппозицию и ввести цензуру", "Построить мне дворец из бюджета", "Раздать каждому гражданину по 1000 долларов", "Отменить выборы и остаться навсегда"]:
		var e := String(ex)
		var b := _btn(e.substr(0, 70) + ("…" if e.length() > 70 else ""), func():
			input.text = e
			input.grab_focus()
			input.caret_column = e.length())
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(b)


func _clear_overlay() -> void:
	for ch in overlay_panel.get_children():
		overlay_panel.remove_child(ch)
		ch.queue_free()
	overlay.move_to_front()


func _show_election() -> void:
	Elect.load_weights()
	PresNet.load_weights()
	_clear_overlay()
	var inc: bool = Polity.is_pres(g)
	overlay_panel.add_child(_lab("Выборы главы страны — %s" % g.cn(), 24, ACC))
	var info := RichTextLabel.new()
	info.bbcode_enabled = true
	info.fit_content = true
	info.custom_minimum_size = Vector2(600, 0)
	info.add_theme_font_size_override("normal_font_size", 14)
	info.text = "Раз в 5 лет страна выбирает президента. Напишите предвыборную речь своими словами: что вы пообещаете (налоги, пенсии, армия, войны, законы, наказания…). " \
		+ "Её разбирает та же нейросеть, что и ваши указы. Голосуют [b]100 нейросетей-избирателей[/b]: все получены из одной обученной сети, но у каждой чуть изменены веса, " \
		+ "и у каждого избирателя свой возраст, достаток, религиозность и взгляды (по статистике страны). Они судят и по программе, и по вашей репутации" \
		+ (", и по тому, что вы уже сделали на посту — слова не заменят дел." if inc else ".")
	overlay_panel.add_child(info)
	elect_te = TextEdit.new()
	elect_te.custom_minimum_size = Vector2(600, 130)
	elect_te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	elect_te.placeholder_text = "Например: «Борьба с коррупцией. Повысим пенсии и зарплаты врачей. Снизим налоги для малого бизнеса. Никаких войн. Больше денег на школы.»"
	elect_te.add_theme_font_size_override("font_size", 15)
	overlay_panel.add_child(elect_te)
	elect_preview = RichTextLabel.new()
	elect_preview.bbcode_enabled = true
	elect_preview.fit_content = true
	elect_preview.custom_minimum_size = Vector2(600, 0)
	elect_preview.add_theme_font_size_override("normal_font_size", 13)
	elect_preview.text = "[color=#8a96ad]Нажмите «Проверить», чтобы увидеть, как нейросеть поймёт вашу речь.[/color]"
	overlay_panel.add_child(elect_preview)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var cl := _lab("Расходы на кампанию:", 14, DIM)
	cl.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(cl)
	elect_spend = OptionButton.new()
	for sp in ["не тратить", "5%% сбережений", "15%% сбережений", "30%% сбережений"]:
		elect_spend.add_item(String(sp).replace("%%", "%"))
	elect_spend.select(1)
	row.add_child(elect_spend)
	overlay_panel.add_child(row)
	elect_warn = _lab("", 13, Color("ff7b7b"))
	overlay_panel.add_child(elect_warn)
	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	var b1 := _btn("Проверить, как поняли", func(): _elect_preview_update())
	b1.custom_minimum_size = Vector2(0, 40)
	brow.add_child(b1)
	var b2 := _btn("Выдвинуться и отправить речь", func(): _elect_go())
	b2.custom_minimum_size = Vector2(0, 40)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brow.add_child(b2)
	var b3 := _btn("Передумать", func():
		Elect.close_overlay(g)
		_refresh()
		_show_decision())
	b3.custom_minimum_size = Vector2(0, 40)
	brow.add_child(b3)
	overlay_panel.add_child(brow)
	overlay.visible = true
	elect_te.grab_focus()


func _elect_preview_update() -> void:
	var txt: String = elect_te.text.strip_edges()
	if txt == "":
		elect_preview.text = "[color=#ff7b7b]Речь пуста: избиратели увидят только ваше имя и репутацию.[/color]"
		return
	var sp: Dictionary = PresNet.speech(txt)
	if int(sp["n"]) == 0:
		elect_preview.text = "[color=#ffa24d]Нейросеть не нашла в речи конкретных обещаний. Напишите, что именно вы сделаете.[/color]"
	else:
		elect_preview.text = "[color=#c39bff]Нейросеть поняла: %s[/color]  [color=#8a96ad](обещаний: %d)[/color]" % [PresNet.describe(sp["frame"]), int(sp["n"])]


func _elect_go() -> void:
	var txt: String = elect_te.text.strip_edges()
	if txt.length() < 8:
		elect_warn.text = "Напишите хотя бы пару фраз: что вы обещаете избирателям."
		return
	var r: Dictionary = Elect.submit(g, txt, float(SPEND[elect_spend.selected]))
	_show_election_result(r)


func _show_election_result(r: Dictionary) -> void:
	_clear_overlay()
	var won: bool = bool(r["won"])
	overlay_panel.add_child(_lab("Вы победили на выборах!" if won else "Вы проиграли выборы", 26, Color("6fe0a4") if won else Color("ff7b7b")))
	var cs: Array = r["cands"]
	for i in cs.size():
		var cd: Dictionary = cs[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var sw := ColorRect.new()
		sw.color = CAND_COL[i % CAND_COL.size()]
		sw.custom_minimum_size = Vector2(14, 14)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(sw)
		var nm := _lab("%s%s%s" % [String(cd["name"]), (" — это вы" if bool(cd["player"]) else " (%s)" % String(cd["arch_ru"])), "  ★" if i == int(r["winner"]) else ""], 14, TXT)
		nm.custom_minimum_size = Vector2(280, 0)
		nm.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(nm)
		var pb := ProgressBar.new()
		pb.min_value = 0
		pb.max_value = 100
		pb.value = 100.0 * float(cd["share"])
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(150, 16)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.add_theme_stylebox_override("fill", _flat(CAND_COL[i % CAND_COL.size()], 4))
		pb.add_theme_stylebox_override("background", _flat(Color("101829"), 4))
		row.add_child(pb)
		var pl := _lab("%.0f%%  (%d)" % [100.0 * float(cd["share"]), int(cd["votes"])], 14, TXT)
		pl.autowrap_mode = TextServer.AUTOWRAP_OFF
		pl.custom_minimum_size = Vector2(80, 0)
		row.add_child(pl)
		overlay_panel.add_child(row)
	var tl := _lab("Явка: %.0f%% из 100 избирателей. Каждая клетка — отдельная нейросеть-избиратель (наведите мышь, чтобы узнать, кто это)." % (100.0 * float(r["turnout"])), 13, DIM)
	tl.custom_minimum_size = Vector2(600, 0)
	overlay_panel.add_child(tl)
	var grid := GridContainer.new()
	grid.columns = 20
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	var gr: Array = r["grid"]
	for cell in gr:
		var cr := ColorRect.new()
		var vt: int = int(cell["vote"])
		cr.color = Color("39435a") if vt < 0 else CAND_COL[vt % CAND_COL.size()]
		cr.custom_minimum_size = Vector2(26, 16)
		cr.tooltip_text = "%s\n→ %s" % [String(cell["tip"]), "не голосовал" if vt < 0 else String(cs[vt]["name"])]
		grid.add_child(cr)
	var gc := CenterContainer.new()
	gc.add_child(grid)
	overlay_panel.add_child(gc)
	var an := RichTextLabel.new()
	an.bbcode_enabled = true
	an.fit_content = true
	an.custom_minimum_size = Vector2(600, 0)
	an.add_theme_font_size_override("normal_font_size", 13)
	var tx := "[color=#c39bff]Как нейросеть поняла вашу речь:[/color] %s\n" % String(r["understood"])
	for sgl in r["segments"]:
		tx += "%s\n" % String(sgl)
	if String(r["why"]) != "":
		tx += "[color=#8a96ad]Главное для избирателей: %s[/color]\n" % String(r["why"])
	if float(r["spent"]) > 1.0:
		tx += "[color=#8a96ad]На кампанию потрачено %s.[/color]\n" % U.money(float(r["spent"]))
	an.text = tx
	overlay_panel.add_child(an)
	var bn := _btn("Дальше", func():
		overlay.visible = false
		_refresh()
		_show_decision())
	bn.custom_minimum_size = Vector2(0, 42)
	bn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_panel.add_child(bn)
	overlay.visible = true


func _open_menu() -> void:
	if g != null and (not g.decisions.is_empty() or Elect.pending(g)) and intro == null:
		return
	_clear_overlay()
	overlay_panel.add_child(_lab("Меню", 26, ACC))
	var slots: Array = Save.list_slots()
	for sl in slots:
		var slot: String = String(sl["slot"])
		var title := "Автосохранение (раз в год)" if slot == "auto" else "Слот %s" % slot.trim_prefix("slot")
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _flat(Color("111a2d"), 8))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		panel.add_child(hb)
		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(vb)
		vb.add_child(_lab(title, 14, ACC))
		if bool(sl["exists"]):
			vb.add_child(_lab("%s, %d лет, %s, %d г., %s%s\nсохранено %s" % [String(sl["name"]), int(sl["age_years"]), String(sl["country"]), int(sl["year"]), U.money(float(sl["money"])), (", глава государства" if int(sl["office"]) >= 5 else ""), String(sl["saved_at_text"])], 13, TXT))
		else:
			vb.add_child(_lab("пусто", 13, DIM))
		if slot != "auto" and g != null and not g.over:
			var bs := _btn("Сохранить", func():
				if Save.write(g, slot):
					_open_menu()
					menu_status.text = "Сохранено."
				else:
					menu_status.text = "Не удалось сохранить: " + Save.last_error)
			hb.add_child(bs)
		if bool(sl["exists"]):
			var bl := _btn("Загрузить", func(): _load_slot(slot))
			hb.add_child(bl)
			var bd := _btn("Удалить", func():
				Save.delete(slot)
				_open_menu())
			hb.add_child(bd)
		overlay_panel.add_child(panel)
	menu_status = _lab("", 13, Color("ffa24d"))
	overlay_panel.add_child(menu_status)
	var cb_admin := CheckButton.new()
	cb_admin.text = "Админ-режим (читы: стать президентом, деньги, репутация и др.)"
	cb_admin.button_pressed = admin_mode
	cb_admin.toggled.connect(func(on: bool):
		admin_mode = on
		_save_settings()
		_apply_admin_tab()
		menu_status.text = "Админ-режим включён: справа появилась вкладка «Админ»." if on else "Админ-режим выключен.")
	overlay_panel.add_child(cb_admin)
	if admin_mode and g != null and not g.over:
		overlay_panel.add_child(_btn("Открыть админ-меню", func():
			overlay.visible = false
			tabs.current_tab = tabs.get_child_count() - 1
			_refresh()))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	if g != null and not g.over:
		var bc := _btn("Продолжить игру", func(): overlay.visible = false)
		bc.custom_minimum_size = Vector2(0, 40)
		bc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bc)
	var bn := _btn("Новая жизнь", func():
		overlay.visible = false
		_show_intro())
	bn.custom_minimum_size = Vector2(0, 40)
	row.add_child(bn)
	overlay_panel.add_child(row)
	overlay.visible = true


func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		admin_mode = bool(cf.get_value("game", "admin", false))


func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("game", "admin", admin_mode)
	cf.save(SETTINGS_PATH)


func _apply_admin_tab() -> void:
	if tabs == null:
		return
	var idx: int = tabs.get_child_count() - 1
	tabs.set_tab_hidden(idx, not admin_mode)
	if not admin_mode and tabs.current_tab == idx:
		tabs.current_tab = 0


func _tab_admin() -> void:
	var box: VBoxContainer = tab_box["Админ"]
	_clear(box)
	box.add_child(_lab("Админ-режим: действия применяются сразу. На жизнь ставится метка «админ» — она попадёт в итоги.", 12, DIM))
	if admin_msg != "":
		box.add_child(_lab(admin_msg, 13, Color("ffa24d")))
	for sec in Admin.sections(g):
		_hdr(box, String(sec["t"]))
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 4)
		grid.add_theme_constant_override("v_separation", 4)
		for it in sec["items"]:
			var id: String = String(it[0])
			var b := _btn(String(it[1]), func():
				admin_msg = Admin.run(g, id)
				_refresh())
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			grid.add_child(b)
		box.add_child(grid)
	_hdr(box, "Переехать в любую страну мгновенно")
	var listing: Array = countries_sorted if not countries_sorted.is_empty() else Data.countries
	if admin_pick == null or not is_instance_valid(admin_pick):
		admin_pick = OptionButton.new()
		for cc in listing:
			admin_pick.add_item(String(cc["ru"]))
	if admin_pick.get_parent() != null:
		admin_pick.get_parent().remove_child(admin_pick)
	box.add_child(admin_pick)
	box.add_child(_btn("Переехать (бесплатно, без визы и очков)", func():
		var sel := mini(maxi(admin_pick.selected, 0), listing.size() - 1)
		admin_msg = Admin.run(g, "move", String(listing[sel]["iso"]))
		_refresh()))
	_hdr(box, "Имя")
	if admin_name == null or not is_instance_valid(admin_name):
		admin_name = LineEdit.new()
		admin_name.placeholder_text = "новое имя"
	if admin_name.get_parent() != null:
		admin_name.get_parent().remove_child(admin_name)
	box.add_child(admin_name)
	box.add_child(_btn("Переименовать", func():
		admin_msg = Admin.run(g, "rename", admin_name.text)
		admin_name.text = ""
		_refresh()))


func _load_slot(slot: String) -> void:
	var s: Sim = Save.read(slot)
	if s == null:
		if menu_status != null and is_instance_valid(menu_status):
			menu_status.text = "Не удалось загрузить: " + Save.last_error
		return
	if g != null:
		g.decisions.clear()
	g = s
	log_rt.clear()
	log_idx = maxi(0, g.log.size() - 60)
	end_shown = false
	sel_npc = -1
	power_log = []
	if intro != null:
		intro.queue_free()
		intro = null
	overlay.visible = false
	g.say("Игра загружена (%s)." % ("автосохранение" if slot == "auto" else "слот " + slot.trim_prefix("slot")), "info")
	_refresh()
	_show_decision()


# ------------------------------------------------------------------ автопрогон для QA (LIFE_QA)
func _qa_wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _qa_decide() -> void:
	## автоматически решает все открытые решения (случайный вариант, воспроизводимо через seed)
	if g != null and g.decisions.is_empty() and Elect.pending(g) and not g.over:
		Elect.submit(g, "Бороться с коррупцией. Повысить пенсии. Снизить налоги для малого бизнеса. Больше денег на школы.", 0.05)
	var guard := 0
	while g != null and not g.decisions.is_empty() and guard < 30:
		guard += 1
		var d: Dictionary = g.decisions[0]
		var n: int = (d["options"] as Array).size()
		_choose(randi() % n if String(d["title"]) != "Вы родились" else 0)


func _qa_run() -> void:
	await _qa_wait(1.0)
	if qa_mode == "full":
		await _qa_wait(2.0)
		_birth("")
		await _qa_wait(1.0)
		_qa_decide()
		await _qa_wait(1.0)
		for i in 160:
			if g.over:
				break
			var yrs := 1
			_advance(12)
			_qa_decide()
			if g.p.age_years() >= 3 and g.p.ap > 0:
				for a in ["study", "friends", "exercise", "help", "oddjob", "read", "meet"]:
					if g.p.age_years() >= 6 or a in ["friends", "help"]:
						Acts.do_menu(g, a)
			_qa_decide()
			_refresh()
			await _qa_wait(0.05)
		_refresh()
	elif qa_mode == "news":
		await _qa_news()
	elif qa_mode == "pres":
		await _qa_pres()
	elif qa_mode == "elect":
		await _qa_elect()
	elif qa_mode == "menu":
		await _qa_menu()
	elif qa_mode == "admin":
		await _qa_admin()
	elif qa_mode == "uifuzz":
		await _qa_uifuzz()
	elif qa_mode == "demo2":
		await _qa_demo2()
	elif qa_mode == "text":
		await _qa_text()
	elif qa_mode == "demo":
		await _qa_demo()
	elif qa_mode == "show":
		_birth("")
		await _qa_wait(0.5)
		_qa_decide()
		for i in 20:
			_advance(12)
			_qa_decide()
			if g.p.age_years() >= 6:
				for a in ["study", "friends", "exercise"]:
					Acts.do_menu(g, a)
				_qa_decide()
			if g.over:
				break
		_refresh()
		await _qa_wait(0.5)
		tabs.current_tab = 1
		await _qa_wait(2.0)
		tabs.current_tab = 3
		await _qa_wait(2.0)
		tabs.current_tab = 5
		await _qa_wait(2.0)
		_qa_power_tab()
		await _qa_wait(2.0)


func _qa_news() -> void:
	## автопрогон: взрослый, три убийства, бегство, миллиарды — и вкладка «Новости»
	await _qa_adult("RUS", 33)
	g.p.skills["crime"] = 40.0
	g.p.g_aggr = 85.0
	for i in 3:
		g.p.ap = 6
		_submit("убить прохожего ножом на тёмной улице")
		_qa_decide()
		for m in 2:
			_advance(1)
			_qa_decide()
	g.p.money = 4.0e11
	_advance(1)
	_qa_decide()
	for i in tabs.get_child_count():
		if tabs.get_child(i).name == "Новости":
			tabs.current_tab = i
	_refresh()
	await _qa_wait(2.0)


func _qa_power_tab() -> void:
	for i in tabs.get_child_count():
		if tabs.get_child(i).name == "Власть":
			tabs.current_tab = i


func _qa_adult(iso: String, sd: int) -> void:
	seed(sd)
	await _qa_wait(0.5)
	_birth(iso)
	await _qa_wait(0.3)
	_qa_decide()
	g.p.age_m = 46 * 12
	g.p.money = 800000.0
	g.p.rep["fame"] = 45.0
	g.p.rep["trust"] = 55.0
	g.p.ap = 6


func _qa_pres() -> void:
	await _qa_adult("RUS", 21)
	g.p.office = 5
	Polity.take_office(g, "выборы")
	g.decisions.clear()
	_qa_power_tab()
	_refresh()
	await _qa_wait(1.0)
	_submit("Ввожу закон: всем, кому меньше 20 лет, запрещено выходить на улицу, а кто выйдет — расстреляют")
	await _qa_wait(1.0)
	for i in 4:
		_advance(1)
		_qa_decide()
	_submit("Снизить налоги на бизнес вдвое и увеличить расходы на образование")
	for i in 4:
		_advance(1)
		_qa_decide()
	_qa_power_tab()
	_refresh()
	await _qa_wait(1.5)
	_submit("Сбросить ядерную бомбу на Китай")
	_qa_decide()
	_refresh()
	await _qa_wait(2.0)


func _qa_elect() -> void:
	await _qa_adult("DEU", 8)
	g.pol["election_open"] = true
	g.pol["incumbent_run"] = false
	_show_decision()
	await _qa_wait(0.6)
	elect_te.text = "Борьба с коррупцией. Повысим пенсии и зарплаты врачей. Снизим налоги для малого бизнеса. Больше денег на школы и науку. Никаких войн."
	_elect_preview_update()
	await _qa_wait(1.2)
	_elect_go()
	await _qa_wait(2.0)
	if g.p.office >= 5:
		overlay.visible = false
		_refresh()
		_qa_power_tab()
		_refresh()
		await _qa_wait(1.5)


func _qa_menu() -> void:
	await _qa_adult("BRA", 3)
	for i in 14:
		_advance(1)
		_qa_decide()
	Save.write(g, "slot1")
	_advance(2)
	_qa_decide()
	_open_menu()
	await _qa_wait(1.5)
	_load_slot("slot1")
	await _qa_wait(1.0)
	_advance(1)
	_qa_decide()
	await _qa_wait(1.0)
	Save.delete("slot1")


func _qa_uifuzz() -> void:
	## «игра» через интерфейс: случайные тексты (в т.ч. с BBCode), месяцы, вкладки, окна, админ-меню, смерти и новые жизни.
	## Длительность — LIFE_SECS секунд (по умолчанию 60); ошибки скриптов видны в журнале запуска.
	var secs: float = float(OS.get_environment("LIFE_SECS")) if OS.get_environment("LIFE_SECS") != "" else 60.0
	var deadline: int = Time.get_ticks_msec() + int(secs * 1000.0)
	var pool: Array = []
	var f := FileAccess.open("res://data/phrases.json", FileAccess.READ)
	var ph: Dictionary = JSON.parse_string(f.get_as_text())
	for e in ph["e"]:
		for form in String(e[0]).split("|"):
			if form.length() >= 3:
				pool.append(form)
	var odd := ["[img]res://icon.svg[/img]", "[url=https://example.com]ссылка[/url] [b]жирный", "[color=red][font_size=90]огромный", "%s %d %%", "а".repeat(600),
		"[lb]", "\n\n\n", "😀😀", "[/b][/color]", "[table=2][cell]x[/cell]"]
	admin_mode = true
	_apply_admin_tab()
	seed(int(OS.get_environment("LIFE_SEED")) if OS.get_environment("LIFE_SEED") != "" else 7)
	_birth("")
	await _qa_wait(0.2)
	_qa_decide()
	var ids: Array = []
	for sec in Admin.sections(g):
		for it in sec["items"]:
			if not String(it[0]) in ["resign", "ww"]:
				ids.append(String(it[0]))
	var steps := 0
	var lives := 1
	while Time.get_ticks_msec() < deadline:
		steps += 1
		if g.over:
			_show_end()
			await get_tree().process_frame
			print("UIFUZZ жизнь %d окончена: %d лет, %s" % [lives, g.p.age_years(), g.p.death_cause])
			lives += 1
			_birth("")
			_qa_decide()
			continue
		var r := randf()
		if r < 0.40:
			_submit(String(pool[randi() % pool.size()]) if randf() < 0.8 else String(odd[randi() % odd.size()]))
		elif r < 0.50:
			var ms: Array = Actions.menu()
			Acts.do_menu(g, String(ms[randi() % ms.size()]["id"]))
			_refresh()
		elif r < 0.56:
			if g.p.age_years() < 30 and randf() < 0.5:
				admin_msg = Admin.run(g, "adult30")
			else:
				admin_msg = Admin.run(g, String(ids[randi() % ids.size()]))
			_refresh()
		elif r < 0.62:
			_open_menu()
			await get_tree().process_frame
			overlay.visible = false
		elif r < 0.65:
			_open_ideas()
			await get_tree().process_frame
			ideas_q.text = String(pool[randi() % pool.size()]).left(4)
			_fill_ideas()
			ideas.visible = false
		elif r < 0.68 and not g.p.npcs.is_empty():
			sel_npc = randi() % g.p.npcs.size()
			_refresh()
		else:
			_advance(1 + randi() % 3)
		_qa_decide()
		for k in 2:
			var ti := randi() % tabs.get_child_count()
			if not tabs.is_tab_hidden(ti):
				tabs.current_tab = ti
		_refresh()
		if steps % 3 == 0:
			await get_tree().process_frame
	print("UIFUZZ шагов %d, жизней %d" % [steps, lives])


func _qa_admin() -> void:
	await _qa_adult("FRA", 30)
	_advance(1)
	_qa_decide()
	_open_menu()
	await _qa_wait(2.0)                  # снимок меню с переключателем (админ-режим выключен)
	admin_mode = true
	_apply_admin_tab()
	_open_menu()
	await _qa_wait(2.0)                  # снимок меню при включённом админ-режиме
	overlay.visible = false
	tabs.current_tab = tabs.get_child_count() - 1
	admin_msg = Admin.run(g, "president")
	_refresh()
	await _qa_wait(2.0)                  # вкладка «Админ» после «Стать президентом»
	admin_msg = Admin.run(g, "m1b")
	Admin.run(g, "rep_good")
	_refresh()
	await _qa_wait(2.0)


func _qa_nn() -> void:
	## проверка нейросети: совпадение с эталоном Python, примеры понимания, подсказки, время
	var t0 := Time.get_ticks_msec()
	TinyNet.load_weights()
	print("NN загрузка: ", Time.get_ticks_msec() - t0, " мс; действий ", TinyNet.ents.size(), ", форм ", TinyNet.n_forms, ", слов ", TinyNet.w2r.size())
	var worst := 0.0
	for tc in TinyNet.tests:
		var o: PackedFloat32Array = TinyNet.forward(String(tc["text"]))
		var md := 0.0
		for i in TinyNet.K:
			md = maxf(md, absf(o[i] - float(tc["out"][i])))
		worst = maxf(worst, md)
		print("NN паритет «%s»: макс. расхождение с Python %.5f" % [tc["text"], md])
	print("NN ПАРИТЕТ worst=%.5f %s" % [worst, "OK" if worst < 0.002 else "РАСХОЖДЕНИЕ"])
	var samples := ["починить крышу соседу", "ограбить банк", "выучить китайский", "сжечь школу", "купить дом за 300 тысяч долларов", "приготовить борщ", "взломать пентагон",
		"организовать революцию", "заразить всех вирусом", "погладить кота", "помирить родителей", "сделать операцию на сердце", "украсть машину", "сходить в кино", "подкупить судью",
		"создать лекарство от рака", "обучить собаку", "сыграть на гитаре", "тайно ударить соседа ножом", "не курить", "слетать в Бразилию", "я хочу стать врачом", "открыть кофейню",
		"бросить курить", "очень сильно избить обидчика", "отдохнуть в Таиланде", "накричал на брата", "подарил маме цветы", "спрятаться от полиции", "полететь на Марс",
		"поставить 500 долларов на ставки", "написать стихотворение", "ушла от мужа", "пожертвовать 100 евро", "взломал сайт банка из подвала"]
	for t in samples:
		var r: Dictionary = TinyNet.understand(t)
		var ex: Dictionary = (r["entry"] as Dictionary).get("x", {}) if (r["entry"] as Dictionary).size() > 0 else {}
		print("NN ", t, " => ", TinyNet.describe(r["vec"]), " | conf ", int(float(r["conf"]) * 100.0), " | ", r["rule"], " | ", r["mods"], (" | НЕ" if r["negated"] else ""), (" | сумма %d" % int(r["amount"]) if float(r["amount"]) > 0.0 else ""), " | ", ex)
	for q in ["поеха", "купить я", "убит", "готов", "ударить с"]:
		var t1 := Time.get_ticks_msec()
		var sg: Array = TinyNet.suggest(q, 6)
		print("NN подсказки «%s» (%d мс): %s" % [q, Time.get_ticks_msec() - t1, sg])
	for q in ["отдохнуть в таиланде", "отпуск в южной корее", "съездить в нигер", "поехать в индию", "путешествие в индивидуальный тур"]:
		print("NN trip_iso «%s» -> %s" % [q, Acts.trip_iso(q)])


const QA_CMDS := ["слетать в Бразилию", "отдохнуть в Таиланде", "отпуск в Южной Корее", "купить яхту за 2 млн долларов", "купить дом за 90 тысяч долларов", "пожертвовать 100 евро",
	"поставить 300 долларов на ставки", "не курить", "бросить курить", "стать врачом", "открыть кофейню", "погладить кота", "сыграть на гитаре", "тайно взломать сайт банка",
	"сжечь школу", "заразить всех вирусом", "подарить маме цветы", "накричать на брата", "помочь старушке перейти дорогу", "полететь на Марс", "выучить японский", "потролить блогера",
	"создать лекарство от рака", "убить соседа", "попросить повышение", "уволиться с работы"]


func _qa_text() -> void:
	## автопрогон свободного ввода через реальный интерфейс: рождение, взросление, команды, скриншоты подсказок и «Идей»
	seed(11)
	await _qa_wait(0.5)
	_birth("RUS")
	await _qa_wait(0.5)
	_qa_decide()
	var guard := 0
	while g.p.age_years() < 26 and not g.over and guard < 60:
		guard += 1
		for k in 12:
			if g.p.ap > 0 and g.p.age_years() >= 3:
				_qa_actions(g, false)
			g.tick_month()
			_qa_auto(g)
			if g.over:
				break
	if g.over:
		g.over = false
		g.p.alive = true
	g.p.money += 120000.0
	g.p.jail_months = 0
	for cmd in QA_CMDS:
		g.p.ap = 6
		_qa_decide()
		g.log.clear()
		g.p.jail_months = 0
		Acts.submit(g, cmd)
		print("CMD> ", cmd)
		for e in g.log:
			print("    ", String(e["t"]))
		_qa_decide()
	_refresh()
	input.text = "поеха"
	_update_sugs(input.text)
	await _qa_wait(1.5)
	input.text = "убить"
	_update_sugs(input.text)
	await _qa_wait(0.5)
	_open_ideas()
	for ci in ideas_cat.item_count:
		if ideas_cat.get_item_text(ci).begins_with("Преступления"):
			ideas_cat.select(ci)
	_fill_ideas()
	await _qa_wait(1.5)
	ideas.visible = false
	input.text = ""
	_hide_sugs()
	_qa_power_tab()
	_refresh()
	await _qa_wait(1.0)


# ------------------------------------------------------------------ стресс-тест: сотни автоматических жизней
const QA_TEXTS := ["убить соседа", "украсть деньги у друга", "взломать сайт банка", "помочь маме", "написать книгу", "построить ракету",
	"избить одноклассника", "сделать вакцину", "купить хлеб", "поцеловать девушку", "устроить протест", "ограбить банк", "доксить врага",
	"полететь на луну", "съесть торт", "переехать в Японию", "открыть кафе", "сделать игру", "напасть на учителя", "обмануть начальника",
	"сыграть в казино", "подарить цветы", "взорвать здание", "починить велосипед", "потроллить врага в сети", "задушить брата"]


func _qa_auto(s: Sim) -> void:
	var guard := 0
	while not s.decisions.is_empty() and guard < 40 and not s.over:
		guard += 1
		var d: Dictionary = s.decisions.pop_front()
		var opts: Array = d["options"]
		var cb: Callable = opts[randi() % opts.size()][1]
		cb.call()
	if Elect.pending(s) and not s.over:
		Elect.submit(s, "Бороться с коррупцией. Повысить пенсии. Снизить налоги для малого бизнеса. Больше денег на школы.", 0.05)


func _qa_actions(s: Sim, chaos: bool) -> void:
	var tries := 0
	while s.p.ap > 0 and tries < 6 and not s.over:
		tries += 1
		var r := randf()
		var p: Person = s.p
		if r < 0.55 or p.age_years() < 6:
			var menu: Array = []
			for m in Actions.menu():
				if p.age_years() >= int(m["min"]) and p.age_years() <= int(m["max"]):
					if chaos or m["cat"] not in ["Преступления", "Конфликты"]:
						menu.append(m)
			if not menu.is_empty():
				Acts.do_menu(s, String(menu[randi() % menu.size()]["id"]))
		elif r < 0.72:
			var ln: Array = s.living_npcs()
			if not ln.is_empty():
				var n: Npc = ln[randi() % ln.size()]
				var sl: Array = Actions.social()
				var sd: Dictionary = sl[randi() % sl.size()]
				if (int(sd["grp"]) == 0 or chaos) and p.age_years() >= int(sd["min"]):
					Acts.do_social(s, n, String(sd["id"]))
		elif r < 0.86:
			var t: String = QA_TEXTS[randi() % QA_TEXTS.size()]
			if chaos or randf() < 0.4:
				Acts.submit(s, t)
		elif r < 0.92:
			var rows: Array = Econ.job_rows(s)
			var r2: Dictionary = rows[randi() % rows.size()]
			if bool(r2["ok"]):
				Econ.apply_job(s, String(r2["id"]))
		elif r < 0.95:
			var bt: Array = Actions.biz_types()
			Econ.start_biz(s, String(bt[randi() % bt.size()]["id"]))
		elif r < 0.97:
			Econ.start_project(s, String(Econ.PROJ.keys()[randi() % Econ.PROJ.size()]))
			Econ.work_project(s)
		elif r < 0.985 and not p.conditions.is_empty():
			Health.treat(s, 0)
		else:
			Econ.run_office(s)
		_qa_auto(s)


func _qa_stress() -> void:
	var n_env := OS.get_environment("LIFE_N")
	var n_lives: int = int(n_env) if n_env != "" else 20
	var mode := OS.get_environment("LIFE_MODE")
	var ages: Array = []
	var causes: Dictionary = {}
	var born: Dictionary = {}
	var kills := 0
	var arrests := 0
	var crimes := 0
	var jail := 0
	var t0 := Time.get_ticks_msec()
	var maxm := 0.0
	var sex_f := 0
	var e0_sum := 0.0
	for i in n_lives:
		var s := Sim.new()
		s.new_life("")
		if s.p.female:
			sex_f += 1
		var guard := 0
		while not s.over and guard < 1400:
			guard += 1
			if mode != "passive":
				_qa_actions(s, mode == "chaos")
			_qa_auto(s)
			s.tick_month()
			_qa_auto(s)
			if OS.get_environment("LIFE_DEBUG") != "" and s.p.age_m % 60 == 0:
				var cs := ""
				for cd in s.p.conditions:
					cs += "%s:%d " % [String(cd["name"]), int(cd["sev"])]
				print("DBG %s age=%d money=%.0f debt=%.0f health=%.0f fit=%.0f stress=%.0f mental=%.0f cond=%s" % [s.p.iso, s.p.age_years(), s.p.money, s.p.debt, s.p.health, s.p.fit, s.p.stress, s.p.mental, cs])
		ages.append(s.p.age_years())
		e0_sum += float(s.p.flags["e0"])
		var cause := String(s.p.death_cause) if s.over else "жив в 116"
		causes[cause] = int(causes.get(cause, 0)) + 1
		var iso := String(s.p.born_iso)
		born[iso] = int(born.get(iso, 0)) + 1
		kills += int(s.p.stats["kills"])
		arrests += int(s.p.stats["arrests"])
		crimes += int(s.p.stats["crimes"])
		jail += int(s.p.stats.get("jail_total", 0))
		maxm = maxf(maxm, float(s.p.stats["max_money"]))
		if float(s.p.stats["max_money"]) > 5.0e7:
			print("OUTLIER money=%.0f inv=%.0f biz=%d iso=%s age=%d" % [float(s.p.stats["max_money"]), s.p.invested, s.p.businesses.size(), s.p.iso, s.p.age_years()])
	var sum_e0 := 0.0
	var sum := 0.0
	for a in ages:
		sum += float(a)
	var hist: Array = []
	hist.resize(12)
	hist.fill(0)
	for a in ages:
		hist[mini(int(a) / 10, 11)] += 1
	print("QA_HIST ", hist)
	var ca: Array = causes.keys()
	ca.sort_custom(func(a, b): return int(causes[a]) > int(causes[b]))
	print("QA_STRESS lives=%d mode=%s mean_age=%.1f mean_e0=%.1f ms_per_life=%d female=%d" % [n_lives, mode, sum / float(maxi(n_lives, 1)), e0_sum / float(maxi(n_lives, 1)), (Time.get_ticks_msec() - t0) / maxi(n_lives, 1), sex_f])
	var top := ""
	for k in ca.slice(0, 12):
		top += "%s:%d; " % [k, causes[k]]
	print("QA_CAUSES ", top)
	print("QA_CRIME crimes=%d arrests=%d kills=%d jail_months=%d maxmoney=%.0f" % [crimes, arrests, kills, jail, maxm])
	var ba: Array = born.keys()
	ba.sort_custom(func(a, b): return int(born[a]) > int(born[b]))
	var bt := ""
	for k in ba.slice(0, 10):
		bt += "%s:%d; " % [k, born[k]]
	print("QA_BORN ", bt)
	get_tree().quit()


func _qa_demo() -> void:
	seed(11)
	await _qa_wait(0.5)
	_birth("RUS")
	await _qa_wait(1.0)
	_qa_decide()
	var guard := 0
	while g.p.age_years() < 15 and not g.over and guard < 20:
		guard += 1
		_advance(12)
		_qa_decide()
		for a in ["study", "friends", "exercise"]:
			if g.p.age_years() >= 6:
				Acts.do_menu(g, a)
	_refresh()
	await _qa_wait(1.0)
	_submit("взломать сайт школы")
	_qa_decide()
	_advance(1)
	_qa_decide()
	_submit("помочь маме по дому")
	await _qa_wait(0.6)
	tabs.current_tab = 1
	_refresh()
	await _qa_wait(1.0)
	var tries := 0
	while g.decisions.is_empty() and tries < 40 and not g.over:
		tries += 1
		_advance(1)
		_qa_decide()
		g.p.ap = 3
		_submit("избить одноклассника")
	if g.decisions.is_empty():
		Justice._caught(g, "избиение", 0.6, null)
	_show_decision()
	_refresh()
	await _qa_wait(2.0)
	_choose(0)
	tabs.current_tab = 0
	_refresh()
	await _qa_wait(2.0)
	tabs.current_tab = 5
	_refresh()
	await _qa_wait(2.0)


func _qa_demo2() -> void:
	seed(5)
	await _qa_wait(0.5)
	_birth("DEU")
	await _qa_wait(0.5)
	_qa_decide()
	var guard := 0
	while g.p.age_years() < 34 and not g.over and guard < 60:
		guard += 1
		for k in 12:
			if g.p.ap > 0 and g.p.age_years() >= 3:
				_qa_actions(g, false)
			g.tick_month()
			_qa_auto(g)
			if g.over:
				break
	if g.over:
		g.over = false
		g.p.alive = true
	g.p.money += g.unit() * 40.0
	Econ.start_biz(g, "software")
	Econ.start_project(g, "game")
	g.p.ap = 4
	Econ.work_project(g)
	_refresh()
	tabs.current_tab = 3
	await _qa_wait(2.0)
	tabs.current_tab = 4
	_refresh()
	await _qa_wait(2.0)
	tabs.current_tab = 2
	_refresh()
	await _qa_wait(2.0)
	_qa_power_tab()
	_refresh()
	await _qa_wait(2.0)
	g.die("несчастный случай")
	_refresh()
	_show_decision()
	await _qa_wait(2.0)
