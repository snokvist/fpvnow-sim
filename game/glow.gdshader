// SPDX-License-Identifier: GPL-2.0-only
// A gate's light at night (world.gd: _glow): the tube itself, the halo that a camera sees around it, and what falls on the grass below. It is added to
// what was drawn. No lamp of the engine's: each of those costs at every pixel of the field.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 colour;
uniform vec2 middle; // of its frame's bars, off the gate's
varying vec3 at;

void vertex() {
	at = VERTEX; // (the gate's own: to its side, up, through)
	if (COLOR.a > 0.5) // (the halo's sheet: on the side that is seen)
		at.z *= -sign(dot(MODELVIEW_MATRIX[2].xyz, MODELVIEW_MATRIX[3].xyz));
	POSITION = PROJECTION_MATRIX * vec4((MODELVIEW_MATRIX * vec4(at, 1.0)).xyz * 0.995, 1.0); // (a little nearer: it lies on what it lights)
}

void fragment() {
	vec2 q = abs(at.xy) - middle;
	float bar = abs(length(max(q, 0.0)) + min(max(q.x, q.y), 0.0)); // from the nearest bar, in the gate's plane
	if (COLOR.a > 0.5) { // (the halo; else the grass, with its colour)
		float soft = max(1.0 - bar / 1.6, 0.0);
		ALBEDO = colour * (bar < 0.175 ? 0.55 : 1.1) * soft * soft * soft + vec3(0.8) * smoothstep(0.13, 0.05, bar);
	} else {
		float near = max(1.0 - length(vec2(bar, at.z)) / 9.0, 0.0);
		ALBEDO = COLOR.rgb * colour * 2.2 * near * near;
	}
}
