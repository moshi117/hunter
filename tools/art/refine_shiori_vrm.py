"""Refine Shiori's complete VRoid avatar, its existing UVs and everyday clips.

The base body, face and hair remain full skinned meshes. The side braid is a
small accessory taken from the project's existing Shiori costume.
"""
import argparse
from pathlib import Path
from collections import defaultdict
import json
import struct
import sys

import bpy
from mathutils import Matrix, Vector
from PIL import Image, ImageDraw
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import convert_vrm_to_godot as motion
from bake_humanoid_gait import bake as bake_locomotion

REQUIRED = {"Idle", "Walk", "Talk", "Punch1", "Stagger"}
BRAID_MESHES = {"Side braid", "Braid band"}
COLLAR_MESHES = {"Folded lapel", "Neckerchief", "Neckerchief knot"}


def load(path):
    existing = set(bpy.context.scene.objects)
    bpy.ops.import_scene.gltf(filepath=str(path.resolve()))
    bpy.context.view_layer.update()
    return set(bpy.context.scene.objects) - existing


def recolor_texture(material, source, out, painter):
    with Image.open(source) as image:
        painter(image.convert("RGBA")).save(out, optimize=True)
    image = bpy.data.images.load(str(out.resolve()), check_existing=True)
    image.pack()
    node = next(node for node in material.node_tree.nodes if node.type == "TEX_IMAGE")
    node.image = image


def tint(image, multipliers):
    texture = np.array(image, np.float32)
    texture[:,:,:3] *= np.array(multipliers, np.float32)
    return Image.fromarray(np.uint8(np.clip(texture, 0, 255)), "RGBA")


def repaint_uniform(image, knit):
    w, h = image.size
    vest = Image.new("L", image.size)
    draw = ImageDraw.Draw(vest)
    front = [(.32,.094),(.374,.080),(.50,.248),(.626,.080),(.680,.094),
             (.69,.173),(.745,.228),(.767,.487),(.233,.487),(.255,.228),(.31,.173)]
    back = [(.32,.594),(.386,.581),(.50,.629),(.614,.581),(.68,.594),
            (.69,.674),(.748,.728),(.767,.992),(.233,.992),(.252,.728),(.31,.674)]
    for panel in (front, back):
        draw.polygon([(int(x*w),int(y*h)) for x,y in panel], fill=255)
    pixels = np.array(image, dtype=np.float32)
    rgb = pixels[:,:,:3]
    red_tie = (rgb[:,:,0] > rgb[:,:,1] * 1.27) & (rgb[:,:,0] > rgb[:,:,2] * 1.18)
    value = rgb.mean(axis=2) / 219
    textile = rgb.copy()
    fibres = np.asarray(knit.convert("L").resize(image.size, Image.Resampling.BICUBIC), dtype=np.float32)
    weave = np.clip(1.0 + (fibres - np.median(fibres)) * .0028, .83, 1.16)
    textile[:,:,0] = 83 * value * weave
    textile[:,:,1] = 93 * value * weave
    textile[:,:,2] = 123 * value * weave
    top = rgb * np.array([1.035, 1.075, 1.175])
    coverage = (np.asarray(vest,dtype=np.float32) / 255)[:,:,None]
    rgb[:,:,:] = top * (1 - coverage) + textile * coverage
    rgb[red_tie] = np.clip(value[red_tie,None] * np.array([102,165,161]), 0, 255)
    return Image.fromarray(np.uint8(np.clip(pixels, 0, 255)), "RGBA")


def polish_iris(image):
    data = np.array(image, dtype=np.float32)
    colors = data[:,:,:3]
    light = colors.mean(axis=2)
    iris = np.clip((light - 28.0) / 67.0, 0.0, 1.0)
    lower = np.linspace(0.4, 1.1, image.height, dtype=np.float32)[:,None]
    colors += iris[:,:,None] * lower[:,:,None] * np.array((70.0, 43.0, 9.0))
    return Image.fromarray(np.uint8(np.clip(data,0,255)), "RGBA")


