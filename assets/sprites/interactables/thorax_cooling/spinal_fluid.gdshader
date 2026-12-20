shader_type canvas_item;
render_mode unshaded;

// In source texels, relative to the full mask. The reservoir can share a
// canvas with the steel shell without scaling the fluid or its pixel grid.
uniform vec4 liquid_rect = vec4(0.0);
uniform float level : hint_range(0.0, 1.0) = 0.0;
uniform float seconds = 0.0;
uniform float agitation : hint_range(0.0, 1.0) = 0.0;
uniform float inlet : hint_range(0.0, 1.0) = 0.0;
uniform float drain : hint_range(0.0, 1.0) = 0.0;
uniform float heat : hint_range(0.0, 1.0) = 0.0;
// Pressure-vessel idle clips can loop. Free-running mixing tanks keep zero.
uniform float loop_seconds = 0.0;

float seed(vec2 v) {
	vec3 p = fract(v.xyx * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// One bubble per sparse cell. A displaced lane has a fixed upward speed,
// with a new size, start position and lifetime for each particle.
float bubbles(vec2 p, float below, float t, float spacing) {
	float lane = floor(p.x / 7.0);
	float speed = 9.0 + 11.0 * seed(vec2(lane, 4.0));
	vec2 cell = vec2(7.0, spacing);
	vec2 q = vec2(p.x, p.y + t * speed + seed(vec2(7.0, lane)) * spacing);
	vec2 id = floor(q / cell);
	float rnd = seed(id + 4.87);
	float rad = rnd > 0.81 ? 1.7 : (rnd > 0.49 ? 1.15 : 0.5);
	vec2 center = vec2(3.5 + 1.25 * sin(t * 3.6 + id.y + lane),
		mix(0.24, 0.76, seed(id + 2.41)) * spacing);
	vec2 d = floor(mod(q, cell)) - floor(center);
	if (below - d.y < rad + 1.0 || length(d) > rad) {
		return 0.0;
	}
	if (rad > 1.5 && length(d) < 0.8) {
		return -0.18;
	}
	return d.x + d.y < 1.0 ? 0.86 : 0.38;
}

float cycle_bubbles(vec2 p, float below, float phase, float height, float boil) {
	float lane = floor(p.x / 5.0);
	float n = seed(vec2(lane + 53.0, boil * 7.0 + 2.0));
	float turns = 1.0 + step(0.65, n) + boil;
	float h = fract(phase * turns + n);
	float cx = floor(lane * 5.0 + 2.5 + 1.25 * sin(6.283185 * (phase + n)));
	vec2 d = p - vec2(cx, floor((1.0 - h) * height));
	float radius = mix(0.6, 1.15, step(0.52, n));
	return below - d.y > radius && length(d) <= radius ? (d.y < 1.0 ? 0.75 : 0.32) : 0.0;
}

void fragment() {
	vec2 size = liquid_rect.z > 0.0 ? liquid_rect.zw : 1.0 / TEXTURE_PIXEL_SIZE;
	vec2 p = floor(UV / TEXTURE_PIXEL_SIZE) - liquid_rect.xy;
	float mask = COLOR.a;
	if (mask < 0.01 || level <= 0.0 || any(lessThan(p, vec2(0.0))) || any(greaterThanEqual(p, size))) {
		discard;
	}

	float t = floor(seconds * 24.0 + 0.001) / 24.0;
	float u = (p.x + 0.5) / size.x;
	float x = 2.0 * u - 1.0;
	float ripple = sin(6.283 * u + 6.2 * t) * 0.63 + sin(13.2 * u - 8.7 * t) * 0.37;
	float phase = fract(t / max(0.001, loop_seconds));
	if (loop_seconds > 0.0) {
		ripple = sin(6.283185 * (u + 2.0 * phase)) * 0.63 + sin(6.283185 * (2.1*u - 3.0*phase)) * 0.37;
	}
	float wave = ripple * (0.59 + min(3.3, size.x * 0.09) * agitation + 0.65 * heat);
	float funnel = max(0.0, 1.0 - abs(x + sin(23.0 * t) * 0.075) * 4.0);
	wave += drain * funnel * funnel * min(5.0, size.y * level * 0.32);
	float surface = clamp(floor((1.0 - level) * size.y + 0.5 + wave), 0.0, size.y);
	float below = p.y - surface;
	float jet = abs(p.x - floor(size.x * 0.83 + sin(t * 17.0 + p.y * 0.15) * 0.7));
	float streak = fract(p.y * 0.075 - t * 4.3);
	if (below < 0.0) {
		if (inlet < 0.01 || jet > floor(1.05 + inlet * 1.2)) {
			discard;
		}
		vec3 stream = mix(vec3(0.12, 0.66, 0.78), vec3(0.76, 1.0, 1.0), step(jet, 0.1) * step(0.34, streak));
		COLOR = vec4(stream, mask * inlet * (jet > 1.0 ? 0.50 : 0.9));
	} else {
		float depth = floor(12.0 * below / max(1.0, size.y - surface)) / 12.0;
		float wall = floor(6.0 * x * x) / 6.0;
		vec3 cyan = mix(vec3(0.16, 0.82, 0.87), vec3(0.015, 0.29, 0.45), depth);
		cyan *= 1.0 - 0.43 * wall;
		cyan += vec3(0.05, 0.075, 0.066) * step(abs(x + 0.52), 0.065);
		float particle;
		if (loop_seconds > 0.0) {
			particle = cycle_bubbles(p, below, phase, size.y, 0.0);
			particle += heat * cycle_bubbles(p + vec2(2.0, 0.0), below, phase, size.y, 1.0);
		} else {
			particle = bubbles(p, below, t, 30.0);
			if (heat + agitation > 0.16) {
				particle += bubbles(p + vec2(3.0, 16.0), below, t * 1.5, 17.0) * min(1.0, heat + agitation * 0.68);
			}
		}
		cyan = mix(cyan, vec3(0.80, 1.0, 1.0), min(1.0, particle));
		float vortex = 1.0 - smoothstep(0.0, 0.75, abs(x) + below * 0.028);
		cyan += vec3(0.10, 0.16, 0.11) * drain * vortex * sign(sin(p.y * 1.3 + x * 9.0 - t * 28.0));
		float base = smoothstep(0.69, 1.0, (p.y + 1.0) / size.y);
		cyan = mix(cyan, vec3(1.0, 0.42, 0.17), heat * base * (0.72 + 0.10 * sin(loop_seconds > 0.0 ? 12.5663706 * phase : 6.1 * t)));
		if (below < 1.0) {
			cyan = mix(vec3(0.58, 0.97, 1.0), vec3(0.86, 1.0, 1.0), step(-0.1, ripple));
		} else if (below < 2.0 && ripple > -0.34) {
			cyan = vec3(0.33, 0.92, 0.96);
		}
		COLOR = vec4(cyan, mask * (below < 2.0 ? 1.0 : 0.89));
	}
}
