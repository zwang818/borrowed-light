shader_type canvas_item;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 step_uv = TEXTURE_PIXEL_SIZE;
	vec4 texel = texture(TEXTURE, UV);
	vec3 neighbors = texture(TEXTURE, UV + vec2(step_uv.x,0.)).rgb
		+ texture(TEXTURE, UV - vec2(step_uv.x,0.)).rgb
		+ texture(TEXTURE, UV + vec2(0.,step_uv.y)).rgb
		+ texture(TEXTURE, UV - vec2(0.,step_uv.y)).rgb;
	vec3 edge = clamp(texel.rgb - neighbors * 0.25, vec3(-0.06), vec3(0.065));
	vec3 metal = texel.rgb + edge * 0.95;
	float value = dot(metal, vec3(0.30,0.55,0.15));
	vec3 steel = mix(vec3(0.031,0.055,0.105),vec3(0.39,0.51,0.68),smoothstep(0.035,0.51,value));
	steel += vec3(0.61,0.50,0.34) * smoothstep(0.47,0.94,value);
	float brass = smoothstep(-0.03,0.10,metal.r-metal.b);
	COLOR = vec4(mix(metal,steel,0.40*(1.0-brass)),texel.a) * tint;
}
