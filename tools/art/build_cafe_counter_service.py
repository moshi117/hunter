"""Build the cafe service counter props with Blender 4.5.

blender --background --factory-startup --python tools/art/build_cafe_counter_service.py
"""
from math import cos, pi, sin
from pathlib import Path

import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parents[2] / "art" / "city" / "cafe_counter_service.glb"


def material(name, color, roughness, metal=0.0, alpha=1.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    srgb = tuple(int(color[index:index + 2], 16) / 255.0 for index in (0, 2, 4))
    linear = tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in srgb)
    mat.diffuse_color = (*linear, alpha)
    shader.inputs["Base Color"].default_value = mat.diffuse_color
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Alpha"].default_value = alpha
    if alpha < 1.0:
        mat.surface_render_method = "BLENDED"
    return mat


def local(point):
    """Translate coordinates with Godot axes into Blender axes."""
    x, y, z = point
    return (x, -z, y)


def finish(obj, name, mat, bevel=0.0):
    obj.name = name
    obj.data.materials.append(mat)
    if bevel:
        corners = obj.modifiers.new("Rounded machined edges", "BEVEL")
        corners.width = bevel
        corners.segments = 2
        bpy.ops.object.modifier_apply(modifier=corners.name)
        normals = obj.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
        bpy.ops.object.modifier_apply(modifier=normals.name)
    return obj


def box(name, point, size, mat, bevel=0.006):
    bpy.ops.mesh.primitive_cube_add(size=1, location=local(point))
    obj = bpy.context.object
    w, h, d = size
    obj.dimensions = (w, d, h)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, name, mat, bevel)


def rod(name, start, end, radius, mat, segments=16):
    start = Vector(local(start))
    end = Vector(local(end))
    axis = end - start
    bpy.ops.mesh.primitive_cylinder_add(vertices=segments, radius=radius, depth=axis.length, location=(start + end) * 0.5)
    obj = bpy.context.object
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = axis.to_track_quat("Z", "Y")
    for polygon in obj.data.polygons:
        polygon.use_smooth = len(polygon.vertices) == 4
    return finish(obj, name, mat)


