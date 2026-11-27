"""Generate customized Toaru 3D cast GLBs from official CC0 VRoid bases + GPT textures.

Usage:
  blender --background --python-exit-code 1 --python tools/art/customize_vrm_cast.py -- [--wave 1|2|3|all] [--only <id>] [--preview_dir <dir>]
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
import vrm_cast_hair as hair  # noqa: E402
import vrm_cast_wave2 as wave2  # noqa: E402

TPL_DEMO = "art/vrm_source/templates/VRM1_Constraint_Twist_Sample.vrm"
TPL_A = "art/vrm_source/templates/AvatarSample_A.vrm"
TPL_B = "art/vrm_source/templates/AvatarSample_B.vrm"
TPL_C = "art/vrm_source/templates/AvatarSample_C.vrm"

GPT_IRIS_FILES = {
    "misaka_mikoto": "art/vrm_textures/eyes/iris_misaka_brown.png",
    "shokuhou_misaki": "art/vrm_textures/eyes/iris_shokuhou_star.png",
    "accelerator": "art/vrm_textures/eyes/iris_accelerator_red.png",
    "saten_ruiko": "art/vrm_textures/eyes/iris_saten_teal.png",
    "frenda_seivelun": "art/vrm_textures/eyes/iris_frenda_emerald.png",
    "mugino_shizuri": "art/vrm_textures/eyes/iris_mugino_amber.png",
    **{cid: f"{wave2.WAVE2}/eyes/{file}" for cid, file in wave2.IRISES.items()},
}

UNIFORM_PALETTES = {
    "tokiwadai_summer": ("#ede4cf", "tokiwadai_jacket", "#343b4a", "#45332b"),
    "sakugawa_sailor": ("#f4f6fa", "uiharu_cardigan", "#25314d", "#3c322f"),
    "judgment_blazer": ("#eaedf4", "uiharu_cardigan", "#283244", "#3a302c"),
    "highschool_boy": ("#2b3240", "touma_jacket", "#22252e", "#c8cdd6"),
    "item_casual": ("#282b36", "mugino_coat", "#20232d", "#1c1e26"),
    "dark_side_coat": ("#222630", "mugino_coat", "#1d2028", "#1a1c22"),
    "scavenger_casual": ("#302b36", "mugino_coat", "#22202a", "#1c1b22"),
    "anti_skill_vest": ("#2c4252", "touma_jacket", "#232a36", "#1e2228"),
    "doctor_coat": ("#f2f5f8", "tint_white", "#2d3440", "#3a3e46"),
    "maika_maid": ("#8f2836", "tokiwadai_jacket", "#2a2026", "#2c2426"),
    "index_habit": ("#f6f7fa", "tint_white", "#eef0f5", "#e2d6b8"),
}

CHARACTER_OVERRIDES = {
    "misaka_mikoto": {
        "template": TPL_DEMO,
        "tops_hex": "#ede4cf",
        "tops_mode": "tokiwadai_tee",
        "bottoms_hex": "#343b4a",
        "shoes_hex": "#45332b",
        "accessories": ["gekota_clip"],
    },
    "shirai_kuroko": {
        "template": TPL_B,
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "tops_hex": "#ede4cf",
        "tops_mode": "tokiwadai_jacket",
        "bottoms_hex": "#343b4a",
        "shoes_hex": "#45332b",
        "accessories": [],
    },
    "shokuhou_misaki": {
        "template": TPL_B,
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "tops_hex": "#efe8d6",
        "tops_mode": "tokiwadai_jacket",
        "bottoms_hex": "#303645",
        "shoes_hex": "#3f2e28",
        "accessories": ["shokuhou_star_clip"],
    },
    "saten_ruiko": {
        "template": TPL_DEMO,
        "tops_hex": "#f5f7fb",
        "tops_mode": "sakugawa_tee",
        "bottoms_hex": "#25314d",
        "shoes_hex": "#3c322f",
        "accessories": ["plum_blossom"],
    },
    "uiharu_kazari": {
        "template": TPL_A,
        "tops_hex": "#eef1f7",
        "tops_mode": "uiharu_cardigan",
        "bottoms_hex": "#25314d",
        "shoes_hex": "#3d312d",
        "accessories": ["flower_crown"],
    },
    "kamijou_touma": {
        "template": TPL_C,
        "tops_hex": "#2b3240",
        "tops_mode": "touma_jacket",
        "bottoms_hex": "#22252e",
        "shoes_hex": "#c8cdd6",
        "accessories": ["cheek_bandaid"],
    },
    "accelerator": {
        "template": TPL_C,
        "tops_hex": "#23262e",
        "tops_mode": "accel_chevron",
        "bottoms_hex": "#2a2d34",
        "shoes_hex": "#1c1e24",
        "accessories": ["choker_electrode"],
    },
    "mugino_shizuri": {
        "template": TPL_B,
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "tops_hex": "#242730",
        "tops_mode": "mugino_coat",
        "bottoms_hex": "#1e2028",
        "shoes_hex": "#181a20",
        "accessories": [],
    },
    "frenda_seivelun": {
        "template": TPL_B,
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "tops_hex": "#f2f4f8",
        "tops_mode": "tokiwadai_jacket",
        "bottoms_hex": "#2a3142",
        "shoes_hex": "#f0f2f6",
        "accessories": ["beret_white"],
    },
    "kinuhata_saiai": {
        "template": TPL_A,
        "tops_hex": "#dfd4c3",
        "tops_mode": "uiharu_cardigan",
        "bottoms_hex": "#343740",
        "shoes_hex": "#4a3932",
        "accessories": ["beret_beige"],
    },
    "takitsubo_rikou": {
        "template": TPL_A,
        "tops_hex": "#f0b8c8",
        "tops_mode": "uiharu_cardigan",
        "bottoms_hex": "#3e424c",
        "shoes_hex": "#453a38",
        "accessories": [],
    },
    "last_order": {
        "template": TPL_A,
        "tops_hex": "#6bc2d9",
        "tops_mode": "uiharu_cardigan",
        "bottoms_hex": "#f4f6fa",
        "shoes_hex": "#5a423a",
        "accessories": ["ahoge"],
    },
    "index_librorum": {
        "template": TPL_A,
        "tops_hex": "#f7f8fc",
        "tops_mode": "tint_white",
        "bottoms_hex": "#eef1f6",
        "shoes_hex": "#e2d6b8",
        "accessories": [],
    },
    "sogiita_gunha": {
        "template": TPL_C,
        "tops_hex": "#a82d38",
        "tops_mode": "touma_jacket",
        "bottoms_hex": "#252932",
        "shoes_hex": "#8c694a",
        "accessories": ["headband_white"],
    },
    "yomikawa_aiho": {
        "template": TPL_B,
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "tops_hex": "#2d6152",
        "tops_mode": "tokiwadai_jacket",
        "bottoms_hex": "#242c36",
        "shoes_hex": "#2a2d33",
        "accessories": ["glasses"],
    },
    "konori_mii": {
        "template": TPL_B,
        "strip_materials": ["HAIR_06", "HAIR_05"],
        "tops_hex": "#eaedf4",
        "tops_mode": "tokiwadai_jacket",
        "bottoms_hex": "#262e3e",
        "shoes_hex": "#3c302c",
        "accessories": ["glasses"],
    },
    "tessou_tsuzuri": {
        "template": TPL_A,
        "tops_hex": "#f0c8d2",
        "tops_mode": "uiharu_cardigan",
        "bottoms_hex": "#273342",
        "shoes_hex": "#34363c",
        "accessories": ["glasses"],
    },
    "tsuchimikado_motoharu": {
        "template": TPL_C,
        "tops_hex": "#4a7eb0",
        "tops_mode": "touma_jacket",
        "bottoms_hex": "#282c36",
        "shoes_hex": "#d4d8e0",
        "accessories": ["sunglasses"],
    },
    "iizumi_rita": {
        "template": TPL_A,
        "tops_hex": "#343642",
        "tops_mode": "uiharu_cardigan",
        "bottoms_hex": "#262832",
        "shoes_hex": "#22232b",
        "accessories": ["medical_mask"],
    },
    "yakumaru_itsuki": {
        "template": TPL_A,
        "tops_hex": "#2f3442",
        "tops_mode": "uiharu_cardigan",
        "bottoms_hex": "#232630",
        "shoes_hex": "#1e2028",
        "accessories": ["respirator_mask"],
    },
    "baba_yoshio": {
        "template": TPL_C,
        "tops_hex": "#525866",
        "tops_mode": "touma_jacket",
        "bottoms_hex": "#2c303a",
        "shoes_hex": "#343840",
        "accessories": ["glasses"],
    },
    "professor_member": {
        "template": TPL_C,
        "tops_hex": "#5e4a3c",
        "tops_mode": "mugino_coat",
        "bottoms_hex": "#2a2726",
        "shoes_hex": "#221e1c",
        "accessories": ["glasses"],
    },
}


def build_recipe(cid: str, spec: dict) -> dict:
    body_type = spec.get("body_type", "school_girl")
    uniform_set = spec.get("uniform_set", "tokiwadai_summer")
    base_top, top_mode, base_bot, base_shoe = UNIFORM_PALETTES.get(
        uniform_set, ("#e8eaef", "tint_light", "#2c3240", "#343030")
    )
    if body_type in ("teen_boy", "adult_male"):
        template = TPL_C
        strip_mats = []
        if uniform_set in ("doctor_coat", "anti_skill_vest"):
            top_mode = "touma_jacket"
    elif body_type == "petite_girl":
        template = TPL_A
        strip_mats = []
    elif body_type == "tall_woman":
        template = TPL_B
        strip_mats = ["HAIR_06", "HAIR_05"]
    else:
        if uniform_set in ("tokiwadai_summer", "sakugawa_sailor"):
            template = TPL_DEMO
            top_mode = "tokiwadai_tee" if uniform_set == "tokiwadai_summer" else "sakugawa_tee"
            strip_mats = []
        elif uniform_set in ("doctor_coat", "anti_skill_vest", "judgment_blazer", "maika_maid"):
            template = TPL_A
            strip_mats = []
        else:
            template = TPL_B
            strip_mats = ["HAIR_06", "HAIR_05"]

    recipe = {
        "template": template,
        "strip_materials": strip_mats,
        "hair_hex": spec.get("hair_hex", "#4a4448"),
        "eye_hex": spec.get("eye_hex", "#555058"),
        "tops_hex": base_top,
        "tops_mode": top_mode,
        "bottoms_hex": base_bot,
        "shoes_hex": base_shoe,
        "uniform_set": uniform_set,
        "accessories": [],
    }
    ov = CHARACTER_OVERRIDES.get(cid)
    if ov:
        recipe.update(ov)
    return recipe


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


def load_resized_rgba(png_rel_path: str, target_w: int, target_h: int):
    abs_path = os.path.join(REPO_ROOT, png_rel_path)
    if not os.path.exists(abs_path):
        return None
    tmp = bpy.data.images.load(abs_path, check_existing=False)
    if tmp.size[0] != target_w or tmp.size[1] != target_h:
        tmp.scale(target_w, target_h)
    arr = np.array(tmp.pixels[:], dtype=np.float32).reshape((target_h, target_w, 4))
    bpy.data.images.remove(tmp)
    return arr


def apply_gpt_iris(img, png_rel_path: str) -> bool:
    w, h = int(img.size[0]), int(img.size[1])
    arr = load_resized_rgba(png_rel_path, w, h)
    if arr is None:
        return False
    img.pixels[:] = arr.ravel().tolist()
    img.pack()
    return True


def composite_png_over(img, png_rel_path: str) -> bool:
    w, h = int(img.size[0]), int(img.size[1])
    overlay = load_resized_rgba(png_rel_path, w, h)
    if overlay is None:
        return False
    base = np.array(img.pixels[:], dtype=np.float32).reshape((h, w, 4))
    a = overlay[:, :, 3:4]
    out_rgb = base[:, :, :3] * (1.0 - a) + overlay[:, :, :3] * a
    base[:, :, :3] = np.clip(out_rgb, 0.0, 1.0)
    img.pixels[:] = base.ravel().tolist()
    img.pack()
    return True


def stamp_tokiwadai_crest(img) -> None:
    src_path = os.path.join(REPO_ROOT, "art/vrm_textures/uniforms/tokiwadai_vest_diffuse.png")
    if not os.path.exists(src_path):
        return
    src = bpy.data.images.load(src_path, check_existing=False)
    sw, sh = int(src.size[0]), int(src.size[1])
    sarr = np.array(src.pixels[:], dtype=np.float32).reshape((sh, sw, 4))
    bpy.data.images.remove(src)
    # Crest sits near UV (0.618, 0.535) in tokiwadai_vest_diffuse.png
    cx, cy = int(sw * 0.618), int(sh * 0.535)
    rx, ry = int(sw * 0.032), int(sh * 0.025)
    crest = sarr[max(0, cy - ry) : min(sh, cy + ry), max(0, cx - rx) : min(sw, cx + rx), :]

    w, h = int(img.size[0]), int(img.size[1])
    base = np.array(img.pixels[:], dtype=np.float32).reshape((h, w, 4))
    ch, cw = crest.shape[0], crest.shape[1]
    th, tw = max(12, int(h * 0.024)), max(16, int(w * 0.032))
    ys_idx = np.linspace(0, ch - 1, th).astype(np.int32)
    xs_idx = np.linspace(0, cw - 1, tw).astype(np.int32)
    resized_crest = crest[ys_idx[:, None], xs_idx[None, :], :]
    # Demo Tops_01 wearer's left chest is around u=0.455, v=0.775
    tx0 = int(w * 0.455) - tw // 2
    ty0 = int(h * 0.775) - th // 2
    sub = base[ty0 : ty0 + th, tx0 : tx0 + tw, :3]
    alpha = resized_crest[:, :, 3:4]
    base[ty0 : ty0 + th, tx0 : tx0 + tw, :3] = np.clip(sub * (1.0 - alpha) + resized_crest[:, :, :3] * alpha, 0.0, 1.0)
    img.pixels[:] = base.ravel().tolist()
    img.pack()


def recolor_hair_or_brow(img, target_hex: str) -> None:
    tr, tg, tb = hex_to_rgb(target_hex)
    t_lum = 0.299 * tr + 0.587 * tg + 0.114 * tb
    arr = np.array(img.pixels[:], dtype=np.float32).reshape((-1, 4))
    rgb = arr[:, :3]
    alpha = arr[:, 3]
    mask = alpha > 0.02
    if not np.any(mask):
        return
    lum = 0.299 * rgb[:, 0] + 0.587 * rgb[:, 1] + 0.114 * rgb[:, 2]
    ref = float(np.median(lum[mask]))
    if t_lum > 0.72:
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
        w, h = img.size[0], img.size[1]
        arr2 = arr.reshape((h, w, 4))
        lum2 = lum.reshape((h, w))
        shade = np.clip(lum2 / max(float(np.median(lum[mask])), 0.25), 0.45, 1.25)
        light_area = lum2 > 0.36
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
        u_px = xs / float(w)
        v_px = ys / float(h)
        du = np.abs(u_px - 0.50)
        v_collar = (v_px > 0.77 + du * 1.15) & (v_px < 0.895) & (du < 0.115)
        v_trim = (np.abs(v_px - (0.77 + du * 1.15)) < 0.008) & (du < 0.115)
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
        if mode == "sakugawa_tee":
            composite_png_over(img, "art/vrm_textures/uniforms/sakugawa_sailor_collar.png")
        else:
            stamp_tokiwadai_crest(img)
        return

    if mode in ("tint_light", "tint_white"):
        shade = np.clip(lum / max(float(np.percentile(lum[mask], 85)), 0.5), 0.45, 1.08)
        new_rgb = np.stack([shade * tr, shade * tg, shade * tb], axis=1)
    elif mode == "uiharu_cardigan":
        light = lum > 0.40
        shade_l = np.clip(lum / 0.78, 0.55, 1.15)
        shade_d = np.clip(lum / 0.16, 0.45, 1.25)
        l_rgb = np.stack([shade_l * tr, shade_l * tg, shade_l * tb], axis=1)
        d_rgb = np.stack([shade_d * 0.18, shade_d * 0.25, shade_d * 0.38], axis=1)
        new_rgb = np.where(light[:, None], l_rgb, d_rgb)
    elif mode == "tokiwadai_jacket":
        light = lum > 0.45
        shade_l = np.clip(lum / 0.75, 0.65, 1.12)
        med_dark = float(np.median(lum[mask & ~light])) if np.any(mask & ~light) else 0.18
        shade_d = np.clip(lum / max(med_dark, 0.15), 0.55, 1.2)
        l_rgb = np.stack([shade_l * 0.96, shade_l * 0.97, shade_l * 0.99], axis=1)
        d_rgb = np.stack([shade_d * tr, shade_d * tg, shade_d * tb], axis=1)
        new_rgb = np.where(light[:, None], l_rgb, d_rgb)
    elif mode == "touma_jacket":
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
        if mat.use_nodes and mat.node_tree:
            for node in mat.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    for inp in node.inputs:
                        if inp.name == "Specular IOR Level":
                            inp.default_value = 0.08
                        elif inp.name == "Roughness":
                            inp.default_value = 0.82


def downscale_oversized_images(max_dim: int = 1024) -> None:
    for img in bpy.data.images:
        w, h = int(img.size[0]), int(img.size[1])
        if w <= 0 or h <= 0:
            continue
        m = max(w, h)
        if m > max_dim:
            scale = float(max_dim) / float(m)
            nw = max(64, int(round(w * scale)))
            nh = max(64, int(round(h * scale)))
            img.scale(nw, nh)
            img.pack()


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

    for acc in acc_list:
        if acc == "choker_electrode" and n_name:
            add_cylinder_prop("ChokerRing", n_head + Vector((0, 0.005, 0.025)), (0.068, 0.072, 0.032), (0, 0, 0), "#eef2f8", arm, n_name, 20)
            add_box_prop("ChokerCap", n_head + Vector((-0.062, -0.02, 0.025)), (0.024, 0.034, 0.038), (0, 0, 0), "#d0d6e0", arm, n_name)
            add_box_prop("ChokerLED", n_head + Vector((0.0, -0.066, 0.025)), (0.016, 0.010, 0.012), (0, 0, 0), "#35d49f", arm, n_name)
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
        elif acc in ("beret_white", "beret_beige") and h_name:
            bcol = "#f4f5f8" if acc == "beret_white" else "#d9ccb6"
            add_cylinder_prop("BeretCap", h_head + Vector((0.02, 0.01, 0.215)), (0.145, 0.145, 0.045), (0.12, -0.18, 0), bcol, arm, h_name, 18)
            add_cylinder_prop("BeretStem", h_head + Vector((0.03, 0.015, 0.242)), (0.012, 0.012, 0.022), (0, 0, 0), "#3c4252", arm, h_name, 8)
        elif acc == "headband_white" and h_name:
            add_cylinder_prop("Headband", h_head + Vector((0, 0.005, 0.138)), (0.115, 0.122, 0.030), (0, 0, 0), "#f7f8fa", arm, h_name, 20)
        elif acc == "ahoge" and h_name:
            add_cone_prop("Ahoge", h_head + Vector((0.0, -0.01, 0.24)), (0.012, 0.012, 0.09), (0.25, 0.3, 0), recipe["hair_hex"], arm, h_name)
        elif acc in ("glasses", "sunglasses") and h_name:
            col = "#1a1d24" if acc == "sunglasses" else "#483a38"
            add_box_prop("LensL", h_head + Vector((-0.034, -0.106, 0.090)), (0.034, 0.008, 0.022), (0, 0, 0), col, arm, h_name)
            add_box_prop("LensR", h_head + Vector((0.034, -0.106, 0.090)), (0.034, 0.008, 0.022), (0, 0, 0), col, arm, h_name)
            add_box_prop("Bridge", h_head + Vector((0.0, -0.106, 0.093)), (0.026, 0.006, 0.006), (0, 0, 0), col, arm, h_name)
        elif acc in ("medical_mask", "respirator_mask") and h_name:
            mcol = "#f4f6f9" if acc == "medical_mask" else "#2e3440"
            add_box_prop("MaskFront", h_head + Vector((0.0, -0.104, 0.036)), (0.078, 0.024, 0.048), (0.08, 0, 0), mcol, arm, h_name)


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

    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    coat_name = wave2.COATS.get(cid)
    coat_path = os.path.join(REPO_ROOT, wave2.WAVE2, "uniforms", coat_name) if coat_name else None
    coat_image = bpy.data.images.load(coat_path, check_existing=False) if coat_path else None
    transferred_coat = None
    if coat_path and recipe["template"] == TPL_A:
        strip_materials_from_meshes(["TOPS"])
        transferred_coat = wave2.add_high_neck_coat(
            conv, os.path.join(REPO_ROOT, TPL_B), arms[0],
            flare_hem=coat_name != "school_dark_coat_diffuse.png",
        )
        wave2.put_coat_texture(transferred_coat, coat_image)
    if cid in wave2.VESTS:
        transferred_coat = wave2.add_high_neck_coat(
            conv, os.path.join(REPO_ROOT, TPL_B), arms[0], outer_layer=True,
        )
        vest_src = load_resized_rgba(f"{wave2.WAVE2}/uniforms/anti_skill_vest_diffuse.png", 1024, 1024)
        wave2.put_coat_texture(transferred_coat, wave2.bake_vest(vest_src))

    seen_imgs = set()
    gpt_iris_path = GPT_IRIS_FILES.get(cid, "")
    use_tokiwadai_pleats = recipe.get("uniform_set") == "tokiwadai_summer"

    for mat in bpy.data.materials:
        img = gather_image_for_mat(mat)
        if mat == transferred_coat or img is None or img.name in seen_imgs or not mat.users:
            continue
        mname = mat.name.upper()
        if "HAIR" in mname or "BROW" in mname:
            seen_imgs.add(img.name)
            recolor_hair_or_brow(img, recipe["hair_hex"])
        elif "EYEIRIS" in mname:
            seen_imgs.add(img.name)
            if not (gpt_iris_path and apply_gpt_iris(img, gpt_iris_path)):
                recolor_iris(img, recipe["eye_hex"])
        elif "TOPS" in mname:
            seen_imgs.add(img.name)
            if coat_path and transferred_coat is None:
                wave2.put_coat_texture(mat, coat_image)
            else:
                recolor_garment(img, recipe["tops_hex"], recipe.get("tops_mode", "tint_light"))
        elif cid == wave2.TATTOO and "FACE_00_SKIN" in mname:
            seen_imgs.add(img.name)
            composite_png_over(img, f"{wave2.WAVE2}/face_marks/kihara_amata_tattoo_overlay.png")
        elif "BOTTOMS" in mname:
            seen_imgs.add(img.name)
            if use_tokiwadai_pleats and composite_png_over(img, "art/vrm_textures/uniforms/tokiwadai_skirt_pleats.png"):
                pass
            else:
                recolor_garment(img, recipe["bottoms_hex"], "tint_dark")
        elif "SHOES" in mname:
            seen_imgs.add(img.name)
            recolor_garment(img, recipe["shoes_hex"], "tint_dark")

    fix_transparent_materials()
    downscale_oversized_images(1024)

    arms = [o for o in bpy.data.objects if o.type == "ARMATURE"]
    if arms:
        arm = arms[0]
        hair.polish(cid, arm, attach_mesh_to_bone)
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
    wave_filter = "all"
    if "--wave" in args:
        idx = args.index("--wave")
        if idx + 1 < len(args):
            wave_filter = args[idx + 1]
    preview_dir = ""
    if "--preview_dir" in args:
        idx = args.index("--preview_dir")
        if idx + 1 < len(args):
            preview_dir = args[idx + 1]

    specs_path = os.path.join(REPO_ROOT, "docs", "VRM_CHARACTER_SPECS.json")
    with open(specs_path, "r", encoding="utf-8") as f:
        specs = json.load(f).get("characters", {})

    # Exclude kuse_ritsu because player model uses kuse_character.gd / kuse_ritsu_refined.glb
    bond_ids = [cid for cid in specs.keys() if cid != "kuse_ritsu"]
    if only:
        targets = [only]
    elif "--wave2-textures" in args:
        targets = sorted(wave2.AFFECTED.intersection(bond_ids))
    elif "--polish-hair" in args:
        targets = hair.HAIR_CAST
    elif wave_filter in ("1", "2", "3"):
        w = int(wave_filter)
        targets = [cid for cid in bond_ids if int(specs[cid].get("wave", 2)) == w]
    else:
        targets = bond_ids

    for cid in targets:
        if cid not in specs:
            raise SystemExit(f"Unknown character: {cid}")
        recipe = build_recipe(cid, specs[cid])
        customize_character(cid, recipe, specs, preview_dir)


if __name__ == "__main__":
    main()
