shader_type canvas_item;

const vec2 PATCH = vec2(171.0, 101.0);   // the region WorldProp cuts from dirt.png

void fragment() {
	vec2 at = UV / TEXTURE_PIXEL_SIZE / PATCH;
	vec2 centered = (at - 0.5) * 2.0;
	float radius = length(centered);
	float irregular = (sin(at.x * 67.0) + sin(at.y * 89.0)) * 0.045;
	COLOR.rgb *= vec3(0.81, 0.68, 0.56);
	COLOR.a *= 1.0 - smoothstep(0.62, 0.98, radius + irregular);
}
