shader_type canvas_item;
render_mode unshaded;

uniform float smoke = 0.0;
uniform float ground_flame = 0.0;
uniform float age = 0.0;

float cell_noise(vec2 v) {
	return fract(sin(dot(v, vec2(127.1, 311.7))) * 43758.54);
}

void fragment() {
	vec4 ink = COLOR;
	vec2 uv = (floor(UV * 18.0) + 0.5) / 18.0;
	vec2 p = (uv - 0.5) * 2.0;
	float wobble = cell_noise(floor((p + 1.0) * 4.0)) - 0.5;
	float shape = length(vec2(p.x * (1.0 + 0.28 * abs(p.y)), p.y)) + wobble * 0.23;
	float lobe1 = length((p - vec2(-0.32, -0.1)) * vec2(1.25, 1.65)) + wobble * 0.28;
	float lobe2 = length((p - vec2(0.20, 0.38)) * vec2(1.4, 1.75));
	shape = min(shape, min(lobe1, lobe2) + 0.06);
	if (ground_flame > 0.5) {
		float rise = 1.0 - uv.y;
		float bend = sin(rise * 7.0 - age * 18.0) * (0.11 + 0.22 * rise);
		float half_width = mix(0.59, 0.04, rise * rise);
		float left = abs(p.x - bend) / max(half_width, 0.07);
		shape = max(left, abs((uv.y - 0.49) * 2.1) * 0.88) + wobble * .15;
	}
	if (shape > 0.97) {
		discard;
	}
	if (smoke > 0.5) {
		float coverage = floor((1.0 - smoothstep(0.37, 1.0, shape)) * 6.0) / 6.0;
		vec3 ash = ink.rgb * (0.64 + (1.0 - shape) * 0.42 + wobble * 0.20);
		COLOR = vec4(ash, ink.a * coverage);
	} else {
		vec3 outer = ink.rgb * vec3(0.57, 0.25, 0.14);
		vec3 inside = ink.rgb * vec3(1.0, 0.76, 0.54);
		vec3 hot = mix(inside, vec3(1.0, 0.72, 0.39), 0.27);
		vec3 c = shape < 0.40 ? hot : (shape < 0.74 ? inside : outer);
		COLOR = vec4(c, ink.a * (shape < 0.81 ? 1.0 : 0.70));
	}
}
