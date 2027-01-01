// SPDX-License-Identifier: GPL-2.0-only
// The field, for a small board: as flat.gdshader, and the shadows that were drawn once, from above
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "res://flat.gdshaderinc"

uniform sampler2D shadows : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float across; // metres that they cover, around the middle
varying vec3 dark;   // in the shadow
varying vec3 bright; // in the sun
varying vec2 at;

void vertex() {
	float far = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	vec3 paint = linear(COLOR.rgb);
	dark = in_shade(paint, vec3(0.0), far);
	bright = dark + of_sun(paint, NORMAL, far);
	at = VERTEX.xz / across + 0.5;
}

void fragment() {
	ALBEDO = mix(bright, dark, texture(shadows, at).r);
}
