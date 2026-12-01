shader_type canvas_item;

uniform bool clip_rim = false;
uniform vec2 rim_origin;
uniform vec2 rim_outward;
uniform float body_midline;
varying vec2 world_point;

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float across = dot(world_point - rim_origin, rim_outward);
	if (clip_rim && across >= 0.0 && across <= 20.0 && world_point.y >= body_midline) {
		discard;
	}
}
