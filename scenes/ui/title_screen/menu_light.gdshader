shader_type canvas_item;
render_mode unshaded;

// Use screen-independent units so the little perforations follow the button.
uniform vec2 extent = vec2(292.0,52.0);
uniform float age = 1.0;
uniform bool pressed = false;
uniform float keep_solid = 170.0;

float grain(vec2 p) {
	return fract(52.982 * fract(dot(p,vec2(0.06711,0.00584))));
}

void fragment() {
	vec2 p = UV * extent;
	float travel = 1.0 - exp(-age*13.0);
	float slide = (1.0-travel)*19.0;
	float x = p.x + 0.26*p.y + slide;
	float fringe = smoothstep(keep_solid, extent.x+10.0,x);
	float pixel = grain(floor(p/3.0));
	float dissolve = smoothstep(0.20,0.80,fringe+0.52*(pixel-0.5));
	float alpha = (1.0-0.96*fringe)*(1.0-0.78*dissolve);
	vec3 metal = mix(vec3(0.868,0.915,0.95),vec3(0.57,0.685,0.775),0.24*UV.y+0.74*UV.x);
	metal -= grain(floor(p))*0.021;
	float streak = 1.0-smoothstep(0.0,36.0,abs(x - mix(-65.0,440.0,min(age*1.65,1.0))));
	metal += vec3(0.085,0.084,0.08)*streak;
	// Shallow cut in the leading corners, bright top lip and inset lower seam.
	float edge = min(p.y,extent.y-p.y);
	alpha *= smoothstep(4.0,5.0,p.x+edge);
	metal += 0.115*(1.0-smoothstep(0.0,1.7,p.y));
	metal -= 0.06*(1.0-smoothstep(0.0,1.0,abs(extent.y-p.y-3.5)));
	COLOR = vec4(metal*(pressed ? 0.88 : 1.0), alpha);
}
