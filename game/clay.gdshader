shader_type spatial;
render_mode ambient_light_disabled;
uniform sampler2D impressions : filter_linear, repeat_disable;
uniform float run;
uniform bool dustworks;
varying vec2 pos;
varying vec3 clay;
varying float gloss;

void vertex(){
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}
float hash(vec2 x){
	vec3 q=fract(x.xyx*vec3(.1031,.11369,.13787));
	q+=dot(q,q.yzx+19.19);
	return fract((q.x+q.y)*q.z);
}
float noise(vec2 x){
	vec2 i=floor(x), f=fract(x);
	f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
// Old compressed racing lines have fine ridges and catch the sky in the troughs.
float groove(vec2 v,float radius){
	float r=length(v)-radius;
	float width=abs(abs(r)-1.54);
	float tread=step(.44,fract(atan(v.y,v.x)*radius*2.13+width*.56));
	return (1.-smoothstep(.33,.62,width))*(.48+tread*.31+.21*sin(width*31.));
}
void fragment(){
	vec2 q=floor(pos*19.)/19.;
	vec2 radial=pos-vec2(clamp(pos.x,-run,run),0.);
	float r=length(radial);
	float a=atan(pos.y,pos.x);
	float grit=hash(q);
	float coarse=noise(q*.21);
	float tuft=noise(q*1.34);
	float n=coarse*.46+tuft*.33+.21*noise(q*4.3);
	float ripple=noise(q*vec2(2.1,5.1));
	vec2 warp=q+.09*(tuft-.5);
	float old=groove(warp+vec2(3,-8),12.)+groove(warp-vec2(11,7),14.)+groove(warp-pos+radial,28.)+groove(warp+vec2(-18,-15),7.);
	vec2 span=vec2(72.+2.*run,72.);
	float rut=texture(impressions,pos/span+.5).r;
	float edge=texture(impressions,(pos+vec2(.074,.053))/span+.5).r;
	float road=1.-smoothstep(.31,3.4,abs(r-27.6));
	float moisture=noise(q*.34+vec2(31.,16.))*.65+.19*tuft+.16*ripple+.06*old+.06*road;
	float wet=smoothstep(.51,.79,moisture);
	vec3 earth=mix(vec3(.329,.19,.195),vec3(.826,.552,.396),floor(n*10.)*.10);
	earth=mix(earth,vec3(.241,.176,.193),.56*wet);
	earth+=(grit-.5)*.057;
	earth+=vec3(.11,.092,.064)*step(.967,grit)*step(.41,tuft);
	earth-=.087*step(grit,.054);
	earth*=1.-.19*min(1.,old)*smoothstep(.2,.57,n)-.09*road;
	earth*=1.-.29*smoothstep(31.,36.,r);
	// Abraded paint, mostly worn off in the driving lanes.
	float flag=fract((a+PI)*16./PI);
	float worn=r+(tuft-.5)*.23;
	float theta=abs(mod(a+PI*.7,TAU/5.)-PI/5.);
	float star=worn*cos(theta-1.197);
	bool mark=abs(worn-8.9)<.15 || abs(worn-8.42)<.053 ||
		(worn>9.36 && worn<9.94 && flag<.18) || abs(worn-32.)<.13 ||
		(worn>32.56 && worn<33.12 && fract(a*36./PI+worn*.21)<.48) ||
		(star>1.82 && star<2.13) || (worn>6.61 && worn<7.22 && flag<.55);
	if(run>0.){
		// Double rail and a pair of faded crossing stripes in the infield.
		vec2 v=abs(pos)+.16*(tuft-.5);
		float line=abs(v.x-v.y*1.48);
		float dash=abs(pos.x)<run ? pos.x : atan(radial.y,abs(radial.x))*32.;
		mark=abs(worn-32.)<.13 || (worn>32.5 && worn<33.1 && fract(dash*.36+worn*.21)<.48)
			|| (v.x<12. && (abs(line-.56)<.25 || (line<.3 && fract(v.x*.58)<.42)))
			|| (v.x<run && abs(v.y-22.)<.14 && fract(v.x*.15)<.67);
		earth*=vec3(.91,.96,1.03);
	}
	if(dustworks){
		// Mirrored skid circles and broken lines across the long straights.
		vec2 v=abs(pos)+.23*(tuft-.5);
		vec2 ring=vec2(v.x-38.,pos.y);
		float d=length(ring);
		mark=abs(worn-32.)<.16 || abs(d-11.)<.16 ||
			(abs(d-12.)<.48 && fract(atan(ring.y,ring.x)*5.093)<.52) ||
			(abs(v.y-23.)<.24 && v.x<run && fract(v.x*.19)<.60) ||
			(v.x<3. && abs(v.y-6.+v.x*.66)<.48);
		earth*=vec3(1.14,1.04,.87);
	}
	if(mark && n+grit*.31>.555) earth=mix(earth,vec3(.95,.795,.603),.53*(1.-wet));
	// Pools reflect blue skylight and broken strips of the sunset.
	float pool=smoothstep(.69,.73,moisture);
	float shine=smoothstep(.41,.77,ripple);
	vec3 sky=mix(vec3(.231,.218,.252),vec3(.42,.511,.59),shine);
	earth=mix(earth,sky,pool*.86);
	earth+=vec3(.26,.198,.144)*step(.85,ripple)*pool;
	float depth=clamp(rut*(.94+.16*tuft),0.,1.);
	earth=mix(earth,vec3(.205,.138,.153)+.067*(grit-.5),depth*.85);
	earth+=vec3(.176,.123,.086)*max(0.,edge-rut)*(.4+grit);
	gloss=wet*(.17+.83*shine)*(1.-.82*rut);
	clay=max(earth,vec3(.025));
	ALBEDO=vec3(1.);
}
void light(){
	float sun=step(.55,ATTENUATION);
	vec3 light=mix(vec3(.55,.62,.85),vec3(1.06,1.,.965),sun);
	float spec=pow(max(0.,dot(NORMAL,normalize(VIEW+LIGHT))),18.);
	vec3 reflection=spec*gloss*sun*vec3(.30,.25,.20);
	DIFFUSE_LIGHT+=pow(clay*light+reflection,vec3(2.2));
}
