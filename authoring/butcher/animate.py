"""Butcher A. Pose the deform rig in Godot axes, then key it in Blender.

The authored contact is frame 34 (0.33 s). The game can layer everything
above the hips over locomotion. The cleaver and fingers are rigid children
of the striking forearm and intentionally have no animation channels.
"""
import bpy
from math import cos, radians, sin, sqrt, tau
from mathutils import Matrix, Vector


_C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))
_CT = _C.transposed()
_UPPER = ("body", "arm-1", "fore-1", "head", "arm1", "fore1", "apron")
_LENGTHS = {"idle": 320, "walk": 80, "attack": 66, "hit": 44}


def _xyz(x, y, z):
    # Godot Basis.from_euler(EULER_ORDER_XYZ) in degrees.
    return (Matrix.Rotation(radians(x), 3, 'X') @
            Matrix.Rotation(radians(y), 3, 'Y') @
            Matrix.Rotation(radians(z), 3, 'Z'))


def _sample(rows, frame):
    """Monotone Hermite keys. Keep the attack's stops sharp without overshoot."""
    i = next(i for i in range(len(rows)-1) if frame <= rows[i+1][0])
    a, b = rows[i:i+2]
    h = b[0]-a[0]
    t = (frame-a[0])/h
    def tangent(k, j):
        if k == 0 or k == len(rows)-1:
            return 0.
        l, m, r = rows[k-1:k+2]
        u = (m[j]-l[j])/(m[0]-l[0])
        v = (r[j]-m[j])/(r[0]-m[0])
        return 2*u*v/(u+v) if u*v > 0 else 0.
    return tuple(a[j]+(b[j]-a[j])*t*t*(3-2*t) +
                 h*t*(1-t)*((1-t)*tangent(i,j)-t*tangent(i+1,j))
                 for j in range(1,len(a)))


# Time in hundredths. The shoulder starts the throw, the forearm hangs back,
# then the elbow opens and the free hand pulls against the cut.
#     torso       upper arm     forearm     head       free arm   free fore    apron
_ATTACK = (
 (0,   0,0,0,     0,0,0,        0,0,0,      0,0,0,     0,0,0,     0,0,0,     0,0,0),
 (5,   3,-4,-1,  -7,1,-7,       1,0,0,     -3,4,0,    -7,1,1,    -4,0,0,    -2,0,0),
 (12, -6,-17,-5, -63,8,-23,    -18,7,4,     4,13,4,   -25,4,6,   -17,0,0,   -7,-5,2),
 (19, -14,-24,-8,-112,12,-22,  -27,7,7,    13,19,7,   -39,7,8,   -24,-4,0,  -6,-12,3),
 (23, -12,-21,-9,-118,13,-21,  -31,6,8,    11,17,7,   -42,8,9,   -23,-5,2,  -3,-12,4),
 (27, -2,-5,-9,  -123,14,-17,  -28,3,8,     2,7,6,    -25,5,14,  -16,-2,3,  -2,-6,4),
 (30, 11,15,-7,  -122,10,-10,  -11,-1,6,   -7,-11,5,   0,1,17,   -9,1,5,    -5,1,3),
 (33, 22,33,-4,  -101,3,-1,     30,-6,5,  -14,-26,5,  22,-4,20,  -3,5,6,    -9,8,1),
 (38, 26,38,-5,   -70,-4,1,     29,-13,14,-15,-31,5,  30,-6,19,   2,7,5,   -15,14,-2),
 (42, 25,37,-4,   -68,-4,0,     27,-12,12,-19,-31,4,  27,-6,16,  -3,7,4,   -16,15,-3),
 (50, 16,23,-3,   -51,0,-6,     15,-9,5,  -16,-21,4,  12,-4,9,   -8,5,3,   -10,11,-4),
 (60,  2,4,0,     -11,2,-3,      2,-2,1,   -5,-4,1,   -2,0,3,    -3,0,1,    -2,3,-2),
 (66,  0,0,0,       0,0,0,       0,0,0,      0,0,0,     0,0,0,     0,0,0,     0,0,0),
)

