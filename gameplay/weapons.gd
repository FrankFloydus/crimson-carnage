extends "res://gameplay/encounters.gd"
var swap = 0.0
var next_weapon = 1
var once = false
var cd = 0.0
var burst = 0
var fired = false
var flash = 0.0
var windup = 1.0
var released = false
var fire_held = false
var tap = false
var boot = false
var reload_tap = false


func change_weapon(w: int):
	if w == next_weapon or w < 0 or w > 4:
		return
	s.load = null
	s.wantLoad = false
	s.swing = 10.0
	s.overhead = false
	s.slam = false
	next_weapon = w
	swap = 0.21
	sound.play("switch")
	once = false


func falling():
	return s.slam and s.swing < 0.235


func clearance():
	return maxf(0, p.pos.y - phys.height(p.pos, p.pos.y + 0.085))


func eta():
	return (sqrt(p.vy * p.vy + 56 * clearance()) + p.vy) / 28.0


func advance_slam(t, dt):
	if t < 0.13:
		t += dt * windup
		if t < 0.13:
			return t
		if not p.ground:
			var speed = clearance() / 0.105 - 1.47
			p.vy = minf(p.vy - 5.5, -clampf(speed, 13, 30))
		t = 0.13
		dt = 0.0
	var delay = 0.0 if p.ground else eta()
	if not released:
		if delay > 0.109:
			return 0.13
		released = true
		sound.play("chop")
	return maxf(t, minf(t + dt * 1.85, minf(0.235 - delay, 0.235 if p.ground else 0.232)))


func strike(kick: bool):
	var f = player.forward()
	var origin = p.pos + Vector3.UP * (1.02 if kick else 1.32)
	var overhead = not kick and s.overhead
	var slam = overhead and s.slam
	var reach = 2.16 if kick else 2.55
	var targets = []
	for e in mob + drums:
		if e.hp <= 0:
			continue
		var gap: Vector3 = e.pos - p.pos
		gap.y = 0
		var h = maxf(0.01, gap.length())
		var a = gap.dot(f)
		var b = absf(gap.dot(player.right()))
		var width = 0.22 + 0.255 * a if kick else (0.36 + 0.39 * a if overhead else 0.42 + 0.79 * a)
		var under = slam and h < p.r + e.r + 0.15
		if not under and (h > reach + e.r or a < -0.05 or b > e.r * 0.76 + width):
			continue
		var y = origin.y + sin(p.pitch) * minf(h, 2)
		if slam:
			y = maxf(p.pos.y + 0.18, y)
		var low = e.pos.y + (0.79 if e.k == 1 else 0.085)
		var high = e.pos.y + e.h - 0.06
		if y < low - 0.49 or y > high + (1.66 if overhead else 0.45):
			continue
		var impact = e.pos - gap * (e.r * 0.93 / h)
		impact.y = clampf(y, low, high)
		var path = impact - origin
		if phys.ray(origin, path.normalized(), path.length()) < path.length() - 0.035:
			continue
		var dir = (gap / h).lerp(f, 0.63 if kick else 0.25).normalized()
		targets.append({"e": e, "at": impact, "dir": dir, "score": h + 0.67 * b})
	targets.sort_custom(func(a, b): return a.score < b.score)
	if slam:
		var touch = phys.cast(origin, (f * 0.81 - Vector3.UP).normalized(), 2.4)
		if touch:
			fx.burst("slam", touch.position + Vector3.UP * 0.025, 0.68 if targets else 1.55)
		sound.play("stomp", 0.85 if targets else 1)
		if not targets:
			sound.play("clang", 0.46)
			s.stop = 0.037
			rumble = maxf(rumble, 0.071)
			return false
	if not targets:
		var wall = phys.cast(origin, player.aim(), reach)
		if not wall:
			return false
		fx.burst("sparks", wall.position, 0.74 if kick else 1.1, wall.normal)
		s.stop = 0.02 if kick else 0.052
		sound.play("bootHit" if kick else "clang", 0.66)
		rumble = maxf(rumble, 0.046)
		return true
	var count = 0
	for a in targets:
		var e = a.e
		if e.hp <= 0:
			continue
		if e.barrel:
			if kick:
				e.v = a.dir * 23
				e.vy = 4.4
				e.ground = false
				e.fuse = minf(0.57, e.fuse) if e.fuse > 0 else 0.57
				sound.play("clang")
			else:
				detonate(e)
		else:
			var amt = profile.cleave if count else profile.sweep
			if overhead:
				amt = profile.shock if count else profile.slam
			if kick:
				amt = profile.kick
			hit(
				e,
				amt,
				false,
				a.dir,
				a.at,
				"kick" if kick else ("slam" if slam else ("chop" if overhead else "sweep"))
			)
			if e.hp > 0:
				var power = (profile.push if kick else 13.0) * [1.0, 1.05, 0.57, 0.21][e.k]
				e.v = a.dir * power
				e.vy = minf(6.6, power * 0.263)
				e.ground = false
				e.stun = 0.085 if e.k == 3 else (0.58 if kick else 0.305)
				e.launched = 0.55 if kick else 0.26
				e.kicked = kick
				e.pin_time = profile.opening if kick and e.k < 2 else 0
				e.atk = 0.0
				e.delay = maxf(e.delay, e.stun + 0.14)
		count += 1
		if count >= (1 if kick else 3):
			break
	s.hitmark = maxf(0.14, s.hitmark)
	s.stop = 0.035 if kick else 0.084
	s.kick = maxf(s.kick, 0.45 if kick else 0.76)
	p.v -= f * (3.5 if kick else 1.3)
	sound.play("bootHit" if kick else "maceHit")
	rumble = maxf(rumble, 0.092 if kick else 0.119)
	return true


