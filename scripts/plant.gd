class_name PlantModel
extends Node3D
## Растение: части модели появляются по очереди. В имени части записано, когда: part5_35 — на 35% роста.
var parts: Array = []
var eye: Node3D
var heart: Node3D

static func make(kind: String) -> PlantModel:
	var p := PlantModel.new()
	p.add_child(load("res://models/plant_%s.glb" % kind).instantiate()); p.collect(p); return p

func collect(n: Node) -> void:
	for c in n.get_children():
		if c.name.begins_with("part"):
			parts.append([c, float(str(c.name).split("_")[1]) / 100.0, c.scale])
			if "eye" in c.name: eye = c
			if "pulse" in c.name: heart = c
		collect(c)

func grow(g: float, t: float, anger: float, look = null) -> void:
	for p in parts: p[0].scale = p[2] * maxf(0.001, smoothstep(p[1], p[1] + 0.22, g * 1.12 + 0.06))
	scale = Vector3.ONE * (0.55 + g * 0.5)
	rotation = Vector3(cos(t * 0.9) * 0.02 + sin(t * 31) * 0.05 * anger, 0, sin(t * 1.1) * 0.02 + sin(t * 23) * 0.05 * anger)
	if heart:
		heart.scale *= 1 + pow(maxf(0, sin(t * (3 + anger * 5))), 8) * 0.12
		if look != null and is_inside_tree(): # глаз следит за игроком
			var d: Vector3 = look - heart.global_position
			heart.rotation.y = lerp_angle(heart.rotation.y, atan2(-d.x, -d.z), 0.12)
			heart.rotation.x = lerp_angle(heart.rotation.x, atan2(d.y, Vector2(d.x, d.z).length()), 0.12)
