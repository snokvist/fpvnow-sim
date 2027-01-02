# SPDX-License-Identifier: GPL-2.0-only
# What is kept from one start to the next.
class_name Settings
extends RefCounted

var file := "user://settings.cfg"
var v := {
	"track": "K7F2", "night": false, "wide": false, "ntsc": true, "fov": 125.0, "warp": 0.8, "tilt": 25.0,
	"centre": 70.0, "most": 670.0, "expo": 0.0, "yaw_centre": 70.0, "yaw_most": 500.0, "yaw_expo": 0.0, "wash": 0.5, "hover": 30.0, "wind": 0.0,
	"line": false, "reset_channel": 6, "reach": 1.0, "volume": 0.6,
}
var once := {} # what the command line has other than the file, for this time: what the file has
var best := {} # each track's best lap, s (in the file "laps": "best" was of other tracks by the same codes)

func load_file() -> void:
	if OS.get_cmdline_user_args().has("--plain"): # (a small board has the time for 50 pictures a second, not for 60; who wants them still can)
		v.ntsc = false
	var c := ConfigFile.new()
	if c.load(file) != OK:
		if FileAccess.file_exists(file): # (damaged: the laps in it are not to be written over)
			DirAccess.rename_absolute(file, file + ".bad")
		return
	for k: String in v:
		var x: Variant = c.get_value("sim", k, v[k])
		if typeof(x) == typeof(v[k]):
			v[k] = x
	for page: Array in Menu.PAGES.values(): # (by hand, anything can be in there)
		for r: Array in page:
			if r.size() == 5:
				var x: Variant = clampf(v[r[1]], r[2], r[3]) if is_finite(v[r[1]]) else Settings.new().v[r[1]]
				v[r[1]] = int(x) if v[r[1]] is int else x
	if c.has_section("laps"):
		for k in c.get_section_keys("laps"):
			var x: Variant = c.get_value("laps", k)
			if (x is float or x is int) and x > 0:
				best[k] = float(x)

func put(key: String, x: Variant) -> void:
	v[key] = x
	once.erase(key)

func put_once(key: String, x: Variant) -> void:
	once[key] = once.get(key, v[key])
	v[key] = x

func save_file() -> void:
	var c := ConfigFile.new()
	for k: String in v:
		c.set_value("sim", k, once.get(k, v[k]))
	for k: String in best:
		c.set_value("laps", k, best[k])
	if c.save(file + ".new") == OK: # (whole, or not at all)
		DirAccess.rename_absolute(file + ".new", file)
