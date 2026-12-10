extends SceneTree
## Снимки экрана для проверки картинки. Запуск: godot --path . -s tests/shots.gd -- --test
var m: Node
func P(k: String, grow: float, stab: float, tr := []) -> Dictionary: return {"kind": k, "grow": grow, "health": 90.0, "stab": stab, "mult": 1.0, "traits": tr, "food": 0.0, "cat": 0.0, "stage": 0}
func at(x: float, z: float, yaw: float, pitch := 0.0) -> void: m.g.pos = Vector2(x, z); m.g.yaw = yaw; m.g.pitch = pitch
func shot(n: String, wait := 0.6) -> void:
	await create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://shots/%s.png" % n)
func _initialize() -> void:
	DirAccess.make_dir_absolute("res://shots"); m = load("res://scenes/main.tscn").instantiate(); root.add_child(m); run.call_deferred()
func run() -> void:
	await shot("01-menu", 2.0)
	m.begin(false); await shot("02-brief", 0.3); m.play(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var g: Game = m.g
	g.reactors[0].plant = P("mint", 95, 90); g.reactors[1].plant = P("cactus", 99, 70); at(0.6, -2.9, 0.02, -0.06); await shot("03-day", 1.0)
	g.reactors[0].plant = P("mint", 100, 90, ["sound", "min"]); at(4.4, 1.35, -0.1, -0.12); await shot("04-reactor")
	at(-3.6, -0.2, -PI / 2, -0.2); await shot("05-shelf"); at(3.4, -0.6, PI / 2, 0.02); await shot("06-terminal"); g.start_shift(2); at(0, -1.5, 0, -0.55); await shot("07-table")
	g.reactors[0].plant = P("edel", 100, 90); g.reactors[1].plant = P("zero", 100, 90); g.reactors[2].plant = P("moss", 100, 80, ["spore"]); at(0.3, 1.5, 0, -0.04); await shot("08-zero", 1.0); at(-3.6, 1.7, 0, -0.1); await shot("09-moss"); at(3.6, 1.7, 0, -0.1); await shot("10-edel")
	g.phase = "night"; g.t = 5; g.fuse_done = true; g.guest_done = true; g.light = true; at(1.5, -1.5, 0.15, -0.1); g.spawn("runner", Vector2(2.3, 0.9), ""); g.mutants[0].state = "hide"; g.mutants[0].goal = Vector2(2.3, 0.9); g.mutants[0].t = 99.0; g.mutants[0].yaw = 3.4; await shot("11-night", 1.6)
	g.mutants.clear(); g.reactors[1].plant.stab = 5.0; g.reactors[1].breach = 8.9; at(0.3, 0.9, 0, 0); await shot("12-breach", 0.45)
	g.mutants.clear(); at(4, -2, PI, -0.06); g.spawn("hunter", Vector2(4, -4.6), ""); g.mutants[0].state = "windup"; g.mutants[0].t = 3.0; g.mutants[0].yaw = 0.0; await shot("13-hunter", 1.4)
	g.hold = {"kind": "spray", "id": ""}; g.mutants[0].state = "frozen"; await shot("14-frozen"); g.mutants.clear(); g.hold = null
	g.power = false; g.zero_ready = true; at(0.3, -5.6, PI, 0); await shot("15-storage", 1.0); g.power = true; g.use("locker0"); g.spawn("hunter", Vector2(5.2, 1.6), ""); g.mutants[0].state = "search"; g.mutants[0].t = 9.0; await shot("16-locker", 1.0)
	g.mutants.clear(); g.hidden = -1; m.terminal(); await shot("17-term-ui", 0.3); m.open("help"); await shot("18-help", 0.2); m.open("settings"); await shot("19-settings", 0.2)
	g.over = "win"; g.shift = 1; g.report = {"done": 2, "quota": 2, "fine": 0, "kept": 1, "earned": 340, "stars": 2}; m.dawn(); await shot("20-perks", 0.3)
	print("FPS ", Engine.get_frames_per_second(), " качество ", m.world.quality); quit()
