# SPDX-License-Identifier: GPL-2.0-only
# A track as it is seen and flown into: the field, its gates, trees and flags; by day, or by night (night) with gates that glow. Few triangles and flat colours: analog video shows
# no more, and the Deck decodes beside it.
class_name World
extends Node3D

static var small := false # for a small board: the same colours and light, worked out at the corners of things, and shadows on the ground only, drawn once
static var night := false
# The sun and how bright it is, the light from all around, the haze, and the sky: on top, under the horizon, below
const BY_DAY := {"sun": Color(1.0, 0.95, 0.86), "sun_is": 1.1, "day": Color(0.62, 0.70, 0.80), "day_is": 0.7, "haze": Color(0.72, 0.80, 0.88),
	"top": Color(0.22, 0.42, 0.78), "low": Color(0.60, 0.68, 0.66), "bottom": Color(0.25, 0.3, 0.22)}
const BY_NIGHT := {"sun": Color(0.62, 0.74, 1.0), "sun_is": 0.45, "day": Color(0.42, 0.52, 0.80), "day_is": 0.48, "haze": Color(0.17, 0.21, 0.34), # (a full moon, where the sun is)
	"top": Color(0.03, 0.04, 0.10), "low": Color(0.12, 0.15, 0.22), "bottom": Color(0.02, 0.025, 0.03)}
const SUN_AT := Vector3(-48, 35, 0) # degrees
const THICK := 0.0016 # the haze
const SHADED := 224.0 # metres: what the shadows cover, around the middle
const SOLID := 14.0 # dB of the video signal for each metre of a frame, a pole or a trunk: thin ones let most of it round them
const LEAVES := 3.0 # ... and of a tree's crown, on the way through it
const DOT := 2.5 # m from one dot of the fly line to the next
const UNDER := 0.8 # m: it is so much under the racing line, or whoever flies that has it in the eye

var _lit: Dictionary = BY_NIGHT if night else BY_DAY
var _track: Track
var _shadows: Array[PackedVector2Array] = []
var _dots: Array[MultiMeshInstance3D] = [] # the fly line, to each gate from the one before; empty: it was not wanted yet
var _dot_next := _dot_paint(Color(1.0, 0.50, 0.08)) # (as the gates')
var _dot_after := _dot_paint(Color(1.0, 0.92, 0.35))
var _line := false
var _now := 0 # the next gate
var _boxes: Dictionary[Material, Array] = {} # those that never change: [size, where] of each
var _parts: Array[MeshInstance3D] = [] # each gate's frame
var _next := _paint(Color(1.0, 0.30, 0.03), 1.8) if night else _paint(Color(1.0, 0.36, 0.05), 1.3)
var _after := _paint(Color(0.95, 0.75, 0.10), 1.3) if night else _paint(Color(1.0, 0.80, 0.25), 0.25)
var _others := _paint(Color(0.05, 0.30, 1.0), 1.2) if night else _paint(Color(0.16, 0.30, 0.62))
var _glows: Array[MeshInstance3D] = [] # at night: each gate's light
var _next_glow := _glow_of(Color(1.0, 0.30, 0.03))
var _after_glow := _glow_of(Color(0.75, 0.58, 0.08))
var _others_glow := _glow_of(Color(0.03, 0.18, 0.60))
var _white := _paint(Color(0.92, 0.92, 0.94))
var _dark := _paint(Color(0.07, 0.07, 0.09))

static func _v(c: Color) -> Vector3: # (linear)
	c = c.srgb_to_linear()
	return Vector3(c.r, c.g, c.b)

static func _way_to_sun() -> Vector3:
	return Basis.from_euler(SUN_AT * PI / 180.0).z

