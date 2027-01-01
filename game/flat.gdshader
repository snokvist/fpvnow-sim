// SPDX-License-Identifier: GPL-2.0-only
// For a small board: the light and the haze worked out at the corners of a shape, not at each pixel (world.gd). Nothing throws a shadow on it.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "res://flat.gdshaderinc"

uniform vec3 paint = vec3(1.0);
uniform vec3 glow = vec3(0.0);
uniform bool by_corner = false; // its corners have both
varying vec3 colour;

void vertex() {
	float far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec3 p = by_corner ? linear(COLOR.rgb) : paint;
	colour = in_shade(p, by_corner ? p * COLOR.a : glow, far) + of_sun(p, normalize(mat3(MODEL_MATRIX) * NORMAL), far);
}

void fragment() {
	ALBEDO = colour;
}
