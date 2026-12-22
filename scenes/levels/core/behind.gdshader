shader_type canvas_item;
varying vec2 point;
uniform bool ring = false;
void vertex(){
 point = VERTEX;
}
void fragment(){
 vec2 p = point;
 float x = abs(p.x-836.);
 // Keep the existing causeway, dais and docking station in front.
 float bridge = smoothstep(0.,6.,x-(104.+.091*(p.y-590.))) ;
 float disk = smoothstep(1.,1.04,length(vec2(x,p.y-523.)/vec2(377.,161.)));
 float mask = min(disk,max(bridge,1.-smoothstep(550.,600.,p.y)));
 mask *= smoothstep(123.,144.,x+max(0.,340.-p.y));
 mask *= 1.-smoothstep(770.,813.,x);
 mask *= 1.-smoothstep(925.,941.,p.y);
 if(ring){
   mask *= smoothstep(180.,371.,x+max(0.,p.y-350.));
 }else{
   mask *= smoothstep(240.,365.,x+max(0.,p.y-285.));
 }
 COLOR.a *= mask;
}
