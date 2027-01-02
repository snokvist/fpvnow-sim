# SPDX-License-Identifier: GPL-2.0-only
# godot --headless --path game --script tests/run.gd
extends SceneTree

var failed := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
		print("FAIL ", what)

func _initialize() -> void:
	_flight()
	_weight()
	_wind()
	_race()
	_tracks()
	_pilot()
	await _world()
	_night()
	_ground()
	_settings()
	_menu()
	await _sound()
	await _game()
	print("ok" if failed == 0 else "%d failed" % failed)
	quit(1 if failed else 0)

func _ms(x: int) -> int: # in steps
	return x * Flight.HZ / 1000

func _flight() -> void:
	var f := Flight.new()
	f.place(Vector3(0, 100, 0), Vector3.FORWARD)
	f.step(0, 0, 0.5, 0, true)
	check(not f.armed, "armed with the throttle up: it waits")
	f.step(0, 0, -1, 0, true)
	check(f.armed, "armed")
	# where it hovers, and that it stays level
	var low := -1.0
	var high := 1.0
	for i in 20:
		var mid := (low + high) / 2
		var g := Flight.new()
		g.place(Vector3.ZERO, Vector3.FORWARD)
		g.step(0, 0, -1, 0, true)
		for k in _ms(300):
			g.step(0, 0, mid, 0, true)
		var was := g.vel.y
		g.step(0, 0, mid, 0, true)
		if g.vel.y > was: high = mid
		else: low = mid
	var hover := (low + 1) / 2
	check(hover > 0.2 and hover < 0.4, "hover at %.2f" % hover)
	# full roll to the right: 670 degrees a second soon, little over it, and right is right
	var most := 0.0
	var at := 0
	for i in _ms(400):
		f.step(1, 0, low, 0, true)
		most = maxf(most, -f.omega.z)
		if at == 0 and -f.omega.z > 0.63 * deg_to_rad(670): at = i * 1000 / Flight.HZ
	print("roll: 63 %% after %d ms, at most %.0f of 670 deg/s, then %.0f; hover at %.2f" % [at, rad_to_deg(most), rad_to_deg(-f.omega.z), hover])
	check(at < 40 and most < deg_to_rad(710) and absf(-f.omega.z - deg_to_rad(670)) < 0.05, "roll")
	# a small board takes half as many steps (main.gd): it has to fly the same
	var turned: Array[float] = []
	for hz: int in [Flight.HZ, Flight.HZ / 2]:
		var g := Flight.new()
		g.tick = 1.0 / hz
		g.place(Vector3(0, 100, 0), Vector3.FORWARD)
		g.step(0, 0, -1, 0, true)
		var all := 0.0
		for i in hz * 7 / 10: # (a flick, and its end)
			g.step(1 if i < hz * 4 / 10 else 0, 0, low, 0, true)
			all -= g.omega.z * g.tick
		turned.append(rad_to_deg(all))
	check(absf(turned[0] - turned[1]) < 1.0, "half the steps: a flick turns %.1f degrees, not %.1f" % [turned[1], turned[0]])
	# ... and its own wake shakes it as hard: sinking into it for 20 s
	var shaken: Array[float] = []
	for hz: int in [Flight.HZ, Flight.HZ / 2]:
		var g := Flight.new()
		g.tick = 1.0 / hz
		g.place(Vector3.ZERO, Vector3.FORWARD)
		g.step(0, 0, -1, 0, true)
		var all := 0.0
		for i in hz * 20:
			g.vel = Vector3(0, -Flight.WAKE * (g.motors[0] + g.motors[1] + g.motors[2] + g.motors[3]) / 4.0, 0)
			g.step(0, 0, low, 0, true)
			all += g._shake[0] * g._shake[0]
		shaken.append(sqrt(all / (hz * 20)))
	check(absf(shaken[1] / shaken[0] - 1.0) < 0.1, "half the steps: the wake shakes it %.2f times as hard" % (shaken[1] / shaken[0]))
	most = 0.0
	for i in _ms(300):
		f.step(0, 0, low, 0, true)
		most = maxf(most, f.omega.z)
		if i == _ms(70): check(absf(f.omega.z) < deg_to_rad(40), "let go, it stops: %.0f deg/s" % rad_to_deg(f.omega.z))
	check(most < deg_to_rad(40), "... and hardly swings back: %.0f deg/s" % rad_to_deg(most))
	_wash(low)
	# a propeller pulls less in fast air, the more so the slower it turns; and the other way round gives its speed back
	for through in [-0.5, 0.0, 0.2, 0.5, 0.9]:
		var was := -1.0
		for k in range(0, 21):
			var p := Flight.pull(k / 20.0, through)
			check(p > was or k == 0, "faster pulls more, %.2f in %.1f" % [k / 20.0, through])
			check(absf(Flight.speed_for(p, through) - k / 20.0) < 1e-6, "the speed for a pull, %.2f in %.1f" % [k / 20.0, through])
			was = p
	check(Flight.pull(0.5, 0.25) < 0.6 * Flight.pull(0.5, 0.0) and is_equal_approx(Flight.pull(1.0, 0.25), 0.75), "half speed loses more than full speed")
	for way in [[Vector4(0.2, 0, 0, 0), Vector3.RIGHT], [Vector4(0, 0.2, 0, 0), Vector3.FORWARD]]: # (leaning so it goes there)
		var g := Flight.new()
		g.place(Vector3.ZERO, Vector3.FORWARD)
		g.step(0, 0, -1, 0, true)
		for k in _ms(700):
			g.step(way[0].x, way[0].y, 0.2, 0, true)
		check(g.vel.normalized().dot(way[1]) > 0.25, "it leans the right way %s" % g.vel)
	var y := Flight.new()
	y.place(Vector3.ZERO, Vector3.FORWARD)
	y.step(0, 0, -1, 0, true)
	for k in _ms(300):
		y.step(0, 0, 0, 0.5, true)
	check((-y.att.z).x > 0.1, "yaw right turns right")
	# whipped left and right at hover throttle it stays about where it is
	y.place(Vector3.ZERO, Vector3.FORWARD)
	y.step(0, 0, -1, 0, true)
	for k in _ms(2400):
		y.step(0, 0, low, 1.0 if k / _ms(300) % 2 else -1.0, true)
	check(absf(y.pos.y) < 5.0, "turning, it climbs %.1f m" % y.pos.y)
	# with the throttle down it falls, also while it is turned: yaw is not to hold it up
	for hz in [1.0, 3.0]:
		y.place(Vector3(0, 100, 0), Vector3.FORWARD)
		y.on_ground = false
		for k in _ms(1000):
			y.step(0, 0, -1, 0.4 * sin(TAU * hz * k / Flight.HZ), true)
		check(y.pos.y < 96.0, "throttle down, yaw moving: it fell %.1f m in a second" % (100.0 - y.pos.y))
	# a stick to the side does not tip it over where it stands
	y.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
	for k in _ms(1000):
		y.step(1, 1, -1, 0, true)
		y.ground(0, Vector3.UP, 1.0 / Flight.HZ)
	check(y.armed and y.att.y.y > 0.99, "it stands, whatever the sticks")
	# ... and after a flight, landed and still armed, a short push does not either
	y.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
	y.step(0, 0, -1, 0, true)
	y._flying = true
	for k in _ms(1500):
		y.step(1.0 if k < _ms(200) else 0.0, 0, -1, 0, true)
		if k % 4 == 0:
			y.ground(0, Vector3.UP, 4.0 / Flight.HZ)
	check(not y.crashed and y.att.y.y > 0.99, "landed, a push of the stick: it stands again")
	# armed again in the air, it can be turned before the throttle is up
	y.place(Vector3(0, 100, 0), Vector3.FORWARD)
	y.on_ground = false
	for k in _ms(300):
		y.step(1, 0, -1, 0, true)
	check(-y.omega.z > 8.0, "armed in the air, it turns")
	# what the camera shows is what comes, if the sticks stay
	var z := Flight.new()
	z.like(y)
	for k in 10:
		z.step(1, 0, -1, 0, true)
		y.step(1, 0, -1, 0, true)
	check(z.pos == y.pos and z.att == y.att and z.motors == y.motors, "the same from there on")
	for way in [z, y]:
		way.vel = way.att.y * -8.0
		for k in 40:
			way.step(0, 0, 0, 0, true)
	check(z.att == y.att, "... prop wash too")
	# straight up at full throttle; level at full throttle
	var v := Flight.new()
	v.place(Vector3.ZERO, Vector3.FORWARD)
	v.step(0, 0, -1, 0, true)
	var hundred := 0.0
	v.att = Basis(Vector3.RIGHT, deg_to_rad(-79))
	for k in _ms(6000):
		v.step(0, 0, 1, 0, true)
		if hundred == 0.0 and v.vel.length() > 27.8: hundred = float(k) / Flight.HZ
	print("100 km/h after %.2f s, top speed %.0f km/h" % [hundred, v.vel.length() * 3.6])
	check(v.vel.length() > 35 and v.vel.length() < 55 and hundred < 1.0, "top speed")
	# it stands on the ground, falls hard, and is over
	var s := Flight.new()
	s.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
	for k in _ms(3000):
		s.step(0, 0, -1, 0, true)
		s.ground(0, Vector3.UP, 1.0 / Flight.HZ)
	check(s.on_ground and not s.crashed and s.vel.length() < 0.05 and s.att.y.y > 0.99, "it stands %s %s" % [s.pos, s.vel])
	s.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
	for k in _ms(10000):
		s.step(0, 0, -1, 0, false)
		if k % 4 == 0:
			s.ground(-0.3 * s.pos.x, Vector3(0.3, 1, 0).normalized(), 4.0 / Flight.HZ)
	check(s.pos.length() < 0.3 and not s.crashed, "... on a slope too %s" % s.pos)
	s.place(Vector3(0, 1, 0), Vector3.FORWARD)
	s.att = Basis(Vector3.FORWARD, PI)
	s.vel = Vector3(0, -5, -16)
	for k in _ms(300):
		s.step(0, 0, -1, 0, false)
		s.ground(0, Vector3.UP, 1.0 / Flight.HZ)
	check(s.crashed, "upside down into the ground breaks it")
	# ... and there it stays: a wreck does not jump about
	for way: Vector3 in [Vector3(0, -12, -4), Vector3(3, -10, -20)]:
		s.place(Vector3(0, 0.5, 0), Vector3.FORWARD)
		s.att = Basis(Vector3.RIGHT, -0.6)
		s.vel = way
		s.omega = Vector3(6, 2, -9)
		var top := 0.0
		for k in _ms(1500):
			s.step(0, 0, 0.5, 0, true)
			if k % 4 == 0:
				s.ground(0, Vector3.UP, 4.0 / Flight.HZ)
			if s.crashed:
				top = maxf(top, s.pos.y)
		check(s.crashed and top < 0.1 and s.vel.length() < 0.05 and s.omega.length() < 0.1, "a wreck lies still: %.2f m up, %.1f m/s, %.1f rad/s" % [top, s.vel.length(), s.omega.length()])
	s.place(Vector3(0, 8, 0), Vector3.FORWARD)
	for k in _ms(3000):
		s.step(0, 0, -1, 0, false)
		s.ground(0, Vector3.UP, 1.0 / Flight.HZ)
	check(s.crashed and not s.armed, "a fall of 8 m breaks it")

