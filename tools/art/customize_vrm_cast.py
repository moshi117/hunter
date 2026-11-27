"""Generate customized Wave-1 Toaru 3D cast GLBs from official CC0 VRoid VRM bases.

Usage:
  blender --background --python tools/art/customize_vrm_cast.py -- [--only misaka_mikoto] [--preview_dir <dir>]
"""

import json
import math
import os
import sys
import bpy
import numpy as np
from mathutils import Quaternion, Vector

THIS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(THIS_DIR, "..", ".."))
if THIS_DIR not in sys.path:
    sys.path.insert(0, THIS_DIR)

import convert_vrm_to_godot as conv  # noqa: E402

WAVE1_RECIPES = {
    "misaka_mikoto": {
        "template": "art/vrm_source/templates/VRM1_Constraint_Twist_Sample.vrm",
        "hair_hex": "#7e533c",
        "eye_hex": "#6d452c",
        "tops_hex": "#ede4cf",
        "tops_mode": "tokiwadai_tee",
        "bottoms_hex": "#343b4a",
        "shoes_hex": "#45332b",
        "accessories": ["gekota_clip"],
    },
    "shirai_kuroko": {
        "template": "art/vrm_source/templates/AvatarSample_B.vrm",
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "hair_hex": "#a85d52",
        "eye_hex": "#72433d",
        "tops_hex": "#ede4cf",
        "tops_mode": "tokiwadai_jacket",
        "bottoms_hex": "#343b4a",
        "shoes_hex": "#45332b",
        "accessories": [],
    },
    "shokuhou_misaki": {
        "template": "art/vrm_source/templates/AvatarSample_B.vrm",
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "hair_hex": "#edd382",
        "eye_hex": "#d49b38",
        "tops_hex": "#efe8d6",
        "tops_mode": "tokiwadai_jacket",
        "bottoms_hex": "#303645",
        "shoes_hex": "#3f2e28",
        "accessories": ["shokuhou_star_clip"],
    },
    "saten_ruiko": {
        "template": "art/vrm_source/templates/VRM1_Constraint_Twist_Sample.vrm",
        "hair_hex": "#252933",
        "eye_hex": "#35667a",
        "tops_hex": "#f5f7fb",
        "tops_mode": "sakugawa_tee",
        "bottoms_hex": "#25314d",
        "shoes_hex": "#3c322f",
        "accessories": ["plum_blossom"],
    },
    "uiharu_kazari": {
        "template": "art/vrm_source/templates/AvatarSample_A.vrm",
        "hair_hex": "#3d2f2b",
        "eye_hex": "#5c463e",
        "tops_hex": "#eef1f7",
        "tops_mode": "uiharu_cardigan",
        "bottoms_hex": "#25314d",
        "shoes_hex": "#3d312d",
        "accessories": ["flower_crown"],
    },
    "kamijou_touma": {
        "template": "art/vrm_source/templates/AvatarSample_C.vrm",
        "hair_hex": "#1a1e28",
        "eye_hex": "#4b5f78",
        "tops_hex": "#2b3240",
        "tops_mode": "touma_jacket",
        "bottoms_hex": "#22252e",
        "shoes_hex": "#c8cdd6",
        "accessories": ["cheek_bandaid"],
    },
    "accelerator": {
        "template": "art/vrm_source/templates/AvatarSample_C.vrm",
        "hair_hex": "#e7ebf2",
        "eye_hex": "#c92b36",
        "tops_hex": "#23262e",
        "tops_mode": "accel_chevron",
        "bottoms_hex": "#2a2d34",
        "shoes_hex": "#1c1e24",
        "accessories": ["choker_electrode"],
    },
    "mugino_shizuri": {
        "template": "art/vrm_source/templates/AvatarSample_B.vrm",
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "hair_hex": "#6a3a30",
        "eye_hex": "#ab8032",
        "tops_hex": "#242730",
        "tops_mode": "mugino_coat",
        "bottoms_hex": "#1e2028",
        "shoes_hex": "#181a20",
        "accessories": [],
    },
}


