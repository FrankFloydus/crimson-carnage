extends "res://gameplay/combat.gd"
const CONTACT = preload("res://items/Shadow.tscn")
const QUICK_MELEE_TIME = 0.33
var spawn_points = []
var supplies = []
var gates = []
var wave = 1
var part = 0.0
var unlocked = false


func index_level():
	for o in get_tree().get_nodes_in_group("supplies"):
		supplies.append(o)
	for e in find_children("*", "Node3D", true, false):
		if e.has_method("pose") and "form" in e and "wave" in e:
			spawn_points.append({"node": e, "origin": e.global_transform})
			e.hide()
	for gate in get_tree().get_nodes_in_group("gates"):
		gates.append(gate)
	gates.sort_custom(func(a, b): return a.get_meta("index") < b.get_meta("index"))


func reset_level():
	for a in rounds + debris:
		a.node.queue_free()
	for e in mob:
		e.shadow.queue_free()
	for a in pins:
		a.node.hide()
	mob.clear()
	drums.clear()
	pins.clear()
	rounds.clear()
	debris.clear()
	for point in spawn_points:
		point.node.hide()
		point.node.global_transform = point.origin
	for o in supplies:
		o.visible = true
		o.global_position = o.origin
		o.rotation = Vector3(0, o.phase, 0)
		o.animate(0)
		if o.kind == "drum":
			drums.append(
				{
					"node": o,
					"barrel": true,
					"k": -1,
					"r": 0.52,
					"h": 1.52,
					"pos": o.origin,
					"hp": o.barrel_health,
					"live": true,
					"fuse": 0.0,
					"v": Vector3.ZERO,
					"vy": 0.0,
					"ground": true,
					"launched": 0.0,
					"pin_time": 0.0
				}
			)
	for gate in gates:
		gate.close_gate()
	phys.update_gates()
	wave = 1
	part = 0.0
	quiet = 0.0
	unlocked = false
	fx.reset()


func spawn_enemy(node):
	var k: int = node.form % 4
	# The Butcher and Hare share a damage profile but have different silhouettes.
	# Read the Butcher's uniform rig scale once, including editor adjustments.
	var body_scale: float = node.rig.scale.y if node.form == 0 else 1.0
	var height: float = node.skin.mesh.get_aabb().end.y if node.form == 0 else [1.93, 2.31, 2.8, 4.2][k]
	var hp = profile.hp(k)
	var shadow = CONTACT.instantiate()
	add_child(shadow)
	var e = {
		"form": node.form,
		"node": node,
		"shadow": shadow,
		"pos": node.global_position,
		"barrel": false,
		"k": k,
		"body_scale": body_scale,
		"r": [0.49, 0.62, 0.78, 1.1][k] * body_scale,
		"h": height * body_scale,
		"hp": hp,
		"maxHp": hp,
		"v": Vector3.ZERO,
		"vy": 0.0,
		"ground": true,
		"delay": randf_range(0.72, 1.54),
		"atk": 0.0,
		"left_attack": true,
		"swing_end": -1.0,
		"hit": 0.0,
		"burn": 0.0,
		"phase": randf() * TAU,
		"stun": 0.0,
		"launched": 0.0,
		"kicked": false,
		"pin_time": 0.0,
		"stuck": 0.0,
		"alert": false,
		"side": 1 if randf() < 0.5 else -1,
		"plan": 0.0,
		"way": p.pos,
		"moved": 0.0,
		"ranged": false
	}
	shadow.scale = Vector3(e.r * 2.28, 1, e.r * 1.62)
	shadow.position = e.pos + Vector3.UP * 0.03
	node.show()
	node.rotation = Vector3(0, atan2(p.pos.x - e.pos.x, p.pos.z - e.pos.z), 0)
	mob.append(e)
	s.remaining = mob.size()
	if k == 3:
		s.boss = e
	if s.time > 0:
		fx.burst("spawn", e.pos + Vector3.UP, 1.0)
	return e


func spawn_wave():
	for point in spawn_points:
		var e = point.node
		if e.zone == s.stage and e.wave == wave:
			spawn_enemy(e)
	s.remaining = mob.size()
	if wave == 1:
		notice(str(s.stage + 1) + " / " + display.hud.zones[s.stage], 1.9)
	else:
		sound.play("roar3" if s.stage == 2 else "sigil")
		notice("THE BISHOP" if s.stage == 2 else "MORE MEAT", 1.25)


func check_slam(e, prev, dt):
	var speed = e.v.length()
	e.launched -= dt
	if speed < 7:
		return
	var axis = e.v.normalized()
	for barrel in drums:
		if (
			barrel.live
			and absf(barrel.pos.y - e.pos.y) < 1.55
			and Vector2(barrel.pos.x - e.pos.x, barrel.pos.z - e.pos.z).length() < barrel.r + e.r
		):
			e.launched = 0.0
			detonate(barrel)
			return
	if (e.pos - prev).dot(axis) > speed * dt * 0.61:
		return
	e.launched = 0.0
	e.v = Vector3.ZERO
	e.node.global_position = e.pos
	var setup = cfg.roles and e.kicked
	var impact = (
		roundf(6 + speed * 0.52) if setup else (roundf(8 + speed * 0.63) if cfg.roles else 34 + speed * 2)
	)
	var point = e.pos + Vector3.UP * e.h * 0.5
	hit(e, impact, false, axis, point, "wall")
	if setup and e.k < 2 and e.hp > 0:
		e.pin_time = profile.wall_window
		e.stun = maxf(e.stun, e.pin_time)
		e.atk = 0.0
	e.v = axis * (-1.25 if setup else -4.0)
	fx.burst("blood", point, 1.53, axis)
	local("slam", e.pos)
	rumble = maxf(rumble, 0.068)


