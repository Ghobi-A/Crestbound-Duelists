shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// The last pass over the 3D picture: distance fades to the hour's haze, and
// everything nearer or farther than where Kai stands falls out of focus, as
// it does when a model is photographed from close by.

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform sampler2D depth_map : hint_depth_texture, filter_nearest, repeat_disable;
uniform float focus = 20.0;         // distance from the lens to what is sharp
uniform float sharp = 2.6;          // how much either side of it stays sharp
uniform float far_blur = 7.5;       // blur at the far end, in 1/720ths of the picture
uniform float near_blur = 8.0;
uniform float far_reach = 14.0;     // distance over which the blur builds up
uniform float near_reach = 7.0;
uniform int taps = 24;
uniform vec3 haze : source_color = vec3(0.7, 0.8, 0.85);
uniform float thick = 0.4;
uniform float haze_from = 5.0;      // past the focus
uniform float haze_reach = 26.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float distance_at(vec2 uv, mat4 inverse_projection) {
	float depth = texture(depth_map, uv).r;
	vec4 at = inverse_projection * vec4(vec3(uv, depth) * 2.0 - 1.0, 1.0);
	return -at.z / at.w;
}

float blur_at(float away) {
	float off = away - focus;
	return off > 0.0 ? far_blur * smoothstep(sharp, sharp + far_reach, off) : near_blur * smoothstep(sharp, sharp + near_reach, -off);
}

void fragment() {
	vec2 aspect = vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0) / 720.0;
	float here = distance_at(SCREEN_UV, INV_PROJECTION_MATRIX);
	float size = blur_at(here);
	vec3 colour = texture(screen, SCREEN_UV).rgb;
	float total = 1.0;
	if (taps > 0) {
		// Golden-angle disc. A sample only spreads as far as its own blur, so
		// what is in focus never smears over what is not.
		float reach = max(size, max(far_blur, near_blur) * 0.5);
		float turn = fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) * 0.9;
		for (int i = 0; i < taps; i++) {
			float along = sqrt((float(i) + 0.5) / float(taps));
			float angle = float(i) * 2.39996 + turn;
			vec2 uv = SCREEN_UV + vec2(cos(angle), sin(angle)) * along * reach * aspect;
			float away = distance_at(uv, INV_PROJECTION_MATRIX);
			float spread = blur_at(away);
			if (away > here) {
				spread = min(spread, size);      // what lies behind does not bleed forward
			}
			float weight = smoothstep(along * reach - 0.8, along * reach + 0.8, spread);
			vec3 sampled = texture(screen, uv).rgb;
			weight *= 1.0 + 1.6 * smoothstep(0.75, 1.0, max(sampled.r, max(sampled.g, sampled.b)));   // lamps open into discs
			colour += sampled * weight;
			total += weight;
		}
	}
	colour /= total;
	float mist = thick * smoothstep(haze_from, haze_from + haze_reach, here - focus);
	ALBEDO = mix(colour, haze, mist);
	ALPHA = 1.0;
}
