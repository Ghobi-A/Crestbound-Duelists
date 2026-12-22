shader_type canvas_item;
// The live screen behind a menu or result: blurred, cooled and sunk into
// obsidian. `ember` adds slow crimson haze for a defeat.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float dim : hint_range(0.0, 1.0) = 0.72;
uniform float ember : hint_range(0.0, 1.0) = 0.0;
uniform bool sharp = false;
uniform vec4 deep : source_color = vec4(0.043, 0.063, 0.098, 1.0);
uniform vec4 crimson : source_color = vec4(0.663, 0.239, 0.286, 1.0);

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

void fragment() {
	vec3 soft = texture(screen_tex, SCREEN_UV).rgb * 0.16;
	for (int i = 0; i < 12; i++) {
		float angle = float(i) * 2.39996;
		float reach = sqrt((float(i) + 0.5) / 12.0);
		vec2 offset = vec2(cos(angle) * 0.5625, sin(angle)) * reach * 0.032;
		soft += texture(screen_tex, SCREEN_UV + offset).rgb * 0.07;
	}
	if (sharp) {
		vec3 scene = texture(screen_tex, SCREEN_UV).rgb;
		float shade = mix(0.86, 0.12, smoothstep(0.12, 0.72, SCREEN_UV.y));
		COLOR = vec4(mix(mix(scene, soft, shade), deep.rgb, shade * 0.92), COLOR.a);
	} else {
	float luma = dot(soft, vec3(0.299, 0.587, 0.114));
	soft = mix(soft, vec3(luma) * vec3(0.72, 0.88, 1.18), 0.65);
	vec3 colour = mix(soft, deep.rgb, dim);
	float edge = smoothstep(0.35, 0.95, distance(SCREEN_UV, vec2(0.5)));
	colour = mix(colour, deep.rgb * 0.55, edge * 0.7);
	if (ember > 0.0) {
		// Two drifting diagonal wisps, kept clear of the words in the middle.
		vec2 p = SCREEN_UV * vec2(1.78, 1.0);
		float lane = p.y + p.x * 0.55;
		float haze = noise(vec2(lane * 5.0, p.x * 1.6 - TIME * 0.05)) * noise(vec2(lane * 13.0 + 7.0, p.x * 3.0 - TIME * 0.09));
		float thread = pow(1.0 - abs(noise(vec2(lane * 3.0, p.x * 2.2 - TIME * 0.04)) * 2.0 - 1.0), 7.0);
		float sides = smoothstep(0.18, 0.5, abs(SCREEN_UV.x - 0.5));
		colour += crimson.rgb * (haze * 0.7 + thread * 0.4) * sides * ember * 0.62;
	}
	COLOR = vec4(colour, COLOR.a);
	}
}
