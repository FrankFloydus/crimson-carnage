extends Node3D

## Camera-space weapon rig. The action clock is supplied by gameplay so that
## pausing, hit stop and buffered inputs can never drift from the animation.
const PISTOL := 0
const SHOTGUN := 1
const FLAME := 2
const MACE := 3
const NAILER := 4
const KICK := 5
const SHEET := preload("res://weapons/Flash.png")
const BLAST := preload("res://weapons/Blast.gdshader")
const SWAY := [.08,.009,.028,0.0,.016]

var outlet := Vector3.ZERO
var gun_fov := 60.0
var _last := -1
var _age := 10.0
var _side := 0.0
var _breath := 0.0
var _sway := Vector2.ZERO
var _flash := 0
var _spin := 0.0
var _wet := PackedFloat32Array([0,0,0,0,0,0])
var _players: Array[AnimationPlayer] = []
var _surfaces: Array[Array] = []
var _puffs: Array[MeshInstance3D] = []
var _old_swing := 10.0
var _chained := false
var _wrist_start := Transform3D.IDENTITY
var _elbow_start := Transform3D.IDENTITY

@onready var _rigs: Array[Node3D] = [$Pistol,$Shotgun,$Flamethrower,$Mace,$Nailer,$Kick]
@onready var _camera: Camera3D = $Camera3D
@onready var _wrist: Node3D = $Mace/Grip/Wrist
@onready var _elbow: Node3D = $Mace/Grip/Elbow

func _ready() -> void:
	for rig in _rigs:
		var player: AnimationPlayer = rig.get_node("AnimationPlayer")
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_players.append(player)
		var surfaces := []
		for part in rig.find_children("*","MeshInstance3D"):
			if part.material_override not in surfaces:
				surfaces.append(part.material_override)
		_surfaces.append(surfaces)
	var quad := QuadMesh.new()
	for i in 9:
		var sprite := MeshInstance3D.new()
		sprite.name = "Puff%d" % i
		var mat := ShaderMaterial.new()
		mat.shader = BLAST
		mat.set_shader_parameter("sheet",SHEET)
		sprite.mesh = quad
		sprite.material_override = mat
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sprite.hide()
		$Effects.add_child(sprite)
		_puffs.append(sprite)
	reset()

func reset() -> void:
	_last = -1
	_age = 10.0
	_side = 0.0
	_breath = 0.0
	_sway = Vector2.ZERO
	_wet.fill(0.0)
	_old_swing = 10.0
	_chained = false
	for rig in _rigs:
		rig.transform = Transform3D.IDENTITY
		rig.hide()
	for i in _players.size():
		_clip(i,&"RESET",0.0)
	for sprite in _puffs:
		sprite.hide()
	if is_node_ready():
		pose(0.0,{"weapon":SHOTGUN})

func splash(amount: float) -> void:
	_wet[clampi(_last,0,4)] = minf(1.0,_wet[clampi(_last,0,4)]+.68*amount)
	_wet[5] = minf(1.0,_wet[5]+.68*amount)

func _clip(slot: int, key: StringName, t: float) -> void:
	var player := _players[slot]
	if player.assigned_animation != key:
		player.play(key)
	player.seek(maxf(t,0.0),true)

func _arc(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t))

func _action(w: int, s: Dictionary) -> void:
	var reload_state = s.get("load")
	if w==SHOTGUN:
		var phase := float(s.get("cycle",_age))
		if phase<1.10:
			_clip(w,&"BreakAction",phase)
			return
	elif w==MACE:
		var t := float(s.get("swing",10.0))
		if t < _old_swing:
			_chained = _old_swing < .75
			_wrist_start = _wrist.transform
			_elbow_start = _elbow.transform
		_old_swing = t
		if t<.773:
			var dir := "Slam" if s.get("overhead",false) else ("Left" if s.get("swingDir",1)<0 else "Right")
			var target := "Hit" if s.get("maceHit",false) else "Miss"
			_clip(w,dir+target,t)
			if _chained and t<.095:
				var a := smoothstep(0.0,.095,t)
				_wrist.transform = _wrist_start.interpolate_with(_wrist.transform,a)
				_elbow.transform = _elbow_start.interpolate_with(_elbow.transform,a)
			return
	elif w==NAILER:
		if _age<.10:
			_clip(w,&"Fire",_age)
			return
		if s.get("ventAge",10.0)<.25:
			_clip(w,&"Release",s.ventAge)
			return
	elif reload_state is Dictionary:
		if w==PISTOL and reload_state.get("kind")=="mag":
			_clip(w,&"Reload",reload_state.t)
			return
		if w==FLAME and reload_state.get("kind")=="vent":
			_clip(w,&"Vent",reload_state.t)
			return
	elif _age<(.35 if w==PISTOL else .255):
		_clip(w,&"Fire",_age)
		return
	_clip(w,&"RESET",0.0)