def sculpt_rest_expression(face):
    # 叠加少量底模原生眉眼表情，整套形态键随基准偏移，保留眨眼与口型。
    keys = face.data.shape_keys.key_blocks
    signs = {"Fcl_BRW_Angry": .11, "Fcl_EYE_Angry": .17, "Fcl_MTH_Small": .09}
    named = {key.name.split(".")[-1]: key for key in keys}
    if not set(signs) <= named.keys():
        raise ValueError("Shiori's native expression set is incomplete")
    edits = [sum((weight * (named[name].data[i].co - base.co) for name, weight in signs.items()), Vector())
             for i,base in enumerate(keys[0].data)]
    for key in keys:
        for vertex, delta in zip(key.data, edits):
            vertex.co += delta
    for vertex, target in zip(face.data.vertices, keys[0].data):
        vertex.co = target.co
    face.data.update()


def detail_braid(braid, rig):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    previous = rig.data.edit_bones["J_Bip_C_Head"]
    inv = rig.matrix_world.inverted()
    # 带预设转折的三段辫子绑定，发根始终随头部。
    points = [(0.090, -.113, 1.446), (.099, -.117, 1.374), (.099, -.126, 1.291), (.092, -.136, 1.197)]
    for i, (start, end) in enumerate(zip(points, points[1:]), 1):
        bone = rig.data.edit_bones.new(f"ShioriBraid.{i:02d}")
        bone.head = inv @ Vector(start)
        bone.tail = inv @ Vector(end)
        bone.parent = previous
        previous = bone
    bpy.ops.object.mode_set(mode="OBJECT")
    for obj in braid:
        head = obj.vertex_groups["J_Bip_C_Head"]
        head.remove(list(range(len(obj.data.vertices))))
        groups = [head] + [obj.vertex_groups.new(name=f"ShioriBraid.{i:02d}") for i in range(1,4)]
        for vertex in obj.data.vertices:
            height = (obj.matrix_world @ vertex.co).z
            longitudinal = max(0.0, min(3.0, (1.491 - height) / .087))
            start = min(2, int(longitudinal))
            blend = longitudinal - start
            if blend < 1.0:
                groups[start].add([vertex.index],1.0 - blend,"REPLACE")
            if blend > 0.0:
                groups[start + 1].add([vertex.index],blend,"REPLACE")
    bpy.context.view_layer.update()


def soften_hair(hair):
    # 仅调整原有发片的下半段，根部、权重和 UV 接缝保持稳定。
    lattice = bpy.data.lattices.new("Shiori hair ends")
    fit = bpy.data.objects.new("Shiori hair ends", lattice)
    bpy.context.collection.objects.link(fit)
    lattice.points_u = 3
    lattice.points_v = 3
    lattice.points_w = 5
    fit.location = (0.0, .002, 1.315)
    fit.scale = (.40, .39, .62)
    for point in lattice.points:
        x, y, z = point.co_deform
        if z <= -.24:
            point.co_deform.x += (-.063 if x < 0 else .060 if x > 0 else .011) if z < -.38 else .021
            point.co_deform.y += .054 if z < -.38 else -.030
        elif z < 0:
            point.co_deform.x -= .018
    modifier = hair.modifiers.new("Fitted hair curvature", "LATTICE")
    modifier.object = fit
    bpy.context.view_layer.objects.active = hair
    bpy.ops.object.modifier_move_to_index(modifier=modifier.name, index=0)
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(fit, do_unlink=True)


def fit_front_locks(hair):
    # 正反发片留在原来的 OBJ 表面。相邻两面使用同一套分束位置，UV 保持原样。
    mesh = hair.data
    parents = list(range(len(mesh.vertices)))

    def root(index):
        while parents[index] != index:
            parents[index] = parents[parents[index]]
            index = parents[index]
        return index

    for edge in mesh.edges:
        a, b = edge.vertices
        parents[root(a)] = root(b)
    locks = defaultdict(list)
    for vertex in mesh.vertices:
        locks[root(vertex.index)].append(vertex)
    to_world = hair.matrix_world
    to_mesh = to_world.inverted()
    for vertices in locks.values():
        if len(vertices) < 20:
            continue
        points = [to_world @ vertex.co for vertex in vertices]
        bottom = min(point.z for point in points)
        closest = min(point.y for point in points)
        outer = max(point.x for point in points)
        if bottom < 1.42 or bottom > 1.49 or closest > -.102:
            continue
        length = .028 if .02 < outer < .06 else .014 if outer < 0.0 else .008
        width = -.012 if outer < 0.0 else .009
        for vertex, point in zip(vertices, points):
            tip = max(0.0, min(1.0, (1.57 - point.z) / (1.57 - bottom)))
            point += Vector((width, -.011, -length)) * (tip * tip)
            vertex.co = to_mesh @ point
    mesh.update()