func simulate_mobs(dt):
	var nearest = INF
	var last = null
	for i in range(mob.size() - 1, -1, -1):
		var e = mob[i]
		var k = e.k
		if e.hp <= 0:
			mob.remove_at(i)
			e.shadow.queue_free()
			continue
		if not s.awake:
			continue
		e.delay -= dt
		e.hit = maxf(0, e.hit - dt * 9)
		e.stun -= dt
		e.pin_time = maxf(0, e.pin_time - dt)
		if e.form == 0 and e.launched > 0.0:
			# A launch interrupts the visual recovery even if its wall
			# impact resets launched before the next rendered frame.
			e.swing_end = -1.0
		if e.burn > 0:
			var burn = minf(dt, e.burn)
			e.burn -= burn
			hit(e, burn * e.dot, false, Vector3.ZERO, e.pos + Vector3.UP * e.h * 0.64, "burn")
			if e.hp <= 0:
				continue
			if randf() < dt * 17:
				fx.burst("burn", e.pos + Vector3(randf() - 0.5, e.h * 0.52, randf() - 0.5))
		var gap: Vector3 = p.pos - e.pos
		gap.y = 0
		var dist = maxf(gap.length(), 0.001)
		if dist < nearest:
			nearest = dist
			last = e
		var origin = e.pos + Vector3.UP * e.h * 0.64
		var sight = p.pos + Vector3.UP * 1.18 - origin
		var l = sight.length()
		var los = phys.ray(origin, sight.normalized(), l) >= l - 0.08
		var close = [1.83, 0.0, 2.54, 3.3][k]
		var ranged = k == 1 or (k == 3 and dist > 3.32)
		var reach = 29 if ranged else close
		var aim = gap / dist
		var speed = walk_speed[k] * [0.85, 1.0, 1.17][cfg.diff]
		if (
			e.delay < 0
			and e.atk <= 0
			and dist < reach
			and los
			and e.stun <= 0
			and (ranged or absf(p.pos.y - e.pos.y) < 1.9)
		):
			if e.form == 4:
				e.left_attack = not e.left_attack
			if e.form == 4 or e.form == 0:
				e.swing_end = -1.0
			e.atk = 0.001
			e.ranged = ranged
			if not ranged:
				local("swipe", e.pos)
		if e.atk > 0:
			e.atk += dt / (0.49 if e.ranged else (QUICK_MELEE_TIME if k == 0 else 0.53))
			speed *= 0.21
			if e.atk >= 1:
				if e.ranged:
					if los:
						spit(e, 0.0)
						if k == 3:
							spit(e, -0.23)
							spit(e, 0.23)
							if e.hp < 500:
								spit(e, -0.46)
								spit(e, 0.46)
						local("spit", e.pos)
				elif los and dist < close + 0.34 and absf(p.pos.y - e.pos.y) < 2.05:
					hurt(melee_damage[k], e.pos)
				# Finish the visible stroke on hits and misses. Interruptions
				# cancel atk elsewhere and never start this recovery.
				if e.form == 4 or e.form == 0:
					e.swing_end = s.time
				e.atk = 0.0
				e.delay = (0.88 if k == 3 else (1.85 if k == 1 else 0.84)) * randf_range(0.88, 1.24)
				e.side *= -1
		elif not los or (absf(p.pos.y - e.pos.y) > 1.64 and p.ground) or e.stuck > 0.32:
			aim = phys.guide(e, p, s.time) - e.pos
			aim.y = 0
			aim = aim.normalized()
		elif k == 1 and dist < 13:
			aim = aim * (-1 if dist < 6 else 0.05) + Vector3(-aim.z, 0, aim.x) * e.side * 0.75
		elif dist < e.r + 0.7:
			speed = 0
		if e.burn > 0 and k < 3:
			speed *= e.slow
		if e.stun > 0 or s.time < 0.72:
			speed = 0
		if not e.alert and s.time > 0.72 and dist < 17:
			e.alert = true
			local("roar" + str(k), e.pos, 0.65)
		var separation = Vector3.ZERO
		for other in mob:
			var diff: Vector3 = e.pos - other.pos
			var space = e.r + other.r + 0.26
			if absf(diff.x) > space or absf(diff.z) > space:
				continue
			diff.y = 0
			var d = diff.length()
			if d < space and d > 0.001:
				separation += diff * ((space - d) * 5 / d)
		if dist < e.r + 0.47:
			separation -= gap * ((e.r + 0.47 - dist) * 19 / dist)
		var prev = e.pos
		phys.move(e, (aim * speed + separation + e.v) * dt, dt)
		var moved = Vector2(e.pos.x - prev.x, e.pos.z - prev.z).length()
		if e.launched > 0:
			check_slam(e, prev, dt)
			if e.hp <= 0:
				continue
		e.v *= exp(-dt * (2.54 if e.launched > 0 else 8))
		e.stuck = e.stuck + dt if speed > 2 and moved < dt * 0.53 else 0.0
		e.phase += moved * (1.57 if k >= 2 else 2.55) / e.body_scale
		e.moved += moved
	s.locate = null
	if last and mob.size() <= 2 and quiet > 6:
		var a = atan2(last.pos.x - p.pos.x, p.pos.z - last.pos.z) - p.yaw
		if cos(a) < 0.77 or nearest > 22:
			s.locate = a


