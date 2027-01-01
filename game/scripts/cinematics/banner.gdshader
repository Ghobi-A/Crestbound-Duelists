shader_type canvas_item;
// Cloth hanging from a cross-bar (tools/build_cinematic.py banners): it moves
// more the further it is from the bar, and its folds catch the light. The
// pole behind it stands still.

uniform float clock = 0.0;
uniform float bar = 0.045;    // where the cloth is fastened, down the picture
uniform float hem = 0.5;      // where it ends
uniform float sway = 0.09;    // at the hem, as a share of the picture's width
uniform vec3 ink : source_color = vec3(0.06, 0.04, 0.07);

varying vec4 worn;   // the node's own tint and fade; COLOR alone has the texture in it

void vertex() {
	worn = COLOR;
}

void fragment() {
	float hang = clamp((UV.y - bar) / (hem - bar), 0.0, 1.0);
	float fold = clock * 2.6 - hang * 5.0;
	vec4 cloth = texture(TEXTURE, UV);
	if (UV.y > bar && UV.y < hem) {
		cloth = texture(TEXTURE, UV - vec2(sway * hang * (sin(fold) + 0.35 * sin(fold * 2.3 + 1.0)), 0.0));
		cloth.rgb *= 1.0 + 0.22 * hang * cos(fold + UV.x * 5.0);
		if (cloth.a < 0.5 && abs(UV.x - 0.5) < 0.03) {
			cloth = vec4(ink, 1.0);
		}
	}
	COLOR = cloth * worn;
}
