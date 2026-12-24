shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// Water thrown straight up: UV.y = 1 is the floor. A narrow body that frays
// as it climbs, opens into a white head, and falls down its own sides.
uniform vec3 deep : source_color = vec3(0.02, 0.10, 0.34);
uniform vec3 main : source_color = vec3(0.12, 0.45, 0.92);
uniform vec3 hot : source_color = vec3(0.90, 0.98, 1.0);
uniform vec3 accent : source_color = vec3(0.5, 0.9, 1.0);
uniform float grow = 1.0;
uniform float fade = 0.0;
uniform float aspect = 2.6;     // height over width
uniform float seed = 0.0;
uniform float grain = 1.0;      // how much finer the water is drawn on a big one
uniform float clock = 0.0;

void fragment() {
	float up = (1.0 - UV.y) / max(grow, 0.02);
	float x = UV.x * 2.0 - 1.0;
	float tall = up * aspect;
	x += (fx_noise(vec2(tall * 0.9 - clock * 2.0, seed)) - 0.5) * 0.30 * up;
	float side = abs(x);
	float rough = fx_fbm(vec2(x * 2.2 * grain + seed, tall * 1.5 * grain - clock * 4.5)) - 0.47;
	float fine = fx_fbm(vec2(x * 6.0 * grain + seed, tall * 3.6 * grain - clock * 7.0)) - 0.47;
	// The part still climbing, and the skirt coming back down round it.
	float stem = mix(0.30, 0.42, smoothstep(0.0, 0.8, up)) + 0.30 * smoothstep(0.45, 0.85, up);
	float foot = 0.55 * exp(-tall * 3.2);
	float width = (stem + foot) * sqrt(max(0.0, 1.0 - pow(clamp(up, 0.0, 1.0), 5.0)));
	width *= 1.0 + rough * 1.5 + fine * (0.5 + up);
	float body = 1.0 - smoothstep(width - 0.05, width + 0.03, side);
	float climbing = fx_thread(vec2(x * 5.0 * grain + rough * 2.0 + seed, tall * 0.55 - clock * 3.8), 4.0);
	float falling = fx_thread(vec2(x * 9.0 * grain - seed, tall * 0.9 + clock * 2.6), 4.0) * smoothstep(0.25, 0.8, side / max(width, 0.05));
	float inner = 1.0 - clamp(side / max(width, 0.02), 0.0, 1.0);
	float heat = 0.16 + climbing * 0.50 + falling * 0.36 + inner * 0.10 + rough * 0.6;
	vec3 colour = fx_ramp(deep, main, accent, hot, clamp(heat, 0.0, 0.92));
	float foam = clamp(smoothstep(0.52, 0.92, up + fine * 0.8 + rough * 0.5) + (1.0 - smoothstep(0.02, 0.30, inner + fine * 0.5)) * 0.8
		+ (1.0 - smoothstep(0.0, 0.30, tall + fine * 0.6)), 0.0, 1.0);
	colour = mix(colour, mix(accent, hot, clamp(0.60 + fine * 1.8, 0.0, 1.0)), foam);
	// The head is spray: more holes than water by the top.
	float holes = smoothstep(up * 0.62 - 0.46, up * 0.62 - 0.30, rough + fine * 0.9 + 0.10);
	float gone = smoothstep(fade * 1.25 - 0.25, fade * 1.25, rough * 1.1 + fine * 0.8 + 0.47 - up * fade * 0.4);
	float cover = body * step(up, 1.0) * holes * mix(1.0, gone, step(0.001, fade)) * smoothstep(0.0, 0.03, UV.y) * (1.0 - smoothstep(0.90, 1.0, abs(UV.x * 2.0 - 1.0)));
	cover *= smoothstep(0.0, 0.04, (1.0 - UV.y) + fine * 0.06);
	COLOR = vec4(colour * cover, cover * 0.92);
}
