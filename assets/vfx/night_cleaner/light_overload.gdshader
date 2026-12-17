shader_type canvas_item;
render_mode unshaded;

// Restrict the cool overexposure to the two red optics on the FX overlay.
// Draw commands for the baton and its blue trail keep their original palette.
uniform float overload : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	float optic = step(0.35, COLOR.r - COLOR.b);
	float flash = optic * overload * smoothstep(0.18, 0.98, COLOR.a);
	COLOR.rgb = mix(COLOR.rgb, vec3(1.0, 0.91, 0.77), flash);
}
