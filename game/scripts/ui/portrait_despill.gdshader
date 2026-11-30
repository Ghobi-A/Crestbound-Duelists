shader_type canvas_item;

varying vec4 tint;
void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 pixel = texture(TEXTURE, UV);
	vec2 offset = TEXTURE_PIXEL_SIZE * 4.0;
	float neighbor = min(
		min(texture(TEXTURE, UV + vec2(offset.x, 0.0)).a, texture(TEXTURE, UV - vec2(offset.x, 0.0)).a),
		min(texture(TEXTURE, UV + vec2(0.0, offset.y)).a, texture(TEXTURE, UV - vec2(0.0, offset.y)).a)
	);
	float neutral = max(pixel.r, pixel.b);
	float green = pixel.g - neutral;
	float spill = smoothstep(0.01, 0.075, green);
	pixel.g = mix(pixel.g, neutral, spill * max(1.0 - smoothstep(0.1, 0.9, neighbor), smoothstep(0.04, 0.10, green)));
	COLOR = pixel * tint;
}
