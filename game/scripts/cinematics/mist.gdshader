shader_type canvas_item;
// Smoke or low cloud: two layers of one tiling patch drifting past each
// other, feathered at the edges of its box. Used by CinematicPlayer "mist".

uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 repeats = vec2(1.0);
uniform vec2 drift = vec2(0.02, 0.0);
uniform float clock = 0.0;
uniform float feather = 0.3;

varying vec4 worn;   // the node's own tint and fade; COLOR alone has the texture in it

void vertex() {
	worn = COLOR;
}

void fragment() {
	vec2 a = UV * repeats + drift * clock;
	vec2 b = UV * repeats * 1.7 - drift * clock * 0.6 + vec2(0.37, 0.61);
	float cloud = texture(TEXTURE, fract(a)).r * 0.65 + texture(TEXTURE, fract(b)).r * 0.5;
	vec2 rim = smoothstep(vec2(0.0), vec2(feather), min(UV, 1.0 - UV));
	COLOR = vec4(tint.rgb, clamp(cloud, 0.0, 1.0) * rim.x * rim.y * tint.a) * worn;
}
