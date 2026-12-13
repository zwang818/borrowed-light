shader_type canvas_item;
varying vec2 local;
void vertex() {
	local = VERTEX;
}
void fragment() {
	vec2 cell = floor(local);
	vec3 seed = fract(vec3(cell.xyx)*0.1031);
	seed += dot(seed,seed.yzx+33.33);
	float grain = fract((seed.x+seed.y)*seed.z);
	float temper = sin(dot(cell,vec2(0.036,0.013)));
	COLOR.rgb *= 0.95 + 0.14*temper + 0.24*(grain-0.5);
}
