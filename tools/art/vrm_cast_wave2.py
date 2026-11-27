"""Wave 2 outfit baking across the VRoid cast templates."""

import bpy
import numpy as np
from mathutils import Vector


WAVE2 = "art/vrm_textures/wave2"
VESTS = {"yomikawa_aiho", "tessou_tsuzuri"}
COATS = {
    **dict.fromkeys(("aihara", "tsukuyomi_komoe", "heaven_canceller", "kihara_gensei"),
                    "doctor_coat_diffuse.png"),
    **dict.fromkeys(("kakine_teitoku", "musujime_awaki", "measure_heart", "seike_taroumaru"),
                    "school_dark_coat_diffuse.png"),
    "index_librorum": "index_habit_diffuse.png",
}
IRISES = {
    "kakine_teitoku": "iris_kakine_amber.png",
    "index_librorum": "iris_index_emerald.png",
    "sogiita_gunha": "iris_gunha_steely.png",
    "kinuhata_saiai": "iris_kinuhata_olive.png",
    "last_order": "iris_last_order_amber.png",
}
TATTOO = "kihara_amata"
AFFECTED = set(COATS) | VESTS | set(IRISES) | {TATTOO}


def tops(obj, polygons=False):
    slots = {i for i, m in enumerate(obj.data.materials) if m and "TOPS" in m.name.upper()}
    if polygons:
        return [p for p in obj.data.polygons if p.material_index in slots]
    return slots


def add_high_neck_coat(conv, donor_path, arm, *, outer_layer=False, flare_hem=False):
    """Fit the B shell to an A avatar in rest pose, keeping the target skeleton."""
    original = set(bpy.data.objects)
    conv.import_avatar(str(donor_path))
    imported = set(bpy.data.objects) - original
    source_arm = next(o for o in imported if o.type == "ARMATURE")
    source = next(o for o in imported if o.type == "MESH" and tops(o))
    faces = tops(source, polygons=True)
    indices = sorted({v for f in faces for v in f.vertices})
    remap = {v: i for i, v in enumerate(indices)}
    source_bones = source_arm.data.bones
    target_bones = arm.data.bones
    fallback = next(b for b in target_bones if b.name.lower().endswith("_hips"))
    hips = arm.matrix_world @ fallback.head_local
    bone_map = {}
    for group in source.vertex_groups:
        old = source_bones.get(group.name)
        cursor = old
        while cursor is not None and cursor.name not in target_bones:
            cursor = cursor.parent
        new = target_bones.get(cursor.name) if cursor else fallback
        matrix = (
            arm.matrix_world @ new.matrix_local @
            (source_arm.matrix_world @ cursor.matrix_local).inverted()
        ) if cursor else arm.matrix_world @ source_arm.matrix_world.inverted()
        bone_map[group.index] = (new.name, matrix)

    coords, weights = [], []
    for old_idx in indices:
        v = source.data.vertices[old_idx]
        pos = source.matrix_world @ v.co
        weighted = Vector()
        vertex_weights = {}
        for group in v.groups:
            name, transform = bone_map[group.group]
            weighted += (transform @ pos) * group.weight
            vertex_weights[name] = vertex_weights.get(name, 0.0) + group.weight
        total = sum(vertex_weights.values())
        fitted = weighted / total if total else pos
        if outer_layer:
            fitted += (source.matrix_world.to_3x3() @ v.normal).normalized() * 0.026
            fitted.x = hips.x + (fitted.x - hips.x) * 1.11
            fitted.y = hips.y + (fitted.y - hips.y) * 1.20
        if flare_hem:
            # Leave clearance for the receiving avatar's trouser legs in the baked stride.
            flare = 1.0 + 0.27 * min(max((hips.z - fitted.z) / 0.55, 0.0), 1.0)
            fitted.x = hips.x + (fitted.x - hips.x) * flare
            fitted.y = hips.y + (fitted.y - hips.y) * flare
        coords.append(fitted)
        weights.append(vertex_weights or {fallback.name: 1.0})

    mesh = bpy.data.meshes.new("HighNeckCoat")
    mesh.from_pydata(coords, [], [[remap[v] for v in f.vertices] for f in faces])
    mesh.update()
    uv = mesh.uv_layers.new()
    source_uv = source.data.uv_layers.active
    for old, new in zip(faces, mesh.polygons):
        new.use_smooth = old.use_smooth
        for i, j in zip(old.loop_indices, new.loop_indices):
            uv.data[j].uv = source_uv.data[i].uv

    material = source.data.materials[faces[0].material_index].copy()
    material.name = "Wave2_HighNeckCoat"
    mesh.materials.append(material)
    obj = bpy.data.objects.new("Wave2_HighNeckCoat", mesh)
    bpy.context.collection.objects.link(obj)
    groups = {}
    for name in sorted({n for weight in weights for n in weight}):
        groups[name] = obj.vertex_groups.new(name=name)
    for index, weight in enumerate(weights):
        total = sum(weight.values())
        for name, value in weight.items():
            groups[name].add([index], value / total, "REPLACE")
    modifier = obj.modifiers.new("Armature", "ARMATURE")
    modifier.object = arm
    world = obj.matrix_world.copy()
    obj.parent = arm
    obj.matrix_world = world

    for temporary in imported:
        bpy.data.objects.remove(temporary, do_unlink=True)
    return material


def put_coat_texture(material, image):
    """The B/C garment and the transferred shell share the High Neck atlas."""
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    diffuse = nodes.new("ShaderNodeTexImage")
    diffuse.image = image
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.inputs["Roughness"].default_value = 0.88
    shader.inputs["Specular IOR Level"].default_value = 0.10
    alpha_cutout = nodes.new("ShaderNodeMath")
    alpha_cutout.operation = "GREATER_THAN"
    alpha_cutout.inputs[1].default_value = 0.42
    output = nodes.new("ShaderNodeOutputMaterial")
    material.node_tree.links.new(diffuse.outputs["Color"], shader.inputs["Base Color"])
    material.node_tree.links.new(diffuse.outputs["Alpha"], alpha_cutout.inputs[0])
    material.node_tree.links.new(alpha_cutout.outputs[0], shader.inputs["Alpha"])
    material.node_tree.links.new(shader.outputs["BSDF"], output.inputs["Surface"])
    material.blend_method = "CLIP"
    material.alpha_threshold = 0.42


def bake_vest(src):
    """Project the T-shirt atlas onto the separate High Neck shell."""
    width = height = 1024
    # Blender's loaded pixel arrays are bottom-up. Atlas authoring coordinates are top-down.
    source = src[::-1]
    sw, sh = source.shape[1], source.shape[0]
    u_left, u_right, top, hem, body_left, body_right = .372, .628, .207, .61, .195, .805
    u = (np.arange(width) + .5) / width
    v = (np.arange(height) + .5) / height
    torso = (u >= body_left) & (u <= body_right)
    front = (u >= u_left) & (u <= u_right)
    y = .094 + (v-top) / (hem-top) * .320
    x = np.interp(u, [body_left, u_left, u_right, body_right], [.5, .245, .755, .5])
    iy = ((y[:, None] + np.where(front, 0.0, .5)) * sh).astype(int)
    ix = (x*sw).astype(int)
    paint = source[np.clip(iy, 0, sh-1), np.clip(ix, 0, sw-1)]
    paint[..., 3] *= torso[None, :] * ((v >= top) & (v <= hem))[:, None]
    image = bpy.data.images.new("Wave2 Anti-Skill vest", width=width, height=height, alpha=True)
    image.pixels.foreach_set(np.ascontiguousarray(paint[::-1]).ravel())
    image.pack()
    return image
