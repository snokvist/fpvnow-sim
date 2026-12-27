// SPDX-License-Identifier: GPL-2.0-only
// What an FPV camera's lens makes of the world: the straight picture bent (from none, as a pinhole, to a full fisheye), softer and
// darker to its edges; with the quad's two front propellers, their motors and the arms that carry them, bent as well.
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
const float LEAN = 0.17; // the camera's, over the propellers, radians

float angle_at(float r) { // off the middle, as camera.gd has it
	return atan(r * tan(straight * edge)) / straight;
}

float covered(float x, float h) {
	float each = 1.0 / BLADES, n = floor(x / each), r = x - n * each;
	return n * 2.0 * h + min(r, h) + max(0.0, r - (each - h));
}

// What carries a propeller, how far off it is: from the propeller's middle, in its radii: outwards, ahead, up
const float ARM = -0.29; // the arm's top: a motor's height below
float bar(float r, float w, float low, float high) { // upright, round or not: r off its side
	vec2 o = vec2(r, abs(w - (low + high) / 2.0) - (high - low) / 2.0);
	return length(max(o, 0.0)) + min(max(o.x, o.y), 0.0);
}
float motor(vec3 q) {
	float r = length(q.xy);
	float bell = bar(r - 0.205, q.z, -0.235, -0.075) - 0.015, base = bar(r - 0.17, q.z, ARM, -0.235);
	return min(min(bell, base), bar(r - 0.05, q.z, -0.075, 0.0)); // (and its shaft)
}
float arm(vec3 q) { // from under the motor in and back, and the body's front, which only the widest lens has in the picture
	vec2 to = vec2(-prop.x, -prop.z * cos(LEAN) - prop.y * sin(LEAN) + 0.8);
	float l = clamp(dot(q.xy, to) / dot(to, to), 0.0, 1.0);
	float broad = mix(0.235, 0.115, smoothstep(0.08, 0.40, l * length(to)));
	vec2 o = vec2(abs(q.x - to.x) - 0.32, abs(q.y - to.y + 1.0) - 1.12);
	float body = length(max(o, 0.0)) + min(max(o.x, o.y), 0.0);
	return bar(min(length(q.xy - l * to) - broad, body), q.z, ARM - 0.08, ARM) - 0.008;
}
float frame(vec3 q) {
	return min(motor(q), arm(q));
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
	if (p.y > 0.0) {
		vec3 from = -vec3(prop.x, dot(prop, ahead), dot(prop, up)), go = vec3(ray.x, dot(ray, ahead), down);
		// (all of it lies between two levels: only what of the way is between them needs to be gone)
		float t = 5.0, till = 5.0, best = 1.0;
		if (go.z < -1e-3) {
			t = max(0.1, (from.z - 0.03) / -go.z);
			till = min(5.0, (from.z - ARM + 0.12) / -go.z);
		}
		float there = t;
		for (int k = 0; k < 40 && t < till; k++) {
			float off = frame(from + go * t);
			if (off / t < best) {
				best = off / t;
				there = t;
			}
			if (off < 0.001)
				break;
			t += off;
		}
		float seen = clamp(1.2 - best / 0.006, 0.0, 1.0); // (a little soft: it is close to the lens)
		if (seen > 0.0) {
			vec3 q = from + go * there;
			vec2 e = vec2(0.004, -0.004);
			vec3 n = normalize(e.xyy * frame(q + e.xyy) + e.yyx * frame(q + e.yyx) + e.yxy * frame(q + e.yxy) + e.xxx * frame(q + e.xxx));
			float sun = max(dot(n, normalize(vec3(-0.35, 0.3, 0.9))), 0.0), rim = pow(max(1.0 - abs(dot(n, go)), 0.0), 3.0);
			bool of_motor = motor(q) < arm(q);
			vec3 made = of_motor ? vec3(0.23, 0.23, 0.26) : vec3(0.15, 0.155, 0.17);
			if (of_motor && q.z < -0.20 && q.z > -0.235)
				made = vec3(0.85, 0.36, 0.09); // (a ring, as the blades' tips)
			c = mix(c, made * (0.45 + 0.9 * sun) + 0.10 * rim, seen);
		}
	}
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
