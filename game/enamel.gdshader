shader_type spatial;
render_mode ambient_light_disabled;
uniform vec3 paint : source_color;
uniform float damage;
varying vec3 pigment;
varying vec3 pos;
varying flat float finish;
varying vec3 base;

float grit(vec3 p){
	vec3 v=fract(p*vec3(.1071,.11379,.13287));
	v+=dot(v,v.yzx+23.43);
	return fract((v.x+v.y)*v.z);
}
void vertex(){
	pigment=1.055*pow(max(COLOR.rgb,vec3(.0032)),vec3(1./2.4))-.055;
	pos=VERTEX;
	finish=0.;
	if (distance(pigment,vec3(.925,.502,.325))<.034){
		pigment=paint;
		finish=1.;
	} else if(distance(pigment,vec3(.686,.314,.231))<.034){
		pigment=paint*vec3(.81,.72,.74);
		finish=1.;
	} else if (distance(pigment,vec3(.161,.259,.349))<.036){
		finish=2.;
	} else if(distance(pigment,vec3(.25,.224,.231))<.034 || distance(pigment,vec3(.161,.149,.188))<.028) {
		finish=3.;
	} else if(distance(pigment,vec3(1.,.945,.78))<.024 || distance(pigment,vec3(.757,.267,.196))<.03){
		finish=4.;
	}
}
void fragment(){
	vec3 cell=floor(pos*vec3(23.,28.,21.));
	float speck=grit(cell);
	float spread=grit(floor(pos*7.));
	base=pigment;
	if(finish==3.){
		// Mud packs the tread and clings in patches to the sidewalls.
		float dirt=step(.84-spread*.28,speck);
		base=mix(base,vec3(.346,.238,.201)+spread*.069,dirt*clamp((length(pos.yz)-1.06)*1.8,0.,.82));
	} else if(finish==1. || length(pigment)>1.32){
		float chip=grit(floor(pos*vec3(7.,32.,13.)));
		float wear=.093+.23*damage;
		base=mix(base,vec3(.25,.19,.19),step(1.-wear,chip*.4+speck*.6));
		base*=1.-damage*.29;
		base=mix(base,vec3(.39,.255,.177),step(.947-.09*damage,speck)*spread);
	}
	ALBEDO=vec3(1.);
}
void light(){
	float sun=dot(NORMAL,LIGHT);
	float up=(mat3(INV_VIEW_MATRIX)*NORMAL).y;
	float sky=step(-.07,up);
	float bright=step(.46,ATTENUATION);
	vec3 shade=mix(vec3(.43,.43,.56),vec3(.72,.78,.87),sky);
	shade=mix(shade,vec3(.96,.91,.845),step(.055,sun)*bright);
	shade+=vec3(.148,.119,.079)*step(.61,sun)*bright;
	float rim=1.-clamp(dot(NORMAL,VIEW),0.,1.);
	float glint=dot(NORMAL,normalize(LIGHT+VIEW));
	vec3 c=base*shade;
	if(finish==2.){
		float h=(mat3(INV_VIEW_MATRIX)*reflect(-VIEW,NORMAL)).y;
		c=mix(vec3(.082,.108,.164),vec3(.24,.391,.469),step(.08,h));
		c+=vec3(.435,.353,.29)*step(.47,h);
	}else if(finish==4.){
		c=base*vec3(1.35,1.13,1.03);
	}else{
		float gloss=finish==3.?.081:.34;
		c+=vec3(1.,.92,.787)*step(.969,glint)*bright*gloss;
		c+=vec3(.12,.13,.144)*step(.825,rim);
	}
	DIFFUSE_LIGHT+=pow(c,vec3(2.2));
}
