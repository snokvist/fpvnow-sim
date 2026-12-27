# SPDX-License-Identifier: GPL-2.0-only
# The game: one frame for each field of video. fpvNOW has the radio and shows the picture; this window has it small, and the settings.
#   godot --path game -- [--track CODE] [--wide] [--ntsc] [--demo] [--shots FILE.png SECONDS,..]
extends Control

const STEPS_A_HIT := 4 # (steps of 1 ms from one look for things in the way to the next)
const AHEAD := 10      # steps: half a field (see _seen)

var s := Settings.new()
var link := FpvLink.new()
var flight := Flight.new()
var track: Track
var world: World
var race: Race
var pilot: Pilot # flies until your radio is heard
var cam := Camera.new()
var demo := false # ... and after

var _flown := false      # your radio was heard
var _was_reset := true
var _db := Vector2(40, 40)
var _t := 0.0
var _since := 0.0        # ... it was put at the start
var _left := 0.0         # of the time, not yet flown: under a step
var _steps := 0
var _sending := false
var _stick := Vector4(0, 0, -1, 0) # in the last step
var _seen := Flight.new() # what the camera shows: a little later than `flight`, by the newest stick. Each step has the stick of its own time, half a field old in the middle: that is made good so
var _fit := AspectRatioContainer.new()
var _shots: Array[float] = []
var _shot_file := ""
var _ball := SphereShape3D.new()
var _ask := PhysicsShapeQueryParameters3D.new()
var _status := Label.new()
var _code := LineEdit.new()

func _ready() -> void:
	s.load_file()
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		match a[i]:
			"--track": s.v.track = Track.clean(a[i + 1])
			"--wide": s.v.wide = true
			"--ntsc": s.v.ntsc = true
			"--demo": demo = true
			"--shots":
				_shot_file = a[i + 1]
				for x in a[i + 2].split(","):
					_shots.append(float(x))
	_ball.radius = Flight.RADIUS
	_ask.shape = _ball
	add_child(cam)
	_panel()
	new_track(s.v.track)
	connect_link()
	apply()

func connect_link() -> void:
	link.start("fpvNOW Sim", s.v.ntsc)

func apply() -> void:
	cam.set_lens(s.v.fov, s.v.warp, s.v.wide, 480 if s.v.ntsc else 576)
	link.wide(s.v.wide)
	_fit.ratio = 16.0 / 9.0 if s.v.wide else 4.0 / 3.0
	flight.rates = Vector3(s.v.centre, s.v.most, s.v.expo)
	flight.yaw_rates = Vector3(s.v.yaw_centre, s.v.yaw_most, s.v.yaw_expo)

func new_track(code: String) -> void:
	code = Track.clean(code)
	if code.is_empty():
		code = Track.random_code()
	s.v.track = code
	_code.text = code
	track = Track.new(code)
	if world:
		world.queue_free()
	world = World.new(track)
	cam.put(world)
	new_race()

func new_race() -> void:
	race = Race.new(track)
	race.best = s.best.get(track.code, 0.0)
	again()

func again() -> void:
	_since = 0.0
	flight.place(track.start, track.start_dir)
	_stick = Vector4(0, 0, -1, 0)
	race.again()
	world.show_next(0)
	pilot = Pilot.new(track)

func _process(delta: float) -> void:
	# the field that has just begun sets the time: so the picture moves evenly, whatever the frames took
	var dt := delta if _shots.is_empty() else 0.02
	var fields := link.wait_field() if link.is_there() else 0
	if fields > 0:
		dt = fields * (1001.0 / 60000.0 if s.v.ntsc else 0.02)
	dt = minf(dt, 0.1)
	Engine.max_fps = 0 if fields > 0 or not _shots.is_empty() else 60
	if not _shots.is_empty() and not link.is_there(): # (only what is kept, and a few before it, is drawn)
		RenderingServer.render_loop_enabled = _t > _shots[0] - 0.1
	_fly(dt)
	_t += dt
	var tilt := deg_to_rad(s.v.tilt)
	_look_ahead()
	cam.eye.transform = Transform3D(_seen.att * Basis(Vector3.RIGHT, tilt), _seen.pos + _seen.att * Vector3(0, 0.03, -0.06))
	cam.spin(flight.motors[1], flight.motors[0] * 1.013, dt)
	_radio(dt)
	_write()
	_send()

