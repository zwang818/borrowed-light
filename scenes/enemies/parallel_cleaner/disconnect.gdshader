shader_type canvas_item;

// Both banks fold toward the foot line. Interpolating across the shell keeps
// the upper chassis in one piece while the two supports give way separately.
uniform float left_drop = 0.0;
uniform float right_drop = 0.0;
uniform float claw_tuck : hint_range(0.0, 1.0) = 0.0;
uniform float power_loss : hint_range(0.0, 1.0) = 0.0;
uniform float standby_glow : hint_range(0.0, 1.0) = 0.0;
uniform float foot_line = 0.8243;
uniform bool mirrored = false;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float across = mirrored ? 1.0 - UV.x : UV.x;
	float drop = mix(left_drop, right_drop, smoothstep(0.28, 0.72, across));
	// Most of the lost height comes from the legs folding under the armor.
	float leg_scale = 1.0 - 1.40 * drop;
	float mount = 0.54;
	float bent_mount = foot_line + (mount - foot_line) * leg_scale;
	float src_y = UV.y < bent_mount
		? mount + (UV.y - bent_mount) / (1.0 - 0.25 * drop)
		: foot_line + (UV.y - foot_line) / leg_scale;
	// Retract the claw into the chassis at knockdown. The socket stays on
	// the unchanged armor pixels to the left of this seam in the source art.
	float claw_seam = 0.74;
	float src_x = UV.x;
	if (src_x > claw_seam) {
		src_x = claw_seam + (src_x - claw_seam) / (1.0 - 0.65 * claw_tuck);
	}
	vec2 source = vec2(src_x, src_y);
	vec4 metal = texture(TEXTURE, clamp(source, vec2(0.0), vec2(1.0)));
	float red_lamp = smoothstep(0.2, 0.55, metal.r - max(metal.g, metal.b));
	float gray = dot(metal.rgb, vec3(0.30, 0.59, 0.11));
	vec3 offline = mix(metal.rgb, vec3(gray), 0.83) * (0.67 - 0.55 * red_lamp);
	metal.rgb = mix(metal.rgb, offline, power_loss);
	// Red light washes over the folded shell and intensifies the built-in lamps.
	vec3 red_metal = metal.rgb * vec3(1.0, 0.66, 0.62) + vec3(0.38, 0.045, 0.025) * (0.55 + gray * 0.45);
	metal.rgb = mix(metal.rgb, red_metal, standby_glow * 0.82);
	metal.rgb = mix(metal.rgb, vec3(1.0, 0.18, 0.10), standby_glow * red_lamp * 0.85);
	metal.a *= step(source.x, 1.0) * step(0.0, source.y) * step(source.y, 1.0);
	COLOR = metal * tint;
}
