# SPDX-License-Identifier: GPL-2.0-only
# Prints Godot's licence and those of what is built into it, for the release (build.sh).
extends SceneTree

func _init() -> void:
	print("Godot Engine, https://godotengine.org\n\n", Engine.get_license_text(), "\n\nBuilt into it:\n")
	for part in Engine.get_copyright_info():
		for p in part.parts:
			print(part.name, ": ", p.license, "\n  (c) ", "\n  (c) ".join(p.copyright))
	var texts := Engine.get_license_info()
	for l: String in texts:
		print("\n== ", l, "\n\n", texts[l])
	quit()
