shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// A cut through the air: a crescent that runs from tail to head, bright on
// its outer edge, and tears into threads as it dies.
uniform vec3 deep : source_color = vec3(0.35, 0.0, 0.02);
uniform vec3 main : source_color = vec3(1.0, 0.2, 0.1);
uniform vec3 hot : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 accent : source_color = vec3(1.0, 0.8, 0.4);
uniform float progress = 0.0;
uniform float span = 2.5;       // radians of arc
uniform float girth = 0.42;     // thickness at the belly, of the radius
uniform float seed = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float s = (atan(p.y, p.x) + span * 0.5) / span;    // 0 tail, 1 head
	float head = smoothstep(0.0, 0.38, progress) * 1.12;
	float tail = smoothstep(0.30, 1.0, progress) * 1.05 - 0.05;
	float belly = pow(clamp(sin(clamp(s, 0.0, 1.0) * PI), 0.0, 1.0), 0.75);
	float inner = 0.94 - girth * belly;
	float across = clamp((r - inner) / max(0.94 - inner, 0.001), 0.0, 1.0);
	float shape = smoothstep(inner - 0.02, inner + 0.06, r) * (1.0 - smoothstep(0.92, 0.955, r));
	shape *= step(0.0, s) * step(s, 1.0) * smoothstep(0.0, 0.05, belly);
	shape *= 1.0 - smoothstep(head - 0.10, head, s);
	float streak = fx_noise(vec2(s * 5.0 + seed, r * 34.0)) * 0.6 + fx_noise(vec2(s * 12.0, r * 70.0 + seed)) * 0.4;
	float torn = smoothstep(tail, tail + 0.55, s + (streak - 0.5) * 0.7);
	float dying = 1.0 - smoothstep(0.55, 1.0, progress);
	float heat = clamp(pow(across, 2.2) * 1.05 + (streak - 0.45) * 0.55, 0.0, 1.0);
	float cover = shape * torn * mix(streak, 1.0, across) * dying;
	vec3 colour = fx_ramp(deep, main, accent, hot, heat);
	float rim = smoothstep(0.72, 0.98, across) * shape * torn * dying;
	COLOR = vec4(colour * cover + hot * rim * 0.55, cover * 0.86);
}
