"""Build the Futsuka station shelter and its freestanding wayfinding sign.

blender --background --factory-startup --python tools/art/build_futsuka_station.py
"""
from math import atan
from pathlib import Path

import bpy


OUT = Path(__file__).resolve().parents[2] / "art" / "city"


def surface(name, hex_color, roughness, metallic=0.0, alpha=1.0, emission=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    srgb = tuple(int(hex_color[index:index + 2], 16) / 255.0 for index in (0, 2, 4))
    linear = tuple(value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4 for value in srgb)
    shader = material.node_tree.nodes.get("Principled BSDF")
    material.diffuse_color = (*linear, alpha)
    shader.inputs["Base Color"].default_value = material.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Alpha"].default_value = alpha
    if alpha < 1.0:
        material.surface_render_method = "BLENDED"
    if emission:
        shader.inputs["Emission Color"].default_value = (*linear, 1.0)
        shader.inputs["Emission Strength"].default_value = emission
    return material


def box(name, center, size, material, bevel=0.008, pitch=0.0):
    x, height, depth = center
    width, rise, span = size
    # 模型坐标采用 Godot 的 X / 高度 / 进深，便于和原有碰撞尺寸对齐。
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, -depth, height))
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = (width, span, rise)
    obj.rotation_euler.x = pitch
    obj.data.materials.append(material)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        rounding = obj.modifiers.new("Aluminium edge", "BEVEL")
        rounding.width = bevel
        rounding.segments = 2
        bpy.ops.object.modifier_apply(modifier=rounding.name)
        normals = obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
        bpy.ops.object.modifier_apply(modifier=normals.name)
    return obj


def export(parts, name, filename):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    mesh = bpy.context.object
    mesh.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh.data.calc_loop_triangles()
    print(f"{name} {len(mesh.data.loop_triangles)} triangles")
    bpy.ops.export_scene.gltf(filepath=str(OUT / filename), export_format="GLB", use_selection=True)


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)

aluminium = surface("Satin aluminium", "8b9c9c", 0.46, 0.33)
edge = surface("Deep blue-green powder coat", "395455", 0.59, 0.14)
gasket = surface("Charcoal EPDM", "2e3c3e", 0.84)
roof = surface("Seamed zinc roof", "758f90", 0.63, 0.22)
soffit = surface("Fibre cement soffit", "b2b7ac", 0.85)
glazing = surface("Blue-green laminated glass", "407582", 0.20, 0.08, 0.36)
frit = surface("Etched glass safety marks", "abbfb8", 0.78)
pavers = [surface("Flamed stone " + color, color, 0.94) for color in ("7b817b", "858981", "8b9087")]
bronze = surface("Ochre guidance strips", "aa8d58", 0.79)
wood = surface("Thermowood seating", "a47750", 0.66)
light = surface("Neutral white diffuser", "f0dfbe", 0.48, emission=0.62)
sign_face = surface("Deep teal vitreous enamel", "213e45", 0.58)
sign_icon = surface("Pale mint transit mark", "bad7cb", 0.59, emission=0.18)
paper = surface("Timetable face", "c1c8bb", 0.80)
ink = surface("Timetable printed rules", "61716d", 0.84)

# 屋顶后倾约 2%，明沟与立柱内侧的落水管相接。
pitch = -atan(0.022)
shelter = [
    box("Folded zinc roof", (0, 3.038, 0), (4.84, 0.058, 4.11), roof, 0.017, pitch),
    box("Recessed soffit", (0, 2.994, -0.01), (4.60, 0.039, 3.98), soffit, 0.010, pitch),
    box("Front fascia", (0, 3.048, 2.047), (4.84, 0.122, 0.090), edge),
    box("Front drip lip", (0, 3.007, 2.098), (4.78, 0.016, 0.030), aluminium, 0.004),
    box("Rear gutter floor", (0, 2.945, -2.002), (4.83, 0.041, 0.174), edge),
    box("Rear gutter outer lip", (0, 2.983, -2.086), (4.84, 0.092, 0.031), aluminium),
    box("Rear drainage spout", (2.17, 2.929, -1.78), (0.07, 0.066, 0.58), edge),
    box("Rear downpipe", (2.17, 1.46, -1.57), (0.059, 2.87, 0.057), edge),
    box("Slim front lintel", (0, 2.903, 1.52), (4.59, 0.086, 0.116), aluminium),
    box("Slim rear lintel", (0, 2.838, -1.48), (4.59, 0.082, 0.116), aluminium),
    box("Rear glazing base rail", (0, 0.15, -1.49), (4.55, 0.15, 0.11), edge),
    box("Rear glazing head rail", (0, 2.445, -1.49), (4.55, 0.084, 0.10), edge),
    box("Entrance sign cassette", (0, 2.77, 1.724), (1.38, 0.231, 0.075), sign_face, 0.018),
    box("Entrance sign upper ribbon", (0, 2.865, 1.764), (1.29, 0.015, 0.013), aluminium, 0.004),
]

