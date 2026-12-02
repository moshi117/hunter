"""Bake original, contact-driven walk and run on the native Firefly and Shiori rigs."""
from dataclasses import dataclass
import json
from math import atan2, cos, pi, radians, sin, sqrt, tau
from pathlib import Path

import bpy
from mathutils import Quaternion, Vector

from refine_kuse_gait import Gait, foot_pose

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
FORWARD = -Y
SIDES = ("L", "R")
FPS = 30
FIREFLY_BAKE_FPS = 120
FIREFLY_MOTION = json.loads((Path(__file__).resolve().parents[2] /
                             "data/characters/firefly_locomotion.json").read_text(encoding="utf-8-sig"))

# Each distance is the two-step displacement, in metres. Match the player runtime.
FIREFLY_GAITS = {
    # 日常步态有双脚同时支撑的阶段，轻抬脚、短步幅，躯干和手臂保持放松。
    "Walk": Gait(
        duration=35/FPS, distance=FIREFLY_MOTION["walk_cycle_meters"], stance=.62, stride_bias=.252, lift=.049,
        hip_height=.977, hip_rise=.010, heel_pitch=-.165, toe_pitch=.32,
        lean=.012, arm_swing=.245, elbow_base=.22,
    ),
    "Run": Gait(
        duration=FIREFLY_MOTION["run_cycle_meters"] / FIREFLY_MOTION["run_speed"],
        distance=FIREFLY_MOTION["run_cycle_meters"], stance=.335, stride_bias=.38, lift=.275,
        hip_height=.888, hip_rise=.040, heel_pitch=-.055, toe_pitch=.57,
        lean=.37, arm_swing=.55, elbow_base=1.18,
    ),
}
SHIORI_GAITS = {
    "Walk": Gait(24/FPS, 1.36, .56, .36, .079, .881, .022, -.18, .54, .045, .22, .23),
    "Run": Gait(17/FPS, 2.20, .352, .33, .198, .875, .039, -.079, .67, .265, .41, 1.16),
}
VRM_MAP = {
    "hips": "J_Bip_C_Hips", "spine": "J_Bip_C_Spine", "chest": "J_Bip_C_UpperChest",
    "neck": "J_Bip_C_Neck", "head": "J_Bip_C_Head",
    **{f"{part}.{side}": f"J_Bip_{side}_{native}"
       for side in SIDES for part, native in (("thigh", "UpperLeg"), ("shin", "LowerLeg"),
                                             ("foot", "Foot"), ("toe", "ToeBase"), ("clavicle", "Shoulder"),
                                             ("upper_arm", "UpperArm"), ("forearm", "LowerArm"), ("hand", "Hand"))},
}
PARTS = tuple(VRM_MAP)


@dataclass(frozen=True)
class Shoe:
    heel: float
    toe: float
    width: float


def smooth_ramp(value):
    value = min(1.0, max(0.0, value))
    return value ** 3 * (10.0 + value * (-15.0 + 6.0 * value))


def firefly_walk_ankle(gait, phase, side, sole_y, shoe):
    if phase <= gait.stance:
        support = phase / gait.stance
        pitch = gait.heel_pitch * (1.0 - smooth_ramp(support / .31))
        pitch += gait.toe_pitch * smooth_ramp((support - .57) / .43)
        forward = gait.stride_bias - gait.distance * phase
        lift = 0.0
        width = shoe.width
        pivot = shoe.heel if pitch < 0.0 else shoe.toe
    else:
        travel = 1.0 - gait.stance
        swing = (phase - gait.stance) / travel
        arc = sin(pi * swing) ** 2
        # 摆脚起落两端的速度及加速度接上支撑直线。
        forward = gait.stride_bias - gait.distance * (gait.stance + travel * swing - smooth_ramp(swing))
        lift = gait.lift * arc
        width = shoe.width + .010 * arc
        pitch = gait.toe_pitch * (1.0 - smooth_ramp(swing / .66))
        pitch += gait.heel_pitch * smooth_ramp((swing - .46) / .46)
        pivot = shoe.toe + (shoe.heel - shoe.toe) * smooth_ramp((swing - .34) / .46)
    rotation = Quaternion(X, pitch)
    contact = Vector((width if side == "L" else -width, -forward - pivot, lift))
    return contact - rotation @ Vector((0.0, -pivot, sole_y)), rotation


