shader_type canvas_item;
// Cloth on a line: each piece swings a pixel or two, its lower edge most.
// The sheet leaves clear space round every string, so nothing bleeds in.
uniform float top = 0.0;      // the string's rows within the sheet, in UV
uniform float tall = 1.0;
uniform float amount = 1.0;
uniform float phase = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	float down = clamp((UV.y - top) / tall, 0.0, 1.0);
	float gust = 0.65 + 0.35 * sin(TIME * 0.41 + phase);
	float swing = sin(TIME * 1.7 + UV.x / TEXTURE_PIXEL_SIZE.x * 0.085 + phase) * gust;
	COLOR = texture(TEXTURE, UV + vec2(swing * 5.0 * amount * down * TEXTURE_PIXEL_SIZE.x, 0.0)) * tint;
}
