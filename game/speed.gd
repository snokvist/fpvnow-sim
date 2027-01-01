# SPDX-License-Identifier: GPL-2.0-only
# --speed: how fast this computer draws the game, as it is and with less and less to draw (camera.gd: lighter). Here each picture is finished before the
# next begins, which in the game overlap; 1.5 s of each kind, the figures on the standard output, in milliseconds a picture.
class_name Speed
extends RefCounted

const LONG := 1500000 # microseconds
var on := false
var _cam: Camera
var _kind := 0
var _began := 0
var _last := 0
var _drawing := 0
var _ordered := 0
var _sum := PackedInt64Array([0, 0])
var _times: Array[int] = []
var _ran := 0
var _name := ""

func begin(cam: Camera) -> void:
	_cam = cam
	RenderingServer.frame_pre_draw.connect(_draws)
	RenderingServer.frame_post_draw.connect(_drew)
	print("ms a picture: all of it (the slowest); to order what is drawn, and from then until the graphics chip is done; the processor, all in all; things drawn")

func _draws() -> void:
	_drawing = Time.get_ticks_usec()

func _drew() -> void:
	_ordered = Time.get_ticks_usec()
	_drawing = _ordered - _drawing

static func _processor() -> int: # this thread's so far, ms
	var f := FileAccess.open("/proc/thread-self/stat", FileAccess.READ)
	var w := f.get_line().get_slice(")", 1).split(" ", false) if f else PackedStringArray()
	return 10 * (int(w[11]) + int(w[12])) if w.size() > 12 else 0

# A picture is finished. false: that was all
func drawn() -> bool:
	var now := Time.get_ticks_usec()
	if _began == 0: # (the first ones make the shaders)
		_began = now + 2000000
	if now < _began:
		_last = now
		_ran = _processor()
		return true
	_times.append(now - _last)
	_last = now
	_sum[0] += _drawing
	_sum[1] += now - _ordered
	if now - _began < LONG:
		return true
	_times.sort()
	var n := _times.size()
	print("%-46s %5.1f a second: %6.1f (%.1f); %5.1f, %5.1f; %5.1f; %d" % [_cam.lighter(-1) if _kind == 0 else _name, n * 1e6 / (now - _began), (now - _began) / 1e3 / n,
		_times[-1] / 1e3, _sum[0] / 1e3 / n, _sum[1] / 1e3 / n, float(_processor() - _ran) / n, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	_kind += 1
	_name = _cam.lighter(_kind)
	_times.clear()
	_sum.fill(0)
	_began = now + 500000
	if _name.is_empty(): # (not left to the engine's end)
		RenderingServer.frame_pre_draw.disconnect(_draws)
		RenderingServer.frame_post_draw.disconnect(_drew)
	return not _name.is_empty()