def recover_sleeve_weights(body):
    mesh = body.data
    surface = next(i for i, mat in enumerate(mesh.materials) if mat.name == "Tops_01_CLOTH")
    sleeve_verts = {i for poly in mesh.polygons if poly.material_index == surface for i in poly.vertices}
    for i in sleeve_verts:
        vertex = mesh.vertices[i]
        point = body.matrix_world @ vertex.co
        length = abs(point.x)
        if length <= .117 or point.z < 1.15:
            continue
        side = "L" if point.x > 0 else "R"
        new_group = body.vertex_groups[f"J_Bip_{side}_UpperArm"]
        # 袖山沿肩部渐变，防止抬臂时出现悬在空中的硬角。
        blend = min(.96, (length - .117) / .12)
        weights = {group.group: group.weight * (1.0 - blend) for group in vertex.groups}
        weights[new_group.index] = weights.get(new_group.index, 0.0) + blend
        for key, weight in weights.items():
            body.vertex_groups[key].add([i], weight, "REPLACE")


def fit_accessories(pieces, rig):
    old_rig = next(obj for obj in pieces if obj.type == "ARMATURE")
    accessories = [obj for obj in pieces if obj.type == "MESH" and obj.name in BRAID_MESHES | COLLAR_MESHES]
    anchor = rig.matrix_world @ rig.data.bones["J_Bip_C_Head"].head_local
    from_anchor = old_rig.matrix_world @ old_rig.data.bones["head"].head_local
    for obj in accessories:
        is_braid = obj.name in BRAID_MESHES
        matrix = obj.matrix_world.copy()
        for v in obj.data.vertices:
            point = matrix @ v.co
            if is_braid:
                v.co = point + anchor - from_anchor + Vector((.006, -.056, 0))
            else:
                # 拆成真实领片和领结，套到原衣服外面，依然随胸椎动作。
                x, y, z = point
                width = .96 if obj.name == "Folded lapel" else 1.12
                v.co = Vector((x * width, y - .04 - max(0.0, 1.27 - z) * .30, z - .002))
        for vg in list(obj.vertex_groups):
            obj.vertex_groups.remove(vg)
        group = obj.vertex_groups.new(name="J_Bip_C_Head" if is_braid else "J_Bip_C_UpperChest")
        group.add(list(range(len(obj.data.vertices))),1.0,"REPLACE")
        obj.parent = rig
        obj.matrix_parent_inverse = Matrix.Identity(4)
        obj.matrix_world = Matrix.Identity(4)
        next(mod for mod in obj.modifiers if mod.type == "ARMATURE").object = rig
        obj.name = "Shiori_" + obj.name
    for obj in accessories:
        for material in obj.data.materials:
            if material.name.startswith("Uniform_Neckerchief"):
                shader = material.node_tree.nodes.get("Principled BSDF")
                shader.inputs["Base Color"].default_value = (.095, .31, .30, 1.0)
            elif obj.name == "Shiori_Side braid":
                material.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (.155, .095, .073, 1.0)
            elif obj.name == "Shiori_Folded lapel":
                material.node_tree.nodes.get("Principled BSDF").inputs["Base Color"].default_value = (.85, .88, .91, 1.0)
    for obj in pieces.difference(accessories):
        bpy.data.objects.remove(obj, do_unlink=True)
    return accessories