# It hovers at the throttle that was asked for, and turns as fast whatever it weighs
func _weight() -> void:
	var knocked: Array[Vector3] = []
	for thr: float in [0.20, 0.30, 0.45]:
		var f := Flight.new()
		f.hover_at(thr)
		f.place(Vector3(0, 100, 0), Vector3.FORWARD)
		f.on_ground = false
		f.step(0, 0, -1, 0, true)
		for k in _ms(300):
			f.step(0, 0, 2 * thr - 1, 0, true)
		f.vel = Vector3.ZERO
		for k in _ms(1000):
			f.step(0, 0, 2 * thr - 1, 0, true)
		check(absf(f.vel.y) < 0.02, "hover at %.0f %%: %.2f m/s after a second" % [100 * thr, f.vel.y])
		var at := 0
		var most := 0.0
		for k in _ms(400):
			f.step(1, 0, 2 * thr - 1, 0, true)
			most = maxf(most, -f.omega.z)
			if at == 0 and -f.omega.z > 0.63 * deg_to_rad(670): at = k * 1000 / Flight.HZ
		print("hover at %.0f %%: %.0f g, roll: 63 %% after %d ms, at most %.0f deg/s" % [100 * thr, 1000 * f.mass, at, rad_to_deg(most)])
		check(at < 40 and most < deg_to_rad(720) and absf(-f.omega.z - deg_to_rad(670)) < 0.1, "roll, hovering at %.0f %%" % (100 * thr))
		var g := Flight.new()
		g.like(f)
		for k in 20:
			f.step(0.3, 0, 0, 0, true)
			g.step(0.3, 0, 0, 0, true)
		check(f.pos == g.pos and f.att == g.att, "the camera's has the same weight")
		var h := Flight.new()
		h.hover_at(thr)
		h.vel = Vector3(0, 0, -2)
		h.hit(Vector3(0.1, 0, -0.1), Vector3.BACK)
		knocked.append(h.omega)
	check(knocked[0].length() > 1.0 and knocked[0].distance_to(knocked[1]) < 0.01 and knocked[0].distance_to(knocked[2]) < 0.01, "a touch turns it as much at each weight: %s" % [knocked])
	var f := Flight.new()
	f.hover_at(0.3)
	check(absf(f.mass - Flight.MASS) < 0.003, "30 %% is MASS: %.3f" % f.mass)

