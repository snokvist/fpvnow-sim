# SPDX-License-Identifier: GPL-2.0-only
# The quad's camera: the world drawn straight and wide enough, then through the lens (lens.gdshader) into a frame of analog video,
# 720 across whatever its shape; the OSD on top.
# The motors and arms never move: they are drawn once. For a small board (small) the same picture is made with less: the lens is a grid whose corners
# know where it looks, and the propellers are drawn only where they are.
class_name Camera
extends SubViewport

var eye := Camera3D.new()
var osd: Osd
var _world := SubViewport.new()
var small := false # (before it is made: _init's)
var _glass: TextureRect
var _bent: MeshInstance2D # small: the lens
var _still_on: TextureRect
var _blades: MeshInstance2D
var _still := SubViewport.new() # the motors and arms
var _still_from := ColorRect.new()
var _still_as := ShaderMaterial.new()
var _lens := ShaderMaterial.new() # small: the propellers only
var _cover := MeshInstance3D.new()
var _covered := [] # (what it was made for)
var _turned := Vector2(0.1, 0.27)
var wide_most := 1920.0 # of the straight picture, pixels
const SMALL_MOST := 1000 # ... on a small board: from some 1010 on the same picture takes a Mali-G52 three times as long, 27 ms in place of 8
var _full := Vector2()

func _init(for_small := false) -> void:
	small = for_small
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	disable_3d = true
	_world.own_world_3d = true
	_world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_world.msaa_3d = Viewport.MSAA_2X
	_world.positional_shadow_atlas_size = 0
	eye.near = 0.05
	eye.far = 700.0
	_world.add_child(eye)
	if not small: # (there a pixel costs next to nothing, and the cover's triangles more than it saves)
		var m := ShaderMaterial.new()
		m.shader = preload("res://cover.gdshader")
		m.render_priority = Material.RENDER_PRIORITY_MIN # (before all else)
		_cover.material_override = m
		_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cover.custom_aabb = AABB(Vector3(-1, -1, -1) * 1e4, Vector3(1, 1, 1) * 2e4) # (always there)
		eye.add_child(_cover)
	else:
		_cover.free()
	add_child(_world) # (inside: drawn before this one)
	_still.disable_3d = true
	_still.transparent_bg = true
	_still_as.shader = preload("res://lens_still.gdshader")
	_still_from.material = _still_as
	_still.add_child(_still_from)
	add_child(_still)
	if small:
		_small_lens()
	else:
		_lens.shader = preload("res://lens.gdshader")
		_lens.set_shader_parameter("still", _still.get_texture())
		_glass = TextureRect.new()
		_glass.material = _lens
		_glass.texture = _world.get_texture()
		_glass.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		add_child(_glass)
	osd = Osd.new()
	if small:
		osd.material = _plain()
	add_child(osd)

func _small_lens() -> void:
	_world.msaa_3d = Viewport.MSAA_DISABLED
	_bent = MeshInstance2D.new()
	_bent.texture = _world.get_texture()
	_bent.material = _plain() # (without it Godot draws it with all of its lamps: 200 of a Mali's cycles a pixel in place of 2)
	add_child(_bent)
	_still_on = TextureRect.new()
	_still_on.texture = _still.get_texture()
	var over := CanvasItemMaterial.new()
	over.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	over.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_still_on.material = over
	add_child(_still_on)
	_lens.shader = preload("res://lens_blades.gdshader")
	_blades = MeshInstance2D.new()
	_blades.material = _lens
	add_child(_blades)

static func _plain() -> CanvasItemMaterial:
	var m := CanvasItemMaterial.new()
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return m

func put(w: World) -> void:
	_world.add_child(w)

func space() -> PhysicsDirectSpaceState3D:
	return _world.find_world_3d().direct_space_state

