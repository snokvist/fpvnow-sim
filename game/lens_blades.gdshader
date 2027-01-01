// SPDX-License-Identifier: GPL-2.0-only
// The propellers alone, over the picture of a small board: camera.gd
shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://lens.gdshaderinc"

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, shape);
	COLOR = blades(p) * vec4(vec3(darker(p)), 1.0);
}
