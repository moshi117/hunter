"""Build the family restaurant's visual facade and menu stand as one GLB.

blender --background --factory-startup --python tools/art/build_cafe_street_facade.py
"""
from math import radians
from pathlib import Path

import bpy


OUT = Path(__file__).resolve().parents[2] / "art" / "city" / "cafe_street_facade.glb"


def surface(name, color, roughness, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    rgb = tuple(int(color[index:index + 2], 16) / 255.0 for index in (0, 2, 4))
    linear = tuple(value / 12.92 if value < 0.04045 else ((value + 0.055) / 1.055) ** 2.4 for value in rgb)
    mat.diffuse_color = (*linear, 1.0)
    bsdf.inputs["Base Color"].default_value = mat.diffuse_color
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def box(name, x, z, depth, width, height, thickness, material, edge=0.012, tilt=0.0):
    # Blender 的负 Y 为导出后的 Godot 正 Z，朝向街道。
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, -depth, z))
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = (width, thickness, height)
    obj.rotation_euler.x = radians(tilt)
    obj.data.materials.append(material)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bevel = obj.modifiers.new("Soft edge", "BEVEL")
    bevel.width = edge
    bevel.segments = 2
    bevel.harden_normals = True
    bpy.ops.object.modifier_apply(modifier=bevel.name)
    normals = obj.modifiers.new("Corner normals", "WEIGHTED_NORMAL")
    normals.keep_sharp = True
    bpy.ops.object.modifier_apply(modifier=normals.name)
    return obj


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)

stone = surface("Warm limestone", "c7b9a3", 0.81)
plaster = surface("Cream mineral render", "e7d8c0", 0.85)
clay = surface("Fired clay cladding", "aa715a", 0.72)
joint = surface("Clay recessed joints", "895e51", 0.82)
metal = surface("Dark pine enamel", "294b46", 0.49, 0.18)
bronze = surface("Bronze edge trim", "b58f5f", 0.45, 0.37)
deep = surface("Recess shadow", "3b4b47", 0.77)
glass = surface("Blue-gray glazing", "64848b", 0.19, 0.27)
glass_light = surface("Pale corner glazing", "819da1", 0.24, 0.22)
paper = surface("Menu paper", "d9c5a1", 0.83)

# 底层玻璃窗景由 Godot 装入；这里保留玻璃前方的真实窗框与门两侧的石墩。
for x in (-5.32, -2.70, 2.70, 5.32):
    box("Dark window recess", x, 1.46, 0.10, 2.37, 2.44, 0.16, deep)
    for offset in (-1.17, 1.17):
        box("Ground-floor jamb", x + offset, 1.46, 0.238, 0.12, 2.43, 0.20, metal)
    for shift in (-0.37, 0.55):
        box("Ground-floor mullion", x + shift, 1.47, 0.241, 0.034, 2.23, 0.077, metal, 0.006)
    for height in (0.29, 2.63):
        box("Ground-floor window rail", x, height, 0.238, 2.34, 0.10, 0.20, metal)
    box("Low horizontal glazing bar", x, 0.88, 0.258, 2.25, 0.037, 0.074, metal, 0.006)
    box("Sill coping", x, 0.208, 0.238, 2.46, 0.09, 0.42, stone)

for x in (-6.75, -4.01, -1.39, 1.39, 4.01, 6.75):
    box("Ground-floor masonry pier", x, 1.48, 0.111, 0.23, 2.91, 0.28, clay)
    box("Limestone pier foot", x, 0.24, 0.154, 0.28, 0.46, 0.34, stone)

for x in (-4.24, 4.24):
    box("Side canopy soffit", x, 2.87, 0.34, 5.08, 0.12, 0.72, stone)
    box("Side canopy pine fascia", x, 2.955, 0.68, 5.08, 0.16, 0.07, metal)
    box("Bronze drip edge", x, 2.89, 0.724, 5.06, 0.022, 0.024, bronze, 0.005)
    for offset in (-1.31, 1.31):
        box("Canopy soffit panel", x + offset, 2.804, 0.41, 2.46, 0.018, 0.40, plaster, 0.004)

