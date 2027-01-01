# SPDX-License-Identifier: GPL-2.0-only
# A track as it is seen and flown into: the field, its gates, trees and flags. Few triangles and flat colours: analog video shows
# no more, and the Deck decodes beside it.
class_name World
extends Node3D

static var small := false # for a small board: the same colours and light, worked out at the corners of things, and shadows on the ground only, drawn once
const SUN := Color(1.0, 0.95, 0.86)
const SUN_IS := 1.1
const SUN_AT := Vector3(-48, 35, 0) # degrees
const DAY := Color(0.62, 0.70, 0.80)
const DAY_IS := 0.7
const HAZE := Color(0.72, 0.80, 0.88)
const THICK := 0.0016
const SHADED := 224.0 # metres: what the shadows cover, around the middle
const SOLID := 14.0 # dB of the video signal for each metre of a frame, a pole or a trunk: thin ones let most of it round them
const LEAVES := 3.0 # ... and of a tree's crown, on the way through it
const DOT := 2.5 # m from one dot of the fly line to the next
const UNDER := 0.8 # m: it is so much under the racing line, or whoever flies that has it in the eye
const TOP := Color(0.22, 0.42, 0.78) # the sky's
const LOW := Color(0.60, 0.68, 0.66) # ... under the horizon
const BOTTOM := Color(0.25, 0.3, 0.22)

var _track: Track
var _shadows: Array[PackedVector2Array] = []
var _boxes := [] # small: [size, where] of those that never change, and their colours
var _box_colours := []
var _parts: Array[Array] = [] # each gate's meshes
var _dots: Array[MultiMeshInstance3D] = [] # the fly line, to each gate from the one before; empty: it was not wanted yet
var _dot_next := _dot_paint(Color(1.0, 0.50, 0.08)) # (as the gates')
var _dot_after := _dot_paint(Color(1.0, 0.92, 0.35))
var _line := false
var _now := 0 # the next gate
var _next := _paint(Color(1.0, 0.36, 0.05), 1.3)
var _after := _paint(Color(1.0, 0.80, 0.25), 0.25)
var _others := _paint(Color(0.16, 0.30, 0.62))
var _white := _paint(Color(0.92, 0.92, 0.94))
var _dark := _paint(Color(0.07, 0.07, 0.09))

static func _v(c: Color) -> Vector3: # (linear)
	c = c.srgb_to_linear()
	return Vector3(c.r, c.g, c.b)

static func _way_to_sun() -> Vector3:
	return Basis.from_euler(SUN_AT * PI / 180.0).z

static func _small_paint(shader: Shader, more: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	more.merge({"to_sun": _way_to_sun(), "sun": _v(SUN) * SUN_IS, "ambient": _v(DAY) * DAY_IS, "haze": _v(HAZE), "thick": THICK})
	for k: String in more:
		m.set_shader_parameter(k, more[k])
	return m

static func _paint(c: Color, glow := 0.0) -> Material:
	if small:
		var flat := _small_paint(preload("res://flat.gdshader"), {"paint": _v(c), "glow": _v(c) * glow * 0.5})
		flat.set_meta("paint", Color(c, glow * 0.5))
		return flat
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.metallic_specular = 0.1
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

func _init(t: Track) -> void:
	_track = t
	_light()
	_field(t)
	_gates(t)
	_trees(t)
	for f in t.flags:
		_box(Vector3(0.12, 4.0, 0.12), Transform3D(Basis.IDENTITY, f + Vector3(0, 2, 0)), _dark, true)
		_box(Vector3(0.9, 1.7, 0.06), Transform3D(Basis.IDENTITY, f + Vector3(0.5, 3.1, 0)), _paint(Color(0.95, 0.15, 0.35), 0.4))
	_box(Vector3(0.9, 0.08, 0.9), Transform3D(Basis.looking_at(t.start_dir), t.start - Vector3(0, 0.05, 0)), _paint(Color(0.45, 0.46, 0.48)))
	# where the pilot stands, with the receiver's two antennas
	_box(Vector3(0.5, 1.6, 0.4), Transform3D(Basis.IDENTITY, t.antenna - Vector3(0, 1.2, 0)), _paint(Color(0.2, 0.25, 0.3)), true)
	_box(Vector3(2.6, 0.1, 2.6), Transform3D(Basis.IDENTITY, t.antenna + Vector3(0, 0.6, 1.2)), _white)
	for x in [-1.2, 1.2]:
		_box(Vector3(0.08, 2.8, 0.08), Transform3D(Basis.IDENTITY, t.antenna + Vector3(x, -0.8, 2.4)), _dark, true)
	if small:
		var all := _joined(_boxes, _box_colours)
		all.material_override = _small_paint(preload("res://flat.gdshader"), {"by_corner": true})
		add_child(all)

func show_part(part: String, on: bool) -> void:
	get_node(part).visible = on

func _light() -> void:
	if small:
		_dome()
		return
	var sun := DirectionalLight3D.new()
	sun.rotation = SUN_AT * PI / 180.0
	sun.light_energy = SUN_IS
	sun.light_color = SUN
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = TOP
	sky.sky_horizon_color = HAZE
	sky.ground_horizon_color = LOW
	sky.ground_bottom_color = BOTTOM
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = DAY
	e.ambient_light_energy = DAY_IS
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED # (nothing here shines)
	e.fog_enabled = true
	e.fog_light_color = HAZE
	e.fog_density = THICK
	e.fog_sky_affect = 0.0
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)