# Sharp chest recoil. The head snaps after the shoulder and settles first.
_HIT = (
 (0,   0,0,0,      0,0,0,       0,0,0,     0,0,0,      0,0,0,     0,0,0,    0,0,0),
 (3,  -9,7,5,      3,1,-3,     -1,0,0,     4,-2,3,     5,0,1,     0,0,0,   -1,1,0),
 (7, -17,14,9,    -2,2,-8,     -5,2,2,   -10,7,11,    -3,8,10,   -4,1,0,   -6,4,3),
 (11,-13,11,6,   -11,1,-9,    -10,2,3,   -15,9,10,   -14,9,14,  -12,2,1,   -8,6,4),
 (18,  1,2,-1,   -15,3,-6,    -10,3,1,    -2,2,3,    -17,4,8,   -15,-1,2,  -6,4,2),
 (25,  6,-3,-3,   -8,2,-4,     -2,0,0,     2,-4,-2,   -7,0,1,    -6,-1,1,  -1,1,0),
 (36,  1,-1,0,    -1,1,-1,      0,0,0,    -2,0,0,      2,0,0,     0,0,0,    0,-1,0),
 (44,  0,0,0,      0,0,0,       0,0,0,     0,0,0,      0,0,0,     0,0,0,    0,0,0),
)


def _upper(clip, n):
    if clip in ("hit", "attack"):
        vals = _sample(_ATTACK if clip == "attack" else _HIT, n)
        return {name:_xyz(*vals[3*i:3*i+3]) for i,name in enumerate(_UPPER)}
    a = tau*n/_LENGTHS[clip]
    if clip == "idle":
        chest = sin(a)+.21*sin(2*a)
        lag = sin(a-.48)
        return {
            "body": _xyz(-1.9*chest, 1.8*sin(a), .92*sin(a+.32)),
            "head": _xyz(1.37*lag, -3.1*sin(a+.23)+1.2*sin(2*a), -1.7*lag),
            "arm-1": _xyz(-1.35*lag, .7*lag, -.88*chest),
            "fore-1": _xyz(1.4*sin(a-.88), -.83*chest, .65*lag),
            "arm1": _xyz(-.9*sin(a+.6), -.62*lag, 1.26*chest),
            "fore1": _xyz(-1.68*lag, 0, .54*lag),
            "apron": _xyz(-.72*lag, .83*sin(a-.62), .39*lag),
        }
    drive = cos(a-.34)
    bob = sin(2*a-.52)
    return {
        "body": _xyz(8+2.7*bob, -18.3*cos(a-.11), 3*sin(a+.48)),
        "head": _xyz(-7-2.6*sin(2*a-.87), 8*cos(a-.16), -2.35*sin(a+.35)),
        "arm-1": _xyz(-12+16*drive, -2*drive, -4-2*sin(a+.7)),
        "fore-1": _xyz(-9+1.6*sin(a-.85), 4+2*sin(a), 1.3*sin(a-.47)),
        "arm1": _xyz(-17-27*drive, 5*drive, 6+3*sin(a)),
        "fore1": _xyz(-16-8*cos(a-.93), -1.8*drive, 0),
        "apron": _xyz(-10-3.5*cos(2*a-.32), 1.5*cos(a-.57), 3*sin(a-.39)),
    }


def _hips(clip, n):
    if clip == "walk":
        a = n*tau/80
        # Compression, drive, short flight. 40 frames per step.
        y, = _sample(((-9,.022),(0,-.052),(6,-.087),(13,-.071),
                      (22,-.015),(31,.022),(40,-.052),(46,-.087)), n%40)
        return Vector((-.043*cos(a-.76),y,.008*sin(2*a))), _xyz(0,10*cos(a),1.8*sin(a-.36))
    if clip == "idle":
        a = n*tau/320
        return Vector((.009*sin(a),.004*sin(a),.004*sin(a-.43))), _xyz(0,.82*sin(a),0)
    if clip == "attack":
        shifts = ((0,0,0,0),(6,.003,-.032,-.01),(21,.047,-.011,-.047),
                  (33,-.036,-.049,.101),(40,-.049,-.079,.106),
                  (53,-.021,-.054,.05),(66,0,0,0))
    else:
        shifts = ((0,0,0,0),(8,-.012,-.015,-.052),(20,-.026,-.058,-.017),
                  (32,-.01,-.018,.006),(44,0,0,0))
    return Vector(_sample(shifts,n)), Matrix.Identity(3)