func _fly(dt: float) -> void:
	var r := link.sticks()
	var heard := r[16] > 0.0
	if heard and not _flown and not demo:
		_flown = true
		new_race() # (the demo's laps are not yours)
	if _flown and heard:
		var now := r[int(s.v.reset_channel) - 1] > 0.3
		if now and not _was_reset:
			again()
		_was_reset = now
	if not _flown:
		if flight.crashed or (_since > 5.0 and flight.on_ground and flight.vel.length() < 0.1 and flight.armed):
			again()
	_since += dt
	_left += dt
	var steps := roundi(_left / Flight.DT)
	_left -= steps * Flight.DT
	var each := link.sticks_each(steps)
	for i in steps:
		_steps += 1
		var look := _steps % STEPS_A_HIT == 0
		if _flown:
			_stick = Vector4(each[5 * i], each[5 * i + 1], each[5 * i + 2], each[5 * i + 3])
		elif look:
			_stick = pilot.sticks(flight, track)
			if not flight.armed:
				_stick.z = -1.0
		var was := flight.pos
		flight.step(_stick.x, _stick.y, _stick.z, _stick.w, not _flown or each[5 * i + 4] > 0.0)
		if look:
			flight.ground(track.height(flight.pos.x, flight.pos.z), track.up(flight.pos.x, flight.pos.z), STEPS_A_HIT * Flight.DT)
			_look_out()
		if not flight.crashed and race.step(was, flight.pos, Flight.DT):
			world.show_next(race.next)
			if race.next == 1 and race.lap > 1 and _flown and race.best < s.best.get(track.code, INF):
				s.best[track.code] = race.best
				s.save_file()

func _look_ahead() -> void:
	_seen.like(flight)
	if flight.crashed or flight.on_ground:
		return
	for i in AHEAD:
		_seen.step(_stick.x, _stick.y, _stick.z, _stick.w, flight.armed)
	_seen.pos.y = maxf(_seen.pos.y, track.height(_seen.pos.x, _seen.pos.z) + 0.05)

# Gates, trees and flags
func _look_out() -> void:
	_ask.transform = Transform3D(Basis.IDENTITY, flight.pos)
	_ask.motion = flight.vel * Flight.DT * STEPS_A_HIT
	var space := cam.space()
	var far := space.cast_motion(_ask)[1]
	if far < 1.0: # (just into it: further, and it might be nearer to the other side)
		_ask.transform.origin += _ask.motion * minf(1.0, far + 0.02)
	_ask.motion = Vector3.ZERO
	var h := space.get_rest_info(_ask)
	if h.is_empty():
		return
	# out of it again: the cast does not see what the ball is in already
	var at := _ask.transform.origin
	flight.pos = at + h.normal * maxf(0.0, Flight.RADIUS - (at - h.point).dot(h.normal))
	flight.hit(h.point, h.normal)

# The signal at the two antennas: weaker with the distance, behind hills and trees, and uneven from place to place
func _radio(dt: float) -> void:
	var p := flight.pos
	var far := maxf(3.0, p.distance_to(track.antenna)) / float(s.v.range)
	var db := 40.0 - 20.0 * log(far / 10.0) / log(10.0) - 22.0 * track.hidden(p)
	var ray := PhysicsRayQueryParameters3D.create(track.antenna + Vector3(0, 0.3, 0), p)
	if not cam.space().intersect_ray(ray).is_empty():
		db -= 7.0
	var to := Vector2(db + 4.0 * sin(p.x * 1.9) * sin(p.z * 2.3 + p.y), db + 4.0 * sin(p.x * 2.2 + 1.0) * sin(p.z * 1.7 - p.y * 1.3))
	_db = _db.lerp(to, minf(1.0, dt * 14.0))
	link.signal_db(_db.x, _db.y)

func _write() -> void:
	var o := cam.osd
	var r := link.sticks()
	o.left = ["GATE %d/%d" % [race.next if race.next else track.gates.size(), track.gates.size()], "LAP %d" % race.lap] if race.lap else [track.code, "%d GATES" % track.gates.size()]
	o.middle = Race.clock(race.time) if race.lap else ""
	o.right = ["BEST " + Race.clock(race.best) if race.best else "", "LAST " + Race.clock(race.last) if race.last else ""]
	o.says = ""
	o.note = ""
	o.good = false
	if _flown:
		if r[16] == 0.0:
			o.says = "NO RADIO"
		elif flight.crashed:
			o.says = "CRASHED"
			o.note = "RESET: CHANNEL %d" % s.v.reset_channel
		elif race.missed > 0.0:
			o.says = "MISSED GATE"
		elif race.just > 0.0:
			o.says = Race.clock(race.last)
			o.good = race.last == race.best
			o.note = "BEST LAP" if o.good else "+%.2f" % (race.last - race.best)
		elif not flight.armed:
			o.says = "THROTTLE DOWN" if r[17] > 0.0 else "DISARMED"
			o.note = "" if r[17] > 0.0 else "ARM: CHANNEL 5"
	else:
		o.note = "DEMO" if demo else "DEMO: SWITCH ON YOUR RADIO"
	o.queue_redraw()
	_status.text = "%s\n%s\n\nSignal %.0f and %.0f dB\n%.0f km/h, %.1f m up\n%s" % [
		"fpvNOW is there" if link.is_there() else link.problem() if link.problem() else "Waiting for fpvNOW: pick Sim there",
		"Your radio is heard" if r[16] > 0.0 else "Your radio is not heard" if link.is_there() else "", _db.x, _db.y,
		flight.vel.length() * 3.6, flight.pos.y - track.height(flight.pos.x, flight.pos.z),
		"A frame takes %.0f ms" % link.need() if link.is_there() else ""]

