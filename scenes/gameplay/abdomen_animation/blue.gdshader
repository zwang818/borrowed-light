shader_type canvas_item;
render_mode unshaded;
uniform float t;
float bell(float x){return exp(-x*x);}
float pulse(float start,float peak,float end,float x){return smoothstep(start,peak,x)*(1.-smoothstep(peak,end,x));}
void fragment(){
 vec2 p=UV*vec2(1672.,941.);
 vec3 c=texture(TEXTURE,UV).rgb;
 vec3 ice=vec3(.24,.91,.95);
 float read=smoothstep(.16,1.07,t);
 float hit=pulse(.16,.85,1.2,t);
 vec2 pos=p-vec2(925.,417.);
 float r=length(pos);
 float ang=atan(pos.x,-pos.y);
 float arc=smoothstep(1.0,1.51,t)*6.30;
 float lock=smoothstep(1.43,1.69,t);
 float wave=bell((p.x-352.-572.*read)/46.)*bell((p.y-416.)/30.);
 c+=ice*hit*wave*(.25+.68*(1.-c.g));
 c+=ice*(1.-smoothstep(arc,arc+.07,abs(ang)*2.))*bell((r-83.)/3.)*.76*smoothstep(.96,1.07,t);
 c+=ice*bell(r/60.)*.39*pulse(1.22,1.48,1.87,t);
 vec2 jack=p-vec2(1347.,418.);
 float d=length(jack);
 float fill=smoothstep(1.52,1.98,t);
 float front=bell((d-(1.-fill)*90.)/10.)*pulse(1.5,1.76,2.09,t);
 float on=.36+.64*fill;
 c*=1.-(1.-on)*(1.-smoothstep(60.,74.,d));
 c+=ice*(.38*front+(.33*pulse(1.67,1.97,2.42,t)+.11*fill)*bell(d/58.)+.33*lock*bell((d-88.)/3.));
 float lamp=bell(length((p-vec2(632.,832.))/vec2(21.,10.)));
 float tip=bell(length(p-vec2(735.,499.))/17.);
 c+=vec3(.56,.32,.07)*(lamp*pulse(1.94,2.16,2.63,t)+tip*pulse(1.84,2.03,2.44,t));
 COLOR=vec4(c,1.);
}
