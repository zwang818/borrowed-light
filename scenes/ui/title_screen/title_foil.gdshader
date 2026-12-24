shader_type canvas_item;
render_mode unshaded;

varying vec2 local_point;
uniform bool after_sync = false;

void vertex() {
	local_point = VERTEX;
}

void fragment() {
	// The same engraved face reflects the light on the plain.
	vec2 cell = floor(local_point * 0.68);
	float grain = fract(52.982 * fract(dot(cell, vec2(0.06711, 0.00584))));
	float depth = smoothstep(47.0, 147.0, local_point.y + local_point.x * 0.044);
	vec3 tint = mix(vec3(1.0,0.974,0.864),vec3(0.85,0.63,0.35),depth);
	if (!after_sync) {
		tint = mix(vec3(0.99,1.0,1.0),vec3(0.69,0.81,0.93),depth);
	}
	float sweep = mod(TIME * 86.0, 790.0) - 100.0;
	float glint = 1.0 - smoothstep(0.0, 33.0, abs(local_point.x + local_point.y * 0.36 - sweep));
	tint += glint * vec3(0.13,0.18,0.26);
	tint -= (0.015 + 0.045*depth)*grain;
	tint -= 0.21*step(0.989,grain)*depth;
	COLOR.rgb *= tint;
}
