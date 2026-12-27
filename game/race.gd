# SPDX-License-Identifier: GPL-2.0-only
# The gates in their order, and the laps: from the start gate to the start gate.
class_name Race
extends RefCounted

var track: Track
var next := 0
var lap := 0          # the one flown now; 0: not begun
var time := 0.0       # in this lap
var last := 0.0       # 0: none yet
var best := 0.0
var missed := 0.0     # seconds for which it is said that the gate was flown past
var just := 0.0       # seconds since the last lap ended, for as long as it is shown

func _init(t: Track) -> void:
	track = t

func again() -> void: # (the best stays)
	next = 0
	lap = 0
	time = 0.0
	just = 0.0
	missed = 0.0

# From a to b in dt seconds; true: a gate
func step(a: Vector3, b: Vector3, dt: float) -> bool:
	if lap > 0:
		time += dt
	if just > 0.0:
		just = maxf(0.0, just - dt)
	missed = maxf(0.0, missed - dt)
	var at := track.gates[next].passed(a, b)
	if at < 0.0:
		if at == Track.BESIDE:
			missed = 1.5
		return false
	missed = 0.0
	if next == 0:
		var over := (1.0 - at) * dt
		if lap > 0:
			last = time - over
			just = 3.0
			if best == 0.0 or last < best:
				best = last
		lap += 1
		time = over
	next = (next + 1) % track.gates.size()
	return true

static func clock(s: float) -> String:
	return "%d:%05.2f" % [int(s) / 60, fmod(s, 60.0)]
