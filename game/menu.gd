# SPDX-License-Identifier: GPL-2.0-only
# The settings, in the picture (osd.gd writes them), by the radio while it is disarmed: throttle in the middle, yaw left and pitch up
# opens it, as Betaflight's. Pitch goes up and down; roll goes in and turns what is chosen up or down; yaw left goes back. Or by
# the keys: M, the arrows, Enter, Escape.
class_name Menu
extends RefCounted

signal changed(key: String) # a setting
signal picked(code: String) # a track; "": another one
signal start_again

enum Way { NONE, UP, DOWN, RIGHT, LEFT, BACK }

# Each row: its words; then a page to go into, a thing to do, or a setting: its key, and from, to and step, or what off and on are called
const PAGES := {
	"MENU": [["TRACK"], ["CAMERA"], ["RATES"], ["FLIGHT"], ["VIDEO"], ["SOUND"]],
	"TRACK": [["CODE", "code"], ["ANOTHER TRACK", "another"], ["TIME", "night", "DAY", "NIGHT"], ["START AGAIN", "again"], ["RESET ON CHANNEL", "reset_channel", 6, 13, 1],
		["FLY LINE", "line", "OFF", "ON"]],
	"CAMERA": [["ANGLE", "tilt", 0, 60, 1], ["LENS", "fov", 80, 150, 1], ["WARP", "warp", 0, 1, 0.05], ["SHAPE", "wide", "4:3", "16:9"]],
	"RATES": [["CENTER", "centre", 10, 500, 5], ["MAX RATE", "most", 100, 1500, 10], ["EXPO", "expo", 0, 1, 0.01],
		["YAW CENTER", "yaw_centre", 10, 500, 5], ["YAW MAX RATE", "yaw_most", 100, 1500, 10], ["YAW EXPO", "yaw_expo", 0, 1, 0.01]],
	"FLIGHT": [["HOVER AT, %", "hover", 20, 45, 1], ["WIND, M/S", "wind", 0, 12, 0.5], ["PROP WASH", "wash", 0, 1, 0.1]],
	"VIDEO": [["STANDARD", "ntsc", "PAL", "NTSC"], ["SIGNAL RANGE", "reach", 0.2, 5, 0.1]],
	"SOUND": [["VOLUME", "volume", 0, 1, 0.1]],
}
const SIGNS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 " # (a code's; it ends at the blank)
const LONGEST := 12

var s: Settings
var page := ""      # "": it is closed
var row := 0        # the page's last one, one more than it has: back
var code := ""      # being typed, blanks and all, when `at` is on it
var at := -1        # the letter; -1: none
var _way := Way.NONE # where the sticks are held
var _for := 0.0     # seconds
var _turned := 0    # by so many steps, since they are
var _unsaved := -1.0 # seconds since the last change; under 0: none

func _init(settings: Settings) -> void:
	s = settings

func show() -> void:
	page = "MENU"
	row = 0
	at = -1
	_way = Way.BACK # (the sticks first have to come back from where they opened it)
	_for = 0.0

func close() -> void:
	page = ""
	at = -1
	_for = 0.0
	save()

func save() -> void:
	if _unsaved >= 0.0:
		_unsaved = -1.0
		s.save_file()

# Every frame in which the radio is heard: roll, pitch, throttle, yaw
func sticks(v: Vector4, dt: float) -> void:
	if page.is_empty():
		_for = _for + dt if absf(v.x) < 0.4 and v.y > 0.7 and absf(v.z) < 0.4 and v.w < -0.7 else 0.0
		if _for > 0.3:
			show()
		return
	var way := Way.NONE
	var out := 0.6 if _way == Way.NONE else 0.4
	if maxf(absf(v.x), maxf(absf(v.y), -v.w)) > out:
		if absf(v.x) >= absf(v.y) and absf(v.x) >= -v.w:
			way = Way.RIGHT if v.x > 0 else Way.LEFT
		elif absf(v.y) >= -v.w:
			way = Way.UP if v.y > 0 else Way.DOWN
		else:
			way = Way.BACK
	if way != Way.NONE and _way != Way.NONE and way != _way: # (from one to the other by the middle only)
		return
	if way != _way:
		_way = way
		_for = 0.0
		_turned = 0
		go(way)
	elif way != Way.NONE and _repeats(way):
		_for += dt
		if _for > 0.45:
			_for -= 0.07 if at < 0 and way > Way.DOWN else 0.14
			_turned += 1
			go(way, 5 if at < 0 and _turned > 25 else 1)

# While it is open, however the sticks are: what was changed is kept once that has stopped
func wait(dt: float) -> void:
	if _unsaved >= 0.0:
		_unsaved += dt
		if _unsaved > 0.3: # (soon: fpvNOW ends the game without a word when Sim is left)
			save()

