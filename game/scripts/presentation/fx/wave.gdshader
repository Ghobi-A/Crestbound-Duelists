shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// A breaking wave seen from the side, running toward x = 1: a long back, a
// hollow barrel, and a lip that comes over in fingers of foam. The water is
// drawn as threads turning about the barrel. `swell` lifts it, `fade` lets it
// fall apart into foam.
uniform vec3 deep : source_color = vec3(0.02, 0.10, 0.34);
uniform vec3 main : source_color = vec3(0.12, 0.45, 0.92);
uniform vec3 hot : source_color = vec3(0.90, 0.98, 1.0);
uniform vec3 accent : source_color = vec3(1.0, 0.8, 0.4);
uniform float aspect = 1.8;     // width over height
uniform float swell = 1.0;
uniform float fade = 0.0;
uniform float clock = 0.0;

void fragment() {
	float rise = max(swell, 0.05);
	vec2 p = vec2(UV.x * aspect, (1.0 - UV.y) / rise);
	vec2 eye = vec2(aspect - 0.56, 0.42);
	vec2 q = p - eye;
	q.x *= 0.92;
	float r = length(q);
	// 0 at the tip of the lip, then back over the top and down the far side.
	float turn = fract((atan(q.y, q.x) + 0.42) / TAU);
	float rough = fx_fbm(p * 7.0 + vec2(-clock * 3.0, clock * 1.2)) - 0.47;
	float fine = fx_fbm(p * 22.0 + vec2(-clock * 5.0, clock * 3.0)) - 0.47;

	float barrel = 0.235 + 0.035 * sin(turn * TAU) + rough * 0.05;
	float inside = r - barrel;
	// How deep in the water this point is, from the outer skin.
	float skin;
	if (q.x < 0.0) {
		float t = clamp(p.x / eye.x, 0.0, 1.0);
		skin = 0.885 * pow(sin(t * 1.5708), 1.35) * (1.0 + 0.10 * sin(t * 9.0 - clock * 4.0) * (1.0 - t)) - p.y;
	} else {
		float over_top = barrel + 0.215 * smoothstep(0.0, 0.26, turn) * step(turn, 0.5) - r;
		skin = max(over_top - step(0.5, turn), 0.20 * (1.0 - smoothstep(0.0, 0.62, q.x)) - p.y);
	}
	float tip = 1.0 - smoothstep(0.02, 0.24, turn);
	skin += rough * 0.13 + fine * 0.10 * (0.35 + tip);
	float water = smoothstep(-0.004, 0.018, skin) * smoothstep(-0.004, 0.014, inside);

	// Threads of water climbing the face and going over with the lip.
	float bend = r * 9.0 + turn * 3.4 + rough * 1.3;
	float run = turn * 9.0 + clock * 3.6;
	float threads = fx_thread(vec2(bend * 1.7, run * 0.55), 4.0) * 0.75
		+ fx_thread(vec2(bend * 3.9 + 7.0, run), 5.0) * 0.60
		+ fx_thread(vec2(bend * 8.0 + 3.0, run * 1.7), 6.0) * 0.35;
	float shade = smoothstep(0.0, 0.30, inside);
	float heat = 0.10 + shade * 0.26 + p.y * 0.12 + threads * (0.30 + 0.12 * shade) + rough * 0.5;
	vec3 colour = fx_ramp(deep, main, accent, hot, clamp(heat, 0.0, 0.86));

	// White water: the crest, the lip, flecks down the back, and the foot.
	float crest = 1.0 - smoothstep(0.0, 0.055 + 0.10 * tip + 0.05 * smoothstep(0.4, 0.9, p.y), skin + fine * 0.16);
	float lip = tip * smoothstep(-0.10, 0.22, fine + threads * 0.35 - 0.05);
	float flecks = smoothstep(0.14, 0.24, fine + rough * 0.7 - skin * 0.35) * smoothstep(0.1, 0.5, p.y);
	float churned = 1.0 - smoothstep(0.02, 0.17, p.y * rise + fine * 0.30 + rough * 0.18);
	float foam = clamp(max(max(crest, lip), max(flecks * 0.8, churned)), 0.0, 1.0);
	colour = mix(colour, mix(accent, hot, clamp(0.62 + fine * 1.7, 0.0, 1.0)), foam);

	float gone = smoothstep(fade * 1.25 - 0.25, fade * 1.25, rough * 1.1 + fine * 0.8 + 0.47);
	// Inside the barrel you look through to the dark water on its far side.
	float well = (1.0 - smoothstep(0.0, 0.02, inside)) * (1.0 - smoothstep(-0.20, 0.17, q.x + q.y * 0.30 + rough * 0.25)) * 0.88;
	colour = mix(mix(deep, main, threads * 0.34 + 0.08), colour, water);
	water = max(water, well);
	float cover = water * mix(1.0, gone, step(0.001, fade));
	// The foot breaks up into the floor, and the far end runs out to nothing.
	cover *= smoothstep(0.0, 0.06, (1.0 - UV.y) + fine * 0.12 - 0.01) * smoothstep(0.0, 0.16, UV.x + rough * 0.10);
	COLOR = vec4(colour * cover * (1.0 + foam * 0.08), cover * 0.94);
}
