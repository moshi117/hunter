"""Convert a VRoid / VRM (0.0 or 1.0) or GLB avatar into a normalized Godot 4 GLB.

Usage:
  blender --background --python tools/art/convert_vrm_to_godot.py -- <input.vrm> <output.glb> [--height 1.61]
"""

import math
import os
import sys
import bpy
from mathutils import Euler, Vector

BONE_ALIASES = {
    "hips": ["hips", "j_bip_c_hips", "mixamorig:hips", "root"],
    "spine": ["spine", "j_bip_c_spine"],
    "chest": ["chest", "j_bip_c_chest"],
    "upper_chest": ["upperchest", "upper_chest", "j_bip_c_upperchest"],
    "neck": ["neck", "j_bip_c_neck"],
    "head": ["head", "j_bip_c_head"],
    "l_upper_arm": ["leftupperarm", "left_upper_arm", "j_bip_l_upperarm", "upperarm.l"],
    "l_lower_arm": ["leftlowerarm", "left_lower_arm", "j_bip_l_lowerarm", "lowerarm.l"],
    "r_upper_arm": ["rightupperarm", "right_upper_arm", "j_bip_r_upperarm", "upperarm.r"],
    "r_lower_arm": ["rightlowerarm", "right_lower_arm", "j_bip_r_lowerarm", "lowerarm.r"],
    "l_upper_leg": ["leftupperleg", "left_upper_leg", "j_bip_l_upperleg", "thigh.l"],
    "l_lower_leg": ["leftlowerleg", "left_lower_leg", "j_bip_l_lowerleg", "shin.l"],
    "r_upper_leg": ["rightupperleg", "right_upper_leg", "j_bip_r_upperleg", "thigh.r"],
    "r_lower_leg": ["rightlowerleg", "right_lower_leg", "j_bip_r_lowerleg", "shin.r"],
}


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def import_avatar(path: str) -> None:
    ext = os.path.splitext(path)[1].lower()
    if ext == ".vrm" and hasattr(bpy.ops.import_scene, "vrm"):
        try:
            res = bpy.ops.import_scene.vrm(filepath=path)
            if "FINISHED" in res:
                return
        except Exception as exc:
            print(f"[warn] import_scene.vrm failed ({exc}), falling back to gltf importer")
    res = bpy.ops.import_scene.gltf(filepath=path)
    if "FINISHED" not in res:
        raise RuntimeError(f"Failed to import avatar: {path}")


def mesh_world_bounds():
    deps = bpy.context.evaluated_depsgraph_get()
    min_v = Vector((math.inf, math.inf, math.inf))
    max_v = Vector((-math.inf, -math.inf, -math.inf))
    found = False
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        eval_obj = obj.evaluated_get(deps)
        for corner in eval_obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)
            found = True
    return (min_v, max_v) if found else (Vector((0, 0, 0)), Vector((0, 0, 1.6)))


def normalize_scale_and_ground(target_height: float) -> None:
    min_v, max_v = mesh_world_bounds()
    current_h = max(max_v.z - min_v.z, 0.01)
    factor = target_height / current_h
    roots = [o for o in bpy.data.objects if o.parent is None]
    for r in roots:
        r.scale = (r.scale.x * factor, r.scale.y * factor, r.scale.z * factor)
        r.location = (r.location.x * factor, r.location.y * factor, r.location.z * factor)
    bpy.context.view_layer.update()

    min_v, max_v = mesh_world_bounds()
    cx = (min_v.x + max_v.x) * 0.5
    cy = (min_v.y + max_v.y) * 0.5
    for r in roots:
        r.location.x -= cx
        r.location.y -= cy
        r.location.z -= min_v.z
    bpy.context.view_layer.update()


def resolve_bone_map(armature) -> dict:
    by_lower = {b.name.lower(): b.name for b in armature.pose.bones}
    resolved = {}
    for canonical, aliases in BONE_ALIASES.items():
        for alias in aliases:
            if alias in by_lower:
                resolved[canonical] = by_lower[alias]
                break
        if canonical not in resolved:
            for lname, orig in by_lower.items():
                if any(lname.endswith(alias) for alias in aliases):
                    resolved[canonical] = orig
                    break
    return resolved


