extends Control
## Рисует прицел, метку цели, круг удержания, шкалы и датчик движения
var g: Game
var cam: Camera3D
var font: Font
var marker := true
var touch := false
var t := 0.0

func _process(dt: float) -> void: t += dt; queue_redraw()

func _draw() -> void:
	if g == null or g.over: return
	var c := size / 2
	var tg = g.target
	draw_circle(c, 5 if tg else 3, Color("7dffb8") if tg else Color(1, 1, 1, 0.6), true, -1, true)
	if tg and tg.long > 0 and g.hold_t > 0: draw_arc(c, 24, -PI / 2, -PI / 2 + TAU * g.hold_t / tg.long, 40, Color("ffce6b"), 6, true)
	if marker and g.goal_pos != Vector3.INF and g.hidden < 0: _marker(c)
	var bars := []
	if g.hp < 99: bars.append(["Здоровье", g.hp, Color("ff6a5c")])
	if g.tox > 8: bars.append(["Отравление", g.tox, Color("d8e04a")])
	if g.light or g.batt < 99: bars.append(["Фонарь", g.batt, Color("ffe9b8")])
	if g.stam < 99: bars.append(["Дыхание" if g.hidden >= 0 else "Силы", g.stam, Color("8ecbff")])
	if g.hold and g.hold.kind == "spray": bars.append(["Холод", g.spray, Color("a8e4ff")])
	for i in bars.size():
		var p := Vector2(24, 120 + i * 34) if touch else Vector2(24, size.y - 30 - (bars.size() - i) * 34)
		draw_string_outline(font, p, bars[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.6)); draw_string(font, p, bars[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		draw_rect(Rect2(p + Vector2(0, 7), Vector2(160, 6)), Color(1, 1, 1, 0.18)); draw_rect(Rect2(p + Vector2(0, 7), Vector2(1.6 * bars[i][1], 6)), bars[i][2])
	if g.has("radar") and g.mutants: _radar()

func _marker(c: Vector2) -> void: # ромб над нужным предметом; если он сбоку — стрелка у края экрана
	var d := cam.global_position.distance_to(g.goal_pos)
	if d < 1.5: return
	var p := cam.unproject_position(g.goal_pos + Vector3(0, 0.32, 0))
	var back := cam.is_position_behind(g.goal_pos)
	var in_view := not back and Rect2(Vector2(40, 90), size - Vector2(80, 180)).has_point(p)
	var col := Color("ffce6b")
	if in_view:
		p.y += sin(t * 4) * 5
		draw_colored_polygon([p + Vector2(0, 11), p + Vector2(9, 0), p + Vector2(0, -11), p + Vector2(-9, 0)], col)
		draw_string_outline(font, p + Vector2(-40, -18), "%d м" % ceili(d), HORIZONTAL_ALIGNMENT_CENTER, 80, 15, 5, Color(0, 0, 0, 0.6)); draw_string(font, p + Vector2(-40, -18), "%d м" % ceili(d), HORIZONTAL_ALIGNMENT_CENTER, 80, 15, col); return
	var a := wrapf(atan2(g.goal_pos.x - g.pos.x, g.goal_pos.z - g.pos.y) - g.yaw, -PI, PI) # минус — цель справа
	var v := Vector2(-sin(a), -cos(a) * 0.6).normalized()
	var q := c + v * minf(size.x, size.y) * 0.36
	draw_colored_polygon([q + v * 16, q + v.orthogonal() * 11 - v * 8, q - v.orthogonal() * 11 - v * 8], col)

func _radar() -> void:
	var c := Vector2(size.x - 92, 190)
	draw_circle(c, 62, Color(0.02, 0.08, 0.05, 0.75)); draw_arc(c, 62, 0, TAU, 48, Color("3f8f68"), 2, true); draw_arc(c, 31, 0, TAU, 32, Color(0.25, 0.56, 0.41, 0.5), 1, true); draw_circle(c, 3, Color.WHITE)
	for m in g.mutants:
		var d: Vector2 = m.pos - g.pos
		var a := wrapf(atan2(d.x, d.y) - g.yaw, -PI, PI)
		draw_circle(c + Vector2(-sin(a), -cos(a)) * minf(56, d.length() * 6), 5 + sin(t * 8) * 1.5, Color("ff5a4a") if m.kind == "hunter" else Color("b8ff6a"))
