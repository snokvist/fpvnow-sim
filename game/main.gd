# SPDX-License-Identifier: GPL-2.0-only
# The game: one frame for each field of video. fpvNOW has the radio and shows the picture; this window has it small.
#   godot --path game -- [--track CODE] [--night] [--wide] [--pal | --ntsc] [--demo] [--shots FILE.png SECONDS,..] [--by-fpvnow]
#   for a small board: [--plain] [--small] [--speed]
extends Control

var s := Settings.new()
var link := FpvLink.new()
var flight := Flight.new()
var track: Track
var world: World
var race: Race
var pilot: Pilot # flies until your radio is heard
var cam: Camera
var menu := Menu.new(s)
var sound := Sounds.new()
var demo := false # ... and after

var _flown := false      # your radio was heard
var _was_reset := true
var _db := Vector2(30, 20) # the signal: straight, and thrown back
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
var _told := false
var _plain := false # (--plain: fpvNOW gets the pictures as they are: a small board has no time to make a signal and decode it)
var _speed := Speed.new() # (--speed: how fast this computer draws it)
var _ball := SphereShape3D.new()
var _ask := PhysicsShapeQueryParameters3D.new()
var _status := Label.new()
var _unseen := false # (the window: nothing is drawn in it)
var _minimised := false

func _ready() -> void:
	s.load_file()
	var a := OS.get_cmdline_user_args()
	World.small = a.has("--plain") or a.has("--small") # (--small: to see it on a PC)
	if World.small:
		Engine.physics_ticks_per_second = 5 # (nothing moves by itself: what is asked of the world is asked at once)
	cam = Camera.new(World.small)
	for i in a.size():
		match a[i]:
			"--track" when i + 1 < a.size(): s.put_once("track", Track.clean(a[i + 1]))
			"--night": s.put_once("night", true)
			"--wide": s.put_once("wide", true)
			"--ntsc": s.put_once("ntsc", true)
			"--pal": s.put_once("ntsc", false)
			"--demo": demo = true
			"--plain": _plain = true
			"--speed":
				_speed.begin.call_deferred(cam)
				_speed.on = true
				demo = true
			"--by-fpvnow" when DisplayServer.get_name() == "X11": # (fpvNOW started it, and shows the picture: no window beside it, to take the keys)
				FpvLink.withdraw(DisplayServer.window_get_native_handle(DisplayServer.DISPLAY_HANDLE), DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE))
				_unseen = true
			"--shots" when i + 2 < a.size():
				_shot_file = a[i + 1]
				for x in a[i + 2].split(","):
					_shots.append(float(x))
	_ball.radius = Flight.RADIUS
	_ask.shape = _ball
	add_child(cam)
	add_child(sound)
	_window()
	cam.osd.menu = menu
	menu.changed.connect(func(key: String) -> void:
		if key == "ntsc":
			connect_link()
		elif key == "night":
			new_track(s.v.track)
		apply())
	menu.picked.connect(func(code: String) -> void:
		new_track(code if code else Track.random_code())
		s.save_file())
	menu.start_again.connect(again)
	new_track(s.v.track)
	connect_link()
	apply()

func connect_link() -> void:
	link.start("fpvNOW Sim", s.v.ntsc, _plain)

func apply() -> void:
	cam.set_lens(s.v.fov, s.v.warp, s.v.wide, 480 if s.v.ntsc else 576)
	link.wide(s.v.wide)
	sound.volume(s.v.volume)
	_fit.ratio = 16.0 / 9.0 if s.v.wide else 4.0 / 3.0
	flight.tick = _field() / _steps_a_field()
	flight.rates = Vector3(s.v.centre, s.v.most, s.v.expo)
	flight.yaw_rates = Vector3(s.v.yaw_centre, s.v.yaw_most, s.v.yaw_expo)
	flight.wash = s.v.wash
	flight.hover_at(s.v.hover / 100.0)
	flight.breeze = s.v.wind
	world.show_line(s.v.line)

# Seconds, and the steps in it: as many in each, so that they fall alike
func _field() -> float:
	return 1001.0 / 60000.0 if s.v.ntsc else 0.02

func _steps_a_field() -> int:
	return (20 if s.v.ntsc else 24) / (2 if World.small else 1) # (1200 a second; a small board has 600, which fly the same: tests/run.gd)

