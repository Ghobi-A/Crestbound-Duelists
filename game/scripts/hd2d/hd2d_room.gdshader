shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// A painted room stood up (Hd2dRoom): floor, back wall and wall tops take
// their colour from the 2D painting; the side walls, which the painting
// never shows, are laid from the same stone or board.
uniform sampler2D painting : filter_linear, repeat_disable;
uniform sampler2D wall_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D contact : filter_linear, repeat_disable;
uniform float side = 0.0;          // 1 for the side walls: UV runs in tiles
uniform vec3 stone = vec3(1.0);    // their colour
uniform float wall_high = 2.0;
uniform float gloss = 0.0;         // polished or wet floors
uniform float shaded = 0.0;        // 1 on the floor: props press shade into it

void fragment() {
	vec3 colour;
	if (side > 0.5) {
		colour = texture(wall_tex, vec2(UV.x / 8.0, UV.y / wall_high)).rgb * stone;
		colour *= mix(0.55, 1.0, smoothstep(0.0, 0.5, 1.0 - UV.y / wall_high));
	} else {
		colour = texture(painting, UV).rgb;
		colour *= 1.0 - 0.5 * shaded * texture(contact, UV).r;
	}
	ALBEDO = colour;
	ROUGHNESS = mix(0.95, 0.35, gloss);
	SPECULAR = mix(0.1, 0.5, gloss);
}
