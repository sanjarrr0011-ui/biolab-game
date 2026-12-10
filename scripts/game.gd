class_name Game
extends RefCounted
## ЛОГИКА ИГРЫ (без графики). Хранит всё состояние и обновляется методом update().
## События (звуки, вспышки, сообщения) уходят сигналом event — их показывают world.gd, sound.gd и main.gd.

signal event(type: String, info: Dictionary)

const CELL := 0.4
const GX := 30
const GZ := 36
const ORIGIN := Vector2(-6, -9.8)
const EYE := 1.62

var rng := RandomNumberGenerator.new()
var scare := 1
var money := 60
var start_money := 60
var shift := 0
var cfg: Dictionary
var notes: Array = []
var perks: Array = []
var ending := ""
var over := ""            # "", win, quota, dead, ending
var phase := "day"
var t := 0.0
var fast := false
var power := true
var fuse_done := false
var vent_t := 0.0
var vent_cd := 0.0
var spray := 100.0
var spraying := false
var trap = null           # {pos, full}
var mutants: Array = []
var guest_done := false
var zero_ready := false
var scare_cd := 30.0
var ghost = null
var escaped := 0
var caught := 0
var hits := 0
var report := {}
var orders: Array = []
var reactors: Array = []
var doors: Array = []
var hold = null           # что в руках: {kind, id, ...}
var hold_t := 0.0
var hold_id := ""
var hold_lock := false
var target = null
var free := PackedByteArray()
# игрок
var pos := Vector2(0, -2.2)
var yaw := 0.0
var pitch := 0.0
var hp := 100.0
var tox := 0.0
var stam := 100.0
var tired := false
var hurt_t := 99.0
var light := false
var batt := 100.0
var moving := false
var running := false
var hidden := -1          # номер шкафчика или −1
var breath := false       # игрок задержал дыхание

func _init(sd := 0) -> void:
	if sd: rng.seed = sd
	else: rng.randomize()
	start_shift(0)

func ev(type: String, info := {}) -> void: event.emit(type, info)
func say(text: String, kind := "info") -> void: event.emit("say", {"text": text, "kind": kind})
func has(p: String) -> bool: return p in perks

func start_shift(n: int) -> void:
	shift = n; cfg = Data.SHIFTS[n]; start_money = money
	phase = "day"; t = 0.0; over = ""; fast = false
	pos = Vector2(0, -2.2); yaw = 0.0; pitch = 0.0; hp = 100.0; tox = 0.0; stam = 100.0; tired = false; hurt_t = 99.0
	light = false; batt = 100.0; hidden = -1; breath = false; moving = false; running = false
	hold = null; hold_t = 0.0; target = null; spraying = false
	reactors = []
	for p in Data.REACTORS:
		reactors.append({"pos": p, "broken": false, "plant": null, "temp": 0.0, "drift": 0.0, "drift_t": 8.0, "frost": 0.0, "crack": 0.0, "breach": 0.0, "knock": 0.0, "zone": 0})
	orders = []
	for o in cfg.orders:
		var c: Dictionary = o.duplicate(); c.done = false; orders.append(c)
	doors = []
	for p in Data.DOORS: doors.append({"pos": p, "open": true, "bang": 0})
	power = true; fuse_done = false; vent_t = 0.0; vent_cd = 0.0; spray = 100.0; trap = null; mutants = []; guest_done = false
	zero_ready = false; scare_cd = 30.0; ghost = null; escaped = 0; caught = 0; hits = 0
	build_grid()
	ev("shift")

# ---------------- столкновения и видимость ----------------
func solids() -> Array:
	var a := Data.SOLIDS.duplicate()
	for d in doors:
		if not d.open: a.append([d.pos.x - Data.DOOR_W / 2, d.pos.y - 0.12, d.pos.x + Data.DOOR_W / 2, d.pos.y + 0.12, 1])
	return a

func collide(p: Vector2, r: float) -> Vector2:
	var list := solids()
	for k in 2:
		for b in list:
			var c := Vector2(clampf(p.x, b[0], b[2]), clampf(p.y, b[1], b[3]))
			var d := p - c
			var l := d.length()
			if l >= r: continue
			if l > 0.00001: p = c + d / l * r
			else:
				var e := [p.x - b[0], b[2] - p.x, p.y - b[1], b[3] - p.y]
				match e.find(e.min()):
					0: p.x = b[0] - r
					1: p.x = b[2] + r
					2: p.y = b[1] - r
					_: p.y = b[3] + r
	return p

