shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// A spinning swirl of fine threads. `hole` empties the middle into a black
// disc with a burning rim; without it the middle is white hot.
uniform vec3 deep : source_color = vec3(0.16, 0.03, 0.36);
uniform vec3 main : source_color = vec3(0.62, 0.32, 1.0);
uniform vec3 hot : source_color = vec3(0.95, 0.88, 1.0);
uniform vec3 accent : source_color = vec3(0.35, 0.72, 1.0);
uniform float power = 1.0;
uniform float hole = 0.0;
uniform float twist = 3.4;
uniform float spin = 7.0;
uniform float clock = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x) + log(r + 0.06) * twist - clock * spin;
	vec2 ring = vec2(cos(a), sin(a));
	float threads = fx_thread(ring * 2.1 + vec2(r * 5.0, clock * 0.6), 7.0) * 0.9
		+ fx_thread(ring * 4.3 + vec2(-r * 7.0, 4.0 + clock), 9.0) * 0.8
		+ fx_thread(ring * 8.0 + vec2(r * 11.0, 9.0), 10.0) * 0.45;
	float cloud = fx_fbm(ring * 1.6 + r * 3.0 + clock * 0.4);
	float body = 1.0 - smoothstep(0.30 + cloud * 0.35, 0.72 + cloud * 0.35, r);
	float edge = 1.0 - smoothstep(0.82, 1.0, r);
	float core = exp(-r * r * 26.0) * (1.0 - hole) * 1.6;
	vec3 colour = fx_ramp(deep, main, main, hot, clamp(cloud * 0.55 + threads * 0.5 + core, 0.0, 1.0));
	colour = mix(colour, accent, clamp(threads * smoothstep(0.35, 0.8, r) * 0.8, 0.0, 0.8));
	float light = threads * (0.55 + 0.6 * (1.0 - r)) + core + cloud * body * 0.45;
	float cover = clamp(body * 0.62 + threads * 0.4 + core, 0.0, 1.0);
	if (hole > 0.0) {
		float rim = exp(-pow((r - hole) * 17.0, 2.0));
		float inside = 1.0 - smoothstep(hole - 0.05, hole, r);
		colour = mix(colour, hot, clamp(rim * 1.2, 0.0, 1.0));
		light = mix(light + rim * 1.5, 0.0, inside);
		cover = max(cover, inside);
		colour = mix(colour, vec3(0.012, 0.0, 0.03), inside);
	}
	cover *= edge * power;
	light *= edge * power;
	COLOR = vec4(colour * (cover * 0.8 + light * 0.75), cover);
}