func begin_reload(w):
	s.wantLoad = false
	if w != 0 and w != 2:
		return
	s.load = {"kind": "mag" if w == 0 else "vent", "t": 0.0, "duration": 0.866 if w == 0 else 0.61}
	sound.play("flip", 0.84 if w == 0 else 0.47)


func cycle_cues(t, dt):
	for entry in [
		[0.255, "pull", 1, 0],
		[0.425, "extract", 0.93, -0.33],
		[0.455, "extract2", 0.90, 0.33],
		[0.722, "push", 1, 0],
		[0.81, "lockUp", 1, 0]
	]:
		if t < entry[0] and t + dt >= entry[0]:
			sound.play(entry[1], entry[2], entry[3])
	if t < 0.355 and t + dt >= 0.355:
		rumble = maxf(rumble, 0.011)
	if t < 0.81 and t + dt >= 0.81:
		rumble = maxf(rumble, 0.019)


func advance_weapons(dt):
	if swap > 0:
		swap = maxf(0, swap - dt)
		if swap < 0.105 and s.weapon != next_weapon:
			s.weapon = next_weapon
			cd = 0
	if tap and (next_weapon != 1 or s.cycle + dt >= 0.92):
		once = true
	if boot:
		s.wantBoot = 0.14
	if reload_tap and not s.load and (next_weapon == 0 or next_weapon == 2):
		s.wantLoad = true
	tap = false
	boot = false
	reload_tap = false
	var w = s.weapon
	if s.wantBoot > 0 and s.boot >= 0.435:
		s.boot = 0.0
		s.bootHit = false
		s.wantBoot = 0.0
		s.load = null
		s.wantLoad = false
		if s.swing < (0.235 if s.overhead else 0.19):
			s.swing = 10.0
			s.overhead = false
			s.slam = false
		sound.play("kick")
	s.wantBoot -= dt
	if s.boot < 0.112 and s.boot + dt >= 0.112:
		s.bootHit = strike(true)
		if s.bootHit:
			s.boot = 0.112 - dt
	var contact = 0.235 if s.overhead else 0.19
	if s.swing < contact and w == 3:
		var age = advance_slam(s.swing, dt) if s.slam else s.swing + dt
		if s.overhead and not s.slam and s.swing < 0.13 and age >= 0.13:
			sound.play("chop")
		if age >= contact:
			s.maceHit = strike(false)
			s.swing = contact if s.maceHit or s.slam else age
			if s.slam:
				player.land = 1.36
				player.step = 0.22
				cd = maxf(cd, 0.53 - contact)
		else:
			s.swing = age
	else:
		s.swing += dt
	if w == 1 and s.cycle < 1.10 and swap <= 0:
		cycle_cues(s.cycle, dt)
	s.boot += dt
	s.cycle += dt
	s.nailAge += dt
	s.ventAge += dt
	if (
		burst
		and (not fire_held or swap > 0 or s.boot < profile.recovery or p.ammo[4] < 1)
		and s.nailAge >= 0.056
	):
		sound.play("vent", minf(0.95, 0.37 + 0.145 * burst), 0.1)
		s.ventAge = 0
		burst = 0
	if not burst:
		s.pressure = maxf(0, s.pressure - 3.6 * dt)
	if swap > 0 or s.boot < (profile.recovery if w == 4 else 0.303) or falling():
		return
	if w == 1 and s.cycle < 1.10 - 0.00000001:
		return
	if not s.load and cd <= 0 and (s.wantLoad or (w == 0 and p.clip[0] == 0)):
		begin_reload(w)
	var a = s.load
	if a:
		a.t += dt
		if a.kind == "mag":
			if a.t >= 0.148 and a.t - dt < 0.148:
				sound.play("magOut")
			if a.t >= 0.511 and a.t - dt < 0.511:
				p.clip[0] = 12
				sound.play("magIn")
				rumble = maxf(rumble, 0.017)
			if a.t >= 0.656 and a.t - dt < 0.656:
				sound.play("rack")
		elif a.t >= 0.285 and a.t - dt < 0.285:
			sound.play("switch", 0.57)
		if a.t >= a.duration or (once and (w == 2 or p.clip[0] > 0)) or (fire_held and w == 2):
			s.load = null
	if not s.load and cd <= 0 and (fire_held or once):
		once = false
		s.wantLoad = false
		fire()


