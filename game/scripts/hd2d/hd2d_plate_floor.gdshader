shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The floor and the far distance: takes the fighters' shadows.
#include "res://scripts/hd2d/hd2d_plate.gdshaderinc"

void vertex() {
	stands = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = painted().rgb * tint;
	ROUGHNESS = 1.0;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}
