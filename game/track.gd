# SPDX-License-Identifier: GPL-2.0-only
# A field and a course through it, made of a seed: the same seed is the same track, on every computer (so no RandomNumberGenerator
# and no noise of Godot's in here: those may change with its version). Only numbers: world.gd builds what is seen.
class_name Track
extends RefCounted

const CELL := 4.0
const SIDE := 161              # points along each side of the field
const HALF := CELL * (SIDE - 1) / 2.0
const OPEN := Vector2(3.0, 2.6) # a gate's opening
const FRAME := 0.35            # how wide its frame is
const PER_LEG := 24            # points of the racing line from one gate to the next
const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789" # (none that look alike)

const BESIDE := -2.0

enum Kind { GROUND, HIGH, TOWER } # TOWER: two openings, one over the other

class Gate:
	var pos: Vector3   # the middle of the opening to fly through
	var dir: Vector3   # the way through, level
	var kind: Kind
	var base: float    # the ground there
	var top: bool      # a tower's upper one

	# Between a and b: how far along (0 .. 1) it went through the opening the right way; -1: it did not;
	# BESIDE: near it, but not through
	func passed(a: Vector3, b: Vector3) -> float:
		var da := (a - pos).dot(dir)
		var db := (b - pos).dot(dir)
		if da >= 0.0 or db < 0.0:
			return -1.0
		var t := da / (da - db)
		var p := a.lerp(b, t) - pos
		var aside := absf(p.dot(dir.cross(Vector3.UP)))
		return t if aside < OPEN.x / 2 and absf(p.y) < OPEN.y / 2 else BESIDE if aside < 8.0 else -1.0

var code: String
var gates: Array[Gate] = []
var line := PackedVector3Array()  # the racing line, closed
var trees := PackedVector3Array() # their feet; how high each is in tree_heights
var tree_heights := PackedFloat32Array()
var flags := PackedVector3Array()
var start: Vector3                # on the ground, facing gate 0
var start_dir: Vector3
var antenna: Vector3              # the receiver's
var wind_way: Vector3             # where the wind blows to, if there is any
var tries := 0
var _heights := PackedFloat32Array()
var _waves: Array[Vector4] = []
var _rng := 1

static func random_code() -> String:
	var s := ""
	for i in 4:
		s += LETTERS[randi() % LETTERS.length()]
	return s

static func clean(s: String) -> String:
	var out := ""
	for c in s.to_upper():
		if (c >= "A" and c <= "Z") or (c >= "0" and c <= "9"):
			out += c
	return out.left(12)

func _init(seed_code: String) -> void:
	code = clean(seed_code)
	_rng = 2166136261
	for c in code.to_utf8_buffer(): # (FNV-1a)
		_rng = ((_rng ^ c) * 16777619) & 0xffffffff
	if _rng == 0:
		_rng = 1
	for i in 6:
		_roll()
	_land()
	while tries < 500:
		tries += 1
		if _course() and _fits():
			break
	_finish()

func _roll() -> float: # 0 .. 1 (xorshift, 32 bits)
	_rng = (_rng ^ (_rng << 13)) & 0xffffffff
	_rng ^= _rng >> 17
	_rng = (_rng ^ (_rng << 5)) & 0xffffffff
	return float(_rng) / 4294967296.0

func _between(a: float, b: float) -> float:
	return a + (b - a) * _roll()

# Gentle hills inside, higher ones around, so that the field has an end
func _land() -> void:
	for i in 5:
		var long := _between(60, 160)
		var way := _between(0, TAU)
		_waves.append(Vector4(cos(way) * TAU / long, sin(way) * TAU / long, _between(0, TAU), long / 160.0 * _between(0.8, 1.9)))
	_heights.resize(SIDE * SIDE)
	for j in SIDE:
		for i in SIDE:
			var x := i * CELL - HALF
			var z := j * CELL - HALF
			var h := 0.0
			for w in _waves:
				h += w.w * sin(w.x * x + w.y * z + w.z)
			var out := maxf(0.0, sqrt(x * x + z * z) - 170.0) / 100.0
			_heights[j * SIDE + i] = h + 14.0 * out * out * (1.0 + 0.3 * sin(0.05 * x) * sin(0.06 * z))

