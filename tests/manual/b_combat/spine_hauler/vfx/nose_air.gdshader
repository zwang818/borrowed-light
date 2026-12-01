shader_type canvas_item;
render_mode unshaded;

uniform vec2 rect_px = vec2(205.0, 110.0);
uniform vec2 rect_origin = vec2(-140.0, -55.0);
uniform float strength : hint_range(0.0, 1.0, 0.01) = 1.0;
uniform float active_time = -1.0;
uniform float pixel_step : hint_range(1.0, 2.0, 1.0) = 2.0;
uniform vec4 air_edge : source_color = vec4(0.55, 0.62, 0.64, 1.0);
uniform vec4 air_core : source_color = vec4(0.88, 0.91, 0.89, 1.0);

float band(float distance, float centre, float width) {
	return 1.0 - smoothstep(width * 0.45, width, abs(distance - centre));
}

float flow_marks(float coordinate, float clock, float speed) {
	float phase = fract(coordinate - clock * speed);
	return smoothstep(0.06, 0.25, phase) * (1.0 - smoothstep(0.61, 0.88, phase));
}

void fragment() {
	float clock = active_time < 0.0 ? TIME : active_time;
	vec2 p = (floor(UV * rect_px / pixel_step) + 0.5) * pixel_step + rect_origin;
	// Project the forward half of an ellipsoid. The rear plane fades out into the wake.
	vec2 centre = vec2(-37.0, -3.0);
	vec2 radii = mix(vec2(66.0, 33.0), vec2(90.0, 43.0), strength);
	vec2 q = (p - centre) / radii;
	float r = length(q);
	if (q.x < 0.0 || r > 1.05 || strength < 0.01) {
		discard;
	}
	float theta = atan(abs(q.y), max(q.x, 0.001));
	float rear_fade = smoothstep(0.0, 0.29, q.x);
	float depth = sqrt(max(0.0, 1.0 - r * r));
	float bank = q.y < 0.0 ? 1.0 : 0.77;

	// Keep the outer arc readable as one cap. Flecks drift from its nose toward both shoulders.
	float flash = flow_marks(theta * 2.45 + (q.y > 0.0 ? 0.24 : 0.0), clock, 4.9);
	float nose = 1.0 - smoothstep(0.18, 0.87, theta);
	float contour = band(r, 0.974, 0.043) * (0.40 + 0.19 * nose + 0.26 * flash);
	float cap_veil = band(r, 0.925, 0.16) * (0.12 + 0.10 * nose);

	// Depth picks two broken ridges across the curved surface. Neither draws a rear closure.
	float flow = flow_marks(theta * 3.3 + depth * 1.2 + (q.y > 0.0 ? 0.22 : 0.0), clock, 4.1);
	float second = flow_marks(theta * 4.6 - depth * 0.75 + 0.48, clock, 5.3);
	float ridge = band(r + sin(theta * 4.3 - clock * 7.0) * 0.013, 0.842, 0.026) * flow * 0.33;
	float ripple = band(r, 0.69, 0.021) * second * smoothstep(0.18, 0.53, theta) * 0.21;

	float alpha = (max(contour, cap_veil + ridge + ripple) + cap_veil * 0.15) * rear_fade * bank * strength;
	if (alpha < 0.022) {
		discard;
	}
	float tint = clamp(contour * 1.04 + ridge * 0.65 + nose * 0.18, 0.0, 1.0);
	vec4 ink = mix(air_edge, air_core, tint);
	COLOR = vec4(ink.rgb, ink.a * alpha * COLOR.a);
}
