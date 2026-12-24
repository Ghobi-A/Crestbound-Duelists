shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// A torrent along the quad, source at x = 0: fire, void or water, by colour.
// `grow` is how far the head has reached; `fade` eats it away in rags.
// `comet` gives it a round burning head at the far end and a thin tail.
uniform vec3 deep : source_color = vec3(0.6, 0.08, 0.0);
uniform vec3 main : source_color = vec3(1.0, 0.45, 0.08);
uniform vec3 hot : source_color = vec3(1.0, 0.97, 0.8);
uniform vec3 accent : source_color = vec3(1.0, 0.8, 0.4);
uniform float grow = 1.0;
uniform float fade = 0.0;
uniform float aspect = 6.0;     // length over width
uniform float speed = 7.0;
uniform float ragged = 0.55;
uniform float hollow = 0.0;     // a dark middle, for void
uniform float flare = 0.0;      // wider at the far end
uniform float comet = 0.0;
uniform float clock = 0.0;

void fragment() {
	float x = UV.x;
	float y = UV.y * 2.0 - 1.0;
	vec2 flow = vec2(x * aspect - clock * speed, y * 0.9);
	// The stream snakes and swells; it is never a bar.
	y += (fx_noise(flow * vec2(0.55, 0.4) + 3.0) - 0.5) * 0.55 * ragged * smoothstep(0.0, 0.25, x);
	float n = fx_fbm(flow * vec2(1.1, 2.6));
	float m = fx_fbm(flow * vec2(1.9, 5.5) + 8.0);
	float reach = max(grow, 0.001);
	float stream = smoothstep(0.0, 0.07, x) * mix(1.0, mix(0.55, 1.0, x), clamp(flare, 0.0, 1.0))
		* pow(clamp((reach - x) / (0.42 * reach), 0.0, 1.0), 0.55);
	float along = (x - (1.0 - 1.0 / aspect)) * aspect;      // -1..1 across the head
	float tear = x < 1.0 - 1.0 / aspect ? pow(x / (1.0 - 1.0 / aspect), 1.4) : sqrt(max(0.0, 1.0 - along * along));
	float width = mix(stream, tear * 0.95, comet) * (0.88 - ragged * 0.95 * (1.0 - n)) * (1.0 - fade * 0.35);
	width = max(width, 0.0001);
	float side = abs(y) / width;
	float body = 1.0 - smoothstep(0.72, 1.0, side);
	float heat = clamp((1.0 - side) * 0.85 + (m - 0.47) * 1.9 + 0.10 - fade * 0.35, 0.0, 1.0);
	heat = max(heat, comet * (1.0 - smoothstep(0.1, 0.85, length(vec2(along, y)))));
	vec3 colour = fx_ramp(deep, main, accent, hot, heat);
	float gone = smoothstep(fade * 1.35 - 0.35, fade * 1.35 - 0.05, n * 0.6 + m * 0.55);
	float cover = body * mix(1.0, gone, step(0.001, fade));
	float dark = hollow * (1.0 - smoothstep(0.10, 0.48, side + (m - 0.5) * 0.9));
	colour = mix(colour, vec3(0.03, 0.0, 0.07), dark);
	float halo = exp(-y * y * 4.5) * (1.0 - smoothstep(0.7, 1.0, abs(UV.y * 2.0 - 1.0)))
		* smoothstep(0.0, 0.12, x) * (1.0 - smoothstep(reach * 0.75, reach, x)) * (1.0 - fade) * 0.26;
	COLOR = vec4(colour * cover * (1.0 + heat * 0.3 * (1.0 - dark)) + main * halo, cover * 0.90);
}