func corners() -> PackedFloat32Array: # SIDE to a row
	return _heights

func corner(i: int, j: int) -> float:
	return _heights[clampi(j, 0, SIDE - 1) * SIDE + clampi(i, 0, SIDE - 1)]

# For a small board, which draws the ground with larger triangles: 2 cells wide where the course is, 8 on the hills around it. Here too, so that what is
# flown over is what is seen. The course's heights change by some centimetres, and its gates stand where they stood; the hills' by more, in the field's corners by some 18 m,
# and their trees with them
const COURSE := 40 # from which corner on (and as far from the other side)
const FINE := 2
const ROUGH := 8
func coarser() -> void:
	for inside: bool in [false, true]: # (the hills first: the course's triangles meet them where they are then)
		var n := FINE if inside else ROUGH
		var was := _heights.duplicate()
		for j in SIDE:
			for i in SIDE:
				if (mini(mini(i, j), SIDE - 1 - maxi(i, j)) > COURSE) != inside:
					continue
				var a := mini(i / n * n, SIDE - 1 - n)
				var b := mini(j / n * n, SIDE - 1 - n)
				var u := float(i - a) / n
				var v := float(j - b) / n
				var k := b * SIDE + a
				var p := was[k + n]
				var q := was[k + n * SIDE]
				_heights[j * SIDE + i] = was[k] * (1 - u - v) + p * u + q * v if u + v <= 1.0 else was[k + n * SIDE + n] * (u + v - 1) + q * (1 - u) + p * (1 - v)
	start.y = height(start.x, start.z) + 0.05 # (what stands on it, as _finish has it)
	antenna.y = height(antenna.x, antenna.z) + 2.0
	for i in flags.size():
		flags[i].y = height(flags[i].x, flags[i].z)
	for i in trees.size():
		trees[i].y = height(trees[i].x, trees[i].z)

# The ground as it is drawn: each cell two triangles
func height(x: float, z: float) -> float:
	var u := clampf((x + HALF) / CELL, 0.0, SIDE - 1.001)
	var v := clampf((z + HALF) / CELL, 0.0, SIDE - 1.001)
	var i := int(u)
	var j := int(v)
	u -= i
	v -= j
	var a := corner(i, j)
	var b := corner(i + 1, j)
	var c := corner(i, j + 1)
	if u + v <= 1.0:
		return a + (b - a) * u + (c - a) * v
	var d := corner(i + 1, j + 1)
	return d + (c - d) * (1.0 - u) + (b - d) * (1.0 - v)

func up(x: float, z: float) -> Vector3:
	return Vector3(height(x - 0.5, z) - height(x + 0.5, z), 1.0, height(x, z - 0.5) - height(x, z + 0.5)).normalized()

# Gates around the middle, near and far; each faces from the one before to the one after
func _course() -> bool:
	gates.clear()
	var n := 7 + int(_roll() * 5)
	var from := _between(0, TAU)
	var round := 1 if _roll() < 0.5 else -1 # (to the right or to the left)
	var flat: Array[Vector2] = []
	for i in n:
		var way := from + (i + _between(-0.28, 0.28)) * round * TAU / n
		flat.append(Vector2(cos(way), sin(way)) * _between(28, 92))
	for i in n:
		var before := flat[(i + n - 1) % n]
		var after := flat[(i + 1) % n]
		var leg := flat[i].distance_to(after)
		if leg < 24.0 or leg > 95.0 or absf((flat[i] - before).angle_to(after - flat[i])) > deg_to_rad(115):
			return false
		var g := Gate.new()
		var d := ((flat[i] - before).normalized() + (after - flat[i]).normalized()).normalized()
		g.dir = Vector3(d.x, 0, d.y)
		var dice := _roll()
		g.kind = Kind.GROUND if i == 0 or dice < 0.55 else Kind.HIGH if dice < 0.8 else Kind.TOWER
		g.top = _roll() < 0.6
		g.base = height(flat[i].x, flat[i].y)
		var rise := FRAME + OPEN.y / 2
		if g.kind == Kind.HIGH:
			rise += _between(2.5, 5.5)
		elif g.kind == Kind.TOWER and g.top:
			rise += OPEN.y + FRAME
		g.pos = Vector3(flat[i].x, g.base + rise, flat[i].y)
		gates.append(g)
	line.clear()
	for i in n:
		var a := gates[i]
		var b := gates[(i + 1) % n]
		var leg := a.pos.distance_to(b.pos)
		for k in PER_LEG:
			var t := float(k) / PER_LEG
			var p := a.pos * (1 + 2 * t) * (1 - t) * (1 - t) + a.dir * leg * t * (1 - t) * (1 - t) + b.pos * t * t * (3 - 2 * t) - b.dir * leg * t * t * (1 - t)
			p.y = maxf(p.y, height(p.x, p.z) + 1.4)
			line.append(p)
	return true

