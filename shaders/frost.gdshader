shader_type spatial;
render_mode blend_mix, depth_draw_never;
// Ледяная корка поверх Хищника
uniform float amount = 0.0;
void fragment() {
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = mix(vec3(0.06, 0.2, 0.32), vec3(0.4, 0.68, 0.85), f); ROUGHNESS = 0.3; SPECULAR = 0.35;
	ALPHA = clamp(amount * (0.5 + f * 0.6), 0.0, 0.95);
}
