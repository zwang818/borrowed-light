shader_type spatial;
render_mode unshaded,cull_disabled;
uniform vec3 pigment : source_color;
uniform bool luminous;
void fragment(){
 vec3 n=normalize(NORMAL)*(FRONT_FACING?1.:-1.);
 vec3 to_core=normalize(vec3(0.,0.,-10.)-VERTEX);
 float inner=max(0.,dot(n,to_core));
 float edge=pow(max(0.,dot(n,normalize(to_core+VIEW))),14.);
 float v=dot(pigment,vec3(.32,.58,.1));
 vec3 metal=mix(vec3(.19,.16,.22),vec3(.86,.79,.82),v);
 metal+=vec3(.16,.058,-.047)*(pigment.r-pigment.b);
 vec3 c=metal*(vec3(.73,.73,.86)+vec3(.32,.29,.19)*inner+.14*n.y);
 c+=vec3(.26,.19,.10)*edge;
 ALBEDO=luminous?vec3(1.,.925,.785):c;
}
