// SPDX-License-Identifier: GPL-2.0-only
// The light of world.gd, for the shaders of a small board: in linear light, and what they give out as a screen has it
uniform vec3 to_sun;
uniform vec3 sun;
uniform vec3 ambient;
uniform vec3 haze;
uniform float thick; // the haze, for each metre

vec3 linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec3 on_screen(vec3 c) {
	return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThan(c, vec3(0.0031308)));
}

// Without the sun, so far off; and what the sun adds (as Godot does it: on top of the finished picture)
vec3 in_shade(vec3 paint, vec3 glow, float metres) {
	return on_screen(mix(haze, paint * ambient + glow, exp(-metres * thick)));
}
vec3 of_sun(vec3 paint, vec3 normal, float metres) {
	return on_screen(paint * sun * max(dot(normal, to_sun), 0.0) * exp(-metres * thick));
}
