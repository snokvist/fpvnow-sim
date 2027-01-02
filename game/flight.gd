# SPDX-License-Identifier: GPL-2.0-only
# A 5 inch quad on 6S in acro: four motors, a rate controller with airmode as a flight controller's, thrust and drag. 1200 steps a
# second; a small board takes half as many (main.gd), so what a step does goes by `tick`, not by HZ. Godot's axes: x right, y up, -z ahead. No picture and no scene in here, so that it can be tested alone.
class_name Flight
extends RefCounted

const HZ := 1200                # steps a second: 24 for each field of PAL's video, 20 for NTSC's
const MASS := 0.70             # kg, what INERTIA is of: it hovers at 30 % then. Another weight comes from `hover_at`
const G := 9.81
const THRUST := 15.0           # N, each motor at full speed, standing
const ARM := 0.08              # m, a motor from the middle, along each axis
const SPIN := 0.022            # Nm of yaw for each N
const KICK := 0.02             # Nms: a propeller's and its bell's own spin at full speed. What they take to spin up turns the quad: most of a quick yaw, and no lift
const INERTIA := Vector3(0.0035, 0.0052, 0.0030) # pitch, yaw, roll
const MOTOR_S := 0.018         # a motor follows its command so slowly
const IDLE := 0.055
const GAIN := Vector3(60, 28, 60) # 1/s: how hard a wrong turn rate is corrected
const DAMP := Vector3(0.5, 0, 0.5) # ... and how much of what it is changing by already is taken off: without it, it swings past
const AIR_DAMP := 0.4          # 1/s: the air slows a turn
const PITCH_SPEED := 65.0      # m/s of air along the propellers' axis at which they pull no more at full speed; at half of it, half
const DRIVEN := 0.3            # ... but so much of the pull stays: that air also drives them, and it can still be turned
const WAKE := 22.0             # m/s, the air they blow down at full speed. Sinking into it as fast as that, they shake
const SHAKE := 2.5             # how much of the thrust that takes and gives
const DRAG := Vector3(0.006, 0.014, 0.006) # N/(m/s)^2: flat, it falls at 22 m/s at most if it weighs MASS
const ROTOR_DRAG := 0.08       # N/(m/s), across the propellers at full speed; less as they are slower
const RADIUS := 0.14
const BOUNCE := 0.15           # of the speed into the ground, back up; a wreck stays down

# Betaflight's "Actual" rates: at the stick's middle and at its end (degrees a second), and expo. Roll and pitch; yaw
var rates := Vector3(70, 670, 0.0)
var yaw_rates := Vector3(70, 500, 0.0)

var wash := 0.5                # how much of that shaking there is: 0 none, 1 all

var mass := MASS               # kg: by hover_at
var heavy := 1.0               # ... of MASS: it is as much harder to turn, and its controller knows that, as one tuned for it

var breeze := 0.0              # m/s, the wind from some 5 m up, on average
var wind_way := Vector3.RIGHT  # ... where it blows to
var wind := Vector3.ZERO       # m/s, where the quad is now (blow)
var _blown := 0.0              # s, since it began to

var tick := 1.0 / HZ           # s, a step: with NTSC a thousandth more, as its field is

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var att := Basis.IDENTITY
var omega := Vector3.ZERO      # body, rad/s
var motors := PackedFloat64Array([0, 0, 0, 0]) # 0 .. 1 of full speed: front right, front left, rear right, rear left
var throttle := 0.0            # 0 .. 1
var armed := false
var crashed := false
var on_ground := false
var knock := 0.0               # m/s, the hardest since the sound was made of it
var _turning := Vector3.ZERO   # rad/s^2, in the last step
var _shake := PackedFloat64Array([0, 0, 0, 0]) # each motor's now
var _chance := RandomNumberGenerator.new() # (each flight the same again)
var _wait_low := true          # (the throttle has to be down once before they start)
var _flying := false           # ... and up once before it turns: it would tip over where it stands

func _init() -> void:
	_chance.seed = 1

# A propeller's pull at this speed, of its most. through: the air along its axis, of PITCH_SPEED. The slower it turns, the sooner that air
# takes its pull (DRIVEN stays). Falling: only a little more pull
static func pull(speed: float, through: float) -> float:
	if through <= 0.0:
		return speed * speed * minf(1.0 - through, 1.3)
	return speed * maxf(speed - through, speed * DRIVEN * maxf(1.0 - through, 0.0))

static func speed_for(p: float, through: float) -> float: # (the other way round)
	if through <= 0.0:
		return sqrt(p / minf(1.0 - through, 1.3))
	return minf((through + sqrt(through * through + 4.0 * p)) / 2.0, sqrt(p / (DRIVEN * maxf(1.0 - through, 0.01))))

