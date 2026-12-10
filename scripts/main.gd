extends Node
## ГЛАВНЫЙ СКРИПТ: меню, управление, сообщения и сохранение. Связывает логику, графику и звук.
var SAVE := "user://test.cfg" if "--test" in OS.get_cmdline_user_args() else "user://save.cfg"
const INK := Color("e6f4ec")
const MINT := Color("7dffb8")
const AMBER := Color("ffce6b")

var g: Game
var mode := "menu"        # menu, play, term, pause
var world: Node3D
var sound := Sound.new()
var ui := CanvasLayer.new()
var hud := Control.new()
var draw: Control
var labels := {}
var screens := {}
var says: Array = []
var press := {}           # что нажали в этом кадре
var look := Vector2.ZERO
var stick := Vector2.ZERO
var stick_id := -1
var stick_from := Vector2.ZERO
var look_id := -1
var use_held := false
var back_to := "menu"
var slow := 0.0
var theme_ := Theme.new()
var font: Font = load("res://fonts/main.tres")
var title: Font = load("res://fonts/title.tres")
var touch := false
var testing := "--test" in OS.get_cmdline_user_args()
var bot_input := {}
var cfg := ConfigFile.new()
var opt := {"scare": 1, "loud": true, "bob": true, "volume": 0.8, "sens": 1.0, "marker": true, "quality": 3}

func _ready() -> void:
	touch = DisplayServer.is_touchscreen_available() and (OS.has_feature("web_android") or OS.has_feature("web_ios") or OS.has_feature("mobile")) or "--touch" in OS.get_cmdline_user_args()
	cfg.load(SAVE)
	for k in opt: opt[k] = cfg.get_value("opt", k, opt[k])
	world = load("res://scenes/lab.tscn").instantiate()
	new_game(); add_child(world); add_child(sound); add_child(ui)
	if not OS.has_feature("web"): world.set_quality(opt.quality)
	_theme(); _build_hud(); _build_screens(); apply_options(); menu()

# ---------------- игра ----------------
func new_game() -> void:
	g = Game.new(); g.scare = opt.scare; g.event.connect(on_event); world.g = g
	world.cache.erase("")
	if draw: draw.g = g

func menu() -> void:
	mode = "menu"; new_game(); g.start_shift(2)
	for i in 3: g.reactors[i].plant = {"kind": ["edel", "zero", "moss"][i], "grow": 92.0, "health": 100.0, "stab": 55.0 if i == 1 else 90.0, "stage": 1 if i == 1 else 0, "traits": [], "mult": 1.0, "food": 0.0, "cat": 0.0}
	world.fire = 0.0; world.flames.emitting = false
	var sh: int = cfg.get_value("save", "shift", 0)
	labels.cont.visible = sh > 0; labels.cont.text = "Продолжить: смена %d" % (sh + 1)
	var ends: Array = cfg.get_value("save", "ends", [])
	labels.ends.text = "Открыто концовок: %d из 2" % ends.size() if ends else ""
	open("menu")

func begin(from_save: bool) -> void:
	new_game()
	if from_save: g.money = cfg.get_value("save", "money", 60); g.notes = cfg.get_value("save", "notes", []).duplicate(); g.perks = cfg.get_value("save", "perks", []).duplicate(); g.start_shift(cfg.get_value("save", "shift", 0))
	brief()

func brief() -> void:
	mode = "pause"; says.clear(); draw_says()
	labels.b_title.text = "Смена %d из %d" % [g.shift + 1, Data.SHIFTS.size()]; labels.b_text.text = g.cfg.intro; labels.b_orders.text = orders_text()
	labels.b_goal.text = "Выполните %d заказа из %d и доживите до утра." % [g.cfg.quota, g.orders.size()] if g.cfg.quota else "Вырастите «Образец 0» и решите, что с ним делать."
	open("brief")

func orders_text() -> String:
	var s := ""
	for o in g.orders: s += "%s%s%s   [color=#ffce6b]%d сом[/color]\n" % ["✓ " if o.done else "• ", Data.PLANTS[o.plant].name, " + свойство «%s»" % Data.TRAITS[o.trait] if o.trait else "", o.pay]
	return s.strip_edges()

