shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never;
uniform float remaining;

void fragment() {
	float edge = pow(1.0 - max(0.0, dot(VIEW, NORMAL)), 2.0);
	float band = step(0.945, fract(UV.y * 9.0 + remaining * 3.0));
	ALBEDO = mix(vec3(0.19, 0.83, 1.0), vec3(0.9, 1.0, 1.0), edge);
	ALPHA = (0.085 + 0.79 * edge + 0.22 * band) * smoothstep(0.0, 0.1, remaining);
}
