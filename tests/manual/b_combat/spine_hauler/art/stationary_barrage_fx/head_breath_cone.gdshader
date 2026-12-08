shader_type canvas_item;
render_mode unshaded;

#include "res://addons/pixelfx_particles/shaders/pixel.gdshaderinc"

uniform vec2 size;
uniform float age = 0.0;
uniform float front = 0.0;
uniform float tail = 0.0;
uniform float fade = 1.0;
uniform float reach = 640.0;
uniform float half_width = 118.0;
uniform vec4 mouth : source_color = vec4(1.0, 0.93, 0.68, 1.0);
uniform vec4 yellow : source_color = vec4(1.0, 0.68, 0.25, 1.0);
uniform vec4 orange : source_color = vec4(0.98, 0.39, 0.10, 1.0);
uniform vec4 ember : source_color = vec4(0.66, 0.19, 0.07, 1.0);
uniform vec4 ash : source_color = vec4(0.31, 0.105, 0.06, 1.0);

float hash_cell(vec2 p) {
	return fract(sin(dot(p, vec2(21.07, 78.27))) * 43758.54);
}

float noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 k = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash_cell(cell), hash_cell(cell + vec2(1.0, 0.0)), k.x),
		mix(hash_cell(cell + vec2(0.0, 1.0)), hash_cell(cell + vec2(1.0, 1.0)), k.x), k.y);
}

void fragment() {
	vec2 p = floor(vec2(UV.x, UV.y - 0.5) * size / 2.0) * 2.0 + 1.0;
	float run = p.x / reach;
	if (run < 0.0 || run > 1.0 || p.x < tail - 36.0 || p.x > front) {
		discard;
	}
	// Each sheet follows the same advancing front. The grooves track different tongues of flame.
	float bend = sin(run * 11.0 - age * 17.0) * run * 10.0;
	float width = mix(5.0, half_width, pow(run, 0.86));
	float cross = (p.y - bend) / width;
	float away = abs(cross);
	float bank = noise(vec2(p.x * 0.045 - age * 20.0, cross * 7.6));
	float roll = noise(vec2(p.x * 0.080 - age * 29.0, p.y * 0.082 + cross * 3.0));
	float fine = noise(vec2(p.x * 0.131 - age * 33.0, p.y * 0.16));
	float tongue = pow(0.5 + 0.5 * sin(cross * 23.0 + run * 6.0
		+ sin(run * 17.0 - age * 11.0) * run), 3.0);
	float outer = 0.77 + bank * 0.18 + tongue * 0.13 - fine * 0.07;
	float tip = front - reach * (0.040 + away * 0.13) * (0.75 + bank * 0.55);
	if (away > outer + 0.06 || p.x > tip + fine * 20.0) {
		discard;
	}
	float heat = (1.0 - run) * 0.41 + (1.0 - away) * 0.26
		+ roll * 0.32 + bank * 0.10 + tongue * 0.16 - fine * 0.095;
	float lip = (1.0 - smoothstep(0.0, 68.0, p.x)) * (1.0 - away) * 0.55;
	heat += lip;
	vec4 color = ash;
	if (heat > 0.26) color = ember;
	if (heat > 0.39) color = orange;
	if (heat > 0.55) color = yellow;
	if (heat > 0.76) color = mouth;
	float rim = 1.0 - smoothstep(max(0.2, outer - 0.30), outer + 0.06, away);
	float draw_tail = smoothstep(tail - 36.0, tail + 6.0, p.x);
	float draw_tip = 1.0 - smoothstep(tip - 18.0, tip + 20.0, p.x);
	color.a *= fade * rim * draw_tail * draw_tip * (0.64 + bank * 0.36);
	if (pfx_pixel(color, FRAGCOORD.xy)) {
		discard;
	}
	COLOR = color;
}