func pose_enemies(dt):
	for e in mob:
		if e.hp <= 0:
			continue
		e.node.global_position = e.pos
		e.node.rotation.y = atan2(p.pos.x - e.pos.x, p.pos.z - e.pos.z)
		var light = 0.69 if e.pos.z < -11 and e.pos.z > -45 else 0.76
		e.node.pose(
			dt,
			{
				"time": s.time,
				"phase": e.phase,
				"move": minf(1, e.moved / (dt * 3 + 0.001)),
				"attack": e.atk,
				"left_attack": e.left_attack,
				"swing_recovery": (
					(s.time - e.swing_end) / QUICK_MELEE_TIME
					if e.swing_end >= 0.0 and e.launched <= 0.0
					else -1.0
				),
				"hit": e.hit,
				"wounds": 1 - e.hp / float(e.maxHp),
				"burn": minf(1, e.burn * 3),
				"light": light
			}
		)
		e.shadow.position = Vector3(e.pos.x, phys.height(e.pos, e.pos.y + 0.06) + 0.038, e.pos.z)
		e.moved = 0.0
		if e.ranged and e.atk > 0:
			fx.windup(
				"bishop" if e.k == 3 else ("eye" if e.form == 1 else "wraith"),
				e.pos + Vector3.UP * e.h * 0.685,
				e.atk
			)


func barrel_tick(o, dt):
	var prev = o.pos
	phys.move(o, o.v * dt, dt)
	o.node.global_position = o.pos + Vector3.UP * 0.012
	o.node.rotation.y += dt * 6.4
	var blocked = Vector2(o.pos.x - prev.x, o.pos.z - prev.z).length() < o.v.length() * dt * 0.72
	for e in mob + drums:
		if e.hp <= 0 or e.node == o.node or absf(e.pos.y - o.pos.y) > 1.5:
			continue
		if Vector2(o.pos.x - e.pos.x, o.pos.z - e.pos.z).length() < e.r + o.r:
			blocked = true
	if blocked:
		detonate(o)
	o.v *= exp(-1.36 * dt)


func progression(dt):
	for o in drums:
		if not o.live or o.fuse <= 0:
			continue
		if o.v.length_squared() > 0.01:
			barrel_tick(o, dt)
		o.fuse -= dt
		if o.fuse <= 0:
			detonate(o)
	for o in supplies:
		if not o.visible or o.kind == "drum":
			continue
		var d = o.global_position - p.pos
		if absf(d.y) > 1.4 or d.x * d.x + d.z * d.z > 1.3225:
			continue
		if o.kind == "med":
			var gain = mini(o.quantity, player.starting_health - p.hp)
			if gain <= 0:
				continue
			p.hp += gain
			notice("HEALTH +" + str(gain), 0.91)
		else:
			var idx = {"ammo": 1, "fuel": 2, "nails": 4}[o.kind]
			var count = mini(o.quantity, [0, 48, 320, 0, 240][idx] - p.ammo[idx])
			if count <= 0:
				continue
			p.ammo[idx] += count
			notice(["", "SHELLS +", "FUEL +", "", "NAILS +"][idx] + str(count), 0.91)
		s.flash = 0.18
		o.visible = false
		sound.play("collect")
		fx.burst("collect", o.global_position + Vector3.UP * 0.55)
	if mob.size() > 0:
		return false
	part += dt
	var later = false
	for point in spawn_points:
		if point.node.zone == s.stage and point.node.wave > wave:
			later = true
			break
	if later:
		if part > wave_delay:
			wave += 1
			part = 0.0
			quiet = 0.0
			spawn_wave()
		return false
	if s.stage >= gates.size():
		return part > 0.76
	var gate = gates[s.stage]
	if not unlocked:
		gate.open_gate()
		unlocked = true
		notice("GATE OPEN", 2.55)
		sound.play("door")
		rumble = 0.04
	var goal = gate.global_position
	if p.pos.z < goal.z - 1:
		s.stage += 1
		wave = 1
		part = 0.0
		quiet = 0.0
		unlocked = false
		spawn_wave()
	elif part > 3:
		var a = atan2(goal.x - p.pos.x, p.pos.z - goal.z) - p.yaw
		if cos(a) < 0.94 or p.pos.distance_to(goal) > 7:
			s.locate = a
	return false
