"""Bake the exploration gait library from the existing Kuse rig (Blender 4.5)."""

from bisect import bisect_right
from dataclasses import dataclass
from math import atan2, cos, pi, sin, sqrt, tau
from pathlib import Path
import struct
import sys

from mathutils import Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from refine_turnaround_cast import ease, read_glb

RIG_PATH = "Kuse Ritsu Rig/Skeleton3D"
FRAME_COUNT = 36
FORWARD = Vector((0, 0, 1))
AXIS_X = Vector((1, 0, 0))
AXIS_Y = Vector((0, 1, 0))
AXIS_Z = Vector((0, 0, 1))
SIDE = {"L": -1, "R": 1}
# 以鞋底接地点为准。绑定姿态脚踝位于鞋后端，和脚掌中心相差约 10 cm。
SOLE_Y = -0.092
HEEL = 0.003
TOE = 0.184


@dataclass(frozen=True)
class Gait:
    duration: float
    distance: float
    stance: float
    stride_bias: float
    lift: float
    hip_height: float
    hip_rise: float
    heel_pitch: float
    toe_pitch: float
    lean: float
    arm_swing: float
    elbow_base: float


# 双步位移与 kuse_character.gd 的播放速度和脚步声同步。
GAITS = {
    "Walk": Gait(
        duration=0.56, distance=2.10, stance=0.52, stride_bias=0.48, lift=0.105,
        hip_height=0.827, hip_rise=0.054, heel_pitch=-0.22, toe_pitch=0.88,
        lean=0.045, arm_swing=0.33, elbow_base=0.11,
    ),
    "Run": Gait(
        duration=0.50, distance=3.16, stance=0.34, stride_bias=0.43, lift=0.31,
        hip_height=0.895, hip_rise=0.050, heel_pitch=-0.075, toe_pitch=0.84,
        lean=0.21, arm_swing=0.56, elbow_base=0.79,
    ),
}


def accessor(doc, blob, index):
    entry = doc["accessors"][index]
    view = doc["bufferViews"][entry["bufferView"]]
    start = view.get("byteOffset", 0) + entry.get("byteOffset", 0)
    width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[entry["type"]]
    return list(struct.iter_unpack(f"<{width}f", blob[start:start + entry["count"] * width * 4]))


def source_rotations(doc, blob, animation):
    result = {}
    for channel in animation["channels"]:
        target = channel["target"]
        if target["path"] != "rotation":
            continue
        sampler = animation["samplers"][channel["sampler"]]
        times = [t[0] for t in accessor(doc, blob, sampler["input"])]
        values = [Quaternion((w, x, y, z)) for x, y, z, w in accessor(doc, blob, sampler["output"])]
        result[doc["nodes"][target["node"]]["name"]] = (times, values)
    return result


def sample_rotation(curve, phase):
    times, values = curve
    t = times[0] + phase * (times[-1] - times[0])
    end = min(max(1, bisect_right(times, t)), len(times) - 1)
    start = end - 1
    return values[start].slerp(values[end], (t - times[start]) / (times[end] - times[start]))


def swing_travel(start, end, progress, velocity):
    # 摆动两端保留支撑段的向后速度，离地和落地时便不会突然反向。
    smooth = progress * progress * (3.0 - 2.0 * progress)
    tangent = progress * (1.0 - progress) * (1.0 - 2.0 * progress)
    return start + (end - start) * smooth + velocity * tangent


def foot_pose(gait, phase, side, sole_y=SOLE_Y, heel=HEEL, toe=TOE, stance_width=.106):
    if phase <= gait.stance:
        heel_roll = 1 - ease(0.0, gait.stance * 0.24, phase)
        toe_roll = ease(gait.stance * 0.57, gait.stance, phase)
        pitch = gait.heel_pitch * heel_roll + gait.toe_pitch * toe_roll
        z = gait.stride_bias - gait.distance * phase
        lift = 0.0
        width = stance_width
    else:
        progress = (phase - gait.stance) / (1.0 - gait.stance)
        z = swing_travel(gait.stride_bias - gait.distance * gait.stance, gait.stride_bias,
                         progress, -gait.distance * (1.0 - gait.stance))
        lift = gait.lift * sin(pi * progress) ** 1.35
        width = stance_width + 0.016 * sin(pi * progress)
        pitch = gait.toe_pitch * (1 - ease(0.10, 0.66, progress))
        pitch += gait.heel_pitch * ease(0.58, 0.86, progress)

    foot_rotation = Quaternion(AXIS_X, pitch)
    # 支撑期鞋跟和前掌依次滚过地面，中段脚掌平放。
    pivot = Vector((0, sole_y, heel if pitch < 0 else toe))
    ankle = Vector((SIDE[side] * width, lift, z + pivot.z)) - foot_rotation @ pivot
    return ankle, foot_rotation


def solve_leg(rest, hips, body, ankle, foot_rotation, side):
    thigh_bone, shin_bone, foot_bone = (f"{stem}.{side}" for stem in ("thigh", "shin", "foot"))
    origin = hips + body @ rest[thigh_bone]
    thigh, shin = rest[shin_bone], rest[foot_bone]
    direction = (ankle - origin).normalized()
    reach = min((ankle - origin).length, thigh.length + shin.length - 0.0001)
    along = (thigh.length_squared - shin.length_squared + reach * reach) / (2.0 * reach)
    bend = (FORWARD - direction * FORWARD.dot(direction)).normalized()
    knee = origin + direction * along + bend * sqrt(max(0.0, thigh.length_squared - along * along))
    upper = (body @ thigh).rotation_difference(knee - origin) @ body
    lower = (upper @ shin).rotation_difference(ankle - knee) @ upper
    return {
        thigh_bone: body.inverted() @ upper,
        shin_bone: upper.inverted() @ lower,
        foot_bone: lower.inverted() @ foot_rotation,
        f"toe.{side}": Quaternion(),
    }


