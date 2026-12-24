shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// A ring of torn light running outward along the floor or through the air.
uniform vec3 main : source_color = vec3(1.0, 0.4, 0.2);
uniform vec3 hot : source_color = vec3(1.0, 0.95, 0.9);
uniform float progress = 0.0;
uniform float thickness = 0.20;
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec2 way = vec2(cos(a), sin(a));
	float open = 1.0 - pow(1.0 - progress, 2.4);
	float n = fx_noise(way * 5.0 + seed) * 0.55 + fx_noise(way * 13.0 + vec2(seed, r * 9.0)) * 0.45;
	float radius = open * (0.86 + (n - 0.5) * 0.12);
	float wide = thickness * (1.0 - progress * 0.7);
	float behind = smoothstep(radius - wide * (0.6 + n), radius, r);
	float ring = behind * (1.0 - smoothstep(radius, radius + 0.03, r));
	float fade = 1.0 - smoothstep(0.35, 1.0, progress);
	float lit = pow(ring, 2.0) * (0.45 + n * 0.8) * fade;
	COLOR = vec4(mix(main, hot, pow(ring, 5.0)) * lit, lit * 0.55);
}
