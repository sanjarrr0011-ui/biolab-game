extends SceneTree
## Автотест: бот играет без графики и проверяет, что все смены и обе концовки проходимы.
## Запуск: godot --headless --path . -s tests/logic.gd
const DT := 1.0 / 30
var bad := 0

func check(ok: bool, what: String) -> void:
	if not ok: bad += 1; printerr("ОШИБКА: ", what)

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
			else: inp.use = true; g.update(DT, inp); return true
		else:
			# к шкафчику подходим спереди, к остальному напрямую
			var n = g.path(g.pos, Data.LOCKERS[int(id[-1])].front if id.begins_with("locker") else to)
			if n != null:
				var b: float = atan2(n.x - g.pos.x, n.y - g.pos.y) - a
				inp.move = Vector2(-sin(b), cos(b))
			pressed = false
		var was := g.hold_lock
		g.update(DT, inp)
		if o.long > 0 and g.hold_lock and not was: return true
	return false

func idle(g: Game, s: float, inp := {}) -> void:
	while s > 0 and g.over == "": s -= DT; g.update(DT, inp)

func play(sd: int, end: String) -> Array:
	var g := Game.new(sd)
	var tries := 0
	var lg := ""
	for guard in 9000:
		if g.over == "ending": break
		if g.over:
			lg += " %d:%s" % [g.shift + 1, g.over]
			if g.over == "win": g.perks.append(Data.PERKS[g.shift].keys()[sd % 3]); g.next_shift()
			else:
				tries += 1
				if tries > 8: break
				g.retry()
			continue
		var kind: String = g.hold.kind if g.hold else ""
		if g.zero_ready: act(g, "burn" if end == "burn" else "hatch"); continue
		if kind in ["sample", "mutant"]: act(g, "hatch"); continue
		var hs := g.mutants.filter(func(m): return m.kind == "hunter")
		if hs:
			var m: Dictionary = hs[0]
			if m.state == "frozen": g.drop(); act(g, "frozen%d" % g.mutants.find(m)); continue
			if kind != "spray":
				g.drop(); act(g, "spray"); continue
			if g.spray < 5: act(g, "spray"); continue
			g.update(DT, {"dyaw": atan2(m.pos.x - g.pos.x, m.pos.y - g.pos.y) - g.yaw, "dpitch": -g.pitch, "held": m.pos.distance_to(g.pos) < 4}); continue
		if kind == "spray": act(g, "spray"); continue
		if not g.power: act(g, "fuse"); continue
		if g.trap and g.trap.full: g.drop(); act(g, "trapped"); continue
		if g.mutants and not g.trap:
			if kind != "trap": g.drop(); act(g, "trap")
			else: g.update(DT, {"use": true, "dyaw": PI - g.yaw, "dpitch": -1.2 - g.pitch})
			continue
		var did := false
		for i in 3:
			var r: Dictionary = g.reactors[i]
			if not r.plant: continue
			if r.plant.grow >= 100: g.drop(); act(g, "reactor%d" % i); did = true; break
			if r.plant.stab < 50 and g.money >= 15: act(g, "comp_stab"); act(g, "reactor%d" % i); did = true; break
			if absf(r.temp) > 0.35: act(g, ("cold%d" if r.temp > 0 else "heat%d") % i); did = true; break
		if did: continue
		for o in g.orders:
			if o.done or g.reactors.any(func(r): return r.plant and r.plant.kind == o.plant): continue
			for i in 3:
				if g.reactors[i].plant or g.reactors[i].broken: continue
				act(g, "seed_" + o.plant); act(g, "reactor%d" % i)
				if o.trait: act(g, "comp_" + o.trait); act(g, "reactor%d" % i)
				did = true; break
			break
		if not did: idle(g, 0.5)
	return [g, lg]

func _init() -> void:
	for s in 3:
		var g := Game.new(1)
		g.start_shift(s); g.zero_ready = s == 2
		for h in Data.HIDES: check(g.path(Vector2(0, -2), h) != null, "укрытие %s" % h)
		for o in g.targets():
			var q := Game.new(1)
			q.start_shift(s); q.zero_ready = s == 2
			check(act(q, o.id), "смена %d: не достать %s" % [s + 1, o.id])
	print("предметы проверены")
	var g := Game.new(1); idle(g, 400); check(g.over == "quota", "бездействие не выигрывает")
	g = Game.new(2); g.hold = {"kind": "seed", "id": "mint"}; g.use("reactor0")
	for i in 5: g.hold = {"kind": "comp", "id": "cat"}; g.use("reactor0")
	idle(g, 12); check(g.reactors[0].broken and g.mutants.size() == 1, "прорыв")
	g = Game.new(3); g.spawn("hunter", Vector2(0, -8), ""); idle(g, 120); check(g.over == "dead", "хищник опасен")
	g = Game.new(3); g.pos = Vector2(3, 1.5); g.yaw = PI; g.light = true; g.spawn("hunter", Vector2(3, -3.5), ""); g.mutants[0].state = "stalk"; idle(g, 2); check(g.mutants[0].state == "retreat", "фонарь отгоняет")
	for hold_breath in [true, false]: # шкафчик: с задержкой дыхания не находит, без неё находит
		g = Game.new(5); g.use("locker0"); g.spawn("hunter", Vector2(0, -2), ""); g.mutants[0].state = "stalk"
		var time := 0.0
		while time < 12 and g.mutants[0].state != "retreat":
			time += DT; g.update(DT, {"run": hold_breath and g.mutants[0].sniff > 0})
		check((g.hp > 90) == hold_breath, "шкафчик, дыхание %s: hp %d" % [hold_breath, g.hp])
	var ok := 0
	for s in range(1, 13):
		var end := "burn" if s % 2 else "deliver"
		var r := play(s, end)
		if r[0].ending == end: ok += 1
		print(s, " ", r[0].ending, " ", r[0].money, " сом, сбежало ", r[0].escaped, r[1])
	check(ok == 12, "пройдено %d из 12" % ok)
	print("ИТОГ: пройдено %d из 12, ошибок %d" % [ok, bad]); quit(1 if bad else 0)
