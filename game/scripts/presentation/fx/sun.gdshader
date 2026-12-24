shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// A small sun: a boiling disc and a crown of flame.
uniform vec3 deep : source_color = vec3(0.75, 0.14, 0.0);
uniform vec3 main : source_color = vec3(1.0, 0.55, 0.08);
uniform vec3 hot : source_color = vec3(1.0, 0.97, 0.78);
uniform vec3 accent : source_color = vec3(1.0, 0.8, 0.4);
uniform float power = 1.0;
uniform float clock = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec2 way = vec2(cos(a), sin(a));
	float disc = 0.46;
	float round_ = sqrt(max(0.0, 1.0 - pow(r / disc, 2.0)));
	vec2 skin = p / (0.35 + round_ * 0.65) * 5.5;
	float boil = fx_fbm(skin + vec2(clock * 0.9, 0.0) + fx_fbm(skin * 1.4 - clock * 0.7) * 1.8);
	float veins = fx_thread(skin * 0.9 + boil * 1.5 + clock * 0.4, 5.0);
	float inside = 1.0 - smoothstep(disc - 0.05, disc + 0.01, r);
	float heat = clamp(0.62 - round_ * 0.10 + (boil - 0.45) * 1.1 + veins * 0.35, 0.0, 1.0);
	vec3 surface = fx_ramp(deep, main, accent, hot, heat);
	float tongue = fx_fbm(way * 3.2 + vec2(0.0, -clock * 0.7) - r * 3.4 + clock * 1.6);
	float reach = disc + 0.10 + tongue * 0.52;
	float crown = (1.0 - smoothstep(disc, reach, r)) * (1.0 - inside);
	vec3 flame = fx_ramp(deep, main, accent, hot, clamp(crown * 1.25, 0.0, 1.0));
	float halo = exp(-pow(max(r - disc, 0.0) * 3.3, 2.0)) * 0.42 * (1.0 - smoothstep(0.85, 1.0, r));
	float cover = max(inside, crown * 0.75) * power;
	COLOR = vec4((mix(flame * crown, surface, inside) + main * halo * (1.0 - inside)) * power, cover);
}
