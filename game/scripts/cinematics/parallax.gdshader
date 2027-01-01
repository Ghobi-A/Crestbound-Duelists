shader_type canvas_item;
// Gives a painting depth: what is near (white in `depth`) slides further than
// what is far as the camera moves. `shift` is the slide of the very nearest
// thing, `dolly` how much more it grows than the sky as the camera pushes in;
// `middle` is the depth that stays put. Used by CinematicPlayer.

uniform sampler2D depth : filter_linear, repeat_disable;
uniform vec2 shift = vec2(0.0);
uniform vec2 focus = vec2(0.5);
uniform float dolly = 0.0;
uniform float middle = 0.35;

varying vec4 worn;   // the node's own tint and fade; COLOR alone has the texture in it

void vertex() {
	worn = COLOR;
}

void fragment() {
	// Nothing slides at the picture's very edge, so no edge is ever dragged in.
	vec2 rim = smoothstep(vec2(0.0), vec2(0.07), min(UV, 1.0 - UV));
	vec2 slide = (shift + (UV - focus) * dolly) * rim;
	vec2 at = UV;
	for (int i = 0; i < 4; i++) {
		at = UV - slide * (texture(depth, at).r - middle);
	}
	COLOR = texture(TEXTURE, at) * worn;
}
