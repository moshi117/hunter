"""Convert a complete local PMX and retarget a project GLB's everyday clips.

Run in Blender 4.5 with the mmd_tools extension enabled:
  blender -b --python-exit-code 1 --python tools/art/export_local_pmx_preview.py -- SOURCE.pmx MOTIONS.glb OUT.glb --height 1.61
Optional --bone-map JSON maps canonical names to native names.
"""

import argparse
from contextlib import contextmanager
import hashlib
import inspect
import json
from math import cos, isfinite, radians, sin, tau
from pathlib import Path
import struct
import sys

import bpy
from mathutils import Quaternion, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
from bake_humanoid_gait import bake as bake_locomotion


CLIPS = ("Idle", "Walk", "Run", "Turn", "Talk")
DEFAULT_BONES = {
    "hips": "腰", "spine": "上半身", "chest": "上半身2", "neck": "首", "head": "頭",
    **{f"{part}.{side}": prefix + native
       for prefix, side in (("左", "L"), ("右", "R"))
       for part, native in (("clavicle", "肩"), ("upper_arm", "腕"), ("forearm", "ひじ"),
                            ("hand", "手首"), ("thigh", "足D"), ("shin", "ひざD"),
                            ("foot", "足首D"), ("toe", "足先EX"))},
}
CUTOUT = {"眉睫", "目", "目光", "瞳孔"}
FINGERS = tuple(side + finger + joint for side in "左右" for finger in ("人指", "中指", "薬指", "小指")
                for joint in "１２３")
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))


def mesh_signature(mesh):
    """Compare the actual imported buffers before and after rig preparation."""
    channels = {
        "positions": [tuple(v.co) for v in mesh.vertices],
        "faces": [(tuple(p.vertices), p.material_index) for p in mesh.polygons],
        "corner_normals": [tuple(n.vector) for n in mesh.corner_normals],
        "uv_layers": [(layer.name, [tuple(loop.uv) for loop in layer.data]) for layer in mesh.uv_layers],
        "morphs": [(key.name, [tuple(point.co) for point in key.data]) for key in mesh.shape_keys.key_blocks],
    }
    return {key: hashlib.sha256(repr(data).encode("utf-8")).hexdigest() for key, data in channels.items()}