func _steps_a_hit() -> int: # from one look for things in the way to the next
	return 2 if World.small else 4

func new_track(code: String) -> void:
	code = Track.clean(code)
	if code.is_empty():
		code = Track.random_code()
	if code != s.v.track:
		s.put("track", code)
	track = Track.new(code)
	if world:
		world.queue_free()
	World.night = s.v.night
	world = World.new(track)
	cam.put(world)
	world.show_line(s.v.line)
	new_race()

func new_race() -> void:
	race = Race.new(track)
	race.best = s.best.get(track.code, 0.0)
	again()

func again() -> void:
	_since = 0.0
	flight.place(track.start, track.start_dir)
	flight.wind_way = track.wind_way
	_stick = Vector4(0, 0, -1, 0)
	race.again()
	world.show_next(0)
	pilot = Pilot.new(track)

func _process(delta: float) -> void:
	# the field that has just begun sets the time: so the picture moves evenly, whatever the frames took
	var dt := delta if _shots.is_empty() and not _speed.on else 0.02
	var fields := link.wait_field() if link.is_there() else 0
	if fields > 0:
		dt = fields * _field()
	dt = minf(dt, 0.1)
	Engine.max_fps = 0 if fields > 0 or not _shots.is_empty() or _speed.on else 60
	if not _shots.is_empty() and not link.is_there(): # (only what is kept, and a few before it, is drawn)
		RenderingServer.render_loop_enabled = _t > _shots[0] - 0.1
	_fly(dt)
	_t += dt
	var tilt := deg_to_rad(s.v.tilt)
	_look_ahead()
	cam.eye.transform = Transform3D(_seen.att * Basis(Vector3.RIGHT, tilt), _seen.pos + _seen.att * Vector3(0, 0.03, -0.06))
	cam.spin(flight.motors[1], flight.motors[0] * 1.013, dt)
	if not _plain: # (there is no signal)
		_radio(dt)
	sound.fly(flight, dt)
	link.sound(sound.made(), AudioServer.get_mix_rate())
	_menu(dt)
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
	var steps := roundi(_left / flight.tick)
	_left -= steps * flight.tick
	var each := link.sticks_each(steps, flight.tick)
	for i in steps:
		_steps += 1
		var look := _steps % _steps_a_hit() == 0
		if _flown:
			_stick = Vector4(each[5 * i], each[5 * i + 1], each[5 * i + 2], each[5 * i + 3])
		elif look:
			_stick = pilot.sticks(flight, track)
			if not flight.armed:
				_stick.z = -1.0
		var was := flight.pos
		flight.step(_stick.x, _stick.y, _stick.z, _stick.w, not _flown or each[5 * i + 4] > 0.0)
		if look:
			flight.blow(flight.pos.y - track.height(flight.pos.x, flight.pos.z), _steps_a_hit() * flight.tick)
			flight.ground(track.height(flight.pos.x, flight.pos.z), track.up(flight.pos.x, flight.pos.z), _steps_a_hit() * flight.tick)
			_look_out()
		if not flight.crashed and race.step(was, flight.pos, flight.tick):
			world.show_next(race.next)
			sound.gate(race.next == 1)
			if race.next == 1 and race.lap > 1 and _flown and race.best < s.best.get(track.code, INF):
				s.best[track.code] = race.best
				s.save_file()

func _look_ahead() -> void:
	_seen.like(flight)
	if flight.crashed or flight.on_ground:
		return
	for i in _steps_a_field() / 2:
		_seen.step(_stick.x, _stick.y, _stick.z, _stick.w, flight.armed)
	_seen.pos.y = maxf(_seen.pos.y, track.height(_seen.pos.x, _seen.pos.z) + 0.05)

func _menu(dt: float) -> void:
	var r := link.sticks()
	if _flown and flight.armed:
		if menu.page:
			menu.close()
	elif r[16] > 0.0:
		menu.sticks(Vector4(r[0], r[1], r[2], r[3]), dt)
	menu.wait(dt)

# Gates, trees and flags
func _look_out() -> void:
	_ask.transform = Transform3D(Basis.IDENTITY, flight.pos)
	_ask.motion = flight.vel * flight.tick * _steps_a_hit()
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

