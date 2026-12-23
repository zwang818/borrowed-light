shader_type canvas_item;
render_mode unshaded;
uniform float closure : hint_range(0.0, 1.0) = 0.0;
uniform vec2 center = vec2(0.5);

// A pair of sliding, chamfered steel shutters closes on the lit doorway.
void fragment() {
	vec2 d = (UV - center) / SCREEN_PIXEL_SIZE * SCREEN_PIXEL_SIZE.y;
	float dist = max(max(abs(d.x),abs(d.y)*0.86),dot(abs(d),vec2(0.716,0.658)));
	float r = mix(max(1.4, 0.8*SCREEN_PIXEL_SIZE.y/SCREEN_PIXEL_SIZE.x),-0.06,closure);
	float edge = dist - r;
	float px = SCREEN_PIXEL_SIZE.y;
	float cover = smoothstep(-px,px,edge);
	float seam = 1.0 - smoothstep(px,2.4*px,abs(edge-0.009));
	float second = 1.0 - smoothstep(px,1.5*px,abs(edge-0.024));
	vec3 color = vec3(0.011,0.026,0.036) + vec3(0.05,0.27,0.32)*(seam + 0.32*second);
	COLOR = vec4(color,cover);
}
