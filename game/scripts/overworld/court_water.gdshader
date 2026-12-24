shader_type canvas_item;
// Deep, still water in the Hollow Court. depth_tex (PaintedInterior) says how
// far each point lies from the bank and how far below the north bank, so the
// edge can be worn, the shallows can show their stone and the far bank its
// face. No tile shows, and nothing is redrawn from script.

uniform sampler2D depth_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D stone_tex : filter_linear_mipmap, repeat_enable;
uniform vec4 area;     // x0, y0, x1, y1 in tiles
uniform vec4 bridge;   // the same; zero when nothing crosses

varying vec2 at;   // game pixels

void vertex() {
	at = VERTEX;
}

float rings(vec2 p, float t) {
	// Drops from the roof, one circle at a time in each stretch of water.
	float total = 0.0;
	for (int i = 0; i < 3; i++) {
		float turn = t / 5.0 + float(i) * 0.37;
		vec2 seed = texture(noise_tex, vec2(floor(turn) * 0.137 + float(i) * 0.41, float(i) * 0.23)).rg;
		vec2 centre = mix(area.xy, area.zw, fract(seed * 7.0)) * 16.0;
		float age = fract(turn);
		float away = length((p - centre) * vec2(1.0, 1.7));
		float ring = 1.0 - smoothstep(0.0, 1.1, abs(away - age * 24.0));
		float second = 1.0 - smoothstep(0.0, 1.0, abs(away - age * 24.0 + 5.0));
		total += (ring + second * 0.5) * (1.0 - age) * step(5.0, age * 24.0 + 5.0);
	}
	return total;
}

void fragment() {
	vec2 baked = texture(depth_tex, (at / 16.0 - area.xy) / (area.zw - area.xy)).rg;
	float worn = (texture(noise_tex, at / 70.0).r - 0.5) * 7.0 + (texture(noise_tex, at / 41.0).g - 0.5) * 2.2;
	float bank = (baked.r - 0.5) * 64.0 + worn;
	float north = baked.g * 64.0 + worn;
	float deep = smoothstep(1.0, 21.0, bank);
	vec2 drift = vec2(TIME * 0.006, TIME * 0.003);
	float swell = texture(noise_tex, at / vec2(120.0, 52.0) + drift).r;

	// Shallows over sunken paving, falling away to black.
	vec3 bed = texture(stone_tex, (at + (swell - 0.5) * 5.0) / 96.0).rgb;
	vec3 col = mix(vec3(0.085, 0.165, 0.205) + (bed - 0.45) * 0.22, vec3(0.012, 0.030, 0.058), deep);
	col *= 0.85 + 0.35 * swell;

	// Faint light on the surface, in long broken strokes.
	float stroke = texture(noise_tex, at / vec2(58.0, 11.0) + drift * vec2(2.2, -1.0)).g;
	col += vec3(0.10, 0.17, 0.22) * smoothstep(0.66, 0.80, stroke) * mix(0.55, 1.0, deep);
	col += vec3(0.16, 0.24, 0.29) * rings(at, TIME) * smoothstep(3.0, 9.0, bank);

	// The far bank's cut face, dark and wet, down to the waterline.
	float face = 1.0 - smoothstep(6.0, 6.8, north);
	vec3 cut_stone = texture(stone_tex, vec2(at.x / 70.0, at.y / 46.0)).rgb;
	cut_stone = vec3(dot(cut_stone, vec3(0.33))) * vec3(0.36, 0.42, 0.52);
	col = mix(col, cut_stone * mix(1.0, 0.45, smoothstep(0.0, 6.5, north)), face);
	float line = smoothstep(6.0, 6.7, north) * (1.0 - smoothstep(6.9, 7.8, north));
	col += vec3(0.16, 0.24, 0.28) * line * (0.6 + 0.4 * swell);
	// Everywhere else the bank only leaves a wet lip.
	float lip = smoothstep(-0.4, 0.3, bank) * (1.0 - smoothstep(0.5, 1.7, bank)) * (1.0 - face);
	col += vec3(0.13, 0.17, 0.19) * lip;

	if (bridge.z > bridge.x) {
		// Its shadow, thrown a little east.
		vec2 q = at - vec2(5.0, 0.0);
		float under = smoothstep(bridge.x * 16.0 - 13.0, bridge.x * 16.0 - 4.0, q.x) * (1.0 - smoothstep(bridge.z * 16.0 + 6.0, bridge.z * 16.0 + 15.0, q.x));
		col *= 1.0 - 0.6 * under;
	}
	// A dark seam where the floor breaks off, so the edge has a thickness.
	float seam = smoothstep(-3.2, -0.6, bank) * (1.0 - smoothstep(-0.6, 0.0, bank));
	COLOR = vec4(mix(vec3(0.02, 0.03, 0.05), col, step(-0.3, bank)), max(smoothstep(-0.6, 0.2, bank), seam * 0.55));
}
