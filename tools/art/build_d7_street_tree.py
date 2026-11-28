"""Rebuild the D7 street tree and its cafe tree pit with Blender 4.5.

blender --background --factory-startup --python tools/art/build_d7_street_tree.py
"""
from math import cos, pi, sin, sqrt
from pathlib import Path
from random import Random

import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parents[2] / "art" / "city"
RANDOM = Random(72712)
UP = Vector((0, 0, 1))


def linear_color(hex_color):
    srgb = [int(hex_color[index:index + 2], 16) / 255 for index in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in srgb)


def surface(name, color, roughness=0.80, metallic=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    material.diffuse_color = (*linear_color(color), 1)
    shader.inputs["Base Color"].default_value = material.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return material


def mesh_object(name, vertices, faces, material):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def export(filename, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
        obj.data.calc_loop_triangles()
        print(f"{obj.name}: {len(obj.data.loop_triangles)} triangles")
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(filepath=str(OUT / filename), export_format="GLB", use_selection=True)


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)

bark = surface("D7StreetTreeBark", "665c4d")
leaf_material = surface("D7StreetTreeLeaves", "ffffff", 0.88)
leaf_color = leaf_material.node_tree.nodes.new("ShaderNodeVertexColor")
leaf_color.layer_name = "LeafTint"
leaf_shader = leaf_material.node_tree.nodes.get("Principled BSDF")
leaf_material.node_tree.links.new(leaf_color.outputs["Color"], leaf_shader.inputs["Base Color"])

# 主干与一级枝的节点按街面树形逐段安排，枝梢体量随高低分开。
trunk_paths = (
    (((0.00, 0.00, 0.025), 0.21), ((0.025, 0.01, 0.28), 0.143), ((0.052, 0.051, 1.35), 0.11),
     ((-0.045, 0.10, 2.44), 0.094), ((0.06, 0.16, 3.18), 0.059), ((0.22, 0.10, 3.99), 0.031),
     ((0.20, 0.08, 4.42), 0.008)),
    (((-0.02, 0.09, 2.23), 0.081), ((-0.37, 0.16, 2.77), 0.064), ((-0.75, 0.30, 3.21), 0.048),
     ((-1.27, 0.41, 3.59), 0.026), ((-1.53, 0.48, 3.78), 0.007)),
    (((-0.02, 0.05, 2.41), 0.080), ((0.42, -0.15, 2.83), 0.057), ((0.87, -0.30, 3.31), 0.039),
     ((1.40, -0.46, 3.62), 0.018), ((1.64, -0.52, 3.68), 0.006)),
    (((-0.03, 0.14, 2.58), 0.064), ((0.08, 0.57, 2.99), 0.046), ((0.22, 0.97, 3.49), 0.036),
     ((0.33, 1.29, 3.96), 0.020), ((0.44, 1.45, 4.11), 0.006)),
    (((-0.04, 0.08, 2.47), 0.072), ((-0.21, -0.38, 2.96), 0.052), ((-0.32, -0.85, 3.37), 0.035),
     ((-0.72, -1.24, 3.62), 0.019), ((-0.99, -1.46, 3.87), 0.006)),
)

# 每个叶簇含一根从既有枝干节点伸出的细枝。椭圆参数控制叶密度分布，保持轮廓开口。
crowns = (
    ((-0.75, 0.30, 3.21), (-1.43, 0.48, 3.82), (0.49, 0.38, 0.33)),
    ((-0.75, 0.30, 3.21), (-1.17, 0.87, 3.64), (0.46, 0.49, 0.28)),
    ((-0.75, 0.30, 3.21), (-1.06, 0.20, 4.14), (0.51, 0.36, 0.38)),
    ((-0.37, 0.16, 2.77), (-1.02, -0.34, 3.66), (0.48, 0.34, 0.25)),
    ((-0.37, 0.16, 2.77), (-0.64, 0.63, 3.39), (0.42, 0.46, 0.26)),
    ((0.87, -0.30, 3.31), (1.51, -0.48, 3.76), (0.51, 0.44, 0.32)),
    ((0.87, -0.30, 3.31), (1.14, -0.87, 3.62), (0.46, 0.43, 0.27)),
    ((0.87, -0.30, 3.31), (1.06, -0.20, 4.14), (0.51, 0.44, 0.37)),
    ((0.42, -0.15, 2.83), (0.80, 0.46, 3.51), (0.47, 0.36, 0.30)),
    ((0.22, 0.97, 3.49), (0.42, 1.40, 4.12), (0.46, 0.45, 0.32)),
    ((0.22, 0.97, 3.49), (-0.19, 1.24, 3.87), (0.47, 0.49, 0.32)),
    ((0.08, 0.57, 2.99), (0.80, 0.95, 3.80), (0.45, 0.48, 0.29)),
    ((0.06, 0.16, 3.18), (-0.45, 0.82, 4.34), (0.48, 0.40, 0.33)),
    ((-0.32, -0.85, 3.37), (-0.91, -1.38, 3.89), (0.43, 0.48, 0.30)),
    ((-0.32, -0.85, 3.37), (-0.82, -0.96, 4.23), (0.39, 0.37, 0.35)),
    ((-0.32, -0.85, 3.37), (0.02, -1.28, 3.58), (0.43, 0.47, 0.28)),
    ((0.06, 0.16, 3.18), (0.40, -0.85, 4.00), (0.50, 0.41, 0.34)),
    ((0.22, 0.10, 3.99), (0.25, 0.12, 4.54), (0.55, 0.43, 0.35)),
    ((0.22, 0.10, 3.99), (-0.37, -0.14, 4.54), (0.46, 0.43, 0.33)),
    ((0.22, 0.10, 3.99), (0.64, 0.12, 4.42), (0.40, 0.42, 0.31)),
)

wood_vertices = []
wood_faces = []


def add_tapered_branch(path, sides):
    start = len(wood_vertices)
    centers = [Vector(point) for point, _radius in path]
    for index, (center, (_, radius)) in enumerate(zip(centers, path)):
        axis = (centers[min(index + 1, len(path) - 1)] - centers[max(index - 1, 0)]).normalized()
        tangent = axis.cross(Vector((1, 0.17, 0))).normalized()
        bitangent = axis.cross(tangent)
        for side in range(sides):
            phase = 2 * pi * side / sides
            ridges = 1.0 + 0.065 * sin(side * 2.6 + index * 0.58)
            wood_vertices.append(center + (cos(phase) * tangent + sin(phase) * bitangent) * radius * ridges)
    for ring in range(len(path) - 1):
        for side in range(sides):
            a = start + ring * sides + side
            b = start + ring * sides + (side + 1) % sides
            wood_faces.append((a, b, b + sides, a + sides))
    wood_faces.append(tuple(range(start + sides - 1, start - 1, -1)))
    wood_faces.append(tuple(range(start + (len(path) - 1) * sides, start + len(path) * sides)))


for path in trunk_paths:
    add_tapered_branch(path, 9)
for origin, target, _spread in crowns:
    start = Vector(origin)
    tip = Vector(target)
    elbow = start.lerp(tip, 0.60) + Vector((0, 0, 0.032))
    add_tapered_branch(((start, 0.025), (elbow, 0.015), (tip, 0.005)), 6)
trunk = mesh_object("StreetTreeTrunk", wood_vertices, wood_faces, bark)
for face in trunk.data.polygons:
    face.use_smooth = True

leaf_vertices = []
leaf_faces = []
leaf_tints = []
leaf_normals = []
leaf_uvs = []
blade_anchors = []
palette = [linear_color(tint) for tint in ("3f6749", "4e7750", "5b8254", "6f925c", "83a366")]

for index, (_, position, spread) in enumerate(crowns):
    center = Vector(position)
    for _ in range(102):
        angle = RANDOM.uniform(0, 2 * pi)
        latitude = RANDOM.uniform(-1, 1)
        horizontal = sqrt(1 - latitude * latitude)
        radius = RANDOM.uniform(0.12, 1.0) ** (1.0 / 3.0)
        polar = Vector((horizontal * cos(angle), horizontal * sin(angle), latitude))
        anchor = center + Vector(tuple(polar[i] * spread[i] * radius for i in range(3)))
        blade_anchors.append(anchor)
        yaw = RANDOM.uniform(0, 2 * pi)
        direction = Vector((cos(yaw), sin(yaw), RANDOM.uniform(-0.55, 0.38))).normalized()
        lateral = UP.cross(direction).normalized()
        local_up = direction.cross(lateral)
        lateral = (lateral + local_up * RANDOM.uniform(-0.85, 0.85)).normalized()
        local_up = direction.cross(lateral)
        length = RANDOM.uniform(0.105, 0.238)
        width = length * RANDOM.uniform(0.22, 0.39)
        slot = len(leaf_vertices)
        leaf_vertices.extend((
            anchor - direction * length * 0.35,
            anchor + lateral * width + direction * length * 0.12,
            anchor + direction * length * 0.70 - local_up * length * 0.10,
            anchor - lateral * width + direction * length * 0.12,
            anchor + direction * length * 0.14 + local_up * length * 0.17,
        ))
        leaf_faces.extend(tuple(slot + vertex for vertex in face) for face in ((0, 4, 1), (1, 4, 2), (2, 4, 3), (3, 4, 0)))
        leaf_uvs.extend(((0.0, 0.5), (0.45, 1.0), (1.0, 0.5), (0.45, 0.0), (0.50, 0.5)))
        tone = min(4, max(0, int(2.2 + latitude * 1.15 + RANDOM.uniform(-1.28, 1.40) + (index % 3 - 1) * 0.20)))
        tint = palette[tone]
        leaf_tints.extend((*tuple(component * shade for component in tint), 1.0) for shade in (0.90, 0.96, 1.06, 0.98, 1.02))
        foliage_normal = (polar * 0.37 + local_up * 0.35 + UP * 0.55).normalized()
        leaf_normals.extend(foliage_normal for _ in range(5))

# 保留叶片尺寸和现有采样，把冠缘与邻叶分离的零散叶片剔除。
indices = []
faces = []
for index, anchor in enumerate(blade_anchors):
    old_slot = index * 5
    # 树冠最高处削去极少数突出的单片，避免沿街视角里只有一片叶越过冠线。
    if max(vertex.z for vertex in leaf_vertices[old_slot:old_slot + 5]) > 4.86:
        continue
    neighbors = 0
    for neighbor_index, neighbor in enumerate(blade_anchors):
        if index != neighbor_index and (anchor - neighbor).length_squared < 0.17 ** 2:
            neighbors += 1
            if neighbors == 2:
                break
    if neighbors == 2:
        new_slot = len(indices)
        indices.extend(range(old_slot, old_slot + 5))
        faces.extend(tuple(vertex - old_slot + new_slot for vertex in face)
                     for face in leaf_faces[index * 4:index * 4 + 4])

foliage = mesh_object("StreetTreeFoliage", [leaf_vertices[index] for index in indices], faces, leaf_material)
for face in foliage.data.polygons:
    face.use_smooth = True
foliage.data.normals_split_custom_set_from_vertices([leaf_normals[index] for index in indices])
colors = foliage.data.color_attributes.new(name="LeafTint", type="FLOAT_COLOR", domain="POINT")
for vertex, index in zip(colors.data, indices):
    vertex.color = leaf_tints[index]
uv = foliage.data.uv_layers.new(name="BladeCoordinates")
for loop in foliage.data.loops:
    uv.uv[loop.index].vector = leaf_uvs[indices[loop.vertex_index]]
export("d7_street_tree.glb", (trunk, foliage))


def box(name, location, dimensions, material, bevel, yaw=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.dimensions = dimensions
    obj.rotation_euler.z = yaw
    obj.data.materials.append(material)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    modifier = obj.modifiers.new("Rounded perimeter", "BEVEL")
    modifier.width = bevel
    modifier.segments = 2
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    return obj


stone = surface("D7 limestone curb", "a19f8d")
stone_edge = surface("D7 pale curb top", "b1ab94")
grate = surface("D7 charcoal cast grate", "4f5d54", 0.66, 0.14)
soil = surface("D7 permeable aggregate", "6d6551", 0.98)

pit = [box("Permeable fill", (0, 0, 0.064), (1.62, 1.67, 0.13), soil, 0.012)]
for x in (-0.84, 0.84):
    pit.append(box("Long curb", (x, 0, 0.077), (0.12, 1.85, 0.155), stone, 0.018))
    pit.append(box("Long curb coping", (x, 0, 0.159), (0.12, 1.85, 0.029), stone_edge, 0.009))
for y in (-0.865, 0.865):
    pit.append(box("Short curb", (0, y, 0.077), (1.55, 0.12, 0.155), stone, 0.018))
    pit.append(box("Short curb coping", (0, y, 0.159), (1.55, 0.12, 0.029), stone_edge, 0.009))
for index in range(24):
    phase = 2 * pi * index / 24
    outer = min(0.77 / max(abs(cos(phase)), 0.001), 0.79 / max(abs(sin(phase)), 0.001))
    inner = 0.26
    middle = (outer + inner) / 2.0
    pit.append(box("Radial drainage bar", (cos(phase) * middle, sin(phase) * middle, 0.137),
                   (outer - inner, 0.026, 0.043), grate, 0.004, phase))
for index in range(22):
    angle = RANDOM.uniform(0, 2 * pi)
    radius = RANDOM.uniform(0.18, 0.91)
    x, y = cos(angle) * radius, sin(angle) * radius
    if abs(x) < 0.75 and abs(y) < 0.76:
        pit.append(box("Aggregate fleck", (x, y, 0.129), (0.042, 0.035, 0.015), stone, 0.006, angle))

bpy.ops.object.select_all(action="DESELECT")
for piece in pit:
    piece.select_set(True)
bpy.context.view_layer.objects.active = pit[0]
bpy.ops.object.join()
pit_mesh = bpy.context.object
pit_mesh.name = "StreetTreePit"
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
export("d7_street_tree_pit.glb", (pit_mesh,))
