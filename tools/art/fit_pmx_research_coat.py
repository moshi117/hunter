"""Fit the project's skinned coat garment over an intact exported PMX character.

Blender 4.5: open the PMX master .blend, then pass the garment donor GLB and output GLB.
"""
import argparse
import json
import struct
import sys
from math import radians
from pathlib import Path

import bpy
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bake_humanoid_gait import FIREFLY_BAKE_FPS, FIREFLY_GAITS, FPS, bake
from bake_research_coat_atlas import bake_coat_contact_atlas
from export_local_pmx_preview import mesh_signature, preserve_material_layers
from fit_research_coat_clearance import apply_coat_clearance, tailor_patch_pockets
from sew_research_coat_back import sew_research_coat_back

PREFIX = "ResearchCoat_"
HEM_BONE_PREFIX = "ResearchHem_"
HEM_FOLD_HEIGHT = .87
COAT_PARTS = (
    "Day_Breast pocket", "Day_Folded lapels", "Day_Hem and collar piping",
    "Day_Lab coat", "Day_Lapel creases", "Day_Patch pockets", "Day_Pocket edge stitching",
    "Day_Sleeve",
)
BODY_FIT = (
    (.694, .594), (.823, .793), (.943, .969),
    (1.13, 1.068), (1.37, 1.215), (1.456, 1.295), (1.545, 1.355),
)


def ease(value):
    value = max(0.0, min(1.0, value))
    return value * value * (3.0 - 2.0 * value)


def remap_height(height):
    for (start, lower), (end, upper) in zip(BODY_FIT, BODY_FIT[1:]):
        if height <= end:
            return lower + (height - start) * (upper - lower) / (end - start)
    return BODY_FIT[-1][1] + height - BODY_FIT[-1][0]


def fit_torso(point):
    x, y, z = point
    # 收肩，给裙摆留活动空间。翻领向两侧展开，露出原来的领结和制服。
    lower = 1.0 - ease((z - .80) / .25)
    skirt_overlap = ease((1.17 - z) / .26) * ease((z - .72) / .22)
    shoulders = ease((z - 1.36) / .14) * ease((abs(x) - .066) / .085)
    rear = ease((y - .035) / .108)
    width = .73 + .25 * (1.0 - ease((z - .95) / .48)) + .055 * lower + .085 * skirt_overlap + .12 * shoulders
    width -= rear * (.047 * lower + .033 * skirt_overlap)
    front_edge = ease((-y - .05) / .083) * (1.0 - ease((abs(x) - .05) / .11))
    # 保留锁骨附近的翻领宽度，腰腹前片内收，贴近敞穿白衣的窄开口。
    waist = ease((z - .84) / .23) * (1.0 - ease((z - 1.34) / .16))
    hem_opening = .022 * (1.0 - ease((z - .70) / .22))
    inner_edge = (.035 - .019 * waist + hem_opening) * front_edge
    side_clearance = .024 * ease((abs(x) - .075) / .08) * skirt_overlap * (1.0 - .46 * rear)
    lateral_offset = inner_edge + side_clearance
    x = x * width + (lateral_offset if x >= 0 else -lateral_offset)
    front_clearance = .011 * waist * ease((-y - .04) / .085)
    depth = y * (1.06 + .43 * lower + .13 * skirt_overlap + .10 * shoulders) + .012 * (1.0 - lower) - front_clearance
    # 收去旧衣胚后腰到下摆的兜量，保留前侧给制服和迈腿的空间。
    depth -= .066 * rear * ease((1.195 - z) / .25)
    return Vector((x, depth, remap_height(z)))


def joint(rig, name):
    return rig.matrix_world @ rig.data.bones[name].head_local


def add_hem_bones(rig):
    roots = [bone.name for bone in rig.data.bones if bone.name.startswith("裙_0_")]
    names = {name: HEM_BONE_PREFIX + name.rsplit("_", 1)[1] for name in roots}
    bpy.context.view_layer.objects.active = rig
    body_matrix = rig.matrix_world.copy()
    to_local = body_matrix.inverted()
    bpy.ops.object.mode_set(mode="EDIT")
    try:
        for root_name, name in names.items():
            root = rig.data.edit_bones[root_name]
            center = body_matrix @ root.head
            center.z = HEM_FOLD_HEIGHT
            rest = root.matrix.copy()
            rest.translation = to_local @ center
            hem = rig.data.edit_bones.new(name)
            hem.length = .08
            hem.matrix = rest
            hem.parent = root
            hem.use_connect = False
    finally:
        bpy.ops.object.mode_set(mode="OBJECT")
    return names


