shader_type canvas_item;
// What lies behind VICTORY and DEFEAT: the field sinks away and the outcome
// takes the frame. Defeat is slow crimson cloud; victory is blue silk with
// gold motes. Both stay dark in the middle, where the words are.

uniform bool victory = true;
uniform float drift = 1.0;     // 0 holds the picture still
uniform vec4 deep : source_color = vec4(0.027, 0.043, 0.078, 1.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cloud(vec2 p) {
	float sum = 0.0;
	float gain = 0.5;
	for (int i = 0; i < 5; i++) {
		sum += noise(p) * gain;
		p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p;
		gain *= 0.5;
	}
	return sum;
}

// One fold of silk: a bright lip with a long soft fall below it.
float silk(vec2 p, float base, float slope, float phase, float t) {
	float line = base + slope * p.x + 0.09 * sin(p.x * 2.6 + phase + t) + 0.04 * sin(p.x * 5.7 + phase * 2.3 - t * 0.7);
	float below = p.y - line;
	float lip = exp(-abs(below) * 95.0);
	float fall = smoothstep(0.0, 0.012, below) * exp(-below * 9.0);
	float weave = 0.75 + 0.25 * sin(p.x * 9.0 + below * 34.0 + phase);
	return lip * 0.5 + fall * 0.6 * weave;
}

float motes(vec2 p, float cells, float t) {
	p.y += t * 0.05;
	vec2 cell = floor(p * cells);
	float seed = hash(cell);
	vec2 at = vec2(hash(cell + 3.1), hash(cell + 7.7)) * 0.7 + 0.15;
	float twinkle = 0.55 + 0.45 * sin(t * 2.0 + seed * 40.0);
	return step(0.86, seed) * smoothstep(0.075, 0.0, distance(fract(p * cells), at)) * twinkle;
}

void fragment() {
	vec2 p = SCREEN_UV * vec2(1.7778, 1.0);
	float t = TIME * drift;
	float middle = smoothstep(0.16, 0.62, distance(p, vec2(0.889, 0.48)) );
	vec3 colour;
	if (victory) {
		colour = mix(deep.rgb, vec3(0.03, 0.065, 0.135), smoothstep(1.0, 0.0, SCREEN_UV.y) * 0.6);
		float folds = silk(p, 0.98, -0.50, 0.6, t * 0.22) * smoothstep(0.75, 1.5, p.x)
			+ silk(p, 0.52, 0.30, 2.1, t * 0.17) * smoothstep(0.95, 0.05, p.x) * 0.8
			+ silk(p, 1.16, -0.18, 4.0, t * 0.2) * 0.75;
		colour += vec3(0.10, 0.27, 0.62) * folds * mix(0.18, 0.95, middle);
		float gold = motes(p, 26.0, t) + motes(p + 4.7, 15.0, t * 0.7) * 1.3;
		colour += vec3(1.0, 0.76, 0.36) * gold * mix(0.12, 0.8, middle);
	} else {
		colour = mix(deep.rgb, vec3(0.075, 0.025, 0.04), 0.75);
		vec2 q = p * 1.5 + vec2(t * 0.02, -t * 0.012);
		float warp = cloud(q + 2.0 * cloud(q * 1.2 + vec2(3.1, t * 0.015)));
		float body = smoothstep(0.36, 0.86, warp);
		float crest_ = smoothstep(0.56, 0.9, warp);
		colour += (vec3(0.33, 0.075, 0.115) * body + vec3(0.46, 0.19, 0.22) * crest_ * crest_) * mix(0.10, 1.0, middle);
		colour += vec3(1.0, 0.36, 0.24) * motes(p, 22.0, t) * middle * 0.5;
	}
	float vignette = smoothstep(1.15, 0.45, distance(SCREEN_UV, vec2(0.5)) * 1.35);
	colour *= mix(0.55, 1.0, vignette);
	COLOR = vec4(colour, COLOR.a);
}
