extends Node3D
## ГРАФИКА: каждый кадр показывает состояние из game.gd. Сама ничего не решает, только рисует.
var g: Game
var t := 0.0
var frame := 0
var level := 1.0       # яркость ламп
var shake := 0.0
var flash := 0.0
var bob := 0.0
var bob_k := 0.0
var bob_on := true
var menu := false
var fall := 0.0
var fire := 0.0
var sway := Vector2.ZERO
var quality := 3
var fps_t := 0.0
var fps_n := 0
var web := OS.has_feature("web")
var cam := Camera3D.new()
var torch := SpotLight3D.new()
var hand := Node3D.new()
var hand_key := ""
var post := ColorRect.new()
var env: Environment
var re: Array = []
var lamps: Array = []
var mut := {}
var ghost := Node3D.new()
var ghost_mat := StandardMaterial3D.new()
var trap_node: Node3D
var trap_pet: Creature
var feed := SubViewport.new()
var feed_mat := ShaderMaterial.new()
var term_vp: SubViewport
var mist: CPUParticles3D
var gas: CPUParticles3D
var flames: CPUParticles3D
var shard_mm := MultiMeshInstance3D.new()
var shards: Array = []
var trail: Array = []
var trail_i := 0
var frame_box := MeshInstance3D.new()
var btn := {}

var cache := {}
func n(name_: String) -> Node:
	if not cache.has(name_): cache[name_] = $Room.find_child(name_, true, false)
	return cache[name_]
func own_mat(m: MeshInstance3D) -> StandardMaterial3D:
	var c: StandardMaterial3D = m.get_active_material(0).duplicate()
	m.material_override = c; return c