def floor_contact(gait, phase, side, rest, shoe):
    floor_y = -rest[f"foot.{side}"].z
    if gait is FIREFLY_GAITS["Walk"]:
        return firefly_walk_ankle(gait, phase, side, floor_y, shoe)
    lateral = "R" if side == "L" else "L"  # +X on the rigs used here is anatomical left.
    ankle, orientation = foot_pose(gait, phase, lateral, floor_y, shoe.heel, shoe.toe, shoe.width)
    x_angle = orientation.to_euler("XYZ").x
    # Godot coordinates used by foot_pose to Blender world axes.
    point = Vector((ankle.x, -ankle.z, ankle.y))
    if gait is FIREFLY_GAITS["Run"] and phase > gait.stance:
        # 后脚跟先向臀部回收，再向前送脚。修正腾空轨迹，保留原来的触地速度。
        progress = (phase - gait.stance) / (1.0 - gait.stance)
        wave = sin(pi * progress)
        tuck = progress + .18 * wave
        point.z += gait.lift * (sin(pi * tuck) ** 2 - wave ** 1.35)
        # 脚先在身下回收，临近落地才伸向前。收住腾空阶段的过伸，降低骨盆突沉。
        point.y += .109 * smooth_ramp((progress - .36) / .28) * (1.0 - smooth_ramp((progress - .80) / .20))
    return point, Quaternion(X, x_angle)


def local_ankle_metrics(rest, side):
    thigh = rest[f"thigh.{side}"]
    knee = rest[f"shin.{side}"]
    ankle = rest[f"foot.{side}"]
    return knee - thigh, ankle - knee


def solve_leg(rest, hip, hip_rotation, target, side):
    a, b = local_ankle_metrics(rest, side)
    root = hip + hip_rotation @ (rest[f"thigh.{side}"] - rest["hips"])
    ankle, sole_rotation = target
    vector = ankle - root
    direction = vector.normalized()
    distance = min(vector.length, a.length + b.length - .0001)
    reach = (a.length_squared - b.length_squared + distance * distance) / (2 * distance)
    bend = (FORWARD - direction * FORWARD.dot(direction)).normalized()
    knee = direction * reach + bend * sqrt(max(0.0, a.length_squared - reach * reach))
    thigh_world = (hip_rotation @ a).rotation_difference(knee) @ hip_rotation
    shin_world = (thigh_world @ b).rotation_difference(vector - knee) @ thigh_world
    return thigh_world, shin_world, sole_rotation


def blend_reach_cap(a, b, radius):
    if radius <= 0.0:
        return min(a, b)
    overlap = max(0.0, radius - abs(a - b)) / radius
    return min(a, b) - radius * overlap ** 3 / 6.0


