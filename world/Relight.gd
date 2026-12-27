@tool
extends RefCounted
## A temporary draw mesh is bound to the rendering instance, never to its
## node. Thus the original ArrayMesh, material and packed scenes stay intact.
## The trigger in Level.gd runs once on load, or after an editor adjustment.

# Original source position, radius, RGB, intensity, and fixture pivot.
const SOURCE := [
    [Vector3(4, 3.77, -8.82), 8.05, Vector3(1, 0.25, 0.071), 3.8, Vector3(4, 4.37, -8.82)],
    [Vector3(10.47, 4.53, 3.7), 8.81, Vector3(0.56, 0.74, 0.83), 3.8, Vector3(10.47, 5.13, 3.7)],
    [Vector3(-5.43, 5.18, 6.5), 9.46, Vector3(1, 0.25, 0.071), 3.8, Vector3(-5.43, 5.78, 6.5)],
    [Vector3(-4, 3.77, -42.82), 8.05, Vector3(1, 0.25, 0.071), 3.8, Vector3(-4, 4.37, -42.82)],
    [Vector3(14, 4.8, -19), 8, Vector3(0.45, 0.58, 0.67), 2.52, Vector3(15.962, 5.41, -18.95)],
    [Vector3(14, 4.8, -26), 8, Vector3(0.45, 0.58, 0.67), 2.52, Vector3(15.962, 5.41, -25.95)],
    [Vector3(14, 4.8, -33), 8, Vector3(0.45, 0.58, 0.67), 2.52, Vector3(15.962, 5.41, -32.95)],
    [Vector3(14, 4.8, -40), 8, Vector3(0.45, 0.58, 0.67), 2.52, Vector3(15.962, 5.41, -39.95)],
    [Vector3(-6.83, 3, -26.5), 7.28, Vector3(1, 0.25, 0.071), 3.8, Vector3(-6.83, 3.6, -26.5)],
    [Vector3(1, 5.46, -18), 9.74, Vector3(0.56, 0.74, 0.83), 3.8, Vector3(1, 6.06, -18)],
    [Vector3(1, 5.46, -32), 9.74, Vector3(1, 0.25, 0.071), 3.8, Vector3(1, 6.06, -32)],
    [Vector3(-1, 5.46, -39), 9.74, Vector3(0.56, 0.74, 0.83), 3.8, Vector3(-1, 6.06, -39)],
    [Vector3(-8.7, 2.96, -54.565), 7.24, Vector3(1, 0.25, 0.071), 3.8, Vector3(-8.7, 3.56, -54.565)],
    [Vector3(-8.7, 2.96, -67.565), 7.24, Vector3(1, 0.25, 0.071), 3.8, Vector3(-8.7, 3.56, -67.565)],
    [Vector3(-8.7, 2.96, -79.565), 7.24, Vector3(1, 0.25, 0.071), 3.8, Vector3(-8.7, 3.56, -79.565)],
    [Vector3(8.7, 2.96, -54.565), 7.24, Vector3(1, 0.25, 0.071), 3.8, Vector3(8.7, 3.56, -54.565)],
    [Vector3(8.7, 2.96, -67.565), 7.24, Vector3(1, 0.25, 0.071), 3.8, Vector3(8.7, 3.56, -67.565)],
    [Vector3(8.7, 2.96, -79.565), 7.24, Vector3(1, 0.25, 0.071), 3.8, Vector3(8.7, 3.56, -79.565)],
    [Vector3(3, 4, -85.95), 8.28, Vector3(1, 0.25, 0.071), 3.8, Vector3(3, 4.6, -85.95)],
]
const PAINT := ["opaque.gdshader", "cutout.gdshader"]
var _bound := {}
var _stamp := []
var _pending := false
var _stable := 0.0

func poll(level: Node3D, dt: float, immediate := false) -> void:
    var current := []
    var inv := level.global_transform.affine_inverse()
    for marker in level.get_tree().get_nodes_in_group("level_lights"):
        if not level.is_ancestor_of(marker):
            continue
        var lamp: Node3D = marker.get_parent()
        if not "light_color" in lamp:
            continue
        var c: Color = lamp.get("light_color")
        var rgb := Vector3(c.r, c.g, c.b)
        var energy: float = lamp.get("intensity") if lamp.get("enabled") else 0.0
        current.append([inv * marker.global_position, lamp.get("radius"), rgb, energy,
                lamp, marker.get_meta("index", -1)])
    if current != _stamp:
        _stamp = current
        _pending = true
        _stable = 0.0
    elif _pending:
        _stable += dt
    if immediate or (_pending and _stable >= 0.12):
        _pending = false
        _refresh(level, current)

func _matches(a: Array, b: Array) -> bool:
    return a[0].is_equal_approx(b[0]) and is_equal_approx(a[1],b[1]) and a[2].is_equal_approx(b[2]) and is_equal_approx(a[3],b[3])

