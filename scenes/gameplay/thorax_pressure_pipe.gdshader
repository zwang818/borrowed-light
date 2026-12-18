shader_type canvas_item;
render_mode unshaded;
// Red stores cumulative arclength. Green selects the sight glass or pilot
// bore. Blue selects the inspection lamps embedded in a collar.
uniform sampler2D route : filter_nearest, repeat_disable;
uniform float reach = 0.0;
uniform float phase = 0.0;
uniform vec3 fuel : source_color = vec3(0.97, 0.57, 0.17);
void fragment() {
	vec4 shell = texture(TEXTURE, UV);
	vec3 guide = texture(route, UV).rgb;
	float front = guide.r - reach;
	float on = (1.0 - step(0.0001, front)) * step(0.001, reach);
	float band = max(0.0, 1.0 - abs(front) * 10.0) * (1.0 - step(0.999,reach));
	float sweep = 1.0 - smoothstep(0.005, 0.085, abs(guide.r - phase));
	float brightness = max(band, sweep * step(0.999,reach));
	vec3 flow = mix(fuel, vec3(0.96,1.0,0.94), brightness * 0.84);
	float lamp = step(0.5,guide.b);
	float strength = (0.77 + lamp * 0.18 + 0.27 * brightness) * guide.g;
	COLOR.rgb = mix(shell.rgb, flow, min(1.0, on * strength));
	COLOR.a = shell.a;
}
