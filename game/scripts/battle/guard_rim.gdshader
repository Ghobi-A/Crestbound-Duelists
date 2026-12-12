shader_type canvas_item;
// Silhouette-following light for battle sprites: a rim that hugs the art's
// own alpha edge (Brace's guard, Awaken's surge, a telegraphed threat).
// Samples stay inside the current frame's region, so a neighbouring frame
// on the sheet can never bleed in, and nothing is drawn where the frame is
// empty: no rectangle can appear around the sprite.
uniform vec4 rim_color : source_color = vec4(0.62, 0.82, 1.0, 1.0);
uniform float rim_strength : hint_range(0.0, 1.5) = 0.0;
uniform float rim_texels = 6.0;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);   // frame rect, in texels
// The location's key light: edges facing it pick up its colour and edges
// turned away fall slightly into shade, so a fighter sits in the scene's
// light. key_dir points toward the light in texture space (mirrored for a
// flipped sprite); 0 strength leaves the art untouched.
uniform vec4 key_color : source_color = vec4(1.0, 0.9, 0.72, 1.0);
uniform float key_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 key_dir = vec2(-0.7071, -0.7071);
uniform float key_texels = 5.0;
uniform vec3 shade_color : source_color = vec3(0.55, 0.6, 0.85);

varying vec4 tint;   // modulate (fades, flashes) also applies to the rim

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 base = COLOR;
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec2 lo = (region.xy + vec2(0.5)) * px;
	vec2 hi = (region.xy + region.zw - vec2(0.5)) * px;
	if (key_strength > 0.001 && base.a > 0.01) {
		vec2 reach = key_dir * px * key_texels;
		float toward = texture(TEXTURE, clamp(UV + reach, lo, hi)).a;
		float toward_far = texture(TEXTURE, clamp(UV + reach * 2.0, lo, hi)).a;
		float away = texture(TEXTURE, clamp(UV - reach * 1.5, lo, hi)).a;
		float lit = clamp(1.0 - min(toward, toward_far + 0.35), 0.0, 1.0);
		float shaded = clamp(1.0 - away, 0.0, 1.0);
		// Screen-blend the key colour onto lit edges; tint the far side.
		vec3 screened = 1.0 - (1.0 - base.rgb) * (1.0 - key_color.rgb * 0.55);
		base.rgb = mix(base.rgb, screened, lit * key_strength);
		base.rgb = mix(base.rgb, base.rgb * shade_color, shaded * key_strength * 0.3);
	}
	COLOR = base;
	if (rim_strength > 0.001) {
		vec2 step_uv = px * rim_texels;
		float outer = 0.0;
		float inner = 1.0;
		for (int i = 0; i < 8; i++) {
			float angle = float(i) * 0.785398;
			vec2 dir = vec2(cos(angle), sin(angle));
			float a = smoothstep(0.25, 0.75, texture(TEXTURE, clamp(UV + dir * step_uv, lo, hi)).a);
			outer = max(outer, a);
			inner = min(inner, a);
		}
		float self_a = smoothstep(0.25, 0.75, texture(TEXTURE, UV).a);
		float halo = outer * (1.0 - self_a) * rim_strength * rim_color.a * tint.a;
		float edge = self_a * (1.0 - inner) * clamp(rim_strength, 0.0, 1.0) * 0.65;
		vec3 lit = mix(base.rgb, rim_color.rgb, edge);
		float alpha = max(base.a, halo);
		vec3 rgb = mix(rim_color.rgb, lit, base.a / max(alpha, 0.0001));
		COLOR = vec4(rgb, alpha);
	}
}
