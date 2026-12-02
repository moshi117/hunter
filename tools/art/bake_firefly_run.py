"""Retarget CMU running and braking, then bake the local Firefly model with its coat.

Blender: -b firefly_layered.blend --python tools/art/bake_firefly_run.py -- RUN.bvh STOP.bvh OUTPUT.glb
Capture: CMU Graphics Lab, subject 16 trials 55 and 08. NSF EIA-0196217.
https://mocap.cs.cmu.edu/search.php?subjectnumber=16
BVH conversion: Bruce Hahne, https://github.com/una-dinosauria/cmu-mocap
"""
import sys
from math import atan2, cos, pi, radians, sin, tau
from pathlib import Path

import bpy
from mathutils import Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bake_humanoid_gait import (FIREFLY_GAITS, FIREFLY_MOTION, FORWARD, SIDES, X, Y, Z, bake,
                                blend_reach_cap, floor_contact, local_ankle_metrics,
                                sample, smooth_ramp, solve_leg)
from export_local_pmx_preview import preserve_material_layers

MOTION = FIREFLY_MOTION
FPS = 120
RUN_SPEED = MOTION["run_speed"]
START_ACCEL = 15.0
START_TIME = 57 / FPS
STOP_TIME = MOTION["stop_duration"]
PIVOT_TIME = MOTION["pivot_duration"]
LAND_PHASES = tuple(index / MOTION["phase_count"] for index in range(MOTION["phase_count"]))
RUN = FIREFLY_GAITS["Run"]
WALK = FIREFLY_GAITS["Walk"]


def capture(path):
    bpy.ops.import_anim.bvh(filepath=str(path.resolve()), axis_forward="Z", axis_up="Y",
                            update_scene_fps=False)
    source = bpy.context.object
    rows = []
    for frame in range(1, int(source.animation_data.action.frame_range[1]) + 1):
        bpy.context.scene.frame_set(frame)
        rows.append({bone.name: source.matrix_world @ bone.head for bone in source.pose.bones})
    forward = rows[-1]["Hips"] - rows[0]["Hips"]
    forward.z = 0.0
    forward.normalize()
    lateral = forward.cross(Z)
    # The source BVH and this rig use opposite lateral axes after Blender import.
    across = rows[0]["LeftUpLeg"] - rows[0]["RightUpLeg"]
    if lateral.dot(across) < 0.0:
        lateral.negate()
    for row in rows:
        origin = row["Hips"]
        for key, value in row.items():
            offset = value - origin
            row[key] = Vector((offset.dot(lateral), -offset.dot(forward), offset.z))
    bpy.data.objects.remove(source, do_unlink=True)
    return rows


def capture_run(rows, phase):
    # Match left touchdown halfway into the filmed stride; close the seam across nearby samples.
    frame = 81. + ((phase + .5) % 1.) * 68.
    low = min(int(frame), len(rows) - 2)
    pose = {name: value.lerp(rows[low + 1][name], frame - low) for name, value in rows[low].items()}
    if frame > 141.:
        seam = smooth_ramp((frame - 141.) / 8.)
        pose = {name: value.lerp(rows[81][name], seam) for name, value in pose.items()}
    return pose


# 每组关键姿势以左脚着地为起点。右臂位于同一动作的另一半周期。
# 上臂前后摆、肘关节屈曲和侧向留量以度为单位。
WALK_ARMS = (
    (0., 15., 12., 14.),
    (.11, 17., 10., 14.),
    (.27, 5., 13., 12.),
    (.45, -16., 18., 12.),
    (.57, -20., 20., 13.),
    (.74, -9., 16., 14.),
    (.88, 9., 12., 14.),
    (1., 15., 12., 14.),
)
RUN_ARMS = (
    (0., 37., 30., 15.),
    (.10, 43., 26., 17.),
    (.24, 21., 45., 16.),
    (.39, -20., 73., 14.),
    (.51, -31., 83., 13.),
    (.62, -21., 79., 14.),
    (.76, 5., 56., 14.),
    (.89, 26., 37., 15.),
    (1., 37., 30., 15.),
)
REST_ARMS = (2., 13., 16.)
# 骨盆偏航/侧倾、胸肩反扭/侧倾、视线补偿、前倾，按完整步态关键姿势布置。
WALK_BODY = (
    (0., -4.0, -1.0, 5.5, 1.3, -2.9, 1.9),
    (.13, -2.8, -2.6, 4.4, 2.3, -2.2, 2.9),
    (.27, .6, -1.9, -.2, 1.1, .1, 1.4),
    (.41, 3.6, .5, -4.2, -.7, 2.2, 1.5),
    (.50, 4.0, 1.0, -5.5, -1.3, 2.9, 1.9),
    (.63, 2.8, 2.6, -4.4, -2.3, 2.2, 2.9),
    (.77, -.6, 1.9, .2, -1.1, -.1, 1.4),
    (.91, -3.6, -.5, 4.2, .7, -2.2, 1.5),
    (1., -4.0, -1.0, 5.5, 1.3, -2.9, 1.9),
)


