// SPDX-License-Identifier: GPL-2.0-only
// The sky of a small board: a dome around the camera with its colours at its corners, behind all else
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

void vertex() {
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION.z = -0.99999 * POSITION.w;
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