# 以一组跨层的凸窗、较窄的石框窗与中间的赤陶竖带打断整齐的格窗。
box("Tall projecting bay backdrop", -3.86, 5.63, 0.25, 4.79, 4.99, 0.48, joint)
box("Bay crown", -3.86, 8.17, 0.30, 4.98, 0.20, 0.64, stone)
box("Bay sill", -3.86, 3.21, 0.32, 4.99, 0.23, 0.70, stone)
for x in (-6.16, -1.56):
    box("Deep projecting bay edge", x, 5.69, 0.35, 0.19, 4.78, 0.70, clay)
for floor in (4.54, 6.96):
    for x, width, mat in ((-5.46, 1.08, glass_light), (-3.88, 1.94, glass), (-2.26, 1.02, glass_light)):
        box("Deep bronze casement", x, floor, 0.49, width + 0.13, 1.99, 0.17, metal)
        box("Projecting bay glass", x, floor + 0.03, 0.584, width, 1.80, 0.032, mat, 0.005)
    box("Projecting bay horizontal sash", -3.86, floor + 0.54, 0.614, 4.44, 0.040, 0.048, metal, 0.006)
box("Clay bay spandrel", -3.86, 5.77, 0.51, 4.42, 0.35, 0.18, clay)
box("Upper bay string course", -3.86, 5.56, 0.62, 4.52, 0.082, 0.18, stone)

box("Central terracotta reveal", 0.15, 5.75, 0.047, 1.95, 4.92, 0.105, joint)
for index in range(12):
    box("Terracotta vertical rib", -0.73 + index * 0.16, 5.75, 0.127, 0.108, 4.90, 0.13, clay, 0.008)

box("Pearl plaster panel", 3.73, 5.69, 0.046, 4.70, 4.86, 0.10, plaster)
for x, floor, width, height in ((3.78, 4.40, 3.77, 1.59), (2.84, 6.90, 1.75, 1.93), (5.05, 6.90, 1.16, 1.93)):
    for sign in (-1, 1):
        box("Deep limestone jamb", x + sign * (width / 2.0 + 0.065), floor, 0.159, 0.13, height, 0.31, stone)
        box("Deep limestone rail", x, floor + sign * (height / 2.0 + 0.065), 0.159, width + 0.26, 0.13, 0.31, stone)
    box("Dark casement setback", x, floor, 0.12, width + 0.012, height + 0.012, 0.038, metal)
    box("Pale casement glass", x, floor + 0.013, 0.152, width - 0.12, height - 0.13, 0.022, glass_light, 0.005)
    box("Casement mullion", x + width * 0.12, floor, 0.172, 0.055, height - 0.06, 0.064, metal, 0.008)
    box("Limestone sill", x, floor - height / 2.0 - 0.13, 0.245, width + 0.35, 0.11, 0.46, stone)
box("Outer limestone stack", 6.56, 5.70, 0.12, 0.49, 5.20, 0.28, stone)
box("Street-facing cornice", 0, 8.50, 0.15, 13.81, 0.19, 0.44, stone)
box("Cornice underside trim", 0, 8.377, 0.10, 13.79, 0.067, 0.32, plaster)

# 菜单板沿用门侧小件的占地，前后支腿留空。
menu_x = -1.75
for x in (menu_x - 0.234, menu_x + 0.234):
    box("Menu front leg", x, 0.50, 0.91, 0.038, 1.00, 0.043, metal, 0.008, -9.0)
    box("Menu rear leg", x, 0.50, 0.75, 0.038, 1.00, 0.043, metal, 0.008, 9.0)
box("Menu enamel frame", menu_x, 0.61, 0.90, 0.50, 0.65, 0.076, metal, 0.015, -9.0)
box("Menu card", menu_x, 0.60, 0.948, 0.422, 0.554, 0.024, paper, 0.012, -9.0)
for z, width in ((0.76, 0.24), (0.65, 0.30), (0.59, 0.26), (0.52, 0.30), (0.46, 0.21)):
    box("Printed menu rule", menu_x - 0.025, z, 0.963 - (z - 0.60) * 0.158, width, 0.014, 0.009, deep, 0.003, -9.0)

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.join()
facade = bpy.context.object
facade.name = "CafeStreetFacade"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
facade.data.calc_loop_triangles()
print(f"CAFE_STREET_FACADE {len(facade.data.loop_triangles)} triangles")
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", use_selection=True)
