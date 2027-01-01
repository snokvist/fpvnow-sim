# SPDX-License-Identifier: GPL-2.0-only
# The quad's camera: the world drawn straight and wide enough, then through the lens (lens.gdshader) into a frame of analog video,
# 720 across whatever its shape; the OSD on top.
class_name Camera
extends SubViewport

var eye := Camera3D.new()
var osd: Osd
var _world := SubViewport.new()
var _glass := TextureRect.new()
var _lens := ShaderMaterial.new()
var _cover := MeshInstance3D.new()
var _covered := [] # (what it was made for)
var _turned := Vector2(0.1, 0.27)

func _init() -> void:
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	disable_3d = true
	_world.own_world_3d = true
	_world.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_world.msaa_3d = Viewport.MSAA_2X
	_world.positional_shadow_atlas_size = 0
	eye.near = 0.05
	eye.far = 700.0
	_world.add_child(eye)
	var m := ShaderMaterial.new()
	m.shader = preload("res://cover.gdshader")
	m.render_priority = Material.RENDER_PRIORITY_MIN # (before all else)
	_cover.material_override = m
	_cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cover.custom_aabb = AABB(Vector3(-1, -1, -1) * 1e4, Vector3(1, 1, 1) * 2e4) # (always there)
	eye.add_child(_cover)
	add_child(_world) # (inside: drawn before this one)
	_lens.shader = preload("res://lens.gdshader")
	_glass.material = _lens
	_glass.texture = _world.get_texture()
	_glass.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(_glass)
	osd = Osd.new()
	add_child(osd)

func put(w: World) -> void:
	_world.add_child(w)

func space() -> PhysicsDirectSpaceState3D:
	return _world.find_world_3d().direct_space_state

# fov: degrees across. warp: 0 (straight) .. 1 (fisheye). lines: 576 or 480
func set_lens(fov: float, warp: float, wide: bool, lines: int) -> void:
	size = Vector2i(720, lines)
	_glass.size = size
	var shape := 9.0 / 16.0 if wide else 0.75
	var edge := deg_to_rad(fov) / 2
	var straight := maxf(1.0 - warp, 0.05)
	# how far off the straight picture has to go: its corners are bent in the most
	var room := Vector2.ZERO
	for p: Vector2 in [Vector2(1, 0), Vector2(0, shape), Vector2(1, shape)]:
		var angle := minf(angle_at(p.length(), edge, straight), 1.45)
		room = room.max(p.normalized() * tan(angle))
	_world.size = Vector2i(Vector2(minf(1920.0, 760.0 * room.x / (straight * edge / tan(straight * edge))), 0))
	_world.size.y = roundi(_world.size.x * room.y / room.x)
	_cover_up(edge, straight, shape, room)
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.fov = rad_to_deg(2 * atan(room.y))
	# the propellers: where the lens has the picture's lower corners
	var to := Vector2(0.90, shape - 0.24)
	var a := angle_at(to.length(), edge, straight)
	to = to.normalized() * sin(a)
	for u: Array in [["shape", shape], ["edge", edge], ["straight", straight], ["room", room], ["prop", Vector3(to.x, to.y, cos(a)) * 1.95]]:
		_lens.set_shader_parameter(u[0], u[1])
	osd.fit(wide, lines)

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

# For --speed: less and less to draw. What there is now (-1), or "" when there is no such kind
func lighter(kind: int) -> String:
	match kind:
		1: _world.msaa_3d = Viewport.MSAA_DISABLED
		2: _world.scaling_3d_scale = 0.75
		3: _world.scaling_3d_scale = 0.5
		-1: pass
		_: return ""
	return "%d x %d at %.0f %%, %s" % [_world.size.x, _world.size.y, 100 * _world.scaling_3d_scale, "smoothed edges" if _world.msaa_3d else "plain edges"]
