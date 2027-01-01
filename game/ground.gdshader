// SPDX-License-Identifier: GPL-2.0-only
// The field, for a small board (world.gd: _small_field): its light as flat.gdshader has it, nearly: what the haze does to it is worked out at the
// corners for a grass of the usual colour. The shadows were drawn once, from above
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

#include "res://flat.gdshaderinc"

uniform sampler2D cells : filter_nearest, repeat_disable; // two triangles for each: the colour in the shade, and how the sun meets it
uniform sampler2D shadows : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float across; // metres that they cover, around the middle
uniform float half_field;
uniform float cell;      // metres
uniform float usual;     // such a grass's green in the shade
uniform vec3 haze_seen;  // on the screen
uniform vec3 sun_adds;   // to what is seen in the shade, as a part of it
varying vec2 at;
varying vec2 in_cells;
varying vec2 clear; // how much is left of the shade's colour, and of the sun's

void vertex() {
	float left = exp(-length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz) * thick);
	float most = on_screen(haze).g;
	clear = vec2((most - on_screen(vec3(mix(haze.g, usual, left))).g) / (most - on_screen(vec3(usual)).g), pow(left, 1.0 / 2.4));
	at = VERTEX.xz / across + 0.5;
	in_cells = (VERTEX.xz + half_field) / cell;
}

void fragment() {
	vec2 in_one = fract(in_cells);
	vec2 which = floor(in_cells);
	vec4 c = textureLod(cells, (vec2(2.0 * which.x + step(1.0, in_one.x + in_one.y), which.y) + 0.5) * cell / (2.0 * half_field) * vec2(0.5, 1.0), 0.0);
	ALBEDO = mix(haze_seen, c.rgb, clear.x) + c.rgb * sun_adds * (c.a * clear.y * (1.0 - texture(shadows, at).r));
}
