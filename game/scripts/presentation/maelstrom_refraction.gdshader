shader_type canvas_item;
render_mode unshaded;

uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float progress = 0.0;

void fragment() {
	vec2 offset = UV * 2.0 - 1.0;
	float distance_to_center = length(offset);
	float radius = mix(0.16, 0.88, progress);
	float ring = 1.0 - smoothstep(0.0, 0.15, abs(distance_to_center - radius));
	float amplitude = ring * (1.0 - progress);
	vec2 radial = offset / max(distance_to_center, 0.001);
	vec2 shift = radial * amplitude * (dFdx(SCREEN_UV.x) / dFdx(UV.x))
		* vec2(1.0, SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x) * 0.055;
	vec3 sample_color = texture(scene, SCREEN_UV - shift).rgb;
	COLOR = vec4(sample_color, step(0.001, amplitude));
}
