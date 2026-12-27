extends Node3D
## Shared hit logic, lateral push, direct damage, explosions and swept rounds.
@export_group("Tuning profiles")
@export var rules: Resource
@export var classic: Resource
@export_group("Encounters")
@export var wave_delay := 0.86
@export var walk_speed := Vector4(4.75, 3.35, 3.94, 4.83)
@export var melee_damage := Vector4(11, 0, 21, 30)
@onready var player = $Player
@onready var fx = $Effects
@onready var sound = $Sound
@onready var world = $Architecture
var phys = preload("res://gameplay/motion.gd").new()
var display = preload("res://render/display.gd").new()
var cfg = {
	"res": 360,
	"fov": 76,
	"sense": 6,
	"bob": 10,
	"shake": 8,
	"diff": 1,
	"audio": 8,
	"music": 5,
	"slam": true,
	"numbers": true,
	"roles": true
}
var s: Dictionary
var p: Dictionary
var profile
var mob = []
var drums = []
var rounds = []
var pins = []
var debris = []
var quiet = 0.0
var iframes = 0.0
var rumble = 0.0
var page = "home"


func notice(text, t = 1.6):
	s.notice = text
	s.noticeT = t


func local(key, at, gain = 1.0):
	var d: Vector3 = at - p.pos
	d.y = 0
	var l = d.length()
	sound.play(
		key, gain * minf(1, 10 / (l + 0.05)), clampf(d.dot(player.right()) / (l + 0.5), -0.88, 0.88)
	)


func hurt(amount, at):
	if iframes > 0 or p.hp <= 0 or page != "game":
		return
	iframes = 0.31
	s.damage = 0.5
	p.hp = maxi(0, p.hp - roundi(amount * [0.55, 1.0, 1.42][cfg.diff]))
	var d: Vector3 = p.pos - at
	d.y = 0
	p.v += d * (4 / (d.length() + 0.1))
	rumble = maxf(rumble, 0.068)
	sound.play("hurt")


func shock(at, scale_factor = 1.0):
	var d: Vector3 = at - p.pos
	d.y = 0
	world.blast(at, scale_factor)
	rumble = maxf(rumble, 0.152 * scale_factor * maxf(0, 1 - d.length() / 24))
	s.glare = maxf(
		s.glare, 0.24 * maxf(0, 1 - d.length() / 20) * maxf(0.12, player.forward().dot(d.normalized()))
	)


func detonate(o):
	if not o.live:
		return
	o.live = false
	o.hp = 0
	o.node.visible = false
	var at = o.pos + Vector3.UP * 0.85
	local("boom", at, 1.35)
	fx.burst("boom", at, 1.35)
	shock(at)
	for a in drums:
		if not a.live or a.fuse > 0:
			continue
		var dr = a.pos - o.pos
		var length = dr.length()
		if length < 7.2 and phys.ray(at, dr.normalized(), length) >= length - 0.1:
			a.fuse = 0.084 + 0.022 * length
	var distance = Vector2(p.pos.x - o.pos.x, p.pos.z - o.pos.z).length()
	if distance < 5:
		hurt((5 - distance) * 9, at)
	for e in mob:
		var offset: Vector3 = e.pos - o.pos
		offset.y = 0
		var l = offset.length()
		if l < o.node.explosion_radius:
			hit(
				e,
				(o.node.explosion_radius - l) * 40,
				false,
				(offset + Vector3.UP * 0.9).normalized(),
				at,
				"blast"
			)


func new_projectile(kind, at, dir):
	var mesh = fx.projectile(kind)
	if not mesh.get_parent():
		add_child(mesh)
	mesh.global_position = at
	if not dir.is_zero_approx():
		mesh.global_basis = (
			Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT).scaled(mesh.scale)
		)
	return mesh


func stuck(at, dir):
	if debris.size() >= 80:
		debris.pop_front().node.queue_free()
	var node = new_projectile("stuck", at + dir * 0.08, dir)
	debris.append({"node": node, "end": s.time + 17.0})


