shader_type canvas_item;
render_mode unshaded;

uniform vec4 atlas_cell;
uniform vec2 cell_origin;
uniform vec4 tooth_bounds;
uniform vec2 correction;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec2 point = UV / TEXTURE_PIXEL_SIZE - atlas_cell.xy + cell_origin;
	vec2 middle = tooth_bounds.xy + tooth_bounds.zw * 0.5;
	float travel = dot(correction, correction);
	float along = clamp(dot(point - middle, correction) / max(travel, 0.001), 0.0, 1.0);
	vec2 nearest = middle + correction * along;
	vec2 outside = max(abs(point - nearest) - tooth_bounds.zw * 0.5, vec2(0.0));
	float weight = 1.0 - smoothstep(0.0, 5.0, length(outside));
	vec2 source = point - cell_origin - correction * weight;
	source = clamp(source, vec2(0.5), atlas_cell.zw - vec2(0.5));
	COLOR = texture(TEXTURE, (atlas_cell.xy + source) * TEXTURE_PIXEL_SIZE) * tint;
}
