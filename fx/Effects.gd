extends Node3D
## World effects use a simulation clock; pausing or hit-stop freezes every sheet.
## The source game meshes are packed ArrayMeshes, with the three.js +Z flight
## axis rotated to -Z. Public calls take world coordinates. Place this at identity.

const SOLID_SHADER = preload("res://fx/solid.gdshader")
const STAMP_SHADER = preload("res://fx/stamp.gdshader")
const CLOUD_SHADER = preload("res://fx/cloud.gdshader")
const BLOOD_SHADER = preload("res://fx/blood.gdshader")
const DUST_SHADER = preload("res://fx/dust.gdshader")
const TISSUE = preload("res://fx/tissue.png")
const SPIKE = preload("res://fx/spike.png")
const SLAG = preload("res://fx/slag.png")
const PROJECTILES = {
	"eye":preload("res://fx/eye.res"), "bishop":preload("res://fx/bishop.res"),
	"wraith":preload("res://fx/wraith.res"), "nail":preload("res://fx/nail.res"),
	"stuck":preload("res://fx/stuck.res")
}
const ORGANS = [preload("res://fx/organ0.res"), preload("res://fx/organ1.res"), preload("res://fx/organ2.res")]
const ASH = {
	"eye":[Color("12221a"), Color("29452e"), Color("829e56"), Color("c6de8c"), Color("f5ffd1")],
	"bishop":[Color("310508"), Color("780c04"), Color("cb2305"), Color("ff7831"), Color("ffd48a")],
	"wraith":[Color("481607"), Color("972903"), Color("f47618"), Color("ffc766"), Color("fff0cc")]
}
const HOT = [Color("ffd697"),Color("f1953a"),Color("d6561b"),Color("9f3510")]
const TIMBER = [Color("b88153"),Color("67452e"),Color("302018"),Color("a37243"),Color("dbc29a")]
const IRON = [Color("42322b"),Color("8e6951"),Color("948983"),Color("291e1a")]
const STONE = [Color("716055"),Color("a59486"),Color("413730"),Color("c0ad98"),Color("5c4d43")]
const DIRT = [Color("5b412f"),Color("2b221b"),Color("493323"),Color("8c6448")]

# Most effects write into a ring on emission only. Shader animation handles
# the whole lifetime. Organ and shrapnel pools stream only their live entries.
class Batch:
	var mesh := MultiMesh.new()
	var material: ShaderMaterial
	var cursor := 0
	var count := 0
	var until := 0.0
	func _init(owner: Node3D, label: String, geometry: Mesh, mat: ShaderMaterial, capacity: int):
		mesh.transform_format = MultiMesh.TRANSFORM_3D
		mesh.use_colors = true
		mesh.use_custom_data = true
		mesh.mesh = geometry
		mesh.instance_count = capacity
		mesh.visible_instance_count = 0
		mesh.custom_aabb = AABB(Vector3(-60,-32,-132),Vector3(120,90,192))
		var group := MultiMeshInstance3D.new()
		group.name = label
		group.multimesh = mesh
		group.material_override = mat
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		material = mat
		owner.add_child(group)

	func put(tr: Transform3D, color := Color.WHITE, custom := Color.WHITE) -> void:
		mesh.set_instance_transform(cursor,tr)
		mesh.set_instance_custom_data(cursor,custom)
		mesh.set_instance_color(cursor,color)
		cursor = (cursor+1)%mesh.instance_count
		count = mini(count+1,mesh.instance_count)

	func clear() -> void:
		cursor = 0
		count = 0
		until = 0.0

	func flush(now: float) -> void:
		if until > 0.0:
			if now >= until: clear()
			else: material.set_shader_parameter("clock", now)
		if mesh.visible_instance_count != count:
			mesh.visible_instance_count = count

class Moving:
	var at := Vector3.ZERO
	var v := Vector3.ZERO
	var rot := Basis.IDENTITY
	var spin := Vector3.ZERO
	var size := Vector3.ONE
	var tint := Color.WHITE
	var gravity := 23.0
	var life := 0.0
	var age := 0.0
	var hops := 0
	var radius := 0.0
	var next_drop := 0.0
	var batch: Batch
	var part: MeshInstance3D

class Wake:
	var body: Node3D
	var core: Node3D
	var kind: String
	var origin := Vector3.ZERO
	var offset := Vector3.ZERO
	var fresh := true
	var next := 0.0
	var roll := 0.0

var muzzle := Vector3.ZERO
var weapon_fov := 60.0
var _rng := RandomNumberGenerator.new()
var _time := 0.0
var _query := PhysicsRayQueryParameters3D.new()
var _batches: Array[Batch] = []
var _cloud: Batch
var _wake: Batch
var _spray: Batch
var _ribbon: Batch
var _soot: Batch
var _pools: Batch
var _walls: Batch
var _organs: Array[Batch] = []
var _chips: Batch
var _sparks: Batch
var _flecks: MultiMeshInstance3D
var _spike_material: ShaderMaterial
var _hot_spike: ShaderMaterial
var _ember_material: ShaderMaterial
var _pending: Array[Dictionary] = []
var _movers: Array[Moving] = []
var _offal: Array[Moving] = []
var _jets: Array[Wake] = []
var _pieces: Array[Moving] = []
var _quad := QuadMesh.new()