func _lighting(w: int, s: Dictionary, light: float) -> void:
	var flare := maxf(0.0,1.0-_age/(.095 if w==PISTOL else .132))
	if w==NAILER:
		flare = .245*maxf(0.0,1.0-_age/.041)
	if w==FLAME:
		flare = _breath*(.8+.18*sin(s.get("time",0.0)*53.0))
	var brightness: Vector3 = Vector3.ONE*light + Vector3(1.8,.81,.32)*flare + Vector3(5.2,1.9,.4)*s.get("glare",0.0)
	for mat: ShaderMaterial in _surfaces[w]:
		if mat.resource_name=="Shells":
			mat.set_shader_parameter("lighting",Vector3.ONE)
			continue
		mat.set_shader_parameter("lighting",brightness)
		mat.set_shader_parameter("wet",_wet[5 if mat.resource_name=="Hands" else w])
		if w==NAILER and mat.resource_name in ["Hose","Links"]:
			mat.set_shader_parameter("drive",Vector4(_age,s.get("feedIndex",0),s.get("nails",96),s.get("ventAge",10.0)))
			mat.set_shader_parameter("lean",s.get("strafe",0.0))

func pose(dt: float, s: Dictionary) -> void:
	var w := clampi(s.get("weapon",1),0,4)
	var aspect := float(s.get("aspect",16.0/9.0))
	gun_fov = minf(89.0,60.0*pow(1.46/maxf(.1,aspect),.64)) if aspect<1.46 else 60.0
	_camera.fov = gun_fov
	if w!=_last:
		if _last>=0:
			_rigs[_last].hide()
		_last = w
		_age = 10.0
		_side = 0.0
		_breath = 0.0
		_old_swing = 10.0
		_rigs[w].show()
	for i in _wet.size():
		_wet[i] = maxf(0.0,_wet[i]-.032*dt)
	_age += dt
	_side *= exp(-dt*11.0)
	if s.get("shot",false) and w!=MACE:
		_age = 0.0
		_side = (randf()-.5)*SWAY[w]
		_spin = randf()*TAU
		_flash = randi()%4
	if w==NAILER:
		_age = s.get("nailAge",_age)
	_breath = lerpf(_breath,1.0 if w==FLAME and s.get("firing",false) else 0.0,minf(1.0,dt*22.0))
	var light := float(s.get("light",.65))
	var foot := float(s.get("boot",10.0))
	_rigs[KICK].visible = foot>=0.0 and foot<.44
	if _rigs[KICK].visible:
		_clip(KICK,&"Impact" if s.get("bootHit",false) else &"Miss",foot)
		for mat: ShaderMaterial in _surfaces[KICK]:
			mat.set_shader_parameter("lighting",Vector3.ONE*light*(1.25 if mat.resource_name=="Boot" else 1.0))
	_action(w,s)
	var rig := _rigs[w]
	var grip: Node3D = rig.get_node("Grip")
	# All parts receive the same camera-space delta, including sleeves that
	# articulate independently in the authored clip.
	var target := Vector2(clampf(s.get("dx",0.0)*.75,-.08,.08),clampf(s.get("dy",0.0)*.6,-.06,.06))
	_sway = _sway.lerp(target,1.0-exp(-dt*13.0))
	var bob := float(s.get("bob",0.0))
	var stride: float = sin(bob)*s.get("move",0.0)
	var bounce: float = cos(2.0*bob)*s.get("move",0.0)
	var idle := sin(s.get("time",0.0)*2.4)
	var lean := float(s.get("strafe",0.0))
	var swap := float(s.get("swap",0.0))
	var retreat := _arc(foot,0,.088,.174,.35)
	var delta := Vector3(1.25*stride+.95*lean+_sway.x*19.0+swap*3.1+retreat*9.0,
		-.76*bounce+.22*idle-1.6*s.get("land",0.0)-27.0*swap+_sway.y*20.0-retreat*18.0,.58*bounce)*.01
	var tilt := Vector3(-.26*swap+.008*bounce+_sway.y+.003*idle-.13*retreat,
		.007*stride-.014*lean-_sway.x+_side+.11*swap,.025*stride+.055*lean-.5*swap-.44*retreat)
	var pivot := grip.position
	var turn := Basis.from_euler(tilt)
	if w==NAILER:
		# Solve the bore ray at the same camera depth as the world projectile.
		var angle := grip.rotation+tilt
		var driven := angle
		var off := maxf(swap,0.0 if _age<.092 else retreat)
		for i in 3:
			var from := Basis.from_euler(driven)*Vector3(0,.022,0)+pivot+delta
			var depth := 1.92+from.z
			driven.x = atan2(-from.y,Vector2(from.x,depth).length())
			driven.y = atan2(from.x,depth)
		turn = Basis.from_euler(driven.lerp(angle,off))*grip.basis.inverse()
	rig.transform = Transform3D(turn,pivot+delta-turn*pivot)
	var muzzle: Marker3D = rig.get_node("Grip/Wrist/Muzzle" if w==MACE else "Grip/Muzzle")
	outlet = to_local(muzzle.global_position)
	_lighting(w,s,light)
	for sprite in _puffs:
		sprite.hide()
	if w!=MACE:
		_effects(w,s,rig.transform*grip.transform)

