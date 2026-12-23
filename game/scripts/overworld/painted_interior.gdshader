shader_type canvas_item;
// Painted interior room in one draw: warm plank floor with soft contact
// shadow along the walls, a stone-and-timber back wall face, dark timber
// wall caps around the room and a stone threshold at the door. Rooms are
// rectangles, so everything derives from the floor and door rects.

uniform sampler2D floor_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D wall_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform vec4 floor_rect = vec4(2.0, 3.0, 20.0, 12.0);   // x0, y0, x1, y1 in tiles (end exclusive)
uniform vec4 door_rect = vec4(10.0, 11.0, 12.0, 12.0);
uniform float wall_rows = 2.0;
uniform float doormat = 1.0;                            // homes have a mat, halls a stone step
uniform vec2 floor_span = vec2(8.0, 4.0);               // tiles covered by floor_tex
// Court rooms: the warm brick is desaturated toward cold stone (1.0 = as painted).
uniform float wall_warmth = 1.0;
// The room's light colour. A shader that writes COLOR replaces the node's
// modulate, so a tint has to come in here to reach the floor and walls.
uniform vec3 tint = vec3(1.0);
// The Hollow Court's floor: stained, sunken in places, standing water in the dips.
uniform float ruin = 0.0;

varying vec2 tile_pos;

void vertex() {
	tile_pos = VERTEX / 16.0;
}

bool inside(vec2 p, vec4 r) {
	return p.x >= r.x && p.x < r.z && p.y >= r.y && p.y < r.w;
}

void fragment() {
	vec2 p = tile_pos;
	vec3 broad = texture(noise_tex, p / 17.0).rgb;
	vec3 col = vec3(0.0);
	vec4 room = vec4(floor_rect.x - 1.0, floor_rect.y - wall_rows, floor_rect.z + 1.0, floor_rect.w + 1.0);
	if (inside(p, floor_rect)) {
		col = texture(floor_tex, p / floor_span).rgb * mix(0.88, 1.1, broad.g);
		if (ruin > 0.0) {
			float grey = dot(col, vec3(0.3, 0.55, 0.15));
			col = mix(col, vec3(grey) * vec3(0.98, 1.0, 1.04), 0.6 * ruin);
			// Old damp, in slow soft patches, and a film of water where it gathers.
			float damp = texture(noise_tex, p / 23.0 + 0.31).r * 0.7 + texture(noise_tex, p / 9.0 + vec2(0.13, 0.57)).g * 0.3;
			col *= 1.0 - 0.42 * smoothstep(0.46, 0.68, damp) * ruin;
			float film = smoothstep(0.62, 0.70, damp);
			float gleam = smoothstep(0.55, 0.75, texture(noise_tex, p / vec2(3.4, 1.2)).b);
			col += vec3(0.07, 0.10, 0.13) * film * (0.35 + gleam) * ruin;
		}
		// Contact shadow: deepest under the back wall, soft along the sides.
		float back = smoothstep(0.0, 1.3, p.y - floor_rect.y);
		float sides = smoothstep(0.0, 0.7, min(p.x - floor_rect.x, floor_rect.z - p.x));
		float front = smoothstep(0.0, 0.5, floor_rect.w - p.y);
		col *= mix(0.42, 1.0, back) * mix(0.62, 1.0, sides) * mix(0.75, 1.0, front);
		if (inside(p, door_rect)) {
			// A worn stone step: rounded, uneven at the rim, bevelled, and
			// darker toward the timber sill it meets.
			vec2 half_size = (door_rect.zw - door_rect.xy) * 0.5;
			vec2 q = abs(p - door_rect.xy - half_size) - half_size + 0.30;
			float rim = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.22;
			rim += (texture(noise_tex, p / 2.3).g - 0.5) * 0.14;
			vec3 stone = texture(stone_tex, p / 2.5).rgb * mix(0.92, 0.50, smoothstep(0.35, 1.0, (p.y - door_rect.y) / (door_rect.w - door_rect.y)));
			stone *= mix(1.0, 0.45, smoothstep(-0.14, 0.0, rim));
			// Or a rush mat: straight-sided, woven, with a bound border.
			vec2 m = abs(p - door_rect.xy - half_size - vec2(0.0, 0.06)) - vec2(half_size.x - 0.16, 0.30);
			float side = max(m.x, m.y);
			float weave = 0.80 + 0.20 * sin(p.x * 50.0) * sin(p.y * 50.0) + 0.10 * sin(p.y * 25.0);
			vec3 rush = mix(vec3(0.46, 0.35, 0.19) * weave, vec3(0.26, 0.15, 0.09), smoothstep(-0.12, -0.09, side));
			col *= 1.0 - 0.45 * doormat * smoothstep(0.10, 0.0, side);
			stone = mix(stone, rush, doormat);
			rim = mix(rim, side, doormat);
			col = mix(col, stone, smoothstep(0.03, -0.03, rim));
		}
		// Daylight from the open door falls a little way into the room.
		vec2 spill = (p - vec2((door_rect.x + door_rect.z) * 0.5, door_rect.w)) / vec2(1.9, 3.2);
		col *= 1.0 + 0.45 * wall_warmth * smoothstep(1.0, 0.0, length(spill));
	} else if (p.y >= room.y && p.y < floor_rect.y && p.x >= floor_rect.x && p.x < floor_rect.z) {
		// Back wall face: texture spans 8 tiles across and the full height,
		// darkening toward the ceiling, with a timber skirting at its foot.
		float v = (p.y - room.y) / wall_rows;
		col = texture(wall_tex, vec2(p.x / 8.0, v)).rgb;
		col *= mix(0.78, 1.12, smoothstep(0.0, 0.7, v));
		float grey = dot(col, vec3(0.3, 0.55, 0.15));
		col = mix(vec3(grey * 0.92, grey * 0.98, grey * 1.08), col, wall_warmth);
		float skirting = smoothstep(0.9, 0.93, v);
		col = mix(col, texture(floor_tex, p / floor_span).rgb * 0.45, skirting);
	} else if (inside(p, room)) {
		// Timber wall caps seen from above, with a lit inner edge.
		col = texture(floor_tex, p.yx / floor_span).rgb * 0.38;
		float edge = min(min(abs(p.x - floor_rect.x), abs(p.x - floor_rect.z)), abs(p.y - floor_rect.w));
		col += vec3(0.16, 0.11, 0.06) * wall_warmth * (1.0 - smoothstep(0.0, 0.15, edge));
	}
	COLOR = vec4(col * tint, 1.0);
}
