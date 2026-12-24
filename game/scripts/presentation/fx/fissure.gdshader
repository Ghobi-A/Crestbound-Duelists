shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// The floor breaks: dark cracks with light coming up through them, which
// opens outward and then cools. Draw it on a quad squashed to the floor.
uniform vec3 main : source_color = vec3(1.0, 0.3, 0.1);
uniform vec3 hot : source_color = vec3(1.0, 0.92, 0.75);
uniform float progress = 0.0;
uniform float seed = 0.0;

vec2 fx_cell(vec2 p) {
	return vec2(fx_hash(p + seed), fx_hash(p + seed + 41.7));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 q = p * 3.1 + (fx_noise(p * 7.0 + seed) - 0.5) * 0.5;
	vec2 cell = floor(q);
	vec2 f = fract(q);
	float first = 8.0;
	float second = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			float d = length(o + fx_cell(cell + o) - f);
			if (d < first) { second = first; first = d; }
			else if (d < second) { second = d; }
		}
	}
	float gap = second - first;
	float open = smoothstep(0.0, 0.25, progress);
	float reach = 1.0 - smoothstep(open * 0.62, open * 0.98 + 0.001, r + (fx_noise(p * 5.0 + seed) - 0.5) * 0.35);
	float wide = mix(0.17, 0.05, r) * open;
	float crack = (1.0 - smoothstep(wide * 0.35, wide, gap)) * reach;
	float light = (1.0 - smoothstep(0.0, wide * 3.2, gap)) * reach * (1.0 - smoothstep(0.35, 0.95, progress));
	float fade = 1.0 - smoothstep(0.72, 1.0, progress);
	float heat = 1.0 - smoothstep(0.15, 0.8, progress);
	vec3 seam = mix(vec3(0.07, 0.03, 0.05), mix(main, hot, heat * (1.0 - r)), heat);
	COLOR = vec4(seam * crack * fade + main * light * 0.55 * fade, crack * fade * 0.92);
}
