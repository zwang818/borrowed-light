shader_type canvas_item;
uniform float energy = 1.0;
uniform vec2 drift;
uniform float time;
uniform vec2 feet;
void fragment(){
 vec2 p=UV*vec2(1672.,941.);
 vec2 d=p-vec2(836.,497.);
 float far_layer=smoothstep(1.,1.15,length(d/vec2(370.,190.)))*smoothstep(132.,185.,abs(d.x)+max(0.,600.-p.y));
 float rim=smoothstep(565.,760.,abs(d.x)+max(0.,200.-p.y)*.45);
 vec2 offset=drift*far_layer*(1.-1.55*rim)*smoothstep(0.,.04,min(min(UV.x,UV.y),min(1.-UV.x,1.-UV.y)));
 vec3 c=texture(TEXTURE,UV+offset*TEXTURE_PIXEL_SIZE).rgb;
 float beat=.94+.06*sin(time*1.7);
 float falloff=smoothstep(560.,975.,p.y);
 c*=1.-.19*falloff;
 vec2 spot=(d+vec2(0.,24.))/vec2(155.,68.);
 float reflection=exp(-dot(spot,spot));
 float spill=exp(-length((d+vec2(0.,53.))/vec2(290.,300.)));
 c+=energy*beat*(reflection*vec3(.20,.147,.038)+spill*vec3(.14,.097,.024));
 // Cast away from the suspended light, bounded by the two walking surfaces.
 vec2 axis=normalize(feet-vec2(836.,321.));
 vec2 rel=p-feet;
 float reach=length(feet-vec2(836.,321.))*.36+41.;
 float u=dot(rel,axis)/reach;
 float side=abs(dot(rel,vec2(axis.y,-axis.x)));
 float width=(14.+u*33.)*mix(.68,1.,falloff);
 float penumbra=2.+max(u,0.)*12.;
 float shade=(1.-smoothstep(width-penumbra,width+penumbra,side))*smoothstep(-.05,.025,u)*(1.-smoothstep(.36,1.,u));
 float floor_mask=max(1.-smoothstep(.95,1.,length(d/vec2(329.,111.))),smoothstep(560.,595.,p.y)*(1.-smoothstep(67.,73.,abs(d.x)-.086*(p.y-590.))));
 c=mix(c,vec3(.105,.108,.23),floor_mask*shade*.67);
 COLOR=vec4(c*mix(0.53,1.0,energy),1.);
}