def mesh(name, points, faces, mat):
    data = bpy.data.meshes.new(name)
    data.from_pydata([local(point) for point in points], [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    obj.data.materials.append(mat)
    return obj


def lathe(name, x, z, profile, mat, divisions=24, flutes=0):
    vertices = []
    for height, radius in profile:
        for side in range(divisions):
            angle = side * 2 * pi / divisions
            r = radius * (1.0 + flutes * (0.045 if side % 2 == 0 else -0.045))
            vertices.append((x + r * cos(angle), height, z - r * sin(angle)))
    faces = []
    for ring in range(len(profile) - 1):
        for side in range(divisions):
            a = ring * divisions + side
            b = ring * divisions + (side + 1) % divisions
            faces.append((a, b, b + divisions, a + divisions))
    faces.extend([tuple(range(divisions - 1, -1, -1)), tuple(range(len(vertices) - divisions, len(vertices)))])
    obj = mesh(name, vertices, faces, mat)
    for polygon in obj.data.polygons:
        polygon.use_smooth = len(polygon.vertices) == 4
    return obj


def sphere(name, point, scale, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, location=local(point))
    obj = bpy.context.object
    obj.scale = local((scale[0], scale[1], -scale[2]))
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return finish(obj, name, mat)


def combine(parts, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.object
    obj.name = name
    obj.data.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj.data.calc_loop_triangles()
    print(f"{name}: {len(obj.data.loop_triangles)} triangles")
    return obj


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)

enamel = material("Muted sage powder coat", "77867a", 0.62, 0.12)
bronze = material("Satin warm bronze", "a18c71", 0.55, 0.42)
steel = material("Brushed stainless", "b4afa0", 0.46, 0.49)
shadow = material("Dark warm inset", "3e4944", 0.79)
rubber = material("Rubber feet and grips", "3b3b32", 0.84)
porcelain = material("Ivory fired porcelain", "e1d7c0", 0.57)
paper = material("Parchment liner", "d4c4a3", 0.86)
glass = material("Clear display glass", "d0e5df", 0.30, 0.0, 0.16)
crust = material("Baked pastry crumb", "bb834a", 0.88)
icing = material("Coffee glaze", "866b55", 0.64)
cream = material("Vanilla custard", "dec198", 0.77)
berry = material("Red fruit", "a75b52", 0.69)
leaf = material("Pistachio garnish", "84926a", 0.85)
coffee = material("Espresso surface", "5a3b2d", 0.49)

# 台面上表面对应根节点 y=0。西侧柜的前玻璃轻微后倾，正面朝向大厅。
case_x, case_z = -1.75, 0.03
case = [
    box("Display base, sage enamel", (case_x, 0.046, case_z), (1.54, 0.092, 0.675), enamel, 0.019),
    box("Display base sill", (case_x, 0.102, case_z), (1.49, 0.023, 0.627), steel, 0.006),
    box("Bronze toe kick", (case_x, 0.044, case_z + 0.331), (1.467, 0.027, 0.026), bronze),
    box("Rear glass head rail", (case_x, 0.517, case_z - 0.293), (1.53, 0.023, 0.039), bronze),
    box("Front glass head rail", (case_x, 0.517, case_z + 0.233), (1.53, 0.025, 0.033), bronze),
    box("Front lower glazing channel", (case_x, 0.107, case_z + 0.310), (1.52, 0.022, 0.023), bronze),
]
for sign in (-1, 1):
    side = case_x + sign * 0.751
    case.extend([
        rod("Front lean frame post", (side, 0.111, case_z + 0.310), (side, 0.517, case_z + 0.233), 0.012, bronze, 10),
        rod("Rear upright", (side, 0.11, case_z - 0.293), (side, 0.517, case_z - 0.293), 0.013, bronze, 10),
        box("Top side glazing channel", (side, 0.518, case_z - 0.03), (0.025, 0.020, 0.526), bronze),
        box("Back sliding glass pull", (case_x + sign * 0.08, 0.351, case_z - 0.305), (0.024, 0.075, 0.026), bronze),
    ])

quads = []
for points in (
    ((-0.744, 0.110, 0.309), (0.744, 0.110, 0.309), (0.744, 0.518, 0.234), (-0.744, 0.518, 0.234)),
    ((-0.744, 0.518, 0.234), (0.744, 0.518, 0.234), (0.744, 0.518, -0.293), (-0.744, 0.518, -0.293)),
    ((-0.744, 0.110, -0.293), (-0.744, 0.110, 0.309), (-0.744, 0.518, 0.234), (-0.744, 0.518, -0.293)),
    ((0.744, 0.110, 0.309), (0.744, 0.110, -0.293), (0.744, 0.518, -0.293), (0.744, 0.518, 0.234)),
    ((-0.744, 0.110, -0.293), (0.744, 0.110, -0.293), (0.744, 0.518, -0.293), (-0.744, 0.518, -0.293)),
):
    quads.append(mesh("Single sheet of display glass", [(case_x + x, y, case_z + z) for x, y, z in points], [(0, 1, 2, 3)], glass))

for x in (case_x - 0.46, case_x, case_x + 0.46):
    case.append(box("Rectangle serving tray", (x, 0.124, case_z + 0.005), (0.415, 0.021, 0.465), porcelain, 0.018))
    case.append(box("Tray liner", (x, 0.137, case_z + 0.005), (0.353, 0.004, 0.387), paper, 0.005))

for x, z in ((case_x - 0.56, case_z + 0.075), (case_x - 0.43, case_z - 0.075), (case_x - 0.32, case_z + 0.101)):
    case.append(lathe("Fluted tart shell", x, z, ((0.139, 0.044), (0.161, 0.054), (0.185, 0.061)), crust, 24, 1))
    case.append(lathe("Tart custard", x, z, ((0.181, 0.052), (0.191, 0.051)), cream))
    for dx, dz in ((-0.018, 0), (0.019, 0.007), (0, -0.019)):
        case.append(sphere("Berry topping", (x + dx, 0.198, z + dz), (0.014, 0.014, 0.014), berry))

for z in (case_z - 0.106, case_z + 0.017, case_z + 0.123):
    case.append(sphere("Choux pastry", (case_x, 0.169, z), (0.129, 0.035, 0.044), crust))
    case.append(sphere("Brushed éclairs glaze", (case_x, 0.190, z), (0.113, 0.020, 0.038), icing))
    for x in (case_x - 0.035, case_x + 0.032):
        case.append(box("Pistachio nib", (x, 0.208, z), (0.017, 0.007, 0.011), leaf, 0.003))

for x, z in ((case_x + 0.38, case_z + 0.053), (case_x + 0.57, case_z - 0.067)):
    for index, mat in enumerate((crust, cream, crust, cream, icing)):
        y = 0.140 + 0.021 * index
        corners = ((x - 0.053, z - 0.079), (x + 0.053, z - 0.079), (x + 0.021, z + 0.084))
        points = [(px, y + height, pz) for height in (0, 0.021) for px, pz in corners]
        case.append(mesh("Layer cake wedge", points, [(2, 1, 0), (3, 4, 5), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], mat))
    case.append(sphere("Cake berry", (x, 0.253, z - 0.04), (0.018, 0.015, 0.019), berry))

# 咖啡机前侧留出实际滴水盘深度，冲煮头下可见杯口。
machine_x, machine_z = 1.65, -0.03
machine = [
    box("Machine footplate", (machine_x, 0.042, machine_z), (0.758, 0.066, 0.475), rubber, 0.014),
    box("Machine back pressure housing", (machine_x, 0.255, machine_z - 0.106), (0.707, 0.405, 0.256), enamel, 0.033),
    box("Rounded espresso top", (machine_x, 0.456, machine_z - 0.019), (0.758, 0.104, 0.429), enamel, 0.033),
    box("Front control fascia", (machine_x, 0.430, machine_z + 0.172), (0.717, 0.077, 0.057), steel, 0.015),
    box("Rear warming plate", (machine_x, 0.503, machine_z - 0.056), (0.635, 0.023, 0.252), steel, 0.011),
    box("Drip tray shell", (machine_x, 0.083, machine_z + 0.066), (0.682, 0.057, 0.338), steel, 0.020),
    box("Drip tray recess", (machine_x, 0.112, machine_z + 0.075), (0.636, 0.007, 0.285), shadow, 0.005),
]
for x in (machine_x - 0.340, machine_x + 0.340):
    machine.extend([
        box("Espresso side pilaster", (x, 0.260, machine_z + 0.045), (0.057, 0.357, 0.307), enamel, 0.017),
        box("Removable lower side strip", (x, 0.124, machine_z + 0.074), (0.049, 0.030, 0.305), bronze, 0.008),
    ])
    for z in (machine_z - 0.175, machine_z + 0.172):
        machine.append(rod("Rubber isolator foot", (x, 0.0, z), (x, 0.023, z), 0.027, rubber, 12))
for index in range(12):
    x = machine_x + (index - 5.5) * 0.050
    machine.append(box("Drip tray grate rib", (x, 0.121, machine_z + 0.074), (0.016, 0.011, 0.252), steel, 0.003))
for x in (machine_x - 0.151, machine_x + 0.126):
    machine.extend([
        rod("Brew group outer skirt", (x, 0.325, machine_z + 0.097), (x, 0.398, machine_z + 0.097), 0.073, steel),
        rod("Brew group shadow ring", (x, 0.313, machine_z + 0.097), (x, 0.332, machine_z + 0.097), 0.068, shadow),
        rod("Filter basket", (x, 0.298, machine_z + 0.097), (x, 0.321, machine_z + 0.097), 0.053, bronze),
        rod("Filter handle collar", (x, 0.308, machine_z + 0.135), (x + 0.050, 0.306, machine_z + 0.184), 0.012, steel),
        rod("Espresso handle", (x + 0.041, 0.305, machine_z + 0.173), (x + 0.110, 0.296, machine_z + 0.221), 0.016, rubber),
    ])
    for dx in (-0.020, 0.020):
        machine.append(rod("Twin coffee outlet", (x, 0.301, machine_z + 0.097),
                           (x + dx, 0.282, machine_z + 0.102), 0.0075, steel, 12))
    for dx in (-0.032, 0.0, 0.032):
        machine.append(rod("Control button", (x + dx, 0.440, machine_z + 0.194),
                           (x + dx, 0.440, machine_z + 0.205), 0.010, bronze, 12))
gauge = machine_x + 0.271
machine.extend([
    rod("Pressure gauge bezel", (gauge, 0.439, machine_z + 0.195), (gauge, 0.439, machine_z + 0.206), 0.025, bronze),
    rod("Pressure gauge face", (gauge, 0.439, machine_z + 0.206), (gauge, 0.439, machine_z + 0.209), 0.019, porcelain),
    rod("Gauge needle", (gauge, 0.439, machine_z + 0.210), (gauge + 0.010, 0.452, machine_z + 0.210), 0.0022, shadow, 8),
    rod("Steam wand upper", (machine_x - 0.274, 0.394, machine_z + 0.135),
        (machine_x - 0.297, 0.267, machine_z + 0.167), 0.010, steel),
    rod("Steam wand tip", (machine_x - 0.297, 0.267, machine_z + 0.167),
        (machine_x - 0.257, 0.172, machine_z + 0.191), 0.009, steel),
])


def cup(x, y, z, filled=False):
    shell = lathe("Thick-rim espresso cup", x, z,
                  ((y, 0.032), (y + 0.009, 0.036), (y + 0.073, 0.051), (y + 0.079, 0.050),
                   (y + 0.079, 0.042), (y + 0.073, 0.042), (y + 0.014, 0.026)), porcelain)
    bpy.ops.mesh.primitive_torus_add(major_segments=16, minor_segments=8, location=local((x + 0.052, y + 0.042, z)),
                                    rotation=(pi / 2, 0, 0), major_radius=0.023, minor_radius=0.006)
    handle = finish(bpy.context.object, "Cup loop handle", porcelain)
    for polygon in handle.data.polygons:
        polygon.use_smooth = True
    result = [shell, handle]
    if filled:
        result.append(lathe("Espresso fill", x, z, ((y + 0.067, 0.039), (y + 0.069, 0.041)), coffee))
    return result


for x, z in ((0.96, 0.068), (1.12, -0.026)):
    machine.append(lathe("Espresso saucer", x, z, ((0.001, 0.046), (0.006, 0.067), (0.013, 0.074), (0.016, 0.065)), porcelain))
    machine.extend(cup(x, 0.014, z, x < 1.0))
machine.extend(cup(machine_x + 0.126, 0.127, machine_z + 0.097))

objects = (
    combine(case, "CafePastryCase"),
    combine(quads, "CafePastryGlass"),
    combine(machine, "CafeEspressoMachine"),
)
bpy.ops.object.select_all(action="DESELECT")
for obj in objects:
    obj.select_set(True)
bpy.ops.export_scene.gltf(filepath=str(OUT), export_format="GLB", use_selection=True)
