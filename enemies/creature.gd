extends Node3D
## Enemy visual. The encounter controller owns movement, health and facing.
## Local +Z points forward. The root is fixed at ground height.

@export_range(1, 100, 1, "or_greater") var wave: int = 1
@export_range(0, 100, 1, "or_greater") var zone: int = 0
@export_enum("Butcher", "Wraith", "Boar", "Bishop", "Hare", "Watcher") var form: int = 0
## Use editable AnimationPlayer clips in play instead of the original
## continuous joint solver. Either mode retains the material effects.
@export var use_animation_player: bool = false
## Optional rigid weapon using the same atlas. Rotate the mesh under
## the hand socket to change the grip without editing the animated bone.
@export var held_weapon: MeshInstance3D
@export var off_hand_weapon: MeshInstance3D

# Quick melee attacks meet the target halfway through the clip. Both playback
# modes sample the same editable tracks, including the follow-through.
const BUTCHER = 0
const HARE = 4
const CONTACT_FRACTION = 0.5
var _strikes := {}

# Butcher clips share a hip position track followed by joint rotations in
# skeleton order. Cache the resources and the upper-body mask at spawn.
var _idle: Animation
var _walk: Animation
var _attack: Animation
var _hit: Animation
var _upper_body := 0
var _iron := -1
var _last_hit := 0.0
var _last_time := 0.0
var _flinch_start := -INF
var _flinch_strength := 1.0

@onready var rig: Skeleton3D = $Skeleton3D
@onready var skin: MeshInstance3D = $Skeleton3D/Skin
@onready var player: AnimationPlayer = $AnimationPlayer
@onready var material: ShaderMaterial = skin.material_override

var _bones := {}
var _wet := 0.0

func _ready() -> void:
    if held_weapon:
        # A separate packed scene gets its own local material by default.
        held_weapon.material_override = material
    if off_hand_weapon:
        off_hand_weapon.material_override = material
    for i in rig.get_bone_count():
        _bones[rig.get_bone_name(i)] = i
    if form == BUTCHER:
        _idle = player.get_animation(&"idle")
        _walk = player.get_animation(&"walk")
        _attack = player.get_animation(&"attack")
        _hit = player.get_animation(&"hit")
        _iron = _bones[&"iron"]
        for joint in [&"body", &"head", &"apron", &"arm-1", &"arm1", &"fore-1", &"fore1"]:
            _upper_body |= 1 << int(_bones[joint])
    if form == HARE:
        for clip_name in [&"attack_right", &"attack_left"]:
            if not player.has_animation(clip_name):
                continue
            var clip := player.get_animation(clip_name)
            var tracks := {}
            for track in clip.get_track_count():
                if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
                    continue
                var bone := clip.track_get_path(track).get_concatenated_subnames()
                if bone in ["body", "head", "apron", "arm-1", "arm1", "fore-1", "fore1", "ear-1", "ear1"]:
                    tracks[track] = _bones[bone]
            _strikes[clip_name] = tracks
    pose(0.0, {"light": 0.77})
    # BoneAttachment3D normally follows on the next skeleton update.
    for blade in [held_weapon, off_hand_weapon]:
        if blade:
            var socket := blade.get_parent() as BoneAttachment3D
            if socket and socket.bone_idx >= 0:
                socket.transform = rig.get_bone_global_pose(socket.bone_idx)


func splash(amount: float) -> void:
    _wet = clampf(_wet + amount, 0.0, 1.0)
    if material:
        material.set_shader_parameter("wounds", _wet * 0.94)


