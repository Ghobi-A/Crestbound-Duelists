shader_type canvas_item;
render_mode blend_add, unshaded;
// The key light's pool on the fighting floor: a soft additive wash along
// the combat lane, brightest on the lit (upper-left) side. Added under the
// combatants so faces keep their own values.
uniform vec3 key_color : source_color = vec3(1.0, 0.88, 0.66);
uniform vec2 pool_centre = vec2(0.42, 0.68);
uniform vec2 pool_size = vec2(0.46, 0.17);
uniform float strength : hint_range(0.0, 0.5) = 0.08;
uniform float flash = 0.0;                 // reactive light from big hits
uniform vec3 flash_color : source_color = vec3(1.0, 0.85, 0.5);
uniform vec2 flash_uv = vec2(0.5, 0.65);

void fragment() {
	vec2 q = (UV - pool_centre) / pool_size;
	float pool = exp(-dot(q, q) * 1.6) * mix(1.15, 0.75, UV.x);
	vec2 f = (UV - flash_uv) * vec2(16.0 / 9.0, 2.6);
	float burst = exp(-dot(f, f) * 9.0) * flash;
	COLOR = vec4(key_color * pool * strength + flash_color * burst, 1.0);
}
