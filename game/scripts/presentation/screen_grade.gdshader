shader_type canvas_item;
// Grade the world under the HUD without softening scenery silhouettes.
uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform bool bloom_enabled = false;
const float BLOOM_THRESHOLD = 0.78;
const float BLOOM_STRENGTH = 0.10;
const vec3 LUMA = vec3(0.299, 0.587, 0.114);
uniform vec3 warm : source_color = vec3(1.04, 1.01, 0.92);
uniform vec3 cool : source_color = vec3(0.86, 0.95, 1.06);
uniform float vignette = 0.12;
// How much of the grade applies (1 = the full look). Battles can ease a
// place's grade so fighters keep their own colours against it.
uniform float amount : hint_range(0.0, 1.0) = 1.0;

const vec2 DISK[8] = vec2[](vec2(1.0, 0.0), vec2(0.707, 0.707), vec2(0.0, 1.0), vec2(-0.707, 0.707),
	vec2(-1.0, 0.0), vec2(-0.707, -0.707), vec2(0.0, -1.0), vec2(0.707, -0.707));

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 col = texture(screen, uv).rgb;
	vec3 source = col;
	// One logical pixel in screen UV (the layout is 320x180).
	vec2 px = vec2(1.0 / 320.0, 1.0 / 180.0);
	if (bloom_enabled) {
		vec3 bright = vec3(0.0);
		for (int i = 0; i < 8; i++) {
			vec3 sample_rgb = texture(screen, uv + DISK[i] * px * 2.4).rgb;
			float excess = max(dot(sample_rgb, LUMA) - BLOOM_THRESHOLD, 0.0);
			bright += sample_rgb * excess;
		}
		col += bright * (BLOOM_STRENGTH / 8.0);
	}
	// Grade: cool shadows, warm highlights, a touch more saturation.
	float luma = dot(col, LUMA);
	col *= mix(cool, warm, smoothstep(0.15, 0.75, luma));
	col = mix(vec3(luma), col, 1.04);
	col = col * col * (3.0 - 2.0 * col) * 0.22 + col * 0.78;  // gentle S-curve
	vec2 centred = uv - 0.5;
	float v = 1.0 - smoothstep(0.25, 0.72, length(centred * vec2(1.0, 0.85)));
	col *= mix(1.0 - vignette, 1.0, v);
	COLOR = vec4(mix(source, col, amount), 1.0);
}