## Видно ли точку b из точки a: не пересекает ли луч стену
func sees(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	for s in solids():
		if not s[4]: continue
		var t0 := 0.0
		var t1 := 1.0
		var ok := true
		for i in 2:
			if absf(d[i]) < 0.000001:
				if a[i] < s[i] or a[i] > s[i + 2]: ok = false
				continue
			var u: float = (s[i] - a[i]) / d[i]
			var v: float = (s[i + 2] - a[i]) / d[i]
			t0 = maxf(t0, minf(u, v)); t1 = minf(t1, maxf(u, v))
		if ok and t0 < t1: return false
	return true

func facing(p: Vector2, ang: float) -> bool:
	return absf(wrapf(atan2(p.x - pos.x, p.y - pos.y) - yaw, -PI, PI)) < ang

# ---------------- поиск пути: волна по клеткам от цели ----------------
func build_grid() -> void:
	free.resize(GX * GZ)
	var s := solids()
	for j in GZ:
		for i in GX:
			var p := center(j * GX + i)
			var ok := 1
			for b in s:
				if p.x > b[0] - 0.27 and p.x < b[2] + 0.27 and p.y > b[1] - 0.27 and p.y < b[3] + 0.27: ok = 0; break
			free[j * GX + i] = ok

func center(c: int) -> Vector2: return ORIGIN + Vector2(c % GX + 0.5, floorf(float(c) / GX) + 0.5) * CELL

func cell(p: Vector2) -> int:
	var c := ((p - ORIGIN) / CELL).floor()
	var best := -1
	var bd := 1e9
	for j in range(int(c.y) - 3, int(c.y) + 4):
		for i in range(int(c.x) - 3, int(c.x) + 4):
			if i < 0 or j < 0 or i >= GX or j >= GZ or not free[j * GX + i]: continue
			var d := center(j * GX + i).distance_to(p)
			if d < bd: bd = d; best = j * GX + i
	return best

func near_cells(c: int) -> Array:
	var a := []
	if c % GX > 0: a.append(c - 1)
	if c % GX < GX - 1: a.append(c + 1)
	if c >= GX: a.append(c - GX)
	if c < GX * (GZ - 1): a.append(c + GX)
	return a

## Следующая точка на пути от a к b. null — дороги нет (закрыты двери)
func path(a: Vector2, b: Vector2):
	var s := cell(a)
	var g := cell(b)
	if s < 0 or g < 0: return null
	if s == g: return b
	var dist := PackedInt32Array()
	dist.resize(GX * GZ); dist.fill(-1); dist[g] = 0
	var q := PackedInt32Array([g])
	var h := 0
	while h < q.size() and dist[s] < 0:
		var c := q[h]
		h += 1
		for n in near_cells(c):
			if dist[n] < 0 and free[n]: dist[n] = dist[c] + 1; q.append(n)
	if dist[s] < 0: return null
	var c := s
	for k in 2:
		for n in near_cells(c):
			if dist[n] >= 0 and dist[n] == dist[c] - 1: c = n; break
	return center(c)

func go(m: Dictionary, goal: Vector2, speed: float, dt: float) -> bool:
	# Путь пересчитываем 8 раз в секунду, чтобы не грузить компьютер
	m.path_t -= dt
	if m.path_t <= 0 or m.path_goal.distance_to(goal) > 0.5 or m.next == null or m.pos.distance_to(m.next) < 0.06:
		m.next = path(m.pos, goal); m.path_t = 0.12; m.path_goal = goal
	if m.next == null: return false
	var d: Vector2 = m.next - m.pos
	if d.length() > 0.02:
		m.pos += d.limit_length(speed * dt); m.speed = speed
		m.yaw = lerp_angle(m.yaw, atan2(d.x, d.y), minf(1, dt * 9))
	return true

# ---------------- предметы, на которые можно навестись ----------------
func targets() -> Array:
	var a := []
	var add := func(id: String, p: Vector3, h: Vector3, label: String, long := 0.0) -> void: a.append({"id": id, "pos": p, "half": h, "label": label, "long": long})
	var kind: String = hold.kind if hold else ""
	for i in 3:
		var r: Dictionary = reactors[i]
		var pl = r.plant
		var label := ""
		var long := 0.0
		if r.broken: label = "Починить реактор · 30 сом"; long = 2.0
		elif not pl: label = "Посадить: " + Data.PLANTS[hold.id].name if kind == "seed" else "Реактор пуст. Возьмите семя со стола"
		elif kind == "comp": label = "Добавить: %s · %d сом" % [Data.COMPS[hold.id].name, Data.COMPS[hold.id].cost]
		elif kind == "spray": label = "Охладить образец (+стабильность)"
		elif pl.grow >= 100: label = "Освободите руки, чтобы собрать" if hold else "Собрать: " + Data.PLANTS[pl.kind].name
		else: label = "%s: растёт, %d%%" % [Data.PLANTS[pl.kind].name, int(pl.grow)]
		add.call("reactor%d" % i, Vector3(r.pos.x, 1.5, r.pos.y), Vector3(0.6, 1.0, 0.6), label, long)
		var cx: float = r.pos.x + 1.08
		add.call("cold%d" % i, Vector3(cx + 0.2, 0.98, 2.88), Vector3(0.09, 0.09, 0.1), "Холоднее")
		add.call("heat%d" % i, Vector3(cx, 0.98, 2.88), Vector3(0.09, 0.09, 0.1), "Теплее")
		add.call("drain%d" % i, Vector3(cx - 0.2, 0.98, 2.88), Vector3(0.09, 0.09, 0.1), "Слить реактор: образец погибнет" if pl else "Слив (реактор пуст)", 1.2 if pl else 0.0)
	var ids := ["mint", "cactus", "moss", "edel", "zero"]
	for id in seeds(): add.call("seed_" + id, Vector3(-0.95 + ids.find(id) * 0.48, 1.04, -0.12), Vector3(0.17, 0.14, 0.17), "Семя: %s\n%s" % [Data.PLANTS[id].name, Data.PLANTS[id].about])
	var n := 0
	for id in Data.COMPS:
		var c: Dictionary = Data.COMPS[id]
		add.call("comp_" + id, Vector3(-5.72, 1.35, -2.05 + n * 0.78), Vector3(0.2, 0.26, 0.3), "%s, %d сом\n+ %s\n− %s" % [c.name, c.cost, c.plus, c.minus]); n += 1
	add.call("terminal", Vector3(5.45, 1.35, 0.4), Vector3(0.35, 0.4, 0.55), "Терминал: заказы")
	add.call("hatch", Vector3(5.8, 1.3, -2.6), Vector3(0.3, 0.7, 0.6), "Сдать: " + hold_name() if kind in ["sample", "mutant"] else "Шлюз сдачи: принесите готовый образец")
	add.call("trap", Vector3(-0.7, 1.15, -4.2), Vector3(0.35, 0.2, 0.25), "Ловушка уже стоит" if trap else "Вернуть ловушку" if kind == "trap" else "Взять ловушку с приманкой")
	add.call("spray", Vector3(0.6, 1.2, -4.2), Vector3(0.25, 0.3, 0.25), "Вернуть и зарядить баллон" if kind == "spray" else "Взять баллон с холодом · %d%%" % int(spray))
	add.call("vent", Vector3(2.3, 1.45, -4.45), Vector3(0.2, 0.25, 0.12), "Вентиляция остывает: %d с" % ceili(vent_cd) if vent_cd > 0 else "Включить вентиляцию: очистит воздух, но шумит")
	for i in 2:
		var d: Dictionary = doors[i]
		add.call("door%d" % i, Vector3(d.pos.x + (1.0 if d.open else 0.0), 1.3, d.pos.y), Vector3(0.2, 0.25, 0.32) if d.open else Vector3(0.75, 1.2, 0.32), "Закрыть дверь" if d.open else "Открыть дверь")
		var l: Dictionary = Data.LOCKERS[i]
		add.call("locker%d" % i, Vector3(l.pos.x, 1.1, l.pos.y), Vector3(0.34, 1.05, 0.34), "Спрятаться")
	add.call("fuse", Vector3(0, 1.5, -9.5), Vector3(0.4, 0.5, 0.15), "Щиток: питание в норме" if power else "Включить питание", 0.0 if power else 1.5)
	if zero_ready: add.call("burn", Vector3(1.3, 1.4, -9.5), Vector3(0.3, 0.4, 0.15), "КРАСНЫЙ РЫЧАГ: сжечь комплекс", 3.0)
	if trap: add.call("trapped", Vector3(trap.pos.x, 0.25, trap.pos.y), Vector3(0.35, 0.3, 0.35), "Забрать пойманного Шныря" if trap.full else "Поднять ловушку")
	for i in mutants.size():
		if mutants[i].state == "frozen": add.call("frozen%d" % i, Vector3(mutants[i].pos.x, 0.9, mutants[i].pos.y), Vector3(0.5, 0.9, 0.5), "Забрать замороженного Хищника")
	for i in Data.NOTES.size():
		if Data.NOTES[i].shift <= shift and not i in notes: add.call("note%d" % i, Data.NOTES[i].pos, Vector3(0.16, 0.1, 0.16), "Прочитать: " + Data.NOTES[i].title)
	return a

func seeds() -> Array:
	if shift == 0: return ["mint", "cactus"]
	if shift == 1 or zero_taken(): return ["mint", "cactus", "moss", "edel"]
	return ["mint", "cactus", "moss", "edel", "zero"]

func zero_taken() -> bool:
	if zero_ready or (hold and hold.get("id") == "zero"): return true
	return reactors.any(func(r): return r.plant and r.plant.kind == "zero") or mutants.any(func(m): return m.from == "zero")

func hold_name() -> String:
	if not hold: return ""
	match hold.kind:
		"seed": return "семя «%s»" % Data.PLANTS[hold.id].name
		"comp": return Data.COMPS[hold.id].name
		"sample":
			var tr := ", ".join(hold.traits.map(func(x): return Data.TRAITS[x]))
			return Data.PLANTS[hold.id].name + (" (%s)" % tr if tr else "") + " · %d сом" % hold.value
		"mutant": return "пойманный Шнырь · 120 сом" if hold.id == "runner" else "замороженный Хищник · 220 сом"
		"trap": return "ловушка, поставьте на пол"
	return "баллон с холодом %d%%" % int(spray)

## Луч из глаз: ближайший предмет под прицелом
func aim():
	if hidden >= 0: return {"id": "unhide", "pos": Vector3.ZERO, "half": Vector3.ZERO, "label": "Выйти из шкафчика", "long": 0.0}
	var o := Vector3(pos.x, EYE, pos.y)
	var d := look_dir()
	var best = null
	var bt := 2.7
	for g in targets():
		var t0 := 0.0
		var t1 := bt
		var ok := true
		for i in 3:
			if absf(d[i]) < 0.000001:
				if absf(o[i] - g.pos[i]) > g.half[i]: ok = false
				continue
			var u: float = (g.pos[i] - g.half[i] - o[i]) / d[i]
			var v: float = (g.pos[i] + g.half[i] - o[i]) / d[i]
			t0 = maxf(t0, minf(u, v)); t1 = minf(t1, maxf(u, v))
			if t0 > t1: ok = false; break
		if ok and t0 < bt: bt = t0; best = g
	return best

func look_dir() -> Vector3: return Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))

