# SPDX-License-Identifier: GPL-2.0-only
# Flies the racing line with the sticks only, as anyone would have to: for the demo until your radio is heard, and to show in the
# tests that a track can be flown.
class_name Pilot
extends RefCounted

const FAST := 15.0 # m/s, at most
const FIRST := 7.0 # ... to the first gate: up from the ground, faster, it comes too high for one that stands higher
var _first := true # not there yet
var _at := 0      # on the line
var _speeds := PackedFloat32Array()

func _init(t: Track) -> void:
	var n := t.line.size()
	_at = n - 6 # (short of gate 0)
	_speeds.resize(n)
	for i in n: # (as the turn allows)
		var a := t.line[(i + n - 3) % n]
		var b := t.line[i]
		var c := t.line[(i + 3) % n]
		var turn := absf(Vector2(b.x - a.x, b.z - a.z).angle_to(Vector2(c.x - b.x, c.z - b.z)))
		_speeds[i] = minf(FAST, sqrt(11.0 * (a.distance_to(b) + b.distance_to(c)) / 2 / maxf(turn, 0.01)))
	for k in 2: # (and braking in time for it)
		for i in range(n - 1, -1, -1):
			var after := _speeds[(i + 1) % n]
			_speeds[i] = minf(_speeds[i], sqrt(after * after + 2 * 5.0 * t.line[i].distance_to(t.line[(i + 1) % n])))

static func _stick(rate: float, r: Vector3) -> float: # (the other way round of Flight.rate_of)
	var low := 0.0
	var high := 1.0
	for i in 12:
		var mid := (low + high) / 2
		if Flight.rate_of(mid, r) < absf(rate):
			low = mid
		else:
			high = mid
	return low * signf(rate)

# roll, pitch, throttle, yaw
func sticks(f: Flight, t: Track) -> Vector4:
	var n := t.line.size()
	for k in 12: # (on to the nearest)
		if f.pos.distance_squared_to(t.line[(_at + 1) % n]) > f.pos.distance_squared_to(t.line[_at]):
			break
		_at = (_at + 1) % n
	var ahead := maxf(2.5, f.vel.length() * 0.32)
	var i := _at
	var far := 0.0
	while far < ahead:
		far += t.line[i].distance_to(t.line[(i + 1) % n])
		i = (i + 1) % n
	var way := (t.line[i] - f.pos).normalized()
	_first = _first and (f.pos - t.gates[0].pos).dot(t.gates[0].dir) < 0.0
	var want := (way * (minf(_speeds[_at], FIRST) if _first else _speeds[_at]) - f.vel) * 3.0
	want.y += (t.line[(_at + 1) % n].y - f.pos.y) * 2.0
	want = want.limit_length(18.0) + Vector3(0, Flight.G, 0)
	if want.y < 2.0:
		want.y = 2.0
	var air := f.vel - f.wind # (as one who leans into the wind)
	var drag := air * (Flight.DRAG.x * air.length() + f.rotor_drag()) / f.mass
	var up := (want + drag).normalized()
	var off := f.att.inverse() * f.att.y.cross(up) # (the turn that brings its up there, body)
	var look := f.att.inverse() * way
	var yaw := atan2(-look.x, -look.z)
	var speed := Flight.speed_for(maxf(0.0, (want + drag).dot(f.att.y)) * f.mass / (4 * Flight.THRUST), maxf(0.0, f.att.y.dot(air) / Flight.PITCH_SPEED))
	return Vector4(_stick(-off.z * 9.0, f.rates), _stick(-off.x * 9.0, f.rates), clampf((speed - Flight.IDLE) / (1 - Flight.IDLE), 0, 1) * 2 - 1, _stick(-yaw * 4.0, f.yaw_rates))
