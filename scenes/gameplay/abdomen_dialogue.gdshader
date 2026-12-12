shader_type canvas_item;
render_mode unshaded;

uniform float elapsed = 0.0;
uniform int shot = 0;
uniform vec2 target = vec2(0.5);
uniform vec2 secondary = vec2(0.5);

float soft_disc(vec2 point, vec2 center, vec2 radius) {
	return 1.0 - smoothstep(0.0, 1.0, length((point - center) / radius));
}

void fragment() {
	vec2 pixel = floor(UV * vec2(836.0, 470.0)) / vec2(836.0, 470.0);
	float t = mod(elapsed, 2.4);
	vec2 sample_uv = UV;
	if (shot == 7) {
		float recoil = exp(-pow((t - 0.66) / 0.08, 2.0));
		sample_uv = (UV - vec2(0.5)) * (1.0 - recoil * 0.014) + vec2(0.5);
	}
	vec4 art = texture(TEXTURE, sample_uv);
	vec3 amber = vec3(1.0, 0.67, 0.30);
	float beam = 0.0;

	if (shot == 0 || shot == 1 || shot == 4 || shot == 5 || shot == 10 || shot == 12 || shot == 41) {
		float sweep = clamp((t - 0.28) / 0.92, 0.0, 1.0);
		vec2 cursor = mix(target, secondary, sweep);
		float active = smoothstep(0.30, 0.42, t) * (1.0 - smoothstep(1.08, 1.2, t));
		vec2 distance_to_cursor = abs(pixel - cursor);
		beam += active * 0.68 * (1.0 - smoothstep(0.002, 0.009, distance_to_cursor.x))
			* (1.0 - smoothstep(0.025, 0.105, distance_to_cursor.y));
		beam += 0.18 * active * soft_disc(pixel, cursor, vec2(0.14, 0.13));
	} else if (shot == 27 || shot == 28) {
		float slide = smoothstep(0.3, 1.2, t);
		float seam = soft_disc(pixel, target + vec2(slide * 0.07, -slide * 0.04),
			vec2(0.13, 0.022 + slide * 0.02));
		beam += seam * sin(slide * 3.14159) * 0.65;
	} else if (shot == 29) {
		float sweep = smoothstep(0.2, 1.0, t);
		vec2 scan = target + vec2(0.0, (sweep - 0.5) * 0.22);
		amber = vec3(0.49, 0.92, 0.82);
		beam += soft_disc(pixel, scan, vec2(0.10, 0.018)) * sin(sweep * 3.14159) * 0.80;
	} else if (shot == 33) {
		float descend = smoothstep(0.15, 1.35, t);
		for (int ring = 0; ring < 3; ring++) {
			float depth = float(ring);
			float pulse = exp(-pow((descend - depth * 0.27 - 0.18) * 8.0, 2.0));
			vec2 center = target + vec2(0.0, depth * 0.028);
			vec2 radius = vec2(0.12, 0.085) * (1.0 - depth * 0.20);
			float distance_to_ring = abs(length((pixel - center) / radius) - 1.0);
			beam += pulse * (1.0 - smoothstep(0.04, 0.17, distance_to_ring)) * 0.72;
		}
	} else if (shot >= 34 && shot <= 37) {
		float phase = smoothstep(0.18, 1.0, t);
		float radius = mix(0.03, 0.16, phase);
		float ring = abs(length((pixel - target) / vec2(radius, radius * 0.72)) - 1.0);
		beam += (1.0 - smoothstep(0.03, 0.18, ring)) * sin(phase * 3.14159) * 0.82;
	} else if (shot == 22) {
		float flow = fract(t * 1.25);
		vec2 leading_edge = mix(target, secondary, flow);
		beam += soft_disc(pixel, leading_edge, vec2(0.12, 0.11)) * sin(flow * 3.14159) * 0.78;
	} else if (shot == 25) {
		amber = vec3(1.0, 0.23, 0.12);
		float warning = step(0.56, fract(t * 2.0));
		beam += warning * soft_disc(pixel, target, vec2(0.085, 0.095)) * 0.76;
	} else if (shot == 13 || shot == 26 || shot == 38 || shot == 40) {
		float open_light = smoothstep(0.18, 0.95, t) * (1.0 - smoothstep(1.85, 2.4, t));
		beam += open_light * soft_disc(pixel, target, vec2(0.024 + open_light * 0.057, 0.42)) * 0.78;
	} else if (shot == 6 || shot == 42) {
		float spark_time = max(t - 0.54, 0.0);
		float burst = step(0.54, t) * (1.0 - smoothstep(0.0, 0.44, spark_time));
		beam += 0.55 * burst * soft_disc(pixel, target, vec2(0.09, 0.11));
		for (int i = 0; i < 10; i++) {
			float angle = float(i) * 2.39;
			vec2 velocity = vec2(cos(angle) * 0.20, sin(angle) * 0.29);
			vec2 spark = target + velocity * spark_time + vec2(0.0, spark_time * spark_time * 0.18);
			beam += burst * soft_disc(pixel, spark, vec2(0.004, 0.007));
		}
	} else if (shot == 7) {
		amber = vec3(1.0, 0.88, 0.62);
		for (int i = 0; i < 3; i++) {
			float travel = (t - 0.63 - float(i) * 0.085) / 0.51;
			if (travel >= 0.0 && travel < 1.0) {
				vec2 center = mix(target, secondary, travel);
				vec2 radius = mix(vec2(0.024, 0.072), vec2(0.009, 0.031), travel);
				float ring = abs(length((pixel - center) / radius) - 1.0);
				beam += (1.0 - smoothstep(0.04, 0.19, ring)) * (1.0 - travel);
			}
		}
		beam += soft_disc(pixel, target, vec2(0.095, 0.16))
			* exp(-pow((t - 0.65) / 0.082, 2.0)) * 0.79;
	} else {
		float lamp = smoothstep(0.28, 0.52, t) * (1.0 - smoothstep(1.62, 1.91, t));
		beam += lamp * soft_disc(pixel, target, vec2(0.062, 0.085)) * 0.7;
		beam += lamp * soft_disc(pixel, target, vec2(0.018, 0.026)) * 0.68;
	}
	COLOR = vec4(mix(art.rgb, amber, clamp(beam, 0.0, 0.93)), art.a);
}