# ---------------- действия игрока ----------------
func deny(text := "") -> void:
	if text: say(text)
	ev("deny")

func use(id: String) -> void:
	var n := int(id.right(1))
	var kind: String = hold.kind if hold else ""
	if id.begins_with("reactor"): use_reactor(reactors[n]); return
	if id.begins_with("cold") or id.begins_with("heat"):
		var r: Dictionary = reactors[n]
		r.temp = clampf(r.temp + (-0.22 if id[0] == "c" else 0.22), -1, 1)
		if r.plant and r.plant.kind in ["edel", "zero"]: r.plant.stab -= 1
		ev("beep", {"at": r.pos, "button": id}); return
	if id.begins_with("drain"):
		var r: Dictionary = reactors[n]
		if not r.plant: deny(); return
		if r.plant.kind == "zero": say("«Образец 0» слит. Куратор прислал новое семя.", "warn")
		r.plant = null; r.breach = 0.0; r.crack = 0.0; ev("drain", {"at": r.pos, "button": id}); return
	if id.begins_with("seed_") or id.begins_with("comp_"):
		if hold and not kind in ["seed", "comp"]: deny("Руки заняты."); return
		hold = {"kind": id.left(4), "id": id.substr(5)}; ev("pick"); return
	if id.begins_with("door"):
		var d: Dictionary = doors[n]
		d.open = not d.open; d.bang = 0; build_grid(); ev("door", {"at": d.pos}); return
	if id.begins_with("locker"):
		hidden = n; light = false
		# Хищник видел, куда вы спрятались, — не поможет
		for m in mutants:
			if m.kind == "hunter" and m.state != "frozen":
				m.knows = m.state == "charge" or (m.pos.distance_to(pos) < 4.5 and sees(m.pos, pos))
				if not m.knows and m.state in ["stalk", "windup"]: m.state = "search"; m.t = 12.0; m.sniff = 0.0
		pos = Data.LOCKERS[n].pos; yaw = Data.LOCKERS[n].yaw; pitch = 0.0; ev("hide", {"at": pos}); return
	if id.begins_with("note"): notes.append(n); ev("note", {"n": n}); return
	if id.begins_with("frozen"):
		if hold: deny("Руки заняты."); return
		var m: Dictionary = mutants[n]
		mutants.remove_at(n); caught += 1
		if m.from == "zero": hold = {"kind": "sample", "id": "zero", "traits": [], "value": 900}; ready_zero()
		else: hold = {"kind": "mutant", "id": "hunter"}
		ev("pick"); return
	match id:
		"unhide": unhide()
		"terminal": ev("terminal")
		"trap":
			if kind == "trap": hold = null
			elif hold or trap: deny(); return
			else: hold = {"kind": "trap", "id": ""}
			ev("pick")
		"spray":
			if kind == "spray": hold = null; spray = 100.0
			elif hold: deny("Руки заняты."); return
			else: hold = {"kind": "spray", "id": ""}
			ev("pick")
		"trapped":
			if hold: deny("Руки заняты."); return
			if trap.full: hold = {"kind": "mutant", "id": "runner"}; caught += 1
			else: hold = {"kind": "trap", "id": ""}
			trap = null; ev("pick")
		"vent":
			if vent_cd > 0 or not power: deny(); return
			vent_t = 12.0; vent_cd = 45.0; ev("vent")
		"fuse":
			if power: return
			power = true; say("Питание восстановлено.", "good"); ev("power", {"on": true})
		"burn": finish("burn")
		"hatch": deliver()