func pin(e, dir, point):
	if e.k >= 2 or absf(dir.y) > 0.49 or dir.is_zero_approx():
		return false
	var fly = e.k == 1
	var orb = e.form == 5
	var size: float = e.body_scale
	var anchor = clampf(point.y - e.pos.y, 1.4 if fly else 1.04 * size, 1.59 if fly else 1.32 * size)
	var origin = e.pos + Vector3.UP * anchor
	var contact = phys.cast(origin, dir, 8.0)
	if not contact or contact.position.distance_to(origin) < 0.28:
		return false
	var n = contact.normal
	if absf(n.y) > 0.05 or n.dot(dir) > -0.63 or phys.material(contact) == "gate":
		return false
	for signum in [-1, 1]:
		var side = origin + Vector3.UP.cross(n) * signum * (0.86 if orb else 0.64 * size)
		var test = phys.cast(side, dir, 8.0)
		if not test or absf((test.position - contact.position).dot(n)) > 0.08:
			return false
	var gap = 0.518 if orb else (0.312 if fly else 0.245 * size)
	var end: Vector3 = contact.position + n * gap
	var low = phys.height(end, contact.position.y + 0.2) + anchor + (-0.04 if fly else 0.16)
	if low - end.y > 0.68:
		return false
	end.y = maxf(low, end.y + 0.245) - anchor
	var length = origin.distance_to(contact.position)
	if pins.size() >= 12:
		pins.pop_front().node.hide()
	pins.append(
		{
			"node": e.node,
			"pos": e.pos,
			"finish": end,
			"normal": n,
			"at": contact.position,
			"dir": dir,
			"t": 0.0,
			"duration": 0.07 + length * 0.025,
			"arc": 0.085 + length * 0.029,
			"yaw": e.node.rotation.y
		}
	)
	e.node.pose(0.0, {"wounds": 1.0, "time": s.time, "light": 0.6, "phase": e.phase})
	return true


func pin_tick(dt):
	for a in pins:
		if a.t > a.duration + 1.25:
			continue
		var moving = a.t < a.duration
		a.t += dt
		var u = minf(1.0, a.t / a.duration)
		a.node.global_position = a.pos.lerp(a.finish, u) + Vector3.UP * (4 * u * (1 - u) * a.arc)
		a.node.rotation = Vector3(0.17 * u, lerp_angle(a.yaw, atan2(a.normal.x, a.normal.z), u), 0.12 * u)
		if moving and u >= 1:
			fx.burst("pin", a.at + a.normal * 0.09, 1.7, a.dir)
			fx.stain(a.at, a.normal, 1.7)
			stuck(a.at, a.dir)
			local("nailStick", a.at, 0.9)
	while debris and debris[0].end < s.time:
		debris.pop_front().node.queue_free()


func hit(e, amt, head, dir, point, kind, primed = false):
	if e.hp <= 0:
		return
	if e.barrel:
		e.hp -= amt
		if e.hp <= 0:
			detonate(e)
		return
	var tick = kind == "burn"
	var blast = kind == "blast"
	var fire = kind == "fire" or blast
	var caught = primed and pin(e, dir, point)
	if caught:
		amt = maxf(amt, e.hp)
	e.hp -= amt
	if cfg.numbers:
		display.damage(
			point, amt, head, -s.swingDir if kind == "sweep" else 0, e.node.get_instance_id(), kind
		)
	if not tick:
		e.hit = 0.14 if fire else 1.0
		if s.hitmark <= 0:
			s.lethal = false
		s.hitmark = maxf(0.117, s.hitmark)
		if fire:
			e.burn = profile.burn_time
			e.dot = profile.burn_dps
			e.slow = profile.speed_multiplier
		e.v += dir * minf(6, amt * 0.11) / (3 if e.k >= 2 else 1)
		e.v.y = 0
		if e.k == 0 and amt > 24:
			e.stun = maxf(e.stun, 0.12)
		if not fire or randf() < 0.4:
			fx.burst("puncture" if kind == "nail" else "blood", point, 1.35 if head else 0.74, dir)
		local("head" if head else "hit", e.pos, 0.48 if fire else 0.73)
	if e.hp > 0:
		return
	var big = e.k >= 2
	var dist = Vector2(p.pos.x - e.pos.x, p.pos.z - e.pos.z).length()
	var body = e.pos + Vector3.UP * e.h * (0.68 if e.k == 1 else 0.54)
	var pinned = caught or (kind == "nail" and not primed and pin(e, dir, point))
	if not pinned:
		fx.scatter(e.node, e.form, dir, blast or e.k == 3)
		fx.burst("kill", body, 1.94 if big else (1.56 if head or blast else 1.15), dir)
		local("splatter", e.pos, 1 if big or blast or head else 0.73)
		e.node.hide()
	e.shadow.hide()
	if e.k == 3:
		fx.burst("boom", body, 2.0)
		sound.play("boom")
		shock(body, 1.65)
	var delta: Vector3 = e.pos - p.pos
	delta.y = 0
	if dist < 5.4 and player.forward().dot(delta.normalized()) > 0.2:
		s.spray = maxf(s.spray, minf(1.05, 1.59 - dist * 0.243))
		s.burstSeed = randi_range(1, 100000)
		display.hands.splash(s.spray)
	rumble = maxf(rumble, (0.105 if big else 0.062) * maxf(0, 1 - dist / 14))
	local("kill", e.pos)
	s.lethal = true
	s.hitmark = 0.18
	s.kills += 1
	s.remaining -= 1
	s.chainT = 2.3
	s.chain += 1
	quiet = 0.0