def adjust_clips(rig):
    mapping = motion.resolve_bone_map(rig)
    for track in list(rig.animation_data.nla_tracks):
        if track.name not in ("Idle", "Walk", "Talk"):
            continue
        action = track.strips[0].action
        rig.animation_data.nla_tracks.remove(track)
        bpy.data.actions.remove(action)
    configurations = (
        ("Idle", motion.anim_idle, (73.0, 75.0), 1.5),
        ("Talk", motion.anim_talk, (64.0, 74.0), 3.0),
    )
    for name, original, down, swing in configurations:
        def pose(arm, bones, time, frame):
            original(arm, bones, time, frame)
            pulse = np.sin(time * np.pi * 2.0)
            motion.relax_arm_world(arm, bones["l_upper_arm"], down[0], float(swing*pulse)-2.0, frame)
            motion.relax_arm_world(arm, bones["r_upper_arm"], down[1], -float(swing*pulse)+3.0, frame)
        motion.bake_clip(rig, mapping, name, 16, pose)
    for name in ("Walk", "Run"):
        bake_locomotion(rig, name, vrm=True)
    for track in rig.animation_data.nla_tracks:
        track.mute = False
    motion.reset_pose(rig)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("vrm_glb", type=Path)
    parser.add_argument("braid_donor_glb", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    motion.clear_scene()
    args.output.parent.mkdir(parents=True, exist_ok=True)
    parts = load(args.vrm_glb)
    rig = next(obj for obj in parts if obj.type == "ARMATURE")
    body, face, hair = [next(obj for obj in parts if obj.name == name) for name in ("Body","Face","Hair")]
    signature = {obj.name: (len(obj.data.vertices), len(obj.data.polygons)) for obj in (body, face, hair)}
    shape_names = {key.name for key in face.data.shape_keys.key_blocks[1:]}
    old_clips = {track.name for track in rig.animation_data.nla_tracks}
    accessories = fit_accessories(load(args.braid_donor_glb), rig)
    recover_sleeve_weights(body)
    sculpt_rest_expression(face)
    soften_hair(hair)
    fit_front_locks(hair)
    detail_braid([obj for obj in accessories if obj.name.removeprefix("Shiori_") in BRAID_MESHES], rig)
    adjust_clips(rig)
    knit_source = args.braid_donor_glb.with_name(args.braid_donor_glb.stem + "_Uniform_Vest.png")
    with Image.open(knit_source) as fabric:
        knit = fabric.convert("RGBA")
    textures = (
        ("Tops_01", "Tops_01_CLOTH", lambda image: repaint_uniform(image, knit)),
        ("EyeIris_00", "EyeIris_00_EYE", polish_iris),
        ("Hair_00", "Hair_00_HAIR", lambda im: tint(im,(1.20,1.135,1.09))),
        ("HairBack_00", "HairBack_00_HAIR", lambda im: tint(im,(1.20,1.135,1.09))),
    )
    for key,name,painter in textures:
        recolor_texture(bpy.data.materials[name],args.vrm_glb.with_name(args.vrm_glb.stem+"_"+key+".png"),
                        args.output.with_name("shiori_"+key+".png"),painter)
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.frame_set(1)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in [rig,body,face,hair,*accessories]:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=str(args.output.resolve()), export_format="GLB", use_selection=True,
                             export_animation_mode="NLA_TRACKS", export_normals=True, export_morph=True,
                             export_morph_normal=True, export_skins=True, export_all_influences=True)
    with args.output.open("rb") as handle:
        handle.read(12)
        n, _ = struct.unpack("<II", handle.read(8))
        glb = json.loads(handle.read(n))
    names={key for m in glb["meshes"] for key in m.get("extras", {}).get("targetNames", [])}
    assert names == shape_names
    new_clips = {a["name"] for a in glb["animations"]}
    assert new_clips == old_clips | {"Run"} and old_clips >= REQUIRED
    assert all((len(obj.data.vertices),len(obj.data.polygons)) == signature[obj.name] for obj in (body,face,hair))
    print(f"SHIORI_VRM_OK {len(names)} morphs, {len(new_clips)} clips, {len(accessories)} accessories")
    bpy.context.preferences.filepaths.save_version=0
    bpy.ops.wm.save_as_mainfile(filepath=str(args.output.resolve().with_suffix(".blend")))


if __name__ == "__main__":
    main()
