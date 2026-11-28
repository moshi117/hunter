"""Bake Aihara's cafe-only Stand and Reply for the built-in rig.

Run from the project with Blender 4.5:
    blender -b --python-exit-code 1 --python tools/art/animate_aihara_cafe.py
"""

from math import radians, sin, tau
from pathlib import Path
import sys

from mathutils import Euler, Quaternion, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from refine_turnaround_cast import ease, read_glb

RIG_PATH = "Armature/Skeleton3D"
CLIPS = {"Stand": 5.4, "Reply": 4.4}
SAMPLES_PER_SECOND = 12
SIDE = {"L": -1, "R": 1}
RELAXED_ELBOW = {"L": (0.079, -0.226, 0.016), "R": (0.074, -0.228, 0.019)}
RELAXED_WRIST = {"L": (0.040, -0.228, -0.039), "R": (0.043, -0.228, -0.030)}
GESTURE_ELBOW = (0.072, -0.224, -0.043)
GESTURE_WRIST = (0.003, -0.072, -0.225)
FINGERS = ("Index", "Middle", "Ring", "Little")


def rotation(x=0.0, y=0.0, z=0.0):
    return Euler(tuple(radians(a) for a in (x, y, z)), "XYZ").to_quaternion()


def accent(time, start, peak, finish):
    return ease(start, peak, time) * (1 - ease(peak, finish, time))


def arm_pose(rest, side, gesture):
    sign = SIDE[side]
    arm = f"J_Bip_{side}_"
    elbow = Vector(RELAXED_ELBOW[side]).lerp(Vector(GESTURE_ELBOW), gesture)
    wrist = Vector(RELAXED_WRIST[side]).lerp(Vector(GESTURE_WRIST), gesture)
    elbow.x *= sign
    wrist.x *= sign
    upper_vec, wrist_vec = rest[arm + "LowerArm"], rest[arm + "Hand"]

    # 用骨架的实际骨长定方向，袖口随着同一只手臂收势。
    upper = upper_vec.rotation_difference(elbow)
    lower = (upper @ wrist_vec).rotation_difference(wrist) @ upper
    # 静止时掌心朝大腿。回应时轻转手腕，手势保持在胸口以下。
    hand = Quaternion(wrist_vec.normalized(), radians(sign * (3.0 - 25.0 * gesture)))
    result = {arm + "UpperArm": upper, arm + "LowerArm": upper.inverted() @ lower, arm + "Hand": hand}
    for finger, curl in zip(FINGERS, (10.0, 13.0, 16.0, 18.0)):
        result[arm + finger + "1"] = rotation(z=-sign * curl * (1 - 0.42 * gesture))
        result[arm + finger + "2"] = rotation(z=-sign * curl * 0.66 * (1 - 0.28 * gesture))
    return result


def pose(rest, name, time):
    breath = sin(tau * time / CLIPS[name])
    if name == "Reply":
        nod = accent(time, 0.23, 0.56, 1.05) + 0.46 * accent(time, 3.04, 3.32, 3.81)
        gesture = accent(time, 1.15, 1.89, 2.87)
    else:
        nod = 0.38 * accent(time, 2.90, 3.27, 3.75)
        gesture = 0.0
    # glTF 骨架内部朝 -Z，点头用负 X。头先回应，再抬手，最后回到同一自然站姿。
    result = {
        "J_Bip_C_Spine": rotation(x=0.45 * breath - 0.55 * gesture, z=0.25 * breath),
        "J_Bip_C_Chest": rotation(x=0.68 * breath - 0.7 * gesture, y=0.95 * gesture),
        "J_Bip_C_Neck": rotation(x=-1.0 * nod - 0.21 * breath),
        "J_Bip_C_Head": rotation(x=-5.8 * nod + 0.37 * breath, y=-0.72 * gesture, z=0.70 * breath),
    }
    result.update(arm_pose(rest, "L", 0.0))
    result.update(arm_pose(rest, "R", gesture))
    return result


def sample_clip(rest, name):
    length = CLIPS[name]
    steps = round(length * SAMPLES_PER_SECOND)
    tracks = {bone: [] for bone in pose(rest, name, 0.0)}
    first = pose(rest, name, 0.0)
    for step in range(steps + 1):
        time = step * length / steps
        current = first if step in (0, steps) else pose(rest, name, time)
        for bone, orientation in current.items():
            value = orientation.normalized()
            tracks[bone].append((time, value.x, value.y, value.z, value.w))
    return tracks


def animation_resource(name, tracks):
    yield f'[sub_resource type="Animation" id="Animation_{name}"]'
    yield f'resource_name = "{name}"'
    yield f"length = {CLIPS[name]}"
    yield "loop_mode = 1"
    for i, (bone, samples) in enumerate(tracks.items()):
        prefix = f"tracks/{i}"
        yield f'{prefix}/type = "rotation_3d"'
        yield f'{prefix}/path = NodePath("{RIG_PATH}:{bone}")'
        yield f"{prefix}/interp = 1"
        yield f"{prefix}/loop_wrap = true"
        values = ", ".join(f"{v:.7g}" for t, x, y, z, w in samples for v in (t, 1.0, x, y, z, w))
        yield f"{prefix}/keys = PackedFloat32Array({values})"
    yield ""


def load_rig(project):
    document, binary = read_glb(project / "art/characters/cast/aihara.glb")
    rest = {node["name"]: Vector(node["translation"]) for node in document["nodes"] if "translation" in node}
    return document, binary, rest


def main():
    project = Path(__file__).resolve().parents[2]
    _, _, rest = load_rig(project)
    result = ['[gd_resource type="AnimationLibrary" format=3]', ""]
    for name in CLIPS:
        result.extend(animation_resource(name, sample_clip(rest, name)))
    result.extend(("[resource]", '_data = {&"Reply": SubResource("Animation_Reply"), &"Stand": SubResource("Animation_Stand")}', ""))
    destination = project / "art/render/aihara_cafe.tres"
    destination.write_text("\n".join(result), encoding="utf-8", newline="\n")
    print(f"CAFE_AIHARA {destination.name}: Stand and Reply baked on original rig")


if __name__ == "__main__":
    main()