func mesh_of(q: Node) -> MeshInstance3D: return q if q is MeshInstance3D else q.find_children("*", "MeshInstance3D", true, false)[0]
func flat(c: Color, add := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = c
	if add: m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m
func dot_tex() -> GradientTexture2D:
	var q := GradientTexture2D.new()
	q.gradient = Gradient.new(); q.gradient.set_color(0, Color.WHITE); q.gradient.set_color(1, Color(1, 1, 1, 0)); q.fill = GradientTexture2D.FILL_RADIAL; q.fill_from = Vector2(0.5, 0.5); q.fill_to = Vector2(1.0, 0.5); return q

func _ready() -> void:
	env = $Environment.environment
	cam.fov = 72; cam.near = 0.04; cam.far = 40; add_child(cam); cam.make_current()
	torch.position = Vector3(0.22, -0.12, 0.3); torch.spot_range = 17; torch.spot_angle = 25; torch.spot_angle_attenuation = 0.7; torch.spot_attenuation = 0.75; torch.light_color = Color("fff0d4"); torch.shadow_enabled = true; torch.light_volumetric_fog_energy = 2.2; cam.add_child(torch)
	cam.add_child(hand)
	var pl := CanvasLayer.new(); pl.layer = -1; add_child(pl)
	post.set_anchors_preset(Control.PRESET_FULL_RECT); post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new(); sm.shader = load("res://shaders/post.gdshader"); post.material = sm; pl.add_child(post)
	for i in 3: lamps.append([get_node("Lights/CeilingLamp%d" % i), own_mat(mesh_of(n("Lamp%d" % i)))])
	for i in 3: _reactor(i)
	for i in 2: btn["door%d" % i] = own_mat(mesh_of(n("DoorLamp%d" % i)))
	for q in ["StoreLamp", "AlarmLamp", "FuseLamp"]: btn[q] = own_mat(mesh_of(n(q)))
	term_vp = _screen("res://scripts/terminal_screen.gd", Vector2i(900, 587), n("TerminalScreen"))
	_feed(); _ghost(); _particles(); _shards(); _corners()
	trap_node = load("res://models/item_trap.glb").instantiate(); trap_node.scale = Vector3.ONE * 1.3; add_child(trap_node)
	trap_pet = Creature.make("runner"); trap_pet.scale = Vector3.ONE * 0.6; trap_node.add_child(trap_pet)
	if web: set_quality(1)

## Экран внутри игры: рисуем в SubViewport и кладём картинку на прямоугольник
func _screen(script: String, size: Vector2i, target: Node) -> SubViewport:
	var v := SubViewport.new()
	v.size = size; v.disable_3d = true; v.render_target_update_mode = SubViewport.UPDATE_ONCE; add_child(v)
	var c := Control.new(); c.set_script(load(script)); c.size = size; c.font = load("res://fonts/main.tres"); v.add_child(c)
	var m := StandardMaterial3D.new(); m.albedo_color = Color.BLACK; m.emission_enabled = true; m.emission_texture = v.get_texture(); m.emission_energy_multiplier = 0.9; m.roughness = 0.5
	m.uv1_scale.y = -1; m.uv1_offset.y = 1 # у модели развёртка перевёрнута
	mesh_of(target).material_override = m; return v

func _reactor(i: int) -> void:
	var p := Vector3(Data.REACTORS[i].x, 0, Data.REACTORS[i].y)
	var crack := MeshInstance3D.new()
	var cy := CylinderMesh.new(); cy.top_radius = 0.545; cy.bottom_radius = 0.545; cy.height = 1.66; cy.cap_top = false; cy.cap_bottom = false; crack.mesh = cy; crack.position = p + Vector3(0, 1.44, 0)
	var cm := flat(Color(1, 1, 1, 0)); cm.albedo_texture = load("res://textures/cracks.png"); cm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD; cm.cull_mode = BaseMaterial3D.CULL_DISABLED; cm.uv1_scale = Vector3(2, 1, 1); crack.material_override = cm; add_child(crack)
	var bub := _emitter(26, 2.4, 0.02, Color(0.85, 1, 0.95, 0.5)); bub.position = p + Vector3(0, 0.7, 0); bub.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING; bub.emission_ring_axis = Vector3.UP; bub.emission_ring_height = 0.02; bub.emission_ring_radius = 0.42; bub.emission_ring_inner_radius = 0.1; bub.direction = Vector3.UP; bub.spread = 4; bub.initial_velocity_min = 0.35; bub.initial_velocity_max = 0.62; bub.emitting = true
	var spo := _emitter(40, 3.0, 0.035, Color(0.9, 0.95, 0.25, 0.8), true); spo.position = p + Vector3(0, 1.3, 0); spo.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; spo.emission_sphere_radius = 0.4; spo.spread = 180; spo.initial_velocity_max = 0.08
	var snd := _emitter(24, 2.0, 0.05, Color(0.75, 0.45, 1, 0.8), true); snd.position = p + Vector3(0, 0.9, 0); snd.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE; snd.emission_sphere_radius = 0.32; snd.direction = Vector3.UP; snd.spread = 20; snd.initial_velocity_max = 0.3
	var cry := Node3D.new(); cry.position = p + Vector3(0, 0.66, 0); add_child(cry)
	var rg := RandomNumberGenerator.new(); rg.seed = 5
	var km := StandardMaterial3D.new(); km.albedo_color = Color("d9cfb4"); km.metallic = 0.4; km.roughness = 0.15; km.emission_enabled = true; km.emission = Color("7a6a48"); km.emission_energy_multiplier = 0.4
	for k in 11:
		var c := MeshInstance3D.new()
		var m := CylinderMesh.new(); m.top_radius = 0.0; m.bottom_radius = 0.035; m.height = rg.randf_range(0.14, 0.34); m.radial_segments = 5; m.rings = 1; c.mesh = m; c.material_override = km
		c.position = Vector3(cos(k * 0.571) * 0.36, m.height / 2 - 0.02, sin(k * 0.571) * 0.36); c.rotation = Vector3(rg.randf_range(-0.4, 0.4), k, rg.randf_range(-0.4, 0.4)); cry.add_child(c)
	for q in [["cold", 0.2, "3aa0ff"], ["heat", 0.0, "ff8a2a"], ["drain", -0.2, "e03535"]]: # кольца, которые вспыхивают при нажатии
		var b := MeshInstance3D.new()
		var tm := TorusMesh.new(); tm.inner_radius = 0.056; tm.outer_radius = 0.068; b.mesh = tm; b.rotation.x = PI / 2; b.position = Vector3(p.x + 1.08 + q[1], 1.0, 2.905); b.material_override = flat(Color(Color(q[2]), 0.0), true); add_child(b); btn["%s%d" % [q[0], i]] = b.material_override
	var gl := mesh_of(n("Glass%d" % i))
	var gm := own_mat(gl); gm.albedo_color = Color(0.75, 0.93, 0.88, 0.1); gm.metallic = 0.0; gm.roughness = 0.12; gm.metallic_specular = 0.25; gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; gm.cull_mode = BaseMaterial3D.CULL_DISABLED; gm.rim_enabled = true; gm.rim = 0.6; gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	re.append({"p": p, "glass": gl, "gm": gm, "shards": n("Shards%d" % i), "ring": own_mat(mesh_of(n("Ring%d" % i))), "light": get_node("Lights/Reactor%d" % i), "crack": cm, "vp": _screen("res://scripts/reactor_screen.gd", Vector2i(600, 400), n("Screen%d" % i)), "kind": "", "plant": null, "jolt": 0.0, "bub": bub, "spore": spo, "sound": snd, "min": cry})

func _emitter(amount: int, life: float, size: float, c: Color, add := false) -> CPUParticles3D:
	var e := CPUParticles3D.new()
	e.amount = amount; e.lifetime = life; e.emitting = false; e.gravity = Vector3.ZERO
	var q := QuadMesh.new(); q.size = Vector2(size, size)
	var m := flat(Color.WHITE, add); m.albedo_texture = dot_tex(); m.vertex_color_use_as_albedo = true; m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES; m.billboard_keep_scale = true; q.material = m; e.mesh = q; e.color = c
	var r := Gradient.new(); r.set_color(0, Color(1, 1, 1, 0)); r.set_color(1, Color(1, 1, 1, 0)); r.add_point(0.2, Color.WHITE); r.add_point(0.7, Color.WHITE); e.color_ramp = r
	add_child(e); return e

func _particles() -> void:
	var dust := _emitter(160, 9, 0.016, Color(0.8, 0.95, 0.87, 0.5)); dust.position = Vector3(0, 1.5, -2.5); dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; dust.emission_box_extents = Vector3(5.8, 1.4, 6.8); dust.spread = 180; dust.initial_velocity_max = 0.06; dust.preprocess = 9; dust.emitting = true
	mist = _emitter(90, 0.65, 0.42, Color(0.8, 0.94, 1, 0.22)); remove_child(mist); cam.add_child(mist); mist.position = Vector3(0.27, -0.14, -0.8); mist.local_coords = false; mist.direction = Vector3(-0.06, 0.03, -1); mist.spread = 9; mist.initial_velocity_min = 5; mist.initial_velocity_max = 7; mist.scale_amount_min = 0.5; mist.damping_min = 3; mist.damping_max = 5
	gas = _emitter(90, 4.5, 1.1, Color(0.72, 0.8, 0.2, 0.14)); gas.one_shot = true; gas.explosiveness = 0.9; gas.direction = Vector3(0, 0.3, -1); gas.spread = 60; gas.initial_velocity_min = 0.5; gas.initial_velocity_max = 2.2; gas.damping_min = 0.6; gas.damping_max = 0.9
	flames = _emitter(260, 1.2, 0.9, Color(1, 0.42, 0.1, 0.5), true); flames.position = Vector3(0, 0.2, -7); flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; flames.emission_box_extents = Vector3(5.5, 0.1, 2.4); flames.direction = Vector3.UP; flames.spread = 14; flames.initial_velocity_min = 1.5; flames.initial_velocity_max = 3.2

func _shards() -> void: # осколки стекла, которые летят при прорыве
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D
	var pm := PrismMesh.new(); pm.size = Vector3(0.09, 0.13, 0.006)
	var m := StandardMaterial3D.new(); m.albedo_color = Color(0.8, 1, 0.95, 0.55); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.roughness = 0.03; m.metallic = 0.3; m.emission_enabled = true; m.emission = Color("5fbfa0"); m.emission_energy_multiplier = 0.35; pm.material = m
	mm.mesh = pm; mm.instance_count = 130; mm.visible_instance_count = 0; shard_mm.multimesh = mm; shard_mm.custom_aabb = AABB(Vector3(-7, -1, -11), Vector3(14, 6, 18)); add_child(shard_mm)
	for i in 36: # светящиеся следы Шныря
		var q := MeshInstance3D.new()
		var pl := PlaneMesh.new(); pl.size = Vector2(0.2, 0.2); q.mesh = pl; var tm := flat(Color(0.5, 1, 0.35, 0), true); tm.albedo_texture = dot_tex(); q.material_override = tm; add_child(q); trail.append([q, 0.0])

func _corners() -> void: # уголки вокруг предмета под прицелом
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for x in [-1, 1]: for y in [-1, 1]: for z in [-1, 1]:
		var c := Vector3(x, y, z)
		for a in 3: im.surface_add_vertex(c); var e := c; e[a] *= 0.6; im.surface_add_vertex(e)
	im.surface_end(); frame_box.mesh = im; var m := flat(Color(0.5, 1, 0.75, 0.8)); m.no_depth_test = true; frame_box.material_override = m; add_child(frame_box)

func _ghost() -> void:
	ghost_mat = flat(Color(0.008, 0.012, 0.012, 0.9))
	for q in [[CapsuleMesh.new(), Vector3(0, 0.82, 0), Vector3(0.48, 0.8, 0.32)], [SphereMesh.new(), Vector3(0, 1.72, 0), Vector3(0.26, 0.32, 0.28)]]:
		var m := MeshInstance3D.new(); m.mesh = q[0]; m.position = q[1]; m.scale = q[2]; m.material_override = ghost_mat; m.layers = 2; ghost.add_child(m)
	ghost.visible = false; add_child(ghost)

func _feed() -> void: # камера наблюдения. Слой 2 (видения) она не показывает: техника не врёт
	feed.size = Vector2i(448, 252); feed.render_target_update_mode = SubViewport.UPDATE_ONCE; add_child(feed)
	var c := Camera3D.new(); c.fov = 82; c.cull_mask = 1; feed.add_child(c); c.position = Vector3(5.6, 2.85, -5.1); c.look_at_from_position(c.position, Vector3(-1.2, 0.4, -8.2))
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color.BLACK; e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color.WHITE; e.ambient_light_energy = 1.5; c.environment = e
	feed_mat.shader = load("res://shaders/monitor.gdshader"); feed_mat.set_shader_parameter("feed", feed.get_texture()); $CameraMonitor.material_override = feed_mat

## Качество: 3 — всё, 2 — без тумана и отражений, 1 — без мягких теней, 0 — пониженная чёткость
func set_quality(q: int) -> void:
	quality = q
	env.volumetric_fog_enabled = q >= 3 and not web; env.ssr_enabled = q >= 3 and not web; env.ssao_enabled = q >= 2 and not web
	get_viewport().scaling_3d_scale = [0.6, 0.85, 1.0, 1.0][q]; get_viewport().msaa_3d = Viewport.MSAA_DISABLED if q == 0 else Viewport.MSAA_2X
	lamps[0][0].shadow_enabled = q >= 1

func on_event(type: String, i: Dictionary) -> void:
	match type:
		"breach":
			shake = 1.0; flash = maxf(flash, 0.25); _burst(Vector3(i.at.x, 1.4, i.at.y)); gas.position = Vector3(i.at.x, 1.2, i.at.y - 0.4); gas.restart(); gas.emitting = true
		"gas": gas.position = Vector3(i.at.x, 1.8, i.at.y - 0.6); gas.restart(); gas.emitting = true
		"knock": shake = maxf(shake, 0.2); re[i.i].jolt = 1.0
		"hurt": shake = 1.0; flash = 1.0
		"roar": shake = maxf(shake, 0.5)
		"bang": shake = maxf(shake, 0.35)
		"power": shake = maxf(shake, 0.25)
		"ending": if i.how == "burn": fire = 0.01; flames.emitting = true; shake = 1.0
		"shift": fall = 0.0; fire = 0.0; flames.emitting = false; flash = 0.0; shards.clear(); shard_mm.multimesh.visible_instance_count = 0
	if i.has("button") and btn.has(i.button): btn[i.button].albedo_color.a = 1.0

func _burst(p: Vector3) -> void:
	shards.clear()
	for k in 130:
		var a := randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		shards.append([p + d * 0.54 + Vector3(0, randf_range(-0.75, 0.75), 0), d * randf_range(1, 4.5) + Vector3(0, randf_range(0, 3.5), -1.2), Vector3(randf(), randf(), randf()) * TAU, Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)), randf_range(0.4, 1.5)])
	shard_mm.multimesh.visible_instance_count = 130