def stride_keys(keys, phase):
    # 周期 Hermite 插值保留过关键姿势时的速度，避免每一帧关键姿势都刹一下。
    phase %= 1.
    for index, second in enumerate(keys[1:], 1):
        if phase >= second[0]:
            continue
        first = keys[index - 1]
        prev = keys[index - 2] if index > 1 else (keys[-2][0] - 1., *keys[-2][1:])
        following = keys[index + 1] if index + 1 < len(keys) else (keys[1][0] + 1., *keys[1][1:])
        duration = second[0] - first[0]
        t = (phase - first[0]) / duration
        t2, t3 = t * t, t ** 3
        return tuple((2*t3 - 3*t2 + 1)*a + (t3 - 2*t2 + t)*duration*(b-p)/(second[0]-prev[0])
                     + (-2*t3 + 3*t2)*b + (t3-t2)*duration*(n-a)/(following[0]-first[0])
                     for p, a, b, n in zip(prev[1:], first[1:], second[1:], following[1:]))
    return keys[0][1:]


def pose_arms(rest, rotations, phase=0., keys=None):
    for side, sign in zip(SIDES, (1., -1.)):
        upper = f"upper_arm.{side}"
        lower = f"forearm.{side}"
        parent = rotations["hips"] @ rotations["spine"] @ rotations["chest"] @ rotations[f"clavicle.{side}"]
        pitch, flex, spread = map(radians, stride_keys(keys, phase + (.5 if side == "R" else 0.))
                                  if keys is not None else REST_ARMS)
        # 肩膀驱动前后摆，肘在前后摆动平面里屈伸。保持外侧间距给衣袖留空间。
        target = Vector((sign * sin(spread), sin(pitch) * cos(spread), -cos(pitch) * cos(spread)))
        flex_plane = (FORWARD - target * FORWARD.dot(target)).normalized()
        forearm_target = target * cos(flex) + flex_plane * sin(flex)
        arm = rest[lower] - rest[upper]
        forearm = rest[f"hand.{side}"] - rest[lower]
        arm_world = parent @ rotations[upper]
        arm_world = (arm_world @ arm).rotation_difference(target) @ arm_world
        forearm_world = arm_world @ rotations[lower]
        forearm_world = (forearm_world @ forearm).rotation_difference(forearm_target) @ forearm_world
        rotations[upper] = parent.inverted() @ arm_world
        rotations[lower] = arm_world.inverted() @ forearm_world