# It carries a level quad along until the air stands still around it; less near the ground; none if there is none; and a small board has the same
func _wind() -> void:
	var gone: Array[Vector3] = []
	for hz: int in [Flight.HZ, Flight.HZ / 2]:
		var f := Flight.new()
		f.tick = 1.0 / hz
		f.breeze = 6.0
		f.wind_way = Vector3(0.6, 0, -0.8)
		f.place(Vector3(0, 50, 0), Vector3.FORWARD)
		f.on_ground = false
		f.step(0, 0, -1, 0, true)
		var least := INF
		var most := 0.0
		for k in hz * 20:
			if k % (hz / 300) == 0:
				f.blow(50.0, 1.0 / 300)
				least = minf(least, f.wind.length())
				most = maxf(most, f.wind.length())
			f.step(0, 0, -0.4, 0, true)
		gone.append(Vector3(f.pos.x, 0, f.pos.z))
		if hz == Flight.HZ:
			print("wind of 6 m/s: %.1f to %.1f; hands off it is %.0f m away after 20 s, at %.1f m/s" % [least, most, gone[0].length(), Vector2(f.vel.x, f.vel.z).length()])
			check(least > 2.0 and most > 7.0 and most < 10.0, "gusts")
			check(gone[0].normalized().dot(f.wind_way) > 0.95 and gone[0].length() > 40 and gone[0].length() < 120, "it goes with the wind: %s" % gone[0])
			var g := Flight.new()
			g.like(f)
			for k in 12: # (as main.gd looks ahead: without another blow)
				f.step(0.3, 0, 0, 0, true)
				g.step(0.3, 0, 0, 0, true)
			check(f.pos == g.pos and f.vel == g.vel, "the camera's flies in the same wind")
			f.blow(50.0, 0.01)
			g.blow(50.0, 0.01)
			check(f.wind == g.wind, "the camera's has the same wind")
			f.blow(5.0, 0.0)
			check(f.wind == g.wind, "all of it from 5 m up")
			f.blow(0.0, 0.0)
			check(absf(f.wind.length() - 0.4 * g.wind.length()) < 0.001, "less of it near the ground")
			f.breeze = 0.0
			f.blow(50.0, 0.01)
			check(f.wind == Vector3.ZERO, "none")
	check(gone[0].distance_to(gone[1]) < 0.5, "half the steps, the same wind: %s %s" % gone)
	# it stands where it stood
	var s := Flight.new()
	s.breeze = 12.0
	s.place(Vector3(0, 0.05, 0), Vector3.FORWARD)
	for k in _ms(10000):
		s.step(0, 0, -1, 0, true)
		if k % 4 == 0:
			s.blow(0.0, 4.0 / Flight.HZ)
			s.ground(0, Vector3.UP, 4.0 / Flight.HZ)
	check(s.pos.length() < 0.3 and s.att.y.y > 0.99, "12 m/s do not move it on the ground: %s" % s.pos)

