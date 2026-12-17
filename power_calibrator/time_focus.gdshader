shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_nearest;
uniform float focus : hint_range(0.0, 1.0) = 0.0;
uniform float pulse : hint_range(0.0, 1.0) = 1.0;
uniform vec2 source = vec2(0.5);

void fragment() {
	vec3 deck = textureLod(screen, SCREEN_UV, 0.0).rgb;
	float tone = dot(deck, vec3(0.299, 0.587, 0.114));
	float edge = smoothstep(0.48, 1.34, length(SCREEN_UV * 2.0 - 1.0));
	vec3 dim = mix(deck, vec3(tone), 0.23) * 0.75;
	dim = mix(dim, vec3(0.01, 0.035, 0.085), 0.28 * edge);
	float distance_px = length((SCREEN_UV - source) / SCREEN_PIXEL_SIZE) * SCREEN_PIXEL_SIZE.y;
	float wave = 1.0 - smoothstep(0.003, 0.017, abs(distance_px - 0.63 * pulse));
	vec3 arc = vec3(0.09, 0.63, 0.6) * wave * (1.0 - pulse) * 0.46;
	COLOR = vec4(mix(deck, dim, focus) + arc, 1.0);
}
