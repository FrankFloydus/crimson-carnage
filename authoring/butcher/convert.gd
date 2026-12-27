extends SceneTree
## Run as an external --script with the Godot project selected by --path.
## The input mesh coordinates, winding and both UV sets are in Godot space.

const ACTOR := "res://enemies/butcher.tscn"
const CLEAVER := "res://enemies/ButcherCleaver.tscn"
const CREATURE := preload("res://enemies/creature.gd")
const SHADER := preload("res://enemies/creature.gdshader")
const PAGES := ["skinHunt0", "skinHunt1", "skinSlaughter0", "skinSlaughter1"]
const IRON := 9


func _init() -> void:
    var file: String = get_script().resource_path.get_base_dir().path_join("asset.json")
    var parser := JSON.new()
    if parser.parse(FileAccess.get_file_as_string(file)) != OK:
        push_error("%s line %d: %s" % [file, parser.get_error_line(), parser.get_error_message()])
        quit(1)
        return
    var data: Dictionary = parser.data
    if data.bones.size() != 15 or data.bones[0][0] != "hip" or data.bones[IRON][0] != "iron":
        push_error("Unexpected Butcher skeleton.")
        quit(1)
        return
    var material := _skin_material()
    if not material or not _save_weapon(data.weapon, material):
        quit(1)
        return
    var weapon_scene := ResourceLoader.load(CLEAVER, "PackedScene", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
    if not weapon_scene:
        quit(1)
        return
    var actor := _build_actor(data, material, weapon_scene)
    var saved := _save_scene(actor, ACTOR)
    actor.free()
    quit(0 if saved else 1)


func _v3(values: Array, offset: int = 0) -> Vector3:
    return Vector3(values[offset], values[offset + 1], values[offset + 2])


func _skin_material() -> ShaderMaterial:
    var mat := ShaderMaterial.new()
    mat.resource_name = "Butcher skin"
    mat.resource_local_to_scene = true
    mat.shader = SHADER
    for i in PAGES.size():
        var page := load("res://enemies/skins/%s.png" % PAGES[i]) as Texture2D
        if not page or page.get_size() != Vector2(256, 256):
            push_error("Missing or invalid Butcher texture: " + PAGES[i])
            return null
        mat.set_shader_parameter("page_" + str(i), page)
    mat.set_shader_parameter("specks", preload("res://enemies/skins/wounds.png"))
    mat.set_shader_parameter("wounds", 0.0)
    mat.set_shader_parameter("lighting", Vector3(0.263 + 0.865 * 0.77 * 0.77, 0, 0))
    return mat


func _geometry(src: Dictionary, title: String) -> ArrayMesh:
    var vertices := PackedVector3Array()
    var normals := PackedVector3Array()
    var colors := PackedColorArray()
    var uv := PackedVector2Array()
    var uv2 := PackedVector2Array()
    for i in src.shade.size():
        vertices.append(_v3(src.position, 3 * i))
        normals.append(_v3(src.normal, 3 * i))
        uv.append(Vector2(src.uv[2 * i], src.uv[2 * i + 1]))
        uv2.append(Vector2(src.uv2[2 * i], src.uv2[2 * i + 1]))
        var shade := clampf(src.shade[i], 0.0, 1.0)
        colors.append(Color(shade, shade, shade, roundf(255.0 * shade) / 255.0))
    var arrays := []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_NORMAL] = normals
    arrays[Mesh.ARRAY_COLOR] = colors
    arrays[Mesh.ARRAY_TEX_UV] = uv
    arrays[Mesh.ARRAY_TEX_UV2] = uv2
    arrays[Mesh.ARRAY_INDEX] = PackedInt32Array(src.index)
    if not src.joints.is_empty():
        arrays[Mesh.ARRAY_BONES] = PackedInt32Array(src.joints)
        arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array(src.weights)
    var mesh := ArrayMesh.new()
    mesh.resource_name = title
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    mesh.surface_set_name(0, title)
    print(title, ": ", vertices.size(), " vertices, ", src.index.size() / 3, " triangles")
    return mesh


func _save_scene(node: Node, path: String) -> bool:
    var scene := PackedScene.new()
    var status := scene.pack(node)
    if status == OK:
        status = ResourceSaver.save(scene, path)
    print(path, ": ", error_string(status))
    return status == OK


func _save_weapon(src: Dictionary, material: ShaderMaterial) -> bool:
    var blade := MeshInstance3D.new()
    blade.name = "Cleaver"
    blade.mesh = _geometry(src, "Butcher cleaver")
    blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var finish := material.duplicate() as ShaderMaterial
    finish.resource_name = "Butcher cleaver"
    finish.resource_local_to_scene = true
    blade.material_override = finish
    var saved := _save_scene(blade, CLEAVER)
    blade.free()
    return saved


