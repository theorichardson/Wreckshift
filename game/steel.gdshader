shader_type spatial;
render_mode ambient_light_disabled, cull_disabled;
uniform float top_height;
varying vec3 local;
varying vec3 steel;
float hash(vec2 v){
	vec3 a=fract(v.xyx*vec3(.321,.837,.73));
	a+=dot(a,a.yxz+13.6);
	return fract((a.x+a.y)*a.z);
}
void vertex(){
	local=VERTEX;
}
void fragment(){
	vec2 p=abs(local.xz);
	p=vec2(min(p.x,p.y),max(p.x,p.y));
	if(p.x>p.y*.414214) p=vec2(p.y-p.x,p.x+p.y)*.707107;
	vec2 q=floor(p*20.);
	float grit=hash(q);
	float patch=hash(floor(p*vec2(5.,2.)));
	float plate=hash(floor(p*vec2(.5,.46)));
	float rust=step(1.355,patch*.39+grit*.75+plate*.47+abs(p.x)*.086);
	float ridge=fract(p.y*2.24);
	steel=mix(vec3(.243,.27,.313),vec3(.47,.52,.566),plate*.5+grit*.17+.17);
	steel+=.066*step(.81,ridge)-.074*step(ridge,.16);
	steel+=.081*step(.88,abs(sin(p.x*4.)))*patch;
	steel*=.68+.32*step(.046,mod(p.x,2.));
	if(abs(local.y-top_height)<.001) steel*=.72+.23*step(.46,fract((local.x+local.z)*1.8));
	steel=mix(steel,vec3(.476,.244,.166)*(.67+.48*grit),rust*.83);
	steel*=.63+.37*smoothstep(.0,.51,local.y);
	ALBEDO=vec3(1.);
}
void light(){
	float sun=step(.5,ATTENUATION)*step(.03,dot(NORMAL,LIGHT));
	float glint=pow(max(0.,dot(NORMAL,normalize(LIGHT+VIEW))),17.);
	vec3 c=steel*mix(vec3(.63,.682,.83),vec3(1.09,1.,.922),sun);
	c+=sun*glint*vec3(.38,.30,.24);
	DIFFUSE_LIGHT+=pow(c,vec3(2.2));
}
