shader_type canvas_item;
render_mode unshaded;
uniform sampler2D hall : source_color, filter_linear;
uniform float t;
uniform int id;
const vec2 size=vec2(1672.,941.);
const vec3 amber=vec3(1.,.55,.115);
const vec3 mint=vec3(.26,.84,.87);
float fall(float d){return exp(-d*d);}
float spot(vec2 p,vec2 a,vec2 r){return fall(length((p-a)/r));}
float step2(float u,float v,float w,float x){return smoothstep(u,v,x)*(1.-smoothstep(v,w,x));}
vec2 turn(vec2 p,vec2 a,float k){
 return mat2(vec2(cos(k),sin(k)),vec2(-sin(k),cos(k)))*(p-a)+a;
}
float box(vec2 p,vec2 r){vec2 b=abs(p)-r;return 1.-smoothstep(0.,1.25,max(b.x,b.y));}
void fragment(){
 vec2 p=UV*size;
 float x=p.x,y=p.y;
 vec3 c=texture(TEXTURE,UV).rgb;
 if(id==41){
  vec2 q=p*.5;
  if(q.x>357. && q.x<480. && q.y>233. && q.y<413.)c=mix(c,texture(TEXTURE,vec2(451.+(x-714.)*.765,y)/size).rgb,smoothstep(233.,237.,q.y)*(1.-smoothstep(396.,413.,q.y))*smoothstep(357.,364.,q.x)*(1.-smoothstep(473.,480.,q.x)));
  if(q.x>405. && q.x<430. && q.y>211. && q.y<=236.)c=texture(TEXTURE,(p+vec2(-87.,0.))/size).rgb;
  float light=step2(.36,.57,1.02,t)*.68+smoothstep(.82,1.26,t);
  c*=1.-.39*(1.-light)*spot(p,vec2(830,257),vec2(268,132));
  c+=amber*.22*light*spot(p,vec2(814,207),vec2(185,40));
  c+=mint*.47*step2(1.23,1.82,3.15,t)*fall((distance(p,vec2(900,292))-22.)/6.);
 }else if(id==42){
  vec2 hub=vec2(1259.,483.);
  float r=distance(p,hub);
  float delay=mod(atan(y-hub.y,x-hub.x)-2.38+6.283,6.283)/6.283;
  float a=smoothstep(.55,2.1,t);
  float light=step2(.43,1.86,3.83,t);
  c+=mint*fall((r-66.)/10.)*light*(.20+.58*smoothstep(delay-.04,delay,a));
  c+=mint*fall(r/55.)*.56*step2(1.43,2.02,3.74,t);
  c+=amber*spot(p,vec2(539,877),vec2(52,20))*.85*step2(1.82,2.15,3.64,t);
  c+=amber*spot(p,vec2(708,386),vec2(40))*.44*step2(2.13,2.41,3.93,t);
  c+=mint*spot(p,vec2(1180,543),vec2(37))*.34*light;
  c+=mint*spot(p,vec2(887,322),vec2(51,32))*.45*step2(2.33,2.78,3.56,t);
 }else if(id==43){
  // Index rotates about its knuckle; retain the paper rules beneath it.
  float point=.196*(1.-smoothstep(1.22,2.04,t))+.031*step2(2.06,2.14,2.35,t)+.122*smoothstep(5.33,6.47,t);
  vec2 base=vec2(844.,751.);
  vec2 axis=normalize(vec2(-53.,-35.));
  vec2 v=vec2(dot(p-base,axis),dot(p-base,vec2(-axis.y,axis.x)));
  vec2 h=turn(p,base,point);
  vec2 w=vec2(dot(h-base,axis),dot(h-base,vec2(-axis.y,axis.x)));
  if(point>.00001 && x>777. && v.x>12. && length(v-vec2(clamp(v.x,5.,62.),0.))<19.2){
   if(y<732. && x>778.)c=texture(TEXTURE,vec2(705.+mod(x,16.),y)/size).rgb;
   else c=texture(TEXTURE,vec2(720.+mod(x,33.),y)/size).rgb;
  }
  if(w.x>0. && length(w-vec2(clamp(w.x,5.,62.),0.))<16.7)c=mix(c,texture(TEXTURE,h/size).rgb,smoothstep(0.,10.,w.x));
  float row=577.+61.*smoothstep(.35,.86,t)+61.*smoothstep(1.15,1.93,t);
  float glow=step2(.1,1.8,6.72,t);
  c+=vec3(.14,.086,.019)*box(p-vec2(542,row),vec2(244,23))*glow*c;

  if(y>723. && y<729. && x>=727. && x<727.+54.*smoothstep(2.06,2.65,t))c=mix(c,vec3(.41,.18,.04),.91);
  c+=amber*spot(p,vec2(757,703),vec2(64,52))*glow*.21*c;
  c+=amber*spot(p,vec2(1246,450),vec2(31))*.46*step2(2.1,2.35,3.7,t);
  c+=amber*spot(p,vec2(1196,866),vec2(49,16))*.54*step2(4.15,4.74,6.71,t);
 }else if(id==51){
  float power=smoothstep(.14,.51,t);
  float fill=smoothstep(.32,1.84,t);
  if(distance(p,vec2(936,306))<68.)c=texture(TEXTURE,turn(p,vec2(936,306),-fill*2.51)/size).rgb;
  vec2 b=vec2(x-790.+.21*(y-383.),y-383.-.13*(x-790.));
  if(b.x>0. && b.x<258. && abs(b.y)<11.){
   float n=floor(b.x/21.5);
   c=(n<floor(fill*12.01)?vec3(1.,.72,.18):vec3(.24,.15,.065))*(mod(b.x,21.5)<2.?.29:1.);
  }
  if(y>182.+.094*(x-760.) && y<456.+.12*(x-730.) && x>750.-(y-200.)*.21 && x<1159.-(y-230.)*.19)c*=.06+.94*power;
  for(int i=0;i<3;i++){
   float j=float(i);
   float on=smoothstep(.24+.55*j,.37+.55*j,t);
   c*=1.-.91*(1.-on)*spot(p,vec2(859.+33.*j,569.+5.*j),vec2(15.));
   c+=amber*on*.32*spot(p,vec2(859.+33.*j,569.+5.*j),vec2(22.));
  }
  c+=amber*.57*spot(p,vec2(1021.,559.),vec2(27.,58.))*step2(.0,.21,.92,t);
  c+=mint*.57*spot(p,vec2(1345.,433.),vec2(50.))*smoothstep(1.72,2.02,t);
 }else if(id==52){
  float on=smoothstep(.17,.46,t);
  // The actual password entry belongs to interaction_sheet.
  for(int i=0;i<4;i++){
   vec2 d=p-vec2(1228.+44.*float(i),315.);
   float bar=box(d-vec2(0,11),vec2(14,1.7));
   c+=amber*on*(.13*fall(length(d)/19.)+bar*(i==0?.74+.24*cos(9.*t):.45));
  }
  c+=amber*.22*spot(p,vec2(1285,604),vec2(25,21))*step2(.5,.93,1.7,t);
 }else if(id==53){
  float m=smoothstep(.44,2.22,t);
  float z=abs(x-836.);
  if(y>199. && y<788. && z<510.){
   float side=sign(x-836.);
   float edge=14.+max(y-699.,0.)+m*224.;
   float src=z-m*224.;
   if(src>14.+max(y-699.,0.)){
    vec2 q=vec2(836.+side*src,y);
    if(y>245. && y<700.){
     vec2 hub=vec2(836.+side*242.,465.);
     if(distance(q,hub)<98.)q=turn(q,hub,-side*.90*smoothstep(.03,.43,t));
    }
    c=texture(TEXTURE,q/size).rgb;
   }else{
    vec2 uv=vec2(1014.+z*1.38,48.+(y-199.)*1.46);
    vec3 inner=texture(hall,uv/size).rgb;
    vec3 tunnel=inner*vec3(.75,.84,.89)+vec3(.016,.03,.044);
    c=mix(vec3(1.,.88,.53),tunnel,smoothstep(.01,.53,m));
    c+=amber*.68*fall((z-edge)/21.);
   }
  }
  if(y>=788.)c+=amber*.28*m*fall(z/(280.+.48*(y-788.)));
 }
 COLOR=vec4(c,1.);
}
