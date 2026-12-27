// SPDX-License-Identifier: GPL-2.0-only
// What an FPV camera's lens makes of the world: the straight picture bent (from none, as a pinhole, to a full fisheye), softer and
// darker to its edges; with the quad's two front propellers, bent as well.
// Each half has blades of its own, seen from behind and a little above; what they sweep while the shutter is open is their blur.
shader_type canvas_item;

uniform float shape = 0.75;      // the picture's height to its width
uniform float edge = 1.0472;     // half the angle it sees across, radians
uniform float straight = 0.3;    // 1: a pinhole's, towards 0: a fisheye's
uniform vec2 room = vec2(2.0);   // how far the world's picture goes, to each side: the tangent
uniform vec3 prop;               // the right propeller's middle, in its radii: right, down, ahead
uniform vec2 turned;             // each one, in turns
uniform float swept = 0.0;       // turns while the shutter is open

const float BLADES = 3.0;
const float LEAN = 0.244; // the camera's, over the propellers, radians

float angle_at(float r) { // off the middle, as camera.gd has it
	return atan(r * tan(straight * edge)) / straight;
}

float covered(float x, float h) {
	float each = 1.0 / BLADES, n = floor(x / each), r = x - n * each;
	return n * 2.0 * h + min(r, h) + max(0.0, r - (each - h));
}

vec3 world(sampler2D from, vec2 way, float r) {
	float to = tan(min(angle_at(r), 1.45));
	return texture(from, 0.5 + 0.5 * way * to / room).rgb;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, shape);
	float r = max(length(p), 1e-4);
	vec2 way = p / r;
	float soft = 0.0035 * r * r;
	vec3 c = 0.4 * world(TEXTURE, way, r) + 0.3 * world(TEXTURE, way, r - soft) + 0.3 * world(TEXTURE, way, r + soft);

	float side = p.x < 0.0 ? -1.0 : 1.0, angle = angle_at(r);
	vec3 ray = vec3(way.x * side * sin(angle), way.y * sin(angle), cos(angle));
	vec3 up = vec3(0.0, -cos(LEAN), sin(LEAN)), ahead = vec3(0.0, sin(LEAN), cos(LEAN));
	float down = dot(ray, up);
	if (down < -1e-3) {
		vec3 at = ray * (dot(prop, up) / down) - prop;
		float u = at.x, v = dot(at, ahead), d = length(vec2(u, v)), blur = max(fwidth(d), 0.004);
		if (d < 1.1) {
			float chord = d < 0.45 ? 0.10 + 0.10 * d / 0.45 : 0.20 - 0.10 * (d - 0.45) / 0.55;
			float h = min(0.45 / BLADES, chord / (6.2831853 * max(d, 0.05)));
			float a = 1.0 + atan(v, u) * side / 6.2831853 - 0.02 * d - (side < 0.0 ? turned.x : turned.y);
			float s = max(swept, 0.002 / max(d, 0.1));
			float blade = (covered(a + s / 2.0, h) - covered(a - s / 2.0, h)) / s * clamp((1.0 - d) / blur + 0.5, 0.0, 1.0) * 0.92;
			c = mix(c, mix(vec3(0.20, 0.19, 0.22), vec3(1.0, 0.42, 0.10), clamp((d - 0.86) / blur + 0.5, 0.0, 1.0)), blade);
			c = mix(c, vec3(0.30 + 0.45 * clamp(1.0 - d / 0.10, 0.0, 1.0)), clamp((0.17 - d) / blur + 0.5, 0.0, 1.0));
		}
	}
	COLOR = vec4(c * (1.0 - 0.28 * pow(r / length(vec2(1.0, shape)), 3.0)), 1.0);
}