func pose(_dt: float, s: Dictionary) -> void:
    var t := float(s.get("time", 0.0))
    var p := float(s.get("phase", 0.0))
    var m := float(s.get("move", 0.0))
    var a := float(s.get("attack", 0.0))
    var h := float(s.get("hit", 0.0))
    var f := float(s.get("burn", 0.0))
    var light := float(s.get("light", 1.0))
    _wet = clampf(float(s.get("wounds", _wet)), 0.0, 1.0)
    material.set_shader_parameter("wounds", _wet * 0.94)
    var exposure := (0.91 if form >= 4 else 1.0) * (0.263 + 0.865 * light * light)
    material.set_shader_parameter("lighting", Vector3(exposure, f * (0.78 + 0.22 * sin(t * 34.0)), h))
    if form == BUTCHER:
        _pose_butcher(_dt, t, p, m, a, h, float(s.get("swing_recovery", -1.0)))
        # The cleaver follows the forearm. Its grip belongs to the socket child.
        rig.set_bone_pose_rotation(_iron, Quaternion.IDENTITY)
        return
    var swing: StringName = &""
    var progress := 0.0
    if form == HARE and _strikes.size() == 2:
        var recovery := float(s.get("swing_recovery", -1.0))
        if a > 0.0 or (recovery >= 0.0 and recovery < 1.0):
            swing = &"attack_left" if s.get("left_attack", false) else &"attack_right"
            progress = a * CONTACT_FRACTION if a > 0.0 else lerpf(CONTACT_FRACTION, 1.0, recovery)
        a = 0.0
    if use_animation_player:
        if swing != &"":
            _seek(swing, progress)
        else:
            _play_clip(t, p, m, a, h)
        return
    var step := sin(p) * m
    var sway := cos(p) * m
    var breath := sin(t * 3.54 + p * 0.035)
    if form == 1 or form == 5:
        _hover(t, p, m, a, h, sway, breath)
    else:
        _stride(t, m, a, h, step, sway, breath)
        if swing != &"":
            _layer_swing(swing, progress)


func _pose_butcher(dt: float, t: float, phase: float, move: float, attack: float, hit: float, recovery: float) -> void:
    # A cancelled wind-up has no recovery stamp. Only a completed strike
    # can play the second half, in the same direction as the first.
    var swing := -1.0
    if attack > 0.0:
        swing = CONTACT_FRACTION * clampf(attack, 0.0, 1.0)
    elif recovery >= 0.0 and recovery < 1.0:
        swing = lerpf(CONTACT_FRACTION, 1.0, recovery)

    # The damage flash decays faster than the authored flinch. Trigger the
    # reaction once and let the simulation clock carry it through recovery.
    if t < _last_time or (dt == 0.0 and hit == 0.0):
        _flinch_start = -INF
        _last_hit = 0.0
    if hit > _last_hit:
        _flinch_start = t - minf(dt, 0.04)
        _flinch_strength = 0.14 if hit <= 0.14 else 1.0
    _last_hit = hit
    _last_time = t
    var hurt_time := t - _flinch_start
    var walking := fposmod(phase / TAU, 1.0)
    var resting := fposmod(t, _idle.length)
    if use_animation_player:
        if swing >= 0.0:
            _seek(&"attack", swing)
        elif hurt_time < _hit.length:
            _seek(&"hit", hurt_time / _hit.length)
        elif move > 0.01:
            _seek(&"walk", walking)
        else:
            _seek(&"idle", resting / _idle.length)
        return

    # At full stride or rest, sample only one base clip. Hip translation
    # and both legs always follow locomotion, even at the contact frame.
    var walk_time := walking * _walk.length
    var base := _walk if move >= 1.0 else _idle
    var base_time := walk_time if move >= 1.0 else resting
    var blend := move > 0.0 and move < 1.0
    var hip := base.position_track_interpolate(0, base_time)
    if blend:
        hip = hip.lerp(_walk.position_track_interpolate(0, walk_time), move)
    rig.set_bone_pose_position(0, hip)
    var cut := smoothstep(0.0, 0.16, swing) * (1.0 - smoothstep(0.73, 1.0, swing))
    var flinch := _flinch_strength * (1.0 - smoothstep(0.65, 1.0, hurt_time / _hit.length)) if hurt_time < _hit.length else 0.0
    for joint in rig.get_bone_count():
        if joint == _iron:
            continue
        var track := joint + 1
        var joint_pose := base.rotation_track_interpolate(track, base_time)
        if blend:
            joint_pose = joint_pose.slerp(_walk.rotation_track_interpolate(track, walk_time), move)
        if (_upper_body & (1 << joint)) != 0:
            if flinch > 0.0 and cut < 1.0:
                joint_pose = joint_pose.slerp(_hit.rotation_track_interpolate(track, hurt_time), flinch)
            if cut > 0.0:
                joint_pose = joint_pose.slerp(_attack.rotation_track_interpolate(track, swing * _attack.length), cut)
        rig.set_bone_pose_rotation(joint, joint_pose)


