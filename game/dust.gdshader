shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
varying vec3 plume;

void vertex() {
	plume = INSTANCE_CUSTOM.xyz;
	// Keep each puff facing the camera as it expands above the tracks.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX.xy *= vec2(1.25,1.) * (1.1 + 3.8 * sqrt(plume.x));
}

void fragment() {
	vec2 p = UV*2.-1.;
	float age = plume.x;
	float seed = plume.y + age*2.;
	float edge = length(p) + .09*sin(9.*p.x+seed)*cos(8.*p.y-seed)
		+ .06*sin(13.*p.y+seed+4.*p.x);
	float density = 1.-smoothstep(.28,1.,edge);
	vec3 clay = mix(vec3(.49,.26,.19),vec3(.94,.71,.46),clamp(.72-UV.y*.62+age*.34,0.,1.));
	ALBEDO = OUTPUT_IS_SRGB ? clay : pow(clay,vec3(2.2));
	ALPHA = density * plume.z * .67 * (1.-smoothstep(.08,1.,age));
}
