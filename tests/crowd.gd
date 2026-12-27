extends SceneTree
## Launch a rendered game with --script res://tests/crowd.gd.
## Samples are real wall times between normal frames, including presentation.
## Leave the window unminimized and use a release binary for release numbers.

const LEVEL := "res://levels/TheTithe.tscn"
const CAST := ["watcher", "wraith", "hare", "watcher", "butcher", "boar", "wraith"]
const WARMUP_US := 650000
const SAMPLE_US := 4000000
const BURST_US := 170000
const START_AMMO := 10000
const START_HP := 1000000
# Ground positions around the crates, trees and oil drums in the first yard.
const SPOTS := [
	Vector2(0, 9.5),
	Vector2(-4.4, 8.3),
	Vector2(3.9, 9.7),
	Vector2(-2.2, 6.8),
	Vector2(2.9, 6.2),
	Vector2(-5.8, 6.0),
	Vector2(0.0, 3.2),
	Vector2(-1.9, 3.4),
	Vector2(2.4, 3.7),
	Vector2(-2.8, 1.0),
	Vector2(3.5, 1.5),
	Vector2(7.5, 3.1),
	Vector2(-7.3, -0.5),
	Vector2(-4.1, -1.3),
	Vector2(-0.3, 0.6),
	Vector2(1.6, -0.9),
	Vector2(4.5, -1.8),
	Vector2(7.4, -1.1),
	Vector2(-2.6, -2.7),
	Vector2(-0.8, -4.8),
	Vector2(1.7, -3.4),
	Vector2(-4.8, -5.3),
	Vector2(3.9, -5.5),
	Vector2(7.7, -6.5),
	Vector2(-2.8, -7.2),
	Vector2(1.3, -7.1),
	Vector2(0.2, -2.5)
]

var game
var cast: Array[PackedScene] = []
var serial := 0
var bursts := 0
var next_burst := 0
var next_count := 0
var rng := RandomNumberGenerator.new()


func _init() -> void:
	call_deferred("_run")


func _fail(reason: String) -> void:
	push_error("Crowd benchmark: " + reason)
	quit(1)


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		_fail("Start Godot with the graphics driver enabled.")
		return
	create_timer(30.0, true, false, true).timeout.connect(
		_fail.bind("Timed out. Check for script errors or a paused game.")
	)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	seed(110)
	rng.seed = 111
	for id in CAST:
		cast.append(load("res://enemies/%s.tscn" % id))
	var level := load(LEVEL) as PackedScene
	if not level:
		_fail("The Tithe could not be loaded.")
		return
	game = level.instantiate()
	root.add_child(game)
	current_scene = game
	for i in 5:
		await process_frame
	Engine.max_fps = 0
	game.pause_on_blur = false
	game.start()
	game.cfg.res = 0 if "--native" in OS.get_cmdline_user_args() else 360
	game.display.resize(game.cfg)
	game.p.hp = START_HP
	game.p.ammo[4] = START_AMMO
	game.s.awake = true
	game.change_weapon(4)
	game.fire_held = true
	print(
		"CROWD HARDWARE ",
		JSON.stringify(
			{
				"gpu": RenderingServer.get_video_adapter_name(),
				"driver": RenderingServer.get_current_rendering_driver_name(),
				"renderer": RenderingServer.get_current_rendering_method(),
				"window": str(root.size),
				"render": str(game.display.level.size),
				"debug": OS.is_debug_build(),
				"vsync": DisplayServer.window_get_vsync_mode()
			}
		)
	)
	var normal := await _pass("yard", 5)
	var heavy := await _pass("crowd", 32)
	game.fire_held = false
	for report in [normal, heavy]:
		if report.frames < 1 or report.draw_calls_avg == 0 or report.rendered_frames < 1:
			_fail("Nothing was rendered during " + report.stage)
			return
		if report.shots < 40 or report.enemy_peak < report.target or report.fx_bursts < 1:
			_fail("No sustained combat during " + report.stage)
			return
	game.set_process(false)
	game.sound.stop_all()
	await create_timer(0.18).timeout
	quit(0)


