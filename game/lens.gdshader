// SPDX-License-Identifier: GPL-2.0-only
// What an FPV camera's lens makes of the world: the straight picture bent (from none, as a pinhole, to a full fisheye), softer and
// darker to its edges; with the quad's two front propellers, their motors and the arms that carry them, bent as well.
// Each half has blades of its own, seen from behind and a little above; what they sweep while the shutter is open is their blur.
shader_type canvas_item;

#include "res://lens.gdshaderinc"

uniform sampler2D still : filter_nearest; // the motors and arms: drawn once (lens_still.gdshader), as dark to the edges as they are to be
uniform float far = 1.45; // the most that it looks off the middle, radians (camera.gd)

vec3 world(sampler2D from, vec2 way, float r) {
	float to = tan(min(angle_at(r), far));
	return texture(from, 0.5 + 0.5 * way * to / room).rgb;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, shape);
	float r = max(length(p), 1e-4);
	vec2 way = p / r;
	float soft = 0.0035 * r * r;
	vec3 c = 0.4 * world(TEXTURE, way, r) + 0.3 * world(TEXTURE, way, r - soft) + 0.3 * world(TEXTURE, way, r + soft);

	float dark = darker(p);
	vec4 over = texture(still, UV);
	c = c * dark * (1.0 - over.a) + over.rgb;
	over = blades(p);
	COLOR = vec4(c * (1.0 - over.a) + over.rgb * dark, 1.0);
}
