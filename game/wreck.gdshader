shader_type spatial;
render_mode unshaded;
varying vec3 local;
varying float metal;
void vertex(){
	local=VERTEX;
	metal=COLOR.r;
}
void fragment(){
	// Scorched engine, bare steel cage and surviving hazard bands on the rails.
	vec3 paint=mix(vec3(.17,.16,.20),vec3(.76,.79,.78),smoothstep(.01,.14,metal));
	if(local.y>4.92) paint=vec3(.91,.80,.59);
	if((abs(local.x)>.77 && local.y<4.1) || abs(local.z)>3.32){
		paint=mix(vec3(.21,.18,.20),vec3(1.,.61,.18),step(.41,fract(local.z*1.28+local.x*.9)));
	}
	float up=(mat3(INV_VIEW_MATRIX)*NORMAL).y;
	ALBEDO=paint*(.72+.28*max(up,0.));
}