for x in (-2.37, 2.37):
    shelter.append(box("Raked aluminium roof verge", (x, 3.023, 0), (0.08, 0.078, 4.11), aluminium, 0.009, pitch))
for x in (-1.70, -0.85, 0.0, 0.85, 1.70):
    shelter.append(box("Raised zinc standing seam", (x, 3.073, -0.015), (0.026, 0.019, 4.02), edge, 0.004, pitch))

for x in (-2.16, 2.16):
    for z, height in ((-1.49, 2.84), (1.52, 2.90)):
        shelter.extend([
            box("Twelve-centimetre aluminium post", (x, height / 2, z), (0.112, height, 0.127), aluminium),
            box("Post glazing channel", (x, height / 2, z + 0.059), (0.041, height - 0.12, 0.020), gasket, 0.003),
            box("Replaceable post shoe", (x, 0.114, z), (0.143, 0.22, 0.153), edge),
        ])

for x in (-1.48, 0, 1.48):
    shelter.extend([
        box("Folded linear light channel", (x, 2.932, 0.87), (1.18, 0.044, 0.108), edge),
        box("Recessed linear diffuser", (x, 2.909, 0.87), (1.07, 0.014, 0.069), light, 0.004),
    ])

for x in (-1.10, 0, 1.10):
    shelter.append(box("Rear glazing aluminium mullion", (x, 1.31, -1.49), (0.061, 2.31, 0.074), aluminium, 0.006))
for x in (-1.645, -0.55, 0.55, 1.645):
    shelter.append(box("Smoked laminated rear pane", (x, 1.32, -1.49), (1.05, 2.24, 0.016), glazing, 0.0))
    for dx in (-0.38, -0.23, -0.08, 0.08, 0.23, 0.38):
        shelter.append(box("Ceramic glass safety frit", (x + dx, 1.48, -1.474), (0.067, 0.022, 0.003), frit, 0.001))

# 低铺装边沿接近人行道高度。坐席后置，保持入口一侧开敞。
shelter.append(box("Dark perimeter bedding", (0, 0.006, -0.18), (4.61, 0.021, 3.49), gasket, 0.003))
for row in range(5):
    for col in range(7):
        shelter.append(box("Stone platform paver", ((col - 3) * 0.654, 0.019, -1.53 + row * 0.675), (0.643, 0.012, 0.663), pavers[(row + 2 * col) % 3], 0.004))
for x in (-0.45, -0.15, 0.15, 0.45):
    shelter.append(box("Guidance inset", (x, 0.028, 0.925), (0.051, 0.007, 0.433), bronze, 0.002))
for x in (-1.22, 0, 1.22):
    shelter.append(box("Seat pedestal", (x, 0.245, -1.16), (0.073, 0.43, 0.13), edge))
    shelter.append(box("Seat end stamping", (x, 0.442, -1.055), (0.94, 0.051, 0.46), aluminium))
    for z in (-1.225, -1.107, -0.989, -0.871):
        shelter.append(box("Rounded seat slat", (x, 0.474, z), (0.94, 0.038, 0.105), wood, 0.010))
    for height in (0.66, 0.775):
        shelter.append(box("Seat back slat", (x, height, -1.348), (0.94, 0.094, 0.047), wood, 0.010))
    for offset in (-0.345, 0.345):
        shelter.append(box("Seat back support", (x + offset, 0.60, -1.375), (0.046, 0.404, 0.049), edge))

export(shelter, "FutsukaStationShelter", "futsuka_station_shelter.glb")

# Godot 保留站名、罗马字及 M 标识，GLB 提供对应的搪瓷底板。
sign = [
    box("Pylon enamel body", (0, 1.42, 0), (1.09, 2.84, 0.23), sign_face, 0.035),
    box("Pylon stone foot", (0, 0.105, 0), (1.15, 0.21, 0.30), gasket, 0.031),
    box("Transit badge", (0, 2.39, 0.132), (0.92, 0.61, 0.029), sign_icon, 0.017),
    box("Timetable case rim", (0, 0.89, 0.135), (0.87, 0.94, 0.052), aluminium, 0.018),
    box("Timetable sheet", (0, 0.89, 0.165), (0.79, 0.855, 0.012), paper, 0.011),
    box("Timetable colour header", (0, 1.235, 0.173), (0.69, 0.108, 0.008), sign_face, 0.005),
]
for x in (-0.508, 0.508):
    sign.append(box("Pylon aluminium edge", (x, 1.50, 0.111), (0.038, 2.52, 0.029), aluminium, 0.004))
for row in range(5):
    for x, width in ((-0.23, 0.19), (0.133, 0.36 - 0.047 * (row % 3))):
        sign.append(box("Timetable row", (x, 1.112 - row * 0.12, 0.173), (width, 0.013, 0.006), ink, 0.002))

export(sign, "FutsukaStationPylon", "futsuka_station_pylon.glb")