func _send() -> void:
	if not link.is_there() and (_shots.is_empty() or not RenderingServer.render_loop_enabled):
		return
	if not _sending:
		_send_drawn()
	if not DisplayServer.window_can_draw(): # (minimised, or behind others: Godot draws nothing by itself; and then this frame, not the last one)
		cam.eye.force_update_transform()
		RenderingServer.force_draw.call_deferred(false)

func _send_drawn() -> void:
	_sending = true
	await RenderingServer.frame_post_draw
	_sending = false
	var i := cam.get_texture().get_image()
	if i == null:
		return
	i.convert(Image.FORMAT_RGBA8)
	link.picture(i)
	if not _shots.is_empty() and _t >= _shots[0]:
		i.save_png(_shot_file.get_basename() + "-%.0f.png" % _shots.pop_front())
		if _shots.is_empty():
			get_tree().quit()

func _unhandled_key_input(e: InputEvent) -> void:
	if e.is_pressed() and not e.is_echo() and (e as InputEventKey).keycode == KEY_R:
		again()

# The window: the picture, and beside it what can be set
func _panel() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(row)
	_fit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var screen := TextureRect.new()
	screen.texture = cam.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fit.add_child(screen)
	row.add_child(_fit)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 300
	box.add_theme_constant_override("separation", 6)
	row.add_child(box)

	var line := func(words: String, c: Control) -> void:
		var h := HBoxContainer.new()
		var l := Label.new()
		l.text = words
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.custom_minimum_size.x = 130
		h.add_child(l)
		h.add_child(c)
		box.add_child(h)
	var number := func(words: String, key: String, low: float, high: float, step: float) -> void:
		var n := SpinBox.new()
		n.min_value = low
		n.max_value = high
		n.step = step
		n.value = s.v[key]
		n.value_changed.connect(func(x: float) -> void:
			s.v[key] = int(x) if s.v[key] is int else x
			apply()
			s.save_file())
		line.call(words, n)
	var choice := func(words: String, key: String, names: Array, done: Callable) -> void:
		var b := OptionButton.new()
		for n: String in names:
			b.add_item(n)
		b.selected = 1 if s.v[key] else 0
		b.item_selected.connect(func(i: int) -> void:
			s.v[key] = i == 1
			done.call()
			s.save_file())
		line.call(words, b)

	_code.max_length = 12
	_code.text_submitted.connect(func(x: String) -> void:
		_code.release_focus()
		new_track(x)
		s.save_file())
	line.call("Track", _code)
	var other := Button.new()
	other.text = "Another track"
	other.focus_mode = Control.FOCUS_NONE
	other.pressed.connect(func() -> void:
		new_track(Track.random_code())
		s.save_file())
	box.add_child(other)
	choice.call("Camera", "wide", ["4:3", "16:9"], apply)
	choice.call("Video", "ntsc", ["PAL", "NTSC"], func() -> void:
		connect_link()
		apply())
	number.call("Lens, degrees", "fov", 80, 150, 1)
	number.call("Warp", "warp", 0, 1, 0.05)
	number.call("Camera angle", "tilt", 0, 60, 1)
	number.call("Rates: centre", "centre", 10, 500, 5)
	number.call("Rates: most", "most", 100, 1500, 10)
	number.call("Rates: expo", "expo", 0, 1, 0.01)
	number.call("Yaw: centre", "yaw_centre", 10, 500, 5)
	number.call("Yaw: most", "yaw_most", 100, 1500, 10)
	number.call("Yaw: expo", "yaw_expo", 0, 1, 0.01)
	number.call("Reset on channel", "reset_channel", 6, 16, 1)
	number.call("Signal range", "range", 0.2, 5, 0.1)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
