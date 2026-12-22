shader_type canvas_item;
// The live screen behind a menu or result: blurred, cooled and sunk into
// obsidian.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float dim : hint_range(0.0, 1.0) = 0.72;
uniform vec4 deep : source_color = vec4(0.043, 0.063, 0.098, 1.0);

void fragment() {
	vec3 soft = texture(screen_tex, SCREEN_UV).rgb * 0.16;
	for (int i = 0; i < 12; i++) {
		float angle = float(i) * 2.39996;
		float reach = sqrt((float(i) + 0.5) / 12.0);
		vec2 offset = vec2(cos(angle) * 0.5625, sin(angle)) * reach * 0.032;
		soft += texture(screen_tex, SCREEN_UV + offset).rgb * 0.07;
	}
	float luma = dot(soft, vec3(0.299, 0.587, 0.114));
	soft = mix(soft, vec3(luma) * vec3(0.72, 0.88, 1.18), 0.65);
	vec3 colour = mix(soft, deep.rgb, dim);
	float edge = smoothstep(0.35, 0.95, distance(SCREEN_UV, vec2(0.5)));
	colour = mix(colour, deep.rgb * 0.55, edge * 0.7);
	COLOR = vec4(colour, COLOR.a);
}
