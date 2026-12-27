extends Node3D
## Movement values are in metres, seconds and radians.
@export_group("Running")
@export var ground_speed := 10.9
@export var air_speed := 11.9
@export var ground_response := 17.0
@export var air_response := 4.7
@export var jump_speed := 11.15
@export var coyote_seconds := 0.085
@export var input_buffer := 0.13
@export_group("Camera")
@export var eye_height := 1.55
@export var strafe_roll := 0.067
@export var vertical_bob := 0.048
@export var horizontal_bob := 0.043
@export var recoil_pitch := 0.049
@export_group("Inventory")
@export var starting_health := 100
@export var shells := 18
@export var fuel := 135
@export var nails := 96
@export_enum("Pistol", "Shotgun", "Flamethrower", "Mace", "Nailgun") var starting_weapon := 1
var origin
var p: Dictionary
var lean = 0.0
var pace = 0.0
var walk = 0.0
var land = 0.0
var step = 0.0
var jump = 0.0
var coyote = 0.0


func _ready():
	origin = global_position


func reset():
	global_position = origin
	p = {
		"pos": origin,
		"v": Vector3.ZERO,
		"vy": 0.0,
		"r": 0.37,
		"h": 1.75,
		"hp": starting_health,
		"clip": [12],
		"ammo": [99999, shells, fuel, 99999, nails],
		"ground": true,
		"yaw": -rotation.y,
		"pitch": rotation.x
	}
	walk = 0.0
	lean = 0.0
	pace = 0.0
	land = 0.0
	step = 0.0
	jump = 0.0
	coyote = 0.0
	return p


func right() -> Vector3:
	return Vector3(cos(p.yaw), 0, sin(p.yaw))


func forward() -> Vector3:
	return Vector3(sin(p.yaw), 0, -cos(p.yaw))


func aim() -> Vector3:
	return forward() * cos(p.pitch) + Vector3.UP * sin(p.pitch)


func eye() -> Vector3:
	return p.pos + Vector3.UP * eye_height


func look(mouse: Vector2):
	p.yaw += mouse.x
	p.pitch = clampf(p.pitch - mouse.y, -1.47, 1.47)


func advance(dt: float, axis: Vector2, hop: bool, falling: bool, phys, sound, mob, drums):
	var dir = (right() * axis.x + forward() * axis.y).normalized()
	var blend = 1 - exp(-dt * (ground_response if p.ground else air_response))
	if not p.ground and axis.is_zero_approx():
		blend = 0.086 * dt
	p.v = p.v.lerp(dir * (ground_speed if p.ground else air_speed), blend)
	coyote = coyote_seconds if p.ground else coyote - dt
	jump = input_buffer if hop else jump - dt
	if coyote > 0 and jump > 0 and not falling:
		p.vy = jump_speed
		p.ground = false
		jump = 0
		coyote = 0
		sound.play("jump", 0.7)
	var old = p.vy
	var motion: Vector3 = p.v * dt
	for list in [mob, drums]:
		for e in list:
			if e.hp <= 0 or p.pos.y > e.pos.y + e.h - 0.07 or p.pos.y + p.h < e.pos.y:
				continue
			var delta: Vector3 = p.pos + motion - e.pos
			delta.y = 0
			var d = delta.length()
			if d < 0.0001:
				continue
			var r = p.r + e.r - 0.06
			if d < r:
				motion += delta * (minf(0.16, r - d) / d)
	phys.move(p, motion, dt)
	global_position = p.pos
	if p.ground and old < -5 and not falling:
		land = minf(1, -old * 0.08)
		sound.play("land", land)
	var speed = minf(1, p.v.length() / 10.9)
	lean += (axis.x - lean) * (1 - exp(-dt * 11))
	pace += ((speed if p.ground else 0.0) - pace) * (1 - exp(-dt * 12))
	land *= exp(-dt * 12)
	walk += dt * (2 + speed * 9.5)
	if p.ground and speed > 0.25 and not falling:
		step -= speed * dt
		if step <= 0:
			sound.play("step", 0.46)
			step = 0.27


func pump(age):
	return 0.0 if age <= 0 or age >= 0.144 else sin(age * 44) * exp(-age * 23)


func pulse(t):
	return pow(sin(PI * clampf(t, 0, 1)), 2)


func frame(camera: Camera3D, s, cfg, rumble, swap):
	var sway = cfg.bob / 10.0
	var shake = rumble * cfg.shake / 10.0
	camera.position = (
		eye()
		+ right() * cos(walk) * pace * horizontal_bob * sway
		+ Vector3.UP * (sin(2 * walk) * vertical_bob * pace * sway - 0.092 * land * sway)
	)
	var foot = pulse(s.boot / 0.318)
	var t = s.swing - 0.235
	var chop = 0.0
	var heft = 0.0
	if s.weapon == 3:
		if s.overhead:
			chop = (
				sway
				* (
					0.054 * pulse((s.swing - 0.018) / 0.198)
					- (0.117 if s.slam else 0.093) * pulse((t + 0.068) / 0.246)
					+ 0.019 * pulse((t - 0.155) / 0.158)
				)
			)
		else:
			heft = s.swingDir * (pulse((s.swing - 0.113) / 0.278) - 0.46 * pulse(s.swing / 0.176))
	var snap = 0.0
	if s.weapon == 1 and swap <= 0:
		snap = (0.021 * pump(s.cycle - 0.81) - 0.013 * pump(s.cycle - 0.355)) * cfg.shake / 10.0
	camera.rotation = Vector3(
		(
			p.pitch
			+ chop
			+ (0.014 * s.pressure if s.weapon == 4 else 0.0)
			+ s.kick * recoil_pitch
			+ snap
			+ (randf() - 0.5) * shake
			- 0.033 * foot * sway
		),
		-p.yaw + (randf() - 0.5) * shake + 0.029 * heft * sway,
		(
			-lean * strafe_roll * sway
			+ (0.046 * foot + 0.052 * heft) * sway
			+ cos(walk) * pace * 0.006 * sway
			+ (randf() - 0.5) * shake
		)
	)