def pose_sample(gait, phase, rest, source):
    counter = cos(tau * phase)
    sway = sin(tau * phase)
    height_phase = 1 - cos(2 * tau * phase)
    hips = Vector((0.018 * sway, gait.hip_height + gait.hip_rise * height_phase * 0.5, 0))
    body = Quaternion(AXIS_Y, -0.080 * counter) @ Quaternion(AXIS_Z, -0.048 * sway)

    contacts = {side: foot_pose(gait, (phase + (0.5 if side == "L" else 0.0)) % 1.0, side)
                for side in SIDE}
    # 躯干在步幅末端随支撑腿降低，保留轻微屈膝和腿骨原长。
    for side, (ankle, _) in contacts.items():
        offset = body @ rest[f"thigh.{side}"]
        gap = ankle - hips - offset
        max_leg = rest[f"shin.{side}"].length + rest[f"foot.{side}"].length - 0.009
        ceiling = ankle.y + sqrt(max_leg * max_leg - gap.x * gap.x - gap.z * gap.z) - offset.y
        hips.y = min(hips.y, ceiling)

    def authored(name):
        return sample_rotation(source[name], phase)

    # 胸口反向带动肩，前臂稍晚跟上，手腕和衣摆保留原片的次级运动。
    rotations = {
        "hips": body,
        "spine": Quaternion(AXIS_X, gait.lean * 0.58) @ Quaternion(AXIS_Y, 0.053 * counter),
        "chest": Quaternion(AXIS_X, gait.lean * 0.42) @ Quaternion(AXIS_Y, 0.096 * counter),
        "neck": Quaternion(AXIS_X, -gait.lean * 0.63),
        "head": Quaternion(AXIS_Y, 0.045 * counter),
    }
    for side, sign in SIDE.items():
        cycle = sign * cos(tau * (phase - 0.05))
        elbow_follow = sign * cos(tau * (phase - 0.14))
        rotations[f"clavicle.{side}"] = Quaternion(AXIS_X, 0.036 * cycle)
        rotations[f"upper_arm.{side}"] = (Quaternion(AXIS_X, gait.arm_swing * cycle - gait.lean * 0.42)
                                            @ Quaternion(AXIS_Z, 0.046 * sign))
        rotations[f"forearm.{side}"] = Quaternion(AXIS_X, -gait.elbow_base + 0.15 * elbow_follow)
        rotations[f"hand.{side}"] = authored(f"hand.{side}")
        legs = solve_leg(rest, hips, body, *contacts[side], side)
        rotations.update(legs)
        # 长外套随大腿移动，避免前迈时膝盖穿出衣片。
        thigh = legs[f"thigh.{side}"] @ rest[f"shin.{side}"]
        drape = atan2(-thigh.z, -thigh.y) * 0.80
        rotations[f"coat.{side}"] = Quaternion(AXIS_X, drape) @ Quaternion().slerp(authored(f"coat.{side}"), 0.22)
    return hips, rotations


def sample_gait(gait, rest, source):
    tracks = {("hips", "position_3d"): []}
    previous = {}
    first_pose = pose_sample(gait, 0.0, rest, source)
    for frame in range(FRAME_COUNT + 1):
        phase = frame / FRAME_COUNT
        hips, rotations = first_pose if frame in (0, FRAME_COUNT) else pose_sample(gait, phase, rest, source)
        time = phase * gait.duration
        tracks[("hips", "position_3d")].extend((time, 1.0, *hips))
        for bone, rotation in rotations.items():
            rotation = rotation.normalized()
            if bone in previous and rotation.dot(previous[bone]) < 0:
                rotation.negate()
            previous[bone] = rotation
            values = tracks.setdefault((bone, "rotation_3d"), [])
            values.extend((time, 1.0, rotation.x, rotation.y, rotation.z, rotation.w))
    return tracks


def animation_resource(name, gait, tracks):
    yield f'[sub_resource type="Animation" id="Animation_{name}"]'
    yield f'resource_name = "{name}"'
    yield f"length = {gait.duration}"
    yield "loop_mode = 1"
    for index, ((bone, kind), values) in enumerate(tracks.items()):
        prefix = f"tracks/{index}"
        yield f'{prefix}/type = "{kind}"'
        yield f'{prefix}/path = NodePath("{RIG_PATH}:{bone}")'
        yield f"{prefix}/interp = 1"
        yield f"{prefix}/loop_wrap = true"
        values = ", ".join(f"{value:.7g}" for value in values)
        yield f"{prefix}/keys = PackedFloat32Array({values})"
    yield ""


def main():
    project = Path(__file__).resolve().parents[2]
    doc, blob = read_glb(project / "art/characters/kuse_ritsu_visual.glb")
    rest = {node["name"]: Vector(node["translation"]) for node in doc["nodes"] if "translation" in node}
    result = ['[gd_resource type="AnimationLibrary" format=3]', ""]
    for name, gait in GAITS.items():
        animation = next(clip for clip in doc["animations"] if clip["name"] == name)
        source = source_rotations(doc, blob, animation)
        result.extend(animation_resource(name, gait, sample_gait(gait, rest, source)))
    result.extend(("[resource]", '_data = {&"Run": SubResource("Animation_Run"), &"Walk": SubResource("Animation_Walk")}', ""))
    destination = project / "art/render/kuse_exploration.tres"
    destination.write_text("\n".join(result), encoding="utf-8", newline="\n")
    print(f"EXPLORATION_GAIT {destination.name}: Walk & Run, {FRAME_COUNT} samples per loop")


if __name__ == "__main__":
    main()