func trace(origin: Vector3, dir: Vector3, distance: float, line: float):
	var wall = phys.cast(origin, dir, distance)
	if wall:
		distance = origin.distance_to(wall.position)
	var target = null
	var head = false
	for group in [mob, drums]:
		for e in group:
			if e.hp <= 0:
				continue
			var eye = e.k == 1
			var box = AABB(
				e.pos + Vector3(-e.r, 0.8 if eye else 0.0, -e.r),
				Vector3(e.r * 2, 1.42 if eye else e.h, 2 * e.r)
			)
			var crossing = box.intersects_segment(origin, origin + dir * distance)
			if crossing == null:
				continue
			var d = origin.distance_to(crossing)
			if d >= distance:
				continue
			distance = d
			target = e
			var h = crossing.y - e.pos.y
			head = absf(h - 1.58) < 0.29 if eye else h / e.h > line
	return {
		"target": target,
		"head": head,
		"d": distance,
		"wall": wall,
		"point": origin + dir * maxf(0, distance - 0.02)
	}


func emit_nail(origin, dir):
	var angle = randf() * TAU
	var spread = sqrt(randf()) * 0.021 * s.pressure
	var right = player.right()
	var axis = (
		(
			dir
			+ right * cos(angle) * spread
			+ right.cross(dir) * (s.pressure * 0.014 + sin(angle) * spread)
		)
		. normalized()
	)
	var m = new_projectile("nail", origin, axis)
	rounds.append(
		{
			"node": m,
			"pos": origin,
			"axis": axis,
			"left": 77.0,
			"profile": profile,
			"speed": profile.nail_speed,
			"nail": true,
			"traveled": 0.0
		}
	)


func spit(e, angle):
	var kind = "bishop" if e.k == 3 else ("eye" if e.form == 1 else "wraith")
	var origin = e.pos + Vector3.UP * (e.h * 0.685)
	var dir = (p.pos + p.v * 0.12 + Vector3.UP - origin).normalized().rotated(Vector3.UP, angle)
	var speed = (15.0 if e.k == 3 else 11.4) * [0.88, 1.0, 1.12][cfg.diff]
	var m = new_projectile(kind, origin, dir)
	rounds.append(
		{
			"node": m,
			"pos": origin,
			"axis": dir,
			"left": 4 * speed,
			"speed": speed,
			"nail": false,
			"kind": kind,
			"whistled": false,
			"damage": 19 if e.k == 3 else 12
		}
	)


func update_rounds(dt):
	for i in range(rounds.size() - 1, -1, -1):
		var a = rounds[i]
		var dist = minf(a.left, dt * a.speed)
		var gone = false
		if a.nail:
			var r = trace(a.pos, a.axis, dist, a.profile.head_line)
			if r.target:
				var e = r.target
				var combo = a.profile.pin_enabled and e.pin_time > 0
				var bonus = combo or (not a.profile.pin_enabled and e.launched > 0 and not e.ground)
				var amt = (
					(a.profile.nail_head if r.head and not e.barrel else a.profile.nail_body)
					* (a.profile.multiplier if bonus else 1)
				)
				hit(e, amt, r.head, a.axis, r.point, "nail", combo)
				if e.barrel and e.live:
					fx.burst("metal", r.point, 0.48, -a.axis)
				gone = true
			elif r.wall:
				var surface = phys.material(r.wall)
				fx.burst("metal" if surface == "gate" else "sparks", r.point, 0.49, r.wall.normal)
				local("nailStick", r.point, 0.78)
				if surface != "gate":
					stuck(r.point, a.axis)
				gone = true
			a.pos += a.axis * dist
			a.traveled += dist
		else:
			gone = phys.ray(a.pos, a.axis, dist + 0.14) < dist + 0.13
			a.pos += a.axis * dist
			var delta = a.pos - p.pos - Vector3.UP * 1.42
			var l = delta.length()
			if not gone and not a.whistled and l < 2.66 and l > 0.72 and delta.dot(a.axis) >= 0:
				a.whistled = true
				sound.play(
					"whizz",
					0.82 * (1 - (l - 0.72) * 0.43),
					clampf(delta.dot(player.right()) / 0.91, -1, 1)
				)
			if (
				not gone
				and Vector2(delta.x, delta.z).length() < 0.72
				and delta.y >= -1.56
				and delta.y < 0.47
			):
				hurt(a.damage, a.pos)
				gone = true
			if gone or a.left <= dist:
				fx.burst(a.kind, a.pos, 1.1, -a.axis)
		a.left -= dist
		if gone or a.left <= 0.0001:
			a.node.queue_free()
			rounds.remove_at(i)
		else:
			a.node.global_position = a.pos
	pin_tick(dt)