def run_pose(rows, phase, rest, shoe, arm_room):
    pose = capture_run(rows, phase)
    _, rotations, _ = sample(RUN, phase, rest, shoe, arm_room)
    across = (pose["LeftArm"] - pose["RightArm"]).normalized()
    hip_axis = (pose["LeftUpLeg"] - pose["RightUpLeg"]).normalized()
    roll = atan2(hip_axis.z, hip_axis.x)
    yaw = atan2(hip_axis.y, hip_axis.x)
    torso_yaw = atan2(across.y, across.x)
    lean_axis = pose["Neck1"] - pose["Hips"]
    pitch = atan2(-lean_axis.y, lean_axis.z)
    # Capture gives the shoulders and pelvis independent timing. Fit to the coat's arm clearance.
    rotations["hips"] = Quaternion(X, .105) @ Quaternion(Z, .47 * yaw) @ Quaternion(Y, -.58 * roll)
    lean = min(.37, max(.23, pitch * .68 + .09))
    counter_yaw = .49 * (torso_yaw - yaw)
    rotations["spine"] = Quaternion(X, .56 * lean) @ Quaternion(Z, counter_yaw * .57)
    rotations["chest"] = Quaternion(X, .44 * lean) @ Quaternion(Z, counter_yaw * .43)
    rotations["neck"] = Quaternion(X, -.82 * lean)
    rotations["head"] = Quaternion(X, -.038) @ Quaternion(Y, .16 * roll)
    pose_arms(rest, rotations, phase, RUN_ARMS)
    height = RUN.hip_height + RUN.hip_rise * (.5 - .5 * cos(2. * tau * (phase - .075)))
    offset = Vector((.012 * sin(tau * phase), -.020, height - rest["hips"].z))
    contacts = run_contacts(phase, rest, shoe)
    return place_feet(rest, offset, rotations, contacts)


def place_feet(rest, offset, rotations, contacts, supports=None):
    hip_base = rest["hips"]
    hip = hip_base + offset
    turn = rotations["hips"]
    pitches = []
    for side, (ankle, _) in contacts.items():
        if supports is not None and side not in supports:
            # 腾空腿可以收膝，避免自由脚的轨迹把承重骨盆拖到地上。
            continue
        anchor = turn @ (rest[f"thigh.{side}"] - hip_base)
        thigh, shin = local_ankle_metrics(rest, side)
        reach = thigh.length + shin.length - .006
        flat = ankle - hip - anchor
        ceiling = ankle.z + max(0., reach * reach - flat.x * flat.x - flat.y * flat.y) ** .5 - anchor.z
        hip.z = blend_reach_cap(hip.z, ceiling, .016)
    for side, target in contacts.items():
        upper, lower, foot = solve_leg(rest, hip, turn, target, side)
        rotations[f"thigh.{side}"] = turn.inverted() @ upper
        rotations[f"shin.{side}"] = upper.inverted() @ lower
        rotations[f"foot.{side}"] = lower.inverted() @ foot
        direction = upper @ local_ankle_metrics(rest, side)[0]
        pitches.append(atan2(direction.y, -direction.z))
    return hip - hip_base, rotations, pitches


def run_contacts(phase, rest, shoe):
    return {side: floor_contact(RUN, (phase + index * .5) % 1., side, rest, shoe)
            for index, side in enumerate(SIDES)}


def walk_pose(phase, rest, shoe, arm_room):
    _, rotations, _ = sample(WALK, phase, rest, shoe, arm_room)
    # 骨盆在过单脚支撑点时换重，头部的反向补偿留出视线稳定性。
    stride = tau * phase
    offset = Vector((.021 * sin(stride - .34), -.009 * cos(2. * stride - .45),
                     .964 + .018 * (.5 - .5 * cos(2. * stride - .70)) - rest["hips"].z))
    hip_yaw, hip_roll, chest_yaw, chest_roll, head_yaw, lean = map(radians, stride_keys(WALK_BODY, phase))
    rotations["hips"] = Quaternion(Z, hip_yaw) @ Quaternion(Y, hip_roll)
    rotations["spine"] = Quaternion(X, lean * .56) @ Quaternion(Z, (chest_yaw - hip_yaw) * .47)
    rotations["chest"] = Quaternion(X, lean * .44) @ Quaternion(Z, (chest_yaw - hip_yaw) * .53) @ Quaternion(Y, chest_roll)
    rotations["neck"] = Quaternion(X, -lean * .85) @ Quaternion(Z, head_yaw)
    rotations["head"] = Quaternion(Y, -chest_roll * .68 - .014 * sin(stride - .34))
    pose_arms(rest, rotations, phase, WALK_ARMS)
    contacts = {side: floor_contact(WALK, (phase + index * .5) % 1., side, rest, shoe)
                for index, side in enumerate(SIDES)}
    return place_feet(rest, offset, rotations, contacts)


def idle_pose(rest, shoe, arm_room):
    _, rotations, _ = sample(WALK, .25, rest, shoe, arm_room)
    for joint in ("hips", "spine", "chest", "neck", "head"):
        rotations[joint] = Quaternion()
    for side in SIDES:
        rotations[f"clavicle.{side}"] = Quaternion()
    pose_arms(rest, rotations)
    return Vector((0., 0., -.008)), rotations


