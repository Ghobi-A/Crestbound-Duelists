shader_type canvas_item;
// Distance haze alone (Medium preset): the same air colour and horizon as
// battle_depth.gdshader, blended as a plain overlay. No screen read, so no
// screen copy: the depth of field's mipmapped copy is High only.
uniform float pad = 12.0;
uniform vec2 canvas = vec2(320.0, 180.0);
uniform float far_y = 40.0;
uniform float near_y = 78.0;
uniform vec3 haze : source_color = vec3(0.78, 0.84, 0.92);
uniform float haze_strength : hint_range(0.0, 0.5) = 0.15;

void fragment() {
	float y = UV.y * (canvas.y + pad * 2.0) - pad;
	float far = 1.0 - smoothstep(far_y, near_y, y);
	COLOR = vec4(haze, haze_strength * far);
}
