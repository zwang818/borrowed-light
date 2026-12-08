shader_type canvas_item;
render_mode unshaded;

uniform vec2 offset;
uniform vec2 elbow;
uniform vec2 wrist;
uniform vec2 outer_toe;
uniform vec2 inner_toe;
uniform vec2 other_offset;
uniform vec2 other_elbow;
uniform vec2 other_wrist;
uniform vec2 other_outer_toe;
uniform vec2 other_inner_toe;
uniform bool rigid_arms = false;
uniform sampler2D step_atlas : filter_nearest, repeat_disable;
uniform vec2 shoulder;
uniform vec2 joint_elbow;
uniform vec2 joint_wrist;
uniform vec2 other_shoulder;
uniform vec2 other_joint_elbow;
uniform vec2 other_joint_wrist;
uniform vec2 face_neck;
uniform vec2 face_head;
uniform vec2 face_mouth;
uniform int split_layer = -1;
uniform bool split_deform = true;
uniform vec2 split_origin;
uniform vec2 split_head;
uniform vec2 split_rear[4];
uniform vec2 split_left[6];
uniform vec2 split_right[6];
uniform vec4 split_tint : source_color = vec4(1.0);
uniform bool phase_one_palette = false;
varying vec4 sprite_tint;

void vertex() {
	sprite_tint = COLOR;
}

vec3 dark_armor_palette(vec3 rgb) {
	// Use broad matte tone bands on the existing sprite pixel grid.
	// Keep saturated lamps and sparks at their authored brightness.
	float luma = dot(rgb, vec3(0.30, 0.58, 0.12));
	float lamp = smoothstep(0.16, 0.26, rgb.r - rgb.g)
		* smoothstep(0.08, 0.14, rgb.g - rgb.b) * smoothstep(0.54, 0.72, rgb.r);
	vec3 metal = vec3(28.0, 21.0, 24.0);
	if (luma >= 0.56) {
		metal = vec3(148.0, 119.0, 104.0);
	} else if (luma >= 0.47) {
		metal = vec3(121.0, 96.0, 82.0);
	} else if (luma >= 0.39) {
		metal = vec3(102.0, 77.0, 66.0);
	} else if (luma >= 0.31) {
		metal = vec3(83.0, 59.0, 54.0);
	} else if (luma >= 0.25) {
		metal = vec3(70.0, 53.0, 48.0);
	} else if (luma >= 0.20) {
		metal = vec3(55.0, 42.0, 40.0);
	} else if (luma >= 0.15) {
		metal = vec3(42.0, 32.0, 33.0);
	}
	float oxide = smoothstep(0.045, 0.11, rgb.r - rgb.g)
		* (1.0 - smoothstep(0.11, 0.20, rgb.g - rgb.b));
	metal *= mix(vec3(1.0), vec3(1.18, 0.68, 0.67), oxide);
	return mix(metal / 255.0, rgb, lamp);
}

float along_segment(vec2 point, vec2 from, vec2 to) {
	vec2 axis = to - from;
	return clamp(dot(point - from, axis) / max(0.001, dot(axis, axis)), 0.0, 1.0);
}

float bone_distance_squared(vec2 p, vec2 a, vec2 b) {
	vec2 gap = p - mix(a, b, along_segment(p, a, b));
	return dot(gap, gap);
}

bool face_owns(vec2 at) {
	// Classify the same texel that nearest filtering would return. Keep
	// the mouth and front armor in the chassis even when a claw crosses it.
	vec2 p = floor(at) + vec2(0.5);
	float along = along_segment(p, face_head, face_mouth);
	float radius = mix(12.0, 11.0, along);
	return bone_distance_squared(p, face_head, face_mouth) <= radius * radius
		|| bone_distance_squared(p + vec2(0.0, 5.0), face_head, face_mouth) <= 110.25
		|| bone_distance_squared(p, face_neck, face_head) <= 81.0
		|| bone_distance_squared(p, face_neck, face_neck + vec2(0.0, -15.0)) <= 144.0;
}

float grip_mask(vec2 point, vec2 wrist_at, vec2 outer_at, vec2 inner_at) {
	vec2 toe = mix(outer_at, inner_at, along_segment(point, outer_at, inner_at));
	vec2 palm = mix(wrist_at, toe, along_segment(point, wrist_at, toe));
	return 1.0 - smoothstep(13.0, 19.0, distance(point, palm));
}

