# SPDX-License-Identifier: GPL-2.0-only
# The figures in the picture, as a flight controller writes them: along the top (fpvNOW's HUD has the bottom corners), and a word
# in the middle when there is one to say; or the menu.
class_name Osd
extends Control

var left := ["", ""]
var middle := ""
var right := ["", ""]
var says := ""       # in the middle
var note := ""       # smaller, under it, in lines
var menu: Menu        # ... or this, when it is open
var good := false    # the middle one's colour
var _font: Font = SystemFont.new()

func _init() -> void:
	_font.font_names = PackedStringArray(["DejaVu Sans Mono", "Noto Sans Mono", "monospace"])
	_font.font_weight = 700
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
	var y := 290 if says else 108
	for line in note.split("\n"):
		_write(line, Vector2(size.x / 2, y), 1, 22)
		y += 30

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
	_write(menu.help(), Vector2(middle_x, 172 + 32 * rows.size()), 1, 18)
