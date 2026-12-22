shader_type canvas_item;
render_mode blend_add;
uniform float time;
void fragment(){
 vec2 p=(UV-.5)*vec2(840.,660.)+vec2(0.,110.);
 float r=length(p);
 float beat=.94+sin(time*1.7)*.06;
 float h=max(0.,p.y);
 float angle=atan(p.x,h+1.);
 float rays=.91+.045*sin(angle*35.+.38*sin(time))+.045*sin(angle*73.+time*.16);
 float beam=smoothstep(0.,65.,h)*(1.-smoothstep(97.,350.,h))*exp(-pow(abs(p.x)/(42.+h*.51),2.))*rays;
 float halo=exp(-r*r/15700.)*.23+exp(-r/42.)*.46;
 vec3 c=vec3(1.,.69,.42)*(halo+.182*beam)*beat;
 c+=vec3(1.,.9,.79)*.92*exp(-r/21.);
 COLOR=vec4(c*(1.-smoothstep(170.,220.,-p.y)),1.);
}