func play() -> void:
	mode = "play"; open(""); press.clear(); look = Vector2.ZERO
	if not touch and not testing: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func pause() -> void: if mode == "play" and not g.over: mode = "pause"; open("pause")

func open(id: String) -> void:
	for k in screens: screens[k].visible = k == id
	hud.visible = id == ""
	if not id: return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; stick = Vector2.ZERO; stick_id = -1; look_id = -1; use_held = false
	var b: Button = screens[id].get_meta("main")
	if b and not touch: b.grab_focus()

func terminal() -> void:
	mode = "term"; labels.t_orders.text = orders_text()
	var s := ""
	for i in g.notes: s += "[color=#7dffb8]%s.[/color] %s\n\n" % [Data.NOTES[i].title, Data.NOTES[i].text]
	labels.t_notes.text = s.strip_edges() if s else "Записок пока нет. Осмотритесь: прежний лаборант что-то оставил."
	labels.t_night.visible = g.phase == "day"; open("term")

func result(head: String, text: String, button: String, act: Callable, perks := {}) -> void:
	mode = "pause"; labels.r_title.text = head; labels.r_text.text = text; labels.r_btn.text = button
	for c in labels.r_btn.pressed.get_connections(): labels.r_btn.pressed.disconnect(c.callable)
	labels.r_btn.pressed.connect(act); labels.r_btn.visible = perks.is_empty()
	for c in labels.r_perks.get_children(): c.free()
	for id in perks:
		var b := button_(labels.r_perks, "%s\n%s" % perks[id], func(): g.perks.append(id); store(); act.call())
		b.custom_minimum_size = Vector2(440, 68)
	open("result")
	if perks and not touch: labels.r_perks.get_child(0).grab_focus()

func store() -> void:
	cfg.set_value("save", "shift", g.shift + 1); cfg.set_value("save", "money", g.money); cfg.set_value("save", "notes", g.notes); cfg.set_value("save", "perks", g.perks); cfg.save(SAVE)

func on_event(type: String, i: Dictionary) -> void:
	if not draw: return
	world.on_event(type, i)
	if mode != "menu": sound.on_event(type, i)
	match type:
		"say":
			if says and says[0][0] == i.text: says[0][2] = 5.5; return
			says.push_front([i.text, i.kind, 5.5]); says.resize(mini(3, says.size())); draw_says()
		"terminal": terminal()
		"note": mode = "pause"; labels.n_title.text = Data.NOTES[i.n].title; labels.n_text.text = Data.NOTES[i.n].text; open("note")
		"breach", "freeze": slow = 0.9
		"dead": later(2.2, func(): result("Вы потеряли сознание", "Хищник оказался быстрее. Смена начнётся заново.\n\nФонарь отгоняет его за полторы секунды. Холод замораживает. В шкафчике он вас не найдёт, если задержать дыхание.", "Начать смену заново", func(): g.retry(); brief()))
		"dawn": dawn.call_deferred()
		"ending":
			var ends: Array = cfg.get_value("save", "ends", []).duplicate()
			if not i.how in ends: ends.append(i.how)
			cfg.set_value("save", "ends", ends); cfg.set_value("save", "shift", 0); cfg.save(SAVE)
			if i.how == "burn": later(3.2, func(): result("Концовка: Пепел", "Огонь прошёл по трубам быстрее, чем вы успели передумать. На поверхности светало. «Образец 0» до последнего звал вас по имени, хотя вы его никогда не называли.\n\nТерминал прислал одно слово: «Жаль».", "В главное меню", menu))
			else: later(1.8, func(): result("Концовка: Доставка", "Шлюз закрылся. На счёт пришло 2000 сом, всего у вас %d.\n\nУтром на терминале ждало новое письмо: «Отличная работа. Мы ищем нового лаборанта. Прежний уволился без предупреждения»." % g.money, "В главное меню", menu))