def hex_to_rgb(hex_str: str):
    h = hex_str.lstrip("#")
    return tuple(int(h[i : i + 2], 16) / 255.0 for i in (0, 2, 4))


def gather_image_for_mat(mat):
    if mat is None or not mat.use_nodes or mat.node_tree is None:
        return None
    for node in mat.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image is not None and node.image.size[0] > 0:
            return node.image
    return None


def recolor_hair_or_brow(img, target_hex: str) -> None:
    tr, tg, tb = hex_to_rgb(target_hex)
    t_lum = 0.299 * tr + 0.587 * tg + 0.114 * tb
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((-1, 4))
    rgb = arr[:, :3]
    alpha = arr[:, 3]
    mask = alpha > 0.02
    if not np.any(mask):
        return
    lum = (0.299 * rgb[:, 0] + 0.587 * rgb[:, 1] + 0.114 * rgb[:, 2])
    ref = float(np.median(lum[mask]))
    if t_lum > 0.72:
        # Silver-white / very pale hair: lift luminance smoothly while preserving strand shadows
        norm = np.clip((lum - 0.04) / max(ref, 0.25), 0.0, 1.8)
        lifted = 0.58 + 0.38 * np.clip(norm, 0.0, 1.0)
        new_rgb = np.stack([lifted * tr, lifted * tg, lifted * tb], axis=1)
    else:
        ratio = np.clip(lum / max(ref, 0.20), 0.28, 1.65)
        new_rgb = np.stack([ratio * tr, ratio * tg, ratio * tb], axis=1)
    arr[mask, :3] = np.clip(new_rgb[mask], 0.0, 1.0)
    img.pixels[:] = arr.ravel().tolist()
    img.pack()


def recolor_iris(img, target_hex: str) -> None:
    tr, tg, tb = hex_to_rgb(target_hex)
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((-1, 4))
    rgb = arr[:, :3]
    alpha = arr[:, 3]
    lum = 0.299 * rgb[:, 0] + 0.587 * rgb[:, 1] + 0.114 * rgb[:, 2]
    sat = np.max(rgb, axis=1) - np.min(rgb, axis=1)
    # Preserve black pupil & white catchlight, tint colored iris annulus
    mask = (alpha > 0.05) & ((sat > 0.05) | ((lum > 0.10) & (lum < 0.86)))
    if not np.any(mask):
        return
    ref = float(np.percentile(lum[mask], 70))
    ratio = np.clip(lum / max(ref, 0.25), 0.22, 1.35)
    new_rgb = np.stack([ratio * tr, ratio * tg, ratio * tb], axis=1)
    arr[mask, :3] = np.clip(new_rgb[mask], 0.0, 1.0)
    img.pixels[:] = arr.ravel().tolist()
    img.pack()


