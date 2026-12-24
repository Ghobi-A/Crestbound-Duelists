shader_type canvas_item;
render_mode unshaded;
#include "res://scripts/presentation/fx/fx_noise.gdshaderinc"

// Bark on a Line2D: rounded across, grained along, lit down one side.
uniform vec3 bark : source_color = vec3(0.23, 0.17, 0.10);
uniform vec3 glow : source_color = vec3(0.45, 0.95, 0.45);
uniform float length_px = 60.0;
uniform float seed = 0.0;
uniform float sap = 0.6;
uniform float clock = 0.0;

void fragment() {
	float y = UV.y * 2.0 - 1.0;
	float x = UV.x * length_px;
	float round_ = sqrt(max(0.0, 1.0 - y * y));
	float grain = fx_noise(vec2(x * 0.16 + seed, y * 4.0 + sin(x * 0.12) * 0.8)) * 0.6 + fx_noise(vec2(x * 0.5, y * 9.0 + seed)) * 0.4;
	float lit = clamp(0.22 + round_ * 0.45 - y * 0.42, 0.0, 1.1);
	vec3 colour = bark * (0.35 + lit * 1.5) * (0.55 + grain * 0.85);
	colour = mix(colour, bark * 0.16, smoothstep(0.80, 0.98, abs(y)));
	float vein = fx_thread(vec2(x * 0.10 - clock * 1.5, y * 1.8 + seed), 9.0) * round_;
	colour += glow * vein * sap + glow * smoothstep(0.35, 0.8, -y) * (1.0 - smoothstep(0.8, 0.97, -y)) * 0.22;
	// The foot is lost in broken ground, not cut off.
	float buried = smoothstep(0.0, 0.10, UV.x + (fx_noise(vec2(y * 3.0 + seed, 1.0)) - 0.5) * 0.10);
	COLOR = vec4(colour * (0.55 + 0.45 * smoothstep(0.0, 0.25, UV.x)), COLOR.a * (1.0 - smoothstep(0.93, 1.0, abs(y))) * buried);
}
