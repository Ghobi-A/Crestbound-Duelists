shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// A shaft of daylight from a window or a hole in the roof.
uniform vec3 colour : source_color = vec3(1.0, 0.9, 0.7);
uniform float strength = 0.2;

void fragment() {
	float across = smoothstep(0.0, 0.35, UV.x) * smoothstep(1.0, 0.65, UV.x);
	float along = pow(1.0 - UV.y, 1.2) * smoothstep(0.0, 0.08, UV.y);
	float dust = 0.85 + 0.15 * sin(UV.x * 23.0 + TIME * 0.4) * sin(UV.y * 9.0 - TIME * 0.25);
	ALBEDO = colour;
	ALPHA = across * along * dust * strength;
}
