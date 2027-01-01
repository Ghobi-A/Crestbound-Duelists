shader_type spatial;
render_mode cull_back, specular_schlick_ggx;
// The painted ground as real, lit ground. UV is the place on the painted map
// in tiles, whatever the relief does to the vertex.
#include "res://scripts/overworld/painted_ground.gdshaderinc"

uniform sampler2D overlay : filter_linear, repeat_disable;   // what lies flat on it: a bridge deck, steps
uniform sampler2D contact : filter_linear, repeat_disable;   // R: shade where props meet the ground
uniform float overlay_on = 0.0;
uniform vec3 dim = vec3(1.0);

varying vec2 tile;

void vertex() {
	tile = UV;
}

void fragment() {
	float water;
	vec3 colour = painted_ground(tile, TIME, water);
	vec2 uv = tile / map_tiles;
	float here = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
	vec4 flat_piece = texture(overlay, uv) * overlay_on * here;
	colour = colour * (1.0 - flat_piece.a) + flat_piece.rgb;
	water *= 1.0 - flat_piece.a;
	colour *= 1.0 - 0.62 * texture(contact, uv).r * here;
	ALBEDO = colour * dim;   // as painted: this renderer lights in linear light by itself
	float t = TIME * 0.05;
	vec2 ripple = (texture(noise_tex, tile / 2.7 + vec2(t, t * 0.6)).gb - 0.5) * water * 0.5;
	NORMAL = normalize(NORMAL + vec3(ripple, 0.0));
	ROUGHNESS = mix(0.95, 0.16, water);
	SPECULAR = mix(0.12, 0.6, water);
}