def empty_scene():
    for obj in list(bpy.context.scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.orphans_purge(do_recursive=True)


def rest_axes(rig, name):
    return (rig.matrix_world @ rig.data.bones[name].matrix_local).to_quaternion()


def sample_project_clips(path, all_actions=False):
    empty_scene()
    bpy.ops.import_scene.gltf(filepath=str(path))
    rig = next(obj for obj in bpy.context.scene.objects if obj.type == "ARMATURE")
    tracks = {track.name: track.strips[0] for track in rig.animation_data.nla_tracks}
    for track in rig.animation_data.nla_tracks:
        track.mute = True
    # 旧动作的左右后缀与 Blender X 轴相反，按静止骨架的位置匹配。
    sources = {name: name[:-1] + ("R" if name[-1] == "L" else "L") if name.endswith((".L", ".R")) else name
               for name in DEFAULT_BONES}
    axes = {joint: rest_axes(rig, source) for joint, source in sources.items()}
    hips = rig.pose.bones["hips"]
    clips = {}
    requested = tuple(name for name in tracks if name != "RESET") if all_actions else CLIPS[:3]
    for name in requested:
        strip = tracks[name]
        rig.animation_data.action = strip.action
        rig.animation_data.action_slot = strip.action_slot
        start, end = strip.action_frame_start, strip.action_frame_end
        count = max(2, round(end - start))
        frames = []
        for index in range(count + 1):
            frame = start + index / count * (end - start)
            bpy.context.scene.frame_set(int(frame), subframe=frame % 1.0)
            rotations = {joint: axes[joint] @ rig.pose.bones[native].matrix_basis.to_quaternion() @ axes[joint].inverted()
                         for joint, native in sources.items()}
            frames.append((rotations, axes["hips"] @ hips.location))
        clips[name] = frames
    clips["Turn"] = clips["Idle"][:18]
    clips["Talk"] = clips["Idle"]
    return clips


def clean_armature(rig, model, mapping):
    used_groups = {g.group for mesh in model for v in mesh.data.vertices for g in v.groups if g.weight > 0}
    # 当前 PMX 的权重都位于同一个原生网格上。保留完整变形链和它们的父级。
    keep = {group.name for group in model[0].vertex_groups if group.index in used_groups} | set(mapping.values())
    for native in mapping.values():
        if native not in rig.data.bones:
            raise ValueError(f"Missing native joint {native}. Supply a mapping with --bone-map.")
    if len(set(mapping.values())) != len(mapping):
        raise ValueError("Canonical bones must map to different native bones")
    for name in list(keep):
        bone = rig.data.bones.get(name)
        while bone is not None:
            keep.add(bone.name)
            bone = bone.parent
    for bone in rig.pose.bones:
        for constraint in list(bone.constraints):
            bone.constraints.remove(constraint)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for bone in list(rig.data.edit_bones):
        if bone.name not in keep:
            rig.data.edit_bones.remove(bone)
    bpy.ops.object.mode_set(mode="OBJECT")
    for canonical, native in mapping.items():
        if native == canonical:
            continue
        group = model[0].vertex_groups.get(native)
        rig.data.bones[native].name = canonical
        if group is not None:
            group.name = canonical
    rig.animation_data_clear()
    for bone in rig.pose.bones:
        bone.matrix_basis.identity()


def portable_materials(mesh):
    for index, native in enumerate(tuple(mesh.materials)):
        # 保留 PMX 原节点供 Blender 编辑，GLB 使用同一张原图的标准材质入口。
        native.use_fake_user = True
        layer = native.node_tree.nodes.get("mmd_base_tex")
        albedo = layer.image if layer else None
        if albedo:
            albedo.pack()
        if native.mmd_material:
            color = (*native.mmd_material.diffuse_color, native.mmd_material.alpha)
        else:
            color = tuple(native.diffuse_color)
        name = native.name
        native.name = "PMX original " + name
        preview = bpy.data.materials.new(name)
        preview.use_nodes = True
        preview.use_backface_culling = not native.mmd_material.is_double_sided
        shader = preview.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Roughness"].default_value = .90
        shader.inputs["Base Color"].default_value = color if not albedo else (1, 1, 1, 1)
        shader.inputs["Alpha"].default_value = color[3]
        if albedo:
            tex = preview.node_tree.nodes.new("ShaderNodeTexImage")
            tex.image = albedo
            preview.node_tree.links.new(tex.outputs["Color"], shader.inputs["Base Color"])
            if name in CUTOUT:
                preview.node_tree.links.new(tex.outputs["Alpha"], shader.inputs["Alpha"])
        mesh.materials[index] = preview


@contextmanager
def preserve_material_layers(body):
    # glTF 每个材质用独立 primitive，可同时保存 PMX 正反面与表情叠层。
    # Blender 4.5 导出器会对原网格做有损 validate，导致共享索引的不同材质面随机被删。
    from io_scene_gltf2.blender.exp import nodes

    mesh = body.data
    if any(not all(isfinite(a) for a in vert.co) for vert in mesh.vertices):
        raise ValueError("The PMX contains non-finite positions")
    if any(len(poly.vertices) != 3 or len(set(poly.vertices)) != 3 or
           any(not 0 <= i < len(mesh.vertices) for i in poly.vertices) for poly in mesh.polygons):
        raise ValueError("The PMX contains a degenerate or invalid index triangle")
    original_gather = getattr(nodes, "__gather_mesh")
    source = inspect.getsource(original_gather)
    line = "res = blender_object.data.validate()"
    if source.count(line) != 1:
        raise RuntimeError("The installed glTF exporter does not have the Blender 4.5 validation path")
    globals_for_export = dict(vars(nodes), preserve_object=body)
    override = source.replace(line, "res = False if blender_object == preserve_object else blender_object.data.validate()")
    exec(compile(override, inspect.getfile(original_gather), "exec"), globals_for_export)
    setattr(nodes, "__gather_mesh", globals_for_export["__gather_mesh"])
    try:
        yield
    finally:
        setattr(nodes, "__gather_mesh", original_gather)


def record_clip(rig, name, frames, joints, arm_relax):
    action = bpy.data.actions.new("Project " + name)
    rig.animation_data.action = action
    walking = name in ("Walk", "Run")
    everyday = name in CLIPS
    bones = {bone.name: bone for bone in rig.pose.bones if bone.name in joints or bone.name in FINGERS
             or ("後髪" in bone.name and bone.name.endswith(("-1", "-2", "-3")))
             or bone.name.startswith("裙_0_")}
    axes = {key: rest_axes(rig, key) for key in bones}
    skirt_roots = {key: rig.matrix_world @ bone.bone.head_local
                   for key, bone in bones.items() if key.startswith("裙_0_")}
    if skirt_roots:
        center = sum(skirt_roots.values(), Vector()) / len(skirt_roots)
        skirt_roots = {key: (point - center).normalized() for key, point in skirt_roots.items()}
    stride_scale = .70 if name == "Walk" else .62
    for index, (rotations, offset) in enumerate(frames, start=1):
        phase = (index - 1) / (len(frames) - 1) * tau
        ease = .5 * (1 - cos(phase))
        if skirt_roots and (walking or not everyday):
            leg_swings = tuple(
                Quaternion().slerp(rotations["thigh." + side], stride_scale if walking else 1.0).to_euler("XYZ").x
                for side in ("L", "R")
            )
        for key, bone in bones.items():
            q = rotations.get(key, Quaternion())
            if walking and key.startswith(("thigh", "shin", "foot", "toe")):
                q = Quaternion().slerp(q, stride_scale)
            if everyday and key.startswith("upper_arm"):
                down = radians(arm_relax if key.endswith(".L") else -arm_relax)
                q = Quaternion().slerp(q, .66) @ Quaternion(Y, down)
            if everyday and key.startswith("forearm"):
                q = Quaternion().slerp(q, .72)
            if key in FINGERS:
                curve = {"１": 8.0, "２": 10.0, "３": 5.0}[key[-1]]
                q = Quaternion(Y, radians(curve * (1 if key.startswith("左") else -1)))
            if "後髪" in key:
                q = Quaternion(X, radians(2.0 + 2.0 * sin(phase) if walking else .9 * sin(phase)))
            if key in skirt_roots and (walking or not everyday):
                radial = skirt_roots[key]
                # Skirt panels follow whichever thigh is moving towards them.
                # The resting mesh and its skin weights stay intact.
                left = max(0.0, leg_swings[0] * radial.y) * (.75 + .25 * radial.x)
                right = max(0.0, leg_swings[1] * radial.y) * (.75 - .25 * radial.x)
                clearance = radians(3.0) + max(left, right) * .95
                q = Quaternion(radial.cross(Z), clearance)
            if name == "Talk" and key in ("head", "forearm.L"):
                q = q @ Quaternion(X, radians(ease * (4.5 if key == "head" else -17.0)))
            if name == "Turn" and key in ("spine", "head"):
                q = q @ Quaternion(Z, radians(ease * (12.0 if key == "spine" else 19.0)))
            bone.rotation_mode = "QUATERNION"
            bone.rotation_quaternion = axes[key].inverted() @ q @ axes[key]
            bone.keyframe_insert(data_path="rotation_quaternion", frame=index, group=key)
        hips = bones["hips"]
        hips.location = axes["hips"].inverted() @ Vector((0, 0, .62 * offset.z))
        hips.keyframe_insert(data_path="location", frame=index, group="hips")
    track = rig.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, action).name = name
    rig.animation_data.action = None
    track.mute = True