def recolor_garment(img, target_hex: str, mode: str) -> None:
    tr, tg, tb = hex_to_rgb(target_hex)
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((-1, 4))
    rgb = arr[:, :3]
    alpha = arr[:, 3]
    mask = alpha > 0.05
    if not np.any(mask):
        return
    lum = 0.299 * rgb[:, 0] + 0.587 * rgb[:, 1] + 0.114 * rgb[:, 2]

    if mode == "accel_chevron":
        # Dark outer sleeves/sides + crisp light grey chest center with black V accent
        w, h = img.size[0], img.size[1]
        arr2 = arr.reshape((h, w, 4))
        lum2 = lum.reshape((h, w))
        shade = np.clip(lum2 / max(float(np.median(lum[mask])), 0.25), 0.45, 1.25)
        light_area = lum2 > 0.36
        # Keep bright folds pale ash/white, dark areas charcoal black
        dark_rgb = np.stack([shade * 0.14, shade * 0.15, shade * 0.18], axis=2)
        light_rgb = np.stack([shade * 0.78, shade * 0.80, shade * 0.85], axis=2)
        ys, xs = np.mgrid[0:h, 0:w]
        chevron = (((ys + np.abs(xs - w * 0.5) * 0.75) / max(h * 0.09, 8.0)).astype(np.int32) % 2 == 0)
        chest_band = light_area & (np.abs(xs - w * 0.5) < w * 0.28)
        out_rgb = np.where(light_area[:, :, None], light_rgb, dark_rgb)
        out_rgb = np.where((chest_band & chevron)[:, :, None], dark_rgb * 0.9, out_rgb)
        m2 = (alpha > 0.05).reshape((h, w))
        arr2[m2, :3] = np.clip(out_rgb[m2], 0.0, 1.0)
        img.pixels[:] = arr2.ravel().tolist()
        img.pack()
        return

    if mode in ("tokiwadai_tee", "sakugawa_tee"):
        w, h = img.size[0], img.size[1]
        arr2 = arr.reshape((h, w, 4))
        lum2 = lum.reshape((h, w))
        shade = np.clip(lum2 / max(float(np.percentile(lum[mask], 85)), 0.5), 0.35, 1.08)
        new_rgb = np.stack([shade * tr, shade * tg, shade * tb], axis=2)
        ys, xs = np.mgrid[0:h, 0:w]
        # Clean chest collar V-accent & ribbon painted directly onto UV chest island u=[0.38,0.62], v=[0.76,0.90]
        u_px = xs / float(w)
        v_px = ys / float(h)
        du = np.abs(u_px - 0.50)
        v_collar = (v_px > 0.77 + du * 1.15) & (v_px < 0.895) & (du < 0.115)
        v_trim = (np.abs(v_px - (0.77 + du * 1.15)) < 0.008) & (du < 0.115)
        # Tapered anime butterfly bow + twin hanging ribbon tails
        bow_knot = (du < 0.012) & (v_px > 0.760) & (v_px < 0.782)
        bow_wings = (du >= 0.010) & (du < 0.046) & (np.abs(v_px - 0.771) < (0.006 + du * 0.34))
        bow_tails = (np.abs(du - 0.016) < 0.008) & (v_px > 0.720) & (v_px <= 0.766)
        bow = bow_knot | bow_wings | bow_tails
        if mode == "tokiwadai_tee":
            collar_col = np.array([0.96, 0.97, 0.99], dtype=np.float32) * shade[:, :, None]
            trim_col = np.array([0.16, 0.22, 0.38], dtype=np.float32)
            bow_col = np.array([0.55, 0.15, 0.22], dtype=np.float32)
        else:
            collar_col = np.array([0.15, 0.21, 0.36], dtype=np.float32) * np.clip(shade[:, :, None], 0.7, 1.05)
            trim_col = np.array([0.96, 0.97, 0.99], dtype=np.float32)
            bow_col = np.array([0.78, 0.20, 0.25], dtype=np.float32)
        new_rgb = np.where(v_collar[:, :, None], collar_col, new_rgb)
        new_rgb = np.where(v_trim[:, :, None], trim_col, new_rgb)
        new_rgb = np.where(bow[:, :, None], bow_col, new_rgb)
        m2 = (alpha > 0.05).reshape((h, w))
        arr2[m2, :3] = np.clip(new_rgb[m2], 0.0, 1.0)
        img.pixels[:] = arr2.ravel().tolist()
        img.pack()
        return

    if mode in ("tint_light", "tint_white"):
        # For white tee (demo), gently shade folds with target_hex
        shade = np.clip(lum / max(float(np.percentile(lum[mask], 85)), 0.5), 0.35, 1.08)
        new_rgb = np.stack([shade * tr, shade * tg, shade * tb], axis=1)
    elif mode in ("uiharu_cardigan",):
        # AvatarSample_A cardigan is light cream (>0.45) over black top (<0.20); shift black top -> crisp navy
        light = lum > 0.40
        shade_l = np.clip(lum / 0.78, 0.55, 1.15)
        shade_d = np.clip(lum / 0.16, 0.45, 1.25)
        l_rgb = np.stack([shade_l * tr, shade_l * tg, shade_l * tb], axis=1)
        d_rgb = np.stack([shade_d * 0.18, shade_d * 0.25, shade_d * 0.38], axis=1)
        new_rgb = np.where(light[:, None], l_rgb, d_rgb)
    elif mode == "tokiwadai_jacket":
        # AvatarSample_B jacket: dark body + white sleeves -> Tokiwadai cream torso + snowy white sleeves
        light = lum > 0.45
        shade_l = np.clip(lum / 0.75, 0.65, 1.12)
        shade_d = np.clip(lum / max(float(np.median(lum[mask & ~light])) if np.any(mask & ~light) else 0.18, 0.15), 0.55, 1.2)
        l_rgb = np.stack([shade_l * 0.96, shade_l * 0.97, shade_l * 0.99], axis=1)
        d_rgb = np.stack([shade_d * tr, shade_d * tg, shade_d * tb], axis=1)
        new_rgb = np.where(light[:, None], l_rgb, d_rgb)
    elif mode == "touma_jacket":
        # AvatarSample_C jacket: light grey chest + dark sleeves -> crisp dark navy/charcoal coat + white inner accent
        light = lum > 0.40
        shade_l = np.clip(lum / 0.70, 0.65, 1.1)
        shade_d = np.clip(lum / 0.15, 0.4, 1.2)
        l_rgb = np.stack([shade_l * 0.90, shade_l * 0.92, shade_l * 0.96], axis=1)
        d_rgb = np.stack([shade_d * tr, shade_d * tg, shade_d * tb], axis=1)
        new_rgb = np.where(light[:, None], l_rgb, d_rgb)
    elif mode == "mugino_coat":
        light = lum > 0.45
        shade = np.clip(lum / max(float(np.median(lum[mask])), 0.2), 0.45, 1.15)
        l_rgb = np.stack([shade * 0.88, shade * 0.86, shade * 0.82], axis=1)
        d_rgb = np.stack([shade * tr, shade * tg, shade * tb], axis=1)
        new_rgb = np.where(light[:, None], l_rgb, d_rgb)
    else:
        ref = max(float(np.median(lum[mask])), 0.15)
        shade = np.clip(lum / ref, 0.35, 1.35)
        new_rgb = np.stack([shade * tr, shade * tg, shade * tb], axis=1)

    arr[mask, :3] = np.clip(new_rgb[mask], 0.0, 1.0)
    img.pixels[:] = arr.ravel().tolist()
    img.pack()


