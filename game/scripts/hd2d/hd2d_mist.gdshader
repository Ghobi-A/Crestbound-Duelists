shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Mist drifting between the pieces of a battle stage.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 colour = vec3(0.7, 0.75, 0.9);
uniform float strength = 0.25;
uniform float speed = 1.0;
uniform float motion = 1.0;

void fragment() {
	vec2 at = vec2(UV.x * 1.6, UV.y * 0.35);
	float slow = texture(noise_tex, at + vec2(TIME * 0.006 * speed * motion, 0.0)).r;
	float fine = texture(noise_tex, at * 2.3 + vec2(-TIME * 0.010 * speed * motion, 0.2)).r;
	float wisps = smoothstep(0.25, 0.85, slow * 0.65 + fine * 0.5);
	float high = smoothstep(0.0, 0.55, UV.y) * smoothstep(1.0, 0.86, UV.y);
	ALBEDO = colour;
	ALPHA = clamp(wisps * high * strength * 1.8, 0.0, 0.85);
}