func surface_fx(wall):
	match phys.material(wall):
		"gate", "metal", "rust", "iron":
			return "metal"
		"beam", "wood", "crate", "planks", "boards":
			return "wood"
		"ground", "earth", "dirt", "mud":
			return "dirt"
		_:
			return "stone"


func fire():
	var w = s.weapon
	if w == 3:
		s.overhead = not p.ground and p.vy < 0
		s.slam = s.overhead and cfg.slam
		if s.slam:
			windup = clampf(0.32 / maxf(0.01, eta()), 1, 1.6)
			released = false
		if not s.overhead:
			s.swingDir *= -1
			sound.play("mace")
		s.swing = 0.0
		s.maceHit = false
		cd = 0.53
		return
	if p.ammo[w] < 1:
		sound.play("dry")
		change_weapon(0)
		return
	var o = player.eye()
	var v = player.aim()
	if w == 4:
		cd = profile.nail_interval + (maxf(-0.01, cd) if burst else 0)
		emit_nail(o, v)
		p.ammo[w] -= 1
		fired = true
		burst += 1
		s.feedIndex += 1
		s.nailAge = 0.0
		s.ventAge = 10.0
		s.pressure = minf(1, s.pressure + 0.125)
		s.kick = 0.15 + 0.092 * s.pressure
		flash = 0.25
		rumble = maxf(rumble, 0.012 + 0.007 * s.pressure)
		sound.play("nail")
		return
	if w == 0:
		if p.clip[0] < 1:
			begin_reload(w)
			return
		p.clip[0] -= 1
	else:
		p.ammo[w] -= 1
	if w == 1:
		s.cycle = 0.0
	cd = [profile.pistol_interval, 0.0, profile.flame_interval][w]
	fired = true
	s.kick = [0.43, 1.0, 0.115][w]
	flash = 0.48 if w == 2 else 1.0
	rumble = maxf(rumble, [0.019, 0.044, 0.009][w])
	sound.play(["pistol", "shotgun", "flame"][w])
	if w == 2:
		var d = phys.ray(o, v, profile.reach)
		var muzzle = o + v * minf(1.34, d) + player.right() * 0.16 - Vector3.UP * 0.18
		if d > 1.3:
			fx.flame(muzzle, v, d - 1.3)
		for e in mob + drums:
			if e.hp <= 0:
				continue
			var point = e.pos + Vector3.UP * e.h * 0.64
			var to = point - o
			var l = to.length()
			var dot = to.dot(v)
			if dot < -0.24 or l > profile.reach or l * l - dot * dot > pow(0.65 + e.r + 0.132 * l, 2):
				continue
			if phys.ray(o, to.normalized(), l) < l - 0.23:
				continue
			hit(e, 10 if e.barrel else profile.fire_damage, false, v, point, "fire")
		if d < profile.reach:
			fx.burst("burn", o + v * (d - 0.1))
		return
	var lucky = false
	for i in 13 if w == 1 else 1:
		var dir = v
		if i:
			var a = i * 2.399 + (randf() - 0.5) * 0.56
			var b = profile.spread * sqrt(i / 12.0)
			dir = (v + player.right() * cos(a) * b + Vector3.UP * sin(a) * b).normalized()
		var r = trace(o, dir, 77, profile.head_line)
		if r.target:
			lucky = true
			var amount = profile.pistol_head if r.head else profile.pistol_body
			if w == 1:
				amount = profile.pellet(r.d) * (1.8 if r.head else 1.0)
			if r.target.barrel:
				amount = 16 if w == 1 else 34
			hit(r.target, amount, r.head, dir, r.point, "pellets" if w == 1 else "bullet")
		elif r.wall and i < 6:
			fx.burst(surface_fx(r.wall), r.point, 0.65, r.wall.normal)
	if not lucky:
		sound.play("ricochet", 0.37)
