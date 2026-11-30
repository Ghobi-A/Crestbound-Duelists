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

varying vec4 tint;   // modulate (fades, flashes) also applies to the rim

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 base = COLOR;
	if (rim_strength > 0.001) {
		vec2 px = TEXTURE_PIXEL_SIZE;
		vec2 lo = (region.xy + vec2(0.5)) * px;
		vec2 hi = (region.xy + region.zw - vec2(0.5)) * px;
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
