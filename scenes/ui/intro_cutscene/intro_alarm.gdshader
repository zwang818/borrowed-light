shader_type canvas_item;
render_mode unshaded;

uniform float phase = 0.0;
uniform vec2 left_lamp = vec2(0.23, 0.17);
uniform vec2 right_lamp = vec2(0.78, 0.17);

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float throb = 1.0 - smoothstep(0.07, 0.72, phase);
	vec2 uv = UV;
	// Shift the metal on each side inward on the same beat as the alarm.
	float side = smoothstep(0.028, 0.16, abs(UV.x - 0.5));
	float edge = smoothstep(0.0, 0.06, min(UV.x, 1.0 - UV.x));
	uv.x += sign(UV.x - 0.5) * throb * side * edge * 0.010;
	vec4 art = texture(TEXTURE, uv);
	vec2 aspect = vec2(3.0, 1.0);
	float lamp_dist = min(length((uv - left_lamp) * aspect), length((uv - right_lamp) * aspect));
	float light = (1.0 - smoothstep(0.012, 0.125, lamp_dist)) * throb;
	art.rgb += vec3(0.37, 0.115, 0.024) * light;
	COLOR = art * tint;
}
