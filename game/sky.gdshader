// SPDX-License-Identifier: GPL-2.0-only
// The sky of a small board: a box around the camera, behind all else, with a colour for each height
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D colours : filter_linear, repeat_disable; // from straight down to straight up
varying vec3 way;

void vertex() {
	way = VERTEX;
	POSITION = PROJECTION_MATRIX * vec4(mat3(VIEW_MATRIX) * VERTEX, 1.0);
	POSITION.z = -0.99999 * POSITION.w;
}

void fragment() {
	ALBEDO = texture(colours, vec2(normalize(way).y * 0.5 + 0.5, 0.5)).rgb;
}
