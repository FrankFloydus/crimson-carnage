extends SceneTree
## Integrated gameplay checks. Uses the real player, scene colliders and combat code.
var game
var failures = []
var checks = 0
var step = 1.0 / 120.0


func _init():
	call_deferred("run")


func check(test, note):
	checks += 1
	if not test:
		failures.append(note)
		push_error(note)


func advance(sec, axis = Vector2.ZERO, hop = false):
	for i in roundi(sec / step):
		game.simulate(step, axis, Vector2.ZERO, hop and i == 0)


func equip(i):
	game.change_weapon(i)
	advance(0.25)
	check(game.s.weapon == i, "Equip " + str(i))


func isolate():
	game.start()
	for e in game.mob:
		e.stun = 300.0
		e.pos = Vector3(10, 0, 1)
		e.node.position = e.pos
	game.p.hp = 1000
	game.p.pos = Vector3(0, 0, 16)
	game.p.yaw = 0.0
	game.p.pitch = 0.0
	var target = game.mob[0]
	target.pos = Vector3(0, 0, 14.35)
	target.node.position = target.pos
	advance(0.04)
	return target


func run():
	game = load("res://levels/TheTithe.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.settings_path = "user://regression.cfg"
	game.cfg.diff = 1
	game.cfg.roles = true
	game.cfg.slam = true
	game.apply_settings()
	await physics_frame
	await physics_frame
	check(game.phys.blockers.size() >= 121, "Level colliders")
	check(game.gates.size() == 2, "Gates")
	check(game.supplies.size() == 45, "Pickup instances")
	check(game.spawn_points.size() == 35, "Enemy instances")
	game.start()
	advance(0.5, Vector2.UP * -1)
	check(
		absf(game.p.v.z + 10.9) < 0.02 and absf(game.p.pos.z - 13.15) < 0.20,
		"Acceleration " + str(game.p.pos)
	)
	advance(0.4, Vector2.ZERO, true)
	check(game.p.pos.y > 2.16 and game.p.pos.y < 2.26, "Jump apex " + str(game.p.pos))
	advance(0.53)
	check(game.p.ground, "Landing")
	game.start()
	game.p.pos = Vector3(11.44, 0, 12.4)
	advance(0.84, Vector2(0, 1))
	check(absf(game.p.pos.y - 2.28) < 0.02, "Ramp traversal " + str(game.p.pos))
	check(absf(game.phys.height(Vector3(-5, 0, 2)) - 1.7) < 0.01, "Crate height")
	var item = game.supplies.filter(func(o): return o.kind == "ammo")[0]
	item.global_position = Vector3(-5, 1.7, 2)
	game.p.pos = Vector3(-5, 0, 2)
	game.progression(0.01)
	check(item.visible, "Pickup cannot be collected from below")
	game.p.pos = Vector3(-5, 1.7, 2)
	game.progression(0.01)
	check(not item.visible and game.p.ammo[1] == 28, "On-crate pickup")
	item.global_position = item.origin
	var actor = isolate()
	equip(0)
	game.p.pitch = -0.3
	game.tap = true
	advance(0.06)
	check(actor.hp == 44 and game.p.clip[0] == 11, "Pistol body hit " + str(actor.hp))
	game.reload_tap = true
	advance(1.13)
	check(game.p.clip[0] == 12 and game.s.load == null, "Reload")
	actor = isolate()
	game.tap = true
	advance(0.65)
	check(game.s.kills == 1 and game.p.ammo[1] == 17, "Shotgun burst")
	game.tap = true
	advance(0.52)
	check(game.p.ammo[1] == 17, "Early shotgun input rejected")
	actor = isolate()
	equip(2)
	game.fire_held = true
	advance(0.12)
	game.fire_held = false
	check(actor.burn > 0 and actor.hp < 58, "Fire cone")
	var before = actor.hp
	advance(0.25)
	check(actor.hp < before, "Afterburn")
	actor = isolate()
	equip(3)
	game.tap = true
	advance(0.2)
	check(game.s.stop > 0 and actor.hp == 12, "Mace hit stop " + str(actor.hp))
	actor = isolate()
	equip(3)
	advance(0.45, Vector2.ZERO, true)
	game.tap = true
	advance(0.44)
	check(game.s.slam and game.s.overhead and game.p.ground and game.s.kills > 0, "Slam and impact")
	actor = isolate()
	game.p.yaw = PI
	actor.pos = Vector3(0, 0, 17.65)
	equip(4)
	game.boot = true
	advance(0.12)
	check(game.s.stop > 0 and game.s.bootHit, "Kick hit stop")
	advance(0.48)
	check(actor.hp > 0 and actor.pin_time > 0, "Wall combo window " + str(actor.pos))
	game.tap = true
	advance(0.36)
	check(game.pins.size() == 1 and game.s.kills > 0, "Pin " + str(actor.hp) + " " + str(actor.pos))
	game.start()
	check(game.pins.is_empty() and game.rounds.is_empty(), "Clean restart")
	var barrel = game.drums[0]
	game.hit(barrel, 34, false, Vector3.FORWARD, barrel.pos, "bullet")
	check(not barrel.live, "Barrel explosion")
	game.start()
	for stage in 3:
		check(game.s.stage == stage, "Zone " + str(stage))
		for wave in 2:
			check(
				game.mob.size() == [[5, 5], [6, 7], [7, 5]][stage][wave],
				"Wave " + str(stage) + "." + str(wave + 1) + " count " + str(game.mob.size())
			)
			for e in game.mob:
				game.hit(e, 2000.0, false, Vector3.FORWARD, e.pos + Vector3.UP, "bullet")
			advance(0.94)
		if stage < 2:
			var gate = game.gates[stage]
			check(gate.open, "Gate unlocked " + str(stage))
			for i in 124:
				gate._physics_process(0.01)
			await physics_frame
			await physics_frame
			game.p.pos = gate.global_position + Vector3.BACK * 2
			game.p.yaw = 0
			game.p.v = Vector3.ZERO
			advance(0.46, Vector2(0, 1))
	check(game.s.kills == 35 and game.page == "win", "Win " + str(game.s.kills) + " " + game.page)
	game.start()
	game.hurt(500, game.p.pos)
	advance(0.01)
	check(game.page == "dead", "Death")
	game.start()
	check(game.p.hp == 100 and game.mob.size() == 5 and not game.gates[0].open, "Replay")
	for area in [1, 2]:
		game.start_zone = area
		game.start()
		advance(0.06)
		check(game.mob.size() == [5, 6, 7][area] and game.p.pos.z < -11, "Test entry " + str(area))
		check(game.display.finish.get_shader_parameter("armed"), "Weapon pass")
	print("INTEGRATION ", checks, " checks, failures ", failures)
	game.sound.stop_all()
	await create_timer(0.21).timeout
	quit(0 if failures.is_empty() else 1)