def neutral_foot(rest, side):
    point = rest[f"foot.{side}"].copy()
    return point, Quaternion()


def blend_body(a, b, amount):
    return a[0].lerp(b[0], amount), {name: q.slerp(b[1][name], amount) for name, q in a[1].items()}


def swing_between(a, b, amount, lift):
    t = min(1., max(0., amount))
    u = smooth_ramp(t)
    return a[0].lerp(b[0], u) + Z * (lift * sin(pi * t) ** 2), a[1].slerp(b[1], u)


def toe_push(pose, amount, shoe):
    point, _ = pose
    rotation = Quaternion(X, .47 * amount)
    pivot = Vector((0., -shoe.toe, -point.z))
    return point + pivot - rotation @ pivot, rotation


def world_foot(pose, distance):
    return pose[0] + FORWARD * distance, pose[1]


def start_distance(seconds):
    ramp = min(seconds, RUN_SPEED / START_ACCEL)
    return .5 * START_ACCEL * ramp * ramp + RUN_SPEED * (seconds - ramp)


def brake_distance(seconds, duration=MOTION["stop_brake_time"], power=MOTION["stop_brake_power"]):
    remaining = 1. - min(1., max(0., seconds / duration))
    return RUN_SPEED * duration * (1. - remaining ** (power + 1.)) / (power + 1.)


def start_pose(rows, phase, rest, shoe, arm_room):
    seconds = phase * START_TIME
    distance = start_distance(seconds)
    start = idle_pose(rest, shoe, arm_room)
    finish = run_pose(rows, 0., rest, shoe, arm_room)
    drive = run_pose(rows, (.48 + phase * .52) % 1., rest, shoe, arm_room)
    offset, rotations = blend_body(start, drive, smooth_ramp(phase / .64))
    offset, rotations = blend_body((offset, rotations), finish, smooth_ramp((phase - .78) / .22))
    push = smooth_ramp(phase / .25) * (1. - smooth_ramp((phase - .46) / .47))
    rotations["hips"] = rotations["hips"] @ Quaternion(X, radians(9.) * push)
    rotations["spine"] = rotations["spine"] @ Quaternion(X, radians(8.) * push)
    rotations["neck"] = rotations["neck"] @ Quaternion(X, radians(-13.) * push)
    offset.y -= .071 * push
    final_contacts = {side: world_foot(pose, start_distance(START_TIME))
                      for side, pose in run_contacts(0., rest, shoe).items()}
    left, right = (neutral_foot(rest, side) for side in SIDES)
    first_land = .235
    first_step = world_foot(right, start_distance(first_land) + .27)
    if seconds < first_land:
        right = swing_between(right, first_step, (seconds - .024) / (first_land - .024), .18)
    elif seconds < .365:
        right = first_step
    else:
        right = swing_between(first_step, final_contacts["R"], (seconds - .365) / (START_TIME - .365), .07)
    lift_off = .158
    if seconds < lift_off:
        left = toe_push(left, smooth_ramp((seconds - .070) / (lift_off - .070)), shoe)
    else:
        left = swing_between(toe_push(left, 1., shoe), final_contacts["L"],
                             (seconds - lift_off) / (START_TIME - lift_off), .19)
    supports = {"L"} if seconds < lift_off else set()
    if first_land <= seconds < .365:
        supports.add("R")
    contacts = {"L": world_foot(left, -distance), "R": world_foot(right, -distance)}
    # 末段按同一对触点和同一骨盆解接入循环首帧。
    if phase >= .90:
        return place_feet(rest, offset, rotations, contacts)
    return place_feet(rest, offset, rotations, contacts, supports)


def remaining_stance(entry, side):
    foot_phase = (entry + .5 * SIDES.index(side)) % 1.
    return max(0., RUN.stance - foot_phase) * RUN.distance / RUN_SPEED


