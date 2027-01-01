# SPDX-License-Identifier: GPL-2.0-only
# The figures in the picture, as a flight controller writes them: along the top (fpvNOW's HUD has the bottom corners), and a word
# in the middle when there is one to say; or the menu.
class_name Osd
extends Control

var left := ["", ""]
var middle := ""
var right := ["", ""]
var says := ""       # in the middle
var note := ""       # smaller, under it
var how := []        # ... under that: what the sticks do (as Menu.help)
var menu: Menu        # ... or this, when it is open
var good := false    # the middle one's colour
var _font: Font = SystemFont.new()

func _init() -> void:
	_font.font_names = PackedStringArray(["DejaVu Sans Mono", "Noto Sans Mono", "monospace"])
	_font.font_weight = 700
	var own := OS.get_executable_path().get_base_dir().path_join("mono.ttf") # (a small board has no fonts: it comes with one)
	if FileAccess.file_exists(own):
		var f := FontFile.new()
		if f.load_dynamic_font(own) == OK:
			_font = f
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func fit(wide: bool, lines: int) -> void: # (drawn 576 high in square pixels, then squeezed into the frame)
	size = Vector2(1024 if wide else 768, 576)
	scale = Vector2(720.0 / size.x, lines / 576.0)

func _write(text: String, at: Vector2, align: int, px: int, colour := Color(0.95, 0.95, 0.95)) -> void:
	if text.is_empty():
		return
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	at.x -= w * align / 2.0
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 7, Color.BLACK)
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)

func _draw() -> void:
	var edge := size.x * 0.06
	for i in 2:
		_write(left[i], Vector2(edge, 62 + i * 30), 0, 24)
		_write(right[i], Vector2(size.x - edge, 62 + i * 30), 2, 24)
	if menu.page:
		_menu()
		return
	_write(middle, Vector2(size.x / 2, 68), 1, 36)
	_write(says, Vector2(size.x / 2, 250), 1, 44, Color(0.55, 1.0, 0.5) if good else Color(1.0, 0.75, 0.3))
	_write(note, Vector2(size.x / 2, 290 if says else 108), 1, 22)
	_how(how, 312)

# (above fpvNOW's HUD, and as little of the picture as it takes: what is set is seen behind it)
func _menu() -> void:
	const HALF := 210.0
	var rows := menu.lines()
	var middle_x := size.x / 2
	draw_rect(Rect2(middle_x - HALF - 24, 92, 2 * HALF + 48, 54 + 32 * rows.size()), Color(0, 0, 0, 0.35))
	_write(menu.page, Vector2(middle_x, 124), 1, 28, Color(1.0, 0.75, 0.3))
	for i in rows.size():
		var c := Color(0.55, 1.0, 0.5) if i == menu.row else Color(0.95, 0.95, 0.95)
		_write(rows[i][0], Vector2(middle_x - HALF, 162 + 32 * i), 0, 26, c)
		_write(rows[i][1], Vector2(middle_x + HALF, 162 + 32 * i), 2, 26, c)
	_how(menu.help(), 158 + 32 * rows.size())

# Two gimbals for each, as in fpvNOW's menu: orange, where a stick goes
func _how(ways: Array, y: float) -> void:
	const G := 38.0
	const EACH := 172.0
	const ORANGE := Color(1.0, 0.45, 0.12)
	var x := size.x / 2 - EACH * ways.size() / 2 + 4
	for w: Array in ways:
		for i in 2:
			var box := Rect2(x + i * (G + 5), y, G, G)
			draw_rect(box.grow(2), Color(0, 0, 0, 0.55))
			draw_rect(box, Color(0.95, 0.95, 0.95), false, 2.5)
			var goes: Vector2 = w[1 + i]
			var at := func(v: Vector2, c: Color) -> void: draw_circle(box.get_center() + Vector2(v.x, -v.y) * (G / 2 - 8), 5.5, c)
			at.call(goes, ORANGE if goes else Color(0.95, 0.95, 0.95))
			if i == 1 and w.size() > 3:
				at.call(w[3], ORANGE)
		_write(w[0], Vector2(x + 2 * G + 13, y + G / 2 + 7), 0, 20)
		x += EACH