func _material(shader: Shader, settings := {}, priority := 0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.render_priority = priority
	for key in settings: mat.set_shader_parameter(key,settings[key])
	return mat

func _batch(label: String, geometry: Mesh, mat: ShaderMaterial, capacity: int) -> Batch:
	var batch := Batch.new(self,label,geometry,mat,capacity)
	_batches.append(batch)
	return batch

func _ready() -> void:
	_query.collision_mask = 1
	_quad.size = Vector2.ONE
	var strip := QuadMesh.new()
	strip.size = Vector2.ONE
	strip.subdivide_depth = 11
	var cloud_sheets := {"blast":preload("res://fx/blast.png"), "mist":preload("res://fx/mist.png"),
		"grit":preload("res://fx/dust.png"), "slag":SLAG}
	_cloud = _batch("FireAndSmoke",_quad,_material(CLOUD_SHADER,cloud_sheets,5),240)
	_wake = _batch("Embers",_quad,_material(CLOUD_SHADER,cloud_sheets,7),1024)
	_spray = _batch("Blood",_quad,_material(BLOOD_SHADER,{"sheet":preload("res://fx/spray.png"),"ribbons":false}),1792)
	_ribbon = _batch("RadialJets",strip,_material(BLOOD_SHADER,{"sheet":preload("res://fx/streams.png"),"ribbons":true}),256)
	_soot = _batch("Scorch",_quad,_material(STAMP_SHADER,{"sheet":preload("res://fx/scorch.png"),"soot":true},1),192)
	var ink := {"sheet":preload("res://fx/plate.png")}
	_pools = _batch("FloorStains",_quad,_material(STAMP_SHADER,ink,2),896)
	_walls = _batch("WallStains",_quad,_material(STAMP_SHADER,ink,3),512)
	var flesh := _material(SOLID_SHADER,{"diffuse":TISSUE})
	for i in 3:
		_organs.append(_batch("Tissue%d"%i,ORGANS[i],flesh,64))
	var debris := _material(SOLID_SHADER)
	_chips = _batch("Shrapnel",preload("res://fx/chip.res"),debris,240)
	_sparks = _batch("Cinders",preload("res://fx/cinder.res"),debris,640)
	_spike_material = _material(SOLID_SHADER,{"diffuse":SPIKE,"proximity":0.0})
	_hot_spike = _material(SOLID_SHADER,{"diffuse":SPIKE,"proximity":0.0,"heat":.76})
	_ember_material = _material(SOLID_SHADER,{"diffuse":SLAG,"proximity":0.0})
	var dust := _batch("Flecks",_quad,_material(DUST_SHADER),2000)
	_flecks = get_node("Flecks")
	var seed_value := 88
	for i in 2000:
		seed_value = (seed_value*16807)%2147483647
		var x := seed_value/2147483647.0*38.0-19.0
		seed_value = (seed_value*16807)%2147483647
		var y := seed_value/2147483647.0*10.0
		seed_value = (seed_value*16807)%2147483647
		var z := seed_value/2147483647.0*120.0-91.0
		dust.put(Transform3D(Basis.IDENTITY, Vector3(x,y,z)))
	dust.flush(0.0)
	_batches.erase(dust)

func _r() -> float:
	return _rng.randf()

func _s() -> float:
	return _rng.randf_range(-1.,1.)

func _noise() -> Vector3:
	return Vector3(_s(),_s(),_s())

func _ray(a: Vector3, b: Vector3) -> Dictionary:
	_query.from = a
	_query.to = b
	return get_world_3d().direct_space_state.intersect_ray(_query)

func _safe(v: Vector3) -> Vector3:
	return v.normalized() if v.length_squared()>.00001 else Vector3.UP

func _side(n: Vector3) -> Vector3:
	return (Vector3.UP if absf(n.y)<.8 else Vector3.RIGHT).cross(n).normalized()

# Clip each stamp to the actual collision face, maintaining UV scale after
# clipping. This keeps drips vertical and prevents a mark floating off a crate.
func _stamp(hit: Dictionary, size: float, soot := false) -> void:
	if hit.is_empty() or size<=.001: return
	var n: Vector3 = hit.normal
	var at: Vector3 = hit.position
	var wall := absf(n.y)<.6
	var u := _side(n)
	var v := n.cross(u)
	var width := size
	var height := size*(1.1+_r()*.56 if wall else .72+_r()*.51)
	var x0 := -width*.5
	var x1 := width*.5
	var y0 := -height*.5
	var y1 := height*.5
	var collider := hit.get("collider") as CollisionObject3D
	if collider:
		if not collider is StaticBody3D or collider.get_meta("moving",false): return
		var owner_id := collider.shape_find_owner(hit.shape)
		var shape := collider.shape_owner_get_owner(owner_id) as CollisionShape3D
		if shape and shape.get_meta("moving",false): return
		var ramp: bool=shape!=null and shape.get_meta("ramp",false)
		if ramp and n.y<.55: return
		if shape and (shape.shape is BoxShape3D or ramp):
			var inverse := shape.global_transform.affine_inverse()
			var center := inverse*at
			var edge := Vector3(shape.get_meta("w"), INF, shape.get_meta("d")) if ramp else (shape.shape as BoxShape3D).size*.5
			var a := inverse.basis*u
			var b := inverse.basis*v
			for i in 3:
				if absf(a[i]) > .65:
					x0 = maxf(x0,(-edge[i]-signf(a[i])*center[i])/absf(a[i]))
					x1 = minf(x1,(edge[i]-signf(a[i])*center[i])/absf(a[i]))
				if absf(b[i]) > .65:
					y0 = maxf(y0,(-edge[i]-signf(b[i])*center[i])/absf(b[i]))
					y1 = minf(y1,(edge[i]-signf(b[i])*center[i])/absf(b[i]))
	if x1-x0<.005 or y1-y0<.005: return
	var tr := Transform3D(Basis(u*(x1-x0),v*(y1-y0),n),at+u*(x0+x1)*.5+v*(y0+y1)*.5+n*.005)
	var uv := Color(.5+x0/width,.5-y1/height,.5+x1/width,.5-y0/height)
	if not soot:
		var col := .5 if _r()<.5 else 0.
		var row := .5 if wall else 0.
		uv = Color(col+uv.r*.5,row+uv.g*.5,col+uv.b*.5,row+uv.a*.5)
	var batch := _soot if soot else (_walls if wall else _pools)
	var shade := 1. if soot else .86+.14*_r()
	batch.put(tr,Color(shade,shade,shade),uv)
	batch.flush(_time)

func stain(at: Vector3, normal: Vector3, size: float = 1.) -> void:
	var n := _safe(normal)
	var hit := _ray(at+n*.12,at-n*.45)
	if hit.is_empty(): hit={"position":at,"normal":n}
	_stamp(hit,size)

func _delay(hit: Dictionary, size: float, offset: float) -> void:
	if not hit.is_empty() and _pending.size()<192:
		_pending.append({"hit":hit,"size":size,"due":_time+offset})

# Animated batches encode life, size and sheet selection in transform scale.
# Per-instance custom data holds velocity and emission time in seconds.
func _emit(batch: Batch, at: Vector3, v: Vector3, size: float, life: float, param: float, tint: Color, delay := 0.) -> void:
	var born := _time+delay
	batch.put(Transform3D(Basis.from_scale(Vector3(life,size,param)),at),tint,Color(v.x,v.y,v.z,born))
	batch.until = maxf(batch.until,born+life+(param if batch==_ribbon else 0.))

func _puff(at: Vector3, v: Vector3, size: float, life: float, row: int, opacity: float, delay := 0.) -> void:
	_emit(_cloud,at,v,size,life,row+1.+_r()*.995,Color(1.,1.,1.,opacity),delay)

func _drop(at: Vector3, v: Vector3, size: float, row: int, delay := 0.) -> void:
	var tile := row*4+_rng.randi_range(0,3)
	var drag := (3.5 if row==1 else (.85 if row==0 else 1.75))*(.68+_r()*.8)
	_emit(_spray,at,v,size,.36+_r()*.58,drag,Color(tile/16.,.53+_r()*.47,1.),delay)

func _radial(at: Vector3, axis: Vector3, strength: float) -> void:
	var right := _side(axis)
	var up := right.cross(axis)
	var big := strength>1.75
	var amount := 43 if big else (34 if strength>1.35 else 30)
	var initial := _r()*TAU
	for i in amount:
		var angle := initial+(i+_r()*.96)*TAU/amount
		var depth := (_r()-.53)*(1.88 if i%4==0 else 1.24)
		var velocity := ((right*cos(angle)+up*sin(angle))*sqrt(1.-depth*depth)+axis*depth)*(8.5+_r()*9.)*(1.15 if big else 1.)
		velocity.y += 1.55+_r()*1.73
		var life := .265+_r()*.20
		var delay := .026*_r()
		var previous := at
		# Clip once along the parabolic path instead of tracing each frame.
		for j in range(1,8):
			var t := j*life/7.
			var end := at+velocity*t-Vector3.UP*16.*t*t
			var hit := _ray(previous,end)
			if not hit.is_empty():
				life *= (j-1+previous.distance_to(hit.position)/maxf(.001,previous.distance_to(end)))/7.
				_delay(hit,.34+_r()*.57,delay+life)
				break
			previous=end
		if life<.009: continue
		var width := (.114+pow(_r(),1.5)*.23)*(1.24 if big else 1.)
		_emit(_ribbon,at,velocity,width,life,.084+_r()*.095,Color(_rng.randi_range(0,7)/16.,.72+_r()*.28,1.),delay)

func _blood(at: Vector3, axis: Vector3, strength: float, kill: bool, puncture: bool) -> void:
	var power := sqrt(clampf(strength,.44,2.))
	var span := (5. if kill else 1.75)*power
	var ground := _ray(at,at+Vector3.DOWN*20.)
	_stamp(ground,span*.65)
	if kill:
		_radial(at,axis,strength)
		_delay(ground,span,.068)
		_delay(ground,span*1.47,.154)
	for i in (16 if kill else 4):
		var angle := i*2.4+_r()*.4
		var directed := i<(5 if kill else 2)
		var aim := axis+_noise()*.19 if directed else Vector3(cos(angle),_s()*.22+.09,sin(angle))
		var hit := _ray(at,at+aim*(18. if directed else (11. if kill else 5.)))
		if hit.is_empty() or absf(hit.normal.y)>.6: continue
		_delay(hit,span*(.32+_r()*.52),minf(.27,at.distance_to(hit.position)*.026))
	for i in ceili((13. if kill else 5.)*power):
		var angle := i*2.3999+_r()*.67
		var force := 6.+_r()*8. if kill else 3.7+_r()*6.6
		var push := force*.83 if i%2==0 else 0.
		var v := Vector3(cos(angle),0.,sin(angle))*force*(.54 if push else 1.)+axis*push
		v.y+=_r()*(13. if kill else 8.)-2.
		var count := 17 if kill else 10
		for j in count:
			var t := (j+_r())/count
			var row := 1 if j%4==0 else (3 if t<.45 else (2 if t<.76 else 0))
			var scatter_width := 2.45 if row==1 else .24+(.35+t)*.73
			var diameter := [.087,.244,.147,.187][row] as float
			_drop(at+_noise()*.096,v*(.35+t)+_noise()*scatter_width,diameter*(.56+_r()*.74)*power,row,(i%3)*.035+.025*(1.-t))
		if puncture and i<2: _puff(at,v*.46,.69*power,.11+_r()*.053,4,.44)
		elif not puncture and i<7: _puff(at,v*.39,(2.32 if kill else 1.32)*power,.17+_r()*.18,4,.64)
	if kill:
		for i in ceili(14.*power):
			var angle := i*2.3999+_r()*.65
			var v := Vector3(cos(angle),0.,sin(angle))*(1.5+_r()*5.6)+axis*3.
			v.y=2.+_r()*8.+axis.y*2.
			var value := .64+_r()*.30
			var size := (.39+_r()*.52)*minf(power,1.3)
			var body := _moving(_organs[i%3],at+_noise()*.26,v,Vector3(.74+_r()*.39,.78+_r()*.42,1.)*size,Color(value,value*.89,value*.86),21.+_r()*11.,24.)
			body.radius=size*.105

func _moving(batch: Batch, at: Vector3, v: Vector3, size: Vector3, tint: Color, life: float, gravity: float) -> Moving:
	var body := Moving.new()
	body.at=at
	body.v=v
	body.size=size
	body.tint=tint
	body.gravity=gravity
	body.life=life
	body.batch=batch
	body.spin=Vector3(_s()*13.,_s()*10.,_s()*7.)
	body.rot=Basis.from_euler(_noise()*PI)
	if batch:
		if batch==_sparks or batch==_chips:
			if _movers.size()>=896: _movers.pop_front()
			_movers.append(body)
		else:
			if _offal.size()>=168: _offal.pop_front()
			_offal.append(body)
	return body

func _spark(at: Vector3, v: Vector3, width: float, height: float, life: float, gravity: float, tint: Color) -> void:
	_moving(_sparks,at,v,Vector3(width,height,width*.68),tint,life,gravity)

func _boom(at: Vector3, n: float) -> void:
	_stamp(_ray(at,at+Vector3.DOWN*10.),6.*n,true)
	for i in 13:
		var dir := Vector3(cos(i*TAU/13.),0.,sin(i*TAU/13.))
		_puff(at-Vector3.UP*.33,dir*(9.+_r()*6.)*n+Vector3.UP*_r()*1.7,(1.9+_r())*n,.25+_r()*.13,2,.94)
		_puff(at+_noise()*.3,dir*2.+Vector3.UP*(_r()*2.5+1.),(2.1+_r()*2.9)*n,.62+_r()*.72,3,.44,.17+_r()*.24)
	for i in 22:
		var dir := Vector3(cos(i*2.39),0.,sin(i*2.39))
		_puff(at+_noise()*.27,dir*(1.4+_r()*5.6)*n+Vector3.UP*_r()*6.,(2.7+_r()*3.2)*n,.36+_r()*.36,1,.98,_r()*.09)
	_puff(at,Vector3.UP*2.,9.3*n,.37,1,1.)
	_puff(at,Vector3.UP*.1,11.4*n,.17,0,1.)
	for i in 141:
		var v := Vector3(cos(i*2.4),0.,sin(i*2.4))*(4.+_r()*18.)
		v.y=_r()*17.-3.
		_spark(at,v,.027+_r()*.059,.082+_r()*_r()*.225,.32+_r()*.88,22.,HOT[i%4])
		if i%8==0:
			var size := .14+_r()*.21
			_moving(_chips,at,Vector3(_s()*12.,_r()*14.,_s()*12.),Vector3(size,.33+_r()*.43,size*.42),DIRT[i%3],2.8+_r(),24.)

func _impact(kind: String, at: Vector3, normal: Vector3, power: float) -> void:
	var u := _side(normal)
	var v := normal.cross(u)
	var hit := _ray(at+normal*.09,at-normal*.15)
	if kind=="sparks" and not hit.is_empty():
		var collider := hit.collider as CollisionObject3D
		var shape := collider.shape_owner_get_owner(collider.shape_find_owner(hit.shape))
		if shape: kind=shape.get_meta("kind",kind)
	var metal := kind in ["metal","sparks","gate","grate","roof","cold","drain"]
	var timber := kind in ["wood","beam","crate","plank","ramp"]
	var dirt := kind in ["dirt","slam"]
	var row := 8 if metal else (5 if timber else (7 if dirt else 6))
	var colors := IRON if metal else (TIMBER if timber else (DIRT if dirt else STONE))
	var span := (.46 if metal else (.68 if timber else (.99 if dirt else .89)))*power
	var count := roundi((3 if metal else (7 if timber else 6))*power)
	var seed_angle := _r()*TAU
	if kind!="slam":
		_stamp(hit,(.121+_r()*.069)*power,true)
	for i in count:
		var angle := seed_angle+i*2.39+_s()*.45
		var speed := (6.4 if metal else 4.7)*(.36+_r()*.85)
		var velocity := ((u*cos(angle)+v*sin(angle))*.74+normal*(.33+.65*_r()))*speed+Vector3.UP*1.15
		var size := (.035 if metal or timber else .061)*(.4+_r()*.91)*power
		var scale3 := Vector3(1.,(3.98 if timber else 1.28)*(.61+_r()*.91),.47 if timber else .77)*size
		_moving(_chips,at+normal*.015,velocity,scale3,colors[_rng.randi_range(0,colors.size()-1)],.59+_r()*.73,21.)
	if metal:
		for i in (2+floori(_r()*3.*power)):
			var angle := seed_angle+_s()*.68
			var velocity := (u*cos(angle)+v*sin(angle))*(_r()*7.+4.)+normal*(1.+_r()*3.)+Vector3.UP*1.2
			_spark(at,velocity,.016+_r()*.012,.065+_r()*.105,.075+_r()*.125,23.,HOT[i%4])
	for i in (1 if metal else (2 if timber else 3)):
		var angle := seed_angle+2.17*i
		var velocity := (u*cos(angle)+v*sin(angle))*.79+normal*(.53+_r()*.84)+Vector3.UP*.58
		_puff(at,velocity,span*(1.09+_r()*.48),.26+_r()*.31,row,.73 if i==0 else .51,i*.026)

func burst(kind: String, at: Vector3, strength: float = 1.0, direction: Vector3 = Vector3.UP) -> void:
	var axis := _safe(direction)
	var n := clampf(strength,.05,3.)
	match kind:
		"blood","puncture","kill","pin","gibs":
			_blood(at,axis,n,kind in ["kill","pin","gibs"],kind=="puncture")
		"boom":
			_boom(at,n)
		"spawn","collect":
			var ring := kind=="spawn"
			for i in (34 if ring else 14):
				var r := .76*n if ring else _r()*.32
				var offset := Vector3(cos(i*.185),0.,sin(i*.185))*r
				var speed := offset*(-1. if ring else 3.)+Vector3.UP*(1.8+_r()*3.1)
				_spark(at+offset+Vector3.UP*_r()*.33,speed,.026+_r()*.034,.04+_r()*.12,.28+_r()*.32,2. if ring else 6.,HOT[(2 if ring else 0)+i%2])
				if ring and i%5==0: _puff(at+offset+Vector3.UP*.22,Vector3.UP*1.5-offset,.9*n,.45,2,.8)
		"burn":
			for i in 3:
				_spark(at+_noise()*.16*n,Vector3(_s()*.55,_r()*2.+.7,_s()*.55),.031*n,.048*n,.18+_r()*.18,-1.,HOT[i+1])
			_puff(at+_noise()*.15*n,Vector3(_s()*.32,1.1,_s()*.32),(.36+_r()*.22)*n,.31,1,.85)
		"eye","bishop","wraith":
			_trail(kind,at,axis,true)
		_:
			_impact(kind,at,axis,sqrt(n))

func flame(at: Vector3, dir: Vector3, length: float) -> void:
	var d := minf(12.,length)
	if d<=.08: return
	for i in 4:
		var speed := 24.+_r()*4.
		var offset := minf(d*.7,i*.4)
		var pos := at+dir*offset
		var velocity := dir*speed+Vector3(_s()*1.8,_s()*1.25,_s()*1.8)
		var life := (d-offset)/speed
		_puff(pos,velocity,.9+_r()*.26,life,9,.7)
		_spark(pos,velocity+_noise()*2.,.034,.072,life,-3.,HOT[1+i%2])

# Projectiles are ordinary caller-owned scene nodes; only their trailing
# embers linger when the projectile is removed.
func projectile(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name="Projectile"
	var core := MeshInstance3D.new()
	core.mesh=PROJECTILES.get(kind,PROJECTILES.wraith)
	core.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)
	if kind=="stuck":
		core.material_override=_spike_material
	else:
		core.material_override=_hot_spike if kind=="nail" else _ember_material
		if kind=="bishop": core.scale=Vector3.ONE*1.48
		var jet := Wake.new()
		jet.body=root
		jet.core=core
		jet.roll=_r()*TAU
		jet.kind=kind if ASH.has(kind) or kind=="nail" else "wraith"
		_jets.append(jet)
	return root

func _ember(at: Vector3, v: Vector3, size: float, life: float, tile: int, tint: Color, opacity: float, turn: float) -> void:
	_emit(_wake,at,v,size,life,tile+11.+fposmod(turn/TAU,.995),Color(tint,opacity))

func windup(kind: String, at: Vector3, amount: float) -> void:
	var colors: Array=ASH.get(kind,ASH.wraith)
	var n := clampf(amount,.001,1.)
	_ember(at,Vector3.ZERO,n*1.68,.04,0,colors[2],n*.71,0.)
	_ember(at,Vector3.ZERO,n*.30,.04,1,colors[4],n*.95,n*6.28)

func _trail(kind: String, at: Vector3, dir: Vector3, impact: bool) -> void:
	var colors: Array=ASH.get(kind,ASH.wraith)
	var factor := 1.38 if kind=="bishop" else 1.
	for i in (21 if impact else 5):
		var smoke := i%4==0
		var pos := at+_noise()*.075
		var speed := dir*(_r()*4. if impact else -1.1-_r()*.67)+_noise()*(3.04 if impact else 1.04)+Vector3.UP*(1.95 if impact else .3)
		var life := (.228 if smoke else .119)*(1.+_r()*.72)*(1.38 if impact else 1.)
		var size := (.27+_r()*.13 if smoke else .028+_r()*.052)*factor
		_ember(pos,speed,size,life,(6+i%3%2 if smoke else 5),colors[1 if smoke else 3],.77 if smoke else 1.,_r()*TAU)

func _update_jets(dt: float, camera: Camera3D) -> void:
	for i in range(_jets.size()-1,-1,-1):
		var jet := _jets[i]
		if not is_instance_valid(jet.body) or jet.body.is_queued_for_deletion():
			_jets.remove_at(i)
			continue
		if not jet.body.is_inside_tree() or not jet.body.visible: continue
		var pos := jet.body.global_position
		var dir := -jet.body.global_basis.z.normalized()
		if jet.kind=="nail":
			if not camera: continue
			# Preserve the collision ray. Only the steel model converges from
			# the camera-space weapon muzzle to the sight line over 5.32 m.
			if jet.fresh:
				jet.fresh=false
				jet.origin=camera.global_position
				var port := Vector3(.155,-.123,-1.08)
				if muzzle.z<-.001 and weapon_fov>0.:
					var ratio := tan(deg_to_rad(camera.fov)*.5)/tan(deg_to_rad(weapon_fov)*.5)
					port=Vector3(muzzle.x,muzzle.y,0.)*(-1.08*ratio/muzzle.z)+Vector3.FORWARD*1.08
				jet.offset=camera.global_basis*port-dir*1.08
			var d := jet.origin.distance_to(pos)
			jet.core.visible=d>1.08
			if not jet.core.visible: continue
			var tip := pos+jet.offset*maxf(0.,(6.4-d)/5.32)
			var flight := _safe(dir-jet.offset*(clampf(7.4-d,0.,1.)/5.32))
			var width := minf(1.45,.36+.044*d)
			var stretch := minf(4.35,(d-1.08)/.38)
			var basis3 := Basis.looking_at(flight, Vector3.RIGHT if absf(flight.y)>.98 else Vector3.UP)
			jet.core.global_transform=Transform3D(basis3*Basis.from_scale(Vector3(width,width,stretch)),tip)
			continue
		jet.roll+=dt*9.3
		jet.core.rotation.z=jet.roll
		var colors: Array=ASH[jet.kind]
		var r := jet.core.scale.x
		jet.next-=dt
		while jet.next<=0.:
			_trail(jet.kind,pos+dir*jet.next*11.4,dir,false)
			jet.next+=.021
		_ember(pos,Vector3.ZERO,1.29*r,dt+.001,0,colors[2],.54,0.)
		for j in range(1,5):
			var offset := Vector3(.0214*j*sin(jet.roll+j),.019*j*cos(jet.roll*2.-j),0.)
			_ember(pos-dir*(j*.132+.129)*r+offset,Vector3.ZERO,(.69-j*.08)*r,dt+.001,2+j%2,colors[4-j],.91-.112*j,jet.roll*.57+j)

# Cache face groups but bake the actual pose at the instant of death.
# Rigid weighting is intentional in the original meshes.
class Part:
	var name: String
	var vertices := PackedInt32Array()
	var index := PackedInt32Array()
	var uv := PackedVector2Array()
	var mask := PackedVector2Array()
	var color := PackedColorArray()
	var lookup := {}
	var bone := PackedInt32Array()

var _forms := {}

func _partition(skin: MeshInstance3D, rig: Skeleton3D, form: int) -> Dictionary:
	if _forms.has(form): return _forms[form]
	var source := skin.mesh.surface_get_arrays(0)
	var joints: PackedInt32Array=source[Mesh.ARRAY_BONES]
	var idx: PackedInt32Array=source[Mesh.ARRAY_INDEX]
	var tags: Array[String] = []
	for i in skin.skin.get_bind_count():
		var tag := str(rig.get_bone_name(skin.skin.get_bind_bone(i)))
		if tag.begins_with("ear"): tag="head"
		if tag.begins_with("plate") or tag.begins_with("fore"): tag=tag.replace("plate","arm").replace("fore","arm")
		if tag.begins_with("foot") or tag.begins_with("thigh"): tag=tag.replace("foot","shin").replace("thigh","shin")
		tags.append(tag)
	var groups := {}
	for i in range(0,idx.size(),3):
		var tag := tags[joints[idx[i]*4]]
		if not (tag.begins_with("head") or tag.begins_with("wing") or tag.begins_with("arm") or tag.begins_with("iron") or tag.begins_with("shin")): continue
		if not groups.has(tag):
			groups[tag]=Part.new()
			groups[tag].name=tag
		var part: Part=groups[tag]
		for j in 3:
			var id := idx[i+j]
			if not part.lookup.has(id):
				part.lookup[id]=part.vertices.size()
				part.vertices.append(id)
				part.bone.append(joints[id*4])
				part.uv.append(source[Mesh.ARRAY_TEX_UV][id])
				part.mask.append(source[Mesh.ARRAY_TEX_UV2][id])
				part.color.append(source[Mesh.ARRAY_COLOR][id])
			part.index.append(part.lookup[id])
	var mat := skin.material_override.duplicate() as ShaderMaterial
	mat.set_shader_parameter("wounds",.96)
	mat.set_shader_parameter("lighting",Vector3(.51 if form>=4 else .68,0.,0.))
	var chunks := groups.values()
	for chunk in chunks: chunk.lookup.clear()
	_forms[form]={"chunks":chunks,"vertices":source[Mesh.ARRAY_VERTEX],"material":mat}
	return _forms[form]

func scatter(actor: Node3D, form: int, direction: Vector3, blast: bool = false) -> void:
	var rig := actor.get_node_or_null("Skeleton3D") as Skeleton3D
	var skin := actor.get_node_or_null("Skeleton3D/Skin") as MeshInstance3D
	if not rig or not skin or not skin.skin: return
	var parts := _partition(skin,rig,form)
	var poses: Array[Transform3D]=[]
	for i in skin.skin.get_bind_count():
		var joint := skin.skin.get_bind_bone(i)
		poses.append(skin.global_transform*rig.get_bone_global_pose(joint)*skin.skin.get_bind_pose(i))
	var grips := {}
	for slot in ["held_weapon", "off_hand_weapon"]:
		var held := actor.get(slot) as MeshInstance3D
		if not held or not held.visible or not held.mesh or held.mesh.get_surface_count() == 0: continue
		var socket := held.get_parent() as BoneAttachment3D
		if not socket or socket.bone_idx < 0: continue
		grips["iron" if slot == "held_weapon" else "iron_left"] = held
	var lateral := rig.global_transform.basis.x.normalized() if grips.size() == 2 else Vector3.ZERO
	for tag: String in grips:
		var held: MeshInstance3D = grips[tag]
		var socket := held.get_parent() as BoneAttachment3D
		# Read this frame's joint pose even if the socket signal is still pending.
		var grip := rig.global_transform * rig.get_bone_global_pose(socket.bone_idx) * held.transform
		var source := held.mesh.surface_get_arrays(0)
		var points: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
		var weapon := Part.new()
		weapon.name = tag
		weapon.color = source[Mesh.ARRAY_COLOR]
		weapon.uv = source[Mesh.ARRAY_TEX_UV]
		weapon.mask = source[Mesh.ARRAY_TEX_UV2]
		if source[Mesh.ARRAY_INDEX] != null:
			weapon.index = source[Mesh.ARRAY_INDEX]
		_throw_part(weapon, grip * points, parts.material, direction, blast, lateral)
	var src: PackedVector3Array=parts.vertices
	for part: Part in parts.chunks:
		if grips.has(part.name): continue
		var positions := PackedVector3Array()
		positions.resize(part.vertices.size())
		for j in part.vertices.size(): positions[j]=poses[part.bone[j]]*src[part.vertices[j]]
		_throw_part(part, positions, parts.material, direction, blast)

func _throw_part(part: Part, positions: PackedVector3Array, material: ShaderMaterial, direction: Vector3, blast: bool, lateral := Vector3.ZERO) -> void:
	var bounds := AABB(positions[0],Vector3.ZERO)
	for point in positions: bounds=bounds.expand(point)
	var center := bounds.get_center()
	for j in positions.size(): positions[j]-=center
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=positions
	arrays[Mesh.ARRAY_COLOR]=part.color
	arrays[Mesh.ARRAY_TEX_UV]=part.uv
	arrays[Mesh.ARRAY_TEX_UV2]=part.mask
	if not part.index.is_empty(): arrays[Mesh.ARRAY_INDEX]=part.index
	var geometry := ArrayMesh.new()
	geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var side := -1. if part.name=="iron" or part.name.contains("-") else 1.
	var head := part.name=="head"
	var boost := 1.52 if blast else 1.
	var angle := _r()*TAU
	var speed := Vector3(cos(angle),0.,sin(angle))*(3. if head else 4.7)*boost
	speed.y=(8. if head else (3.3+_r()*5.))*boost
	if lateral.is_zero_approx():
		speed.x+=side*1.7
	speed+=direction*(3. if head else 2.1)*boost
	if not lateral.is_zero_approx():
		# Keep paired blades travelling outwards even on oblique impacts.
		speed = speed.slide(lateral) + lateral * side * (2.8 + 1.7 * absf(cos(angle))) * boost
	if _pieces.size()>=54:
		var oldest: Moving=_pieces.pop_front()
		oldest.part.queue_free()
	var body := _moving(null,center,speed,Vector3.ONE,Color.WHITE,14.+_r()*5.,25.)
	body.spin=Vector3(_r()*9.+3.,_r()*7.-3.,side*(3.+_r()*8.))
	body.rot=Basis.IDENTITY
	body.radius=maxf(.05,bounds.get_shortest_axis_size()*.38)
	body.part=MeshInstance3D.new()
	body.part.name="Gib_"+part.name
	body.part.mesh=geometry
	body.part.material_override=material
	body.part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.part.position=center
	add_child(body.part)
	_pieces.append(body)

func _advance(body: Moving, dt: float) -> void:
	var limb := body.part!=null
	var organ := not limb and body.batch!=_sparks and body.batch!=_chips
	var max_hops := 3 if limb else 2
	var old := body.at
	if body.hops<max_hops:
		body.v.y-=body.gravity*dt
		body.at+=body.v*dt
		if body.batch!=_sparks:
			body.rot=Basis.from_euler(body.spin*dt)*body.rot
			var offset := _safe(body.v)*body.radius
			var hit := _ray(old,body.at+offset)
			if not hit.is_empty():
				var n: Vector3=hit.normal
				body.at=hit.position+n*(body.radius+.006)
				if n.y>.55:
					body.v=body.v.bounce(n)*(.49 if limb else .36)
					body.spin*=.47
					if organ and body.hops==0:
						_stamp(hit,body.size.x*1.47)
						for i in 5: _drop(body.at,Vector3(_s()*2.5,_r()*1.85,_s()*2.5),.09+_r()*.073,i%2)
					body.hops+=1
					if body.hops==max_hops:
						if limb:
							var box := Transform3D(body.rot,Vector3.ZERO)*body.part.mesh.get_aabb()
							body.at.y=hit.position.y-box.position.y-body.radius*.45
						elif organ:
							body.rot=Basis(Quaternion(Vector3.UP,n))*Basis(Vector3.UP,_r()*TAU)*Basis(Vector3.RIGHT,PI*.5)
				else:
					body.v=body.v.bounce(n)*.51
					if organ: _stamp(hit,body.size.x)
		if organ and body.hops==0 and body.age>=body.next_drop:
			body.next_drop=body.age+.055+_r()*.04
			_drop(body.at,Vector3(_s(),-.6,_s()),.098+_r()*.084,0)
	var left := body.life-body.age
	if limb:
		body.part.transform=Transform3D(body.rot.scaled(Vector3.ONE*minf(1.,left)),body.at)
		return
	var tint := body.tint
	var scale3 := body.size
	if body.batch==_sparks:
		var heat := 1.-(body.age/body.life)*(body.age/body.life)
		tint*=Color(heat,heat*heat,heat*heat)
		scale3*=minf(1.,2.5*left/body.life)
		body.rot=Basis(Quaternion(Vector3.UP,_safe(body.v)))
	else:
		scale3*=minf(1.,left if organ else 5.*left/body.life)
	body.batch.put(Transform3D(body.rot*Basis.from_scale(scale3),body.at),tint)

func _motion(list: Array[Moving], dt: float) -> void:
	for i in range(list.size()-1,-1,-1):
		var body := list[i]
		body.age+=dt
		if body.age>=body.life or body.at.y< -4.:
			if body.part: body.part.queue_free()
			list.remove_at(i)
		else:
			_advance(body,dt)

func tick(dt: float, camera: Camera3D) -> void:
	_time+=dt
	_flecks.position=Vector3(sin(_time*.4)*1.5,sin(_time*.28)*.95,cos(_time*.7)*.4)
	for i in range(_pending.size()-1,-1,-1):
		var mark := _pending[i]
		if _time>=mark.due:
			if is_instance_valid(mark.hit.collider):
				_stamp(mark.hit,mark.size)
			_pending.remove_at(i)
	for batch in _organs: batch.clear()
	_chips.clear()
	_sparks.clear()
	_motion(_movers,dt)
	_motion(_offal,dt)
	_motion(_pieces,dt)
	if dt>0.: _update_jets(dt,camera)
	for batch in _batches: batch.flush(_time)

func reset() -> void:
	for body in _pieces: body.part.queue_free()
	_pieces.clear()
	_jets.clear()
	_pending.clear()
	_movers.clear()
	_offal.clear()
	_time=0.
	if _flecks: _flecks.position=Vector3.ZERO
	for batch in _batches:
		batch.clear()
		batch.flush(0.)