func _refresh(level: Node3D, current: Array) -> void:
    reset()
    var removed := SOURCE.duplicate()
    var added := []
    var edited := {}
    # Duplicating a pendant in the editor also duplicates its index.
    # Only one instance can cancel its original contribution.
    for light in current:
        var id: int = light[5]
        if id < 0 or id >= SOURCE.size():
            continue
        if _matches(light, SOURCE[id]) and removed[id] != null:
            removed[id] = null
        else:
            if light[3] > 0.0:
                added.append(light)
            edited[light[4]] = light
    removed = removed.filter(func(l): return l != null)
    if added.is_empty() and removed.is_empty() and edited.is_empty():
        return
    var inv := level.global_transform.affine_inverse()
    for obj in level.find_children("*", "MeshInstance3D", true, false):
        var m := obj as MeshInstance3D
        if not (m.mesh is ArrayMesh):
            continue
        var transform := inv * m.global_transform
        var old := transform
        var emitter: Array = edited.get(m.get_parent(), [])
        if not emitter.is_empty():
            old = Transform3D(Basis.IDENTITY, SOURCE[emitter[5]][4])
        var bounds := m.get_aabb()
        var before := _nearby(removed, old * bounds)
        var after := _nearby(added, transform * bounds)
        if before.is_empty() and after.is_empty() and emitter.is_empty():
            continue
        _build(m, old, transform, before, after, emitter)

func _nearby(lights: Array, bounds: AABB) -> Array:
    var out := []
    for l in lights:
        var d: Vector3 = Vector3.ONE * l[1]
        if bounds.intersects(AABB(l[0] - d, d * 2.0)):
            out.append(l)
    return out

func _build(node: MeshInstance3D, old: Transform3D, now: Transform3D, before: Array, after: Array, emitter: Array) -> void:
    var source := node.mesh as ArrayMesh
    var edited := ArrayMesh.new()
    var any_change := false
    var tint := Vector3.ONE
    if not emitter.is_empty():
        var base: Array = SOURCE[emitter[5]]
        var gain := minf(1.9, emitter[3] / base[3]) * minf(1.0, emitter[1] / base[1])
        tint = ((emitter[2] as Vector3) / (base[2] as Vector3)).min(Vector3.ONE * 4.0) * gain
    for s in source.get_surface_count():
        var a := source.surface_get_arrays(s)
        var mat := node.get_active_material(s) as ShaderMaterial
        if mat != null and mat.shader != null and a[Mesh.ARRAY_CUSTOM0] != null:
            var shader := mat.shader.resource_path.get_file()
            if shader in PAINT or (not emitter.is_empty() and shader == "glow.gdshader"):
                var colors: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
                var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
                var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
                if shader in PAINT:
                    for l in before:
                        any_change = _apply(points, normals, colors, old, l, -1.0) or any_change
                    for l in after:
                        any_change = _apply(points, normals, colors, now, l, 1.0) or any_change
                if not emitter.is_empty():
                    var glow := shader == "glow.gdshader"
                    for i in range(0, colors.size(), 4):
                        if glow or is_zero_approx(colors[i+3]):
                            for k in 3:
                                colors[i+k] *= tint[k] if glow else maxf(tint[k], 0.09)
                            any_change = true
                a[Mesh.ARRAY_CUSTOM0] = colors
        var flags := Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
        if a[Mesh.ARRAY_CUSTOM1] != null:
            flags |= Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
        edited.add_surface_from_arrays(source.surface_get_primitive_type(s), a, [], {}, flags)
    if any_change:
        _bind(node, edited)
        _bound[node] = edited

# Same ramp and normal weighting as the source renderer. Each evaluation
# starts from the original mesh so repeatedly moving a light cannot drift.
func _apply(points: PackedVector3Array, normals: PackedVector3Array, colors: PackedFloat32Array,
        tr: Transform3D, l: Array, signum: float) -> bool:
    var radius: float = l[1]
    var radius_squared := radius * radius
    var center: Vector3 = l[0]
    var energy: Vector3 = l[2] * (l[3] * signum)
    var normal_transform := tr.basis.inverse().transposed()
    var changed := false
    for i in points.size():
        var j := 4 * i
        var weight := colors[j+3]
        if weight <= 0.0:
            continue
        var delta := center - (tr * points[i])
        var d2 := delta.length_squared()
        if d2 >= radius_squared:
            continue
        var d := sqrt(d2)
        var n := (normal_transform * normals[i]).normalized()
        var factor := pow(1.0 - d / radius, 2.4) * (0.46 + maxf(0.0, delta.dot(n) / (d + 0.01))) * weight
        colors[j] += energy.x * factor
        colors[j+1] += energy.y * factor
        colors[j+2] += energy.z * factor
        changed = true
    return changed

func _bind(node: MeshInstance3D, mesh: Mesh) -> void:
    var handle := node.get_instance()
    RenderingServer.instance_set_base(handle, mesh.get_rid())
    for i in mesh.get_surface_count():
        var mat := node.get_active_material(i)
        if mat:
            RenderingServer.instance_set_surface_override_material(handle, i, mat.get_rid())

func reset() -> void:
    for m in _bound:
        if is_instance_valid(m) and m.mesh:
            _bind(m, m.mesh)
    _bound.clear()
