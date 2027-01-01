shader_type spatial;
render_mode cull_disabled, specular_disabled;
// A painted sprite standing in the 3D world: characters, props and the cut
// sides of solid props. UV is a place inside `region`; the filter is the 2D
// game's own (scripts/art/colour_key.gdshader), so the art reads the same.

uniform sampler2D atlas : filter_nearest, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);   // x, y, width, height in texels
uniform int key_mode = 0;           // 0 alpha, 1 green screen, 2 magenta screen
uniform vec4 tint = vec4(1.0);
uniform float sway = 0.0;           // foliage: how far the top moves, in tiles
uniform float round_off = 0.5;      // how much a flat card is lit as if it had a belly
uniform float glow = 0.0;           // lamplit windows and flames after dark
uniform float hue_shift = 0.0;      // re-roofed houses (roof_variant.gdshader)
uniform float saturation_scale = 1.0;
uniform float value_scale = 1.0;
uniform float cut = 0.5;
uniform vec4 slates = vec4(0.0);    // a patch of nothing but roof, in the region's texels

varying float solid_side;           // COLOR.r: 1 on the cut sides of a block
varying float shade;                // COLOR.g: painted shade
varying float roofed;               // COLOR.b: 1 where UV counts texels of roof

void vertex() {
	solid_side = COLOR.r;
	shade = COLOR.g;
	roofed = COLOR.b;
	if (sway > 0.0) {
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float high = 1.0 - UV.y;
		float gust = sin(TIME * 0.9 + at.x * 0.45 + at.z * 0.3) + 0.4 * sin(TIME * 2.3 + at.x * 1.7);
		VERTEX.x += gust * sway * high * high;
	}
}

float key_background(vec3 texel) {
	if (key_mode == 2) {
		return smoothstep(0.45, 0.8, min(texel.r, texel.b) - texel.g);
	}
	return smoothstep(0.18, 0.45, texel.g - max(texel.r, texel.b));
}

vec4 texel_at(ivec2 point, ivec2 low, ivec2 high) {
	vec4 texel = texelFetch(atlas, clamp(point, low, high), 0);
	if (key_mode > 0) {
		texel.a *= 1.0 - key_background(texel.rgb);
		if (key_mode == 2) {
			// Pink that bled into the outline.
			float spill = max(0.0, min(texel.r, texel.b) - texel.g);
			texel.rgb -= vec3(spill, 0.0, spill) * smoothstep(0.12, 0.4, spill);
		}
	}
	return vec4(texel.rgb * texel.a, texel.a);
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));
	vec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1.0e-10)), d / (q.x + 1.0e-10), q.x);
}

vec3 re_roof(vec3 rgb) {
	// Only the blue slates change, as in scripts/overworld/roof_variant.gdshader.
	vec3 hsv = rgb2hsv(rgb);
	float roof = smoothstep(0.52, 0.58, hsv.x) * (1.0 - smoothstep(0.72, 0.78, hsv.x)) * smoothstep(0.12, 0.25, hsv.y);
	vec3 p = abs(fract(vec3(hsv.x + hue_shift) + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);
	vec3 dyed = hsv.z * value_scale * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), clamp(hsv.y * saturation_scale, 0.0, 1.0));
	return mix(rgb, dyed, roof);
}

void fragment() {
	vec2 at = region.xy + UV * region.zw;
	if (roofed > 0.5) {
		// Laid over and over, turned at every seam so no edge shows.
		at = region.xy + slates.xy + slates.zw - abs(mod(UV, 2.0 * slates.zw) - slates.zw);
	}
	ivec2 low = ivec2(region.xy);
	ivec2 high = ivec2(region.xy + region.zw) - ivec2(1);
	vec2 footprint = clamp(max(abs(dFdx(at)), abs(dFdy(at))), vec2(1.0), vec2(6.0));
	int taps = int(clamp(ceil(max(footprint.x, footprint.y)), 1.0, 4.0));
	vec4 sum = vec4(0.0);
	for (int j = 0; j < taps; j++) {
		for (int i = 0; i < taps; i++) {
			vec2 offset = ((vec2(float(i), float(j)) + 0.5) / float(taps) - 0.5) * footprint;
			sum += texel_at(ivec2(floor(at + offset)), low, high);
		}
	}
	sum /= float(taps * taps);
	vec3 rgb = sum.a > 0.0 ? sum.rgb / sum.a : vec3(0.0);
	float alpha = mix(sum.a, 1.0, solid_side) * tint.a;
	if (hue_shift != 0.0) {
		rgb = re_roof(rgb);
	}
	rgb *= tint.rgb * shade;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = cut * min(tint.a, 1.0);
	ALBEDO = max(rgb, vec3(0.0));
	ROUGHNESS = 1.0;
	// The front of a card faces the viewer and a little up; a belly turns its
	// edges away, so a low sun models it instead of lighting it like paper.
	vec3 facing = normalize(vec3((UV.x - 0.5) * 2.0 * round_off * sign(MODEL_MATRIX[0].x), 0.45, 1.0));
	vec3 normal = mix((VIEW_MATRIX * vec4(facing, 0.0)).xyz, NORMAL, solid_side);
	NORMAL = normalize(normal);
	float warm = smoothstep(0.62, 0.86, rgb.r) * smoothstep(0.12, 0.34, rgb.r - rgb.b) * smoothstep(0.38, 0.55, rgb.g);
	float cold = smoothstep(0.70, 0.90, rgb.b) * smoothstep(0.20, 0.40, rgb.b - rgb.r);
	EMISSION = ALBEDO * glow * max(warm, cold) * (1.0 - solid_side);
}