func _repeats(way: Way) -> bool:
	return way == Way.UP or way == Way.DOWN or (way != Way.BACK and at < 0 and row < PAGES[page].size() and PAGES[page][row].size() == 5)

# One step; for a number: so many of its own
func go(way: Way, steps := 1) -> void:
	if way == Way.NONE:
		return
	if at >= 0:
		_spell(way)
		return
	var rows: Array = PAGES[page]
	if way == Way.UP or way == Way.DOWN:
		row = posmod(row + (1 if way == Way.DOWN else -1), rows.size() + 1)
	elif way == Way.BACK or row == rows.size():
		_back()
	else:
		var r: Array = rows[row]
		match r.size():
			1, 2:
				if way == Way.LEFT:
					_back()
				elif r.size() == 1:
					page = r[0]
					row = 0
				elif r[1] == "code":
					code = s.v.track
					at = 0
				elif r[1] == "another":
					picked.emit("")
				else:
					start_again.emit()
			4:
				_put(r[1], not s.v[r[1]])
			5:
				var x := clampf(snappedf(s.v[r[1]] + (steps if way == Way.RIGHT else -steps) * r[4], r[4]), r[2], r[3])
				_put(r[1], int(x) if s.v[r[1]] is int else x)

func _put(key: String, x: Variant) -> void:
	if x == s.v[key]:
		return
	s.put(key, x)
	_unsaved = 0.0
	changed.emit(key)

func _back() -> void:
	if page == "MENU":
		close()
		return
	var names: Array = PAGES["MENU"].map(func(r: Array) -> String: return r[0])
	row = names.find(page)
	page = "MENU"

func _spell(way: Way) -> void:
	match way:
		Way.UP, Way.DOWN:
			_letter(SIGNS[posmod(SIGNS.find(code[at]) + (1 if way == Way.UP else -1), SIGNS.length())])
		Way.RIGHT:
			at = mini(at + 1, LONGEST - 1)
			code = code.rpad(at + 1)
		Way.LEFT when at > 0:
			at -= 1
		_:
			at = -1
			if not Track.clean(code).is_empty() and Track.clean(code) != s.v.track:
				picked.emit(code)

func _letter(c: String) -> void:
	code[at] = c

# A key; true: it was one of the menu's
func key(e: InputEventKey) -> bool:
	if page.is_empty():
		if e.keycode == KEY_M and not e.is_echo():
			show()
			_way = Way.NONE
			return true
		return false
	var c := char(e.unicode).to_upper() if e.unicode > 32 and e.unicode < 128 else ""
	match e.keycode:
		KEY_UP: go(Way.UP)
		KEY_DOWN: go(Way.DOWN)
		KEY_RIGHT: go(Way.RIGHT)
		KEY_LEFT: go(Way.LEFT)
		KEY_ESCAPE: go(Way.BACK)
		KEY_ENTER, KEY_KP_ENTER: go(Way.BACK if at >= 0 else Way.RIGHT)
		KEY_BACKSPACE when at >= 0:
			_letter(" ")
			at = maxi(0, at - 1)
		_:
			if at >= 0 and c and SIGNS.contains(c):
				_letter(c)
				_spell(Way.RIGHT)
			elif at < 0 and e.keycode == KEY_M and not e.is_echo():
				close()
			else:
				return at >= 0
	return true

# What is to be seen: [words, value] for each row
func lines() -> Array:
	var out := []
	for r: Array in PAGES[page]:
		var x := ""
		match r.size():
			1: x = ">"
			2 when r[1] == "code": x = s.v.track if at < 0 else code.left(at) + "[" + code[at] + "]" + code.substr(at + 1)
			4: x = r[3] if s.v[r[1]] else r[2]
			5: x = ("%.2f" if r[4] < 0.1 else "%.1f" if r[4] < 1 else "%.0f") % s.v[r[1]]
		out.append([r[0], x])
	out.append(["EXIT" if page == "MENU" else "BACK", ""])
	return out

# How: each a word and where the sticks go for it (mode 2, right and up from the middle), the left one and the right one; a third: or there
const OPENS := ["MENU", Vector2(-1, 0), Vector2(0, 1)]

func help() -> Array:
	var turns: bool = at >= 0 or (row < PAGES[page].size() and PAGES[page][row].size() > 3)
	return [["LETTER" if at >= 0 else "MOVE", Vector2.ZERO, Vector2(0, 1), Vector2(0, -1)],
		["NEXT" if at >= 0 else "CHANGE", Vector2.ZERO, Vector2(1, 0), Vector2(-1, 0)] if turns else ["SELECT", Vector2.ZERO, Vector2(1, 0)],
		["DONE" if at >= 0 else "BACK", Vector2(-1, 0), Vector2.ZERO]]
