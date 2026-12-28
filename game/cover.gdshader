// SPDX-License-Identifier: GPL-2.0-only
// Over what the lens never looks at (camera.gd), as near as can be: what would be drawn there is not.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	ALBEDO = vec3(0.0);
}
