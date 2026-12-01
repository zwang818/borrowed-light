shader_type canvas_item;

void fragment() {
	float hot = smoothstep(0.48, 0.76, COLOR.r);
	float warm = smoothstep(0.15, 0.35, COLOR.r - COLOR.b);
	COLOR.rgb *= 1.0 - hot * warm * 0.62;
}