func later(sec: float, f: Callable) -> void:
	var was := g
	get_tree().create_timer(sec, true, false, true).timeout.connect(func(): if g == was and g.over: f.call())

func dawn() -> void:
	var r := g.report
	var s := "Заказы: %d%s\nЗаработано: %d сом" % [r.done, " из %d нужных" % r.quota if r.quota else "", r.earned]
	if r.fine: s += "\nШтраф за сбежавших: −%d сом" % r.fine
	if r.kept: s += "\nУдержаны мутанты: +%d сом" % (r.kept * 50)
	if g.over == "win":
		s += "\nОценка: %s\n\nВыберите одно улучшение:" % ["", "★☆☆ смена пройдена", "★★☆ хорошая работа", "★★★ идеальная смена"][r.stars]
		store(); result("06:00. Смена окончена", s, "", func(): g.next_shift(); brief(), Data.PERKS[g.shift])
	else: result("Куратор недоволен", s + ("\n\nК утру «Образец 0» не созрел. Сажайте его сразу и следите за температурой." if g.cfg.final else "\n\nНе хватило выполненных заказов. Сажайте сразу в три реактора."), "Начать смену заново", func(): g.retry(); brief())

func _process(raw: float) -> void:
	slow = maxf(0, slow - raw)
	var dt := minf(raw, 0.05) * (0.3 if slow > 0 else 1.0) # замедление при прорыве
	if mode in ["play", "term"]:
		g.update(dt, read_input() if mode == "play" else {})
		if mode == "term" and (g.over or g.mutants.any(func(m): return m.state == "charge")): play()
		if mode == "play": world.adapt(raw)
	world.menu = mode == "menu"; world.render(dt); sound.tick(g, dt, not mode in ["play", "term"])
	if mode != "menu": update_hud(raw)

# ---------------- управление ----------------
func key(k: Key) -> bool: return Input.is_physical_key_pressed(k)