def set_bone_rot(armature, bone_name: str, rx_deg: float, ry_deg: float, rz_deg: float, frame: int) -> None:
    pb = armature.pose.bones.get(bone_name)
    if pb is None:
        return
    euler = Euler((math.radians(rx_deg), math.radians(ry_deg), math.radians(rz_deg)), "XYZ")
    if pb.rotation_mode == "QUATERNION":
        pb.rotation_quaternion = euler.to_quaternion()
        pb.keyframe_insert(data_path="rotation_quaternion", frame=frame)
    else:
        pb.rotation_euler = euler
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)


def reset_pose(armature) -> None:
    for pb in armature.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        if pb.rotation_mode == "QUATERNION":
            pb.rotation_quaternion = (1.0, 0.0, 0.0, 0.0)
        else:
            pb.rotation_euler = (0.0, 0.0, 0.0)


def bake_clip(armature, bone_map: dict, clip_name: str, frame_count: int, key_fn) -> None:
    if bpy.data.actions.get(clip_name):
        return
    action = bpy.data.actions.new(name=clip_name)
    armature.animation_data_create()
    armature.animation_data.action = action
    for step in range(frame_count + 1):
        t = step / float(frame_count)
        frame = step * 3 + 1
        reset_pose(armature)
        key_fn(armature, bone_map, t, frame)
    track = armature.animation_data.nla_tracks.new()
    track.name = clip_name
    strip = track.strips.new(clip_name, 1, action)
    strip.name = clip_name
    armature.animation_data.action = None


def anim_idle(arm, bm, t, f):
    breathe = math.sin(t * math.tau)
    if "spine" in bm:
        set_bone_rot(arm, bm["spine"], breathe * 1.4, 0.0, 0.0, f)
    if "chest" in bm:
        set_bone_rot(arm, bm["chest"], breathe * 1.2, 0.0, 0.0, f)
    if "head" in bm:
        set_bone_rot(arm, bm["head"], -breathe * 1.0, math.sin(t * math.tau * 0.5) * 2.0, 0.0, f)
    if "l_upper_arm" in bm:
        set_bone_rot(arm, bm["l_upper_arm"], 4.0 + breathe * 1.0, 0.0, -34.0, f)
    if "r_upper_arm" in bm:
        set_bone_rot(arm, bm["r_upper_arm"], 4.0 + breathe * 1.0, 0.0, 34.0, f)
    if "l_lower_arm" in bm:
        set_bone_rot(arm, bm["l_lower_arm"], 0.0, 0.0, -8.0, f)
    if "r_lower_arm" in bm:
        set_bone_rot(arm, bm["r_lower_arm"], 0.0, 0.0, 8.0, f)


def anim_walk(arm, bm, t, f):
    swing = math.sin(t * math.tau)
    bob = abs(math.cos(t * math.tau))
    if "hips" in bm:
        pb = arm.pose.bones[bm["hips"]]
        pb.location = (0.0, 0.0, (bob - 0.5) * 0.03)
        pb.keyframe_insert(data_path="location", frame=f)
        set_bone_rot(arm, bm["hips"], 0.0, swing * 4.0, 0.0, f)
    if "spine" in bm:
        set_bone_rot(arm, bm["spine"], 3.0, -swing * 4.0, 0.0, f)
    if "l_upper_leg" in bm:
        set_bone_rot(arm, bm["l_upper_leg"], -swing * 26.0, 0.0, 0.0, f)
    if "r_upper_leg" in bm:
        set_bone_rot(arm, bm["r_upper_leg"], swing * 26.0, 0.0, 0.0, f)
    if "l_lower_leg" in bm:
        set_bone_rot(arm, bm["l_lower_leg"], max(0.0, swing) * 32.0, 0.0, 0.0, f)
    if "r_lower_leg" in bm:
        set_bone_rot(arm, bm["r_lower_leg"], max(0.0, -swing) * 32.0, 0.0, 0.0, f)
    if "l_upper_arm" in bm:
        set_bone_rot(arm, bm["l_upper_arm"], swing * 20.0, 0.0, -32.0, f)
    if "r_upper_arm" in bm:
        set_bone_rot(arm, bm["r_upper_arm"], -swing * 20.0, 0.0, 32.0, f)


