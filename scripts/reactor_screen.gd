extends Control
## Дисплей реактора. Рисуется в отдельном маленьком окне (SubViewport) и выводится на 3D-экран.
var r: Dictionary
var power := true
var time := 0.0
var font: Font

func txt(s: String, x: float, y: float, size_px: int, c: Color, right := false) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	draw_string(font, Vector2(x - (w if right else 0.0), y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, c)

func _draw() -> void:
	if r.is_empty(): return
	var pl = r.plant
	var danger: bool = pl != null and pl.stab < 40
	draw_rect(Rect2(0, 0, 600, 400), Color("120c06") if not power else Color("4a0f10") if danger and int(time * 3) % 2 else Color("07150f"))
	txt("РАЗБИТ" if r.broken else Data.PLANTS[pl.kind].name if pl else "Пусто", 26, 56, 42, Color("d8ffe9"))
	if not pl: txt("Ремонт: 30 сом" if r.broken else "Посадите семя", 26, 110, 30, Color("7fae98")); return
	txt("ГОТОВО" if pl.grow >= 100 and pl.stage == 0 else ["СТАБИЛЬНО", "АНОМАЛИЯ", "УГРОЗА", "ПРОРЫВ"][pl.stage], 576, 52, 25, [Color("6dffb0"), Color("ffe067"), Color("ff9440"), Color("ff4a4a")][pl.stage], true)
	var rows := [["Рост", pl.grow, Color("6dffb0")], ["Здоровье", pl.health, Color("5ab8ff")], ["Стабильность", pl.stab, Color("ff5050") if pl.stab < 40 else Color("ffd84a") if pl.stab < 60 else Color("d79bff")]]
	for k in 3:
		var y := 92.0 + k * 58
		txt(rows[k][0], 26, y + 24, 27, Color("b9d8c9"))
		draw_rect(Rect2(236, y, 260, 30), Color("17352a")); draw_rect(Rect2(236, y, 2.6 * rows[k][1], 30), rows[k][2])
		txt(str(roundi(rows[k][1])), 576, y + 25, 27, Color.WHITE, true)
	txt("Температура", 26, 312, 27, Color("b9d8c9"))
	for z in [[-1.0, -0.72, "b03030"], [-0.72, -0.4, "c79a2a"], [-0.4, 0.4, "2f9e62"], [0.4, 0.72, "c79a2a"], [0.72, 1.0, "b03030"]]: draw_rect(Rect2(236 + (z[0] + 1) * 170, 290, (z[1] - z[0]) * 170, 24), Color(z[2]))
	var nx: float = 236 + (r.temp + 1) * 170
	draw_colored_polygon([Vector2(nx - 13, 276), Vector2(nx + 13, 276), Vector2(nx, 302)], Color.WHITE); draw_rect(Rect2(nx - 2.5, 290, 5, 30), Color.WHITE)
	txt(" · ".join(pl.traits.map(func(x): return Data.TRAITS[x])), 26, 370, 24, Color("9fc4b2"))
	if r.frost > 0: txt("заморозка", 576, 370, 24, Color("a8e4ff"), true)
