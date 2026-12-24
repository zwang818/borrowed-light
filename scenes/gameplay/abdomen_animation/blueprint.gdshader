shader_type canvas_item;
render_mode unshaded;
uniform float t;
uniform int page;
uniform sampler2D head : source_color, filter_linear, repeat_disable;
uniform sampler2D part : source_color, filter_linear, repeat_disable;
uniform vec2 pos;
float pulse(float d,float r){return exp(-d*d/(r*r));}
vec2 rot(vec2 v, float z){return mat2(vec2(cos(z),sin(z)),vec2(-sin(z),cos(z)))*v;}
void fragment(){
 vec2 p=UV*vec2(670.,377.07);
 vec4 c=texture(TEXTURE,UV);
 vec2 s=UV*vec2(1672.,941.);
 float x=s.x,y=s.y;
 vec2 b=s;
 if(page==2 && x>730. && x<956. && y>648. && y<901.){
   b.x=651.+mod(x,69.);
   if(y>835. && y<880.) b.x=662.+mod(x,49.);
   if(y>875.)b=vec2(x,914.+mod(y,19.));
 }
 if(page==3){
   float a=x-300.,d=y-420.;
   if(d<95. && d> -48. && abs(a-548.)<144.) b.x=300.+(a<548.?364.-mod(548.-a,19.):725.+mod(a-548.,21.));
   if(d<95. && d>=61. && abs(a-548.)<144.) b.x=300.+365.+mod(a,18.);
   if(d>=95. && d<475. && a>391. && a<737.){
     float pitch=126.+.132*d;
     float z=mod(a-535.+pitch*.5,pitch)-pitch*.5;
     float u=535.-pitch+z;
     if(d<302. && u>388.) u=364.+mod(z,17.);
     if(d<302. && a>600.)u=349.+mod(1080.-a,35.);
     if(a>655. && d<140.)u=a;
     if(a>723. && d<183.)u=a;
     if(d<302. && a>600. && a<655.)u=350.+mod(a,32.);
     b.x=300.+u;
   }
 }
 if(page==4 && x>805. && x<1137. && y>564.){
   if(y<577.) b.x=(x>850. && x<885.)?832.:x;
   else if(y<581.) b.x=(x>850. && x<885.)?832.:x;
   else if(y<680.) b=vec2(830.+mod(x,147.),445.+mod(y,24.));
   else if(y<707.) b.x=723.+mod(x,63.);
   else if(y<838.) b.x=729.+mod(x,66.);
   else b=vec2(1129.+mod(x,6.),861.+mod(y,29.));
 }
 c=texture(TEXTURE,b/vec2(1672.,941.));
 vec2 q=p;
 float angle=0.;
 float down=0.;
 float light=0.;
 vec3 lamp=vec3(1.,.69,.25);
 if(page==0){
  float move=smoothstep(.75,1.6,t)-.15*smoothstep(1.62,1.86,t);
  angle=.055*smoothstep(.28,.98,t)-.021*smoothstep(1.9,2.5,t);
  down=.036*smoothstep(.55,1.33,t);
  q=rot(p-vec2(411.,196.),-.235*move)+vec2(411.,196.);
  light=pulse(length(p-vec2(422.,304.)),14.)*pulse(t-1.82,.41)*.25;
 }else if(page==1){
  float k=smoothstep(.4,2.7,t);
  vec2 spot=mix(vec2(257.,139.),vec2(332.,124.),min(1.,k*2.));
  spot=mix(spot,vec2(409.,186.),max(0.,k*2.-1.));
  light=.48*pulse(length(p-spot),12.)*smoothstep(.19,.55,t)*(1.-smoothstep(2.7,3.2,t));
  light+=.38*pulse(distance(p,vec2(455.,259.)),21.)*pulse(t-3.3,.46);
  angle=.076*smoothstep(.87,2.85,t)-.04*smoothstep(3.65,4.6,t);
 }else if(page==2){
  float on=smoothstep(.65,.94,t);
  float z=smoothstep(1.1,2.05,t)-smoothstep(2.35,3.36,t);
  q.y-=z*12.;
  light=on*(.4*pulse(length(p-vec2(158.,175.)),6.)+.24*pulse(length((p-vec2(337.,159.))*vec2(.4,1.)),22.));
  down=-.029*smoothstep(.76,1.7,t);
  angle=-.038*pulse(t-1.33,.77);
 }else if(page==3){
  float lift=smoothstep(.2,.68,t)-smoothstep(.7,1.33,t);
  q=rot(p-vec2(322.,278.),-.057*lift)+vec2(322.,278.);
  angle=-.041*pulse(t-.63,.32)+.025*pulse(t-1.23,.19);
  down=.034*pulse(t-1.29,.22);
  light=.16*smoothstep(1.34,1.77,t)*pulse(length((p-vec2(346.,103.))*vec2(.31,1.)),24.);
 }else{
  float touch=0.;
  q=rot(p-vec2(349.,276.),.0*touch)+vec2(349.,276.);
  angle=-.043*smoothstep(.2,.91,t)+.084*smoothstep(4.4,5.16,t);
  light=.25*pulse(length((p-vec2(347.,217.))*vec2(.58,1.)),13.)*pulse(t-1.7,.41);
  light+=.45*pulse(length(p-vec2(501.,163.)),24.)*(pulse(t-4.62,.16)+.66*pulse(t-4.96,.21));
 }
 c.rgb+=lamp*light;
 vec4 m=texture(part,q/vec2(670.,377.07));
 if(page!=3)c.rgb=mix(c.rgb,m.rgb,m.a);
 vec2 sz=vec2(textureSize(head,0));
 vec2 h=rot((UV*vec2(1672.,941.)-pos)/sz-vec2(.5,.94+down),-angle)+vec2(.5,.94);
 vec4 o=texture(head,h);
 if(page==0){
  float blink=smoothstep(.54,.615,t)-smoothstep(.68,.75,t);
  vec2 e=h.x<.644?vec2(.465,.716):vec2(.804,.723);
  vec2 d=(h-e)/vec2(h.x<.644?.102:.076,.128);
  if(length(d)<1.045 && abs(d.y)>1.03-blink*1.08)o.rgb=mix(o.rgb,vec3(.889,.784,.666)-vec3(.05*d.y),smoothstep(.01,.16,blink));
  if(blink>.86 && abs(d.x)<.88 && abs(d.y-.095+.17*d.x*d.x)<.066)o.rgb=vec3(.10,.074,.05);
  o.rgb+=vec3(.06,.032,.003)*(1.-h.x)*o.r;
 }
 if(min(h.x,h.y)<0.||max(h.x,h.y)>=1.)o.a=0.;
 if(page<2)c.rgb=mix(c.rgb,o.rgb,o.a);
 COLOR=c;
}