static func rate_of(stick: float, r: Vector3) -> float: # rad/s
	var x := absf(stick)
	var e := x * (pow(x, 5) * r.z + x * (1.0 - r.z))
	return deg_to_rad(signf(stick) * (x * r.x + maxf(0.0, r.y - r.x) * e))

# The throttle (0 .. 1) that holds it in still air: what a pilot reads off the real one's OSD, where its weight takes scales
func hover_at(thr: float) -> void:
	mass = 4.0 * THRUST * pow(IDLE + thr * (1.0 - IDLE), 2) / G
	heavy = mass / MASS

# The wind `height` m over the ground, dt s later: less of it near the ground, and never the same for long, in strength and in where it goes.
# (Sums of slow waves that do not fit each other: no dice, so `like` has all of it)
func blow(height: float, dt: float) -> void:
	_blown += dt
	if breeze <= 0.0:
		wind = Vector3.ZERO
		return
	var gust := 1.0 + 0.22 * sin(0.63 * _blown) + 0.16 * sin(1.71 * _blown + 1.0) + 0.10 * sin(4.3 * _blown + 2.0)
	var aside := 0.16 * sin(0.41 * _blown + 0.5) + 0.10 * sin(1.27 * _blown + 3.0) # rad
	wind = wind_way.rotated(Vector3.UP, aside) * breeze * gust * lerpf(0.4, 1.0, clampf(height / 5.0, 0.0, 1.0))

func rotor_drag() -> float: # N/(m/s), now
	return ROTOR_DRAG * (motors[0] + motors[1] + motors[2] + motors[3]) / 4.0

func place(at: Vector3, ahead: Vector3) -> void:
	pos = at
	vel = Vector3.ZERO
	omega = Vector3.ZERO
	att = Basis.looking_at(ahead, Vector3.UP)
	motors.fill(0.0)
	_turning = Vector3.ZERO
	_shake.fill(0.0)
	armed = false
	crashed = false
	on_ground = true
	_wait_low = true
	_flying = false

func like(f: Flight) -> void:
	pos = f.pos
	vel = f.vel
	att = f.att
	omega = f.omega
	for i in 4:
		motors[i] = f.motors[i]
		_shake[i] = f._shake[i]
	_chance.state = f._chance.state
	_turning = f._turning
	wash = f.wash
	mass = f.mass
	heavy = f.heavy
	breeze = f.breeze
	wind_way = f.wind_way
	wind = f.wind
	_blown = f._blown
	crashed = f.crashed
	on_ground = f.on_ground
	tick = f.tick
	rates = f.rates
	yaw_rates = f.yaw_rates
	_wait_low = f._wait_low
	_flying = f._flying

