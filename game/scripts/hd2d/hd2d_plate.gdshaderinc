// A piece of a painted battle plate standing in the 3D stage (Hd2dArena).
// Each point shows what the resting camera saw there, so at rest the pieces
// line up into exactly the picture that was painted.
uniform sampler2D atlas : filter_linear, repeat_disable;
uniform vec2 atlas_size = vec2(1.0);
uniform vec4 box = vec4(0.0, 0.0, 320.0, 180.0);    // of this piece in the picture: left, top, right, bottom
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0);     // and in the atlas, in texels
uniform mat4 rest;                                  // world to the resting camera
uniform float focal = 313.9;
uniform vec3 tint = vec3(1.0);

varying vec3 stands;

vec4 painted() {
	vec3 seen = (rest * vec4(stands, 1.0)).xyz;
	vec2 at = vec2(160.0, 90.0) + vec2(seen.x, -seen.y) / -seen.z * focal;
	// Past the edge of the picture it carries on mirrored.
	at = abs(at);
	at = vec2(320.0, 180.0) - abs(vec2(320.0, 180.0) - at);
	vec2 inside = clamp((at - box.xy) / (box.zw - box.xy) * region.zw, vec2(0.5), region.zw - 0.5);
	return texture(atlas, (region.xy + inside) / atlas_size);
}
