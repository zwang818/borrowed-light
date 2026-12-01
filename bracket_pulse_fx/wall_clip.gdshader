shader_type canvas_item;

#include "res://addons/pixelfx_particles/shaders/half_plane.gdshaderinc"

void vertex() {
	pfx_world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	if (pfx_is_clipped()) {
		discard;
	}
}
