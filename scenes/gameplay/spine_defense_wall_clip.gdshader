shader_type canvas_item;

uniform vec3 surface;
varying vec2 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	if (dot(surface.xy, world_point) + surface.z < 0.0) {
		discard;
	}
}
