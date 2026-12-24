shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// The world of a Crest opening behind the fighters: a picture let in through
// a ragged, glowing hole that grows from `centre`.
uniform vec3 rim : source_color = vec3(0.7, 0.4, 1.0);
uniform vec3 wash : source_color = vec3(1.0);
uniform float duotone = 0.0;    // how far the picture gives way to `wash`
uniform vec2 centre = vec2(0.3, 0.6);
uniform float open = 0.0;
uniform float zoom = 1.0;
uniform float clock = 0.0;

void fragment() {
	vec2 uv = (UV - vec2(0.5, 0.55)) / zoom + vec2(0.5, 0.55);
	vec3 picture = texture(TEXTURE, uv).rgb;
	float grey = dot(picture, vec3(0.3, 0.55, 0.15));
	picture = mix(picture, wash * (grey * 1.55 + 0.03), duotone);
	vec2 away = (UV - centre) * vec2(1.78, 1.0);
	float d = length(away) + (fx_fbm(away * 5.0 + vec2(0.0, clock * 0.8)) - 0.5) * 0.35;
	float edge = open * 2.1 - 0.15;
	float inside = 1.0 - smoothstep(edge - 0.02, edge + 0.01, d);
	float burn = (1.0 - smoothstep(0.0, 0.14, abs(d - edge))) * (1.0 - smoothstep(0.8, 1.0, open));
	COLOR = vec4(picture + rim * burn * 1.3, max(inside, burn * 0.8 * step(0.001, open)) * COLOR.a);
}