def anim_talk(arm, bm, t, f):
    wave = math.sin(t * math.tau)
    nod = math.sin(t * math.tau * 2.0)
    if "head" in bm:
        set_bone_rot(arm, bm["head"], nod * 4.5, wave * 5.0, 0.0, f)
    if "chest" in bm:
        set_bone_rot(arm, bm["chest"], wave * 2.5, wave * 3.0, 0.0, f)
    if "l_upper_arm" in bm:
        set_bone_rot(arm, bm["l_upper_arm"], -12.0 + wave * 6.0, 0.0, -30.0, f)
    if "l_lower_arm" in bm:
        set_bone_rot(arm, bm["l_lower_arm"], -24.0 + nod * 8.0, 0.0, -12.0, f)
    if "r_upper_arm" in bm:
        set_bone_rot(arm, bm["r_upper_arm"], 4.0, 0.0, 34.0, f)


def anim_punch1(arm, bm, t, f):
    thrust = math.sin(t * math.pi)
    if "spine" in bm:
        set_bone_rot(arm, bm["spine"], 8.0 * thrust, -18.0 * thrust, 0.0, f)
    if "r_upper_arm" in bm:
        set_bone_rot(arm, bm["r_upper_arm"], -78.0 * thrust, 0.0, 26.0 * (1.0 - thrust), f)
    if "l_upper_arm" in bm:
        set_bone_rot(arm, bm["l_upper_arm"], 14.0, 0.0, -34.0, f)


def anim_stagger(arm, bm, t, f):
    recoil = math.sin(t * math.pi)
    if "spine" in bm:
        set_bone_rot(arm, bm["spine"], -16.0 * recoil, 0.0, 0.0, f)
    if "head" in bm:
        set_bone_rot(arm, bm["head"], -12.0 * recoil, 0.0, 0.0, f)
    if "l_upper_arm" in bm:
        set_bone_rot(arm, bm["l_upper_arm"], -24.0 * recoil, 0.0, -38.0, f)
    if "r_upper_arm" in bm:
        set_bone_rot(arm, bm["r_upper_arm"], -24.0 * recoil, 0.0, 38.0, f)


def convert(input_path: str, output_path: str, target_height: float) -> None:
    clear_scene()
    import_avatar(input_path)
    normalize_scale_and_ground(target_height)

    armatures = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if armatures:
        arm = armatures[0]
        bone_map = resolve_bone_map(arm)
        if bone_map:
            bake_clip(arm, bone_map, "Idle", 16, anim_idle)
            bake_clip(arm, bone_map, "Walk", 16, anim_walk)
            bake_clip(arm, bone_map, "Talk", 16, anim_talk)
            bake_clip(arm, bone_map, "Punch1", 10, anim_punch1)
            bake_clip(arm, bone_map, "Stagger", 10, anim_stagger)
        reset_pose(arm)

    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=output_path,
        export_format="GLB",
        export_animations=True,
        export_nla_strips=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_apply=False,
    )
    print(f"CONVERT_VRM_OK: {input_path} -> {output_path} (height={target_height:.2f}m)")


def main() -> None:
    argv = sys.argv
    if "--" not in argv:
        raise SystemExit("Expected `-- <input.vrm> <output.glb> [--height 1.61]`")
    args = argv[argv.index("--") + 1 :]
    if len(args) < 2:
        raise SystemExit("Expected input and output paths")
    input_path, output_path = args[0], args[1]
    target_height = 1.61
    if "--height" in args:
        idx = args.index("--height")
        if idx + 1 < len(args):
            target_height = float(args[idx + 1])
    convert(input_path, output_path, target_height)


if __name__ == "__main__":
    main()