func _puff(i: int, p: Vector3, size: float, tile: int, spin: float, opacity: float) -> void:
	var sprite := _puffs[i]
	sprite.transform = Transform3D(Basis(Vector3.BACK,spin).scaled(Vector3.ONE*size*.01),p)
	sprite.material_override.set_shader_parameter("tile",tile)
	sprite.material_override.set_shader_parameter("opacity",opacity)
	sprite.show()

func _effects(w: int, s: Dictionary, grip: Transform3D) -> void:
	var t := float(s.get("time",0.0))
	if w==NAILER:
		var port := outlet
		if _age<.041:
			port.z -= .03
			_puff(0,port,13.0-_age*172.0,_flash,_spin,.84*(1.0-_age/.041))
		if _age<.092:
			_puff(8,port+Vector3(0,.55,-1.85)*_age,8+107*_age,12+_flash,_spin+_age,.48*(1.0-_age/.092))
		for i in 3:
			var a := (float(s.get("ventAge",10.0))-.03*i)/.245
			if a<0.0 or a>=1.0:
				continue
			var origin := grip*Vector3(-.02,.0856,$Nailer/Grip/Piston.position.z-.30)
			origin += Vector3(-(2+i*3)*a,1+a*(13-1.6*i),0)*.01
			_puff(i+1,origin,5+a*11,12+(_flash+i)%4,_spin+i*.84-a,.54*(1-a)*(.55+.45*s.get("pressure",0.0)))
	elif w==FLAME:
		var f := floori(22*t)
		_puff(0,grip*Vector3(-.05,-.01,-.88),10+1.5*sin(31*t),4+f%4,-.14*t,1)
		if _breath>.04:
			for i in 7:
				var a := (i+fmod(t*18.0,1.0))/7.0
				var p := outlet.lerp(Vector3(.13,-.09,-2.78),a*_breath)
				p.y += .01*_breath*a*(3*cos(t*16+i)+1)
				p.x += .03*_breath*a*sin(t*16+i*.7)
				_puff(i+1,p,(15+31*a)*_breath,(8 if i>3 else 4)+(f+i)%4,i*2+sin(t*13+i),1-.67*a*a)
	else:
		var twin := w==SHOTGUN
		var span := .065 if twin else .074
		if _age<span:
			var size := (46 if twin else 26)*(1-.68*pow(_age/span,2))
			var spread := grip.basis.x*.02848
			_puff(0,outlet-spread if twin else outlet,size,_flash,_spin+_age*2.5,1.0)
			_puff(1,outlet+spread if twin else outlet+Vector3(-.02,.01,-.03),size*.82,(_flash+1)%4,-_spin+_age*5,.85)
		if _age>span and _age<span+.37:
			var a := (_age-span)/.37
			var p := Vector3(.144,-.118,-1.27) if twin else Vector3(.113,-.096,-.70)
			p += Vector3(-7*a,17*a+2.5,-12*a)*.01
			_puff(8,p,(7+a*13)*(1.8 if twin else 1.0),12+_flash,_spin+a,.38*(1-a))
		if twin:
			for i in 2:
				var a := (float(s.get("cycle",_age))-(.455 if i else .425)-.08)/.245
				if a<=0.0 or a>=1.0:
					continue
				var p: Vector3 = $Shotgun/Grip/Hinge/Barrels.global_transform*Vector3(.0324 if i else -.0324,.0128,-.2702+a*.074)
				_puff(2+i,to_local(p)+Vector3.UP*.1*a*a,4+a*9.5,12+(_flash+i)%4,_spin+i+a,.25*(1-a)*smoothstep(0.0,.17,a))