func show_hand() -> void: # предмет в руках
	var key: String = g.hold.kind + g.hold.get("id", "") if g.hold else ""
	if key == hand_key: return
	hand_key = key
	for c in hand.get_children(): c.queue_free()
	if not g.hold: return
	var k: String = g.hold.kind
	var o: Node3D = load("res://models/item_%s.glb" % ("%s_%s" % [k, g.hold.id] if k in ["seed", "comp"] else "sample" if k == "mutant" else k)).instantiate()
	if k == "sample": var p := PlantModel.make(g.hold.id); p.grow(1, 0, 0); p.scale = Vector3.ONE * 0.25; p.position.y = 0.04; o.add_child(p)
	if k == "mutant":
		var m := Creature.make(g.hold.id); o.add_child(m); m.scale = Vector3.ONE * (0.5 if g.hold.id == "runner" else 0.18); m.position.y = 0.04
		if m.frost: m.frost.set_shader_parameter("amount", 1.0); m.glow.light_energy = 0
	if k == "trap": o.find_child("Cage", true, false).visible = false
	o.scale = Vector3.ONE * (0.55 if k == "trap" else 0.8); o.position = Vector3(0.3, -0.55 if k == "spray" else -0.42, -0.6); hand.add_child(o); o.rotation.y = PI + 0.1 if k == "spray" else 0.0
	for m in o.find_children("*", "MeshInstance3D", true, false): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hand.position.y = -0.25 # предмет «поднимается» в кадр

