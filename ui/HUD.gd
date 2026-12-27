@tool
extends "res://ui/Bitmap.gd"
## Render this control at a logical height of 360 pixels with nearest filtering.
## Gameplay is read-only here. Settings are written into the shared dictionary.

signal action(key:String)
signal cue(key:String)

const HitNumbers := preload("res://ui/HitNumbers.gd")
const SKULL := preload("res://ui/art/Skull.png")
const SHADE := preload("res://ui/art/Shade.png")
const SPATTER := preload("res://ui/art/Spatter.png")
const RESOLUTIONS := [240, 360, 560, 0]
const DIFFICULTIES := ["EASY","NORMAL","FERAL"]
const MENU := {
	"home":["NEW GAME","OPTIONS","CONTROLS","QUIT"],
	"pause":["RESUME","OPTIONS","CONTROLS","RESTART","MAIN MENU"],
	"options":["RESOLUTION","FIELD OF VIEW","SENSITIVITY","HEAD BOB","CAMERA SHAKE","DIFFICULTY","SOUND FX","MUSIC","MACE IN AIR","DAMAGE NUMBERS","ARSENAL","FULLSCREEN","BACK"],
	"keys":["BACK"],
	"dead":["RETRY","MAIN MENU"],
	"win":["PLAY AGAIN","MAIN MENU"]
}
const COMMANDS := [
	["MOVE","W A S D"],["LOOK","MOUSE"],["ATTACK","LEFT MOUSE"],
	["KICK","E / RIGHT MOUSE"],["RELOAD PISTOL","R"],["JUMP","SPACE"],
	["SWITCH WEAPON","WHEEL / Q"],["PISTOL","1"],["SHOTGUN","2"],
	["FLAMETHROWER","3"],["MACE","4"],["NAILGUN","5"],
	["MACE IN AIR","G  SLAM / FREE"],["DAMAGE NUMBERS","N"],
	["ARSENAL","V  ROLES / CLASSIC"],["PAUSE","ESC / P"],["FULLSCREEN","F"]
]
const RED := Color("fb381d")
const GOLD := Color("ffac39")
const IVORY := Color("ffe4ad")
const CREAM := Color("fff0c1")

@export_group("Title screen")
@export var title:Texture2D = preload("res://ui/art/Title.png")
@export var chapter:String = "THE TITHE"
@export var zones:PackedStringArray = ["THE FARM","THE SLAUGHTERHOUSE","THE TITHE"]
@export var guns:PackedStringArray = ["PISTOL","SHOTGUN","FLAMETHROWER","MACE","NAILGUN"]
@export_group("Combat")
@export var boss_name:String = "THE BISHOP"
@export var sight_color:Color = CREAM
@export_range(0,1,.05) var blood_opacity:float = .76
@export_range(0,1,.05) var hurt_opacity:float = .65
@export_group("Editor only")
@export_enum("home","game","pause","dead","win","options","keys") var preview:String = "home":
	set(value):
		preview = value
		if Engine.is_editor_hint():
			_page = preview
			queue_redraw()

var _state:Dictionary = {}
var _cfg:Dictionary = {
	"res":360,"fov":76,"sense":6,"bob":10,"shake":8,"diff":1,
	"audio":8,"music":5,"slam":true,"numbers":true,"roles":true
}
var _page := "home"
var _source := "home"
var _sel := 0
var _rows:Array[Rect2] = []
var _clock := 0.0
var _last_time := 0.0
var _numbers := HitNumbers.new()
var _spray_seed := -1
var _drops:Array = []

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Engine.is_editor_hint():
		_page = preview
		_state = {
			"p":{"hp":100,"ammo":[999,18,135,999,96],"clip":[12]},
			"stage":0, "weapon":1, "time":39.0, "kills":12,
			"chain":4, "chainT":.9, "remaining":5
		}
		set_process_input(false)
	queue_redraw()

func present(s:Dictionary, cfg:Dictionary, page:String, dt:float) -> void:
	_state = s
	_cfg = cfg
	_clock = Time.get_ticks_msec() * .001
	if page != _source:
		if page == "home" or page == "win" or page == "dead":
			_numbers.clear()
		_source = page
		_switch(page)
	var t:float = s.get("time",0.0)
	if page == "game":
		if t < _last_time or not cfg.get("numbers",true):
			_numbers.clear()
		elif t > _last_time:
			_numbers.step(minf(t - _last_time, maxf(.001, dt)))
	_last_time = t
	queue_redraw()

func damage(at:Vector2, amount:float, crit:bool, direction:float, token:int, kind:String="") -> void:
	if _cfg.get("numbers",true):
		_numbers.add(at, amount, crit, direction, token, _state.get("weapon",0), kind)

