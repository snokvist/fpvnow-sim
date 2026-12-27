# SPDX-License-Identifier: GPL-2.0-only
# The figures in the picture, as a flight controller writes them: along the top (fpvNOW's HUD has the bottom corners), and a word
# in the middle when there is one to say.
class_name Osd
extends Control

var left := ["", ""]
var middle := ""
var right := ["", ""]
var says := ""       # in the middle
var note := ""       # smaller, under it
var good := false    # the middle one's colour
var _font: Font = SystemFont.new()

func _init() -> void:
	_font.font_names = PackedStringArray(["DejaVu Sans Mono", "Noto Sans Mono", "monospace"])
	_font.font_weight = 700
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func fit(wide: bool, lines: int) -> void: # (drawn 576 high in square pixels, then squeezed into the frame)
	size = Vector2(1024 if wide else 768, 576)
	scale = Vector2(720.0 / size.x, lines / 576.0)

func show_all() -> void:
	queue_redraw()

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
	_write(middle, Vector2(size.x / 2, 68), 1, 36)
	_write(says, Vector2(size.x / 2, 250), 1, 44, Color(0.55, 1.0, 0.5) if good else Color(1.0, 0.75, 0.3))
	_write(note, Vector2(size.x / 2, 290 if says else 108), 1, 22)