def anchored_roll(pose, rotation, shoe, sole_y, heel=False):
    # 铺平着地脚或抬后跟时，以鞋底接触点为轴，避免平移鞋底。
    point, current = pose
    offset = Vector((0., -(shoe.heel if heel else shoe.toe), -sole_y))
    return point + current @ offset - rotation @ offset, rotation


def stop_footwork(entry, seconds, rest, shoe):
    initial = run_contacts(entry, rest, shoe)
    support = next((side for side in SIDES if remaining_stance(entry, side) > .0), None)
    stable = support is not None and remaining_stance(entry, support) > .12
    if support is None:
        lead = max(SIDES, key=lambda side: initial[side][0].dot(FORWARD))
    else:
        lead = support if stable else SIDES[1 - SIDES.index(support)]
    trailing = SIDES[1 - SIDES.index(lead)]
    finish = brake_distance(STOP_TIME)
    feet = {}
    supports = set()
    if stable:
        flat = anchored_roll(initial[lead], Quaternion(), shoe, rest[f"foot.{lead}"].z, heel=True)
        if seconds <= .11:
            rotation = initial[lead][1].slerp(flat[1], smooth_ramp(seconds / .072))
            feet[lead] = anchored_roll(initial[lead], rotation, shoe, rest[f"foot.{lead}"].z, heel=True)
            supports.add(lead)
        elif seconds <= .347:
            feet[lead] = flat
            supports.add(lead)
        else:
            goal = world_foot(neutral_foot(rest, lead), finish)
            feet[lead] = swing_between(flat, goal, (seconds - .347) / (STOP_TIME - .347), .051)
        gather = world_foot(neutral_foot(rest, trailing), finish)
        feet[trailing] = swing_between(initial[trailing], gather, seconds / .347, .043)
        if seconds >= .347:
            supports.add(trailing)
        return feet, supports

    # 脚已经靠近地面时优先落地。仍在身后的脚先迈一小步承重。
    lead_depth = initial[lead][0].dot(FORWARD)
    landing = .115 if lead_depth > .23 else .174
    if support is None:
        landing = .075
    lead_goal = world_foot(neutral_foot(rest, lead), finish)
    feet[lead] = swing_between(initial[lead], lead_goal, seconds / landing, .038)
    if seconds >= landing:
        supports.add(lead)
    hold = min(.087, remaining_stance(entry, trailing) * .66)
    trailing_goal = world_foot(neutral_foot(rest, trailing), finish)
    if seconds <= hold and hold > 0.:
        roll = Quaternion(X, .38 * smooth_ramp(seconds / hold))
        roll = initial[trailing][1].slerp(roll, smooth_ramp(seconds / hold))
        feet[trailing] = anchored_roll(initial[trailing], roll, shoe, rest[f"foot.{trailing}"].z)
        supports.add(trailing)
    else:
        launch = initial[trailing]
        if hold > 0.:
            launch = anchored_roll(launch, Quaternion(X, .38), shoe, rest[f"foot.{trailing}"].z)
        feet[trailing] = swing_between(launch, trailing_goal, (seconds - hold) / (.407 - hold), .077)
        if seconds >= .407:
            supports.add(trailing)
    return feet, supports


def stop_pose(run, brake, entry, phase, rest, shoe, arm_room):
    seconds = phase * STOP_TIME
    initial = run_pose(run, entry, rest, shoe, arm_room)
    if phase == 0.:
        return initial
    idle = idle_pose(rest, shoe, arm_room)
    offset, rotations = blend_body(initial, idle, smooth_ramp(phase / .89))
    # 胸肩前几帧随惯性继续向前，再跟骨盆缓慢收回。
    absorb = smooth_ramp(seconds / .10) * (1. - smooth_ramp((seconds - .13) / .22))
    shoulders = brake[round(105 + 101 * phase)]
    lateral = shoulders["LeftArm"] - shoulders["RightArm"]
    rotations["chest"] = rotations["chest"] @ Quaternion(Z, .18 * atan2(lateral.y, lateral.x) * absorb)
    offset.z -= .011 * absorb
    offset.y += .037 * absorb
    rotations["hips"] = rotations["hips"] @ Quaternion(X, -.061 * absorb)
    rotations["spine"] = rotations["spine"] @ Quaternion(X, .042 * absorb)
    rotations["neck"] = rotations["neck"] @ Quaternion(X, -.019 * absorb)
    feet, supports = stop_footwork(entry, seconds, rest, shoe)
    contacts = {side: world_foot(foot, -brake_distance(seconds)) for side, foot in feet.items()}
    return place_feet(rest, offset, rotations, contacts, supports)

