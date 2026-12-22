shader_type spatial;
render_mode unshaded,cull_disabled;
uniform vec3 pigment : source_color;
uniform float depth;
void fragment(){
 vec3 n=NORMAL*(FRONT_FACING?1.:-1.);
 float light=max(0.,dot(n,normalize(vec3(-VERTEX.x,8.-VERTEX.y,-10.-VERTEX.z))));
 float near_side=smoothstep(-16.,-6.,VERTEX.z);
 float value=dot(pigment,vec3(.3,.5,.2));
 vec3 steel=vec3(.88,.94,1.39)*value*(.64+floor(light*6.)*.145);
 ALBEDO=mix(vec3(.10,.13,.23),steel,depth*(.66+.14*near_side));
}
