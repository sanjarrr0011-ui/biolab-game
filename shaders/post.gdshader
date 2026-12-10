shader_type canvas_item;
// Обработка всего экрана: зерно, тёмные края, отравление и удар
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float tox = 0.0;
uniform float hurt = 0.0;
uniform float frost = 0.0;
uniform float locker = 0.0;
float rnd(vec2 p) { return fract(sin(dot(p, vec2(12.98, 78.23))) * 43758.5); }
void fragment() {
	vec2 c = SCREEN_UV - 0.5;
	vec2 u = SCREEN_UV + tox * 0.006 * vec2(sin(SCREEN_UV.y * 9.0 + TIME * 1.3), cos(SCREEN_UV.x * 8.0 + TIME));
	float k = (0.0015 + tox * 0.008 + hurt * 0.014) * dot(c, c) * 4.0;
	vec3 o = vec3(textureLod(screen, u + c * k, 0.0).r, textureLod(screen, u, 0.0).g, textureLod(screen, u - c * k, 0.0).b);
	o += (rnd(floor(SCREEN_UV * 900.0) + fract(TIME) * 50.0) - 0.5) * 0.03;
	float v = smoothstep(0.95, 0.25, length(c) * (1.0 + tox * 0.3));
	o *= mix(0.4, 1.0, v);
	o = mix(o, o * vec3(0.85, 1.12, 0.75), tox * 0.6);
	o = mix(o, vec3(0.45, 0.02, 0.02), hurt * 0.55 * (1.0 - v * 0.7));
	o = mix(o, vec3(0.75, 0.92, 1.0), frost * 0.5 * smoothstep(0.35, 0.75, length(c) + rnd(floor(SCREEN_UV * 160.0)) * 0.08));
	// щели шкафчика
	float s = smoothstep(0.18, 0.3, abs(fract(SCREEN_UV.y * 7.0) - 0.5)) ;
	float slit = (1.0 - s) * step(0.14, SCREEN_UV.x) * step(SCREEN_UV.x, 0.86) * step(0.14, SCREEN_UV.y) * step(SCREEN_UV.y, 0.86);
	o *= mix(1.0, max(slit, 0.02), locker);
	COLOR = vec4(o, 1.0);
}