def _stride(n):
    """Ankle offset (height, forward travel, toe pitch) for one planted step.

    Phase advances 2.55 radians per metre, so the sole moves backwards
    2*pi/2.55 metres per loop. Rotate around the heel, sole and then toe.
    """
    if n <= 25:
        pitch, = _sample(((-6,-17),(0,-11),(5,0),(14,0),(21,20),(25,34),(32,49)),n)
        # Heel and toe on the ten-sided sole, relative to the ankle.
        end = -.1411835 if pitch < 0 else .2791835
        a = radians(pitch)
        return (.115*(cos(a)-1)+end*sin(a),
                .368-n*tau/(80*2.55)+end*(1-cos(a))+.115*sin(a),pitch)
    y,z,r = _stride(25)
    fy,fz,fr = _stride(0)
    return _sample(((21,*_stride(21)),(25,y,z,r),(33,.247,-.445,51),
                    (40,.233,-.422,46),(48,.183,-.276,37),
                    (56,.126,-.035,23),(64,.088,.199,5),
                    (72,.086,.371,-13),(76,.062,.395,-16),
                    (80,fy,fz,fr),(84,*_stride(4))),n)


def _legs(rest, pose, shift, n):
    hip = rest["hip"]
    for side in (-1,1):
        thigh,shin,foot = (joint+str(side) for joint in ("thigh","shin","foot"))
        a,b,c = rest[thigh],rest[shin],rest[foot]
        h = hip+shift+pose["hip"]@(a-hip)
        y,z,pitch = _stride((n+(40 if side==1 else 0))%80) if n is not None else (0,0,0)
        goal = c+Vector((0,y,z))
        line = (goal-h).normalized()
        l1,l2 = (b-a).length,(c-b).length
        reach = min((goal-h).length,l1+l2-.001)
        halfway = (l1*l1-l2*l2+reach*reach)/(2*reach)
        # Track the bent knee inside the hem. A wide outward pole would
        # poke the loaded knee through the smock on every passing step.
        pole = Vector(((-.125 if n is not None else .234)*side,0,1))
        pole = (pole-line*pole.dot(line)).normalized()
        knee = h+halfway*line+sqrt(max(0,l1*l1-halfway*halfway))*pole
        upper = (b-a).rotation_difference(knee-h).to_matrix()
        lower = (c-b).rotation_difference(h+reach*line-knee).to_matrix()
        pose[thigh] = pose["hip"].transposed()@upper
        pose[shin] = upper.transposed()@lower
        pose[foot] = lower.transposed()@_xyz(pitch,0,0)


def animate(rig):
    """Called once on the newly built, unanimated armature. No scene IO."""
    scene = bpy.context.scene
    scene.render.fps = 100
    scene.render.fps_base = 1.0
    scene.frame_start,scene.frame_end = 1,321
    data = rig.animation_data_create()
    rest = {b.name:_CT@b.head_local for b in rig.data.bones}
    for clip, length in _LENGTHS.items():
        action = bpy.data.actions.new(clip)
        action.use_fake_user = True
        data.action = action
        last = {}
        for n in range(length+1):
            pose = _upper(clip,n)
            shift,pose["hip"] = _hips(clip,n)
            _legs(rest,pose,shift,n if clip=="walk" else None)
            for name,rotation in pose.items():
                bone = rig.pose.bones[name]
                bone.rotation_mode = 'QUATERNION'
                q = (_C@rotation@_CT).to_quaternion()
                if name in last and last[name].dot(q)<0:
                    q.negate()
                last[name] = q
                bone.rotation_quaternion = q
                bone.keyframe_insert(data_path="rotation_quaternion",frame=n+1,group=name)
                if name == "hip":
                    bone.location = _C@shift
                    bone.keyframe_insert(data_path="location",frame=n+1,group=name)
        for curve in action.fcurves:
            for key in curve.keyframe_points:
                key.interpolation = 'LINEAR'
        data.action = None
        track = data.nla_tracks.new()
        track.name = clip
        strip = track.strips.new(clip,1,action)
        strip.extrapolation = 'NOTHING'
        track.mute = True
    data.nla_tracks["idle"].mute = False
    scene.frame_set(1)
    return rig
