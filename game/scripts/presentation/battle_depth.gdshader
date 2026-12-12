shader_type canvas_item;
// Background depth for battle staging, drawn over the backdrop and props
// but under the floor light and every combatant, so fighters are never
// blurred. Above the location's horizon the painted plate gets:
//   - a restrained depth-of-field blur (screen mip levels, four taps),
//   - distance haze toward the place's air colour.
// No parallax here: shifting part of a single painted plate bends its
// straight architecture (tried, rejected in captures). Parallax lives on
// layers that really are separate (BattleDepth foreground and motes).
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float pad = 12.0;                 // rect overscan, logical px
uniform vec2 canvas = vec2(320.0, 180.0);
uniform float far_y = 40.0;               // fully "far" above this (logical y)
uniform float near_y = 78.0;              // untouched below this
// Blur as a screen mip level. Godot blurs each mip of the screen copy, so
// small values already soften; above ~1.5 detail is lost.
uniform float blur_lod = 0.8;
uniform vec3 haze : source_color = vec3(0.78, 0.84, 0.92);
uniform float haze_strength : hint_range(0.0, 0.5) = 0.15;

void fragment() {
	float y = UV.y * (canvas.y + pad * 2.0) - pad;
	float far = 1.0 - smoothstep(far_y, near_y, y);
	vec2 uv = SCREEN_UV;
	if (far > 0.001) {
		float lod = blur_lod * far;
		vec2 texel = exp2(lod) * SCREEN_PIXEL_SIZE;
		vec3 col = (textureLod(screen, uv + texel * vec2(0.5, 0.5), lod).rgb
			+ textureLod(screen, uv + texel * vec2(-0.5, 0.5), lod).rgb
			+ textureLod(screen, uv + texel * vec2(0.5, -0.5), lod).rgb
			+ textureLod(screen, uv + texel * vec2(-0.5, -0.5), lod).rgb) * 0.25;
		col = mix(col, haze, haze_strength * far);
		COLOR = vec4(col, 1.0);
	} else {
		COLOR = vec4(0.0);   // below the horizon the plate shows through
	}
}
