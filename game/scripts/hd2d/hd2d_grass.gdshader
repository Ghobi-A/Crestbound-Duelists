shader_type spatial;
render_mode cull_disabled, specular_disabled;
// Standing grass (Hd2dGrowth): one card per tuft, stirred by the wind and
// parted by whoever walks through it.
uniform sampler2D tufts : filter_nearest, repeat_disable;
uniform vec3 walkers[4];           // where people stand, in the world
uniform float wind = 1.0;
varying float tone;
varying float cell;

void vertex() {
	cell = INSTANCE_CUSTOM.x * 8.0;
	tone = INSTANCE_CUSTOM.y;
	vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 corner = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float high = (1.0 - UV.y);
	vec3 push = vec3(sin(TIME * 1.4 + at.x * 0.6 + at.z * 0.4) * 0.09 + sin(TIME * 3.1 + at.x * 2.0) * 0.03, 0.0, 0.0) * wind;
	for (int i = 0; i < 4; i++) {
		vec2 off = at.xz - walkers[i].xz;
		float near = 1.0 - smoothstep(0.2, 1.15, length(off * vec2(1.0, 0.75)));
		push += vec3(sign(off.x + 0.001) * 0.42 * near, -0.34 * near, 0.0);
	}
	corner += push * high;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(corner, 1.0)).xyz;
}

void fragment() {
	vec2 uv = vec2((floor(cell + 0.5) + clamp(UV.x, 0.02, 0.98)) / 8.0, UV.y);
	vec4 texel = texture(tufts, uv);
	ALPHA = texel.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = texel.rgb * tone * mix(0.62, 1.08, 1.0 - UV.y);
	ROUGHNESS = 1.0;
	NORMAL = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;   // lit like the ground it grows from
}