func adapt(raw: float) -> void: # компьютер не успевает — снижаем качество на ступень
	fps_t += raw; fps_n += 1
	if fps_t < 4: return
	if fps_n / fps_t < 40 and quality > 0: set_quality(quality - 1)
	fps_t = 0.0; fps_n = 0

func render(dt: float) -> void:
	t += dt; frame += 1
	var night := g.phase == "night"
	# --- свет
	var want := 0.45 if menu else 0.0 if not g.power else 0.13 if night else 1.0
	level = want if not g.power else lerpf(level, want, minf(1, dt * 2.5))
	for i in 3:
		var k := level
		if i == 1 and night and g.power and sin(t * 1.7) + sin(t * 4.3) > 1.75 and randf() < 0.5: k *= 0.2
		lamps[i][0].light_energy = k * (2.6 if i == 0 else 2.0); lamps[i][1].emission_energy_multiplier = 0.05 + 2.4 * k
	env.ambient_light_energy = 0.05 + level * 0.33
	var pulse := 0.5 + 0.5 * sin(t * 4) if g.alarm() or not g.power else 0.0
	$Lights/Alarm.light_energy = pulse * 1.8; btn.AlarmLamp.emission_energy_multiplier = pulse * 4
	$Lights/Storage.light_energy = (0.45 if night else 1.5) if g.power else 0.0; btn.StoreLamp.emission_energy_multiplier = 2.0 if g.power else 0.0
	btn.FuseLamp.emission = Color("4cff9a") if g.power else Color("ff3020")
	torch.light_energy = (0.0 if not g.light or menu else 5.0 * (0.3 if g.batt < 15 and randf() < 0.2 else 1.0))
	if fire > 0: fire = minf(1, fire + dt * 0.5); $Lights/Alarm.light_color = Color("ff7a20"); $Lights/Alarm.light_energy = fire * (5 + randf() * 3); $Lights/Storage.light_color = Color("ff8a30"); $Lights/Storage.light_energy = fire * (7 + randf() * 4); shake = maxf(shake, 0.35)
	else: $Lights/Alarm.light_color = Color("ff2a1a"); $Lights/Storage.light_color = Color("ff6a48")
	# --- двери
	for i in 2:
		var d: Node3D = n("Door%d" % i)
		d.position.y = lerpf(d.position.y, 2.38 if g.doors[i].open else 0.0, minf(1, dt * 9)); d.visible = d.position.y < 2.33
		btn["door%d" % i].emission = Color("4cff9a") if g.doors[i].open else Color("ff5040")
	for i in 3: _show_reactor(i, dt)
	for k in btn: if k.begins_with("cold") or k.begins_with("heat") or k.begins_with("drain"): btn[k].albedo_color.a = maxf(0, btn[k].albedo_color.a - dt * 2.5)
	if frame % 30 == 1: var s := term_vp.get_child(0); s.g = g; s.queue_redraw(); term_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if frame % (8 if web else 3) == 0 and (menu or g.pos.y > -5): feed.render_target_update_mode = SubViewport.UPDATE_ONCE
	feed_mat.set_shader_parameter("on", 1.0 if g.power else 0.0)
	# --- предметы
	var sd := g.seeds()
	for id in Data.PLANTS: n("Seed_" + id).visible = id in sd; n("SeedLabel_" + id).visible = id in sd
	for i in Data.NOTES.size(): n("Note%d" % i).visible = Data.NOTES[i].shift <= g.shift and not i in g.notes
	var hk: String = g.hold.kind if g.hold else ""
	n("TrapShelf").visible = not g.trap and hk != "trap"; n("SprayShelf").visible = hk != "spray"; n("BurnLever").visible = g.zero_ready; n("Fan").rotation.z += dt * (14.0 if g.vent_t > 0 else 0.0)
	trap_node.visible = g.trap != null
	if g.trap:
		trap_node.position = Vector3(g.trap.pos.x, 0, g.trap.pos.y); trap_node.find_child("Cage", true, false).visible = g.trap.full; trap_pet.visible = g.trap.full
		if g.trap.full: trap_pet.animate({"pos": Vector2.ZERO, "yaw": t, "speed": 1.5}, dt, t)
	_show_mutants(dt)
	var gh = g.ghost
	ghost.visible = gh != null
	if gh: ghost.position = Vector3(gh.pos.x, 0, gh.pos.y); ghost.rotation.y = atan2(g.pos.x - gh.pos.x, g.pos.y - gh.pos.y); ghost_mat.albedo_color.a = clampf((7 - gh.t) * 1.2, 0, 0.92)
	_show_shards(dt); _camera(dt)
	mist.emitting = g.spraying and g.over == "" and not menu
	var tg = g.target
	frame_box.visible = not menu and tg != null and tg.half != Vector3.ZERO and tg.half.y < 0.6 and g.over == ""
	if frame_box.visible: frame_box.position = tg.pos; frame_box.scale = tg.half * 1.04
	var pm: ShaderMaterial = post.material
	pm.set_shader_parameter("tox", 0.0 if menu else clampf((g.tox - 15) / 85, 0, 1)); pm.set_shader_parameter("hurt", 0.0 if menu else maxf(flash, (1 - g.hp / 100) * 0.5)); pm.set_shader_parameter("frost", 1.0 if mist.emitting else 0.0); pm.set_shader_parameter("locker", 1.0 if g.hidden >= 0 and not menu else 0.0)