func read_input() -> Dictionary:
	if testing: return bot_input # автотест играет вместо человека
	var mv := stick + Vector2(float(key(KEY_D) or key(KEY_RIGHT)) - float(key(KEY_A) or key(KEY_LEFT)), float(key(KEY_W) or key(KEY_UP)) - float(key(KEY_S) or key(KEY_DOWN)))
	var i := press.duplicate()
	i.move = mv; i.run = key(KEY_SHIFT) or stick.length() > 0.96 or (touch and g.hidden >= 0 and use_held)
	i.held = key(KEY_E) or use_held or (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	i.dyaw = -look.x; i.dpitch = -look.y
	world.sway = (world.sway + Vector2(-look.x, look.y) * 0.12).limit_length(0.05)
	press.clear(); look = Vector2.ZERO; return i

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		var k: Key = e.physical_keycode
		if mode == "play":
			match k:
				KEY_E: press.use = true
				KEY_Q: press.drop = true
				KEY_F: press.light = true
				KEY_T: press.fast = true
				KEY_ESCAPE, KEY_P: pause()
		elif k in [KEY_ESCAPE, KEY_E] and (screens.term.visible or screens.note.visible or (screens.pause.visible and k == KEY_ESCAPE)): play()
	if mode != "play" or touch: return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: look += e.relative * 0.0022 * opt.sens
	if e is InputEventMouseButton and e.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; return
		if e.button_index == MOUSE_BUTTON_LEFT: press.use = true
		if e.button_index == MOUSE_BUTTON_RIGHT: press.light = true

func _input(e: InputEvent) -> void: # сенсорный экран: слева джойстик, справа обзор и кнопки
	if not touch or mode != "play": return
	if e is InputEventScreenTouch:
		if not e.pressed:
			if e.index == stick_id: stick_id = -1; stick = Vector2.ZERO
			if e.index == look_id: look_id = -1
			if use_held and e.index == get_meta("use_id", -1): use_held = false
			return
		for b in labels.touch:
			if b[0].get_global_rect().grow(6).has_point(e.position):
				if b[1] == "pause": pause()
				else: press[b[1]] = true
				if b[1] == "use": use_held = true; set_meta("use_id", e.index)
				return
		if e.position.x < hud.size.x * 0.42: stick_id = e.index; stick_from = e.position
		else: look_id = e.index
	if e is InputEventScreenDrag:
		if e.index == stick_id: stick = ((e.position - stick_from) / 60.0).limit_length(1) * Vector2(1, -1)
		elif e.index == look_id: look += e.relative * 0.005 * opt.sens

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and draw and not testing: pause()

# ---------------- экран ----------------
func update_hud(dt: float) -> void:
	var cnt := says.size()
	for s in says: s[2] -= dt
	says = says.filter(func(s): return s[2] > 0)
	if says.size() != cnt: draw_says()
	labels.goal.text = g.goal()
	var tg = g.target
	var h := ""
	if tg: h = ("" if touch else "[color=#7dffb8][E][/color] " if tg.long == 0 else "[color=#ffce6b]Держите [E][/color] ") + tg.label.replace("\n+", "\n[color=#8dffb4]+").replace("\n−", "[/color]\n[color=#ff9a8c]−") + ("[/color]" if "\n−" in tg.label else "")
	if g.hidden >= 0: h += "\n[color=#8ecbff]%s[/color] задержать дыхание" % ("Держите кнопку" if touch else "Держите [Shift]")
	elif not tg and g.hold and not touch: h = {"trap": "[color=#7dffb8][E][/color] поставить ловушку", "spray": "[color=#7dffb8]Держите [E][/color] морозить"}.get(g.hold.kind, "")
	labels.hint.text = "[center]" + h + "[/center]"; labels.hint_box.visible = h != "" and not g.over; labels.hint_box.reset_size(); labels.hint_box.position = Vector2(hud.size.x / 2 - labels.hint_box.size.x / 2, hud.size.y / 2 + 72)
	labels.hand.text = "В руках: " + g.hold_name() if g.hold else ""
	var mins := int((8 + g.t / g.cfg.day * 14) * 60) if g.phase == "day" else int((22 + g.t / g.cfg.night * 8) * 60)
	labels.clock.text = "%02d:%02d%s" % [(mins / 60) % 24, mins % 60 / 10 * 10, "  ×4" if g.fast else ""]
	labels.money.text = "%d сом" % g.money; labels.ord.text = "Заказы %d из %d" % [g.done_count(), g.cfg.quota] if g.cfg.quota else "Последняя смена"
	labels.keys.visible = not touch and g.shift == 0 and g.phase == "day" and g.t < 45

func draw_says() -> void:
	var s := ""
	for i in range(says.size() - 1, -1, -1): s += "[color=%s]%s[/color]\n" % [{"warn": "#ffce6b", "bad": "#ff6a5c", "good": "#7dffb8"}.get(says[i][1], "#e6f4ec"), says[i][0]]
	labels.say.text = "[center]" + s.strip_edges() + "[/center]"

func box(c: Color, border := Color.TRANSPARENT, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c; s.set_corner_radius_all(6); s.content_margin_left = pad + 4; s.content_margin_right = pad + 4; s.content_margin_top = pad * 0.6; s.content_margin_bottom = pad * 0.6; s.border_color = border; s.set_border_width_all(1 if border.a > 0 else 0); return s

func _theme() -> void:
	theme_.default_font = font; theme_.default_font_size = 18
	theme_.set_stylebox("normal", "Button", box(Color(0.06, 0.16, 0.11, 0.85), Color(0.49, 1, 0.72, 0.3))); theme_.set_stylebox("hover", "Button", box(Color(0.12, 0.3, 0.21, 0.95), MINT)); theme_.set_stylebox("pressed", "Button", box(Color(0.2, 0.45, 0.32), MINT))
	var f := box(Color.TRANSPARENT, AMBER); f.set_border_width_all(2); theme_.set_stylebox("focus", "Button", f)
	for k in ["normal", "hover", "pressed", "hover_pressed"]: theme_.set_stylebox(k, "CheckButton", StyleBoxEmpty.new())
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]: theme_.set_color(k, "CheckButton", INK)
	theme_.set_color("font_color", "Label", INK); theme_.set_color("default_color", "RichTextLabel", INK); theme_.set_color("font_color", "Button", INK)
	for k in ["normal", "bold"]: theme_.set_font(k + "_font", "RichTextLabel", font)
	theme_.set_font_size("normal_font_size", "RichTextLabel", 18)

func label(parent: Node, text := "", size := 18, f: Font = null, c := INK) -> Label:
	var l := Label.new()
	l.text = text; l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", c); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if f: l.add_theme_font_override("font", f)
	parent.add_child(l); return l

func rich(parent: Node) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true; l.fit_content = true; l.scroll_active = false; l.mouse_filter = Control.MOUSE_FILTER_IGNORE; parent.add_child(l); return l

func button_(parent: Node, text: String, act: Callable, main := false) -> Button:
	var b := Button.new()
	b.text = text; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(320, 50); b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if main:
		b.add_theme_stylebox_override("normal", box(MINT)); b.add_theme_stylebox_override("hover", box(Color("a9ffd0")))
		for k in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]: b.add_theme_color_override(k, Color("062115"))
	if act.is_valid(): b.pressed.connect(act)
	b.pressed.connect(func(): sound.play("click")); parent.add_child(b); return b