# In its own wake it shakes: caught in a fall, but not in a hover, a climb, a slow landing, with the throttle down, or switched off
func _wash(hover: float) -> void:
	var shaken := func(down: float, thr: float, aside: float, wash: float) -> float: # deg/s, on average
		var f := Flight.new()
		f.place(Vector3(0, 100, 0), Vector3.FORWARD)
		f.on_ground = false
		f.wash = wash
		f.step(0, 0, -1, 0, true)
		f.vel = Vector3(aside, -down, 0)
		var sum := 0.0
		for k in _ms(400):
			f.step(0, 0, thr, 0, true)
			sum += f.omega.length_squared()
		return rad_to_deg(sqrt(sum / _ms(400)))
	var caught: float = shaken.call(15.0, 0.6, 0.0, 1.0)
	print("prop wash, caught in a fall: %.0f deg/s; half of it %.0f; flying on to the side %.0f" % [caught, shaken.call(15.0, 0.6, 0.0, 0.5), shaken.call(15.0, 0.6, 20.0, 1.0)])
	check(caught > 25 and caught < 90, "prop wash")
	check(shaken.call(15.0, 0.6, 20.0, 1.0) < 0.6 * caught, "out of its wake it shakes less")
	check(shaken.call(15.0, 0.6, 0.0, 0.0) < 0.1, "no prop wash")
	for calm in [[0.0, hover], [1.0, hover], [-5.0, 0.3], [20.0, -1.0]]:
		check(shaken.call(calm[0], calm[1], 0.0, 1.0) < 3.0, "calm: down %s m/s, throttle %.1f: %.1f" % [calm[0], calm[1], shaken.call(calm[0], calm[1], 0.0, 1.0)])

func _race() -> void:
	var t := Track.new("K7F2")
	var r := Race.new(t)
	var through := func(i: int, back := false, aside := 0.0) -> bool:
		var g := t.gates[i]
		var d := g.dir * (-1 if back else 1)
		var s := g.dir.cross(Vector3.UP) * aside
		return r.step(g.pos - d + s, g.pos + d + s, 0.5)
	check(not through.call(1), "not the first one's turn")
	check(not through.call(0, true) and r.missed == 0.0 and not through.call(0, false, 1.6) and r.missed > 0.0, "backwards, or beside it")
	check(through.call(0) and r.lap == 1 and is_equal_approx(r.time, 0.25), "it begins")
	for i in range(1, t.gates.size()):
		check(through.call(i), "gate %d" % i)
	check(through.call(0) and r.lap == 2 and is_equal_approx(r.last, t.gates.size() * 0.5) and r.best == r.last, "a lap %f" % r.last)
	check(Race.clock(83.456) == "1:23.46" and Race.clock(5) == "0:05.00", "clock")

