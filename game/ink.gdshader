shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled;
void vertex(){
	VERTEX += NORMAL * .013;
}
void fragment(){
	ALBEDO = vec3(.076,.077,.108);
}