# fov: degrees across. warp: 0 (straight) .. 1 (fisheye). lines: 576 or 480
func set_lens(fov: float, warp: float, wide: bool, lines: int) -> void:
	size = Vector2i(720, lines)
	if not small:
		_glass.size = size
	var shape := 9.0 / 16.0 if wide else 0.75
	var edge := deg_to_rad(fov) / 2
	var straight := maxf(1.0 - warp, 0.05)
	# how far off the straight picture has to go: its corners are bent in the most
	var room := Vector2.ZERO
	# (the corners alone take a third of it: there the last 3 % of the way out are drawn out of what is next to them, about 15 pixels)
	var far := 1.45
	if not small:
		far = clampf(angle_at(0.967 * Vector2(1, shape).length(), edge, straight), minf(edge, 1.45), 1.45)
	var whole := 0.0 # (how far it would go with them: as sharp as then)
	for p: Vector2 in [Vector2(1, 0), Vector2(0, shape), Vector2(1, shape)]:
		var angle := angle_at(p.length(), edge, straight)
		room = room.max(p.normalized() * tan(minf(angle, far)))
		whole = maxf(whole, p.normalized().x * tan(minf(angle, 1.45)))
	_world.size = Vector2i(Vector2(minf(wide_most * room.x / whole, (266.0 if small else 760.0) * room.x / (straight * edge / tan(straight * edge))), 0))
	if small:
		_world.size.x = mini(_world.size.x, SMALL_MOST)
	_world.size.y = roundi(_world.size.x * room.y / room.x)
	if not small:
		_cover_up(edge, straight, shape, room)
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.fov = rad_to_deg(2 * atan(room.y))
	# the propellers: where the lens has the picture's lower corners
	var to := Vector2(0.90, shape - 0.24)
	var a := angle_at(to.length(), edge, straight)
	to = to.normalized() * sin(a)
	for u: Array in [["shape", shape], ["edge", edge], ["straight", straight], ["room", room], ["far", far], ["lit", 0.3 if World.night else 1.0], ["prop", Vector3(to.x, to.y, cos(a)) * 1.95]]:
		_lens.set_shader_parameter(u[0], u[1])
		_still_as.set_shader_parameter(u[0], u[1])
	_still.size = size
	_still_from.size = size
	_still.render_target_update_mode = SubViewport.UPDATE_ONCE
	if small:
		_bend(edge, straight, shape, room, Vector3(to.x, to.y, cos(a)) * 1.95)
	osd.fit(wide, lines)

# (few squares: for each tile of 16 x 16 pixels the graphics chip goes through all the triangles near it. 48 x 36 took 2 ms more, and these are mostly off
# by less than a pixel)
func _bend(edge: float, straight: float, shape: float, room: Vector2, prop: Vector3) -> void:
	_bent.mesh = _grid(Vector2i(28, 21), func(p: Vector2) -> Vector2:
			p *= Vector2(1.0, shape)
			return Vector2(0.5, 0.5) + 0.5 * p.normalized() * tan(minf(angle_at(p.length(), edge, straight), 1.45)) / room,
		func(p: Vector2) -> float: return 1.0 - 0.28 * pow((p * Vector2(1.0, shape)).length() / Vector2(1.0, shape).length(), 3.0))
	const LEAN := 0.17 # (lens.gdshaderinc's)
	var up := Vector3(0, -cos(LEAN), sin(LEAN))
	_blades.mesh = _grid(Vector2i(20, 16), func(p: Vector2) -> Vector2: return (p + Vector2.ONE) / 2, func(_p: Vector2) -> float: return 1.0,
		func(p: Vector2) -> bool:
			p *= Vector2(1.0, shape)
			var angle := angle_at(p.length(), edge, straight)
			var way := p.normalized() * sin(angle)
			var ray := Vector3(absf(way.x), way.y, cos(angle))
			var down := ray.dot(up)
			return down < -1e-3 and (ray * (prop.dot(up) / down) - prop).length() < 1.25)

# The picture in squares; p: their corners, -1 .. 1 both ways. looks: where each one looks (0 .. 1), light: how bright, wanted: is anything to be
# seen there
func _grid(n: Vector2i, looks: Callable, light: Callable, wanted := Callable()) -> ArrayMesh:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var is_wanted: Array[bool] = []
	for y in n.y + 1:
		for x in n.x + 1:
			var at := Vector2(x, y) / Vector2(n)
			var p := at * 2.0 - Vector2.ONE
			v.append(at * Vector2(size))
			uv.append(looks.call(p))
			var l: float = light.call(p)
			c.append(Color(l, l, l))
			is_wanted.append(wanted.is_null() or wanted.call(p))
	var i := PackedInt32Array()
	var at_last := {} # (a corner that nothing uses is left out: each costs as much as many pixels)
	for y in n.y:
		for x in n.x:
			var k := y * (n.x + 1) + x
			if is_wanted[k] or is_wanted[k + 1] or is_wanted[k + n.x + 1] or is_wanted[k + n.x + 2]:
				for j: int in [k, k + 1, k + n.x + 2, k, k + n.x + 2, k + n.x + 1]:
					if not at_last.has(j):
						at_last[j] = at_last.size()
					i.append(at_last[j])
	var m := ArrayMesh.new()
	if i.is_empty():
		return m
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector2Array(at_last.keys().map(func(j: int) -> Vector2: return v[j]))
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array(at_last.keys().map(func(j: int) -> Vector2: return uv[j]))
	a[Mesh.ARRAY_COLOR] = PackedColorArray(at_last.keys().map(func(j: int) -> Color: return c[j]))
	a[Mesh.ARRAY_INDEX] = i
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

