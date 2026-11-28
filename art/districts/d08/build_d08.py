"""Build the District 08 architecture from the authored profiles below.

Run Blender with --background --python art/districts/d08/build_d08.py.
Coordinates are metres, with each entrance facing Blender -Y (Godot +Z).
"""
from pathlib import Path

import bpy


OUTPUT = Path(__file__).resolve().parent
PALETTE = {
    "chalk": (0.78, 0.67, 0.53),
    "plaster": (0.92, 0.80, 0.65),
    "tile": (0.24, 0.35, 0.40),
    "roof_shadow": (0.12, 0.20, 0.24),
    "timber": (0.29, 0.16, 0.092),
    "brick": (0.54, 0.30, 0.22),
    "metal": (0.19, 0.28, 0.31),
    "porcelain": (0.85, 0.85, 0.76),
    "body_blue": (0.51, 0.64, 0.68),
    "glass": (0.16, 0.30, 0.38),
    "reflection": (0.32, 0.48, 0.52),
    "paper_light": (0.88, 0.67, 0.39),
    "mint": (0.21, 0.40, 0.35),
    "rust": (0.47, 0.17, 0.11),
}
MATERIALS = {}


class Architecture:
    def __init__(self):
        self.vertices = []
        self.faces = []
        self.slots = []

    def prism(self, profile, depth, center_y, material):
        # The profile is clockwise when viewed from the street.
        half = depth * 0.5
        left = len(self.vertices)
        count = len(profile)
        for y in (center_y - half, center_y + half):
            self.vertices.extend((x, y, z) for x, z in profile)
        self.faces += [tuple(left + i for i in range(count)),
                       tuple(left + count + i for i in reversed(range(count)))]
        for i in range(count):
            next_i = (i + 1) % count
            self.faces.append((left + next_i, left + i, left + i + count, left + next_i + count))
        self.slots.extend([material] * (count + 2))

    def box(self, x, y, z, w, d, h, material):
        left, right = x - w * 0.5, x + w * 0.5
        bottom, top = z - h * 0.5, z + h * 0.5
        self.prism([(left, bottom), (right, bottom), (right, top), (left, top)], d, y, material)

    def glazing(self, x, y, z, width, height, pane="glass"):
        self.box(x, y, z, width + 0.17, 0.15, height + 0.14, "metal")
        self.box(x, y - 0.086, z, width, 0.018, height, pane)
        self.box(x, y - 0.101, z, 0.038, 0.070, height, "metal")
        self.box(x, y - 0.101, z - height * 0.12, width, 0.07, 0.043, "metal")
        if pane == "glass":
            self.box(x + width * 0.16, y - 0.104, z + height * 0.17,
                     width * 0.30, 0.02, height * 0.54, "reflection")

    def export(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        mesh.update()
        used = {slot: index for index, slot in enumerate(dict.fromkeys(self.slots))}
        for material in used:
            mesh.materials.append(MATERIALS[material])
        for polygon, slot in zip(mesh.polygons, self.slots):
            polygon.material_index = used[slot]
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        bevel = obj.modifiers.new("Architectural chamfer", "BEVEL")
        bevel.width = 0.035
        bevel.segments = 1
        bevel.limit_method = "ANGLE"
        bevel.angle_limit = 0.32
        bpy.ops.export_scene.gltf(filepath=str(OUTPUT / f"{name}.glb"), export_format="GLB",
                                 use_selection=True, export_apply=True)
        bpy.data.objects.remove(obj, do_unlink=True)


def old_shop(ceiling, accent, front_width=9.2):
    a = Architecture()
    wall = front_width * 0.5
    street = -3.4
    a.box(0, 0, 0.20, front_width, 6.8, 0.40, "brick")
    a.box(0, 0, (ceiling + 0.4) * 0.5, front_width, 6.8, ceiling - 0.4, "plaster")
    a.prism([(-wall, ceiling), (wall, ceiling), (0, ceiling + 1.24)], 6.8, 0.0, "plaster")
    roof = wall + 0.48
    a.prism([(-roof, ceiling + 0.06), (0, ceiling + 1.41),
             (roof, ceiling + 0.06), (roof, ceiling + 0.27),
             (0, ceiling + 1.61), (-roof, ceiling + 0.27)], 7.65, 0.0, "tile")
    for x in (-wall + 0.31, 0.0, wall - 0.31):
        a.box(x, street - 0.085, 1.56, 0.22, 0.24, 2.68, "timber")
    for z in (0.42, 2.95, ceiling - 0.25):
        a.box(0, street - 0.112, z, front_width, 0.26, 0.19, "timber")
    a.box(0, street - 1.02, 2.77, front_width + 0.4, 1.91, 0.16, accent)
    a.box(0, street - 1.96, 2.66, front_width + 0.4, 0.14, 0.15, accent)
    for x in (-wall + 0.7, wall - 0.7):
        a.box(x, street - 1.88, 2.47, 0.095, 0.10, 0.38, "metal")
        a.box(x, street - 1.88, 2.30, 0.24, 0.24, 0.23, "paper_light")
    a.glazing(-wall * 0.50, street - 0.025, 1.57, front_width * 0.36, 1.76, "paper_light")
    a.glazing(wall * 0.45, street - 0.025, 1.48, front_width * 0.27, 2.12)
    for x in (-wall * 0.55, wall * 0.55):
        a.glazing(x, street - 0.025, ceiling - 0.91, front_width * 0.30, 0.98)
        a.box(x, street - 0.24, ceiling - 1.43, front_width * 0.35, 0.36, 0.11, "chalk")
    a.box(0, street - 0.27, 3.38, front_width * 0.48, 0.13, 0.56, "timber")
    a.box(0, street - 0.35, 3.38, front_width * 0.45, 0.057, 0.45, accent)
    return a


def apartment(width, depth, floors, accent):
    a = Architecture()
    floor = 3.18
    frontage = -depth * 0.5
    height = floor * floors
    a.box(0, 0, height * 0.5, width, depth, height, "porcelain")
    a.box(-width * 0.33, 0, height * 0.5 + 0.68, width * 0.24, depth + 0.35,
          height + 1.36, accent)
    a.box(0, -0.72, height + 0.25, width + 0.68, depth - 0.18, 0.51, "metal")
    a.box(-width * 0.30, depth * 0.14, height + 0.83, width * 0.28, depth * 0.39, 0.75, accent)
    a.box(width * 0.12, frontage - 0.68, 2.72, width * 0.51, 1.68, 0.22, "metal")
    a.glazing(width * 0.12, frontage, 1.21, width * 0.35, 2.25, "glass")
    a.glazing(-width * 0.31, frontage - 0.20, 1.63, width * 0.12, 1.20, "paper_light")
    for level in range(1, floors):
        base = level * floor
        for x in (-width * 0.34, -width * 0.04, width * 0.24, width * 0.39):
            a.glazing(x, frontage - (0.20 if x < -0.20 * width else 0.025), base + 1.51,
                      width * 0.105, 1.64, "glass" if (level + int(x)) % 3 else "paper_light")
        balcony_x = width * 0.165
        a.box(balcony_x, frontage - 0.62, base, width * 0.61, 1.40, 0.19, "body_blue")
        a.box(balcony_x, frontage - 1.31, base + 0.98, width * 0.61, 0.085, 0.082, "metal")
        for x in (-0.14, -0.02, 0.10, 0.22, 0.34, 0.46):
            a.box(width * x, frontage - 1.31, base + 0.51, 0.048, 0.055, 0.94, "metal")
        a.box(balcony_x, frontage - 1.28, base + 0.23, width * 0.61, 0.09, 0.22, "chalk")
        for x in (-width * 0.40, width * 0.32):
            a.box(x, depth * 0.5 + 0.049, base + 1.44, width * 0.19, 0.12, 1.37, "glass")
    return a


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for name, rgb in PALETTE.items():
        material = bpy.data.materials.new(name)
        material.use_nodes = True
        shader = material.node_tree.nodes.get("Principled BSDF")
        shader.inputs["Base Color"].default_value = (*rgb, 1.0)
        shader.inputs["Roughness"].default_value = 0.32 if name in ("glass", "reflection") else 0.84
        material.diffuse_color = (*rgb, 1.0)
        MATERIALS[name] = material
    old_shop(5.36, "rust").export("taiyaki_corner")
    old_shop(4.62, "mint", 7.4).export("old_street_shop")
    apartment(16.4, 11.7, 4, "brick").export("faculty_residence")
    apartment(13.8, 10.0, 5, "body_blue").export("station_apartment")


if __name__ == "__main__":
    main()