float forearm_mask(vec2 point, vec2 elbow_at, vec2 wrist_at) {
	float along = along_segment(point, elbow_at, wrist_at);
	vec2 center = mix(elbow_at, wrist_at, along);
	return smoothstep(0.04, 0.18, along) * (1.0 - smoothstep(8.0, 14.0, distance(point, center)));
}

vec4 over(vec4 back, vec4 front) {
	float alpha = front.a + back.a * (1.0 - front.a);
	vec3 rgb = (front.rgb * front.a + back.rgb * back.a * (1.0 - front.a)) / max(alpha, 0.0001);
	return vec4(rgb, alpha);
}

vec3 forearm_sample(vec2 pixel, vec2 shift, vec2 elbow_at, vec2 wrist_at) {
	vec2 before = wrist_at - elbow_at;
	vec2 after = before + shift;
	vec2 before_normal = normalize(vec2(-before.y, before.x));
	vec2 after_normal = normalize(vec2(-after.y, after.x));
	float along = along_segment(pixel, elbow_at, wrist_at + shift);
	vec2 center = elbow_at + after * along;
	vec2 source = elbow_at + before * along + before_normal * dot(pixel - center, after_normal);
	float alpha = forearm_mask(source, elbow_at, wrist_at) * forearm_mask(pixel, elbow_at, wrist_at + shift);
	return vec3(source, alpha);
}

float link_mask(vec2 p, vec2 a, vec2 b) {
	float t = along_segment(p, a, b);
	return smoothstep(0.02, 0.16, t) * (1.0 - smoothstep(7.5, 12.0, distance(p, mix(a, b, t))));
}

vec4 rigid_link(vec2 size, vec2 p, vec2 a, vec2 b, vec2 from, vec2 to) {
	vec2 old_axis = normalize(b - a);
	vec2 new_axis = normalize(to - from);
	vec2 new_normal = vec2(-new_axis.y, new_axis.x);
	vec2 along = p - from;
	vec2 src = a + old_axis * dot(along, new_axis) + vec2(-old_axis.y, old_axis.x) * dot(along, new_normal);
	vec4 color = texture(step_atlas, src * size);
	color.a *= face_owns(src) ? 0.0 : link_mask(src, a, b) * link_mask(p, from, to);
	return color;
}

vec4 rigid_arm(vec2 size, vec2 p, vec2 s, vec2 e, vec2 w,
		vec2 next_elbow, vec2 next_wrist, vec2 toe_a, vec2 toe_b) {
	vec4 upper = rigid_link(size, p, s, e, s, next_elbow);
	vec4 lower = rigid_link(size, p, e, w, next_elbow, next_wrist);
	vec2 grip_point = p + w - next_wrist;
	vec4 grip = texture(step_atlas, grip_point * size);
	grip.a *= face_owns(grip_point) ? 0.0 : grip_mask(grip_point, w, toe_a, toe_b);
	return over(over(upper, lower), grip);
}

float split_arm_distance(vec2 p, vec2 shoulder_at, vec2 elbow_at, vec2 wrist_at,
		vec2 toe0, vec2 toe1, vec2 toe2) {
	float arm = min(bone_distance_squared(p, mix(shoulder_at, elbow_at, 0.20), elbow_at),
		bone_distance_squared(p, elbow_at, wrist_at));
	float hand = min(bone_distance_squared(p, wrist_at, toe1), bone_distance_squared(p, toe0, toe1));
	hand = min(hand, bone_distance_squared(p, toe1, toe2));
	return min(arm, hand);
}

// The atlas has no object ID pass. Take an exclusive partition along its
// projected rig, keeping a shared pixel in exactly one sprite even on ties.
int part_at(vec2 p) {
	vec2 cargo = split_rear[0] - vec2(0.0, 6.0);
	vec2 mid = split_rear[1] - vec2(0.0, 5.0);
	vec2 aft = split_rear[2] - vec2(0.0, 4.0);
	vec2 brush = split_rear[3] - vec2(0.0, 4.0);
	float upper = bone_distance_squared(p, split_head, cargo);
	float center = bone_distance_squared(p, cargo, mid);
	float rear = bone_distance_squared(p, mid, aft);
	float tail = bone_distance_squared(p, aft, brush);
	float spine = min(min(upper, center), min(rear, tail));
	float left = split_arm_distance(p, split_left[0], split_left[1], split_left[2],
		split_left[3], split_left[4], split_left[5]);
	float right = split_arm_distance(p, split_right[0], split_right[1], split_right[2],
		split_right[3], split_right[4], split_right[5]);
	if (min(left, right) < min(20.0 * 20.0, spine * 0.8 + 12.0)) {
		return left <= right ? 1 : 2;
	}
	if (upper == spine) {
		return along_segment(p, split_head, cargo) < 0.59 ? 0 : 3;
	}
	if (center == spine) {
		return 3;
	}
	if (rear == spine) {
		return 4;
	}
	return along_segment(p, aft, brush) < 0.36 ? 4 : 5;
}