def pivot_root(seconds):
    brake_time = MOTION["pivot_brake_time"]
    brake = brake_distance(seconds, brake_time, MOTION["pivot_brake_power"])
    launch_time = MOTION["pivot_launch_time"]
    launch = max(0., seconds - brake_time)
    ramp = min(launch_time, launch)
    return brake - RUN_SPEED * (.5 * ramp * ramp / launch_time + launch - ramp)


def pivot_heading(seconds):
    first = MOTION["pivot_face_begin"]
    return pi * smooth_ramp((seconds - first) / (MOTION["pivot_face_end"] - first))


def turn_foot(pose, yaw, point):
    rotation = Quaternion(Z, yaw)
    return point + rotation @ pose[0], rotation @ pose[1]


def pivot_pose(run, brake, index, turn_side, phase, rest, shoe, arm_room):
    entry = LAND_PHASES[index]
    exit_phase = MOTION["pivot_exit_phases"][index]
    seconds = phase * PIVOT_TIME
    initial = run_pose(run, entry, rest, shoe, arm_room)
    if phase == 0.:
        return initial
    finish = run_pose(run, exit_phase, rest, shoe, arm_room)
    if phase >= 1.:
        return finish

    brake_pose = stop_pose(run, brake, entry, min(1., seconds / STOP_TIME), rest, shoe, arm_room)
    drive = smooth_ramp((seconds - .285) / .265)
    offset, rotations = blend_body(brake_pose, finish, drive)
    look = smooth_ramp((seconds - .025) / .12) * (1. - smooth_ramp((seconds - .21) / .21))
    shoulders = smooth_ramp((seconds - .06) / .13) * (1. - smooth_ramp((seconds - .26) / .18))
    hips = smooth_ramp((seconds - .135) / .14) * (1. - smooth_ramp((seconds - .33) / .13))
    rotations["chest"] = rotations["chest"] @ Quaternion(Z, turn_side * radians(15.) * shoulders)
    rotations["spine"] = rotations["spine"] @ Quaternion(Z, turn_side * radians(6.) * shoulders)
    rotations["hips"] = rotations["hips"] @ Quaternion(Z, turn_side * radians(9.) * hips)
    rotations["head"] = rotations["head"] @ Quaternion(Z, turn_side * radians(21.) * look)
    offset.x += turn_side * .028 * hips
    offset.z -= .014 * hips

    # 启动收脚后，第一只脚在原坐标里固定前掌，换向时鞋跟绕前掌转动。
    turn_in = .176
    receive = .405
    release = .520
    pivot_feet, _ = stop_footwork(entry, turn_in, rest, shoe)
    lead = "L" if exit_phase < .5 else "R"
    trailing = SIDES[1 - SIDES.index(lead)]
    yaw = turn_side * pivot_heading(seconds)
    root = FORWARD * pivot_root(seconds)
    inverse_heading = Quaternion(Z, -yaw)
    if seconds <= turn_in:
        feet, supports = stop_footwork(entry, seconds, rest, shoe)
    else:
        planted = pivot_feet[lead]
        heel = planted[1].to_euler("XYZ").x < -.018
        spin = smooth_ramp((seconds - turn_in) / (.381 - turn_in))
        toe_angle = .17 * sin(pi * spin) + .24 * smooth_ramp((seconds - .34) / .065)
        planted_rotation = planted[1].slerp(Quaternion(Z, turn_side * pi * spin) @ Quaternion(X, toe_angle),
                                           smooth_ramp((seconds - turn_in) / .061))
        pivot_foot = anchored_roll(planted, planted_rotation, shoe, rest[f"foot.{lead}"].z, heel=heel)
        launch_rotation = Quaternion(Z, turn_side * pi) @ Quaternion(X, .24)
        launch_pivot = anchored_roll(planted, launch_rotation, shoe, rest[f"foot.{lead}"].z, heel=heel)
        receive_at = FORWARD * (pivot_root(receive) - .16)
        catch_foot = turn_foot(neutral_foot(rest, trailing), turn_side * pi, receive_at)
        end_origin = FORWARD * pivot_root(PIVOT_TIME)
        end_feet = {side: turn_foot(pose, turn_side * pi, end_origin)
                    for side, pose in run_contacts(exit_phase, rest, shoe).items()}
        feet = {}
        supports = set()
        if seconds <= receive:
            feet[lead] = pivot_foot
            supports.add(lead)
            feet[trailing] = swing_between(pivot_feet[trailing], catch_foot,
                                           (seconds - turn_in) / (receive - turn_in), .092)
        else:
            feet[lead] = swing_between(launch_pivot, end_feet[lead],
                                       (seconds - receive) / (PIVOT_TIME - receive), .145)
            if seconds < release:
                feet[trailing] = catch_foot
                supports.add(trailing)
            else:
                feet[trailing] = swing_between(catch_foot, end_feet[trailing],
                                               (seconds - release) / (PIVOT_TIME - release), .043)
    contacts = {side: (inverse_heading @ (foot[0] - root), inverse_heading @ foot[1])
                for side, foot in feet.items()}
    return place_feet(rest, offset, rotations, contacts, supports)

