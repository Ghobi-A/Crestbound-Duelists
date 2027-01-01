// The painted outdoor ground, for any shader that has a place on the map:
// painted_terrain.gdshader draws it flat, hd2d/hd2d_ground.gdshader lays it
// out in 3D. Material fields (built offline by tools/build_painted_terrain.py
// from the map rows) are thresholded through noise, so paths wind, corners
// round off and shorelines read as natural.
// Presentation only: collision still reads the map rows.

uniform sampler2D fields : filter_linear, repeat_disable;     // R path, G water, B forest, A tall grass
uniform sampler2D noise_tex : filter_linear, repeat_enable;   // tileable fBm: R broad, G medium, B fine
uniform sampler2D grass_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D path_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_tex : filter_linear_mipmap, repeat_enable;   // the same cobbles with moss between them
uniform sampler2D water_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D tall_tex : filter_linear_mipmap, repeat_enable;
uniform vec2 map_tiles = vec2(60.0, 35.0);
uniform float texture_tiles = 6.0;      // tiles covered by one ground texture
uniform float path_tiles = 6.0;         // and by the path's
uniform float edge_warp = 0.16;         // field units of noise added at edges
uniform float detail = 1.0;             // 0 on the Low preset: no water animation
uniform float time_scale = 1.0;
uniform float mossy = 0.0;              // 1 for cobbles: moss creeps in from the grass
uniform float formal = 0.0;             // 1 for city paving: ruled edges and a kerb
uniform vec3 forest_tint : source_color = vec3(0.10, 0.17, 0.09);

vec3 sample_bombed(sampler2D tex, vec2 tiles, float variation) {
	// Two lookups at different offsets hide the repeat. They trade places
	// over a narrow band, so no area shows both at once as a ghost.
	vec2 uv = tiles / texture_tiles;
	vec2 uv2 = uv + vec2(0.37, 0.61);
	float mix_t = smoothstep(0.47, 0.53, variation);
	return mix(texture(tex, uv).rgb, texture(tex, uv2).rgb, mix_t);
}

float edge(float field, float threshold, float warp, float softness) {
	return smoothstep(threshold - softness, threshold + softness, field + warp);
}