def key_default_hem_pose(rig, bones):
    # 每个动作都显式写入中性折叠值，避免切出奔跑后继续沿用上一帧的偏角。
    animation = rig.animation_data
    for track in animation.nla_tracks:
        strip = track.strips[0]
        animation.action = strip.action
        animation.action_slot = strip.action_slot
        for name in bones:
            bone = rig.pose.bones[name]
            bone.rotation_mode = "QUATERNION"
            bone.rotation_quaternion = Quaternion()
            for frame in (strip.action_frame_start, strip.action_frame_end):
                bone.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=name)
    animation.action = None


def clear_relaxed_hands(rig):
    """Give open coat panels room around the relaxed hands and wrists."""
    animation = rig.animation_data
    arms = [rig.pose.bones[name] for name in ("upper_arm.L", "upper_arm.R")]
    spread = []
    for side, arm in zip((1, -1), arms):
        rest = (rig.matrix_world @ arm.bone.matrix_local).to_quaternion()
        outward = Quaternion((0, 1, 0), radians(-7.0 * side))
        spread.append(rest.inverted() @ outward @ rest)
    for name in ("Idle", "Talk", "Turn"):
        strip = animation.nla_tracks[name].strips[0]
        animation.action = strip.action
        animation.action_slot = strip.action_slot
        frames = range(round(strip.action_frame_start), round(strip.action_frame_end) + 1)
        samples = []
        for frame in frames:
            bpy.context.scene.frame_set(frame)
            samples.append(tuple(arm.matrix_basis.to_quaternion() for arm in arms))
        for frame, pose in zip(frames, samples):
            for arm, offset, rotation in zip(arms, spread, pose):
                arm.rotation_mode = "QUATERNION"
                arm.rotation_quaternion = offset @ rotation
                arm.keyframe_insert(data_path="rotation_quaternion", frame=frame, group=arm.name)
    animation.action = None


def distribute_coat_weights(piece, fitted, skirt_center, skirt_axes, hem_bones):
    donor_groups = [group for group in piece.vertex_groups if group.name in ("coat.L", "coat.R")]
    if not donor_groups:
        return
    donor_indices = {group.index for group in donor_groups}
    skirt_groups = {name: piece.vertex_groups.new(name=name) for name in skirt_axes}
    hem_groups = {name: piece.vertex_groups.new(name=hem_bones[name]) for name in skirt_axes}
    hips = piece.vertex_groups.get("hips") or piece.vertex_groups.new(name="hips")
    for vertex, point in zip(piece.data.vertices, fitted):
        amount = sum(group.weight for group in vertex.groups if group.group in donor_indices)
        if amount < .0001:
            continue
        # 下摆用连续权重抑制过度外翻，前侧开衩给迈腿留空间。
        rear = ease((point.y - skirt_center.y) / .12)
        drape = (.38 + .37 * rear) * ease((.99 - point.z) / .37)
        if drape > .0001:
            hips.add([vertex.index], amount * drape, "ADD")
            amount *= 1.0 - drape
        # Follow the nearest skirt segments around the hips so the skirt and coat open together in strides.
        radial = (point.xy - skirt_center).normalized()
        near, far = sorted(skirt_axes, key=lambda name: (radial - skirt_axes[name]).length_squared)[:2]
        near_distance, far_distance = [(radial - skirt_axes[name]).length for name in (near, far)]
        far_share = near_distance / max(near_distance + far_distance, .0001)
        bend = .94 * ease((.97 - point.z) / .31)
        for key, share in ((near, 1.0 - far_share), (far, far_share)):
            if share < .0001:
                continue
            skirt_groups[key].add([vertex.index], amount * share * (1.0 - bend), "REPLACE")
            if bend > .0001:
                hem_groups[key].add([vertex.index], amount * share * bend, "REPLACE")
    for group in reversed(donor_groups):
        piece.vertex_groups.remove(group)


