"""Build the original D7 cafe transom from the checked-in orthographic layout.

blender --background --factory-startup --python tools/art/build_cafe_entry_trim.py
"""
from pathlib import Path

import bpy

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "art" / "city" / "cafe_entry_trim.glb"


def ceramic(name, rgb, metallic=0.0, roughness=0.65):
    result = bpy.data.materials.new(name)
    result.diffuse_color = (*rgb, 1.0)
    result.use_nodes = True
    bsdf = result.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    return result


def finish(mesh_object, material, bevel):
    mesh_object.data.materials.append(material)
    bpy.context.view_layer.objects.active = mesh_object
    rounding = mesh_object.modifiers.new("Milled edge", "BEVEL")
    rounding.width = bevel
    rounding.segments = 2
    bpy.ops.object.modifier_apply(modifier=rounding.name)
    weighted = mesh_object.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
    weighted.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=weighted.name)
    return mesh_object


def box(name, location, size, material, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, material, bevel)


def hood(name, x_min, x_max, material):
    # The elevation uses X/Z. The right-side projection slopes out by 0.60 m.
    profile = ((0.025, 3.28), (-0.58, 3.08), (-0.58, 3.015), (0.025, 3.215))
    points = [(x, y, z) for x in (x_min, x_max) for y, z in profile]
    faces = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(points, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.uv.cube_project(cube_size=1.0, correct_aspect=True, scale_to_bounds=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    return finish(obj, material, 0.008)


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)

wood = ceramic("Cafe stained walnut", (0.134, 0.074, 0.044), roughness=0.76)
sage = ceramic("Cafe sage enamel", (0.059, 0.168, 0.145), metallic=0.12)
jade = ceramic("Cafe dark copper", (0.056, 0.115, 0.102), metallic=0.32)
sand = ceramic("Cafe cream awning seams", (0.66, 0.53, 0.37), roughness=0.78)
brass = ceramic("Cafe brushed brass", (0.52, 0.33, 0.14), metallic=0.53)
glass = ceramic("Cafe warm diffuser", (0.77, 0.55, 0.30), roughness=0.52)
glass_shader = glass.node_tree.nodes.get("Principled BSDF")
glass_shader.inputs["Emission Color"].default_value = (0.62, 0.38, 0.16, 1.0)
glass_shader.inputs["Emission Strength"].default_value = 0.42

parts = [
    box("Transom frame", (0, -0.16, 2.925), (3.14, 0.18, 0.56), wood, 0.027),
    box("Lettering panel", (0, -0.258, 2.935), (2.82, 0.033, 0.368), sage, 0.012),
    box("Portal nose", (0, -0.155, 2.624), (3.24, 0.27, 0.075), jade, 0.012),
    box("Awning valance", (0, -0.584, 3.06), (3.26, 0.055, 0.13), jade, 0.012),
    box("Awning valance piping", (0, -0.617, 3.025), (3.18, 0.014, 0.021), sand, 0.004),
    box("Shadow seam", (0, 0.012, 3.267), (3.20, 0.078, 0.074), jade, 0.014),
    hood("Continuous fabric cover", -1.61, 1.61, sage),
]
for x in (-1.28, -0.64, 0.0, 0.64, 1.28):
    parts.append(hood("Awning sewn rib", x - 0.012, x + 0.012, sand))
for x in (-1.40, 1.40):
    parts.append(box("Brass plaque corner", (x, -0.283, 2.935), (0.06, 0.024, 0.10), brass, 0.008))
    parts.append(box("Doorway lamp housing", (x * 0.74, -0.237, 2.588), (0.25, 0.21, 0.055), brass, 0.012))
    parts.append(box("Doorway lamp diffuser", (x * 0.74, -0.237, 2.555), (0.17, 0.15, 0.023), glass, 0.007))
for z in (2.762, 3.107):
    parts.append(box("Enamel edge inlay", (0, -0.28, z), (2.58, 0.013, 0.013), brass, 0.003))

# 保留材质槽、UV 与倒角法线，合成一道可直接复用的门楣模块。
bpy.ops.object.select_all(action="DESELECT")
for part in parts:
    part.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
finished = bpy.context.object
finished.name = "CafeEntryTrim"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
finished.data.calc_loop_triangles()
print(f"CAFE_ENTRY_TRIM {len(finished.data.loop_triangles)} triangles")
OUT.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", use_selection=True)
