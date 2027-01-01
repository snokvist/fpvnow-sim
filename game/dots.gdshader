// SPDX-License-Identifier: GPL-2.0-only
// The fly line's dots (world.gd): about as large in the picture wherever they are, so that the far ones are still seen and the near ones are not in the
// way; gone just before the camera is there.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform vec3 paint = vec3(1.0); // as on the screen

void vertex() {
	float far = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
	VERTEX *= clamp(far * 0.011, 0.0, 0.4) * smoothstep(2.0, 5.0, far); // (the mesh: 1 m from its middle to its corners)
}

void fragment() {
	ALBEDO = paint;
}
