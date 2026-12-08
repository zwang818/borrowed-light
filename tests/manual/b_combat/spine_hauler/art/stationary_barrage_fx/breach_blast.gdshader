shader_type canvas_item;

#include "res://addons/pixelfx_particles/shaders/pixel.gdshaderinc"

uniform vec2 size = vec2(120.0, 106.0);
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec4 rim : source_color = vec4(0.31, 0.13, 0.12, 1.0);
uniform vec4 scarlet : source_color = vec4(0.68, 0.22, 0.10, 1.0);
uniform vec4 orange : source_color = vec4(0.96, 0.43, 0.13, 1.0);
uniform vec4 amber : source_color = vec4(1.0, 0.72, 0.32, 1.0);
uniform vec4 hot : source_color = vec4(1.0, 0.94, 0.72, 1.0);

float lobe(vec2 p, vec2 center, float radius, float squash) {
	vec2 local = (p - center) * vec2(1.0, squash);
	return radius - length(local);
}

void fragment() {
	vec2 p = floor(UV * size) + vec2(0.5) - size * 0.5;
	float expansion = mix(0.26, 1.0, smoothstep(0.0, 0.59, progress));
	float breakup = smoothstep(0.36, 0.94, progress);
	float open = 1.0 + breakup * 0.22;
	float shrink = 1.0 - breakup * 0.49;
	vec2 q = p / expansion;
	float m = lobe(q, vec2(0.0, -2.0), 17.0 * shrink, 0.93);
	m = max(m, lobe(q, vec2(-22.0, 0.0) * open, 13.0 * shrink, 1.20));
	m = max(m, lobe(q, vec2(24.0, 2.0) * open, 15.0 * shrink, 1.22));
	m = max(m, lobe(q, vec2(-16.0, -15.0) * open, 13.0 * shrink, 0.96));
	m = max(m, lobe(q, vec2(16.0, -16.0) * open, 16.0 * shrink, 1.05));
	m = max(m, lobe(q, vec2(-5.0, -27.0) * open, 14.0 * shrink, 0.89));
	m = max(m, lobe(q, vec2(4.0, 9.0) * open, 13.0 * shrink, 1.41));
	vec2 cell = floor(p / 2.0);
	float grain = fract(sin(dot(cell, vec2(47.17, 23.64))) * 43758.5453);
	m = m * expansion + grain * 2.3 - 1.15;
	if (m < 0.0) {
		discard;
	}
	float heat = m - breakup * 4.6 + grain * 1.2;
	vec4 pigment = rim;
	if (heat > 1.3) {
		pigment = scarlet;
	}
	if (heat > 3.0) {
		pigment = orange;
	}
	if (heat > 5.6) {
		pigment = amber;
	}
	if (heat > 7.4 && progress < 0.38) {
		pigment = hot;
	}
	pigment.a *= (1.0 - smoothstep(0.56, 1.0, progress)) * COLOR.a;
	if (pfx_pixel(pigment, FRAGCOORD.xy)) {
		discard;
	}
	COLOR = pigment;
}
