shader_type canvas_item;
render_mode unshaded;
uniform bool magenta_key = false;
uniform bool use_colour_key = true;
// Vertex colour already carries modulate/self_modulate (fades, hit flashes,
// dimming); the fragment replaces only the texture sample.
// When set (portrait tokens on the turn-order rail), only the diamond
// inscribed in a mask_size box at the node origin is drawn.
uniform vec2 mask_size = vec2(0.0);
varying vec4 tint;
varying vec2 local;

void vertex() {
	tint = COLOR;
	local = VERTEX;
}

// The source atlas declares green-screen material explicitly. This is not a
// generic removal heuristic for ordinary textures; only registered art uses it.
float key_background(vec3 texel) {
	if (magenta_key) {
		// Keep dark violet cloth and emerald accents; only bright key pink is removed.
		return smoothstep(0.45, 0.8, min(texel.r, texel.b) - texel.g);
	}
	return smoothstep(0.18, 0.45, texel.g - max(texel.r, texel.b));
}

// Despill only beside keyed background. Premultiply before averaging.
vec4 keyed_texel(vec4 texel, float edge) {
	if (use_colour_key) {
		float key = key_background(texel.rgb);
		texel.a *= 1.0 - key;
		if (magenta_key) {
			float spill = max(0.0, min(texel.r, texel.b) - texel.g);
			texel.rgb -= vec3(spill, 0.0, spill) * edge;
		} else {
			float spill = max(0.0, texel.g - max(texel.r, texel.b));
			texel.g -= spill * edge;
		}
	}
	return vec4(texel.rgb * texel.a, texel.a);
}

void fragment() {
	// Registered sheets are 1-2k px sources drawn at 2x-6x of the 320x180
	// layout. Box-filter the source texels under each output pixel (up to
	// 4x4 taps) so the art stays sharp at 1080p and alias-free at 360p.
	ivec2 size = textureSize(TEXTURE, 0);
	vec2 texel_uv = UV * vec2(size);
	vec2 footprint = max(fwidth(texel_uv), vec2(1.0));
	int taps = int(clamp(ceil(max(footprint.x, footprint.y)), 1.0, 4.0));
	vec4 sum = vec4(0.0);
	for (int j = 0; j < 4; j++) {
		if (j >= taps) {
			break;
		}
		for (int i = 0; i < 4; i++) {
			if (i >= taps) {
				break;
			}
			vec2 offset = ((vec2(float(i), float(j)) + 0.5) / float(taps) - 0.5) * footprint;
			ivec2 point = ivec2(floor(texel_uv + offset));
			ivec2 last = size - ivec2(1);
			vec4 texel = texelFetch(TEXTURE, clamp(point, ivec2(0), last), 0);
			float edge = 0.0;
			if (use_colour_key) {
				for (int axis = 0; axis < 4; axis++) {
					ivec2 delta = ivec2(1, 0);
					if (axis == 1) { delta = ivec2(-1, 0); }
					if (axis == 2) { delta = ivec2(0, 1); }
					if (axis == 3) { delta = ivec2(0, -1); }
					vec4 neighbour = texelFetch(TEXTURE, clamp(point + delta, ivec2(0), last), 0);
					edge = max(edge, max(key_background(neighbour.rgb), 1.0 - neighbour.a));
				}
			}
			sum += keyed_texel(texel, edge);
		}
	}
	sum /= float(taps * taps);
	vec3 rgb = sum.a > 0.0 ? sum.rgb / sum.a : vec3(0.0);
	float mask = 1.0;
	if (mask_size.x > 0.0) {
		vec2 d = abs(local / mask_size - 0.5);
		mask = step(d.x + d.y, 0.5);
	}
	COLOR = vec4(rgb, sum.a * mask) * tint;
}