vec3 painted_ground(vec2 tile_pos, float time, out float water) {
	// The ground's colour (sRGB, as painted) at a point given in tiles.
	vec2 field_uv = tile_pos / map_tiles;
	vec4 f = texture(fields, field_uv);
	vec3 n_broad = texture(noise_tex, tile_pos / 23.0).rgb;
	// The path meanders: its field is read through a broad domain warp of
	// up to ~0.6 tile, so long straight edges bow and corners sweep.
	vec2 meander = (texture(noise_tex, tile_pos / 41.0).gb - 0.5) * 1.2 * (1.0 - formal);
	f.r = texture(fields, (tile_pos + meander) / map_tiles).r;
	// Shorelines wander too: a finer domain warp (up to ~0.35 tile) so pond
	// and creek edges never follow the tile grid in straight lines.
	vec2 shore = (texture(noise_tex, tile_pos / 9.0 + vec2(0.31, 0.77)).rg - 0.5) * 0.7 * (1.0 - formal);
	f.g = texture(fields, (tile_pos + shore) / map_tiles).g;
	vec3 n_fine = texture(noise_tex, tile_pos / 3.1).rgb;
	float warp = (n_fine.g - 0.5) * edge_warp * 2.0 + (n_broad.b - 0.5) * edge_warp;

	// Meadow base with a gentle broad tonal drift (sunlit / shaded patches).
	vec3 ground = sample_bombed(grass_tex, tile_pos, n_broad.r);
	float quiet = texture(noise_tex, tile_pos / 13.0 + vec2(0.17, 0.53)).r;
	// Sunlit meadow: lift and warm the grass toward the reference's yellow-green.
	ground = ground * vec3(1.22, 1.20, 0.98) + vec3(0.025, 0.03, 0.0);
	ground *= mix(0.88, 1.12, n_broad.g);

	// Tall encounter grass: denser, darker blades, still clearly grass.
	// Its edge wanders and breaks into clumps, never the encounter grid's line.
	vec2 stray = (texture(noise_tex, tile_pos / 7.0 + vec2(0.63, 0.21)).rg - 0.5) * 3.4;
	f.a = texture(fields, (tile_pos + stray) / map_tiles).a;
	float tall = edge(f.a, 0.5, warp * 1.6, 0.10);
	vec3 tall_col = sample_bombed(tall_tex, tile_pos, n_broad.g) * vec3(1.08, 1.05, 0.85);
	tall_col *= mix(0.84, 1.14, quiet);
	float skirt = edge(f.a, 0.34, warp * 1.6, 0.12) * (1.0 - tall);
	ground = mix(ground, ground * vec3(0.74, 0.80, 0.70), skirt * 0.8);
	ground = mix(ground, tall_col, tall);

	// Path (dirt or cobbles) with a darker verge where it meets grass.
	float path_warp = warp * (1.0 - formal * 0.92);
	// Along a canal the kerb runs right out to the quay, with no grass between.
	float street_end = 0.15 * formal * smoothstep(0.12, 0.24, f.g);
	float path = edge(f.r, 0.5 - street_end, path_warp, 0.035);
	float verge = edge(f.r, 0.42 - street_end, path_warp, 0.05) * (1.0 - path);
	vec2 path_uv = tile_pos / path_tiles;
	vec3 dirt = texture(path_tex, path_uv).rgb;
	// Moss keeps to the stones beside the grass.
	float damp = (1.0 - smoothstep(0.56, 0.86, f.r + (n_fine.r - 0.5) * 0.3)) * mossy;
	dirt = mix(dirt, texture(moss_tex, path_uv).rgb, damp);
	dirt *= mix(0.92, 1.06, n_broad.r);
	// Wide paving wears unevenly: walked pale in places, damp in others.
	dirt *= mix(0.86, 1.12, smoothstep(0.25, 0.75, texture(noise_tex, tile_pos / 29.0 + vec2(0.41, 0.09)).r));
	ground = mix(ground, ground * vec3(0.66, 0.62, 0.48), verge * 0.7);
	// A city street ends in a kerb of long pale stones, not in grass.
	float kerb = formal * path * (1.0 - smoothstep(0.76, 0.80, f.r));
	vec2 slope = vec2(dFdx(f.r), dFdy(f.r));
	float run = abs(slope.x) > abs(slope.y) ? tile_pos.y : tile_pos.x;
	float joint = step(0.93, fract(run * 0.95));
	vec3 kerbstone = vec3(0.66, 0.61, 0.53) * mix(0.90, 1.08, texture(noise_tex, vec2(floor(run * 0.95) * 0.173, 0.31)).r);
	kerbstone *= 1.0 - 0.45 * joint - 0.35 * smoothstep(0.70, 0.78, f.r);
	dirt = mix(dirt, kerbstone, kerb);
	ground = mix(ground, dirt, path);

	// Forest floor sinks into shade under the canopy.
	// Forest floor: tall undergrowth sinking into canopy shade.
	float forest = edge(f.b, 0.55, warp, 0.12);
	vec3 undergrowth = sample_bombed(tall_tex, tile_pos * 0.8, n_broad.r) * forest_tint * 4.0;
	ground = mix(ground, undergrowth, forest * 0.9);

	// Water sits inside its tiles (higher threshold), with a wet bank, a
	// depth gradient, drifting ripples and a thin shimmering foam line.
	float shore_warp = warp * 0.7 * (1.0 - formal);
	water = edge(f.g, 0.62, shore_warp, 0.02);
	float bank = edge(f.g, 0.44, shore_warp, 0.08) * (1.0 - water) * (1.0 - formal);
	ground = mix(ground, ground * vec3(0.55, 0.5, 0.42), bank * 0.6);
	float t = time * time_scale * detail;
	vec2 drift = vec2(t * 0.045, t * 0.02);
	vec3 surface = mix(texture(water_tex, tile_pos / 3.0 + drift).rgb,
		texture(water_tex, tile_pos / 2.3 - drift * 1.3 + 0.5).rgb, 0.5);
	// Brighten toward the sunlit teal of the reference, deeper toward the
	// middle, with a broad sky reflection drifting across the surface.
	float depth = smoothstep(0.62, 0.98, f.g);
	surface = surface * 1.45 + vec3(0.02, 0.08, 0.10);
	surface *= mix(vec3(1.08, 1.10, 1.04), vec3(0.72, 0.88, 1.0), depth);
	surface += vec3(0.30, 0.38, 0.42) * smoothstep(0.55, 0.85, texture(noise_tex, tile_pos / 9.0 + vec2(t * 0.01, 0.0)).r) * 0.35;
	float glint = smoothstep(0.78, 0.92, texture(noise_tex, tile_pos / 1.7 + vec2(t * 0.06, -t * 0.03)).b);
	surface += vec3(0.85, 0.92, 1.0) * glint * 0.25 * detail * (1.0 - depth * 0.5);
	float foam = (1.0 - smoothstep(0.0, 0.05, abs(f.g + shore_warp - 0.64))) * (0.55 + 0.45 * sin(t * 1.7 + n_fine.r * 12.0));
	surface = mix(surface, vec3(0.86, 0.93, 0.95), foam * 0.35);
	// A city canal lies below the street: under a north bank the quay wall
	// shows, in courses of squared stone, and throws its shade on the water.
	float street = texture(fields, (tile_pos - vec2(0.0, 0.78)) / map_tiles).g;
	float shade = texture(fields, (tile_pos - vec2(0.0, 1.35)) / map_tiles).g;
	float quay = formal * step(street, 0.52);
	surface *= mix(1.0, 0.62, formal * (1.0 - smoothstep(0.45, 0.62, shade)));
	float course = tile_pos.y * 3.2;
	float joints = step(0.86, fract(course)) + step(0.93, fract(tile_pos.x * 0.85 + 0.5 * mod(floor(course), 2.0)));
	vec3 wall = vec3(0.42, 0.38, 0.34) * mix(0.82, 1.12, texture(noise_tex, vec2(floor(tile_pos.x * 0.85 + 0.5 * mod(floor(course), 2.0)) * 0.217, floor(course) * 0.131)).r);
	wall *= 1.0 - 0.38 * min(joints, 1.0);
	wall = mix(wall, wall * vec3(0.55, 0.70, 0.60), smoothstep(0.30, 0.52, street));
	surface = mix(surface, wall, quay);
	ground = mix(ground, surface, water);
	return ground;
}
