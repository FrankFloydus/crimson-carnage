extends SceneTree
# Godot 4.8 --headless --path work/butcher --fixed-fps 120 --script <absolute path to verify.gd>
# All test edits are in memory. Geometry measurements are informational, in actor space.

const PATH := "res://enemies/butcher.tscn"
const EPS := 0.00015
const STEPS := 24

var failures := PackedStringArray()
var actor: Node3D
var rig: Skeleton3D
var fore: int
var socket: BoneAttachment3D
var blade: MeshInstance3D
var points := PackedVector3Array()
var local_grip: Transform3D
var arm_grip: Transform3D
var max_drift := 0.0
var samples := 0

func _init() -> void:
    run.call_deferred()

func check(ok: bool, message: String) -> void:
    if not ok and not failures.has(message):
        failures.append(message)
        printerr("FAIL  ", message)

func finish() -> void:
    print("Butcher: %d samples, max grip drift %.8f, %d failures." % [samples, max_drift, failures.size()])
    quit(0 if failures.is_empty() else 1)

func error_between(a: Transform3D, b: Transform3D) -> float:
    var e := a.origin.distance_to(b.origin)
    for i in 3:
        e = maxf(e, a.basis[i].distance_to(b.basis[i]))
    return e

func equipped(node: Node3D) -> bool:
    var weapon := node.get("held_weapon") as MeshInstance3D
    var skeleton := node.get_node_or_null("Skeleton3D") as Skeleton3D
    var skin := node.get_node_or_null("Skeleton3D/Skin") as MeshInstance3D
    if not weapon or not skeleton or not skin or not weapon.visible or not weapon.mesh:
        return false
    if not skin.material_override or skin.material_override != weapon.material_override:
        return false
    var mount := weapon.get_parent() as BoneAttachment3D
    if not mount or mount.get_parent() != skeleton or not mount.visible or weapon.mesh.get_surface_count() == 0:
        return false
    var joint := mount.bone_idx
    var right := skeleton.find_bone("fore-1")
    if joint < 0 or right < 0:
        return false
    return joint == right or (skeleton.get_bone_name(joint) == &"iron" and skeleton.get_bone_parent(joint) == right)

func check_level() -> void:
    # Inspect the actual packed wave instances, including any per-instance
    # overrides. Never run the level's input, preferences or rendering code.
    var scene := load("res://levels/TheTithe.tscn") as PackedScene
    check(scene != null, "Cannot load TheTithe.")
    if not scene: return
    var level := scene.instantiate()
    var encounters := level.get_node_or_null("Encounters")
    check(encounters != null, "TheTithe has no Encounters branch.")
    if encounters:
        encounters.owner = null
        level.remove_child(encounters)
        root.add_child(encounters)
        await process_frame
        var total := 0
        var valid := 0
        for node in encounters.find_children("*", "Node3D", true, false):
            var npc := node as Node3D
            if npc.scene_file_path != PATH and not str(npc.name).begins_with("Butcher_") and not (npc.has_method("pose") and npc.get("form") == 0):
                continue
            total += 1
            var ok := equipped(npc)
            if ok: valid += 1
            check(ok, "Unequipped or wrong grip in " + str(npc.get_path()))
        check(total > 0, "No Butchers found in TheTithe.")
        print("TheTithe: %d/%d Butchers equipped." % [valid, total])
        encounters.free()
    var display := level.get("display") as Node
    if display and not display.get_parent(): display.free()
    level.free()

func relative_grip() -> Transform3D:
    var frame := rig.global_transform * rig.get_bone_global_pose(fore)
    return frame.affine_inverse() * blade.global_transform

func check_grip(label: String) -> void:
    samples += 1
    var drift := error_between(arm_grip, relative_grip())
    max_drift = maxf(max_drift, drift)
    check(drift < EPS, label + ": grip moves relative to fore-1.")
    check(error_between(local_grip, blade.transform) < EPS, label + ": local mesh transform overwritten.")
    var joint := rig.global_transform * rig.get_bone_global_pose(socket.bone_idx)
    check(error_between(socket.global_transform, joint) < EPS, label + ": socket does not follow its bone.")
    check(blade.is_visible_in_tree(), label + ": weapon hidden.")

func sample_state(action: String, t: float) -> Dictionary:
    return {"time":t*2.0, "phase":TAU*t, "move":1.0 if action == "walk" else 0.0,
        "attack":t if action == "attack" else 0.0, "hit":1.0-t if action == "hit" else 0.0,
        "swing_recovery":t if action == "recovery" else -1.0}

