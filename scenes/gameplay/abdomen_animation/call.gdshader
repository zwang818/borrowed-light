shader_type canvas_item;
render_mode unshaded;
uniform float time_s;
uniform int page;
uniform sampler2D head : source_color, filter_linear, repeat_disable;
uniform sampler2D body : source_color, filter_linear, repeat_disable;
uniform sampler2D shade : source_color, filter_linear, repeat_disable;
float pulse(float x,float a,float w){float d=(x-a)/w;return exp(-d*d);}
float bounds(vec2 v){return step(0.,min(v.x,v.y))*(1.-step(1.,max(v.x,v.y)));}
void fragment(){
 vec2 uv=UV;
 float t=time_s;
 float brightness=0.0;
 if(page==1){
  vec2 q=vec2(abs(uv.x-.5),uv.y);
  float rail=smoothstep(.05,.39,q.x)*(1.-smoothstep(.09,.18,abs(q.y-.67)));
  float kick=pulse(t,1.1,.16)+.6*pulse(t,3.45,.2);
  uv.x+=sign(uv.x-.5)*rail*kick*.009;
  uv.y-=rail*kick*.004*sin(t*40.);
  brightness=rail*kick*.07;
 }else if(page==2){
  float d=uv.y-(.845-.539*uv.x);
  float s=smoothstep(.4,1.82,t);
  float n=1.-smoothstep(.16,.39,abs(uv.x-.52));
  uv.y-=s*n*smoothstep(-.004,.004,d)*.009;
  brightness=pulse(d,.008,.012)*n*(.23*pulse(t,1.3,.36)-.07*s);
 }else if(page==3){
  float y=.07+.55*smoothstep(.25,3.8,t);
  brightness=.18*pulse(uv.x,.5,.045+.13*uv.y)*pulse(uv.y,y,.09)*pulse(t,2.,1.4);
 }
 vec4 bg=texture(TEXTURE,uv);
 bg.rgb+=vec3(1.,.85,.59)*brightness;
 if(page==0||page==4){
  bool last=page==4;
  vec2 xy=UV*vec2(1279.,720.);
  vec2 b=last?vec2(562.,494.):vec2(573.,493.);
  vec2 h=last?vec2(559.,428.):vec2(568.,396.);
  vec2 bs=vec2(textureSize(body,0));
  vec2 hs=vec2(textureSize(head,0));
  float nod=last?(1.-smoothstep(2.4,4.0,t)):(smoothstep(1.5,2.4,t)-.14*smoothstep(2.4,2.9,t));
  float lean=last?-.024*pulse(t,3.12,.56):.043*pulse(t,.88,.52);
  vec2 delta=xy-h-hs*vec2(.5,.94);
  vec2 headuv=mat2(vec2(cos(lean),-sin(lean)),vec2(sin(lean),cos(lean)))*delta/hs+vec2(.5,.94-.036*nod);
  headuv.x+=smoothstep(.62,1.,1.-headuv.y)*.02*sin(13.*t)*pulse(t,last?3.95:2.4,.38);
  vec4 a=texture(shade,(xy-b-vec2(0.,last?51.:76.))/vec2(textureSize(shade,0)));
  vec4 m=texture(body,(xy-b)/bs);
  vec4 o=texture(head,headuv);
  o.a*=bounds(headuv);
  m.a*=bounds((xy-b)/bs);
  a.a*=bounds((xy-b-vec2(0.,last?51.:76.))/vec2(textureSize(shade,0)));
  float light=last?smoothstep(.1,1.3,t):pulse(t,1.31,.15)+.35*pulse(t,1.62,.16);
  float pool=length((xy-b-bs*vec2(.5,1.01))/(bs*vec2(.78,.21)));
  bg.rgb+=vec3(1.,.8,.44)*light*.32*max(0.,1.-pool);
  bg.rgb=mix(bg.rgb,a.rgb,a.a);
  m.rgb+=light*vec3(.19,.13,.043)*smoothstep(.61,1.,(xy.y-b.y)/bs.y);
  bg.rgb=mix(bg.rgb,m.rgb,m.a);
  bg.rgb=mix(bg.rgb,o.rgb,o.a);
 }
 COLOR=bg;
}