void fragment() {
	vec2 texel = TEXTURE_PIXEL_SIZE;
	vec2 pixel = UV / texel;
	vec4 color = texture(TEXTURE, UV);
	bool deform = split_deform;
	bool fixed_face = deform && color.a > 0.0 && face_owns(pixel);
	if (deform && !fixed_face && rigid_arms) {
		bool near_moving = distance(joint_elbow, elbow) > 0.01 || distance(joint_wrist, wrist) > 0.01;
		bool far_moving = distance(other_joint_elbow, other_elbow) > 0.01 || distance(other_joint_wrist, other_wrist) > 0.01;
		float left = near_moving ? max(link_mask(pixel, shoulder, elbow),
			max(link_mask(pixel, elbow, wrist), grip_mask(pixel, wrist, outer_toe, inner_toe))) : 0.0;
		float right = far_moving ? max(link_mask(pixel, other_shoulder, other_elbow),
			max(link_mask(pixel, other_elbow, other_wrist), grip_mask(pixel, other_wrist, other_outer_toe, other_inner_toe))) : 0.0;
		vec4 body = color;
		body.a *= 1.0 - max(left, right);
		vec4 far_arm = far_moving ? rigid_arm(texel, pixel, other_shoulder, other_elbow, other_wrist,
			other_joint_elbow, other_joint_wrist, other_outer_toe, other_inner_toe) : vec4(0.0);
		vec4 near_arm = near_moving ? rigid_arm(texel, pixel, shoulder, elbow, wrist,
			joint_elbow, joint_wrist, outer_toe, inner_toe) : vec4(0.0);
		color = over(over(body, far_arm), near_arm);
	} else if (deform && !fixed_face) {
		// A one-claw correction uses the same separable composite as a two-claw
		// one. Warping the full atlas around a wrist also warps nearby bodywork.
		vec4 near_arm = vec4(0.0);
		vec4 far_arm = vec4(0.0);
		float near_mask = 0.0;
		float far_mask = 0.0;
		if (length(offset) > 0.01) {
			near_mask = max(grip_mask(pixel, wrist, outer_toe, inner_toe), forearm_mask(pixel, elbow, wrist));
			vec3 forearm = forearm_sample(pixel, offset, elbow, wrist);
			near_arm = texture(TEXTURE, forearm.xy * texel);
			near_arm.a *= face_owns(forearm.xy) ? 0.0 : forearm.z;
			vec2 grip_at = pixel - offset;
			vec4 grip = texture(TEXTURE, grip_at * texel);
			grip.a *= face_owns(grip_at) ? 0.0 : grip_mask(grip_at, wrist, outer_toe, inner_toe);
			near_arm = over(near_arm, grip);
		}
		if (length(other_offset) > 0.01) {
			far_mask = max(grip_mask(pixel, other_wrist, other_outer_toe, other_inner_toe),
				forearm_mask(pixel, other_elbow, other_wrist));
			vec3 forearm = forearm_sample(pixel, other_offset, other_elbow, other_wrist);
			far_arm = texture(TEXTURE, forearm.xy * texel);
			far_arm.a *= face_owns(forearm.xy) ? 0.0 : forearm.z;
			vec2 grip_at = pixel - other_offset;
			vec4 grip = texture(TEXTURE, grip_at * texel);
			grip.a *= face_owns(grip_at) ? 0.0 : grip_mask(grip_at, other_wrist, other_outer_toe, other_inner_toe);
			far_arm = over(far_arm, grip);
		}
		color.a *= 1.0 - max(near_mask, far_mask);
		color = over(over(color, far_arm), near_arm);
	}
	if (split_layer >= 0) {
		int part = fixed_face ? 0 : part_at(floor(pixel) + vec2(0.5) - split_origin);
		if (color.a <= 0.0 || part != split_layer) {
			discard;
		}
	}
	if (phase_one_palette && color.a > 0.0) {
		color.rgb = dark_armor_palette(color.rgb);
	}
	if (split_layer >= 0) {
		color *= split_tint;
	} else if (!deform) {
		color *= sprite_tint;
	}
	COLOR = color;
}
