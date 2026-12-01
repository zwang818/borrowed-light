// Boss-scale adaptation of PixelFX Godot fire/fireball. See addons/pixelfx_particles/LICENSE.
// The fireball's head (the original's head()): a ball whose outline churns and whose heat swirls in a spiral, white
// at the heart, swept back into an egg behind, with a crisp hot rim on its leading edge. Coordinates are px from the
// ball's centre (`center` from shape(), plus `offset` keyed for its bob); key `t` 0 -> 1 over the loop.
shader_type canvas_item;

#include "res://addons/pixelfx_particles/shaders/pixel.gdshaderinc"

uniform vec2 size = vec2(24.0);
uniform vec2 offset = vec2(0.0);
uniform float t = 0.0;
uniform float radius = 5.0;
uniform float seed = 5.0;
uniform vec4 h0 : source_color = vec4(1.0);
uniform vec4 h1 : source_color = vec4(1.0);
uniform vec4 h2 : source_color = vec4(1.0);
uniform vec4 h3 : source_color = vec4(1.0);
uniform vec4 h4 : source_color = vec4(1.0);
uniform vec4 h5 : source_color = vec4(1.0);
uniform vec4 h6 : source_color = vec4(1.0);

float hsh(float i, float s) {
	return fract(sin(i * 127.1 + s * 311.7) * 43758.5453);
}

// smooth value noise in [-1, 1] repeating every `period` cells
float pnoise(float x, float period, float s) {
	float i = floor(x);
	float f = x - i;
	float u = f * f * (3.0 - 2.0 * f);
	float a = hsh(mod(i, period), s);
	float b = hsh(mod(i + 1.0, period), s);
	return (a + (b - a) * u) * 2.0 - 1.0;
}

void fragment() {
	vec2 p = floor(UV * size * 0.5) * 2.0 + 1.0 - size * 0.5 - offset;
	float d = length(p);
	float th = atan(p.y, p.x);
	float back = max(0.0, -cos(th));
	float a = th / 6.28318530718;
	float fold = pnoise(a * 9.0 + t * 9.0, 9.0, seed);
	float wave = pnoise(a * 5.0 - t * 10.0, 5.0, seed + 1.0);
	float bump = 4.15 * fold + 2.15 * wave;
	float rim = radius * (1.0 + 0.40 * back * back) + bump;
	if (d > rim) {
		discard;
	}
	float phase = a * 5.0 - t * 10.0 + d * 0.073;
	float swirl = pnoise(phase, 5.0, seed + 2.0);
	float curls = pnoise(a * 12.0 + t * 12.0 + d * 0.127, 12.0, seed + 4.0);
	float heat = (1.0 - d / rim) * 0.88 + 0.31 * swirl + 0.067 * curls + 0.13 * (1.0 - back);
	vec4 c = heat > 0.77 ? h0 : heat > 0.59 ? h1 : heat > 0.45 ? h2 : heat > 0.32 ? h3 : heat > 0.18 ? h4 : heat > 0.075 ? h5 : h6;
	if (rim - d < 2.0 && back < 0.38 && fold > 0.30 && wave > -0.55) {
		c = mix(c, h3, 0.78);
	}
	float filament = abs(pnoise(phase * 2.0 - 0.8, 10.0, seed + 5.0));
	if (heat > 0.27 && heat < 0.62 && filament < 0.12 && curls > 0.36) {
		c = mix(c, h1, 0.49);
	}
	if (pfx_pixel(c, FRAGCOORD.xy)) {
		discard;
	}
	COLOR = c;
}