# One step. The sticks from -1 to 1 as a radio has them: right, ahead, up, right
func step(roll: float, pitch: float, thr: float, yaw: float, arm: bool) -> void:
	throttle = clampf((thr + 1.0) / 2.0, 0.0, 1.0)
	if not arm:
		_wait_low = true
	elif throttle < 0.05:
		_wait_low = false
	armed = arm and not _wait_low and not crashed
	_flying = armed and (_flying or throttle > 0.2 or not on_ground)
	var target := Vector3(-rate_of(pitch, rates), -rate_of(yaw, yaw_rates), -rate_of(roll, rates)) if _flying else Vector3.ZERO
	# the mixer: what each axis needs, then all four into what a motor can do (airmode: turning goes before thrust)
	var a := (target - omega) * GAIN - _turning * DAMP + omega * AIR_DAMP
	var body := att.inverse() * (vel - wind) # through the air (a rotation's inverse: its transpose)
	var inertia := INERTIA * heavy
	var through := body.y / PITCH_SPEED
	var mean := (motors[0] + motors[1] + motors[2] + motors[3]) / 4.0
	var per := 8.0 * THRUST * maxf(0.25, mean - maxf(through, 0.0) / 2.0) # (what a motor's speed changes, less in fast air)
	var p := a.x * inertia.x / (per * ARM)
	var r := a.z * inertia.z / (per * ARM)
	var most := minf(0.15, 0.10 + 0.4 * throttle) # (more, and it climbs with every turn, or hangs in the air with the throttle down)
	var y := clampf(a.y * inertia.y / (per * SPIN), -most, most)
	# (nose up: the front ones; to the left: the right ones; yaw to the left: front right and rear left)
	var m0 := p + r + y
	var m1 := p - r - y
	var m2 := -p + r - y
	var m3 := -p - r + y
	var low := minf(minf(m0, m1), minf(m2, m3))
	var high := maxf(maxf(m0, m1), maxf(m2, m3))
	var scale := minf(1.0, (1.0 - IDLE) / maxf(high - low, 1e-6))
	var base := clampf(IDLE + throttle * (1.0 - IDLE), IDLE - low * scale, 1.0 - high * scale)
	var k := tick / MOTOR_S
	var spun := motors[0] - motors[1] - motors[2] + motors[3]
	if armed:
		motors[0] += (base + m0 * scale - motors[0]) * k
		motors[1] += (base + m1 * scale - motors[1]) * k
		motors[2] += (base + m2 * scale - motors[2]) * k
		motors[3] += (base + m3 * scale - motors[3]) * k
	else:
		for i in 4:
			motors[i] -= motors[i] * k * 0.15
	# their own wake: sinking about as fast as it, in it, and not flying out of it to the side
	var blown := WAKE * maxf(mean, 0.01)
	var rough := wash * SHAKE * maxf(0.0, 1.0 - absf(-body.y / blown - 1.0) / 0.8) / (1.0 + (body.x * body.x + body.z * body.z) / (blown * blown))
	rough *= sqrt(1.0 / (HZ * tick)) # (fewer throws of the dice a second, each of them harder: as strong in all)
	for i in 4:
		_shake[i] += (_chance.randf_range(-rough, rough) - _shake[i]) * tick * 95.0 # (some 15 times a second)
	var t0 := THRUST * pull(motors[0], through) * (1.0 + _shake[0])
	var t1 := THRUST * pull(motors[1], through) * (1.0 + _shake[1])
	var t2 := THRUST * pull(motors[2], through) * (1.0 + _shake[2])
	var t3 := THRUST * pull(motors[3], through) * (1.0 + _shake[3])
	var torque := Vector3((t0 + t1 - t2 - t3) * ARM, (t0 - t1 - t2 + t3) * SPIN, (t0 - t1 + t2 - t3) * ARM)
	var before := omega
	omega += torque / inertia * tick
	omega.y += (motors[0] - motors[1] - motors[2] + motors[3] - spun) * KICK / inertia.y
	omega -= omega * AIR_DAMP * tick
	_turning = (omega - before) / tick
	var across := rotor_drag()
	var force := Vector3(-body.x * (DRAG.x * absf(body.x) + across), t0 + t1 + t2 + t3 - DRAG.y * body.y * absf(body.y), -body.z * (DRAG.z * absf(body.z) + across))
	vel += (att * force / mass + Vector3(0, -G, 0)) * tick
	pos += vel * tick
	var turn := omega.length()
	if turn > 1e-6:
		att = (att * Basis(omega / turn, turn * tick)).orthonormalized()

# dt: since the last look. The ground is at `height` under it, facing `up`: it stands, slides, bounces or breaks
func ground(height: float, up: Vector3, dt: float) -> void:
	var deep := height + 0.05 - pos.y
	on_ground = deep > -0.02
	if deep <= 0.0:
		return
	pos.y += deep
	var down := -vel.dot(up)
	if down > 9.0:
		crashed = true
	var over := att.y.dot(up)
	if over < 0.3 and (down > 1.5 or vel.length() < 3.0): # (on its back or its side: it does not get up again)
		crashed = true
	if down > 0.0:
		vel += up * down * (1.0 + BOUNCE if down > 0.5 and not crashed else 1.0)
		knock = maxf(knock, down)
	vel = up * vel.dot(up) + (vel - up * vel.dot(up)).move_toward(Vector3.ZERO, dt * (25.0 if crashed else 8.0)) # (it stands on a slope; a wreck digs in)
	if crashed: # (it lies as it fell)
		omega = Vector3.ZERO.lerp(omega, exp(-dt * 15.0))
	elif over > 0.0: # (its feet turn it level)
		var level := att.inverse() * att.y.cross(up)
		omega += (level * 120.0 - omega * 0.5) * 5.0 * dt
	else:
		omega -= omega * 2.0 * dt

# Something in the way, met at `point`, facing `normal`
func hit(point: Vector3, normal: Vector3) -> void:
	var into := -vel.dot(normal)
	if into <= 0.0:
		return
	if into > 6.0:
		crashed = true
	knock = maxf(knock, into)
	var slide := vel + normal * into
	var push := normal * into * (1.1 if crashed else 1.35) - slide * 0.25
	vel += push
	var lever := (point - pos).limit_length(RADIUS)
	omega += ((att.inverse() * lever.cross(push * mass)) / (INERTIA * heavy) * 0.35).limit_length(25.0)
	if crashed or not _flying: # (lying on it: as on the ground. Else the wind, pushing it over its own rubbing, spins it for ever)
		omega *= 0.95
