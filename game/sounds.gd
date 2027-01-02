# SPDX-License-Identifier: GPL-2.0-only
# What is heard: each motor by its own speed, the air, knocks, and the gates. All made here, once, at the start; the engine then only
# plays it faster or slower, so that a frame takes no longer for it. From the speakers directly, not by the video's sound carrier; fpvNOW gets
# it beside the video, for its recordings.
class_name Sounds
extends Node

const RATE := 44100
const TURNS := 100.0 # a second, of a propeller as it is in the wave
const FULL := 400.0  # ... of one at full speed (as camera.gd)
const START := 2.0   # s, until it is as loud as it is: the demo takes off in the first frame, and on a small board the next ones take most of a second

var _motors: Array[AudioStreamPlayer] = []
var _air := AudioStreamPlayer.new()
var _knock := AudioStreamPlayer.new()
var _gate := AudioStreamPlayer.new()
var _lap := AudioStreamPlayer.new()
var _tap := AudioEffectCapture.new()
var _r := RandomNumberGenerator.new()
var _crashed := false
var _up := 0.0 # 0 .. 1 over START

func _ready() -> void:
	_r.seed = 1
	var motor := _wave(_motor(), true)
	for i in 4:
		var p := AudioStreamPlayer.new()
		p.stream = motor
		_motors.append(p)
	_air.stream = _wave(_noise(RATE, 0.12, true), true)
	_knock.stream = _wave(_thud(), false)
	_gate.stream = _wave(_beep([1320.0]), false)
	_lap.stream = _wave(_beep([1320.0, 1760.0]), false)
	_gate.volume_db = -14.0
	_lap.volume_db = -14.0
	for p: AudioStreamPlayer in _motors + [_air, _knock, _gate, _lap]:
		add_child(p)
	for i in 4:
		_motors[i].volume_db = -80.0
		_motors[i].play(i * 0.017) # (not all at the same place in it)
	_air.volume_db = -80.0
	_air.play()
	_tap.buffer_length = 0.5 # (a new track stops the frames for a while)
	AudioServer.add_bus_effect(0, _tap)

func _exit_tree() -> void:
	for p: AudioStreamPlayer in get_children():
		p.stop()

# What the mixer made since the last call: as loud as it is made, whatever the loudspeakers are set to
func made() -> PackedVector2Array:
	return _tap.get_buffer(_tap.get_frames_available())

func volume(v: float) -> void: # 0 .. 1
	AudioServer.set_bus_mute(0, v <= 0.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v * v, 0.0001)))

# Every frame, of dt seconds
func fly(f: Flight, dt: float) -> void:
	_up = minf(1.0, _up + dt / START)
	var loud := _up * _up
	var mean := 0.0
	for i in 4:
		var m := f.motors[i]
		mean += m / 4.0
		_motors[i].pitch_scale = maxf(0.05, m * FULL / TURNS)
		_motors[i].volume_db = linear_to_db(maxf(0.0001, loud * 0.35 * pow(m, 1.2)))
	var v := (f.vel - f.wind).length()
	_air.pitch_scale = clampf(0.6 + v / 40.0, 0.6, 1.8)
	_air.volume_db = linear_to_db(maxf(0.0001, loud * minf(0.25 * mean * mean + v * v / 5000.0, 0.5)))
	var broke := f.crashed and not _crashed
	_crashed = f.crashed
	if broke or f.knock > 0.7:
		_knock.pitch_scale = 0.8 if broke else 1.5
		_knock.volume_db = linear_to_db(1.0 if broke else clampf(f.knock / 12.0, 0.05, 0.6))
		_knock.play()
	f.knock = 0.0

func gate(lap: bool) -> void:
	(_lap if lap else _gate).play()

# Eight turns of a propeller: three blades, no two alike, and the motor's whine
func _motor() -> PackedFloat32Array:
	const EACH := int(RATE / TURNS)
	var a := PackedFloat32Array()
	a.resize(8 * EACH)
	var tones := [] # [times a turn, loudness, phase]
	for h in range(1, 9):
		tones.append([3.0 * h, 0.5 / pow(h, 0.9), _r.randf() * TAU])
	tones.append_array([[1.0, 0.10, 0.0], [2.0, 0.08, 1.0], [42.0, 0.05, 0.0], [3.125, 0.12, 0.5], [6.25, 0.08, 2.0]])
	for i in a.size():
		var t := TAU * i / EACH
		for x: Array in tones:
			a[i] += x[1] * sin(t * x[0] + x[2])
	return a

func _noise(n: int, soft: float, round: bool) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		a[i] = _r.randf_range(-1.0, 1.0)
	var y := 0.0
	for k in 2 if round else 1: # (twice: its end then goes on into its beginning)
		var out := a.duplicate()
		for i in n:
			y += (a[i] - y) * soft
			out[i] = y
		if k == 1 or not round:
			return out
	return a

func _thud() -> PackedFloat32Array:
	var a := _noise(RATE / 3, 0.25, false)
	for i in a.size():
		var t := float(i) / RATE
		a[i] = 2.0 * a[i] * exp(-t * 16.0) + 0.7 * sin(TAU * 95.0 * t) * exp(-t * 22.0)
	return a

func _beep(tones: Array[float]) -> PackedFloat32Array:
	const EACH := RATE / 14
	var a := PackedFloat32Array()
	for hz in tones:
		for i in EACH:
			a.append(sin(TAU * hz * i / RATE) * minf(1.0, minf(i, EACH - i) / 200.0))
	return a

func _wave(a: PackedFloat32Array, again: bool) -> AudioStreamWAV:
	var most := 0.0
	for x in a:
		most = maxf(most, absf(x))
	var b := PackedByteArray()
	b.resize(2 * a.size())
	for i in a.size():
		b.encode_s16(2 * i, int(a[i] / most * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = b
	if again:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = a.size()
	return w