func unhide() -> void:
	if hidden < 0: return
	pos = Data.LOCKERS[hidden].front; hidden = -1; breath = false; ev("hide", {"at": pos})

func use_reactor(r: Dictionary) -> void:
	var pl = r.plant
	var kind: String = hold.kind if hold else ""
	if r.broken:
		if money < 30: deny("Не хватает денег на ремонт."); return
		money -= 30; r.broken = false; ev("repair", {"at": r.pos}); return
	if not pl:
		if kind != "seed": deny(); return
		r.plant = {"kind": hold.id, "grow": 0.0, "health": 100.0, "stab": 85.0 if hold.id == "zero" else 100.0, "mult": 1.0, "traits": [], "food": 0.0, "cat": 0.0, "stage": 0}
		r.temp = 0.0; r.crack = 0.0; r.breach = 0.0; r.drift = 0.0; r.drift_t = 8.0; hold = null; ev("plant", {"at": r.pos}); return
	if kind == "comp":
		var c: Dictionary = Data.COMPS[hold.id]
		if c.trait and c.trait in pl.traits: deny("Это свойство у образца уже есть."); return
		if money < c.cost: deny("Не хватает денег."); return
		money -= c.cost
		match hold.id:
			"food": pl.food = 40.0
			"cat": pl.cat = 40.0; pl.stab -= 20
			"stab": pl.stab = minf(100, pl.stab + 30); pl.mult *= 0.85
			"min": pl.mult *= 1.4
			"sound": pl.mult *= 1.5
			"spore": pl.mult *= 2.0; pl.stab -= 35; tox = minf(100, tox + 25); ev("gas", {"at": r.pos})
		if c.trait: pl.traits.append(c.trait)
		ev("pour", {"at": r.pos, "id": hold.id}); hold = null; return
	if pl.grow >= 100 and not hold:
		hold = {"kind": "sample", "id": pl.kind, "traits": pl.traits, "value": roundi(Data.PLANTS[pl.kind].value * pl.mult * (0.5 + pl.health / 200.0))}
		r.plant = null; r.crack = 0.0; r.breach = 0.0; ev("harvest", {"at": r.pos})
		if hold.id == "zero": ready_zero()
		return
	if kind != "spray": ev("deny")

func ready_zero() -> void:
	if zero_ready: return
	zero_ready = true; ev("zero")
	say("Выбор за вами: сдать «Образец 0» в шлюз или дёрнуть красный рычаг в хранилище.", "warn")

func deliver() -> void:
	if not hold or not hold.kind in ["sample", "mutant"]: deny(); return
	if hold.kind == "mutant":
		var v := 120 if hold.id == "runner" else 220
		money += v; hold = null; say("Куратор доволен: +%d сом" % v, "good"); ev("cash", {"sum": v}); return
	if hold.id == "zero": finish("deliver"); return
	var best = null # сначала самый дорогой подходящий заказ
	for o in orders:
		if not o.done and o.plant == hold.id and (o.trait == "" or o.trait in hold.traits) and (best == null or o.pay > best.pay): best = o
	var pay: int = maxi(best.pay, hold.value) if best else roundi(hold.value * 0.6)
	money += pay; hold = null
	if best: best.done = true
	say(("Заказ выполнен: +%d сом" if best else "Такого заказа нет, продано дешевле: +%d сом") % pay, "good"); ev("cash", {"sum": pay})

func drop() -> void:
	if not hold: return
	if hold.kind in ["sample", "mutant"]: deny("Это слишком ценно, чтобы бросать. Отнесите в шлюз."); return
	hold = null; ev("pick")

func finish(how: String) -> void:
	ending = how; over = "ending"
	if how == "deliver": money += 2000
	ev("ending", {"how": how})

func start_night() -> void: if phase == "day": t = cfg.day
func done_count() -> int: return orders.filter(func(o): return o.done).size()
func alarm() -> bool: return not mutants.is_empty() or reactors.any(func(r): return r.plant and r.plant.stab < 40)

