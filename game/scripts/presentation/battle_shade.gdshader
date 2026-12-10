shader_type canvas_item;
render_mode blend_mul, unshaded;
// Battle floor shading, multiplied over the painted backdrop and props
// (never the combatants): the key light falls from the upper left, so the
// far right and the foreground corners sink into the location's shade.
uniform vec3 shade : source_color = vec3(0.72, 0.76, 0.92);
uniform vec2 key_uv = vec2(0.12, -0.15);   // where the key light enters
uniform float reach = 1.25;               // falloff distance, in screen widths
uniform float strength : hint_range(0.0, 1.0) = 0.5;

void fragment() {
	vec2 aspect = vec2(16.0 / 9.0, 1.0);
	float d = length((UV - key_uv) * aspect) / (reach * aspect.x);
	float light = 1.0 - smoothstep(0.25, 1.0, d);
	// The lower edge of the floor recedes under the HUD cards.
	light *= mix(0.82, 1.0, smoothstep(1.0, 0.72, UV.y));
	COLOR = vec4(mix(vec3(1.0), mix(shade, vec3(1.0), light), strength), 1.0);
}