func _tracks() -> void:
	var t0 := Time.get_ticks_msec()
	var most := 0
	var kinds := [0, 0, 0]
	var shapes := {}
	var right := 0
	var bad := 0
	for i in 150:
		var t := Track.new("T%d" % i)
		most = maxi(most, t.tries)
		check(t.tries < 500 and t._fits(), "track T%d" % i)
		for g in t.gates:
			kinds[g.kind] += 1
			check(absf(g.pos.x) < 120 and g.pos.y - g.base > 1.0, "gate in the field")
		for p in t.line:
			check(p.y > t.height(p.x, p.z) + 1.3, "the line is over the ground")
		check(t.trees.size() > 60, "trees")
		var round := 0.0
		for g in t.gates.size():
			round += Vector2(t.gates[g - 1].dir.x, t.gates[g - 1].dir.z).angle_to(Vector2(t.gates[g].dir.x, t.gates[g].dir.z))
		right += 1 if round > 0 else 0
		var hidden := 0
		for p in t.line:
			hidden += 1 if t.hidden(p) > 0.8 else 0
		bad += 1 if hidden > t.line.size() / 5 else 0
		shapes[t.gates[1].pos.snapped(Vector3.ONE)] = true
	check(shapes.size() == 150, "all different")
	print("150 tracks in %.1f s, at most %d tries; gates low, high, towers: %s; %d turn right; on %d more than a fifth is behind hills" % [(Time.get_ticks_msec() - t0) / 1000.0, most, kinds, right, bad])
	check(right > 45 and right < 105 and bad < 6, "both ways round, and seen from the antenna")
	var a := Track.new("k7-f2")
	var b := Track.new("K7F2")
	check(a.line == b.line and a.trees == b.trees, "the same seed, the same track")
	# (as it was when this was written: a track that friends share may not change)
	var sum := 0
	for p in b.line:
		sum += int(p.x * 100) * 31 + int(p.y * 100) * 17 + int(p.z * 100)
	print("K7F2: %d gates, sum %d" % [b.gates.size(), sum])
	check(sum == KNOWN, "K7F2 is another one now")
	sum = 0
	for p in b.trees: # (rolled last but for the wind)
		sum += int(p.x * 100) * 31 + int(p.y * 100) * 17 + int(p.z * 100)
	check(sum == KNOWN_TREES, "K7F2 has other trees now: %d" % sum)
	check(Track.clean("a b-1_é") == "AB1" and Track.random_code().length() == 4, "codes")

const KNOWN := 1685786
const KNOWN_TREES := 6834166

# A small board's ground: what is flown over is what is drawn
func _ground() -> void:
	World.small = true
	for code: String in ["K7F2", "T1", "T2"]:
		var t := Track.new(code)
		var w := World.new(t)
		var most := 0.0
		for piece: MeshInstance3D in w.get_node("Field").get_children():
			var a := piece.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for k in range(0, index.size(), 3):
				var p := v[index[k]]
				var q := v[index[k + 1]]
				var r := v[index[k + 2]]
				for at: Vector3 in [(p + q + r) / 3, p.lerp(q, 0.3), q.lerp(r, 0.3), r.lerp(p, 0.3)]:
					most = maxf(most, absf(t.height(at.x, at.z) - at.y))
		check(most < 0.02, "%s: the ground is up to %.2f m from where it is drawn" % [code, most])
		w.free()
	World.small = false

# By night each gate has its light, in the colour of its turn; by day there is none. What can be hit is the same
func _night() -> void:
	var t := Track.new("K7F2")
	var solid := PackedInt32Array()
	for small: bool in [false, true]:
		for night: bool in [false, true]:
			World.small = small
			World.night = night
			var w := World.new(t)
			w.show_next(3)
			check(w._glows.size() == (t.gates.size() if night else 0), "the gates' light")
			check(not night or (w._glows[3].material_override == w._next_glow and w._glows[4].material_override == w._after_glow and w._glows[5].material_override == w._others_glow), "its colours")
			solid.append(w.find_children("*", "StaticBody3D", true, false).size())
			w.free()
	World.small = false
	World.night = false
	check(solid.count(solid[0]) == 4, "the night has other things in the way")

# What is in the way is where it is seen: the openings are free, their frames are not; and hitting one hurts
func _world() -> void:
	for n in 60:
		var code := "T%d" % n if n else "K7F2"
		var t := Track.new(code)
		var w := World.new(t)
		root.add_child(w)
		await physics_frame
		await physics_frame
		var space := w.get_world_3d().direct_space_state
		var ball := SphereShape3D.new()
		ball.radius = Flight.RADIUS
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = ball
		var hits := func(at: Vector3, way: Vector3) -> bool:
			q.transform = Transform3D(Basis.IDENTITY, at - way)
			q.motion = way * 2
			return space.cast_motion(q)[1] < 1.0
		for g in t.gates:
			var right := g.dir.cross(Vector3.UP)
			for p in [Vector2(0, 0), Vector2(0.45, 0.42), Vector2(-0.45, -0.42)]:
				check(not hits.call(g.pos + right * p.x * (Track.OPEN.x - 0.1) + Vector3(0, p.y * (Track.OPEN.y - 0.1), 0), g.dir), "%s: a gate's opening is free" % code)
			for p in [Vector3(0, (Track.OPEN.y + Track.FRAME) / 2, 0), Vector3(0, -(Track.OPEN.y + Track.FRAME) / 2, 0), right * (Track.OPEN.x + Track.FRAME) / 2, -right * (Track.OPEN.x + Track.FRAME) / 2]:
				check(hits.call(g.pos + p, g.dir), "%s: its frame is there" % code)
		var free := true
		for i in t.line.size():
			var a := t.line[i]
			q.transform = Transform3D(Basis.IDENTITY, a)
			q.motion = t.line[(i + 1) % t.line.size()] - a
			free = free and space.cast_motion(q)[1] >= 1.0
		check(free, "%s: nothing stands in the racing line" % code)
		if n == 0:
			_signal(t, space)
			_line(t, w)
		w.queue_free()
	var f := Flight.new()
	f.place(Vector3(0, 9, 0), Vector3.FORWARD)
	f.vel = Vector3(0, 0, -4)
	f.hit(f.pos + Vector3(0.1, 0, -0.1), Vector3.BACK)
	check(not f.crashed and f.vel.z > 0.5 and f.omega.length() > 1.0, "a slow touch throws it back and turns it")
	f.vel = Vector3(0, 0, -15)
	f.hit(f.pos + Vector3(0, 0, -0.14), Vector3.BACK)
	check(f.crashed, "a fast one breaks it")