# ---------------- главный цикл ----------------
## inp: move (Vector2: вправо, вперёд), dyaw, dpitch, run, held, use, drop, light, fast
func update(dt: float, inp := {}) -> void:
	if over: return
	var al := alarm()
	if inp.get("fast") and phase == "day":
		if al: say("При тревоге ускорять время нельзя.")
		else: fast = not fast; ev("beep")
	if al or phase == "night": fast = false
	var sdt := dt * (4.0 if fast else 1.0)
	move_player(dt, inp)
	target = aim()
	hands(dt, inp)
	if over: return
	clock(sdt)
	if over: return
	for i in 3: grow(i, sdt)
	for m in mutants.duplicate():
		m.t -= dt; m.speed = 0.0
		if m.kind == "runner": runner(m, dt)
		else: hunter(m, dt)
		if over: return
	air(dt); director(dt)

func move_player(dt: float, inp: Dictionary) -> void:
	yaw += inp.get("dyaw", 0.0); pitch = clampf(pitch + inp.get("dpitch", 0.0), -1.45, 1.45)
	hurt_t += dt
	if hurt_t > 8: hp = minf(100, hp + 2 * dt)
	batt = clampf(batt + ((-0.65 if has("battery") else -1.3) if light else 2.2) * dt, 0, 100)
	if batt <= 0: light = false
	var use_k := 0.55 if has("boots") else 1.0
	if hidden >= 0: # в шкафчике бег превращается в задержку дыхания
		moving = false; running = false
		var a: float = Data.LOCKERS[hidden].yaw
		yaw = a + clampf(wrapf(yaw - a, -PI, PI), -0.6, 0.6); pitch = clampf(pitch, -0.35, 0.3)
		if stam <= 1 and breath: tired = true; ev("gasp")
		breath = inp.get("run", false) and not tired
		stam = clampf(stam + (-17.0 * use_k if breath else 12.0) * dt, 0, 100)
		if stam > 30: tired = false
		return
	var mv: Vector2 = inp.get("move", Vector2.ZERO).limit_length(1)
	moving = mv.length() > 0.1
	running = inp.get("run", false) and moving and not tired
	stam = clampf(stam + (-20.0 * use_k if running else 14.0) * dt, 0, 100)
	if stam <= 1: tired = true
	if stam > 30: tired = false
	var v := (4.7 if running else 2.9) * dt
	pos += Vector2(sin(yaw) * mv.y - cos(yaw) * mv.x, cos(yaw) * mv.y + sin(yaw) * mv.x) * v
	pos = collide(pos, 0.3)
	if inp.get("light"): light = not light and batt > 3; ev("click")

func hands(dt: float, inp: Dictionary) -> void:
	if inp.get("drop"): drop()
	var g = target
	var held: bool = inp.get("held", false)
	var kind: String = hold.kind if hold else ""
	# Баллон с холодом работает, пока держишь кнопку
	spraying = kind == "spray" and held and spray > 0 and hidden < 0 and (g == null or g.id.begins_with("reactor"))
	if spraying:
		spray = maxf(0, spray - (11.0 if has("tank") else 22.0) * dt)
		if g:
			var r: Dictionary = reactors[int(g.id.right(1))]
			if r.plant: r.plant.stab = minf(100, r.plant.stab + 11 * dt); r.frost = minf(12, r.frost + 5 * dt)
		for m in mutants:
			if m.pos.distance_to(pos) < 4 and facing(m.pos, 0.45) and sees(pos, m.pos):
				m.cold += 42 * dt
				if m.kind == "hunter" and m.cold >= 100 and m.state != "frozen":
					m.state = "frozen"; say("Хищник заморожен. Отнесите его в шлюз.", "good"); ev("freeze", {"at": m.pos})
		return
	if inp.get("use") and kind == "trap" and g == null:
		trap = {"pos": collide(pos + Vector2(sin(yaw), cos(yaw)) * 0.9, 0.3), "full": false}; hold = null
		say("Ловушка стоит. Отойдите подальше: Шнырь боится людей."); ev("trapset", {"at": trap.pos}); return
	if not held: hold_lock = false
	if g == null: hold_t = 0.0; return
	if g.long > 0:
		hold_t = hold_t + dt if held and (hold_id == g.id or inp.get("use")) and not hold_lock else 0.0
		hold_id = g.id
		if hold_t >= g.long: hold_t = 0.0; hold_lock = true; use(g.id)
	else:
		hold_t = 0.0
		if inp.get("use"): use(g.id)

func clock(dt: float) -> void:
	t += dt
	if phase == "day":
		if t >= cfg.day: phase = "night"; t = 0.0; fast = false; ev("night"); say("Ночь. Продержитесь до 06:00.", "warn")
		return
	if mutants.is_empty() and t > cfg.guest_at and not guest_done:
		spawn(cfg.guest, Vector2(0, -8.6), ""); say("В хранилище кто-то есть.", "warn")
	if not fuse_done and t > cfg.night * cfg.fuse_at:
		fuse_done = true; power = false; say("Выбило пробки! Щиток в хранилище.", "warn"); ev("power", {"on": false})
	if t >= cfg.night:
		var wait: bool = zero_ready or reactors.any(func(r): return r.plant and r.plant.kind == "zero" and r.plant.grow > 60) or mutants.any(func(m): return m.from == "zero")
		if cfg.final and wait: t = cfg.night; return # ждём выбора игрока
		dawn()

func dawn() -> void:
	var fine := 0
	var kept := 0
	var shut: bool = not doors[0].open and not doors[1].open
	for m in mutants:
		if m.state == "frozen" or (shut and m.pos.y < -4.9): kept += 1
		else: fine += 40
	if trap and trap.full: kept += 1
	money = maxi(0, money - fine + kept * 50)
	over = "win" if not cfg.final and done_count() >= cfg.quota else "quota"
	var score: int = 1 + int(done_count() == orders.size()) + int(hits == 0 and escaped == 0)
	report = {"done": done_count(), "quota": cfg.quota, "fine": fine, "kept": kept, "earned": money - start_money, "stars": score if over == "win" else 0}
	ev("dawn")

func next_shift() -> void: start_shift(shift + 1)
func retry() -> void: money = maxi(60, start_money); start_shift(shift)

