shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float motion_scale = 1.0;
uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 center = uv - vec2(0.51, 0.47);
	float bend = sin(uv.y * 23.0 - TIME * 1.4) * 0.007;
	float drift = sin(uv.y * 63.0 + TIME * 2.1) * 0.003;
	float band = smoothstep(0.84, 1.0, sin(uv.y * 36.0 - TIME * 1.7));
	uv.x += strength * motion_scale * (bend + drift + band * 0.011);
	uv.y += strength * motion_scale * sin(uv.x * 17.0 + TIME * 0.9) * 0.006;
	vec3 image = texture(scene, clamp(uv, vec2(0.002), vec2(0.998))).rgb;
	float grey = dot(image, vec3(0.299, 0.587, 0.114));
	vec3 cold = mix(image, vec3(grey), 0.69) * vec3(0.45, 0.51, 0.65);
	float vignette = 1.0 - smoothstep(0.12, 0.68, length(center)) * 0.58;
	float haze = smoothstep(0.39, 0.61, uv.y) * (1.0 - smoothstep(0.62, 0.82, uv.y));
	haze *= 0.024 * (0.65 + 0.35 * motion_scale * sin(uv.x * 11.0 + TIME * 0.63));
	COLOR = vec4(mix(image, cold * vignette + vec3(0.72, 0.64, 1.0) * haze, strength), strength);
}
