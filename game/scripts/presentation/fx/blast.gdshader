shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// An explosion: a ball of noise that swells, burns through from the middle
// and leaves smoke-edged rags. `rays` throws spikes of light out of it.
uniform vec3 deep : source_color = vec3(0.45, 0.05, 0.0);
uniform vec3 main : source_color = vec3(1.0, 0.45, 0.08);
uniform vec3 hot : source_color = vec3(1.0, 0.97, 0.82);
uniform vec3 accent : source_color = vec3(1.0, 0.8, 0.4);
uniform float progress = 0.0;
uniform float rays = 0.0;
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	vec2 way = vec2(cos(a), sin(a));
	float open = 1.0 - pow(1.0 - progress, 3.0);
	float n = fx_fbm(p * 3.2 / max(open, 0.15) + seed + vec2(0.0, progress * 1.6));
	float lobes = fx_noise(way * 2.4 + seed) * 0.6 + fx_noise(way * 5.5 + seed) * 0.4;
	float radius = open * (0.42 + lobes * 0.40);
	float ball = 1.0 - smoothstep(radius * 0.72, max(radius, 0.001), r);
	float burnt = smoothstep(progress * 1.5 - 0.55, progress * 1.5 - 0.25, n + r * 0.45);
	float heat = clamp((1.0 - r / max(radius, 0.001)) * 0.9 + (n - 0.42) * 1.3 + 0.35 - progress * 0.85, 0.0, 1.0);
	vec3 colour = fx_ramp(deep, main, accent, hot, heat);
	float cover = ball * burnt * (1.0 - smoothstep(0.75, 1.0, progress));
	float spike = pow(fx_noise(way * 9.0 + seed * 3.0), 5.0) * 4.0;
	float beam = spike * rays * (1.0 - smoothstep(0.1, 0.98, r)) * (1.0 - progress) * smoothstep(0.0, 0.1, progress);
	float glow = exp(-r * r * 4.5) * (1.0 - progress) * 0.55;
	COLOR = vec4(colour * cover * (1.0 + heat * 0.3) + main * glow + hot * beam, cover * 0.85);
	COLOR *= 1.0 - smoothstep(0.90, 1.0, r);
}