## Рост образца: три шкалы — рост, здоровье, стабильность
func grow(i: int, dt: float) -> void:
	var r: Dictionary = reactors[i]
	r.frost = maxf(0, r.frost - dt); r.knock -= dt
	var pl = r.plant
	if not pl: return
	var P: Dictionary = Data.PLANTS[pl.kind]
	r.drift_t -= dt
	if r.drift_t <= 0:
		r.drift = (-1 if rng.randf() < 0.5 else 1) * (0.012 + rng.randf() * 0.02)
		r.drift_t = (7.0 if "min" in pl.traits else 14.0) + rng.randf() * 10
	r.temp = clampf(r.temp + r.drift * dt, -1, 1)
	var c := absf(r.temp)
	r.zone = 0 if c < 0.4 else 1 if c < 0.72 else 2
	var k: float = [1.0, 0.6, 0.2][r.zone]
	if pl.food > 0: pl.food -= dt; k *= 1.5
	if pl.cat > 0: pl.cat -= dt; k *= 2.0
	if has("fert"): k *= 1.25
	if r.frost > 0: k *= 0.3
	if not power: k *= 0.4
	pl.grow = minf(100, pl.grow + 100.0 / P.time * k * dt)
	pl.health = clampf(pl.health + [0.6, -0.5, -2.2][r.zone] * dt, 0, 100)
	var d: float = P.decay + [0.0, 0.3, 1.1][r.zone]
	if phase == "night": d *= 1.7
	if not power: d += 0.5
	if r.frost > 0: d *= 0.2
	for j in [i - 1, i + 1]: # лесной мох портит соседей
		if j >= 0 and j < 3 and reactors[j].plant and reactors[j].plant.kind == "moss" and pl.kind != "moss": d += 0.12
	pl.stab = clampf(pl.stab - d * dt, 0, 100)
	if pl.health <= 0: say(P.name + ": образец погиб.", "warn"); r.plant = null; ev("drain", {"at": r.pos}); return
	# Предупреждающие стадии: аномалия → угроза → прорыв
	var st := 3 if pl.stab < 15 else 2 if pl.stab < 40 else 1 if pl.stab < 60 else 0
	if st > pl.stage:
		if st == 2: say("Реактор %d: образец бьётся в стекло! Стабилизатор или холод." % (i + 1), "warn")
		if st == 3: say("Реактор %d: ПРОРЫВ через несколько секунд!" % (i + 1), "bad")
		ev("stage", {"at": r.pos, "st": st})
	pl.stage = st
	r.crack = 1.0 if st == 3 else (40 - pl.stab) / 25.0 * 0.7 if st == 2 else 0.0
	if st >= 2 and r.knock <= 0: r.knock = 0.6 if st == 3 else 2 + rng.randf() * 3; ev("knock", {"at": r.pos, "i": i})
	if st < 3: r.breach = 0.0; return
	r.breach += dt
	if r.breach > (18.0 if has("glass") else 9.0):
		r.broken = true; r.plant = null; r.breach = 0.0; escaped += 1; tox = minf(100, tox + 15); ev("breach", {"at": r.pos, "i": i})
		spawn(P.mutant, r.pos - Vector2(0, 1), pl.kind)
		say("Шнырь сбежал! Он боится людей. Поставьте ловушку." if P.mutant == "runner" else "Хищник на свободе! Светите на него и морозьте.", "bad")

# ---------------- мутанты ----------------
func spawn(kind: String, at: Vector2, from: String) -> void:
	mutants.append({"kind": kind, "pos": at, "yaw": PI, "state": "flee" if kind == "runner" else "retreat", "t": 0.0 if kind == "runner" else 5.0, "goal": null, "cold": 0.0, "lit": 0.0, "is_lit": false,
		"speed": 0.0, "from": from, "r": null, "bt": 0.0, "knows": false, "sniff": 0.0, "next": null, "path_t": 0.0, "path_goal": Vector2(99, 99)})
	guest_done = true; ev("spawn", {"kind": kind})

## Укрытие подальше от игрока, до которого есть дорога
func far_hide(m: Dictionary) -> Vector2:
	var a := Data.HIDES.filter(func(h): return h.distance_to(m.pos) > 0.8 and path(m.pos, h) != null)
	if a.is_empty(): return m.pos
	a.sort_custom(func(u, v): return u.distance_to(pos) > v.distance_to(pos))
	return a[rng.randi() % mini(3, a.size())]

## Шнырь: прячется, бегает к реакторам и портит их, боится игрока, идёт на приманку
func runner(m: Dictionary, dt: float) -> void:
	var d: float = m.pos.distance_to(pos) if hidden < 0 else 99.0
	if d < 2.4 and m.state != "flee" and sees(m.pos, pos): m.state = "flee"; m.goal = far_hide(m); m.t = 4.0; ev("squeak", {"at": m.pos})
	if m.goal == null: m.goal = far_hide(m)
	if trap and not trap.full and d > 2.4 and m.pos.distance_to(trap.pos) < 6 and go(m, trap.pos, 2.6, dt):
		if m.pos.distance_to(trap.pos) < 0.45: trap.full = true; mutants.erase(m); say("Шнырь в ловушке! Его можно сдать в шлюз.", "good"); ev("trapped", {"at": trap.pos})
		return
	if m.state == "steal":
		var g: Vector2 = m.r.pos + Vector2(-0.2, -1.0)
		if m.t <= 0 or not m.r.plant or not go(m, g, 3.2, dt): m.state = "hide"; m.t = 4.0; m.goal = far_hide(m)
		elif m.pos.distance_to(g) < 0.45:
			m.r.plant.stab = maxf(0, m.r.plant.stab - 3 * dt); m.r.temp = clampf(m.r.temp - 0.05 * dt, -1, 1); m.yaw = 0.0
			if rng.randf() < dt: ev("squeak", {"at": m.pos})
		return
	if m.pos.distance_to(m.goal) > 0.4:
		if not go(m, m.goal, 4.3 if m.state == "flee" else 3.0, dt): m.goal = far_hide(m)
	elif m.state == "flee": m.state = "hide"; m.t = 5 + rng.randf() * 5
	elif m.t <= 0:
		var loud = null # шумный образец привлекает сильнее
		for r in reactors:
			if r.plant and (loud == null or "sound" in r.plant.traits): loud = r
		if loud: m.state = "steal"; m.r = loud; m.t = 14.0
		else: m.goal = far_hide(m); m.t = 6.0