func _populate(target: int) -> int:
	var alive := 0
	for e in game.mob:
		if e.hp > 0:
			alive += 1
	for i in maxi(0, target - alive):
		var spot: Vector2 = SPOTS[serial % SPOTS.size()]
		var actor := cast[serial % cast.size()].instantiate() as Node3D
		serial += 1
		game.add_child(actor)
		actor.global_position = Vector3(spot.x, 0.0, spot.y)
		game.spawn_enemy(actor)
	return alive


func _burst() -> void:
	var at := Vector3(rng.randf_range(-3.2, 3.2), rng.randf_range(0.8, 1.9), rng.randf_range(6.0, 12.5))
	var dir := Vector3(rng.randf_range(-0.8, 0.8), 0.27, -1.0).normalized()
	game.fx.burst("kill", at, 1.3, dir)
	bursts += 1


func _percentile(samples: PackedFloat64Array, p: float) -> float:
	var x := p * (samples.size() - 1)
	return lerpf(samples[floori(x)], samples[ceili(x)], x - floorf(x))


func _round(value: float) -> float:
	return snappedf(value, 0.001)


func _pass(label: String, target: int) -> Dictionary:
	_populate(target)
	next_burst = Time.get_ticks_usec()
	next_count = next_burst
	var until := next_burst + WARMUP_US
	while Time.get_ticks_usec() < until:
		game.fire_held = true
		if Time.get_ticks_usec() >= next_burst:
			_burst()
			next_burst += BURST_US
		await process_frame
	_populate(target)
	var samples := PackedFloat64Array()
	var initial_ammo := int(game.p.ammo[4])
	var initial_hp := int(game.p.hp)
	var first_burst := bursts
	var first_spawn := serial
	var first_frame := Engine.get_frames_drawn()
	var calls := 0
	var max_calls := 0
	var primitives := 0
	var min_alive := 1000000
	var max_alive := 0
	var slow := 0
	var start := Time.get_ticks_usec()
	var now := start
	while now - start < SAMPLE_US:
		game.fire_held = true
		if now >= next_count:
			var count := _populate(target)
			min_alive = mini(min_alive, count)
			max_alive = maxi(max_alive, count)
			next_count = now + 50000
		if now >= next_burst:
			_burst()
			next_burst += BURST_US
		await process_frame
		var prev := now
		now = Time.get_ticks_usec()
		var ms := (now - prev) * 0.001
		samples.append(ms)
		if ms > 1000.0 / 60.0:
			slow += 1
		var n := RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME
		)
		calls += n
		max_calls = maxi(max_calls, n)
		primitives += RenderingServer.get_rendering_info(
			RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME
		)
	var duration := (now - start) * 0.001
	var rendered := Engine.get_frames_drawn() - first_frame
	samples.sort()
	var frames := float(samples.size())
	var report := {
		"stage": label,
		"target": target,
		"enemy_min": min_alive,
		"enemy_peak": max_alive,
		"replacements": serial - first_spawn,
		"ms_total": _round(duration),
		"frames": samples.size(),
		"rendered_frames": rendered,
		"fps": _round(1000 * frames / duration),
		"avg_ms": _round(duration / frames),
		"median_ms": _round(_percentile(samples, 0.5)),
		"p95_ms": _round(_percentile(samples, 0.95)),
		"p99_ms": _round(_percentile(samples, 0.99)),
		"max_ms": _round(samples[-1]),
		"over_16_67ms": slow,
		"draw_calls_avg": _round(calls / frames),
		"draw_calls_peak": max_calls,
		"primitives_avg": _round(primitives / frames),
		"scene_nodes": get_node_count(),
		"fx_bursts": bursts - first_burst,
		"shots": initial_ammo - int(game.p.ammo[4]),
		"hp_lost": initial_hp - int(game.p.hp)
	}
	print("CROWD RESULT ", JSON.stringify(report))
	return report