func _show_reactor(i: int, dt: float) -> void:
	var r: Dictionary = g.reactors[i]
	var o: Dictionary = re[i]
	var pl = r.plant
	var kind: String = pl.kind if pl else ""
	if kind != o.kind:
		if o.plant: o.plant.queue_free()
		o.kind = kind; o.plant = null
		if kind: o.plant = PlantModel.make(kind); add_child(o.plant); o.plant.position = o.p + Vector3(0, 0.66, 0)
	o.jolt = maxf(0, o.jolt - dt * 4)
	if pl: o.plant.grow(pl.grow / 100, t + i * 7, [0.0, 0.12, 0.4, 0.7][pl.stage] + o.jolt, cam.global_position); o.plant.position.x = o.p.x + sin(t * 40) * 0.06 * o.jolt
	o.glass.visible = not r.broken; o.shards.visible = r.broken; o.crack.albedo_color.a = 0.0 if r.broken else r.crack * 0.7
	o.gm.albedo_color = Color(0.9, 0.97, 1, 0.1 + minf(0.35, r.frost * 0.05)) if r.frost > 0 else Color(0.75, 0.93, 0.88, 0.1)
	var tr: Array = pl.traits if pl else []
	o.bub.emitting = pl != null and g.power; o.spore.emitting = "spore" in tr; o.sound.emitting = "sound" in tr; o.min.visible = "min" in tr
	var c: Color = Color.BLACK if r.broken or not g.power else Color("2f6a50") if not pl else [Color("8affc0"), Color("ffe067"), Color("ff8a30"), Color("ff3030")][pl.stage]
	o.ring.emission = c
	o.light.light_color = c if not pl or pl.stage >= 2 else Color("c48aff") if "sound" in tr else Color("ff7a80") if kind == "zero" else c
	o.light.light_energy = 0.0 if r.broken or not g.power else (0.5 if pl else 0.15) * (0.6 + 0.5 * sin(t * 9) if pl and pl.stage >= 2 else 1.0)
	if (frame + i * 4) % 12 == 0: var s: Control = o.vp.get_child(0); s.r = r; s.power = g.power; s.time = t; s.queue_redraw(); o.vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _show_mutants(dt: float) -> void:
	for m in g.mutants:
		var id: int = m.get_or_add("uid", randi())
		if not mut.has(id): mut[id] = Creature.make(m.kind); add_child(mut[id])
		var c: Creature = mut[id]
		c.animate(m, dt, t)
		c.trail_t -= dt
		if m.kind == "runner" and m.speed > 0 and c.trail_t <= 0:
			c.trail_t = 0.13; trail_i = (trail_i + 1) % trail.size(); trail[trail_i][0].position = Vector3(m.pos.x + randf_range(-0.07, 0.07), 0.012, m.pos.y + randf_range(-0.07, 0.07)); trail[trail_i][1] = 1.0
	for id in mut.keys():
		if not g.mutants.any(func(m): return m.get("uid") == id): mut[id].queue_free(); mut.erase(id)
	for q in trail: q[1] = maxf(0, q[1] - dt / 9); q[0].material_override.albedo_color.a = q[1] * 0.6; q[0].visible = q[1] > 0