# The signal: weaker with the distance, behind hills and trees, and where the quad's antenna, which stands up from it, points at
# the receiver. What is thrown back is weaker, but goes round most of that; the two together: native/fading.h
func _radio(dt: float) -> void:
	var p := flight.pos
	var far := maxf(3.0, p.distance_to(track.antenna)) / float(s.v.reach)
	var free := 22.0 - 20.0 * log(far / 10.0) / log(10.0)
	var hidden := track.hidden(p)
	var along := flight.att.y.dot((track.antenna - p).normalized())
	var db := free - 22.0 * hidden + 10.0 * log(maxf(0.015, 1.0 - along * along)) / log(10.0)
	var lost := World.in_the_way(cam.space(), track.antenna + Vector3(0, 0.3, 0), p)
	db -= lost
	_db = _db.lerp(Vector2(db, free - 8.0 - 10.0 * hidden - 0.3 * lost), minf(1.0, dt * 14.0))
	link.air(_db.x, _db.y, flight.vel.length())

func _write() -> void:
	var o := cam.osd
	var r := link.sticks()
	o.left = ["GATE %d/%d" % [race.next if race.next else track.gates.size(), track.gates.size()], "LAP %d" % race.lap] if race.lap else [track.code, "%d GATES" % track.gates.size()]
	o.middle = Race.clock(race.time) if race.lap else ""
	o.right = ["BEST " + Race.clock(race.best) if race.best else "", "LAST " + Race.clock(race.last) if race.last else ""]
	o.says = ""
	o.note = ""
	o.good = false
	o.how = []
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
			if r[17] == 0.0:
				o.note = "ARM: CHANNEL 5"
				o.how = [Menu.OPENS]
	else:
		o.note = "DEMO" if demo else "DEMO: SWITCH ON YOUR RADIO"
	o.queue_redraw()
	if _unseen:
		return
	_status.text = "%s.  %s%sSignal %.0f dB, %.0f thrown back, %.0f km/h, %.1f m up\nM: menu   R: start again" % [
		"fpvNOW is there" if link.is_there() else link.problem() if link.problem() else "Waiting for fpvNOW: pick Sim there",
		("Your radio is heard.  " if r[16] > 0.0 else "Your radio is not heard.  ") if link.is_there() else "",
		"A frame takes %.0f ms.  " % link.need() if link.is_there() else "", _db.x, _db.y,
		flight.vel.length() * 3.6, flight.pos.y - track.height(flight.pos.x, flight.pos.z)]

func _send() -> void:
	if not link.is_there() and not _speed.on and (_shots.is_empty() or not RenderingServer.render_loop_enabled):
		return
	# (the X server is asked, which takes its time where the cores are busy: so not each time, but at once where the last frame was not drawn)
	var ask := _sending or _minimised or Engine.get_process_frames() % 16 == 0
	if not _sending:
		_send_drawn()
	if ask:
		_minimised = not DisplayServer.window_can_draw()
	if _minimised: # (minimised, or behind others: Godot draws nothing by itself; and then this frame, not the last one)
		cam.eye.force_update_transform()
		RenderingServer.force_draw.call_deferred(false)

func _send_drawn() -> void:
	_sending = true
	await RenderingServer.frame_post_draw
	_sending = false
	var drawn := RenderingServer.texture_get_native_handle(RenderingServer.viewport_get_texture(cam.get_viewport_rid()))
	if _speed.on or (_plain and _shots.is_empty()): # (it stays with the graphics chip: to fetch it takes a small board longer than a field)
		if not link.give(drawn, cam.size, _speed.on) and not (_speed.on and link.texture(drawn, cam.size)) and not _told: # (--speed on a PC: fetched, as it is there)
			_told = true
			printerr("The pictures cannot be given to fpvNOW: ", link.give_problem())
		if _speed.on and not _speed.drawn():
			get_tree().quit()
		return
	if _shots.is_empty() and link.texture(drawn, cam.size):
		return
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
	if not e.is_pressed() or (not (_flown and flight.armed) and menu.key(e)):
		return
	if (e as InputEventKey).keycode == KEY_R and not e.is_echo():
		again()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		menu.save()

# The picture, and a line under it. All there is to set is in the picture itself (menu.gd)
func _window() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() == "offscreen":
		_unseen = true
		get_window().size = Vector2i(16, 16)
	box.visible = not _unseen
	add_child(box)
	_fit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var screen := TextureRect.new()
	screen.texture = cam.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fit.add_child(screen)
	box.add_child(_fit)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
