shader_type canvas_item;
render_mode unshaded;

uniform vec2 size;
uniform float age = 0.0;
uniform float extent = 0.0;
uniform float fade = 1.0;
uniform float radius = 103.0;
uniform float squash = 0.54;
uniform bool breath = false;
uniform float half_width = 118.0;
uniform vec4 char_color : source_color = vec4(0.20, 0.07, 0.045, 1.0);
uniform vec4 ember_color : source_color = vec4(0.82, 0.20, 0.05, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.54, 0.13, 1.0);

float hash_cell(vec2 p) {
	return fract(sin(dot(p, vec2(35.25, 123.54))) * 25417.35);
}

void fragment() {
	vec2 origin = vec2(0.0, 0.5);
	if (!breath) {
		origin.x = 0.5;
	}
	vec2 p = floor((UV - origin) * size / 2.0) * 2.0 + 1.0;
	vec2 cell = floor(p / vec2(8.0, 5.0));
	float roughness = hash_cell(cell);
	float distance_to_edge;
	if (breath) {
		float width = mix(6.0, half_width, pow(clamp(p.x / radius, 0.0, 1.0), 0.86));
		distance_to_edge = max(abs(p.y) / width, p.x / max(extent, 0.1));
		if (p.x < 1.0 || p.x > radius) {
			discard;
		}
	} else {
		distance_to_edge = length(vec2(p.x, p.y / squash)) / max(extent, 0.1);
	}

	distance_to_edge += (roughness - 0.30) * 0.20;
	if (distance_to_edge > 1.0) {
		discard;
	}
	float foot = 1.0 - smoothstep(0.38, 1.0, distance_to_edge);
	float spot = max(0.0, sin(cell.x * 1.61 + cell.y * 2.31 - age * (4.0 + roughness * 4.0)));
	float cracks = hash_cell(floor(p / 2.0) + vec2(6.0, 17.0));
	vec4 color = char_color;
	float alpha = (0.20 + 0.28 * foot) * (0.63 + roughness * 0.37);
	if (roughness > 0.71 && cracks + spot * 0.17 > 0.67) {
		color = ember_color;
		alpha = 0.42 + spot * 0.40;
		if (spot * roughness > 0.67) {
			color = hot_color;
		}
	}
	COLOR = vec4(color.rgb, alpha * fade * (0.34 + foot * 0.66));
}
