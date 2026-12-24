// Shared by the Crest effect shaders: smooth value noise and what is built on it.

float fx_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float fx_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(fx_hash(cell), fx_hash(cell + vec2(1.0, 0.0)), f.x),
		mix(fx_hash(cell + vec2(0.0, 1.0)), fx_hash(cell + vec2(1.0, 1.0)), f.x), f.y);
}

float fx_fbm(vec2 p) {
	float sum = 0.0;
	float weight = 0.5;
	for (int i = 0; i < 4; i++) {
		sum += weight * fx_noise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		weight *= 0.5;
	}
	return sum;
}

// Bright threads on nothing: one minus the distance from the middle value.
float fx_thread(vec2 p, float sharp) {
	return pow(1.0 - abs(fx_noise(p) * 2.0 - 1.0), sharp);
}

// Dark to deep to main, through the Crest's second colour, to white hot.
vec3 fx_ramp(vec3 deep, vec3 main, vec3 second, vec3 hot, float heat) {
	vec3 c = mix(deep, main, smoothstep(0.0, 0.42, heat));
	c = mix(c, mix(main, second, 0.8), smoothstep(0.42, 0.72, heat));
	return mix(c, hot, smoothstep(0.70, 1.0, heat));
}
