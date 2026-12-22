shader_type canvas_item;

// Fade beyond the stands before the edge of the ground mesh comes into view.
uniform vec2 span;
uniform float run;
void fragment() {
	vec2 p = (UV - vec2(.5)) * span;
	p.x -= clamp(p.x,-run,run);
	float radius = length(p);
	COLOR.rgb = mix(COLOR.rgb, vec3(.06, .065, .095), smoothstep(36., 53., radius));
}
