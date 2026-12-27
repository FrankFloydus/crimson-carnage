extends "res://gameplay/weapons.gd"
## Play this scene directly (F6) or start the project (F5).
## Input and integration are sampled every rendered frame. Simulation substeps
## stay below 10 ms even when rendering slows down.
@export_group("Playtest")
@export var skip_title := false
@export_enum("Farm", "Slaughterhouse", "Churchyard") var start_zone: int = 0
@export var target_fps := 240
var mouse = Vector2.ZERO
var hop = false
var menu_time = 0.0
var records = [0.0, 0.0, 0.0]
var settings_path = "user://preferences.cfg"
var quitting = false
var pause_on_blur = true


func _ready():
	Engine.max_fps = target_fps
	get_tree().auto_accept_quit = false
	Input.use_accumulated_input = false
	var prefs = ConfigFile.new()
	if prefs.load(settings_path) == OK:
		for k in cfg:
			cfg[k] = prefs.get_value("game", k, cfg[k])
		records = prefs.get_value("game", "best", records)
	add_child(display)
	display.setup(self, cfg)
	display.hud.action.connect(action)
	display.hud.cue.connect(func(key): sound.play(key))
	get_viewport().size_changed.connect(func(): display.resize(cfg))
	phys.setup(self)
	index_level()
	apply_settings()
	prepare()
	if skip_title:
		start()
	else:
		change_page("home")


func apply_settings():
	profile = rules if cfg.roles else classic
	for e in mob:
		var hp = profile.hp(e.k)
		if e.hp > 0 and hp != e.maxHp:
			e.hp = maxi(1, roundi(hp * e.hp / float(e.maxHp)))
			e.maxHp = hp
	sound.levels(cfg.audio / 10.0, cfg.music / 10.0)
	display.resize(cfg)


func save_settings():
	var prefs = ConfigFile.new()
	for k in cfg:
		prefs.set_value("game", k, cfg[k])
	prefs.set_value("game", "best", records)
	prefs.save(settings_path)


func prepare():
	p = player.reset()
	s = {
		"p": p,
		"stage": start_zone,
		"awake": false,
		"weapon": player.starting_weapon,
		"time": 0.0,
		"kills": 0,
		"boss": null,
		"remaining": 0,
		"chain": 0,
		"chainT": 0.0,
		"kick": 0.0,
		"noticeT": 0.0,
		"notice": "",
		"flash": 0.0,
		"damage": 0.0,
		"hitmark": 0.0,
		"locate": null,
		"first": 4.7,
		"lethal": false,
		"spray": 0.0,
		"burstSeed": 1,
		"glare": 0.0,
		"boot": 10.0,
		"bootHit": false,
		"wantBoot": 0.0,
		"swing": 10.0,
		"swingDir": -1,
		"maceHit": false,
		"overhead": false,
		"slam": false,
		"stop": 0.0,
		"load": null,
		"wantLoad": false,
		"cycle": 10.0,
		"feedIndex": 0,
		"pressure": 0.0,
		"nailAge": 10.0,
		"ventAge": 10.0,
		"record": 0.0
	}
	next_weapon = s.weapon
	cd = 0
	swap = 0.0
	flash = 0.0
	rumble = 0.0
	iframes = 0.0
	burst = 0
	once = false
	fired = false
	reset_level()
	world.extinguish()
	display.hands.reset()


func start():
	prepare()
	if start_zone > 0:
		if p.pos.z > -11:
			p.pos = Vector3(4, 0.015, -13.5) if start_zone == 1 else Vector3(-4, 0.015, -48)
			player.global_position = p.pos
		for i in mini(start_zone, gates.size()):
			gates[i].open_gate()
	spawn_wave()
	change_page("game")


func change_page(key):
	page = key
	mouse = Vector2.ZERO
	fire_held = false
	tap = false
	boot = false
	hop = false
	reload_tap = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if key == "game" else Input.MOUSE_MODE_VISIBLE
	display.show_arms(key != "home")
	for gate in gates:
		gate.process_mode = Node.PROCESS_MODE_INHERIT if key == "game" else Node.PROCESS_MODE_DISABLED
	display.hud.present(s, cfg, page, 0.0)


func action(key):
	match key:
		"home":
			prepare()
			change_page("home")
		"start":
			start()
		"resume":
			change_page("game")
		"quit":
			quitting = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			sound.stop_all()
			await get_tree().create_timer(0.18).timeout
			get_tree().quit()
		"fullscreen":
			var window = get_window()
			window.mode = (
				Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			)
		"settings":
			apply_settings()
			save_settings()


func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not quitting:
		action("quit")
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and pause_on_blur and page == "game" and not quitting:
		change_page("pause")


