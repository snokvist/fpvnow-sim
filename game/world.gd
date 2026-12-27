# SPDX-License-Identifier: GPL-2.0-only
# A track as it is seen and flown into: the field, its gates, trees and flags. Few triangles and flat colours: analog video shows
# no more, and the Deck decodes beside it.
class_name World
extends Node3D

var _parts: Array[Array] = [] # each gate's meshes
var _next := _paint(Color(1.0, 0.36, 0.05), 1.3)
var _after := _paint(Color(1.0, 0.80, 0.25), 0.25)
var _others := _paint(Color(0.16, 0.30, 0.62))
var _white := _paint(Color(0.92, 0.92, 0.94))
var _dark := _paint(Color(0.07, 0.07, 0.09))

static func _paint(c: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	m.metallic_specular = 0.1
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow * 0.5
	return m

func _init(t: Track) -> void:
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

func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(35), 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 90.0
	add_child(sun)
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.22, 0.42, 0.78)
	sky.sky_horizon_color = Color(0.72, 0.80, 0.88)
	sky.ground_horizon_color = Color(0.60, 0.68, 0.66)
	sky.ground_bottom_color = Color(0.25, 0.3, 0.22)
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.70, 0.80)
	e.ambient_light_energy = 0.7
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED # (nothing here shines)
	e.fog_enabled = true
	e.fog_light_color = Color(0.72, 0.80, 0.88)
	e.fog_density = 0.0016
	e.fog_sky_affect = 0.0
	var w := WorldEnvironment.new()
	w.environment = e
	add_child(w)

func _field(t: Track) -> void:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(-1) # (flat)
	for j in Track.SIDE - 1:
		for i in Track.SIDE - 1:
			var p: Array[Vector3] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				p.append(Vector3((i + c.x) * Track.CELL - Track.HALF, t.corner(i + c.x, j + c.y), (j + c.y) * Track.CELL - Track.HALF))
			for tri: Array in [[0, 1, 2], [1, 3, 2]]:
				# mown stripes to tell the speed by, and no two patches alike
				var tint := 0.5 + 0.5 * sin(i * 12.9898 + j * 78.233 + tri[1] * 3.1)
				var stripe := 0.045 if (i + j) % 2 == 0 else 0.0
				s.set_color(Color(0.20 + 0.04 * tint + stripe, 0.32 + 0.05 * tint + stripe, 0.12 + 0.02 * tint + stripe * 0.5))
				for k: int in tri:
					s.add_vertex(p[k])
	s.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.metallic_specular = 0.0
	var mesh := MeshInstance3D.new()
	mesh.mesh = s.commit()
	mesh.material_override = m
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

func _box(size: Vector3, at: Transform3D, m: Material, solid := false) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var i := MeshInstance3D.new()
	i.mesh = b
	i.material_override = m
	i.transform = at
	add_child(i)
	if solid:
		var shape := BoxShape3D.new()
		shape.size = size
		_solid(shape, at)
	return i

func _solid(shape: Shape3D, at: Transform3D) -> void:
	var c := CollisionShape3D.new()
	c.shape = shape
	var b := StaticBody3D.new()
	b.add_child(c)
	b.transform = at
	add_child(b)

func _gates(t: Track) -> void:
	const F := Track.FRAME
	const O := Track.OPEN
	for i in t.gates.size():
		var g := t.gates[i]
		var parts: Array[MeshInstance3D] = []
		var turn := Basis.looking_at(g.dir)
		var frame := func(middle: Vector3, painted: bool) -> void:
			for b: Array in [[Vector3(O.x + 2 * F, F, F), Vector3(0, (O.y + F) / 2, 0)], [Vector3(O.x + 2 * F, F, F), Vector3(0, -(O.y + F) / 2, 0)],
					[Vector3(F, O.y, F), Vector3((O.x + F) / 2, 0, 0)], [Vector3(F, O.y, F), Vector3(-(O.x + F) / 2, 0, 0)]]:
				var box := _box(b[0], Transform3D(turn, middle + turn * b[1]), _others if painted else _white, true)
				if painted:
					parts.append(box)
		frame.call(g.pos, true)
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

func show_next(next: int) -> void:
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
		add_child(m)
	var points := crown.create_convex_shape().points
	for i in t.trees.size():
		var h := t.tree_heights[i]
		var cone := ConvexPolygonShape3D.new()
		cone.points = Transform3D(Basis.from_scale(Vector3.ONE * h), Vector3.ZERO) * points
		_solid(cone, Transform3D(Basis(Vector3.UP, i * 1.7), t.trees[i] + Vector3(0, h * 0.6, 0)))
		var stem := CylinderShape3D.new()
		stem.radius = 0.04 * h
		stem.height = 0.3 * h
		_solid(stem, Transform3D(Basis.IDENTITY, t.trees[i] + Vector3(0, h * 0.1, 0)))
