class_name Creature
extends Node3D
## Анимация мутантов: ноги, руки и лепестки двигает код, а не готовые ролики.
var kind := ""
var ph := 0.0
var open := 0.0
var legs: Array = []
var arms: Array = []
var petals: Array = []
var body: Node3D
var top: Node3D
var head: Node3D
var glow: OmniLight3D
var frost: ShaderMaterial
var trail_t := 0.0

static func make(k: String) -> Creature:
	var c := Creature.new()
	c.kind = k
	var m: Node3D = load("res://models/%s.glb" % k).instantiate()
	c.add_child(m)
	if k == "runner":
		c.body = m.find_child("Body", true, false)
		for i in 6: c.legs.append(m.find_child("Leg%d" % i, true, false))
		return c
	c.top = m.find_child("Top", true, false); c.head = m.find_child("Head", true, false)
	for i in 6: c.petals.append(m.find_child("Petal%d" % i, true, false))
	for i in 2:
		var a := m.find_child("Arm%d" % i, true, false)
		var l := m.find_child("Thigh%d" % i, true, false)
		c.arms.append([a, a.find_child("Low*", true, false)]); c.legs.append([l, l.find_child("Low*", true, false)])
	c.glow = OmniLight3D.new(); c.glow.light_color = Color("ff4a20"); c.glow.omni_range = 4; c.glow.position.z = 0.3; c.head.add_child(c.glow)
	c.frost = ShaderMaterial.new(); c.frost.shader = load("res://shaders/frost.gdshader")
	for q in m.find_children("*", "MeshInstance3D", true, false): q.material_overlay = c.frost
	return c

func animate(m: Dictionary, dt: float, t: float) -> void:
	position = Vector3(m.pos.x, 0, m.pos.y); rotation.y = m.yaw
	if kind == "runner":
		ph += dt * (6 + m.speed * 9) * (1.0 if m.speed > 0 else 0.15)
		for i in 6:
			var a := ph + (PI if i % 2 else 0.0) + i
			legs[i].rotation = Vector3(0, sin(a) * 0.5, maxf(0, cos(a)) * 0.3 * (1 if i < 3 else -1))
		body.position.y = 0.26 + absf(sin(ph)) * 0.03 + sin(t * 3) * 0.008
		return
	var frozen: bool = m.state == "frozen"
	frost.set_shader_parameter("amount", 1.0 if frozen else minf(0.6, m.cold / 130.0))
	if frozen: glow.light_energy = 0.0; return
	var att: bool = m.state in ["windup", "charge"]
	var sniff: bool = m.state == "search" and m.sniff > 0
	ph += dt * (1.2 + m.speed * 2.3)
	open = lerpf(open, 1.0 if att else 0.45 if sniff else 0.12 + sin(t * 1.7) * 0.06, minf(1, dt * 9))
	var s := sin(ph)
	var w := 1.0 if m.speed > 0.1 else 0.1
	for i in 2:
		var q := -s if i else s
		legs[i][0].rotation.x = q * 0.55 * w; legs[i][1].rotation.x = maxf(0, -q) * 0.9 * w + 0.12
		var k := minf(1, dt * 12)
		arms[i][0].rotation.x = lerpf(arms[i][0].rotation.x, -1.9 + sin(t * 20 + i) * 0.08 if att else -q * 0.35 * w - 0.15, k)
		arms[i][1].rotation.x = lerpf(arms[i][1].rotation.x, -0.4 if att else -0.35, k)
		arms[i][0].rotation.z = lerpf(arms[i][0].rotation.z, (-1 if i else 1) * (0.35 if att else 0.12), k)
	top.rotation = Vector3(0.45 if sniff else 0.3 if att else 0.2 + sin(t * 1.3) * 0.03, 0, s * 0.05 * w)
	head.rotation = Vector3(-0.15 + (sin(t * 7) * 0.08 if sniff else 0.0), 0, sin(t * 0.8) * 0.25)
	for i in 6: petals[i].rotation.x = -0.12 - open * 1.15 + sin(t * 9 + i) * 0.04 * open
	glow.light_energy = open * 1.6
