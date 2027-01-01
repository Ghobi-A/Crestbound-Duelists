shader_type canvas_item;
// The location behind a staged story scene: the live screen kept in focus,
// as if the lamps had been turned down on everything but the cast. It cools
// and darkens, most at the edges and the floor where the panel sits. No blur:
// a few spread copies read as a double image, and the HD-2D view already has
// a lens of its own. `fade` eases it in.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float fade : hint_range(0.0, 1.0) = 1.0;
uniform float dim : hint_range(0.0, 1.0) = 0.42;
uniform vec4 tint : source_color = vec4(0.03, 0.045, 0.08, 1.0);

void fragment() {
	vec3 here = texture(screen_tex, SCREEN_UV).rgb;
	float luma = dot(here, vec3(0.299, 0.587, 0.114));
	// Softer contrast rather than softer edges, so the figures stay in front.
	vec3 low = mix(mix(here, vec3(luma), 0.38), tint.rgb, dim);
	float pool = 1.0 - smoothstep(0.18, 0.9, distance(SCREEN_UV * vec2(1.0, 0.86), vec2(0.5, 0.34)));
	low *= mix(0.45, 0.95, pool);
	COLOR = vec4(mix(here, low, fade), 1.0);
}
