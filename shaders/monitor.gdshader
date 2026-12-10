shader_type spatial;
render_mode unshaded;
// Экран камеры наблюдения: зелёное ночное видение и полоски
uniform sampler2D feed : source_color, filter_linear;
uniform float on = 1.0;
void fragment() {
	vec2 uv = UV;
	uv.x += sin(uv.y * 60.0 + TIME * 9.0) * 0.0012;
	float l = dot(texture(feed, uv).rgb, vec3(0.35, 0.5, 0.15));
	l = pow(l, 0.75) * 1.25 + (fract(sin(dot(floor(uv * 220.0) + fract(TIME) * 9.0, vec2(12.98, 78.23))) * 43758.5) - 0.5) * 0.09;
	l *= 0.85 + 0.15 * sin(uv.y * 620.0);
	l += 0.06 * smoothstep(0.03, 0.0, abs(uv.y - fract(TIME * 0.17)));
	ALBEDO = vec3(0.25, 1.0, 0.5) * max(l, 0.0) * on + vec3(0.004);
}
