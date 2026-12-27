@tool
extends Node3D
## The world keeps lighting in mesh attributes, not dynamic PBR light nodes.
var _surfaces: Array[ShaderMaterial] = []
var _glow: ShaderMaterial
var _rotor: Node3D
var _bursts := [Vector4.ZERO, Vector4.ZERO]
var _lit := false
var _lighting := preload("res://world/Relight.gd").new()
var _editor_time := 0.0

func _ready() -> void:
    set_process(Engine.is_editor_hint())
    _lighting.poll(self, 0.0, true)
    if Engine.is_editor_hint():
        return
    for m in find_children("*", "MeshInstance3D"):
        for i in m.mesh.get_surface_count():
            var mat := m.get_active_material(i) as ShaderMaterial
            if mat == null:
                continue
            if mat.resource_name == "light":
                _glow = mat
            elif mat.shader.resource_path.get_file() in ["opaque.gdshader", "cutout.gdshader"] and not _surfaces.has(mat):
                _surfaces.append(mat)
    for n in get_tree().get_nodes_in_group("wind_rotor"):
        if is_ancestor_of(n):
            _rotor = n
            break
    extinguish()

func _process(dt: float) -> void:
    _editor_time += dt
    if _editor_time >= 0.065:
        _lighting.poll(self, _editor_time)
        _editor_time = 0.0

func _exit_tree() -> void:
    _lighting.reset()

func blast(position_world: Vector3, strength: float) -> void:
    var i := 0 if _bursts[0].w < _bursts[1].w else 1
    _bursts[i] = Vector4(position_world.x, position_world.y, position_world.z, strength)

func extinguish() -> void:
    _bursts.fill(Vector4.ZERO)
    _lit = true
    tick(0.0, 0.0, Vector3.ZERO, 0.0)

func tick(dt: float, time: float, pos: Vector3, flash: float) -> void:
    if is_instance_valid(_rotor):
        _rotor.rotation.z = time * 0.16 + sin(time * 0.25) * 0.21
    if _glow:
        _glow.set_shader_parameter("effect_time", time)
    for i in 2:
        _bursts[i].w = maxf(0.0, _bursts[i].w - dt * 2.7)
    var live: bool = flash > 0.0 or _bursts[0].w + _bursts[1].w > 0.0
    if not live and not _lit:
        return
    _lit = live
    var muzzle := Vector4(pos.x, pos.y + 1.3, pos.z, flash)
    for mat in _surfaces:
        mat.set_shader_parameter("muzzle", muzzle)
        mat.set_shader_parameter("fire_a", _bursts[0])
        mat.set_shader_parameter("fire_b", _bursts[1])
