shader_type canvas_item;
render_mode unshaded;

// One cut through the whole picture: the two halves slide apart along it.
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 centre = vec2(0.5, 0.5);
uniform vec2 along = vec2(0.96, -0.28);
uniform float slip = 0.0;       // of the screen's width
uniform float light = 0.0;
uniform float reach = 1.0;      // how much of the line is drawn
uniform vec3 tint : source_color = vec3(0.75, 0.97, 1.0);

void fragment() {
	vec2 shape = vec2(1.78, 1.0);
	vec2 dir = normalize(along);
	vec2 from = (SCREEN_UV - centre) * shape;
	float side = dot(from, vec2(-dir.y, dir.x));
	float down = dot(from, dir);
	vec2 shift = dir / shape * slip * sign(side);
	vec3 picture = texture(scene, SCREEN_UV - shift).rgb;
	float drawn = 1.0 - smoothstep(reach * 1.25 - 0.15, reach * 1.25, abs(down));
	float line = exp(-abs(side) * 420.0) * 1.6 + exp(-abs(side) * 55.0) * 0.55;
	COLOR = vec4(picture + mix(tint, vec3(1.0), exp(-abs(side) * 260.0)) * line * light * drawn, 1.0);
}