func shade(l: Control) -> void: l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7)); l.add_theme_constant_override("outline_size", 6)

func _build_hud() -> void:
	hud.theme = theme_; hud.set_anchors_preset(Control.PRESET_FULL_RECT); hud.mouse_filter = Control.MOUSE_FILTER_IGNORE; ui.add_child(hud)
	draw = Control.new(); draw.set_script(load("res://scripts/hud.gd")); draw.set_anchors_preset(Control.PRESET_FULL_RECT); draw.mouse_filter = Control.MOUSE_FILTER_IGNORE; draw.font = font; draw.cam = world.cam; draw.g = g; draw.touch = touch; hud.add_child(draw)
	labels.goal = label(hud, "", 20); labels.goal.position = Vector2(24, 18); labels.goal.size = Vector2(420, 60); shade(labels.goal)
	var st := VBoxContainer.new(); st.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT); st.offset_left = -284; st.offset_right = -24; st.offset_top = 12; st.add_theme_constant_override("separation", -2); hud.add_child(st)
	labels.clock = label(st, "", 28, title); labels.money = label(st, "", 20, null, AMBER); labels.ord = label(st, "", 16)
	for k in ["clock", "money", "ord"]: labels[k].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; shade(labels[k])
	labels.hint_box = PanelContainer.new(); labels.hint_box.add_theme_stylebox_override("panel", box(Color(0.02, 0.05, 0.035, 0.78))); labels.hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; hud.add_child(labels.hint_box)
	labels.hint = rich(labels.hint_box); labels.hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	labels.say = rich(hud); labels.say.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM); labels.say.offset_left = -380; labels.say.offset_right = 380; labels.say.offset_top = -170; labels.say.offset_bottom = -70; labels.say.grow_vertical = Control.GROW_DIRECTION_BEGIN; labels.say.add_theme_font_size_override("normal_font_size", 20); shade(labels.say)
	labels.hand = label(hud); labels.hand.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT); labels.hand.offset_left = -520; labels.hand.offset_right = -24; labels.hand.offset_top = -46; labels.hand.offset_bottom = -16; labels.hand.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; shade(labels.hand)
	labels.keys = label(hud, "WASD идти   Мышь смотреть   E взять   Q убрать   F фонарь   Shift бежать   T ускорить время", 16); labels.keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); labels.keys.offset_top = -40; labels.keys.offset_bottom = -12; labels.keys.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; shade(labels.keys)
	labels.touch = []
	if not touch: return
	for q in [["Взять", "use", 104, Vector2(-150, -200)], ["Фонарь", "light", 76, Vector2(-250, -150)], ["Убрать", "drop", 76, Vector2(-246, -240)], ["×4", "fast", 64, Vector2(-126, -286)], ["II", "pause", 56, Vector2(-84, 110)]]:
		var b := Panel.new()
		var s := box(Color(0.04, 0.13, 0.09, 0.6), Color(0.49, 1, 0.72, 0.45)); s.set_corner_radius_all(q[2] / 2); b.add_theme_stylebox_override("panel", s); b.mouse_filter = Control.MOUSE_FILTER_IGNORE; hud.add_child(b)
		b.set_anchors_preset(Control.PRESET_TOP_RIGHT if q[1] == "pause" else Control.PRESET_BOTTOM_RIGHT); b.offset_left = q[3].x; b.offset_top = q[3].y; b.offset_right = q[3].x + q[2]; b.offset_bottom = q[3].y + q[2]
		var l := label(b, q[0], 17); l.set_anchors_preset(Control.PRESET_FULL_RECT); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.autowrap_mode = TextServer.AUTOWRAP_OFF; labels.touch.append([b, q[1]])