def strip_materials_from_meshes(material_substrings) -> None:
    if not material_substrings:
        return
    for obj in list(bpy.data.objects):
        if obj.type != "MESH":
            continue
        bad_indices = set()
        for idx, mat in enumerate(obj.data.materials):
            if mat and any(sub in mat.name for sub in material_substrings):
                bad_indices.add(idx)
        if not bad_indices:
            continue
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="DESELECT")
        bpy.ops.object.mode_set(mode="OBJECT")
        for poly in obj.data.polygons:
            if poly.material_index in bad_indices:
                poly.select = True
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.delete(type="FACE")
        bpy.ops.object.mode_set(mode="OBJECT")


def fix_transparent_materials() -> None:
    for mat in bpy.data.materials:
        mname = mat.name.upper()
        if any(k in mname for k in ["HAIR", "BROW", "EYELASH", "EYELINE", "HIGHLIGHT", "EXTRA", "IRIS", "WHITE", "MOUTH"]):
            mat.blend_method = "CLIP"
            mat.alpha_threshold = 0.42
            mat.use_backface_culling = False
        # Clean unlit/low-spec look for toon cloth/skin
        if mat.use_nodes and mat.node_tree:
            for node in mat.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    for inp in node.inputs:
                        if inp.name == "Specular IOR Level":
                            inp.default_value = 0.08
                        elif inp.name == "Roughness":
                            inp.default_value = 0.82