func _small_paint(shader: Shader, more: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	more.merge({"to_sun": _way_to_sun(), "sun": _v(_lit.sun) * _lit.sun_is, "ambient": _v(_lit.day) * _lit.day_is, "haze": _v(_lit.haze), "thick": THICK})
	for k: String in more:
		m.set_shader_parameter(k, more[k])
	return m

func _paint(c: Color, glow := 0.0) -> Material:
	if small:
		var flat := _small_paint(preload("res://flat.gdshader"), {"paint": _v(c), "glow": _v(c) * glow * 0.5})
		flat.set_meta("paint", Color(c, glow * 0.5))
		return flat
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED # (nothing here shines)
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow * 0.5
	return m

static func _dot_paint(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://dots.gdshader")
	m.set_shader_parameter("paint", Vector3(c.r, c.g, c.b))
	return m

static func _glow_of(c: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://glow.gdshader")
	m.set_shader_parameter("colour", Vector3(c.r, c.g, c.b))
	m.set_shader_parameter("middle", (Track.OPEN + Vector2.ONE * Track.FRAME) / 2)
	return m

func _init(t: Track) -> void:
	_track = t
	_light()
	_field(t)
	_gates(t)
	_trees(t)
	var pink := _paint(Color(0.95, 0.15, 0.35), 1.2 if night else 0.4)
	for f in t.flags:
		_box(Vector3(0.12, 4.0, 0.12), Transform3D(Basis.IDENTITY, f + Vector3(0, 2, 0)), _dark, true)
		_box(Vector3(0.9, 1.7, 0.06), Transform3D(Basis(Vector3.UP, atan2(-t.wind_way.z, t.wind_way.x)), f + Vector3(0, 3.1, 0) + t.wind_way * 0.5), pink) # (they show where the wind goes)
	_box(Vector3(0.9, 0.08, 0.9), Transform3D(Basis.looking_at(t.start_dir), t.start - Vector3(0, 0.05, 0)), _paint(Color(0.45, 0.46, 0.48)))
	# where the pilot stands, with the receiver's two antennas
	_box(Vector3(0.5, 1.6, 0.4), Transform3D(Basis.IDENTITY, t.antenna - Vector3(0, 1.2, 0)), _paint(Color(0.2, 0.25, 0.3)), true)
	_box(Vector3(2.6, 0.1, 2.6), Transform3D(Basis.IDENTITY, t.antenna + Vector3(0, 0.6, 1.2)), _white)
	for x in [-1.2, 1.2]:
		_box(Vector3(0.08, 2.8, 0.08), Transform3D(Basis.IDENTITY, t.antenna + Vector3(x, -0.8, 2.4)), _dark, true)
	_put_boxes()

func show_part(part: String, on: bool) -> void:
	get_node(part).visible = on

func _light() -> void:
	if small:
		_dome()
		return
	var sun := DirectionalLight3D.new()
	sun.rotation = SUN_AT * PI / 180.0
	sun.light_energy = _lit.sun_is
	sun.light_color = _lit.sun
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = _lit.top
	sky.sky_horizon_color = _lit.haze
	sky.ground_horizon_color = _lit.low
	sky.ground_bottom_color = _lit.bottom
	if night: # (the moon: brighter to look at than what it lights)
		sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		var moon := DirectionalLight3D.new()
		moon.rotation = sun.rotation
		moon.sky_mode = DirectionalLight3D.SKY_MODE_SKY_ONLY
		moon.light_color = Color(0.85, 0.88, 0.95)
		moon.light_angular_distance = 1.6
		sky.sun_angle_max = 7.0
		sky.sun_curve = 0.03
		add_child(moon)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = _lit.day
	e.ambient_light_energy = _lit.day_is
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED # (nothing here shines)
	e.fog_enabled = true
	e.fog_light_color = _lit.haze
	e.fog_density = THICK
	e.fog_sky_affect = 0.0
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)

# The sky as ProceduralSkyMaterial has it: a box around the camera, and its colours from straight down to straight up. (A dome with them at its corners
# has many triangles, which cost a Mali more than the look at a texture: it goes through all those near a tile for each tile of 16 x 16 pixels)
func _dome() -> void:
	const N := 1024
	var i := Image.create_empty(N, 1, false, Image.FORMAT_RGB8)
	for x in N:
		var y := (x + 0.5) / N * 2.0 - 1.0
		i.set_pixel(x, 0, _lit.top.lerp(_lit.haze, pow(1.0 - y, 4.0)) if y >= 0.0 else _lit.bottom.lerp(_lit.low, pow(1.0 + y, 30.0)))
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 20.0
	var m := ShaderMaterial.new()
	m.shader = preload("res://sky.gdshader")
	m.set_shader_parameter("colours", ImageTexture.create_from_image(i))
	m.render_priority = Material.RENDER_PRIORITY_MAX # (after all else: only where nothing is)
	var sky := MeshInstance3D.new()
	sky.name = "Sky"
	sky.mesh = box
	sky.material_override = m
	sky.custom_aabb = AABB(Vector3(-1, -1, -1) * 1e4, Vector3(1, 1, 1) * 2e4)
	add_child(sky)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = _lit.haze
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)

# small: what stands there throws its shadow, once: points of it, in the world
func _throw(points: PackedVector3Array, t: Track) -> void:
	var way := _way_to_sun()
	var flat := PackedVector2Array()
	for p in points:
		var at := p
		for k in 3: # (to where the ground is)
			at = p - way * maxf(0.0, p.y - t.height(at.x, at.z)) / way.y
		flat.append(Vector2(at.x, at.z))
	for q in flat:
		if maxf(absf(q.x), absf(q.y)) > SHADED / 2 - 1: # (the map's edge goes on outside it)
			return
	_shadows.append(Geometry2D.convex_hull(flat))

# Drawn by the graphics chip, then kept as a texture with smaller ones of it for what is far off: read as it was drawn, one shadow far away took
# a Mali longer than all the rest of the picture
func _shadow_map(field: ShaderMaterial) -> void:
	const PX := 2048
	var v := SubViewport.new()
	v.size = Vector2i(PX, PX)
	v.disable_3d = true
	v.transparent_bg = true
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	var all := Node2D.new()
	all.draw.connect(func() -> void:
		for s in _shadows:
			if Geometry2D.triangulate_polygon(s).size(): # (not one that is only a line)
				all.draw_colored_polygon(Transform2D(0.0, Vector2.ONE * PX / SHADED, 0.0, Vector2.ONE * PX / 2.0) * s, Color.WHITE))
	v.add_child(all)
	add_child(v)
	await RenderingServer.frame_post_draw
	var i := v.get_texture().get_image()
	v.queue_free()
	i.convert(Image.FORMAT_R8)
	i.generate_mipmaps()
	field.set_shader_parameter("shadows", ImageTexture.create_from_image(i))

static func _tint(i: int, j: int, second: int) -> float: # of a cell's two triangles: no two patches alike
	return 0.5 + 0.5 * sin(i * 12.9898 + j * 78.233 + (3 if second else 1) * 3.1)

static func _grass(odd: int, tint: float) -> Color: # mown stripes to tell the speed by
	var stripe := 0.0 if odd else 0.045
	return Color(0.20 + 0.04 * tint + stripe, 0.32 + 0.05 * tint + stripe, 0.12 + 0.02 * tint + stripe * 0.5)

static func _on_screen(c: Vector3) -> Vector3:
	var s := Color(c.x, c.y, c.z).linear_to_srgb()
	return Vector3(s.r, s.g, s.b)

# The field for a small board: its corners carry the heights only, each once, in pieces so that what is not seen is left out. The triangles' colours
# are in a small picture, two for each cell: as they are in the shade, and (the fourth) how the sun meets them
func _small_field(t: Track) -> void:
	const N := Track.SIDE - 1
	var day: Vector3 = _v(_lit.day) * _lit.day_is
	var way := _way_to_sun()
	# (each of some hundred shades worked out once: 51 200 triangles take long for a small processor)
	const SHADES := 255
	var shades := PackedByteArray()
	for stripe in 2:
		for n in SHADES + 1:
			var c := _on_screen(_v(_grass(stripe, n / float(SHADES))) * day)
			for x: float in [c.x, c.y, c.z]:
				shades.append(int(clampf(x, 0.0, 1.0) * 255.0))
	var h := t.corners()
	var bytes := PackedByteArray()
	bytes.resize(2 * N * N * 4)
	var at := 0
	for j in N:
		for i in N:
			var k := j * Track.SIDE + i
			var a := h[k]
			var b := h[k + 1]
			var c := h[k + Track.SIDE]
			var d := h[k + Track.SIDE + 1]
			var row := 0 if (i + j) % 2 == 0 else SHADES + 1
			for second in 2:
				var x := c - d if second else a - b
				var z := b - d if second else a - c
				var sun := maxf((x * way.x + Track.CELL * way.y + z * way.z) / sqrt(x * x + Track.CELL * Track.CELL + z * z), 0.0)
				var from := 3 * (row + int(_tint(i, j, second) * SHADES + 0.5))
				bytes[at] = shades[from]
				bytes[at + 1] = shades[from + 1]
				bytes[at + 2] = shades[from + 2]
				bytes[at + 3] = int(pow(sun, 1.0 / 2.4) * 255.0)
				at += 4
	var colours := Image.create_from_data(2 * N, N, false, Image.FORMAT_RGBA8, bytes)
	var usual := _v(Color(0.24, 0.365, 0.14))
	var m := _small_paint(preload("res://ground.gdshader"), {"across": SHADED, "cells": ImageTexture.create_from_image(colours), "half_field": Track.HALF, "cell": Track.CELL,
		"usual": usual.y * day.y, "haze_seen": _on_screen(_v(_lit.haze)), "sun_adds": _on_screen(usual * _v(_lit.sun) * _lit.sun_is) / _on_screen(usual * day)})
	_shadow_map.call_deferred(m) # (once all of them are known)
	t.coarser() # (the colours are of the ground as it was: so its hills look the same)
	const EACH := 40 # cells
	var field := Node3D.new()
	field.name = "Field"
	add_child(field)
	for pj in range(0, N, EACH):
		for pi in range(0, N, EACH):
			var step := Track.FINE if mini(mini(pi, pj), N - EACH - maxi(pi, pj)) >= Track.COURSE else Track.ROUGH
			var n := EACH / step
			var v := PackedVector3Array()
			var index := PackedInt32Array()
			for y in n + 1:
				for x in n + 1:
					v.append(Vector3((pi + x * step) * Track.CELL - Track.HALF, t.corner(pi + x * step, pj + y * step), (pj + y * step) * Track.CELL - Track.HALF))
					if x < n and y < n:
						var k := y * (n + 1) + x
						index.append_array([k, k + 1, k + n + 1, k + 1, k + n + 2, k + n + 1])
			var piece := _mesh({Mesh.ARRAY_VERTEX: v, Mesh.ARRAY_INDEX: index})
			piece.material_override = m
			field.add_child(piece)

static func _mesh(what: Dictionary) -> MeshInstance3D:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	for k: int in what:
		a[k] = what[k]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var i := MeshInstance3D.new()
	i.mesh = mesh
	return i

func _put_boxes() -> void:
	if not small:
		for m in _boxes:
			_joined(_boxes[m], [], m)
		return
	var all := []
	var colours := []
	for m in _boxes:
		for b: Array in _boxes[m]:
			all.append(b)
			colours.append(m.get_meta("paint"))
	_joined(all, colours, _small_paint(preload("res://flat.gdshader"), {"by_corner": true}))

# Many boxes in one: each thing that is drawn by itself costs the processor. colours: of each, the fourth how much it glows
func _joined(boxes: Array, colours: Array, m: Material) -> MeshInstance3D:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var index := PackedInt32Array()
	for k in boxes.size():
		var box := BoxMesh.new()
		box.size = boxes[k][0]
		var at: Transform3D = boxes[k][1]
		var a := box.get_mesh_arrays()
		for i: int in a[Mesh.ARRAY_INDEX]:
			index.append(v.size() + i)
		v.append_array(at * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		n.append_array(Transform3D(at.basis, Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		for i in (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			c.append(colours[k] if colours else Color.WHITE)
	var all := _mesh({Mesh.ARRAY_VERTEX: v, Mesh.ARRAY_NORMAL: n, Mesh.ARRAY_COLOR: c, Mesh.ARRAY_INDEX: index})
	all.material_override = m
	add_child(all)
	return all

func _field(t: Track) -> void:
	if small:
		_small_field(t)
		return
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1) # (flat)
	for j in Track.SIDE - 1:
		for i in Track.SIDE - 1:
			var p: Array[Vector3] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				p.append(Vector3((i + c.x) * Track.CELL - Track.HALF, t.corner(i + c.x, j + c.y), (j + c.y) * Track.CELL - Track.HALF))
			for tri: Array in [[0, 1, 2], [1, 3, 2]]:
				s.set_color(_grass((i + j) % 2, _tint(i, j, tri[1] / 2)))
				for k: int in tri:
					s.add_vertex(p[k])
	s.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.name = "Field"
	mesh.mesh = s.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.material_override = m
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

# alone: it is not one of several that the caller joins
func _box(size: Vector3, at: Transform3D, m: Material, solid := false, alone := true) -> void:
	if alone:
		_boxes.get_or_add(m, []).append([size, at])
	if small:
		var corners := PackedVector3Array()
		for k in 8:
			corners.append(at * (size * (Vector3(k & 1, k >> 1 & 1, k >> 2) - Vector3.ONE / 2)))
		_throw(corners, _track)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		_solid(shape, at, SOLID * minf(size.x, size.z))

# db: what it takes of the signal; for a crown, by the metre
func _solid(shape: Shape3D, at: Transform3D, db: float, crown := false) -> void:
	var c := CollisionShape3D.new()
	c.shape = shape
	var b := StaticBody3D.new()
	b.add_child(c)
	b.set_meta("db", db)
	b.set_meta("crown", crown)
	b.transform = at
	add_child(b)

func _gates(t: Track) -> void:
	const F := Track.FRAME
	const O := Track.OPEN
	for i in t.gates.size():
		var g := t.gates[i]
		var bars := []
		var turn := Basis.looking_at(g.dir)
		var frame := func(middle: Vector3, painted: bool) -> void:
			for b: Array in [[Vector3(O.x + 2 * F, F, F), Vector3(0, (O.y + F) / 2, 0)], [Vector3(O.x + 2 * F, F, F), Vector3(0, -(O.y + F) / 2, 0)],
					[Vector3(F, O.y, F), Vector3((O.x + F) / 2, 0, 0)], [Vector3(F, O.y, F), Vector3(-(O.x + F) / 2, 0, 0)]]:
				if not painted and b[1].y * (1 if g.top else -1) > 0: # (a tower's two share the bar between them)
					continue
				var at := Transform3D(turn, middle + turn * b[1])
				_box(b[0], at, _white, true, not painted)
				if painted:
					bars.append([b[0], at])
		frame.call(g.pos, true)
		_parts.append(_joined(bars, [], _others))
		if night:
			_glow(t, Transform3D(turn, g.pos))
		var foot := g.pos.y - O.y / 2 - F
		if g.kind == Track.Kind.TOWER:
			frame.call(g.pos + Vector3(0, (-1 if g.top else 1) * (O.y + F), 0), false)
			if g.top:
				foot -= O.y + F
		for x: float in [-1.0, 1.0]: # its legs, into the ground
			var side := turn * Vector3(x * (O.x + F) / 2, 0, 0)
			var deep := t.height(g.pos.x + side.x, g.pos.z + side.z) - 0.3
			if foot > deep:
				_box(Vector3(0.18, foot - deep, 0.18), Transform3D(turn, Vector3(g.pos.x + side.x, (foot + deep) / 2, g.pos.z + side.z)), _white, true)
		if i == 0: # the start: chequered over the top
			for k in 14:
				var at := Vector3((k % 7 - 3) * 0.52, O.y / 2 + F + 0.25 + (k / 7) * 0.45, 0)
				_box(Vector3(0.52, 0.45, 0.12), Transform3D(turn, g.pos + turn * at), _white if k % 2 else _dark)

# dB that what stands between a and b takes of the signal: each thing by itself, a crown by how much of it is in the way
static func in_the_way(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> float:
	var into := _met(space, a, b)
	if into.is_empty():
		return 0.0
	var out := {}
	var db := 0.0
	for thing: Object in into:
		if not thing.get_meta("crown"):
			db += thing.get_meta("db")
			continue
		if out.is_empty():
			out = _met(space, b, a) # (where it comes out again: the same from the other end)
		db += thing.get_meta("db") * into[thing].distance_to(out.get(thing, into[thing])) # (not met from there: only just touched)
	return minf(db, 30.0) # (some of it always finds a way)

static func _met(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary: # what, and where
	var met := {}
	var ray := PhysicsRayQueryParameters3D.create(a, b)
	ray.hit_from_inside = true # (the quad in a crown: met where it is)
	var but: Array[RID] = []
	for i in 12:
		var h := space.intersect_ray(ray)
		if h.is_empty():
			break
		met[h.collider] = h.position
		but.append(h.rid)
		ray.exclude = but
	return met

# The racing line in dots, to the next gate and on to the one after it, in their colours
func show_line(on: bool) -> void:
	_line = on
	if on and _dots.is_empty():
		_make_line()
	_show_dots()

# Where they are, from the gate before g to g
static func dots_to(t: Track, g: int) -> PackedVector3Array:
	var from := posmod(g - 1, t.gates.size()) * Track.PER_LEG
	var at := PackedVector3Array()
	var left := DOT
	for k in Track.PER_LEG: # (the line's own points are not evenly apart)
		var a := t.line[from + k]
		var b := t.line[(from + k + 1) % t.line.size()]
		var long := a.distance_to(b)
		while left <= long:
			at.append(a.lerp(b, left / long) - Vector3(0, UNDER, 0))
			left += DOT
		left -= long
	return at

func _make_line() -> void:
	var dot := SphereMesh.new() # (few corners: each costs a small board)
	dot.radius = 1.0 # (the shader makes them as large as they are)
	dot.height = 2.0
	dot.radial_segments = 4
	dot.rings = 1
	for g in _track.gates.size():
		var at := dots_to(_track, g)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = dot
		many.instance_count = at.size()
		for i in at.size():
			many.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))
		many.custom_aabb = many.get_aabb().grow(1.0)
		var m := MultiMeshInstance3D.new()
		m.multimesh = many
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_dots.append(m)

func _show_dots() -> void:
	for i in _dots.size():
		var after := i == (_now + 1) % _dots.size()
		_dots[i].visible = _line and (i == _now or after)
		_dots[i].material_override = _dot_after if after else _dot_next

func show_next(next: int) -> void:
	_now = next
	_show_dots()
	for i in _parts.size():
		var m := _next if i == next else _after if i == (next + 1) % _parts.size() else _others
		_parts[i].material_override = m
		if night:
			_glows[i].material_override = _next_glow if m == _next else _after_glow if m == _after else _others_glow

# What glow.gdshader lights: a sheet in front of the gate for its halo, and the grass around it, each triangle with its own colour. Only as far as
# its light is seen: each pixel of it costs, also where it adds nothing
func _glow(t: Track, gate: Transform3D) -> void:
	const AROUND := 1.3 # (the shader's light ends at 1.6, and at 9; from here on it is less than a 255th)
	const FAR := 8.4
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var to := Track.OPEN / 2 + Vector2.ONE * (Track.FRAME + AROUND)
	for p: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		v.append(Vector3(p.x * to.x, p.y * to.y, Track.FRAME / 2 + 0.01))
		c.append(Color.WHITE)
	var middle := (Track.OPEN + Vector2.ONE * Track.FRAME) / 2
	var lit := func(p: Vector3) -> bool: # (as the shader has it)
		var q := Vector2(absf(p.x), absf(p.y)) - middle
		return Vector2(q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0.0), p.z).length() < FAR
	var back := gate.affine_inverse()
	var first := Vector2i(((Vector2(gate.origin.x, gate.origin.z) - Vector2.ONE * (FAR + to.x) + Vector2.ONE * Track.HALF) / Track.CELL).floor())
	var cells := ceili(2 * (FAR + to.x) / Track.CELL) + 1
	for j in range(first.y, first.y + cells):
		for i in range(first.x, first.x + cells):
			for tri: Array in [[Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)], [Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]]:
				var grass := Color(_grass((i + j) % 2, _tint(i, j, tri[1].y)), 0.0)
				var p: Array[Vector3] = []
				for k: Vector2i in tri:
					p.append(back * Vector3((i + k.x) * Track.CELL - Track.HALF, t.corner(i + k.x, j + k.y), (j + k.y) * Track.CELL - Track.HALF))
				if p.any(lit) or [(p[0] + p[1]) / 2, (p[1] + p[2]) / 2, (p[2] + p[0]) / 2].any(lit):
					v.append_array(p)
					c.append_array([grass, grass, grass])
	var all := _mesh({Mesh.ARRAY_VERTEX: v, Mesh.ARRAY_COLOR: c})
	all.transform = gate
	all.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glows.append(all)
	add_child(all)

func _trees(t: Track) -> void:
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 0.26
	crown.height = 0.8
	crown.radial_segments = 6
	crown.rings = 1
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.03
	trunk.bottom_radius = 0.04
	trunk.height = 0.3
	trunk.radial_segments = 5
	trunk.rings = 1
	if small: # (the same shapes of fewer corners)
		crown.rings = 0
		crown.cap_top = false
		trunk.rings = 0
		trunk.cap_top = false
		trunk.cap_bottom = false
	var trees := Node3D.new()
	trees.name = "Trees"
	add_child(trees)
	for part: Array in [[crown, 0.6, Color(0.13, 0.36, 0.16)], [trunk, 0.1, Color(0.30, 0.20, 0.12)]]: # (sizes: of a tree 1 m high)
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = part[0]
		many.instance_count = t.trees.size()
		for i in t.trees.size():
			var h := t.tree_heights[i]
			many.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.7).scaled(Vector3.ONE * h), t.trees[i] + Vector3(0, h * part[1], 0)))
		var m := MultiMeshInstance3D.new()
		m.multimesh = many
		m.material_override = _paint(part[2])
		trees.add_child(m)
	var points := crown.create_convex_shape().points
	for i in t.trees.size():
		var h := t.tree_heights[i]
		var cone := ConvexPolygonShape3D.new()
		cone.points = Transform3D(Basis.from_scale(Vector3.ONE * h), Vector3.ZERO) * points
		if small:
			_throw(Transform3D(Basis(Vector3.UP, i * 1.7), t.trees[i] + Vector3(0, h * 0.6, 0)) * cone.points, t)
		_solid(cone, Transform3D(Basis(Vector3.UP, i * 1.7), t.trees[i] + Vector3(0, h * 0.6, 0)), LEAVES, true)
		var stem := CylinderShape3D.new()
		stem.radius = 0.04 * h
		stem.height = 0.3 * h
		_solid(stem, Transform3D(Basis.IDENTITY, t.trees[i] + Vector3(0, h * 0.1, 0)), SOLID * 2.0 * stem.radius)
