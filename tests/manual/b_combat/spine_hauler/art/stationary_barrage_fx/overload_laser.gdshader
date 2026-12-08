shader_type canvas_item;
render_mode unshaded;

#include "res://addons/pixelfx_particles/shaders/pixel.gdshaderinc"

uniform float beam_length = 640.0;
uniform float effect_age = 0.18;
uniform float power = 1.0;
uniform vec4 core_white : source_color = vec4(1.0, 0.96, 0.80, 1.0);
uniform vec4 core_gold : source_color = vec4(1.0, 0.67, 0.26, 1.0);
uniform vec4 bright_copper : source_color = vec4(0.99, 0.35, 0.10, 1.0);
uniform vec4 rail_red : source_color = vec4(0.82, 0.15, 0.07, 1.0);
uniform vec4 corona_red : source_color = vec4(0.60, 0.11, 0.045, 1.0);

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(91.7, 233.1))) * 43758.5453);
}

void fragment() {
	vec2 pos = vec2(UV.x * beam_length, (UV.y - 0.5) * 48.0);
	float tip = beam_length * smoothstep(0.0, 0.045, effect_age);
	if (pos.x > tip) {
		discard;
	}

	vec2 px = floor(pos / 1.5 + 0.5) * 1.5;
	float time = floor(effect_age * 30.0) / 30.0;
	float fade = smoothstep(0.0, 0.035, effect_age) * (1.0 - smoothstep(0.48, 0.79, effect_age));
	float shoulder = mix(0.72, 1.0, smoothstep(0.0, 76.0, px.x));
	shoulder *= mix(0.66, 1.0, smoothstep(0.0, 23.0, tip - pos.x));
	float width = (4.0 + power * 5.5) * shoulder * (0.54 + 0.46 * fade);
	float spine = abs(px.y);
	float wave = px.x * 0.145 - time * 74.0;
	float pulse = sin(wave) * 0.56 + sin(wave * 0.69 - time * 19.0) * 0.44;
	float rim = abs(px.y - sin(px.x * 0.077 - time * 61.0) * 1.35);
	float flicker = grain(vec2(floor((px.x - time * 540.0) / 14.0), floor(px.y / 1.5)));
	vec4 ink = corona_red;

	if (spine <= max(1.2, width * 0.27)) {
		ink = core_white;
	} else if (spine <= width * (0.48 + 0.09 * pulse)) {
		ink = pulse > 0.75 ? core_white : core_gold;
	} else if (rim <= width * (0.73 + 0.15 * pulse)) {
		ink = pulse > 0.42 ? core_gold : bright_copper;
	} else if (rim <= width * (1.05 + 0.15 * pulse) && flicker > 0.20) {
		ink = flicker > 0.82 ? bright_copper : rail_red;
	} else {
		ink.a *= 0.28 * (1.0 - smoothstep(width, width + 11.0, spine));
	}

	ink.a *= fade * mix(0.61, 1.0, power);
	if (pfx_pixel(ink, FRAGCOORD.xy)) {
		discard;
	}
	COLOR = ink;
}