def sleeve_fit(source, target, old_side, new_side):
    joints = ("upper_arm", "forearm", "hand")
    a, elbow, b = [joint(source, limb + old_side) for limb in joints]
    a_fit, elbow_fit, b_fit = [joint(target, limb + new_side) for limb in joints]
    axis = b - a
    elbow_position = (elbow - a).dot(axis) / axis.length_squared

    def fit_segment(point, start, end, new_start, new_end, clearance):
        old_axis = end - start
        direction = new_end - new_start
        part = (point - start).dot(old_axis) / old_axis.length_squared
        radial = (point - start) - old_axis * part
        return new_start + direction * part + (old_axis.rotation_difference(direction) @ radial) * clearance

    def fit(point):
        progress = (point - a).dot(axis) / axis.length_squared
        # 袖笼给校服织物留间距，肘部用两段轴混合，袖口沿原腕围收束。
        cap_room = 1.08 + .19 * (1.0 - ease((progress - .06) / .35))
        upper = fit_segment(point, a, elbow, a_fit, elbow_fit, cap_room)
        lower = fit_segment(point, elbow, b, elbow_fit, b_fit, 1.08 + .09 * ease(progress))
        return upper.lerp(lower, ease((progress - elbow_position + .12) / .24))

    return fit


def smooth_sleeve(piece):
    # 只细分白衣袖筒，袖口、翻领及原版人物维持原拓扑。
    blend = piece.modifiers.new("Rounded shoulder and elbow", "SUBSURF")
    blend.levels = 1
    blend.uv_smooth = "PRESERVE_BOUNDARIES"
    blend.boundary_smooth = "PRESERVE_CORNERS"
    bpy.context.view_layer.objects.active = piece
    piece.modifiers.move(len(piece.modifiers) - 1, 0)
    bpy.ops.object.modifier_apply(modifier=blend.name)
    for face in piece.data.polygons:
        face.use_smooth = True
    piece.data.update()