## Хищник: ждёт в темноте, крадётся, бросается. Свет отгоняет, холод замораживает
func hunter(m: Dictionary, dt: float) -> void:
	if m.state == "frozen": return
	var d: float = m.pos.distance_to(pos)
	var see: bool = hidden < 0 and d < 9 and sees(m.pos, pos)
	m.cold = maxf(0, m.cold - 5 * dt)
	var slow: float = 1 - minf(0.75, m.cold / 100)
	m.is_lit = light and d < 8 and see and facing(m.pos, 0.38)
	m.lit = maxf(0, m.lit + (dt if m.is_lit else -dt * 0.5))
	if m.lit > 1.3 and m.state != "retreat": retreat(m, 7.0); ev("hiss", {"at": m.pos})
	if hidden >= 0 and m.state != "retreat": seek(m, dt, slow); return
	m.knows = false
	match m.state:
		"retreat":
			if m.goal == null: m.goal = far_hide(m)
			if m.pos.distance_to(m.goal) > 0.4 and not go(m, m.goal, 4 * slow, dt): m.goal = far_hide(m)
			if m.t <= 0: m.state = "stalk"; m.lit = 0.0; m.sniff = 0.0
		"stalk", "search":
			m.state = "stalk"
			if not go(m, pos, (0.5 if m.is_lit else 1.6) * slow, dt): bang(m, dt, slow)
			if d < 4 and see and not m.is_lit: m.state = "windup"; m.t = 0.8; ev("roar", {"at": m.pos})
		"windup":
			m.yaw = atan2(pos.x - m.pos.x, pos.y - m.pos.y)
			if m.t <= 0: m.state = "charge"; m.t = 2.6
		"charge":
			if m.t <= 0 or not go(m, pos, 5 * slow, dt): retreat(m, 5.0)
			elif d < 0.95: hurt(m)

func retreat(m: Dictionary, time: float) -> void: m.state = "retreat"; m.t = time; m.goal = far_hide(m); m.lit = 0.0; m.knows = false

## Игрок в шкафчике: Хищник подходит и принюхивается. Задержите дыхание — уйдёт
func seek(m: Dictionary, dt: float, slow: float) -> void:
	var f: Vector2 = Data.LOCKERS[hidden].front
	if m.state != "search": m.state = "search"; m.t = 14.0; m.sniff = 0.0
	if m.pos.distance_to(f) > 0.45:
		if not go(m, f, (4.5 if m.knows else 1.7) * slow, dt): bang(m, dt, slow)
		if m.t <= 0: retreat(m, 9.0)
		return
	m.yaw = lerp_angle(m.yaw, atan2(pos.x - m.pos.x, pos.y - m.pos.y), minf(1, dt * 6))
	if m.sniff == 0.0: ev("sniff", {"at": m.pos})
	m.sniff += dt
	if m.knows and m.sniff > 0.5 or (not breath and m.sniff > 1.0):
		say("Хищник нашёл вас!", "bad"); unhide(); hurt(m)
	elif m.sniff > 3.6: ev("hiss", {"at": m.pos}); say("Он ушёл. Можно дышать.", "good"); retreat(m, 10.0)

## Путь закрыт: ломится в ближайшую дверь. Без электричества дверь поддаётся
func bang(m: Dictionary, dt: float, slow: float) -> void:
	var d = null
	for q in doors:
		if not q.open and (d == null or q.pos.distance_to(m.pos) < d.pos.distance_to(m.pos)): d = q
	if d == null: return
	var g: Vector2 = d.pos + Vector2(0, -0.7 if m.pos.y < d.pos.y else 0.7)
	if m.pos.distance_to(g) > 0.5: go(m, g, 1.8 * slow, dt); return
	m.yaw = 0.0 if m.pos.y < d.pos.y else PI; m.bt -= dt
	if m.bt > 0: return
	m.bt = 1.5; ev("bang", {"at": d.pos})
	if not power: d.bang += 1
	if d.bang >= 5: d.open = true; d.bang = 0; build_grid(); say("Дверь выбита!", "bad"); ev("door", {"at": d.pos})

func hurt(m: Dictionary) -> void:
	hp -= 34; hurt_t = 0.0; hits += 1; tox = minf(100, tox + 8); ev("hurt", {"at": m.pos})
	var d: Vector2 = (pos - m.pos).normalized()
	pos = collide(pos + d * 0.7, 0.3); retreat(m, 8.0)
	if hp <= 0: hp = 0.0; over = "dead"; ev("dead", {"at": m.pos})

# ---------------- воздух и «режиссёр страха» ----------------
func air(dt: float) -> void:
	vent_cd = maxf(0, vent_cd - dt)
	if vent_t > 0: # шум вентиляции подзывает Хищника раньше
		vent_t -= dt; tox -= 7 * dt
		for m in mutants:
			if m.kind == "hunter" and m.state == "retreat": m.t -= dt
	tox = clampf(tox - 0.25 * dt, 0, 100)