# The sky as ProceduralSkyMaterial has it, in a dome's corners
func _dome() -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	const HIGH := [-90.0, -30.0, -12.0, -6.0, -3.0, -1.5, -0.01, 0.0, 4.0, 8.0, 13.0, 19.0, 26.0, 34.0, 43.0, 53.0, 65.0, 78.0, 90.0]
	const ROUND := 48
	for h: float in HIGH:
		for i in ROUND + 1:
			var d := Vector3(0, 0, -1).rotated(Vector3.RIGHT, deg_to_rad(h)).rotated(Vector3.UP, TAU * i / ROUND)
			var c := TOP.lerp(HAZE, pow(1.0 - d.y, 4.0)) if h >= 0.0 else BOTTOM.lerp(LOW, pow(1.0 + d.y, 30.0))
			s.set_color(c)
			s.add_vertex(d * 10.0)
	for j in HIGH.size() - 1:
		for i in ROUND:
			var k := j * (ROUND + 1) + i
			for n in [0, 1, ROUND + 2, 0, ROUND + 2, ROUND + 1]:
				s.add_index(k + n)
	var m := ShaderMaterial.new()
	m.shader = preload("res://sky.gdshader")
	m.render_priority = Material.RENDER_PRIORITY_MAX # (after all else: only where nothing is)
	var sky := MeshInstance3D.new()
	sky.name = "Sky"
	sky.mesh = s.commit()
	sky.material_override = m
	sky.custom_aabb = AABB(Vector3(-1, -1, -1) * 1e4, Vector3(1, 1, 1) * 2e4)
	add_child(sky)
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = HAZE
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
	var day := _v(DAY) * DAY_IS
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
		"usual": usual.y * day.y, "haze_seen": _on_screen(_v(HAZE)), "sun_adds": _on_screen(usual * _v(SUN) * SUN_IS) / _on_screen(usual * day)})
	_shadow_map.call_deferred(m) # (once all of them are known)
	t.coarser() # (the colours are of the ground as it was: so its hills look the same)
	const EACH := 40 # cells
	var field := Node3D.new()
	field.name = "Field"
	add_child(field)
	for pj in range(0, N, EACH):
		for pi in range(0, N, EACH):
			var step := 2 if mini(mini(pi, pj), N - EACH - maxi(pi, pj)) >= Track.COURSE else 4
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

# small: many boxes in one (each thing that is drawn by itself costs the processor as well). colours: of each, the fourth how much it glows
static func _joined(boxes: Array, colours: Array) -> MeshInstance3D:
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
	return _mesh({Mesh.ARRAY_VERTEX: v, Mesh.ARRAY_NORMAL: n, Mesh.ARRAY_COLOR: c, Mesh.ARRAY_INDEX: index})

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
	m.metallic_specular = 0.0
	mesh.material_override = m
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

func _box(size: Vector3, at: Transform3D, m: Material, solid := false, alone := true) -> MeshInstance3D:
	var i: MeshInstance3D
	if not small:
		var b := BoxMesh.new()
		b.size = size
		i = MeshInstance3D.new()
		i.mesh = b
		i.material_override = m
		i.transform = at
		add_child(i)
	else:
		if alone:
			var c: Color = m.get_meta("paint")
			_boxes.append([size, at])
			_box_colours.append(c)
		var corners := PackedVector3Array()
		for k in 8:
			corners.append(at * (size * (Vector3(k & 1, k >> 1 & 1, k >> 2) - Vector3.ONE / 2)))
		_throw(corners, _track)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		_solid(shape, at, SOLID * minf(size.x, size.z))
	return i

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
		var parts: Array[MeshInstance3D] = []
		var bars := []
		var turn := Basis.looking_at(g.dir)
		var frame := func(middle: Vector3, painted: bool) -> void:
			for b: Array in [[Vector3(O.x + 2 * F, F, F), Vector3(0, (O.y + F) / 2, 0)], [Vector3(O.x + 2 * F, F, F), Vector3(0, -(O.y + F) / 2, 0)],
					[Vector3(F, O.y, F), Vector3((O.x + F) / 2, 0, 0)], [Vector3(F, O.y, F), Vector3(-(O.x + F) / 2, 0, 0)]]:
				var at := Transform3D(turn, middle + turn * b[1])
				var box := _box(b[0], at, _others if painted else _white, true, not painted)
				if painted and small:
					bars.append([b[0], at])
				elif painted:
					parts.append(box)
		frame.call(g.pos, true)
		if small:
			parts.append(_joined(bars, []))
			add_child(parts[0])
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
		_parts.append(parts)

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
		db += thing.get_meta("db") * into[thing].distance_to(out.get(thing, b))
	return minf(db, 30.0) # (some of it always finds a way)

static func _met(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary: # what, and where
	var met := {}
	var ray := PhysicsRayQueryParameters3D.create(a, b)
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
		for p: MeshInstance3D in _parts[i]:
			p.material_override = m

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