func _input(event):
	if not is_node_ready() or quitting:
		return
	if page != "game":
		display.menu_input(event)
		return
	if event is InputEventMouseMotion:
		mouse += event.screen_relative * cfg.sense * 0.000365
		return
	if event is InputEventKey and event.echo:
		return
	if event.is_action_released("attack"):
		fire_held = false
	if not event.is_pressed():
		return
	if event.is_action_pressed("attack"):
		fire_held = true
		tap = true
	if event.is_action_pressed("kick"):
		boot = true
	if event.is_action_pressed("reload"):
		reload_tap = true
	if event.is_action_pressed("jump"):
		hop = true
	if event.is_action_pressed("pause_game"):
		change_page("pause")
		return
	if event.is_action_pressed("fullscreen"):
		action("fullscreen")
	if event.is_action_pressed("previous_weapon"):
		change_weapon((next_weapon + 4) % 5)
	if event.is_action_pressed("next_weapon"):
		change_weapon((next_weapon + 1) % 5)
	for i in 5:
		if event.is_action_pressed("weapon_" + str(i + 1)):
			change_weapon(i)
	if event.is_action_pressed("toggle_rules"):
		cfg.roles = not cfg.roles
		notice("ARSENAL  /  " + ("ROLES" if cfg.roles else "CLASSIC"), 1.35)
		action("settings")
	if event.is_action_pressed("toggle_slam"):
		cfg.slam = not cfg.slam
		notice("MACE  /  " + ("SLAM" if cfg.slam else "FREE"), 1.35)
		action("settings")
	if event.is_action_pressed("toggle_numbers"):
		cfg.numbers = not cfg.numbers
		notice("DAMAGE NUMBERS  /  " + ("ON" if cfg.numbers else "OFF"), 1.35)
		action("settings")


func key_axis(positive, negative):
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))


func _process(real_delta):
	if quitting:
		return
	var dt = clampf(real_delta, 0.0005, 0.09)
	if page == "home":
		menu_time += dt
		display.camera.position = Vector3(-5.3, 1.52, 18.3)
		display.camera.rotation = Vector3(0.111, -0.133 + sin(menu_time * 0.084) * 0.072, 0)
		world.tick(0.0, menu_time, p.pos, 0.0)
		display.grade(menu_time)
	elif page == "game":
		var axis = Vector2(Input.get_axis("left", "right"), Input.get_axis("back", "forward"))
		mouse += Vector2(key_axis(KEY_RIGHT, KEY_LEFT), key_axis(KEY_DOWN, KEY_UP)) * 2.35 * dt
		hop = hop or Input.is_action_pressed("jump")
		simulate(dt, axis, mouse, hop)
		hop = false
		mouse = Vector2.ZERO
	sound.ambience(page == "game", s.awake and s.remaining > 0, p.pos.z < -11 and p.pos.z > -45)
	display.hud.present(s, cfg, page, dt)


func simulate(dt: float, axis: Vector2, look_delta: Vector2, jumping: bool):
	fired = false
	if not axis.is_zero_approx() or jumping or fire_held or tap or boot:
		s.awake = true
	player.look(look_delta)
	if s.stop > 0:
		var held = minf(s.stop, dt)
		s.stop -= held
		dt -= held
		if dt < 0.000001:
			if tap:
				once = true
			if boot:
				s.wantBoot = 0.14
			if jumping:
				player.jump = 0.13
			display.camera.rotation += Vector3(-look_delta.y, -look_delta.x, 0)
			return
	phys.update_gates()
	var count = ceili(dt * 100)
	var t = dt / count
	for i in count:
		s.time += t
		s.first -= t
		s.noticeT -= t
		s.chainT -= t
		quiet += t
		if s.chainT < 0:
			s.chain = 0
		cd -= t
		iframes -= t
		flash = maxf(0, flash - t * 9.2)
		s.spray = maxf(0, s.spray - t * 0.64)
		s.glare = maxf(0, s.glare - t * 1.52)
		s.hitmark -= t
		s.damage = maxf(0, s.damage - t * 1.86)
		s.flash = maxf(0, s.flash - t * 1.16)
		s.kick *= exp(-t * 14)
		rumble *= exp(-t * 12)
		player.advance(t, axis, jumping, falling(), phys, sound, mob, drums)
		advance_weapons(t)
		update_rounds(t)
		simulate_mobs(t)
		if progression(t):
			var best = records[cfg.diff]
			s.record = minf(s.time, best) if best > 0 else s.time
			records[cfg.diff] = s.record
			save_settings()
			change_page("win")
			sound.play("win")
			break
		if p.hp <= 0:
			change_page("dead")
			sound.play("death")
			break
		if s.stop > 0:
			var left = (count - i - 1) * t
			s.stop = maxf(0, s.stop - left)
			dt -= left
			break
	for o in supplies:
		if o.visible:
			o.animate(s.time)
	pose_enemies(dt)
	world.tick(dt, s.time, p.pos, flash)
	player.frame(display.camera, s, cfg, rumble, swap)
	display.grade(s.time)
	var state = s.duplicate()
	state.merge(
		{
			"nails": p.ammo[4],
			"aspect": display.aspect,
			"shot": fired,
			"firing":
			(
				s.weapon == 2
				and s.boot >= 0.303
				and not s.load
				and fire_held
				and p.ammo[2] > 0
				and swap <= 0
			),
			"bob": player.walk,
			"move": player.pace * cfg.bob / 10.0,
			"strafe": player.lean,
			"land": player.land,
			"dx": look_delta.x,
			"dy": look_delta.y,
			"swap": 1 - absf(swap - 0.105) / 0.105,
			"light": 0.48 if p.pos.z < -11 and p.pos.z > -45 else 0.65
		}
	)
	display.hands.pose(dt, state)
	fx.muzzle = display.hands.outlet
	fx.weapon_fov = display.hands.gun_fov
	fx.tick(dt, display.camera)