# Can it be flown: no turn too tight, no gate's frame in the way of another part of the line
func _fits() -> bool:
	var n := line.size()
	for i in n:
		var a := line[(i + n - 1) % n]
		var b := line[i]
		var c := line[(i + 1) % n]
		var turn := Vector2(b.x - a.x, b.z - a.z).angle_to(Vector2(c.x - b.x, c.z - b.z))
		if absf(turn) * 8.0 > a.distance_to(b): # (a radius of 8 m)
			return false
		for g in gates.size():
			var away: int = absi(i - g * PER_LEG)
			if mini(away, n - away) > PER_LEG / 3 and Vector2(b.x - gates[g].pos.x, b.z - gates[g].pos.z).length() < 6.0:
				return false
	return true

func _finish() -> void:
	var g := gates[0]
	start_dir = g.dir
	start = g.pos - g.dir * 14.0
	start.y = height(start.x, start.z) + 0.05
	var side := g.dir.cross(Vector3.UP)
	var least := INF
	var best := Vector3.ZERO
	for off: float in [9.0, -9.0, 14.0, -14.0, 20.0, -20.0, 28.0, -28.0]: # (beside the start, where nobody flies)
		antenna = start + side * off - g.dir * 3.0
		antenna.y = height(antenna.x, antenna.z) + 2.0
		var bad := 0.0
		for i in range(0, line.size(), 3): # (and from where most of the line is seen)
			var q := line[i]
			bad += hidden(q) + (1000.0 if Vector2(q.x - antenna.x, q.z - antenna.z).length() < 6.0 else 0.0)
		if bad < least:
			least = bad
			best = antenna
	antenna = best
	for i in gates.size(): # a flag inside each sharp turn between two gates
		var k := i * PER_LEG + PER_LEG / 2
		var a := line[k - 4]
		var b := line[k]
		var c := line[(k + 4) % line.size()]
		var in_turn := (a + c) / 2 - b
		in_turn.y = 0
		if in_turn.length() > 0.35:
			var f := b + in_turn.normalized() * 3.5
			f.y = height(f.x, f.z)
			flags.append(f)
	for i in 420:
		if trees.size() == 170:
			break
		var way := _between(0, TAU)
		var far := 230.0 * sqrt(_roll())
		var p := Vector3(cos(way) * far, 0, sin(way) * far)
		var high := _between(5, 12)
		if _clear(p, 8.0) and p.distance_to(Vector3(antenna.x, 0, antenna.z)) > 14.0:
			p.y = height(p.x, p.z)
			trees.append(p)
			tree_heights.append(high)
	wind_way = Vector3.RIGHT.rotated(Vector3.UP, _between(0, TAU))

func _clear(p: Vector3, room: float) -> bool:
	for q in line:
		if absf(q.x - p.x) < room and absf(q.z - p.z) < room:
			return false
	var s := start - p
	return absf(s.x) > 12.0 or absf(s.z) > 12.0

# 0 .. 1: how much of the radio's way to the quad is through a hill
func hidden(p: Vector3) -> float:
	var deep := 0.0
	for i in range(1, 24):
		var q := antenna.lerp(p, i / 24.0)
		deep = maxf(deep, height(q.x, q.z) - q.y)
	return clampf(deep / 3.0, 0.0, 1.0)