def sample(gait, phase, rest, shoe, arm_room=0.0):
    running = gait.stance < 0.45
    strolling = gait is FIREFLY_GAITS["Walk"]
    firefly_run = gait is FIREFLY_GAITS["Run"]
    sway = sin(tau * phase)
    counter = cos(tau * phase)
    stride_second = (phase + .5) % 1.0
    contacts = {side: floor_contact(gait, local, side, rest, shoe)
                for side, local in zip(SIDES, (phase, stride_second))}
    hip_base = rest["hips"]
    hip = Vector((hip_base.x + (.006 if strolling else .013) * sway, hip_base.y, gait.hip_height))
    hip.z += gait.hip_rise * (.5 - .5 * cos(2 * tau * (phase - .14)))
    hip_yaw = -.036 if strolling else (-.064 if firefly_run else -.087 if running else -.107)
    hip_roll = -.017 if strolling else -.030 if firefly_run else -.040
    pelvis_pitch = .16 + .017 * cos(2.0 * tau * (phase - .18)) if firefly_run else 0.0
    hip_turn = Quaternion(X, pelvis_pitch) @ Quaternion(Z, hip_yaw * counter) @ Quaternion(Y, hip_roll * sway)
    # 双脚换重时平滑接管骨盆高度，并给承重膝留出微屈余量。
    reach_reserve = .0035 if strolling else .008
    reach_blend = .018 if strolling else .023 if firefly_run else 0.0
    for side, (ankle, _) in contacts.items():
        origin = hip_turn @ (rest[f"thigh.{side}"] - hip_base)
        a, b = local_ankle_metrics(rest, side)
        reach = a.length + b.length - reach_reserve
        flat = ankle - hip - origin
        ceiling = ankle.z + sqrt(max(0.0, reach * reach - flat.x * flat.x - flat.y * flat.y)) - origin.z
        hip.z = blend_reach_cap(hip.z, ceiling, reach_blend)
    # 支撑初期略压胸，进入腾空时回弹。头部轻微回正，使眼线在运动中稳定。
    drive = gait.lean + (.031 * cos(2 * tau * (phase - .12)) if running else 0.0)
    torso_yaw = .027 if strolling else .064 if firefly_run else .095
    chest_yaw = torso_yaw if strolling or firefly_run else .096
    rotations = {
        "hips": hip_turn,
        "spine": Quaternion(X, drive * .58) @ Quaternion(Z, torso_yaw * counter),
        "chest": Quaternion(X, drive * .42) @ Quaternion(Z, chest_yaw * counter),
        "neck": Quaternion(X, -drive * .82) @ Quaternion(Y, .02 * sway),
        "head": Quaternion(X, -.027 if firefly_run else 0.0) @ Quaternion(Z, (-.02 if strolling else -.05) * counter),
    }
    leg_pitch = []
    for side, sign in zip(SIDES, (1.0, -1.0)):
        upper, lower, foot = solve_leg(rest, hip, hip_turn, contacts[side], side)
        rotations.update({f"thigh.{side}": hip_turn.inverted() @ upper,
                          f"shin.{side}": upper.inverted() @ lower,
                          f"foot.{side}": lower.inverted() @ foot,
                          f"toe.{side}": Quaternion()})
        leg_dir = upper @ local_ankle_metrics(rest, side)[0]
        leg_pitch.append(atan2(leg_dir.y, -leg_dir.z))
        # 跑步时对侧手臂和前腿相位相接，前臂稍后跟上肩部。
        arm_phase = tau * (phase - (.04 if firefly_run else .065 if running else .05))
        swing = cos(arm_phase)
        if running and not firefly_run:
            swing -= .10 * sin(3.0 * arm_phase)
        swing *= sign
        forearm_lag = sign * cos(tau * (phase - .14))
        arm = rest[f"forearm.{side}"] - rest[f"upper_arm.{side}"]
        down = atan2(-arm.z, abs(arm.x))
        rotations[f"clavicle.{side}"] = Quaternion(Z, (.038 if strolling else .044) * swing)
        arm_drop = (1.38 if running else 1.15 if strolling else 1.27) - arm_room
        shoulder_bias = .36 if firefly_run else .19
        rotations[f"upper_arm.{side}"] = (Quaternion(X, gait.arm_swing * swing - drive * shoulder_bias)
                                         @ Quaternion(Y, sign * (arm_drop - down)))
        forearm = rest[f"hand.{side}"] - rest[f"forearm.{side}"]
        elbow_axis = forearm.cross(FORWARD).normalized()
        elbow_follow = .097 if strolling else .27 if firefly_run else .16
        elbow_bend = gait.elbow_base - elbow_follow * forearm_lag
        if firefly_run:
            # 前摆靠屈肘把手带到胸前，回摆时放开，不把整条手臂抬成直杆。
            elbow_bend += .39 * max(0.0, -swing) ** 2
        rotations[f"forearm.{side}"] = Quaternion(elbow_axis, elbow_bend)
        if strolling:
            # 手腕晚于肩肘一点跟上，走路下垂的手也有自然松弛。
            rotations[f"hand.{side}"] = Quaternion(X, .065 * forearm_lag) @ Quaternion(Y, -.031 * swing)
        else:
            rotations[f"hand.{side}"] = Quaternion(Y, -.064 * swing)
    return hip - hip_base, rotations, leg_pitch


def skirt_splay(radial, leg_pitch):
    lead = max(0.0, leg_pitch[0] * radial.y) * (.75 + .25 * radial.x)
    trail = max(0.0, leg_pitch[1] * radial.y) * (.75 - .25 * radial.x)
    return .049 + .91 * max(lead, trail)