func _switch(next:String) -> void:
	_page = next
	_sel = 0
	_rows.clear()
	queue_redraw()

func _input(event:InputEvent) -> void:
	if _source == "game" or Engine.is_editor_hint():
		return
	handle_input(event)

func handle_input(event:InputEvent) -> void:
	if _source == "game" or Engine.is_editor_hint():
		return
	if event is InputEventKey and event.pressed:
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
			return
		var code:int = event.keycode if event.keycode != 0 else event.physical_keycode
		match code:
			KEY_ESCAPE, KEY_P:
				if not event.echo and (code == KEY_ESCAPE or _page == "pause"):
					_back()
			KEY_F:
				if not event.echo:
					action.emit("fullscreen")
			KEY_UP, KEY_DOWN, KEY_W, KEY_S:
				var step := 1 if code == KEY_DOWN or code == KEY_S else -1
				_sel = posmod(_sel + step, MENU[_page].size())
				cue.emit("menu")
			KEY_RIGHT, KEY_LEFT, KEY_D, KEY_A:
				if _page == "options" and _sel < 12 and (not event.echo or _sel < 8):
					_adjust(1 if code == KEY_RIGHT or code == KEY_D else -1)
					cue.emit("menu")
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				if not event.echo:
					_choose(1)
			_:
				return
		queue_redraw()
	elif event is InputEventMouseMotion:
		var hit := _hover(event.position)
		if hit >= 0 and hit != _sel:
			_sel = hit
			cue.emit("menu")
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			if _page == "options" and _sel < 8:
				_adjust(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
				cue.emit("menu")
		elif event.button_index == MOUSE_BUTTON_LEFT or (_page == "options" and event.button_index == MOUSE_BUTTON_RIGHT):
			var hit := _hover(event.position)
			if hit >= 0:
				_sel = hit
				_choose(-1 if event.button_index == MOUSE_BUTTON_RIGHT else 1)
		queue_redraw()

func _hover(point:Vector2) -> int:
	for i in _rows.size():
		if _rows[i].has_point(point):
			return i
	return -1

func _back() -> void:
	cue.emit("menu")
	match _page:
		"pause": action.emit("resume")
		"keys", "options": _switch(_source)
		"dead", "win": action.emit("home")

func _choose(delta:int) -> void:
	cue.emit("select")
	match MENU[_page][_sel]:
		"OPTIONS": _switch("options")
		"CONTROLS": _switch("keys")
		"BACK": _switch(_source)
		"MAIN MENU": action.emit("home")
		"QUIT": action.emit("quit")
		"RESUME": action.emit("resume")
		"NEW GAME", "PLAY AGAIN", "RETRY", "RESTART": action.emit("start")
		_:
			if _page == "options":
				_adjust(delta)

func _adjust(delta:int) -> void:
	match _sel:
		0: _cfg.res = RESOLUTIONS[posmod(RESOLUTIONS.find(_cfg.res) + delta, RESOLUTIONS.size())]
		1: _cfg.fov = clampi(int(_cfg.fov) + 2 * delta,60,98)
		2: _cfg.sense = clampi(int(_cfg.sense) + delta,1,16)
		3: _cfg.bob = clampi(int(_cfg.bob) + delta,0,10)
		4: _cfg.shake = clampi(int(_cfg.shake) + delta,0,10)
		5: _cfg.diff = posmod(int(_cfg.diff) + delta,3)
		6: _cfg.audio = clampi(int(_cfg.audio) + delta,0,10)
		7: _cfg.music = clampi(int(_cfg.music) + delta,0,10)
		8: _cfg.slam = not _cfg.slam
		9: _cfg.numbers = not _cfg.numbers
		10: _cfg.roles = not _cfg.roles
		11:
			action.emit("fullscreen")
			return
		_: return
	action.emit("settings")

func _values() -> Array:
	var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	return [
		str(int(_cfg.res)) + "P" if _cfg.res else "NATIVE",str(_cfg.fov),str(_cfg.sense),
		str(_cfg.bob),str(_cfg.shake),DIFFICULTIES[int(_cfg.diff)],str(_cfg.audio),
		str(_cfg.music),"SLAM" if _cfg.slam else "FREE","ON" if _cfg.numbers else "OFF",
		"ROLES" if _cfg.roles else "CLASSIC","ON" if full else "OFF",""
	]

func _item(idx:int, x:int, y:int, value:String="", span:int=0) -> void:
	var chosen := _sel == idx
	var label:String = MENU[_page][idx]
	if chosen:
		draw_texture(SKULL, Vector2(x - 24 + roundi(sin(_clock * 7) * 2),y - 1))
	label_at(label,x,y,Ink.FLAME_2 if chosen else Ink.CHALK_2)
	if not value.is_empty():
		label_at(value,x + span,y,Ink.FLAME_2 if chosen else Ink.DULL_2,RIGHT)
	_rows.append(Rect2(x - 28,y - 4,(span if span else label.length() * 13) + 40,22 if span else 25))

func _elapsed(t:float) -> String:
	return "%02d:%02d" % [floori(t / 60),floori(t) % 60]

func _draw() -> void:
	var w := roundi(size.x)
	var h := roundi(size.y)
	var cx := w >> 1
	var cy := h >> 1
	_rows.clear()
	if _page == "game":
		if _state.has("p"):
			_draw_combat(w,h,cx,cy)
		return
	if _page == "home":
		draw_texture_rect(SHADE, Rect2(0,0,w,h),false)
	elif _page == "dead":
		block(0,0,w,h,Color("460504a8"))
	elif _source == "home":
		block(0,0,w,h,Color("060508dc"))
	else:
		block(0,0,w,h,Color("0d0304c7"))
	match _page:
		"home":
			var x := maxi(0,roundi(w * .24) - 148)
			var mid := x + 148
			if title:
				draw_texture(title, Vector2(x,cy - 167))
			label_at(chapter.to_upper(),mid,cy - 24,Ink.BRASS,CENTER)
			for side in [-1,1]:
				var short_edge := text_width(chapter, Ink.BRASS) / 2.0 + 19.0
				var dot := mid + roundi(short_edge * side)
				block(dot - (46 if side < 0 else 0),cy - 21,46,1,Color("9b371b"))
				block(dot - 1,cy - 22,3,3,Color("db6c31"))
			for i in MENU.home.size():
				_item(i,mid - 53,cy + 12 + i * 30)
		"keys":
			label_at("CONTROLS",cx,cy - 151,Ink.FLAME_3,CENTER)
			var edge := mini(cx - 16,140)
			for i in COMMANDS.size():
				label_at(COMMANDS[i][0],cx - edge,cy - 111 + i * 13,Ink.DULL_BOLD)
				label_at(COMMANDS[i][1],cx + edge,cy - 111 + i * 13,Ink.IVORY_BOLD,RIGHT)
			_item(0,cx - 26,cy + 133)
		"options":
			label_at("OPTIONS",cx,cy - 164,Ink.FLAME_3,CENTER)
			var values := _values()
			var half := mini(cx - 29,164)
			for i in MENU.options.size():
				_item(i,cx - half,cy - 129 + i * 22,values[i],half * 2)
			label_at("ARROWS OR LEFT / RIGHT CLICK     ESC BACK",cx,cy + 160,Ink.DULL,CENTER)
		"pause","dead","win":
			var heading := "VICTORY" if _page == "win" else ("YOU DIED" if _page == "dead" else "PAUSED")
			label_at(heading,cx,cy - 119,Ink.BLOOD_4 if _page == "dead" else Ink.FLAME_4,CENTER)
			label_at(zones[clampi(_state.get("stage",0),0,zones.size() - 1)].to_upper(),cx,cy - 71,Ink.CHALK_2,CENTER)
			var totals := "KILLS %d    TIME %s" % [_state.get("kills",0),_elapsed(_state.get("time",0))]
			label_at(totals,cx,cy - 40,Ink.IVORY_BOLD,CENTER)
			if _page == "win":
				label_at("BEST  " + _elapsed(_state.get("record",0)),cx,cy - 23,Ink.GOLD,CENTER)
			for i in MENU[_page].size():
				_item(i,cx - 58,cy + i * 26)

func _draw_combat(w:int, h:int, cx:int, cy:int) -> void:
	var s := _state
	var glare:float = s.get("glare",0.0)
	if glare > 0:
		block(0,0,w,h,Color(Color("ffb25a"),glare))
	if s.get("spray",0.0) > 0:
		_draw_spray(w,h,s.spray,s.get("burstSeed",1))
	var hurt:float = s.get("damage",0.0)
	if hurt > 0:
		block(0,0,w,h,Color(Color("730500"),minf(hurt_opacity,hurt)))
		for i in 8:
			draw_rect(Rect2(i * 6,i * 6,w - i * 12,h - i * 12),Color(Color("c40600"),hurt * .33),false,7.0)
	var flash:float = s.get("flash",0.0)
	if flash > 0:
		block(0,0,w,h,Color(Color("ffc125"),flash))
	if _cfg.get("numbers",true):
		_numbers.paint(self)
	var d := 3 + roundi(s.get("kick",0.0) * 3)
	for axis in [Vector2i.RIGHT,Vector2i.UP,Vector2i.LEFT,Vector2i.DOWN]:
		var a:int = axis.x
		var b:int = axis.y
		var x := cx + a * d - (2 if a < 0 else 0)
		var y := cy + b * d - (2 if b < 0 else 0)
		block(x - 1,y - 1,5 if a else 3,5 if b else 3,Color("211315"))
		block(x,y,3 if a else 1,3 if b else 1,sight_color)
		if s.get("hitmark",0.0) > 0:
			for j in range(5,9):
				block(cx + (a - b) * j,cy + (a + b) * j,2,2,RED if s.get("lethal",false) else IVORY)
	block(cx,cy,1,1,RED)
	block(13,h - 23,15,5,Color("4e1314"))
	block(18,h - 28,5,15,Color("68130b"))
	block(12,h - 24,15,5,Color("b52e19"))
	block(17,h - 29,5,15,Color("b52e19"))
	var hp := ceili(s.p.hp)
	if hp > 25 or fmod(_clock,.42) < .3:
		label_at(str(hp),34,h - 32,Ink.ASH_3 if hp > 30 else Ink.BLOOD_3)
	var weapon:int = s.weapon
	var ammo:int = s.p.clip[0] if weapon == 0 else s.p.ammo[weapon]
	var low := ammo < (12 if weapon == 4 else (16 if weapon == 2 else 4)) and weapon != 3
	label_at("∞" if weapon == 3 else str(ammo),w - (46 if weapon == 0 else 14),h - 32,Ink.BLOOD_3 if low else Ink.ASH_3,RIGHT)
	if weapon == 0:
		label_at("/∞",w - 40,h - 25,Ink.WORN_2)
	var mag:bool = s.get("load") != null and s.load.kind == "mag"
	label_at("RELOADING" if mag else guns[weapon].to_upper(),w - 14,h - 44,Ink.WORN,RIGHT)
	var boss:bool = s.get("boss") != null and s.boss.hp > 0
	if boss:
		label_at(boss_name.to_upper(),cx,9,Ink.IVORY_BOLD,CENTER)
		block(cx - 91,20,182,6,Color("160607"))
		block(cx - 90,21,180,4,Color("53221c"))
		block(cx - 90,21,roundi(180.0 * s.boss.hp / s.boss.maxHp),4,RED)
	if s.get("remaining",0) > 0:
		label_at("X " + str(s.remaining),w - 12,13,Ink.DULL_BOLD,RIGHT)
	if s.get("noticeT",0.0) > 0 and not (boss and s.notice == boss_name):
		label_at(str(s.notice).to_upper(),cx,35 if boss else 20,Ink.ASH,CENTER)
	if s.get("chain",0) > 1 and s.get("chainT",0.0) > 0:
		label_at("X" + str(s.chain),14,14,Ink.FLAME_2)
	if s.get("locate") != null:
		var target_x := cx + roundi(sin(s.locate) * cx * .78)
		var target_y := cy - roundi(cos(s.locate) * cy * .69)
		for j in range(-5,6):
			block(target_x + j,target_y,1,6 - absi(j),GOLD)
	if s.get("first",0.0) > 0:
		label_at("WASD    SPACE    1-5    E KICK" if w < 566 else "WASD  MOVE    SPACE  JUMP    1-5  WEAPONS    E  KICK",cx,h - 21,Ink.IVORY,CENTER)

func _draw_spray(w:int, h:int, life:float, pattern:int) -> void:
	# Seeding a separate RNG keeps rendering independent of combat randomness.
	if pattern != _spray_seed:
		var rand := RandomNumberGenerator.new()
		rand.seed = pattern
		_spray_seed = pattern
		_drops.clear()
		for i in 19:
			var vertical := rand.randf() < .64
			var edge := rand.randf()
			var depth := rand.randf() ** 2 * .162
			if rand.randf() > .5:
				depth = 1.0 - depth
			_drops.append([depth if vertical else edge,edge if vertical else depth,rand.randf() * 36 + 3,rand.randi_range(0,15),rand.randf() ** 2 * .36 + .64])
	var alpha := minf(blood_opacity,life * 1.14)
	var phase := pow(maxf(0.0,1.06 - life),1.92)
	for a in _drops:
		var x := roundi(w * a[0])
		var y := roundi(h * a[1])
		var trail := roundi(a[2] * phase)
		var idx:int = a[3]
		var dim := roundi(a[4] * 32)
		if idx > 5:
			block(x - 1,y,2,trail + 3,Color(Color("540008"),alpha))
		draw_texture_rect_region(SPATTER,Rect2(x - dim,y + trail - dim,dim * 2,dim * 2),Rect2((idx % 4) * 64,(idx >> 2) * 64,64,64),Color(1,1,1,alpha))