func exercise(animation: bool) -> void:
    actor.set("use_animation_player", animation)
    var mode := "AnimationPlayer" if animation else "Procedural"
    var minima := {}
    var reach := -INF
    var reach_at := 0.0
    var movement := 0.0
    var start := Transform3D.IDENTITY
    for action: String in ["idle", "walk", "attack", "recovery", "hit"]:
        var min_y := INF
        for j in range(STEPS+1):
            var t := float(j)/STEPS
            actor.call("pose", 1.0/60.0, sample_state(action, t))
            await process_frame
            check_grip(mode + " " + action)
            var relative := actor.global_transform.affine_inverse() * blade.global_transform
            if action == "attack":
                if j == 0: start = relative
                movement = maxf(movement, error_between(start, relative))
            for vertex in points:
                var pos := relative * vertex
                min_y = minf(min_y, pos.y)
                if action == "attack" and pos.z > reach:
                    reach = pos.z
                    reach_at = t
        minima[action] = min_y
    check(movement > EPS, mode + ": blade stayed motionless throughout attack.")
    print("%s blade min Y (m): idle %.4f, walk %.4f, attack %.4f, recovery %.4f, hit %.4f. Attack max Z %.4f m at %.3f." % [mode, minima.idle, minima.walk, minima.attack, minima.recovery, minima.hit, reach, reach_at])
    for key in minima:
        if minima[key] < -EPS:
            print("NOTE  %s %s crosses actor ground by %.4f m." % [mode, key, -minima[key]])

func check_scatter(mode: String) -> void:
    var scene := load("res://fx/Effects.tscn") as PackedScene
    check(scene != null, "Cannot load Effects.tscn.")
    if not scene: return
    var fx := scene.instantiate()
    root.add_child(fx)
    await process_frame
    fx.call("scatter", actor, 0, Vector3(.74,.11,-.66).normalized(), false)
    var named := 0
    var matches := 0
    var iron_error := INF
    for child in fx.get_children():
        var piece := child as MeshInstance3D
        if not piece or not piece.mesh or piece.mesh.get_surface_count() == 0: continue
        if str(piece.name).begins_with("Gib_iron"): named += 1
        if piece.mesh.surface_get_array_len(0) != points.size(): continue
        var detached: PackedVector3Array = piece.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        var error := 0.0
        for j in points.size():
            var expected := blade.global_transform * points[j]
            var actual := piece.global_transform * detached[j]
            error = maxf(error, expected.distance_to(actual))
        if piece.name == &"Gib_iron": iron_error = error
        if error < EPS: matches += 1
    print("%s edited grip: %d Gib_iron, %d world geometry matches, max vertex error %.8f m." % [mode, named, matches, iron_error])
    check(named == 1 and matches == 1 and iron_error < EPS, mode + ": expected one Gib_iron matching the edited weapon in world space.")
    fx.call("reset")
    await process_frame
    check(not fx.has_node("Gib_iron"), mode + ": reset retained Gib_iron.")
    fx.free()

func run() -> void:
    await check_level()
    var scene := load(PATH) as PackedScene
    check(scene != null, "Cannot load butcher.tscn.")
    if not scene:
        finish()
        return
    actor = scene.instantiate() as Node3D
    blade = actor.get("held_weapon") as MeshInstance3D
    if blade: local_grip = blade.transform
    actor.transform = Transform3D(Basis(Vector3.UP, .83), Vector3(-2.61,1.42,3.8))
    root.add_child(actor)
    await process_frame
    var ok := equipped(actor) and actor.has_method("pose")
    check(ok, "Need a visible held_weapon sharing the skin material directly under a fore-1 or fixed iron socket.")
    if ok:
        rig = actor.get_node("Skeleton3D") as Skeleton3D
        fore = rig.find_bone("fore-1")
        socket = blade.get_parent() as BoneAttachment3D
        points = blade.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        check(not points.is_empty(), "Blade has no vertices.")
        arm_grip = relative_grip()
        check_grip("Ready")
        await exercise(false)
        await exercise(true)
        # Simulate inspector translation and rotation without altering either
        # the source scene or the attachment's driven transform.
        var authored := local_grip
        var original := arm_grip
        for animation in [false, true]:
            var mode := "AnimationPlayer" if animation else "Procedural"
            var change := Transform3D(Basis(Vector3.RIGHT, -.28 if animation else .19), Vector3(.03, .02, -.04))
            local_grip = authored * change
            blade.transform = local_grip
            arm_grip = original * change
            actor.set("use_animation_player", animation)
            for action: String in ["idle","walk","hit","recovery","attack"]:
                actor.call("pose", .01, sample_state(action, .68))
                await process_frame
                check_grip(mode + " edited " + action)
            await check_scatter(mode)
    actor.free()
    finish()