def make_prop_material(name: str, hex_color: str) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        r, g, b = hex_to_rgb(hex_color)
        bsdf.inputs["Base Color"].default_value = (r, g, b, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.72
        for inp in bsdf.inputs:
            if inp.name == "Specular IOR Level":
                inp.default_value = 0.1
    return mat


def find_bone_world(arm, candidates):
    by_lower = {b.name.lower(): b.name for b in arm.pose.bones}
    for c in candidates:
        bname = by_lower.get(c.lower())
        if bname:
            pb = arm.pose.bones[bname]
            return bname, (arm.matrix_world @ pb.head), (arm.matrix_world @ pb.tail)
    return None, None, None


def attach_mesh_to_bone(mesh_obj, arm, bone_name: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    mesh_obj.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    arm.data.bones.active = arm.data.bones[bone_name]
    bpy.ops.object.parent_set(type="BONE", keep_transform=True)


def add_cylinder_prop(name, loc, scale_xyz, rot_xyz, hex_color, arm, bone_name, verts=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=1.0, depth=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale_xyz
    obj.rotation_euler = rot_xyz
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    obj.data.materials.append(make_prop_material(name + "_Mat", hex_color))
    attach_mesh_to_bone(obj, arm, bone_name)
    return obj


def add_box_prop(name, loc, scale_xyz, rot_xyz, hex_color, arm, bone_name):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale_xyz
    obj.rotation_euler = rot_xyz
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    obj.data.materials.append(make_prop_material(name + "_Mat", hex_color))
    attach_mesh_to_bone(obj, arm, bone_name)
    return obj


def add_cone_prop(name, loc, scale_xyz, rot_xyz, hex_color, arm, bone_name):
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=1.0, depth=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale_xyz
    obj.rotation_euler = rot_xyz
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    obj.data.materials.append(make_prop_material(name + "_Mat", hex_color))
    attach_mesh_to_bone(obj, arm, bone_name)
    return obj


def add_accessories(arm, acc_list, recipe) -> None:
    if not acc_list:
        return
    h_name, h_head, _ = find_bone_world(arm, ["head", "J_Bip_C_Head"])
    n_name, n_head, _ = find_bone_world(arm, ["neck", "J_Bip_C_Neck"])
    c_name, c_head, _ = find_bone_world(arm, ["upperChest", "chest", "J_Bip_C_UpperChest", "J_Bip_C_Chest"])
    lua_name, lua_head, lua_tail = find_bone_world(arm, ["leftUpperArm", "J_Bip_L_UpperArm"])
    lul_name, lul_head, lul_tail = find_bone_world(arm, ["leftUpperLeg", "J_Bip_L_UpperLeg"])

    # Note model is facing -Y in Blender (+Z in Godot), so front chest is negative Y offset
    for acc in acc_list:
        if acc == "choker_electrode" and n_name:
            add_cylinder_prop("ChokerRing", n_head + Vector((0, 0.005, 0.025)), (0.068, 0.072, 0.032), (0, 0, 0), "#eef2f8", arm, n_name, 20)
            add_box_prop("ChokerCap", n_head + Vector((-0.062, -0.02, 0.025)), (0.024, 0.034, 0.038), (0, 0, 0), "#d0d6e0", arm, n_name)
            add_box_prop("ChokerLED", n_head + Vector((0.0, -0.066, 0.025)), (0.016, 0.010, 0.012), (0, 0, 0), "#35d49f", arm, n_name)
        elif acc == "tokiwadai_bow" and c_name:
            add_box_prop("TokiRibbonL", c_head + Vector((-0.028, -0.105, 0.06)), (0.048, 0.018, 0.028), (0.15, 0, 0.25), "#26365e", arm, c_name)
            add_box_prop("TokiRibbonR", c_head + Vector((0.028, -0.105, 0.06)), (0.048, 0.018, 0.028), (0.15, 0, -0.25), "#26365e", arm, c_name)
            add_box_prop("TokiBadge", c_head + Vector((0.055, -0.108, 0.04)), (0.024, 0.008, 0.026), (0.1, 0, 0), "#8a2638", arm, c_name)
        elif acc == "sakugawa_collar" and c_name:
            add_box_prop("SailorRibbon", c_head + Vector((0.0, -0.106, 0.065)), (0.065, 0.018, 0.042), (0.15, 0, 0), "#c63948", arm, c_name)
            add_box_prop("SailorCollarBack", c_head + Vector((0.0, 0.085, 0.075)), (0.24, 0.09, 0.018), (-0.25, 0, 0), "#24355e", arm, c_name)
        elif acc == "gekota_clip" and h_name:
            add_box_prop("GekotaClip", h_head + Vector((-0.095, -0.055, 0.135)), (0.024, 0.018, 0.014), (0.2, -0.2, 0), "#5cc976", arm, h_name)
        elif acc == "shokuhou_star_clip" and h_name:
            add_box_prop("StarClip", h_head + Vector((0.092, -0.050, 0.135)), (0.026, 0.012, 0.026), (0.1, 0.2, 0.78), "#f6d24e", arm, h_name)
        elif acc == "plum_blossom" and h_name:
            add_cylinder_prop("PlumClip", h_head + Vector((0.104, -0.025, 0.132)), (0.026, 0.026, 0.012), (0, math.radians(78), 0), "#ffffff", arm, h_name, 5)
            add_cylinder_prop("PlumCore", h_head + Vector((0.108, -0.025, 0.132)), (0.009, 0.009, 0.014), (0, math.radians(78), 0), "#f5cf58", arm, h_name, 8)
        elif acc == "flower_crown" and h_name:
            colors = ["#f47ca2", "#ffd966", "#8fe0b5", "#f8a662", "#9ec5f8", "#ffffff"]
            for idx in range(10):
                ang = idx * (math.tau / 10.0)
                px = math.cos(ang) * 0.106
                py = math.sin(ang) * 0.110
                add_cylinder_prop(f"CrownPetal_{idx}", h_head + Vector((px, py, 0.160)), (0.022, 0.022, 0.016), (math.radians(12), 0, ang), colors[idx % len(colors)], arm, h_name, 6)
        elif acc == "cheek_bandaid" and h_name:
            add_box_prop("BandAid", h_head + Vector((-0.056, -0.092, 0.055)), (0.024, 0.004, 0.010), (0.0, -0.32, 0.18), "#f4eee4", arm, h_name)


def orient_forward_negative_y() -> None:
    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if not arms:
        return
    arm = arms[0]
    foot = arm.pose.bones.get("J_Bip_L_ToeBase") or arm.pose.bones.get("leftToes")
    heel = arm.pose.bones.get("J_Bip_L_Foot") or arm.pose.bones.get("leftFoot")
    if foot and heel:
        foot_dy = (arm.matrix_world @ foot.head).y - (arm.matrix_world @ heel.head).y
        if foot_dy > 0.0:
            rot_z = Quaternion((0.0, 0.0, 1.0), math.pi)
            for root in [o for o in bpy.data.objects if o.parent is None]:
                if root.rotation_mode == "QUATERNION":
                    root.rotation_quaternion = rot_z @ root.rotation_quaternion
                else:
                    root.rotation_euler.z += math.pi
            bpy.context.view_layer.update()


def customize_character(cid: str, recipe: dict, specs: dict, preview_dir: str = "") -> str:
    tpl_path = os.path.join(REPO_ROOT, recipe["template"])
    out_path = os.path.join(REPO_ROOT, "art", "characters", "cast", f"{cid}.glb")
    target_h = float(specs.get(cid, {}).get("height_m", 1.61))

    conv.clear_scene()
    conv.import_avatar(tpl_path)

    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name.startswith("Icosphere"):
            bpy.data.objects.remove(obj, do_unlink=True)

    strip_materials_from_meshes(recipe.get("strip_materials", []))
    orient_forward_negative_y()

    seen_imgs = set()
    for mat in bpy.data.materials:
        img = gather_image_for_mat(mat)
        if img is None or img.name in seen_imgs:
            continue
        mname = mat.name.upper()
        if "HAIR" in mname or "BROW" in mname:
            seen_imgs.add(img.name)
            recolor_hair_or_brow(img, recipe["hair_hex"])
        elif "EYEIRIS" in mname:
            seen_imgs.add(img.name)
            recolor_iris(img, recipe["eye_hex"])
        elif "TOPS" in mname:
            seen_imgs.add(img.name)
            recolor_garment(img, recipe["tops_hex"], recipe.get("tops_mode", "tint_light"))
        elif "BOTTOMS" in mname:
            seen_imgs.add(img.name)
            recolor_garment(img, recipe["bottoms_hex"], "tint_dark")
        elif "SHOES" in mname:
            seen_imgs.add(img.name)
            recolor_garment(img, recipe["shoes_hex"], "tint_dark")

    fix_transparent_materials()

    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if arms:
        arm = arms[0]
        add_accessories(arm, recipe.get("accessories", []), recipe)

    conv.normalize_scale_and_ground(target_h)

    if arms:
        arm = arms[0]
        bone_map = conv.resolve_bone_map(arm)
        if bone_map:
            conv.bake_clip(arm, bone_map, "Idle", 16, conv.anim_idle)
            conv.bake_clip(arm, bone_map, "Walk", 16, conv.anim_walk)
            conv.bake_clip(arm, bone_map, "Talk", 16, conv.anim_talk)
            conv.bake_clip(arm, bone_map, "Punch1", 10, conv.anim_punch1)
            conv.bake_clip(arm, bone_map, "Stagger", 10, conv.anim_stagger)
        conv.reset_pose(arm)

    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_animations=True,
        export_nla_strips=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_apply=False,
    )
    print(f"CUSTOM_CAST_OK: {cid} -> {out_path} ({target_h:.2f}m)")

    if preview_dir:
        os.makedirs(preview_dir, exist_ok=True)
        scene = bpy.context.scene
        scene.render.engine = "BLENDER_EEVEE_NEXT"
        scene.world = bpy.data.worlds.new("PreviewW")
        scene.world.use_nodes = True
        bg = scene.world.node_tree.nodes.get("Background")
        if bg:
            bg.inputs[0].default_value = (0.93, 0.96, 0.98, 1.0)
            bg.inputs[1].default_value = 1.35
        scene.render.resolution_x = 360
        scene.render.resolution_y = 620
        cam_d = bpy.data.cameras.new("Cam")
        cam_d.lens = 52
        cam = bpy.data.objects.new("Cam", cam_d)
        scene.collection.objects.link(cam)
        cam.location = (0.0, -2.45, target_h * 0.54)
        cam.rotation_euler = (math.radians(90), 0.0, 0.0)
        scene.camera = cam
        scene.render.filepath = os.path.join(preview_dir, f"{cid}.png")
        bpy.ops.render.render(write_still=True)

    return out_path


def main() -> None:
    argv = sys.argv
    args = argv[argv.index("--") + 1 :] if "--" in argv else []
    only = ""
    if "--only" in args:
        idx = args.index("--only")
        if idx + 1 < len(args):
            only = args[idx + 1]
    preview_dir = ""
    if "--preview_dir" in args:
        idx = args.index("--preview_dir")
        if idx + 1 < len(args):
            preview_dir = args[idx + 1]

    specs_path = os.path.join(REPO_ROOT, "docs", "VRM_CHARACTER_SPECS.json")
    with open(specs_path, "r", encoding="utf-8") as f:
        specs = json.load(f).get("characters", {})

    targets = [only] if only else list(WAVE1_RECIPES.keys())
    for cid in targets:
        if cid not in WAVE1_RECIPES:
            raise SystemExit(f"Unknown recipe: {cid}")
        customize_character(cid, WAVE1_RECIPES[cid], specs, preview_dir)


if __name__ == "__main__":
    main()
