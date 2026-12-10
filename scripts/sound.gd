class_name Sound
extends Node
## ЗВУК: короткие звуки проигрываются в точке комнаты, фоновые крутятся по кругу.
const MAP := {"power": "", "stage": "", "hide": "locker", "vent": "vent_start", "ending": "", "shift": "", "say": "", "terminal": "beep", "spawn": "", "ghostgone": "", "fakesteps": ""}
const LOUD := ["breach", "roar", "hurt", "bang", "power_off", "fire"]
var loud := true
var loops := {}
var step_t := 0.0
var beat_t := 0.0
var amb_t := 12.0
var skit_t := 0.0

func _ready() -> void:
	for k in ["hum", "dread", "mist", "vent"]:
		var p := AudioStreamPlayer.new()
		var s: AudioStreamWAV = load("res://sounds/%s.wav" % k).duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_end = int(s.get_length() * s.mix_rate); p.stream = s; p.volume_db = -80; add_child(p); p.play(); loops[k] = p

func play(k: String, at = null, db := 0.0) -> void:
	if not ResourceLoader.exists("res://sounds/%s.wav" % k): return
	if not loud and k in LOUD: db -= 10
	var p: Node
	if at is Vector2: p = AudioStreamPlayer3D.new(); p.position = Vector3(at.x, 1.2, at.y); p.unit_size = 4.0; p.max_db = 3
	else: p = AudioStreamPlayer.new()
	p.stream = load("res://sounds/%s.wav" % k); p.volume_db = db; p.pitch_scale = randf_range(0.94, 1.06); add_child(p); p.play(); p.finished.connect(p.queue_free)

func on_event(type: String, i: Dictionary) -> void:
	var at = i.get("at")
	match type:
		"power": play("power_on" if i.on else "power_off")
		"stage": play("alarm" if i.st >= 2 else "warn", null, -4)
		"ending": play("fire" if i.how == "burn" else "end")
		"hurt", "dead": play(type)
		"fakesteps": for k in 5: get_tree().create_timer(k * 0.42).timeout.connect(play.bind("step%d" % (k % 4), at, 4.0))
		_: play(MAP.get(type, type), at)

func vol(k: String, v: float, dt: float) -> void: loops[k].volume_db = linear_to_db(move_toward(db_to_linear(loops[k].volume_db), v, dt * 1.5))

func tick(g: Game, dt: float, quiet: bool) -> void:
	var near := 99.0
	for m in g.mutants:
		var d: float = m.pos.distance_to(g.pos)
		if m.kind == "hunter" and m.state != "frozen": near = minf(near, d)
		if m.kind == "runner" and m.speed > 0 and not quiet: skit_t -= dt; if skit_t <= 0: skit_t = 0.4; play("skitter", m.pos)
	vol("hum", 0.25 if g.power else 0.0, dt); vol("mist", 0.5 if g.spraying and not quiet else 0.0, dt * 4); vol("vent", 0.5 if g.vent_t > 0 and not quiet else 0.0, dt)
	vol("dread", 0.12 if quiet else 0.9 if near < 9 else 0.45 if g.phase == "night" else 0.05, dt)
	if quiet: return
	if g.moving:
		step_t -= dt
		if step_t <= 0: step_t = 0.3 if g.running else 0.47; play("step%d" % (randi() % 4), null, -6 if g.running else -11)
	if near < 7: beat_t -= dt; if beat_t <= 0: beat_t = 0.45 + near * 0.08; play("beat", null, -3)
	amb_t -= dt
	if amb_t <= 0: amb_t = randf_range(9, 24); play("creak" if g.phase == "night" and randf() < 0.6 else "drip", Vector2(randf_range(-5, 5), randf_range(-9, 0)), -4)
