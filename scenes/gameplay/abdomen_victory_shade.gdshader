shader_type canvas_item;
render_mode unshaded;

varying float opacity;
uniform vec3 shade_tint = vec3(0.031, 0.055, 0.067);

void vertex() {
	opacity = COLOR.a;
}

void fragment() {
	vec2 from_center = (UV - vec2(0.5)) * vec2(1.15, 1.2);
	vec2 from_title = abs(UV - vec2(0.5, 0.273));
	float vignette = smoothstep(0.25, 0.70, length(from_center)) * 0.31;
	float strip = (1.0 - smoothstep(0.028, 0.133, from_title.y))
		* (1.0 - smoothstep(0.186, 0.356, from_title.x)) * 0.64;
	float shade = mix(0.17, 1.0, max(vignette, strip));
	COLOR = vec4(shade_tint, shade * opacity);
}
