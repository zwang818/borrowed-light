shader_type canvas_item;
#include "res://scenes/levels/thorax/thorax_core_light.gdshaderinc"

void fragment() {
	vec4 plate = texture(TEXTURE, UV);
	vec2 dx = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
	vec2 dy = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
	vec3 neighborhood = (texture(TEXTURE, UV + dx).rgb + texture(TEXTURE, UV - dx).rgb
		+ texture(TEXTURE, UV + dy).rgb + texture(TEXTURE, UV - dy).rgb) * 0.25;
	vec3 relief = clamp(plate.rgb - neighborhood, vec3(-0.05), vec3(0.06));
	float mask = core_light_mask(plate.rgb);
	COLOR = vec4(core_unlit_steel(plate.rgb, mask) + relief * (1.0 - mask), plate.a);
}
