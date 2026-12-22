shader_type canvas_item;
varying float height;
void vertex(){
 height = clamp(.5 - VERTEX.y/220.,0.,1.);
}
void fragment(){
 float v=dot(COLOR.rgb,vec3(.29,.56,.15));
 vec3 tint=mix(vec3(.35,.38,.62),vec3(.68,.65,.76),height);
 vec3 c=COLOR.rgb*.17+v*tint*.92;
 c+=vec3(.47,.34,.2)*smoothstep(.69,1.,height)*v;
 COLOR.rgb=c;
}
