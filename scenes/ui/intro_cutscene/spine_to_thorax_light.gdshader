shader_type canvas_item;
render_mode unshaded, blend_add;

uniform vec2 lamp_position = vec2(0.16, 0.27);
uniform vec3 lamp_color = vec3(1.0, 0.55, 0.24);

void fragment() {
	vec2 offset = (UV - lamp_position) * vec2(1.77, 1.0);
	float halo = exp(-dot(offset, offset) * 118.0);
	float flicker = 0.65 + 0.22 * sin(TIME * 5.1) + 0.13 * sin(TIME * 13.7);
	vec2 grid = vec2(18.0, 10.0);
	vec2 drift = UV * grid + vec2(-TIME * 0.17, TIME * 0.11);
	vec2 cell = floor(drift);
	float seed = fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
	vec2 mote = fract(drift) - vec2(0.2 + 0.55 * seed, 0.2 + 0.45 * fract(seed * 8.14));
	float dust = (1.0 - smoothstep(0.006, 0.025, length(mote))) * pow(seed, 4.0);
	COLOR = vec4(lamp_color, halo * 0.11 * flicker + dust * 0.32 * (0.45 + halo));
}
