extends Control
## Экран терминала со списком заказов
var g: Game
var font: Font

func _draw() -> void:
	if g == null: return
	draw_rect(Rect2(0, 0, 900, 587), Color("06130d"))
	draw_string(font, Vector2(40, 74), "ЗАКАЗЫ", HORIZONTAL_ALIGNMENT_LEFT, -1, 46, Color("7dffb8"))
	draw_string(font, Vector2(460, 74), "%d из %d" % [g.done_count(), g.cfg.quota] if g.cfg.quota else "ПОСЛЕДНИЙ", HORIZONTAL_ALIGNMENT_RIGHT, 400, 46, Color("7dffb8"))
	for i in g.orders.size():
		var o: Dictionary = g.orders[i]
		var y := 150.0 + i * 120
		draw_rect(Rect2(34, y - 42, 832, 100), Color("0d2e20") if o.done else Color("0f3a28"))
		draw_string(font, Vector2(60, y), ("✓ " if o.done else "") + Data.PLANTS[o.plant].name, HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color("4f8f70") if o.done else Color("e4fff1"))
		draw_string(font, Vector2(60, y + 40), "нужно: " + Data.TRAITS[o.trait] if o.trait else "без условий", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color("93cdb0"))
		draw_string(font, Vector2(540, y + 18), "%d сом" % o.pay, HORIZONTAL_ALIGNMENT_RIGHT, 300, 38, Color("ffd977"))