# The lens looks at about half of the straight picture: a cushion, its corners drawn out. The rest is covered before anything is
# drawn, in squares, so that no pixel there costs anything
func _cover_up(edge: float, straight: float, shape: float, room: Vector2) -> void:
	if _covered == [edge, straight, shape, room]: # (another setting was changed)
		return
	_covered = [edge, straight, shape, room]
	const N := Vector2i(96, 72)
	var seen := func(x: int, y: int) -> bool: # (a corner of a square, or nearly: the other way round of angle_at)
		var to := (Vector2(x, y) / Vector2(N) * 2.0 - Vector2.ONE) * room
		var p := to.normalized() * tan(straight * atan(to.length())) / tan(straight * edge)
		return absf(p.x) < 1.03 and absf(p.y) < 1.03 * shape
	var rim := 1 if angle_at(Vector2(1, shape).length(), edge, straight) > 1.45 else 0 # (the widest see past the picture: its rim, drawn out)
	var v := PackedVector3Array()
	for y in range(rim, N.y - rim):
		var from := -1
		for x in range(rim, N.x - rim + 1):
			var free: bool = x < N.x - rim and not (seen.call(x, y) or seen.call(x + 1, y) or seen.call(x, y + 1) or seen.call(x + 1, y + 1))
			if free and from < 0:
				from = x
			elif not free and from >= 0:
				for q: Vector2 in [Vector2(from, y), Vector2(x, y), Vector2(x, y + 1), Vector2(from, y), Vector2(x, y + 1), Vector2(from, y + 1)]:
					q = q / Vector2(N) * 2.0 - Vector2.ONE
					v.append(Vector3(q.x, q.y, 0))
				from = -1
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	if v:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_cover.mesh = m

static func angle_at(r: float, edge: float, straight: float) -> float: # (as the shader has it)
	return atan(r * tan(straight * edge)) / straight

# The motors at 0 .. 1 of full speed, for dt seconds
func spin(left: float, right: float, dt: float) -> void:
	const FULL := 400.0 # turns a second
	_turned = Vector2(fmod(_turned.x + left * FULL * dt, 1.0), fmod(_turned.y + right * FULL * dt, 1.0))
	_lens.set_shader_parameter("turned", _turned)
	_lens.set_shader_parameter("swept", (left + right) / 2 * FULL / 1000.0) # (open for a millisecond)

# For --speed: what it draws now (kind -1), or that with more or less; "": there is no such kind
func lighter(kind: int) -> String:
	var w: World = _world.get_children().filter(func(n: Node) -> bool: return n is World)[0]
	if not small and kind > 0:
		return ""
	if kind == -1:
		_full = _world.size
	match kind:
		1: _world.size = Vector2i(_full * 1.25)
		2: _world.size = Vector2i(_full * 0.75)
		3:
			_world.size = Vector2i(_full)
			_world.msaa_3d = Viewport.MSAA_2X
		4:
			_world.msaa_3d = Viewport.MSAA_DISABLED
			_blades.hide()
		5: _still_on.hide()
		6: osd.hide()
		7: w.show_part("Trees", false)
		8: w.show_part("Sky", false)
		9: w.show_part("Field", false)
		10: w.hide()
		11: _bent.hide()
		12: return ""
	return ["as it is on a PC" if not small else "small", "the world 1.25 times as wide", "... 0.75 times", "as at first, smoothed edges", "as at first, without the propellers", "... nor motors and arms",
		"... nor text", "... nor trees", "... nor sky", "... nor field", "... nor anything", "... nor the lens"][maxi(kind, 0)] + " (%d x %d)" % [_world.size.x, _world.size.y]