func screen(id: String, width := 600.0) -> VBoxContainer:
	var bg := TextureRect.new()
	var gt := GradientTexture2D.new(); gt.gradient = Gradient.new(); gt.gradient.set_color(0, Color(0.015, 0.04, 0.027, 0.96)); gt.gradient.set_color(1, Color(0.015, 0.04, 0.027, 0.12 if id == "menu" else 0.55)); gt.gradient.add_point(0.42, Color(0.015, 0.04, 0.027, 0.8 if id == "menu" else 0.92)); bg.texture = gt; bg.theme = theme_
	bg.set_anchors_preset(Control.PRESET_FULL_RECT); bg.stretch_mode = TextureRect.STRETCH_SCALE; bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; bg.mouse_filter = Control.MOUSE_FILTER_STOP; ui.add_child(bg)
	var sc := ScrollContainer.new(); sc.set_anchors_preset(Control.PRESET_FULL_RECT); sc.offset_left = 72; sc.offset_top = 24; sc.offset_bottom = -24; sc.offset_right = -24; sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; bg.add_child(sc)
	var v := VBoxContainer.new(); v.custom_minimum_size.x = width; v.size_flags_vertical = Control.SIZE_EXPAND_FILL; v.alignment = BoxContainer.ALIGNMENT_CENTER; v.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; v.add_theme_constant_override("separation", 12); sc.add_child(v)
	screens[id] = bg; bg.set_meta("main", null); return v

func gap(v: Node, h := 8) -> void: var c := Control.new(); c.custom_minimum_size.y = h; v.add_child(c)
func main_btn(id: String, v: Node, text: String, act: Callable) -> Button: var b := button_(v, text, act, true); screens[id].set_meta("main", b); return b

