# SPDX-License-Identifier: GPL-2.0-only
# What is kept from one start to the next.
class_name Settings
extends RefCounted

var file := "user://settings.cfg"
var v := {
	"track": "K7F2", "wide": false, "ntsc": true, "fov": 125.0, "warp": 0.8, "tilt": 25.0,
	"centre": 70.0, "most": 670.0, "expo": 0.0, "yaw_centre": 70.0, "yaw_most": 500.0, "yaw_expo": 0.0,
	"reset_channel": 6, "reach": 1.0, "volume": 0.6,
}
var once := {} # what the command line has other than the file, for this time: what the file has
var best := {} # each track's best lap, s (in the file "laps": "best" was of other tracks by the same codes)

func load_file() -> void:
	var c := ConfigFile.new()
	if c.load(file) != OK:
		return
	for k: String in v:
		var x: Variant = c.get_value("sim", k, v[k])
		if typeof(x) == typeof(v[k]):
			v[k] = x
	if c.has_section("laps"):
		for k in c.get_section_keys("laps"):
			best[k] = float(c.get_value("laps", k))

func put(key: String, x: Variant) -> void:
	v[key] = x
	once.erase(key)

func put_once(key: String, x: Variant) -> void:
	once[key] = v[key]
	v[key] = x

func save_file() -> void:
	var c := ConfigFile.new()
	for k: String in v:
		c.set_value("sim", k, once.get(k, v[k]))
	for k: String in best:
		c.set_value("laps", k, best[k])
	c.save(file)