func _layer_swing(name_: StringName, progress: float) -> void:
    # Preserve foot placement while the upper body cuts across the stride.
    var clip := player.get_animation(name_)
    var weight := smoothstep(0.0, 0.16, progress) * (1.0 - smoothstep(0.73, 1.0, progress))
    var tracks: Dictionary = _strikes[name_]
    for track: int in tracks:
        if not clip.track_is_enabled(track):
            continue
        var bone: int = tracks[track]
        var rest := rig.get_bone_pose_rotation(bone)
        var strike := clip.rotation_track_interpolate(track, progress * clip.length)
        rig.set_bone_pose_rotation(bone, rest.slerp(strike, weight))


func _play_clip(t: float, phase: float, move: float, attack: float, hit: float) -> void:
    var clip: StringName = &"idle"
    var progress := fposmod(t, player.get_animation(clip).length) / player.get_animation(clip).length
    if hit > 0.01:
        clip = &"hit"
        progress = lerpf(1.0, 0.16, hit)
    elif attack > 0.01:
        clip = &"attack"
        progress = 0.62 * attack
    elif move > 0.01:
        clip = &"walk"
        progress = fposmod(phase / TAU, 1.0)
    _seek(clip, progress)


func _seek(clip: StringName, progress: float) -> void:
    if player.assigned_animation != clip:
        player.play(clip)
        player.pause()
    player.seek(progress * player.get_animation(clip).length, true)


func _rotate(joint: StringName, x: float, y: float = 0.0, z: float = 0.0, order: EulerOrder = EULER_ORDER_XYZ) -> void:
    rig.set_bone_pose_rotation(_bones[joint], Basis.from_euler(Vector3(x, y, z), order).get_rotation_quaternion())


func _hover(t: float, p: float, m: float, a: float, h: float, sway: float, breath: float) -> void:
    if form == 5:
        var flap := t * 9.4 + p * 0.14
        rig.set_bone_pose_position(_bones.body, Vector3(0, 1.53 + sin(t * 3.6 + p * 0.16) * 0.104 + 0.23 * a, 0))
        _rotate(&"body", 0.075 * breath + 0.19 * m - 0.37 * a - 0.23 * h, sway * 0.084, 0.112 * sin(t * 2.9 + p * 0.16))
        for side: int in [-1, 1]:
            _rotate("wing" + str(side), 0.086, side * (-0.14 + 0.24 * cos(flap)), side * (0.39 * sin(flap) - 0.22 * a))
            _rotate("gut" + str(side), 0.57 * m + 0.20 * breath, 0.08, side * 0.154 * sin(t * 5.5 + side))
        _rotate(&"tail", 0.44 * m + 0.23 * cos(t * 4.4))
    else:
        rig.set_bone_pose_position(_bones.body, Vector3(0, 1.53 + sin(t * 2.2 + p * 0.16) * 0.049 + 0.14 * a, 0))
        _rotate(&"body", 0.053 * breath + 0.16 * m - 0.16 * a - 0.12 * h, sway * 0.062, 0.078 * sin(t * 1.8 + p * 0.16))
        _rotate(&"head", -0.03 - 0.242 * a, 0.154 * sin(t * 1.64), -0.238 + 0.235 * a + 0.087 * breath)
        for side: int in [-1, 1]:
            _rotate("arm" + str(side), -0.13 - 0.19 * side - 0.16 * breath - 1.08 * a, 0.135 * side, side * (0.155 + 0.097 * breath + 0.31 * a))
        _rotate(&"tail", 0.422 * m + 0.094 * cos(t * 2.4))