func _build_screens() -> void:
	var v := screen("menu", 640)
	label(v, "Лаборатория биосинтеза", 50, title); label(v, "Выращивайте образцы на заказ. Чем дороже образец, тем он нестабильнее. Ночью придётся разбираться с тем, что вырвалось.").custom_minimum_size.x = 520; gap(v)
	main_btn("menu", v, "Новая игра", begin.bind(false)); labels.cont = button_(v, "", begin.bind(true)); button_(v, "Как играть", open.bind("help")); button_(v, "Настройки", func(): back_to = "menu"; open("settings"))
	if not OS.has_feature("web"): button_(v, "Выйти", get_tree().quit)
	labels.ends = label(v, "", 16, null, AMBER)
	v = screen("help", 720); label(v, "Как играть", 34, title)
	var r := rich(v)
	r.text = ("Слева водите пальцем, чтобы идти. Справа, чтобы смотреть. Жёлтая метка показывает, куда идти.\n\n" if touch else "[color=#7dffb8]W A S D[/color]  идти     [color=#7dffb8]Мышь[/color]  смотреть     [color=#7dffb8]Shift[/color]  бежать\n[color=#7dffb8]E[/color] или левая кнопка мыши  взять, посадить, нажать\n[color=#7dffb8]Q[/color]  убрать предмет     [color=#7dffb8]F[/color]  фонарь     [color=#7dffb8]T[/color]  ускорить время днём     [color=#7dffb8]Esc[/color]  пауза\n\nЖёлтая метка показывает, куда идти.\n\n") + "[color=#ffce6b]Днём[/color]\n1. Возьмите семя со стола и посадите в реактор.\n2. Держите стрелку температуры в зелёной зоне кнопками «Холод» и «Тепло».\n3. Соберите готовый образец и отнесите в шлюз сдачи.\n\n[color=#ffce6b]Ночью[/color]\nСледите за стабильностью. Ниже 40 образец бьётся в стекло, ниже 15 вырывается.\n[color=#b8ff6a]Шнырь[/color] боится людей. Поставьте ловушку и отойдите.\n[color=#ff6a5c]Хищник[/color] боится света и холода. Нет ни того, ни другого? Спрячьтесь в шкафчик и задержите дыхание."
	main_btn("help", v, "Понятно", open.bind("menu"))
	v = screen("settings", 620); label(v, "Настройки", 34, title)
	slider(v, "Пугающие видения: нет, иногда, часто", "scare", 0, 2, 1); slider(v, "Громкость", "volume", 0, 1, 0.05); slider(v, "Скорость обзора", "sens", 0.3, 2.5, 0.1)
	if not OS.has_feature("web"): slider(v, "Качество графики", "quality", 0, 3, 1)
	for q in [["Громкие резкие звуки", "loud"], ["Покачивание камеры", "bob"], ["Метка, куда идти", "marker"]]:
		var c := CheckButton.new(); c.text = q[0]; c.button_pressed = opt[q[1]]; c.custom_minimum_size = Vector2(620, 46); c.toggled.connect(func(on): opt[q[1]] = on; apply_options()); v.add_child(c)
	main_btn("settings", v, "Назад", func(): open(back_to))
	v = screen("brief"); labels.b_title = label(v, "", 34, title); labels.b_text = label(v); gap(v); labels.b_orders = rich(v); labels.b_goal = label(v, "", 18, null, MINT); gap(v); main_btn("brief", v, "Начать смену", play)
	v = screen("term", 680); label(v, "Терминал", 34, title); label(v, "Время идёт, пока вы читаете.", 16); labels.t_orders = rich(v); gap(v); label(v, "Записки", 20, null, MINT); labels.t_notes = rich(v); gap(v); main_btn("term", v, "Вернуться", play); labels.t_night = button_(v, "Начать ночь сейчас", func(): g.start_night(); play())
	v = screen("note"); labels.n_title = label(v, "", 30, title, AMBER); labels.n_text = label(v, "", 22); gap(v); main_btn("note", v, "Убрать", play)
	v = screen("pause"); label(v, "Пауза", 34, title); main_btn("pause", v, "Продолжить", play); button_(v, "Настройки", func(): back_to = "pause"; open("settings")); button_(v, "Начать смену заново", func(): g.retry(); brief()); button_(v, "Выйти в меню", func(): menu())
	v = screen("result", 660); labels.r_title = label(v, "", 34, title); labels.r_text = label(v); labels.r_perks = VBoxContainer.new(); labels.r_perks.add_theme_constant_override("separation", 10); v.add_child(labels.r_perks); gap(v); labels.r_btn = main_btn("result", v, "", Callable())

func slider(v: Node, text: String, k: String, a: float, b: float, st: float) -> void:
	var h := HBoxContainer.new(); h.custom_minimum_size = Vector2(620, 44); v.add_child(h)
	var l := label(h, text); l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var s := HSlider.new(); s.min_value = a; s.max_value = b; s.step = st; s.value = opt[k]; s.custom_minimum_size.x = 190; s.size_flags_vertical = Control.SIZE_SHRINK_CENTER; h.add_child(s)
	s.value_changed.connect(func(x): opt[k] = int(x) if st == 1 else x; apply_options(); if k == "quality": world.set_quality(int(x)))

func apply_options() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, opt.volume))); sound.loud = opt.loud; world.bob_on = opt.bob; draw.marker = opt.marker; g.scare = opt.scare
	for k in opt: cfg.set_value("opt", k, opt[k])
	cfg.save(SAVE)