def move_coat(source, target, garment, hem_bones):
    sleeves = {side: sleeve_fit(source, target, side, ".R" if side == ".L" else ".L") for side in (".L", ".R")}
    skirt_roots = {bone.name: joint(target, bone.name).xy
                   for bone in target.data.bones if bone.name.startswith("裙_0_")}
    skirt_center = sum(skirt_roots.values(), Vector((0.0, 0.0))) / len(skirt_roots)
    skirt_axes = {name: (point - skirt_center).normalized() for name, point in skirt_roots.items()}
    for index, piece in enumerate(garment):
        mesh_world = piece.matrix_world.copy()
        name = piece.name
        fit = fit_torso
        if name.startswith("Day_Sleeve"):
            fit = sleeves[".L" if "Left" in name else ".R"]
            if not name.startswith("Day_Sleeve cuffs"):
                smooth_sleeve(piece)
        mesh = piece.data
        points = [mesh_world @ vertex.co for vertex in mesh.vertices]
        fitted = [fit(point) for point in points]
        normals = []
        for loop, corner in zip(mesh.loops, mesh.corner_normals):
            normal = (mesh_world.to_3x3() @ corner.vector).normalized()
            tangent = normal.orthogonal().normalized()
            bitangent = normal.cross(tangent)
            orig = points[loop.vertex_index]
            mapped = fitted[loop.vertex_index]
            a = fit(orig + tangent * .0001) - mapped
            b = fit(orig + bitangent * .0001) - mapped
            normals.append(a.cross(b).normalized())
        for vertex, point in zip(mesh.vertices, fitted):
            vertex.co = point
        mesh.normals_split_custom_set(normals)
        mesh.update()
        distribute_coat_weights(piece, fitted, skirt_center, skirt_axes, hem_bones)
        for group in list(piece.vertex_groups):
            native = group.name
            if native.endswith((".R", ".L")):
                group.name = native[:-2] + (".L" if native.endswith(".R") else ".R") + "__fit"
        for group in piece.vertex_groups:
            if group.name.endswith("__fit"):
                group.name = group.name.removesuffix("__fit")
        piece.parent = target
        piece.matrix_parent_inverse = Matrix.Identity(4)
        piece.matrix_world = Matrix.Identity(4)
        for modifier in piece.modifiers:
            if modifier.type == "ARMATURE":
                modifier.object = target
        piece.name = PREFIX + str(index).zfill(2) + "_" + name.removeprefix("Day_")
        piece.data.name = piece.name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("donor", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    base = set(bpy.context.scene.objects)
    character = next(obj for obj in base if obj.name == "Character" and obj.type == "MESH")
    rig = next(obj for obj in base if obj.type == "ARMATURE")
    before = mesh_signature(character.data)
    for track in list(rig.animation_data.nla_tracks):
        if track.name in FIREFLY_GAITS:
            rig.animation_data.nla_tracks.remove(track)
    hem_bones = add_hem_bones(rig)
    key_default_hem_pose(rig, hem_bones.values())
    clear_relaxed_hands(rig)
    for name in FIREFLY_GAITS:
        bake(rig, name, hem_bones=hem_bones, sample_fps=FIREFLY_BAKE_FPS)
    bpy.ops.import_scene.gltf(filepath=str(args.donor.resolve()))
    bpy.context.view_layer.update()
    imported = set(bpy.context.scene.objects) - base
    source = next(obj for obj in imported if obj.type == "ARMATURE")
    pieces = sorted((obj for obj in imported if obj.type == "MESH" and obj.name.startswith(COAT_PARTS)),
                    key=lambda obj: obj.name)
    if not pieces:
        raise ValueError("The garment donor lacks the open laboratory coat")
    move_coat(source, rig, pieces, hem_bones)
    swatches = {
        "Coat": (.79, .81, .85, 1.0), "Coat panel": (.66, .69, .75, 1.0),
        "Coat lining": (.56, .61, .69, 1.0), "Coat stitching": (.67, .70, .76, 1.0),
    }
    for material in {mat for piece in pieces for mat in piece.data.materials}:
        key = material.name.split(".")[0]
        if key in swatches:
            material.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = swatches[key]
    for obj in imported.difference(pieces):
        bpy.data.objects.remove(obj, do_unlink=True)
    tailor_patch_pockets(pieces)
    apply_coat_clearance(rig, character, pieces)
    sew_research_coat_back(pieces)
    bake_coat_contact_atlas(pieces, args.output.resolve().with_suffix(".png"))
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [rig, character, *pieces]:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    scene = bpy.context.scene
    # 导出器按整数帧采样。拉长 NLA 后同时提高时间轴帧率，保持动作的秒数。
    export_scale = FIREFLY_BAKE_FPS / FPS
    for track in rig.animation_data.nla_tracks:
        for strip in track.strips:
            # 循环从零开始，防止每轮重复停在第一帧。
            strip.frame_start = 0.0 if track.name in FIREFLY_GAITS else strip.frame_start * export_scale
            strip.scale *= export_scale
    scene.render.fps = FIREFLY_BAKE_FPS
    scene.frame_set(1)
    with preserve_material_layers(character):
        bpy.ops.export_scene.gltf(filepath=str(args.output.resolve()), export_format="GLB", use_selection=True,
                                 export_animation_mode="NLA_TRACKS", export_morph=True, export_normals=True,
                                 export_morph_normal=True, export_skins=True, export_all_influences=True)
    if mesh_signature(character.data) != before:
        raise RuntimeError("The original character mesh buffers changed")
    with args.output.open("rb") as handle:
        handle.read(12)
        length, _ = struct.unpack("<II", handle.read(8))
        glb = json.loads(handle.read(length))
    original = next(mesh for mesh in glb["meshes"] if len(mesh.get("extras", {}).get("targetNames", [])) == 79)
    count = sum(glb["accessors"][part["indices"]]["count"] // 3 for part in original["primitives"])
    if count != 34724 or len(glb["animations"]) != 34 or sum(mesh["name"].startswith(PREFIX) for mesh in glb["meshes"]) != len(pieces):
        raise RuntimeError("The original mesh, clips or the coat layers were missing from the GLB")
    hem_nodes = {i for i, node in enumerate(glb["nodes"]) if node.get("name", "").startswith(HEM_BONE_PREFIX)}
    if len(hem_nodes) != len(hem_bones):
        raise RuntimeError("The coat hem joints were missing from the GLB")
    for motion in glb["animations"]:
        if motion["name"] in FIREFLY_GAITS:
            rotations = {channel["target"]["node"] for channel in motion["channels"] if channel["target"]["path"] == "rotation"}
            if not hem_nodes.issubset(rotations):
                raise RuntimeError(f"The coat hem rotation tracks are missing from {motion['name']}")
    print(f"RESEARCH_COAT_OK original_triangles={count}, clips=34, coat_pieces={len(pieces)}, hem_joints={len(hem_nodes)}")
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve().with_suffix(".blend")))


if __name__ == "__main__":
    main()