# What takes of the signal: a thin thing little, a tree more, the more of it is in the way
func _signal(t: Track, space: PhysicsDirectSpaceState3D) -> void:
	var g := t.gates[1]
	var right := g.dir.cross(Vector3.UP)
	var through := func(at: Vector3, way: Vector3) -> float: return World.in_the_way(space, at - way, at + way)
	check(through.call(g.pos, g.dir) == 0.0, "nothing in a gate's opening")
	var bar: float = through.call(g.pos + right * (Track.OPEN.x + Track.FRAME) / 2, g.dir)
	check(absf(bar - World.SOLID * Track.FRAME) < 0.01, "a gate's side takes %.1f dB" % bar)
	check(absf(through.call(g.pos, right * 3.0) - 2.0 * bar) < 0.01, "both of its sides take twice that")
	var tower: Track.Gate = t.gates.filter(func(x: Track.Gate) -> bool: return x.kind == Track.Kind.TOWER)[0]
	var shared := tower.pos + Vector3(0, (-1 if tower.top else 1) * (Track.OPEN.y + Track.FRAME) / 2, 0)
	check(absf(through.call(shared, tower.dir) - bar) < 0.01, "the bar between a tower's openings is there once")
	var h := t.tree_heights[0]
	var aside := Vector3(h * 0.12, 0, 0)
	var low := t.trees[0] + Vector3(0, h * 0.3, 0)
	var middle: float = through.call(low, Vector3(0, 0, h * 0.35))
	var edge: float = through.call(low + aside, Vector3(0, 0, h * 0.35))
	check(edge > 0.5 and middle > edge + 0.5 and middle <= 30.0, "a tree's middle takes %.1f dB, nearer to its edge %.1f" % [middle, edge])
	check(absf(through.call(low + aside, Vector3(0, 0, -h * 0.35)) - edge) < 0.05, "the same from the other side")
	var inside := World.in_the_way(space, low - Vector3(0, 0, h * 0.35), low + Vector3(0, 0, h * 0.05))
	check(inside > 0.5 and inside < middle, "in the middle of a tree it is %.1f dB" % inside)

func _line(t: Track, w: World) -> void:
	check(w._dots.is_empty(), "no fly line unless it is wanted")
	w.show_line(true)
	w.show_next(3)
	var seen := range(t.gates.size()).filter(func(i: int) -> bool: return w._dots[i].visible)
	check(seen == [3, 4], "the line to the next gate and the one after it: %s" % [seen])
	for g in t.gates.size():
		var at := World.dots_to(t, g)
		check(at[0].distance_to(t.gates[g - 1].pos) < World.DOT + World.UNDER and at[-1].distance_to(t.gates[g].pos) < World.DOT + World.UNDER, "the line to gate %d, from one to the other" % g)
		for p in at:
			check(p.y > t.height(p.x, p.z) + 0.3, "its dots are over the ground")
	w.show_line(false)
	check(w._dots.all(func(d: Node3D) -> bool: return not d.visible), "... and off again")

func _settings() -> void:
	var s := Settings.new()
	s.file = "user://test_settings.cfg"
	var write := func(text: String) -> Settings:
		FileAccess.open(s.file, FileAccess.WRITE).store_string(text)
		var r := Settings.new()
		r.file = s.file
		r.load_file()
		return r
	s.best["K7F2"] = 31.5
	s.save_file()
	var whole := FileAccess.get_file_as_string(s.file)
	check(write.call(whole).best == {"K7F2": 31.5}, "a lap is kept")
	var r: Settings = write.call(whole.replace("tilt=25.0", "tilt=on"))
	r.save_file()
	check(FileAccess.get_file_as_string(s.file + ".bad").contains("31.5") and FileAccess.file_exists(s.file), "a damaged file is put aside, with its laps")
	r = write.call("[sim]\nreach=0.0\nfov=nan\nreset_channel=14\n[laps]\nA=\"x\"\nB=20.5\n")
	check(r.v.reach == 0.2 and r.v.fov == 125.0 and r.v.reset_channel == 13 and r.best == {"B": 20.5}, "values that cannot be: %s %s" % [r.v, r.best])
	for x in ["", ".bad"]:
		DirAccess.remove_absolute(s.file + x)

