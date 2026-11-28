"""Export the café's curved oak and sage chair with four metal legs."""
from math import radians
from pathlib import Path

import bpy

OUTPUT = Path(__file__).resolve().parents[2] / "art" / "city" / "cafe_chair.glb"


def material(name, color, roughness, metalness=0.0):
    surface = bpy.data.materials.new(name)
    surface.use_nodes = True
    shader = surface.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metalness
    return surface


def finish(obj, name, surface, radius):
    obj.name = name
    obj.data.materials.append(surface)
    rounding = obj.modifiers.new("Rounded manufactured edges", "BEVEL")
    rounding.width = radius
    rounding.segments = 3
    bpy.ops.object.modifier_apply(modifier=rounding.name)
    weighted = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    bpy.ops.object.modifier_apply(modifier=weighted.name)
    return obj


def rounded_part(name, center, size, surface, radius, lean=0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=center)
    obj = bpy.context.object
    obj.dimensions = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.rotation_euler.x = radians(lean)
    return finish(obj, name, surface, radius)


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
oak = material("Smoked ash shell", (0.29, 0.188, 0.106), 0.56)
sage = material("Woven sage upholstery", (0.10, 0.24, 0.21), 0.88)
metal = material("Deep gray powdercoat", (0.034, 0.056, 0.054), 0.46, 0.22)

parts = [
    rounded_part("Seat pan", (0, -0.015, 0.425), (0.46, 0.47, 0.055), oak, 0.027),
    rounded_part("Seat pad", (0, -0.024, 0.467), (0.419, 0.405, 0.064), sage, 0.030),
    rounded_part("Backrest frame", (0, 0.232, 0.729), (0.45, 0.063, 0.24), oak, 0.029, -10),
    rounded_part("Backrest pad", (0, 0.190, 0.733), (0.398, 0.035, 0.188), sage, 0.017, -10),
]
for sign in (-1, 1):
    for depth in (-1, 1):
        leg = rounded_part("Splayed steel leg", (sign * 0.182, depth * 0.165, 0.215),
                           (0.038, 0.043, 0.424), metal, 0.009, 6 * depth)
        leg.rotation_euler.y = radians(-6 * sign)
        parts.append(leg)
    parts.append(rounded_part("Backrest upright", (sign * 0.172, 0.207, 0.562),
                              (0.034, 0.037, 0.327), metal, 0.009, -10))
    parts.append(rounded_part("Lower side stretcher", (sign * 0.183, 0, 0.134),
                              (0.023, 0.348, 0.029), metal, 0.006))

bpy.ops.object.select_all(action="DESELECT")
for part in parts:
    part.select_set(True)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
model = bpy.context.object
model.name = "CafeChair"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
model.data.calc_loop_triangles()
print(f"CAFE_CHAIR {len(model.data.loop_triangles)} triangles")
bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", use_selection=True)
