shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The floor and the far distance: takes the fighters' shadows.
#include "res://scripts/hd2d/hd2d_plate.gdshaderinc"

// Gold laid into the floor round `seal` (centre, reach) glows by itself.
uniform vec4 seal = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec3 seal_colour = vec3(0.72, 0.45, 1.0);
uniform float seal_light = 0.0;

void vertex() {
	stands = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 paint = painted().rgb;
	ALBEDO = paint * tint;
	if (seal_light > 0.0) {
		vec3 seen = (rest * vec4(stands, 1.0)).xyz;
		vec2 off = (vec2(160.0, 90.0) + vec2(seen.x, -seen.y) / -seen.z * focal - seal.xy) / seal.zw;
		float ring = length(off);
		float pulse = 0.62 + 0.38 * sin(TIME * 1.7 - ring * 5.0);      // out from the middle
		float gold = smoothstep(0.05, 0.22, paint.r - paint.b);
		EMISSION = seal_colour * gold * (1.0 - smoothstep(0.35, 1.0, ring)) * pulse * seal_light;
	}
	ROUGHNESS = 1.0;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
}