def bake(rig, name, vrm=False, hem_bones=None, sample_fps=FPS, *, clip_length=None, pose_sampler=None, secondary_cycle=None, hand_sampler=None, timeline_fps=FPS):
    gaits = SHIORI_GAITS if vrm else FIREFLY_GAITS
    gait = gaits.get(name, gaits["Run"])
    shoe = Shoe(-.044, .152, .074) if vrm else Shoe(-.041, .148, .072)
    mapping = VRM_MAP if vrm else {name: name for name in PARTS}
    rest = {key: rig.matrix_world @ rig.data.bones[native].head_local for key, native in mapping.items()}
    skirt = {"J_Aim_L_UpperLeg": Vector((1, 0, 0)), "J_Aim_R_UpperLeg": Vector((-1, 0, 0))} if vrm else {
        bone.name: rig.matrix_world @ bone.head_local for bone in rig.data.bones if bone.name.startswith("裙_0_")}
    if skirt and not vrm:
        center = sum(skirt.values(), Vector()) / len(skirt)
        skirt = {key: (point - center).normalized() for key, point in skirt.items()}
    braid = [bone.name for bone in rig.data.bones if bone.name.startswith("ShioriBraid.")]
    rear_hair = {
        bone.name: int(bone.name[-1])
        for bone in rig.data.bones
        if not vrm and bone.name.startswith(("左後髪", "右後髪"))
        and bone.name.endswith(("-1", "-2", "-3", "-4"))
    }
    fingers = [bone.name for bone in rig.data.bones
               if not vrm and len(bone.name) > 2 and bone.name[0] in "左右"
               and bone.name[1:-1] in ("人指","中指","薬指","小指") and bone.name[-1] in "１２３"]
    thumbs = [bone.name for bone in rig.data.bones if bone.name.startswith(("左親指", "右親指"))] if hand_sampler else []
    hem_bones = hem_bones or {}
    native_bones = set(mapping.values()) | set(skirt) | set(braid) | set(rear_hair) | set(fingers) | set(thumbs) | set(hem_bones.values())
    axes = {key: (rig.matrix_world @ rig.data.bones[key].matrix_local).to_quaternion()
            for key in native_bones}
    rig.animation_data_create()
    action = bpy.data.actions.new("Motion " + name)
    rig.animation_data.action = action
    previous = {}
    frames = round((clip_length or gait.duration) * sample_fps)
    frame_step = timeline_fps / sample_fps
    running = gait is FIREFLY_GAITS["Run"] or gait is SHIORI_GAITS["Run"]
    arm_room = (.13 if running else .055) if hem_bones else 0.0
    hem_lag = (.058 if running else .073) / gait.duration
    for step in range(frames + 1):
        keyframe = step * frame_step if pose_sampler else 1 + step * frame_step
        phase = 0.0 if step == frames else step / frames
        energy = 1.0
        if secondary_cycle:
            phase, energy = secondary_cycle(step / frames)
        if pose_sampler:
            displacement, angles, leg_pitch = pose_sampler(step / frames, rest, shoe, arm_room)
        else:
            displacement, angles, leg_pitch = sample(gait, phase, rest, shoe, arm_room)
        delayed_legs = sample(gait, (phase - hem_lag) % 1.0, rest, shoe, arm_room)[2] if hem_bones else None
        hands = hand_sampler(phase, energy, rest, angles) if hand_sampler else {}
        native = {mapping[key]: rotation for key, rotation in angles.items()}
        for key, radial in skirt.items():
            if vrm:
                native[key] = Quaternion(X, .78 * leg_pitch[0 if radial.x > 0 else 1])
            elif radial.length_squared > .5:
                axis = radial.cross(Z)
                splay = skirt_splay(radial, leg_pitch) * energy
                native[key] = Quaternion(axis, splay)
                if key in hem_bones:
                    # 衣摆下半段晚于短裙摆动，向前迈腿的一侧留出最多空间。
                    rear = .5 + .5 * radial.y
                    delay = .28 + .38 * rear
                    follow = splay * (1.0 - delay) + skirt_splay(radial, delayed_legs) * delay * energy
                    # 后部制服骨在穿外套时收束，衣尾只需补轻微滞后。
                    drape = (follow * (.96 - .12 * rear) - splay) * (1.0 - .51 * rear)
                    native[hem_bones[key]] = Quaternion(axis, drape)
        for key in fingers:
            bend = {"１": 16., "２": 26., "３": 12.}[key[-1]]
            scale = .49 + .71 * energy if running else .49
            native[key] = Quaternion(Y, radians(bend * scale if key[0] == "左" else -bend * scale))
        native.update(hands)
        for index, key in enumerate(braid):
            lag = tau * (phase - .08 * (index + 1))
            ease = .046 if name == "Walk" else .091
            native[key] = Quaternion(X, sin(lag) * ease) @ Quaternion(Y, cos(lag) * ease * .53)
        for key, segment in rear_hair.items():
            lag = tau * (phase - .055 * segment)
            trail = .085 if running else .007
            bounce = (.023 if running else .009) * sin(2.0 * lag)
            native[key] = Quaternion(X, (trail + bounce) * energy) @ Quaternion(Y, .014 * sin(lag) * energy)
        for key, delta in native.items():
            bone = rig.pose.bones[key]
            axes_for_bone = axes[key]
            q = axes_for_bone.inverted() @ delta @ axes_for_bone
            if key in previous and q.dot(previous[key]) < 0:
                q.negate()
            previous[key] = q
            bone.rotation_mode = "QUATERNION"
            bone.rotation_quaternion = q
            bone.keyframe_insert(data_path="rotation_quaternion", frame=keyframe, group=key)
        hips = rig.pose.bones[mapping["hips"]]
        hips.location = (axes[hips.name].inverted() @ displacement) / rig.matrix_world.to_scale().z
        hips.keyframe_insert(data_path="location", frame=keyframe, group=hips.name)
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 0 if pose_sampler else 1, action).name = name
    rig.animation_data.action = None
    track.mute = True
    return track
