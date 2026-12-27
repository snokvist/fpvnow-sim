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
var _turned := Vector2(0.1, 0.27)
var _spin := 0.0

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
	eye.keep_aspect = Camera3D.KEEP_HEIGHT
	eye.fov = rad_to_deg(2 * atan(room.y))
	# the propellers: where the lens has the picture's lower corners
	var to := Vector2(0.92, 0.75 * shape)
	var a := angle_at(to.length(), edge, straight)
	to = to.normalized() * sin(a)
	for u: Array in [["shape", shape], ["edge", edge], ["straight", straight], ["room", room], ["prop", Vector3(to.x, to.y, cos(a)) * 1.95]]:
		_lens.set_shader_parameter(u[0], u[1])
	osd.fit(wide, lines)

static func angle_at(r: float, edge: float, straight: float) -> float: # (as the shader has it)
	return atan(r * tan(straight * edge)) / straight

# The motors at 0 .. 1 of full speed, for dt seconds
func spin(left: float, right: float, dt: float) -> void:
	const FULL := 400.0 # turns a second
	_turned = Vector2(fmod(_turned.x + left * FULL * dt, 1.0), fmod(_turned.y + right * FULL * dt, 1.0))
	_spin = (left + right) / 2 * FULL / 1000.0 # (open for a millisecond)
	_lens.set_shader_parameter("turned", _turned)
	_lens.set_shader_parameter("swept", _spin)
