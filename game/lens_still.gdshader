// SPDX-License-Identifier: GPL-2.0-only
// The motors and arms alone, drawn once for a small board: camera.gd
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://lens.gdshaderinc"

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, shape);
	COLOR = carried(p) * vec4(vec3(darker(p)), 1.0);
}
