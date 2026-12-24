shader_type canvas_item;
render_mode unshaded;
uniform int page;
uniform sampler2D steel : source_color, filter_linear;
uniform float t;
float blob(vec2 p,vec2 c,float r){vec2 d=(p-c)/r;return exp(-dot(d,d));}
void fragment(){
 vec2 dim=vec2(624.,351.);
 vec2 p=UV*dim;
 if(page>0)p.x=624.-p.x;
 vec2 a=p;
 vec3 l=vec3(0.);
 float x=p.x,y=p.y;
 if(page==1){

  if(x>49. && x<397. && y<294.){
   float u=272.+mod((x-50.)*.217,49.);
   a=vec2(u,72.+mod((y+47.)*.57,61.));
   if(y<32. && x<186.)a=p;
   if(x<95. && y<45.)a=p;
   if(x<64. && y<145.)a=p;
   if(x>235. && y<57.)a=p;
   if(y>=45. && y<54.)a=vec2(u,48.+y-45.);
   if(y>=144. && y<150.)a=vec2(u,y);
   if(x>245. && y<46.)a=p;
    if(x<258. && y>50. && y<56.)a=vec2(u,68.);
   if(x>59. && x<72. && y<76.)a=p;
   if(x>253. && x<272. && y<142.)a=p;
   if(y>=267. && x>202.)a=p;
   if(y>=266. && x<59.)a=p;
   if(y>=253. && x>=326.)a=p;
   if(x>=326. && y<164.)a=p;
   if(x>389. && y<171.)a=p;
   if(x>=329. && y>=164. && y<251.){
     a=vec2(321.+mod(x,6.),72.+mod(y,55.));
     if(x>371.)a=vec2(425.+(x-371.)*.6,143.+mod(y-164.,12.));
     if(x>392.)a=vec2(401.+(397.-x),y);
   }
   if(x>=327. && y>=249.)a=p;
  }
  float k=smoothstep(1.,1.35,t);
  l+=vec3(.92,.48,.08)*blob(p,vec2(453.,201.),34.)*k*.63;
  l+=vec3(.26,.8,.85)*blob(p,vec2(325.,204.),30.)*smoothstep(1.3,2.8,t)*.32;
 }else{

  if(x<303. && y>95.){
    if(x<194.)a.x=624.-x;
    if(y<179. && x>175.)a=p;
    if(x<35. && y<246.)a=p;
    if(y<171. && x>171.)a=p;
    if(y<135. && abs(x-151.)>16.)a=p;
    if(x>=194.) a.x=759.-x;
    if(x>190. && y<206.)a=p;
    if(x>190. && x<213. && y<203.)a=p;
    if(x<204. && x>119. && y<135. && abs(x-151.)>18.)a=p;
    if(x>181. && y>261.)a.x=759.-x;
    if(x>286. && y>262.)a=p;
    if(x>=134. && y>=136. && y<206. && x<180.)a.x=759.-x;
    if(x>173. && y<194.)a=p;
    if(x>126. && x<174. && y<142.)a=vec2(132.-abs(x-151.),min(132.,y));
    if(y<135. && abs(x-151.)<17.)a.x=132.-abs(x-151.);
    if(x>140. && x<304. && y>181.)a.x=759.-x;
    if(x>186. && y<204.)a=p;
    if(x>181. && y<205. && x<212.)a=p;
    if(x>140. && x<209. && y>185.)a.x=759.-x;
  }
  float hit=exp(-(t-2.31)*(t-2.31)*81.)+exp(-(t-5.37)*(t-5.37)*64.);
  l+=vec3(.27,.91,1.)*hit*blob(p,vec2(382.,201.),50.);
 }
 COLOR=vec4(texture(TEXTURE,a/dim).rgb+l,1.);
 if(page==1 && x>=49. && x<397. && y<294.){
   bool plate = x>=53. && y>=45. && (x<326. || (y>=164. && y<246. && x<394.));
   if(y>=267. && x>=202.)plate=false;
   if(y<45. && x>=78. && x<255.)plate=true;
   if(x<71. && y<73.)plate=false;
   if(plate){
     vec2 st=vec2(163.+(x-53.)*.67,5.+y*.439);
     vec3 wall=texture(steel,st/vec2(640.,360.)).rgb;
     COLOR=vec4(wall*vec3(.88,.91,.94)+l,1.);
   }
 }

}