func _stride(t: float, m: float, a: float, h: float, step: float, sway: float, breath: float) -> void:
    var big := form == 2 or form == 3
    var wind := sin(a * PI)
    _rotate(&"hip", 0, step * 0.136, step * 0.013)
    _rotate(&"body", 0.075 + m * 0.114 + a * 0.28 - h * 0.29 + 0.026 * breath - 0.215 * wind,
        -step * 0.197 + 0.59 * a - 0.39 * wind, 0.037 * breath - step * 0.023 + h * 0.118)
    _rotate(&"head", -0.088 - m * 0.103 - a * 0.14 + 0.042 * breath, -0.43 * a + step * 0.139 + 0.3 * wind, 0.067 * sin(t * 3.1) + h * 0.29)
    if not big:
        _rotate(&"apron", -0.065 - 0.26 * absf(step) - 0.055 * a, step * 0.185)
    var support := 0.0
    for side: int in [-1, 1]:
        var suffix := str(side)
        var stride := step * side
        var lift := maxf(0, -sway * side)
        var hip := -0.22 + stride * (0.35 if big else 0.49) - lift * 0.27 - a * 0.12
        var knee := 0.33 + lift * (0.58 if big else 0.76) + a * 0.20
        var toe := 0.49 * maxf(0, stride) + 0.45 * lift + 0.13 * minf(0, stride)
        _rotate("thigh" + suffix, hip, 0, side * 0.055)
        _rotate("shin" + suffix, knee)
        _rotate("foot" + suffix, toe - hip - knee)
        # Reconstruct the supporting sole as the ankle rolls onto the toe.
        var thigh := rig.get_bone_rest(_bones["thigh" + suffix]).origin
        var shin := rig.get_bone_rest(_bones["shin" + suffix]).origin
        var foot := rig.get_bone_rest(_bones["foot" + suffix]).origin
        var sole := (0.459 if toe > 0.0 else -0.193) if big else (0.255 if toe > 0.0 else -0.083)
        support = maxf(support, -thigh.y - shin.y * cos(hip) + shin.z * sin(hip)
            - foot.y * cos(hip + knee) + foot.z * sin(hip + knee)
            + (0.17 if big else 0.115) * cos(toe) + sole * sin(toe))
        if form == HARE:
            _rotate("arm" + suffix, -0.46 + 0.11 * side - stride * 0.26 - h * 0.36, 0.37 * side - 0.06,
                side * (0.16 + 0.045 * breath))
            _rotate("fore" + suffix, -0.56 + 0.08 * side + 0.07 * breath - 0.10 * m, 0.03 * side, 0.12 * side)
            _rotate("ear" + suffix, 0.044 * breath + side * 0.12 * stride - 0.29 * h)
            continue
        var heavy := side < 0
        var arm := -0.197 - 0.913 * a - 1.36 * wind if heavy else -0.22 - 0.49 * a
        var swing := 0.27 if heavy else (0.32 if big else 0.39)
        _rotate("arm" + suffix, arm - stride * swing * (1 - 0.9 * a) - h * 0.36, 0.04 * side,
            side * (0.079 + 0.087 * breath + 0.135 * a + 0.212 * wind))
        _rotate("fore" + suffix, (-0.257 if heavy else -0.18) + 0.115 * breath - 0.12 * m)
        if big:
            _rotate("plate" + suffix, -0.12 - 0.18 * a, 0, side * (0.52 * wind + 0.23 * a if heavy else 0.08 * a))
    rig.set_bone_pose_position(_bones.hip, Vector3(0, support - 0.013, 0))
    if form == HARE:
        return
    _rotate(&"iron", 1.33 - 0.124 * step - 0.34 * wind + 1.93 * a,
        0.56 + 0.12 * breath - 0.72 * a, 0.28 + 0.085 * step - 0.60 * a, EULER_ORDER_ZXY)
