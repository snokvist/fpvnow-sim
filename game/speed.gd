# SPDX-License-Identifier: GPL-2.0-only
# --speed: how fast this computer draws the game, as it is and with less to draw. Each picture is drawn and fetched before the next begins, 4 s of each
# kind, the figures on the standard output.
class_name Speed
extends RefCounted

const LONG := 4e6 # microseconds
var on := false
var _cam: Camera
var _kind := 0
var _began := 0
var _last := 0
var _times: Array[int] = []
var _fetch := 0

func begin(cam: Camera) -> void:
	on = true
	_cam = cam

# A picture is there, and took `fetch` microseconds to fetch. false: that was all
func drawn(fetch: int) -> bool:
	var now := Time.get_ticks_usec()
	if _began == 0: # (the first ones make the shaders)
		_began = now + 2000000
	if now < _began:
		_last = now
		return true
	_times.append(now - _last)
	_fetch += fetch
	_last = now
	if now - _began < LONG:
		return true
	_times.sort()
	var n := _times.size()
	print("%s: %.1f pictures a second; a picture takes %.1f ms, 99 of 100 under %.1f; fetching it %.1f ms" % [
		_cam.lighter(-1), n * 1e6 / (now - _began), _times[n / 2] / 1e3, _times[n * 99 / 100] / 1e3, _fetch / 1e3 / n])
	_kind += 1
	_times.clear()
	_fetch = 0
	_began = now + 500000
	return _cam.lighter(_kind) != ""