def verify_export(path, mesh, original, rig, clips):
    if mesh_signature(mesh) != original:
        raise ValueError("The exporter altered a packed native mesh buffer")
    with path.open("rb") as handle:
        handle.read(12)
        size, _ = struct.unpack("<II", handle.read(8))
        gltf = json.loads(handle.read(size))
    primitives = [p for model in gltf["meshes"] for p in model["primitives"]]
    triangles = sum(gltf["accessors"][p["indices"]]["count"] // 3 for p in primitives)
    morphs = [key.name for key in mesh.shape_keys.key_blocks][1:]
    exported_morphs = gltf["meshes"][0]["extras"]["targetNames"]
    if exported_morphs != morphs or any("NORMAL" not in p["attributes"] or "TEXCOORD_0" not in p["attributes"] for p in primitives):
        raise ValueError("glTF lost an imported morph, normal or UV stream")
    mesh.calc_loop_triangles()
    if triangles != len(mesh.loop_triangles):
        raise ValueError(f"glTF changed triangle count: {triangles} vs {len(mesh.loop_triangles)}")
    if {anim["name"] for anim in gltf["animations"]} != set(clips):
        raise ValueError("The exported action library differs from the expected clips")
    report = {"unchanged_buffers": original, "native_vertices": len(mesh.vertices), "glb_triangles": triangles,
              "bones": len(rig.data.bones), "vertex_morphs": len(morphs), "clips": list(clips)}
    path.with_suffix(".validation.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print("PMX_GEOMETRY_AND_ACTIONS_OK", json.dumps(report, ensure_ascii=False))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pmx", type=Path)
    parser.add_argument("motions", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--height", type=float, default=1.61)
    parser.add_argument("--arm-relax", type=float, default=39.0)
    parser.add_argument("--bone-map", type=Path)
    parser.add_argument("--all-project-actions", action="store_true")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    args.output = args.output.resolve()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    mapping = DEFAULT_BONES | (json.loads(args.bone_map.read_text(encoding="utf-8")) if args.bone_map else {})
    clips = sample_project_clips(args.motions.resolve(), args.all_project_actions)
    empty_scene()
    bpy.ops.mmd_tools.import_model(filepath=str(args.pmx.resolve()), scale=.08, rename_bones=False,
                                   clean_model=False, remove_doubles=False, fix_ik_links=False,
                                   types={"MESH", "ARMATURE", "MORPHS"}, log_level="ERROR")
    scene = bpy.context.scene
    rig = next(obj for obj in scene.objects if obj.type == "ARMATURE")
    body = next(obj for obj in scene.objects if obj.type == "MESH" and obj.data.shape_keys)
    body.name = "Character"
    rig.data.pose_position = "REST"
    bpy.context.view_layer.update()
    # 保留完整网格 datablock，规范化只改变根节点变换和骨骼命名。
    original = mesh_signature(body.data)
    if not body.data.has_custom_normals:
        raise ValueError("The imported PMX lacks custom split normals")
    clean_armature(rig, [body], mapping)
    portable_materials(body.data)
    bounds = [(body.matrix_world @ vertex.co).z for vertex in body.data.vertices]
    factor = args.height / (max(bounds) - min(bounds))
    rig_world = rig.matrix_world.copy()
    rig.parent = None
    rig.matrix_world = rig_world
    rig.scale *= factor
    rig.location.z -= min(bounds) * factor
    bpy.context.view_layer.update()
    rig.animation_data_create()
    for name, frames in clips.items():
        if name in ("Walk", "Run"):
            bake_locomotion(rig, name)
        else:
            record_clip(rig, name, frames, mapping, args.arm_relax)
    for track in rig.animation_data.nla_tracks:
        track.mute = False
    if mesh_signature(body.data) != original:
        raise ValueError("An imported mesh buffer changed during conversion")
    rig.data.pose_position = "POSE"
    scene.render.fps = 30
    scene.frame_set(1)
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    with preserve_material_layers(body):
        bpy.ops.export_scene.gltf(filepath=str(args.output), export_format="GLB", use_selection=True,
                                 export_animation_mode="NLA_TRACKS", export_morph=True, export_normals=True,
                                 export_morph_normal=True, export_skins=True, export_all_influences=True)
    verify_export(args.output, body.data, original, rig, clips)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.with_suffix(".blend")))


if __name__ == "__main__":
    main()