## Видения только при отравлении и с паузами. Дисплеи и камера наблюдения никогда не врут
func director(dt: float) -> void:
	scare_cd -= dt
	if ghost:
		ghost.t -= dt
		if facing(ghost.pos, 0.2): ghost.seen += dt
		if ghost.t <= 0 or ghost.seen > 0.5 or ghost.pos.distance_to(pos) < 2.5: ghost = null; ev("ghostgone")
	if scare == 0 or scare_cd > 0 or tox < 30: return
	scare_cd = (14.0 if scare == 2 else 26.0) + rng.randf() * 14
	if rng.randf() < 0.5:
		var a := yaw + PI + rng.randf() - 0.5
		ev("fakesteps", {"at": pos + Vector2(sin(a), cos(a)) * 3}); return
	var h := [Vector2(-4, -5.6), Vector2(4, -5.6), Vector2(-5.2, -3.6), Vector2(5.3, 2.2)].filter(func(q): return q.distance_to(pos) > 3.5)
	ghost = {"pos": h[rng.randi() % h.size()], "t": 7.0, "seen": 0.0}; ev("whisper", {"at": ghost.pos})

## Подсказка «что делать сейчас». Заодно запоминаем goal_pos — куда поставить метку на экране
var goal_pos := Vector3.INF

func tip(text: String, at := Vector3.INF) -> String:
	goal_pos = at
	return text

func reactor_top(i: int) -> Vector3: return Vector3(reactors[i].pos.x, 1.5, reactors[i].pos.y - 0.5)

func goal() -> String:
	var hunters := mutants.filter(func(m): return m.kind == "hunter")
	var h_kind: String = hold.kind if hold else ""
	var hatch := Vector3(5.6, 1.3, -2.6)
	if hidden >= 0: return tip("Хищник принюхивается: задержите дыхание!" if hunters.any(func(m): return m.state == "search" and m.pos.distance_to(pos) < 2.5) else "Вы спрятались")
	if zero_ready: return tip("Сдайте «Образец 0» в шлюз или дёрните красный рычаг. Решать вам")
	if h_kind == "mutant": return tip("Отнесите мутанта в шлюз сдачи", hatch)
	for m in hunters:
		if m.state == "frozen": return tip("Заберите замороженного Хищника", Vector3(m.pos.x, 1.2, m.pos.y))
	if hunters.any(func(m): return m.pos.distance_to(pos) < 6): return tip("Хищник рядом! Светите, морозьте или прячьтесь в шкафчик")
	if not power: return tip("Включите питание в хранилище", Vector3(0, 1.5, -9.4))
	if trap and trap.full: return tip("Заберите Шныря из ловушки", Vector3(trap.pos.x, 0.4, trap.pos.y))
	for i in 3:
		if reactors[i].plant and reactors[i].plant.stab < 40:
			if h_kind in ["spray", "comp"]: return tip("Реактор %d нестабилен: помогите образцу" % (i + 1), reactor_top(i))
			return tip("Реактор %d нестабилен: возьмите стабилизатор или холод" % (i + 1), Vector3(-5.5, 1.35, -0.49))
	if not hunters.is_empty(): return tip("Хищник на свободе: ищите его с баллоном" if h_kind == "spray" else "Хищник на свободе. Возьмите баллон с холодом", Vector3.INF if h_kind == "spray" else Vector3(0.6, 1.25, -4.2))
	if not mutants.is_empty():
		if trap: return tip("Отойдите подальше от ловушки и ждите")
		if h_kind == "trap": return tip("Поставьте ловушку на пол и отойдите")
		return tip("Шнырь на свободе. Возьмите ловушку", Vector3(-0.7, 1.15, -4.2))
	if h_kind == "sample": return tip("Отнесите образец в шлюз сдачи", hatch)
	if h_kind == "seed":
		for i in 3:
			if not reactors[i].plant and not reactors[i].broken: return tip("Посадите семя в реактор %d" % (i + 1), reactor_top(i))
	for i in 3:
		if reactors[i].plant and reactors[i].plant.grow >= 100: return tip("Реактор %d: урожай готов, соберите" % (i + 1), reactor_top(i))
	for i in 3:
		if reactors[i].plant and reactors[i].zone > 0:
			var hot: bool = reactors[i].temp > 0
			return tip("Реактор %d: %s" % [i + 1, "жарко, нажмите «Холод»" if hot else "холодно, нажмите «Тепло»"], Vector3(reactors[i].pos.x + (1.28 if hot else 1.08), 1.0, 2.9))
	if h_kind == "comp":
		for i in 3:
			if reactors[i].plant: return tip("Добавьте компонент в реактор", reactor_top(i))
	# Особый заказ: образец растёт, но нужного свойства ещё нет
	for o in orders:
		if o.done or not o.trait: continue
		var same := orders.any(func(q): return not q.done and q.plant == o.plant and not q.trait)
		for r in reactors:
			if not same and r.plant and r.plant.kind == o.plant and not o.trait in r.plant.traits and not reactors.any(func(q): return q.plant and q.plant.kind == o.plant and o.trait in q.plant.traits):
				for id in Data.COMPS:
					if Data.COMPS[id].trait == o.trait: return tip("Для заказа нужно свойство «%s»: возьмите «%s»" % [Data.TRAITS[o.trait], Data.COMPS[id].name], Vector3(-5.6, 1.35, -2.05 + Data.COMPS.keys().find(id) * 0.78))
	if cfg.final and not zero_taken(): return tip("Посадите «Образец 0»: красное семя на столе", Vector3(0.97, 1.1, -0.12))
	if reactors.any(func(r): return not r.plant and not r.broken):
		for o in orders:
			var growing := reactors.filter(func(r): return r.plant and r.plant.kind == o.plant).size()
			var need := orders.filter(func(q): return not q.done and q.plant == o.plant).size()
			if not o.done and growing < need: return tip("Заказ: %s. Возьмите семя со стола" % Data.PLANTS[o.plant].name, Vector3(-0.95 + Data.PLANTS.keys().find(o.plant) * 0.48, 1.1, -0.12))
	if phase == "night": return tip("Продержитесь до утра")
	if reactors.any(func(r): return r.plant): return tip("Следите за температурой. Время можно ускорить")
	return tip("Всё готово. Ночь можно начать на терминале", Vector3(5.3, 1.4, 0.4))