def make_hand_sampler(rig, action):
    """Return per-frame hand and finger poses in the rest-world axes used by the baker."""
    from mathutils import Quaternion, Vector
    from math import atan2, radians, sin, tau

    def point(name):
        return rig.matrix_world @ rig.data.bones[name].head_local

    hand_axes = {}
    finger_axes = {}
    digits = ("人指", "中指", "薬指", "小指")
    for side, prefix in (("L", "左"), ("R", "右")):
        sign = 1. if side == "L" else -1.
        origin = point(f"hand.{side}")
        tip = (point(prefix + "中指１") - origin).normalized()
        width = point(prefix + "人指１") - point(prefix + "小指１")
        normal = tip.cross(width).normalized()
        if normal.z > 0.:
            normal.negate()
        hand_axes[side] = (tip, normal, sign)
        for digit in digits:
            for index, number in enumerate("１２３"):
                name = prefix + digit + number
                bone = rig.data.bones[name]
                segment = rig.matrix_world.to_3x3() @ (bone.tail_local - bone.head_local)
                if index < 2:
                    segment = point(prefix + digit + "１２３"[index + 1]) - point(name)
                finger_axes[name] = (segment.normalized().cross(normal).normalized(), index, digits.index(digit))
        for index, number in enumerate("０１２"):
            name = prefix + "親指" + number
            if name in rig.data.bones:
                bone = rig.data.bones[name]
                segment = rig.matrix_world.to_3x3() @ (bone.tail_local - bone.head_local)
                across_palm = (point(prefix + "中指１") - point(name)).normalized()
                finger_axes[name] = (segment.normalized().cross((across_palm + normal * .65).normalized()).normalized(), index, -1)

    def key(phase, energy, rest, rotations):
        curl = .23 if action == "Walk" else .26 + .69 * energy
        poses = {}
        for side, (tip, palm, sign) in hand_axes.items():
            shoulder = (rotations["hips"] @ rotations["spine"] @ rotations["chest"]
                        @ rotations[f"clavicle.{side}"] @ rotations[f"upper_arm.{side}"])
            lower = f"forearm.{side}"
            forearm = shoulder @ rotations[lower]
            forearm_axis = forearm @ (rest[f"hand.{side}"] - rest[lower]).normalized()
            forward = (forearm_axis + Vector((sign * .028, .025 * sin(tau * phase) * sign, -.12))).normalized()
            align = (forearm @ tip).rotation_difference(forward)
            hand_world = align @ forearm
            palm_now = hand_world @ palm
            towards_body = Vector((-sign, -.20, -.27))
            palm_goal = (towards_body - forward * towards_body.dot(forward)).normalized()
            twist = atan2(forward.dot(palm_now.cross(palm_goal)), 1.16 + palm_now.dot(palm_goal))
            # 多数旋前/旋后由前臂承担，手腕只保留少量随动与掌心调整。
            forearm_turn = Quaternion(forearm_axis, .74 * twist)
            forearm = forearm_turn @ forearm
            rotations[lower] = shoulder.inverted() @ forearm
            rotations[f"hand.{side}"] = forearm.inverted() @ Quaternion(forward, twist) @ hand_world
        for name, (axis, joint, digit) in finger_axes.items():
            if digit < 0:
                angle = (11., 16., 12.)[joint] * curl
            else:
                angle = (39., 55., 25.)[joint] * curl * (.89 + .073 * digit)
            poses[name] = Quaternion(axis, radians(angle))
        return poses

    return key

