shader_type spatial;
render_mode cull_disabled, specular_disabled, shadows_disabled;
// Scenery: painted with its own shade already, so only lamps and blows add to it.
#include "res://scripts/hd2d/hd2d_plate.gdshaderinc"

void vertex() {
	stands = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 paint = painted();
	ALBEDO = paint.rgb * tint;
	ALPHA = paint.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}
