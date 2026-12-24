shader_type canvas_item;
render_mode unshaded;
uniform float capacity;
uniform float seconds;
uniform int scene;
uniform sampler2D patina:source_color, filter_nearest;
varying vec4 tint;
varying vec2 local_pos;
void vertex(){
 tint=COLOR;
 local_pos=VERTEX;
}
float fall(vec2 d){return exp(-dot(d,d));}
void fragment(){
 vec4 c=COLOR;
 int w=textureSize(TEXTURE,0).x;
 bool module=w==1261;
 if(scene>0 && w>10 && tint.a>.8){
  vec2 st=1./TEXTURE_PIXEL_SIZE;
  vec2 pix=UV*st;
  vec2 p=vec2(624.-(FRAGCOORD.x/2.67949),(FRAGCOORD.y-15.)/2.68);
  float seat=smoothstep(.4,1.27,seconds);
  float shoulder=198.+27.*seat;
  if(module){
    vec2 grid=(floor(pix/2.35)+.5)*2.35;
    c=mix(c,texture(TEXTURE,grid/st)*tint,.58);
  }
  vec3 rgb=c.rgb;
  float v=dot(rgb,vec3(.26,.6,.14));
  float amber=smoothstep(.12,.48,rgb.r-rgb.b);
  float cyan=module?smoothstep(.065,.38,min(rgb.g,rgb.b)-rgb.r):0.;
  vec2 patch=vec2(330.,137.)+mod(floor(pix*.68),vec2(93.,76.));
  float grain=texture(patina,patch/vec2(1279.,720.)).g-.325;
  float metal=smoothstep(.06,.32,v);
  rgb=mix(rgb,vec3(1.02,1.,.94)*v, .10+.085*amber);
  rgb+=grain*metal*.33;
  rgb=max(rgb,vec3(.049,.058,.055));
  if(w==1672)rgb=mix(rgb,texture(TEXTURE,(floor(pix/2.)+.5)*2./st).rgb,.42);
  if(scene==1){
    float shade=smoothstep(70.,268.,p.y);
    float key=fall((p-vec2(290.,65.))/vec2(144.,117.));
    rgb*=mix(vec3(.92,.93,.94),vec3(.67,.75,.79),shade);
    rgb+=metal*key*vec3(.19,.135,.062);
    float heat=fall((p-vec2(401.,199.))/vec2(112.,69.));
    rgb+=metal*heat*vec3(.275,.147,.046)*(.68+.32*seat);
    if(module){
      rgb*=1.-.28*fall((p-vec2(shoulder,170.))/vec2(34.,18.));
      rgb*=1.-.42*fall((p-vec2(371.,225.))/vec2(21.,10.));
      rgb+=vec3(.04,.16,.17)*capacity*fall((p-vec2(345.,206.))/vec2(32.,18.))*metal;
    } else if(w==540 || w==650){
      rgb*=1.-.56*fall((p-vec2(shoulder-10.,211.))/vec2(42.,32.));
    }
  }else{
    float key=fall((p-vec2(207.,128.))/vec2(125.,151.));
    rgb*=vec3(.69,.78,.82)+key*vec3(.30,.212,.121);
    float fire=fall(vec2((seconds-2.11)*13.,0.))+fall(vec2((seconds-5.17)*13.,0.));
    float spill=fall((p-vec2(291.,225.))/vec2(109.,67.));
    rgb+=vec3(.055,.39,.45)*spill*(capacity*.48+fire)*metal;
    if(module)rgb*=1.-.34*fall((p-vec2(151.,245.))/vec2(36.,20.));
  }
  rgb+=vec3(.088,.012,0.)*metal*amber;
  if(module)rgb=mix(rgb,vec3(.075,.245,.26)+c.rgb*(.17+capacity*.84),cyan);
  c.rgb=rgb;
 }
 COLOR=c;
}