def main(run_path, brake_path, output, motions_only=False):
    rig = next(obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE")
    if motions_only:
        bpy.context.scene.render.fps = FPS
        bpy.context.scene.render.fps_base = 1.0
    body = None if motions_only else next(obj for obj in bpy.context.scene.objects
                if obj.type == "MESH" and obj.data.shape_keys and len(obj.data.shape_keys.key_blocks) == 80)
    pieces = [obj for obj in bpy.context.scene.objects if obj.type == "MESH" and obj.name.startswith("ResearchCoat_")]
    hems = {bone.name.removeprefix("ResearchHem_"): bone.name for bone in rig.data.bones
            if bone.name.startswith("ResearchHem_")}
    # The existing skirt-to-coat map uses row and column indices on different naming schemes.
    hems = {f"裙_0_{index}": native for index, native in hems.items()}
    run, brake = capture(run_path), capture(brake_path)
    rig.animation_data.action = None
    for track in list(rig.animation_data.nla_tracks):
        if motions_only or track.name in ("Walk", "Run") or track.name.startswith(("RunStart", "RunStop", "RunPivot")):
            rig.animation_data.nla_tracks.remove(track)
    clips = [
        ("Walk", WALK.duration, lambda t, *args: walk_pose(t % 1., *args), lambda t: (t % 1., 1.)),
        ("Run", RUN.duration, lambda t, *args: run_pose(run, t % 1., *args), lambda t: (t % 1., 1.)),
        ("RunStart", START_TIME, lambda t, *args: start_pose(run, t, *args), lambda t: ((.48 + .52*t) % 1., smooth_ramp(t))),
    ]
    for index, phase in enumerate(LAND_PHASES):
        clips.append((f"RunStop{index}", STOP_TIME,
                      lambda t, *args, entry=phase: stop_pose(run, brake, entry, t, *args),
                      lambda t, entry=phase: ((entry + .40*t) % 1., 1. - smooth_ramp(t))))
        for sign, suffix in ((-1., "L"), (1., "R")):
            clips.append((f"RunPivot{index}{suffix}", PIVOT_TIME,
                          lambda t, *args, i=index, side=sign: pivot_pose(run, brake, i, side, t, *args),
                          lambda t, entry=phase, exit=MOTION["pivot_exit_phases"][index]:
                              ((entry + (exit - entry) * t) % 1., 1. - .65 * sin(pi * t) ** 2)))
    for name, length, sampler, secondary in clips:
        bake(rig, name, hem_bones=hems, sample_fps=FPS, timeline_fps=FPS,
             clip_length=length, pose_sampler=sampler, secondary_cycle=secondary,
             hand_sampler=make_hand_sampler(rig, name))
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [rig] if motions_only else [rig, body, *pieces]:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.context.scene.frame_set(0)
    if motions_only:
        # 仅导出骨架和动画。游戏仍读取原 GLB 的网格、贴图与表情形态键。
        bpy.ops.export_scene.gltf(filepath=str(output.resolve()), export_format="GLB", use_selection=True,
                                 export_animation_mode="NLA_TRACKS")
        print("FIREFLY_RUN_BAKE_OK")
        return
    with preserve_material_layers(body):
        bpy.ops.export_scene.gltf(filepath=str(output.resolve()), export_format="GLB", use_selection=True,
                                 export_animation_mode="NLA_TRACKS", export_morph=True, export_normals=True,
                                 export_morph_normal=True, export_skins=True, export_all_influences=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(output.resolve().with_suffix(".blend")))
    print("FIREFLY_RUN_BAKE_OK")


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    main(*(Path(arg) for arg in args if arg != "--motions-only"), motions_only="--motions-only" in args)

