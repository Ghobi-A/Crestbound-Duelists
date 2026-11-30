shader_type canvas_item;

void fragment() {
	vec2 centered = (UV - 0.5) * 2.0;
	float radius = length(centered);
	float irregular = (sin(UV.x * 67.0) + sin(UV.y * 89.0)) * 0.045;
	COLOR.rgb *= vec3(0.81, 0.68, 0.56);
	COLOR.a *= 1.0 - smoothstep(0.62, 0.98, radius + irregular);
}