# The menu, by the sticks as they come: 50 looks a second
func _menu() -> void:
	var s := Settings.new()
	s.file = "user://test_menu.cfg"
	DirAccess.remove_absolute(s.file)
	check(s.v.ntsc, "NTSC, if nothing else was said")
	s.put_once("ntsc", false)
	var m := Menu.new(s)
	var said := []
	m.changed.connect(func(k: String) -> void: said.append(k))
	m.picked.connect(func(c: String) -> void: said.append("track " + c))
	const UP := Vector4(0, 1, 0, 0)
	const DOWN := Vector4(0, -1, 0, 0)
	const RIGHT := Vector4(1, 0, 0, 0)
	const LEFT := Vector4(-1, 0, 0, 0)
	const BACK := Vector4(0, 0, 0, -1)
	var hold := func(v: Vector4, times := 5) -> void:
		for i in times:
			m.sticks(v, 0.02)
			m.wait(0.02)
		for i in 3:
			m.sticks(Vector4.ZERO, 0.02)
	hold.call(Vector4(0, 1, -1, -1), 60)
	hold.call(UP, 60)
	check(m.page.is_empty(), "it opens by nothing else (the throttle low: fpvNOW's own)")
	for i in 40:
		m.sticks(Vector4(0, 1, 0, -1), 0.02)
	check(m.page == "MENU" and m.row == 0, "it opens, and stays there while the sticks do")
	hold.call(Vector4.ZERO)
	hold.call(DOWN)
	hold.call(RIGHT)
	check(m.page == "CAMERA" and m.row == 0, "into a page")
	hold.call(RIGHT)
	check(s.v.tilt == 26.0 and said == ["tilt"], "a step")
	hold.call(LEFT, 150)
	check(s.v.tilt == 0.0, "held: to its end")
	hold.call(Vector4.ZERO, 60)
	var kept := Settings.new()
	kept.file = s.file
	kept.load_file()
	check(kept.v.tilt == 0.0 and kept.v.ntsc and not s.v.ntsc, "kept, a second later; not what was for once")
	hold.call(UP)
	check(m.row == 4, "round, to the last one")
	hold.call(RIGHT)
	check(m.page == "MENU" and m.row == 1, "back, to where it was")
	for i in 3:
		hold.call(DOWN)
	hold.call(RIGHT)
	said.clear()
	hold.call(RIGHT, 100)
	check(s.v.ntsc and said == ["ntsc"], "held, PAL or NTSC is turned once")
	hold.call(BACK)
	m.row = 0
	hold.call(RIGHT)
	hold.call(RIGHT)
	check(m.at == 0 and m.lines()[0][1] == "[K]7F2", "a code, letter by letter: %s" % m.lines()[0][1])
	hold.call(UP)
	for i in 4:
		hold.call(RIGHT)
	hold.call(DOWN)
	hold.call(DOWN)
	check(m.lines()[0][1] == "L7F2[8]", "... %s" % m.lines()[0][1])
	said.clear()
	hold.call(BACK)
	check(said == ["track L7F28"] and m.at < 0 and m.page == "TRACK", "a track by its code %s" % [said])
	hold.call(BACK)
	hold.call(BACK)
	check(m.page.is_empty(), "closed")
	for k: Array in Menu.PAGES.values():
		for r: Array in k:
			check(r.size() < 4 or s.v.has(r[1]), "a setting: %s" % [r])

# The whole of it, without fpvNOW: by _fly alone
# What fpvNOW records: all of it, also with the loudspeakers off, and not so loud that it is cut
func _sound() -> void:
	var x := Sounds.new()
	root.add_child(x)
	x.volume(0.0)
	var f := Flight.new()
	f.place(Vector3.ZERO, Vector3.FORWARD)
	f.vel = Vector3(0, 0, -45)
	for i in 4:
		f.motors[i] = 1.0
	# ... but it begins softly, whatever the motors do in the first frames
	x.fly(f, 0.1)
	x.fly(f, 0.1)
	check(x._motors[0].volume_db < linear_to_db(0.35) - 30.0, "the start: %.0f dB" % x._motors[0].volume_db)
	x.fly(f, Sounds.START)
	check(absf(x._motors[0].volume_db - linear_to_db(0.35)) < 0.1, "... and then: %.0f dB" % x._motors[0].volume_db)
	await create_timer(0.3).timeout
	x.made()
	var since := Time.get_ticks_usec()
	var n := 0
	var most := 0.0
	for k in 10:
		await create_timer(0.1).timeout
		for v in x.made():
			n += 1
			most = maxf(most, absf(v.x + v.y) / 2.0)
	var much := n / AudioServer.get_mix_rate() / ((Time.get_ticks_usec() - since) / 1e6)
	print("sound: %.2f of it there, at most %.2f" % [much, most])
	check(absf(much - 1.0) < 0.25, "the sound for fpvNOW: %.2f of it" % much)
	check(most > 0.1 and most < 1.0, "the loudest of it: %.2f" % most)
	x.free()

