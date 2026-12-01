shader_type canvas_item;
render_mode unshaded;

uniform sampler2D world : hint_screen_texture, repeat_disable, filter_linear_mipmap;

void fragment() {
	vec3 background = textureLod(world, SCREEN_UV, 3.0).rgb;
	COLOR = vec4(mix(background, vec3(0.025, 0.045, 0.070), 0.60), 1.0);
}
