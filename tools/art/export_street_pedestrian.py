"""Make a single-draw pedestrian from the existing rigged student GLB in Blender 4.5.

blender -b --python tools/art/export_street_pedestrian.py -- art/characters/shiramine_shiori_refined.glb art/characters/street_pedestrian.glb
"""

import sys
from pathlib import Path

import bpy


BODY = {
    'Face', 'Ears', 'Neck', 'Hair_foundation', 'Sleeve_R', 'Sleeve_L', 'Hands',
    'Arms', 'Legs', 'V-neck vest', 'Blouse', 'Pleated skirt', 'Safety shorts',
    'Folded socks', 'Loafer sole', 'Loafer upper', 'Neckerchief',
}
PALETTE = {
    'Hair_Main': (0.145, 0.080, 0.059, 1.0),
    'Uniform_Vest': (0.27, 0.35, 0.42, 1.0),
    'Uniform_Skirt': (0.063, 0.088, 0.149, 1.0),
    'Uniform_Neckerchief': (0.12, 0.30, 0.30, 1.0),
}


def export(source: Path, target: Path) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(source))
    armature = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
    for track in list(armature.animation_data.nla_tracks):
        if track.name not in {'Walk', 'Idle'}:
            armature.animation_data.nla_tracks.remove(track)

    pieces = []
    for model in list(bpy.context.scene.objects):
        if model.type != 'MESH':
            continue
        if model.name not in BODY:
            bpy.data.objects.remove(model, do_unlink=True)
            continue
        bpy.ops.object.select_all(action='DESELECT')
        model.select_set(True)
        bpy.context.view_layer.objects.active = model
        reduce = model.modifiers.new('Ambient triangle budget', 'DECIMATE')
        reduce.ratio = 0.20 if model.name in {'Face', 'Hair_foundation'} else 0.32
        model.modifiers.move(len(model.modifiers) - 1, 0)
        bpy.ops.object.modifier_apply(modifier=reduce.name)
        colors = model.data.color_attributes.new(name='StreetTint', type='BYTE_COLOR', domain='CORNER')
        for poly in model.data.polygons:
            mat = model.data.materials[poly.material_index]
            color = PALETTE.get(mat.name, tuple(mat.diffuse_color))
            if mat.name.startswith('Skin'):
                color = (0.74, 0.48, 0.35, 1.0)
            for index in poly.loop_indices:
                colors.data[index].color = color
        pieces.append(model)

    bpy.ops.object.select_all(action='DESELECT')
    for model in pieces:
        model.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    model = bpy.context.object
    model.name = 'StreetPedestrian'
    model.data.name = 'StreetPedestrian'
    model.data.materials.clear()
    mat = bpy.data.materials.new('Street_Pigment')
    mat.use_nodes = True
    mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'].default_value = (1, 1, 1, 1)
    vertex = mat.node_tree.nodes.new('ShaderNodeVertexColor')
    vertex.layer_name = 'StreetTint'
    mat.node_tree.links.new(vertex.outputs['Color'], mat.node_tree.nodes.get('Principled BSDF').inputs['Base Color'])
    model.data.materials.append(mat)
    for polygon in model.data.polygons:
        polygon.material_index = 0
    armature.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(target), export_format='GLB', use_selection=True,
                              export_animation_mode='NLA_TRACKS', export_skins=True, export_morph=False)


if __name__ == '__main__':
    original, destination = map(Path, sys.argv[sys.argv.index('--') + 1:])
    export(original, destination)
