shader_type canvas_item;
// Painted outdoor ground in one draw call: see painted_ground.gdshaderinc.
#include "res://scripts/overworld/painted_ground.gdshaderinc"

varying vec2 tile_pos;

void vertex() {
	tile_pos = VERTEX / 16.0;
}

void fragment() {
	float water;
	COLOR = vec4(painted_ground(tile_pos, TIME, water), 1.0);
}