func _rotation(frame: Array, joint: int) -> Quaternion:
    # The iron joint is a rigid hand anchor. Only the child instance carries
    # the grip basis. No clip may add a second rotation to the weapon.
    if joint == IRON:
        return Quaternion.IDENTITY
    var q: Array = frame[joint]
    return Quaternion(q[3], q[4], q[5], q[6]).normalized()


func _add_clip(library: AnimationLibrary, title: String, bones: Array, frames: Array, duration: float) -> void:
    var clip := Animation.new()
    clip.resource_name = title
    clip.length = duration
    clip.step = duration / maxi(1, frames.size() - 1)
    if title == "idle" or title == "walk":
        clip.loop_mode = Animation.LOOP_LINEAR
    # Runtime blending reads the hip translation at 0 and rotations at bone + 1.
    var hip := clip.add_track(Animation.TYPE_POSITION_3D)
    clip.track_set_path(hip, NodePath("Skeleton3D:hip"))
    for j in bones.size():
        var track := clip.add_track(Animation.TYPE_ROTATION_3D)
        clip.track_set_path(track, NodePath("Skeleton3D:" + str(bones[j][0])))
        var previous := Quaternion.IDENTITY
        for i in frames.size():
            var time := duration * i / maxi(1, frames.size() - 1)
            if j == 0:
                clip.position_track_insert_key(hip, time, _v3(frames[i][0]))
            var q := _rotation(frames[i], j)
            if previous.dot(q) < 0.0:
                q = -q
            clip.rotation_track_insert_key(track, time, q)
            previous = q
    library.add_animation(title, clip)
    print(title, ": ", frames.size(), " frames, ", clip.get_track_count(), " tracks")


func _build_actor(data: Dictionary, material: ShaderMaterial, weapon_scene: PackedScene) -> Node3D:
    var actor := Node3D.new()
    actor.name = "Butcher"
    actor.set_script(CREATURE)
    actor.set("form", 0)
    var rig := Skeleton3D.new()
    rig.name = "Skeleton3D"
    # Keep the original bind pose and weapon socket. Scale from the soles.
    rig.scale = Vector3.ONE * 1.28
    actor.add_child(rig)
    rig.owner = actor
    var reset := []
    for i in data.bones.size():
        var bone: Array = data.bones[i]
        var parent := int(bone[1])
        var offset := _v3(bone[2])
        if parent >= 0:
            offset -= _v3(data.bones[parent][2])
        rig.add_bone(bone[0])
        rig.set_bone_parent(i, parent)
        rig.set_bone_rest(i, Transform3D(Basis.IDENTITY, offset))
        rig.set_bone_pose_position(i, offset)
        reset.append([offset.x, offset.y, offset.z, 0, 0, 0, 1])

    var skin := MeshInstance3D.new()
    skin.name = "Skin"
    rig.add_child(skin)
    skin.owner = actor
    skin.skeleton = NodePath("..")
    skin.skin = rig.create_skin_from_rest_transforms()
    skin.mesh = _geometry(data.skin, "Butcher")
    skin.material_override = material
    skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    skin.extra_cull_margin = 0.75

    var player := AnimationPlayer.new()
    player.name = "AnimationPlayer"
    actor.add_child(player)
    player.owner = actor
    var library := AnimationLibrary.new()
    _add_clip(library, "RESET", data.bones, [reset], 0.001)
    for title in ["idle", "walk", "attack", "hit"]:
        var clip: Dictionary = data.clips[title]
        _add_clip(library, title, data.bones, clip.frames, clip.length)
    player.add_animation_library("", library)

    # Save the first idle pose for the level editor without altering bind poses.
    var idle: Array = data.clips.idle.frames[0]
    rig.set_bone_pose_position(0, _v3(idle[0]))
    for i in data.bones.size():
        rig.set_bone_pose_rotation(i, _rotation(idle, i))
    var socket := BoneAttachment3D.new()
    socket.name = "RightHand"
    rig.add_child(socket)
    socket.owner = actor
    socket.bone_name = "iron"
    socket.bone_idx = IRON
    socket.transform = rig.get_bone_global_pose(IRON)
    var weapon := weapon_scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as MeshInstance3D
    socket.add_child(weapon)
    weapon.owner = actor
    var rows: Array = data.grip
    var basis := Basis(_v3(rows[0]), _v3(rows[1]), _v3(rows[2])).transposed()
    weapon.transform = Transform3D(basis, _v3(data.get("grip_offset", [0.0, 0.0, 0.0])))
    actor.set("held_weapon", weapon)
    return actor

