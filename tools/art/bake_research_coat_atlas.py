"""Bake non-directional seam, lapel and pocket occlusion into one garment atlas."""

import bpy


ATLAS_SIZE = 2048
CONTACT_DISTANCE = .035


def bake_coat_contact_atlas(pieces, output_path):
    scene = bpy.context.scene
    bpy.ops.object.select_all(action="DESELECT")
    for piece in pieces:
        piece.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    # 单独排布白衣部件的 UV，避开原制服、发饰和脸部贴图。
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.21, island_margin=.004)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(margin_method="FRACTION", margin=.006)
    bpy.ops.object.mode_set(mode="OBJECT")

    atlas = bpy.data.images.new("Firefly research coat / contact color",
                                width=ATLAS_SIZE, height=ATLAS_SIZE, alpha=False)
    atlas.colorspace_settings.name = "sRGB"
    surfaces = []
    for material in {mat for piece in pieces for mat in piece.data.materials if mat is not None}:
        nodes = material.node_tree.nodes
        links = material.node_tree.links
        shader = next(node for node in nodes if node.type == "BSDF_PRINCIPLED")
        output = next(node for node in nodes if node.type == "OUTPUT_MATERIAL")
        color = tuple(shader.inputs["Base Color"].default_value)
        source = nodes.new("ShaderNodeTexImage")
        source.image = atlas
        nodes.active = source
        occlusion = nodes.new("ShaderNodeAmbientOcclusion")
        occlusion.samples = 12
        occlusion.inputs["Distance"].default_value = CONTACT_DISTANCE
        tint = nodes.new("ShaderNodeMixRGB")
        tint.inputs[1].default_value = (*(channel * .70 for channel in color[:3]), 1.0)
        tint.inputs[2].default_value = color
        links.new(occlusion.outputs["AO"], tint.inputs["Fac"])
        emission = nodes.new("ShaderNodeEmission")
        links.new(tint.outputs["Color"], emission.inputs["Color"])
        links.new(emission.outputs["Emission"], output.inputs["Surface"])
        surfaces.append((nodes, links, shader, output, source, (occlusion, tint, emission)))

    scene.render.engine = "CYCLES"
    scene.cycles.samples = 12
    bpy.ops.object.bake(type="EMIT", margin=8, use_clear=True)
    atlas.filepath_raw = str(output_path)
    atlas.file_format = "PNG"
    atlas.save()
    atlas.pack()

    for nodes, links, shader, output, source, intermediates in surfaces:
        for node in intermediates:
            nodes.remove(node)
        links.new(shader.outputs["BSDF"], output.inputs["Surface"])
        links.new(source.outputs["Color"], shader.inputs["Base Color"])
        shader.inputs["Base Color"].default_value = (1, 1, 1, 1)
    print(f"RESEARCH_COAT_ATLAS_OK size={ATLAS_SIZE} radius={CONTACT_DISTANCE}")
