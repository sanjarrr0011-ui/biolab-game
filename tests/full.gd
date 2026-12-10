extends SceneTree
## Полный автотест: бот проходит настоящую игру вместе с меню, графикой и звуком.
## Запуск: godot --headless --fixed-fps 30 --path . -s tests/full.gd -- --test
const DT := 1.0 / 30
var m: Node
var bad := 0

func step(inp: Dictionary) -> void:
	if m.screens.note.visible or m.screens.term.visible: m.play()
	m.bot_input = inp; await process_frame

func screen(id: String) -> void:
	for i in 300:
		if m.screens[id].visible: return
		m.bot_input = {}; await process_frame
	bad += 1; printerr("ОШИБКА: не открылся экран ", id)

func act(g: Game, id: String, limit := 25.0) -> bool:
	var pressed := false
	var time := 0.0
	while time < limit and g.over == "":
		time += DT
		var o = null
		for q in g.targets():
			if q.id == id: o = q
		if o == null: return pressed
		var to := Vector2(o.pos.x, o.pos.z)
		var a := atan2(to.x - g.pos.x, to.y - g.pos.y)
		var d := g.pos.distance_to(to)
		var inp := {"dyaw": a - g.yaw, "dpitch": -atan2(1.62 - o.pos.y, d) - g.pitch}
		if g.target and g.target.id == id and d < 2.6:
			if o.long > 0: inp.held = true; inp.use = not pressed; pressed = true
			else: inp.use = true; await step(inp); return true
		else:
			# к шкафчику подходим спереди, к остальному напрямую
			var n = g.path(g.pos, Data.LOCKERS[int(id[-1])].front if id.begins_with("locker") else to)
			if n != null:
				var b: float = atan2(n.x - g.pos.x, n.y - g.pos.y) - a
				inp.move = Vector2(-sin(b), cos(b))
			pressed = false
		var was := g.hold_lock
		await step(inp)
		if o.long > 0 and g.hold_lock and not was: return true
	return false

func idle(g: Game, s: float, inp := {}) -> void:
	while s > 0 and g.over == "": s -= DT; await step(inp)

func play(sd: int, end: String) -> Array:
	m.begin(false); m.play()
	var g: Game = m.g
	var tries := 0
	var lg := ""
	for guard in 9000:
		if g.over == "ending": break
		if g.over:
			lg += " %d:%s" % [g.shift + 1, g.over]
			if g.over != "win": tries += 1
			if tries > 8: break
			await screen("result")
			if g.over == "win": m.labels.r_perks.get_child(sd % 3).pressed.emit()
			else: m.labels.r_btn.pressed.emit()
			await screen("brief"); m.screens.brief.get_meta("main").pressed.emit()
			continue
		var kind: String = g.hold.kind if g.hold else ""
		if g.zero_ready: await act(g, "burn" if end == "burn" else "hatch"); continue
		if kind in ["sample", "mutant"]: await act(g, "hatch"); continue
		var hs := g.mutants.filter(func(m): return m.kind == "hunter")
		if hs:
			var m: Dictionary = hs[0]
			if m.state == "frozen": g.drop(); await act(g, "frozen%d" % g.mutants.find(m)); continue
			if kind != "spray":
				g.drop(); await act(g, "spray"); continue
			if g.spray < 5: await act(g, "spray"); continue
			await step({"dyaw": atan2(m.pos.x - g.pos.x, m.pos.y - g.pos.y) - g.yaw, "dpitch": -g.pitch, "held": m.pos.distance_to(g.pos) < 4}); continue
		if kind == "spray": await act(g, "spray"); continue
		if not g.power: await act(g, "fuse"); continue
		if g.trap and g.trap.full: g.drop(); await act(g, "trapped"); continue
		if g.mutants and not g.trap:
			if kind != "trap": g.drop(); await act(g, "trap")
			else: await step({"use": true, "dyaw": PI - g.yaw, "dpitch": -1.2 - g.pitch})
			continue
		var did := false
		for i in 3:
			var r: Dictionary = g.reactors[i]
			if not r.plant: continue
			if r.plant.grow >= 100: g.drop(); await act(g, "reactor%d" % i); did = true; break
			if r.plant.stab < 50 and g.money >= 15: await act(g, "comp_stab"); await act(g, "reactor%d" % i); did = true; break
			if absf(r.temp) > 0.35: await act(g, ("cold%d" if r.temp > 0 else "heat%d") % i); did = true; break
		if did: continue
		for o in g.orders:
			if o.done or g.reactors.any(func(r): return r.plant and r.plant.kind == o.plant): continue
			for i in 3:
				if g.reactors[i].plant or g.reactors[i].broken: continue
				act(g, "seed_" + o.plant); await act(g, "reactor%d" % i)
				if o.trait: await act(g, "comp_" + o.trait); await act(g, "reactor%d" % i)
				did = true; break
			break
		if not did: await idle(g, 0.5)
	return [g, lg]


func _initialize() -> void:
	m = load("res://scenes/main.tscn").instantiate(); root.add_child(m); run.call_deferred()

func run() -> void:
	await process_frame
	for q in [[0, "burn"], [1, "deliver"], [2, "burn"]]:
		var r: Array = await play(q[0], q[1])
		await screen("result")
		print(m.labels.r_title.text, " | ", r[1], " | узлов ", root.get_tree().get_node_count())
		if r[0].over != "ending": bad += 1
		m.labels.r_btn.pressed.emit(); await screen("menu")
	print("ИТОГ полного теста: ошибок ", bad); quit(bad)