func _show_shards(dt: float) -> void:
	for k in shards.size():
		var s: Array = shards[k]
		if s[0].y > 0.02:
			s[1].y -= 9.8 * dt; s[0] += s[1] * dt; s[2] += s[3] * dt
			s[0].x = clampf(s[0].x, -5.9, 5.9); s[0].z = minf(s[0].z, 4.4)
			if s[0].y <= 0.02: # отскок, потом лежит
				if absf(s[1].y) > 1.5: s[0].y = 0.03; s[1] = Vector3(s[1].x * 0.5, -s[1].y * 0.3, s[1].z * 0.5)
				else: s[0].y = 0.012; s[2] = Vector3(PI / 2, s[2].y, 0)
		shard_mm.multimesh.set_instance_transform(k, Transform3D(Basis.from_euler(s[2]).scaled(Vector3.ONE * s[4]), s[0]))

func _camera(dt: float) -> void:
	shake = maxf(0, shake - dt * 2.2); flash = maxf(0, flash - dt * 1.4)
	hand.visible = not menu and g.hidden < 0
	if menu:
		cam.position = Vector3(sin(t * 0.12) * 1.2 + 1.1, 1.5, 0.9); cam.look_at(Vector3(sin(t * 0.12) * 0.4 + 0.95, 1.4, 3.4)); return
	bob += dt * (12.0 if g.running else 8.0 if g.moving else 0.0)
	bob_k = lerpf(bob_k, 1.0 if g.moving and bob_on else 0.0, minf(1, dt * 8))
	var sk := shake * shake * 0.05 if bob_on else 0.0
	cam.position = Vector3(g.pos.x + randf_range(-sk, sk), 1.62 + sin(bob) * 0.028 * bob_k + randf_range(-sk, sk), g.pos.y)
	cam.rotation = Vector3(g.pitch, g.yaw + PI, cos(bob / 2) * 0.004 * bob_k)
	if g.hidden >= 0: var l: Dictionary = Data.LOCKERS[g.hidden]; cam.position += Vector3(sin(l.yaw), 0, cos(l.yaw)) * 0.42
	if g.over == "dead": fall = minf(1, fall + dt * 1.6); var k := fall * fall; cam.position.y = lerpf(1.62, 0.3, k); cam.rotation.z = k * 1.15
	cam.fov = lerpf(cam.fov, 78.0 if g.running else 72.0, minf(1, dt * 5))
	show_hand(); sway = sway.lerp(Vector2.ZERO, minf(1, dt * 8))
	hand.position = hand.position.lerp(Vector3(cos(bob / 2) * 0.012 * bob_k + sway.x, sin(bob) * 0.01 * bob_k + sway.y, 0), minf(1, dt * 11))