func _game() -> void:
	var m: Control = load("res://main.tscn").instantiate()
	m.s.file = "user://test.cfg"
	root.add_child(m)
	m.set_process(false)
	m.new_track("K7F2")
	await physics_frame
	await physics_frame
	var f: Flight = m.flight
	for k in 500:
		m._fly(0.02)
	m.again()
	for k in 200:
		m._fly(0.02)
	check(f.pos.distance_to(m.track.start) > 20.0, "the demo starts again, 10 s on")
	# ... and gets through the first gate, also where that stands high over the start
	for code in ["YWNM", "KKJL", "Q32J", "E7HB", "ADXP", "RDQW", "W8VC", "QBMT", "D5", "D105", "D107", "S47"]:
		m.new_track(code)
		await physics_frame
		await physics_frame
		for k in 500:
			m._fly(0.02)
			if m.race.lap or f.crashed:
				break
		check(m.race.lap == 1, "the demo at the first gate of %s" % code)
	m.new_track("K7F2")
	await physics_frame
	await physics_frame
	# from here on it is yours, disarmed: it falls and flies as it is thrown
	m._flown = true
	var g: Track.Gate = m.track.gates[0]
	var right := g.dir.cross(Vector3.UP)
	var bar := g.pos.y + Track.OPEN.y / 2 + Track.FRAME
	f.place(Vector3(g.pos.x, bar + Flight.RADIUS + 0.05, g.pos.z) + right * 1.6, g.dir)
	for k in 100:
		m._fly(0.02)
	check(f.pos.y > bar, "it stands on a gate: %.2f m under its top" % (bar - f.pos.y))
	f.crashed = true
	f.omega = Vector3(3, 6, -4)
	for k in 100:
		m._fly(0.02)
	check(f.pos.y > bar - 0.3 and f.omega.length() < 0.6, "a wreck on a gate lies still: %.1f rad/s" % f.omega.length())
	f.crashed = false
	var through := 0
	for v: float in [1.0, 3.0, 10.0, 25.0, 33.0, 40.0]:
		for k in 40:
			m.again()
			f.pos = g.pos - g.dir * (1.0 + k * 0.01) + right * (Track.OPEN.x + Track.FRAME) / 2
			f.vel = g.dir.rotated(Vector3.UP, 0.35 if k % 2 else 0.0) * v
			for i in int(1300.0 / v / 20.0) + 1:
				f.vel.y = 0.0
				m._fly(0.02)
				through += 1 if (f.pos - g.pos).dot(g.dir) > 0.4 and absf((f.pos - g.pos).dot(right) - (Track.OPEN.x + Track.FRAME) / 2) < Track.FRAME / 2 else 0
	check(through == 0, "%d times through a gate's side" % through)
	m.again()
	f.pos = g.pos - g.dir
	f.vel = g.dir * 10.0
	f.crashed = true
	m._fly(0.2)
	check((f.pos - g.pos).dot(g.dir) > 0.5 and m.race.lap == 0, "a wreck begins no lap")
	m.s.v.wind = 4.0
	m.s.v.hover = 45.0
	m.apply()
	check(f.mass > 1.3, "the menu's hover sets the weight: %.2f kg" % f.mass)
	m.s.v.hover = 30.0
	m.apply()
	m.again()
	check(f.wind_way == m.track.wind_way, "the wind goes the track's way")
	f.place(Vector3(g.pos.x, bar + Flight.RADIUS + 0.05, g.pos.z), g.dir)
	for k in 500:
		m._fly(0.02)
	check(f.wind.length() > 1.5, "the menu's wind blows: %.1f m/s" % f.wind.length())
	check(f.pos.y > bar and f.omega.length() < 0.5, "wind does not spin it on a gate: %.1f rad/s, %.2f m over its top" % [f.omega.length(), f.pos.y - bar])
	m.queue_free()

func _pilot() -> void:
	for how: Array in [["K7F2", 0.3, 0.0], ["T1", 0.3, 0.0], ["T2", 0.3, 0.0], ["T3", 0.3, 0.0], ["T4", 0.2, 0.0], ["T5", 0.45, 0.0], ["K7F2", 0.3, 12.0], ["T1", 0.45, 12.0], ["T2", 0.2, 12.0]]: # (hover, wind)
		var code: String = how[0]
		var t := Track.new(code)
		var f := Flight.new()
		var r := Race.new(t)
		var p := Pilot.new(t)
		f.place(t.start, t.start_dir)
		f.hover_at(how[1])
		f.breeze = how[2]
		f.wind_way = t.wind_way
		f.step(0, 0, -1, 0, true)
		var s := Vector4.ZERO
		var k := 0
		while k < _ms(90000) and r.lap < 2 and not f.crashed:
			if k % 4 == 0:
				s = p.sticks(f, t)
			var was := f.pos
			f.step(s.x, s.y, s.z, s.w, true)
			if k % 4 == 0:
				f.blow(f.pos.y - t.height(f.pos.x, f.pos.z), 4 * f.tick)
				f.ground(t.height(f.pos.x, f.pos.z), t.up(f.pos.x, f.pos.z), 4 * f.tick)
			r.step(was, f.pos, f.tick)
			k += 1
		print("pilot on %s, hover at %.0f %%, wind %.0f m/s: %d gates, lap %s" % [code, 100 * how[1], how[2], t.gates.size(), Race.clock(r.last)])
		check(r.lap == 2 and not f.crashed, "the pilot's lap on %s: at gate %d after %d steps, %s crashed %s" % [code, r.next, k, f.pos, f.crashed])
