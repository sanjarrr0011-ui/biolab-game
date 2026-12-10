extends SceneTree
## Собирает сцену лаборатории scenes/lab.tscn: модель комнаты, лампы, экраны.
## Запуск: godot --headless --path . -s tools/build_lab.gd
var root3: Node3D

func put(n: Node, name_: String, parent: Node = null) -> Node:
	n.name = name_; (parent if parent else root3).add_child(n); n.owner = root3; return n

func _init() -> void:
	root3 = Node3D.new(); root3.name = "Lab"; root3.set_script(load("res://scripts/world.gd"))
	put(load("res://models/room.glb").instantiate(), "Room")
	var we := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR; e.background_color = Color("050807")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color("a9c9ba"); e.ambient_light_energy = 0.3
	e.tonemap_mode = Environment.TONE_MAPPER_ACES; e.tonemap_exposure = 1.0; e.tonemap_white = 6.0
	e.glow_enabled = true; e.glow_intensity = 0.5; e.glow_bloom = 0.02; e.glow_hdr_threshold = 1.1
	e.ssao_enabled = true; e.ssao_radius = 0.7; e.ssao_intensity = 2.2
	e.ssr_enabled = true; e.ssr_max_steps = 40; e.ssr_fade_in = 0.1
	e.fog_enabled = true; e.fog_light_color = Color("0c1512"); e.fog_density = 0.02
	e.volumetric_fog_enabled = true; e.volumetric_fog_density = 0.022; e.volumetric_fog_albedo = Color("c4dccf"); e.volumetric_fog_length = 18; e.volumetric_fog_ambient_inject = 0.0
	we.environment = e; put(we, "Environment")
	var lights: Node3D = put(Node3D.new(), "Lights") as Node3D
	for i in 3:
		var p: Vector3 = [Vector3(0, 2.95, 0.5), Vector3(-4, 2.95, -1.6), Vector3(4, 2.95, -1.6)][i]
		var l := SpotLight3D.new()
		l.position = p; l.rotation.x = -PI / 2; l.spot_range = 9; l.spot_angle = 78; l.spot_angle_attenuation = 0.5; l.spot_attenuation = 0.8
		l.light_color = Color("fff6e8"); l.light_energy = 3.0; l.light_specular = 0.3; l.shadow_enabled = i == 0; l.shadow_bias = 0.04; l.light_size = 0.25
		put(l, "CeilingLamp%d" % i, lights)
	for q in [["Storage", Vector3(0, 2.6, -9.1), Color("ff6a48"), 8.0], ["Alarm", Vector3(0, 2.6, -4.1), Color("ff2a1a"), 9.0], ["Reactor0", Vector3(3.7, 2.0, 3.2), Color("8affc0"), 4.0], ["Reactor1", Vector3(0, 2.0, 3.2), Color("8affc0"), 4.0], ["Reactor2", Vector3(-3.7, 2.0, 3.2), Color("8affc0"), 4.0]]:
		var l := OmniLight3D.new()
		l.position = q[1]; l.light_color = q[2]; l.omni_range = q[3]; l.light_energy = 1.0; l.light_specular = 0.15; put(l, q[0], lights)
	var mon := MeshInstance3D.new()
	var pm := QuadMesh.new(); pm.size = Vector2(1.12, 0.63); mon.mesh = pm; mon.position = Vector3(5.93, 2.22, 0.4); mon.rotation.y = -PI / 2
	put(mon, "CameraMonitor")
	var fr := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(1.22, 0.73, 0.06); fr.mesh = bm
	var fm := StandardMaterial3D.new(); fm.albedo_color = Color("15191a"); fm.roughness = 0.5; fr.material_override = fm; fr.position.z = -0.035
	put(fr, "Frame", mon)
	var lb := Label3D.new(); lb.text = "КАМЕРА · ХРАНИЛИЩЕ"; lb.font = load("res://fonts/main.tres"); lb.font_size = 40; lb.pixel_size = 0.0014; lb.outline_size = 0; lb.modulate = Color("a8ffcb"); lb.position = Vector3(-0.22, 0.27, 0.01); lb.shaded = false
	put(lb, "Label", mon)
	var ps := PackedScene.new(); ps.pack(root3)
	print("lab.tscn: ", error_string(ResourceSaver.save(ps, "res://scenes/lab.tscn"))); quit()
