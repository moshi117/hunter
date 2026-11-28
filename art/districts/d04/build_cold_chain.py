"""Build the original cold-chain receiving hall in Blender 4.5."""
from pathlib import Path

import bpy

OUT = Path(__file__).parent


def surface(name, color, roughness=.65, metallic=0, glow=0):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = material.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Emission Color"].default_value = material.diffuse_color
    shader.inputs["Emission Strength"].default_value = glow
    return material


def part(name, origin, size, material, radius=.03):
    x, y, z = origin
    w, h, d = size
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, -z, y))
    obj = bpy.context.object
    obj.name = name
    obj.scale = (w, d, h)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    if radius:
        bevel = obj.modifiers.new("Panel edge", "BEVEL")
        bevel.width = radius
        bevel.segments = 2
        obj.modifiers.new("Flat weighted highlights", "WEIGHTED_NORMAL")
    return obj


def build():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    white = surface("Insulated ivory panel", (.73, .81, .76))
    gray = surface("Dry concrete", (.44, .48, .50))
    dark = surface("Deep painted steel", (.09, .19, .22), .48, .26)
    mint = surface("Cold chain mint", (.22, .59, .52), .52)
    steel = surface("Galvanized shutter", (.41, .52, .55), .43, .34)
    glass = surface("Clerestory slate blue", (.15, .36, .46), .18, .23)
    amber = surface("Safety amber", (.88, .54, .16), .63)
    lamp = surface("Cold tube white", (.72, .94, .96), .32, glow=.55)

    part("Refrigerated shell-col", (0, 3.10, -4.5), (33, 6.20, 9), white, .10)
    part("Raised roof cap", (0, 6.36, -4.48), (33.65, .42, 9.63), mint, .09)
    part("Low flashing", (0, .53, .12), (33.20, 1.05, .22), gray, .027)
    part("Loading platform-col", (0, .32, 1.42), (33.42, .64, 3.10), gray, .035)
    part("Loading canopy-col", (0, 4.26, 2.37), (34.1, .29, 4.86), white, .065)
    part("Canopy front lip", (0, 4.37, 4.80), (34.15, .42, .18), mint, .05)
    part("Long loading rail", (0, .59, 2.98), (33.42, .10, .18), amber)
    for x in (-16.2, -8.35, 0, 8.35, 16.2):
        part("Canopy I post-col", (x, 2.14, 4.40), (.24, 4.28, .28), dark, .024)
        part("Canopy footing", (x, .38, 4.40), (.49, .73, .53), amber, .03)
    for i, x in enumerate((-12.40, -4.16, 4.16, 12.40)):
        part("Bay recess", (x, 2.28, .12), (4.78, 3.57, .23), dark, .065)
        part("Insulated roll door", (x, 2.24, .265), (3.96, 3.25, .12), steel)
        for row in range(17):
            part("Roll door rib", (x, .70 + .181 * row, .337), (3.92, .021, .030), dark, .003)
        part("Bay header", (x, 3.94, .335), (4.60, .21, .32), mint)
        part("Ceiling light fixture", (x, 4.09, 2.70), (2.91, .13, .19), dark)
        part("Ceiling light diffuser", (x, 4.00, 2.70), (2.77, .066, .13), lamp)
        part("Clerestory frame", (x, 5.29, .15), (6.75, .97, .24), dark)
        for j in range(3):
            part("Clerestory pane", (x + 2.17 * (j - 1), 5.29, .29), (2.04, .76, .05), glass, .011)
        for j in range(4):
            part("Loading edge bumper", (x + 1.1 * j - 1.65, .355, 2.97),
                 (.57, .37, .21), dark, .048)
        part("Bay number backplate", (x, 4.45, 4.91), (.97, .30, .04), dark)
    for x in (-10, 0, 10):
        part("Vent housing", (x, 6.65, -3.93), (2.45, .44, 1.37), steel, .06)
        part("Vent upper cap", (x, 6.93, -3.93), (2.59, .17, 1.54), white, .05)
        for i in range(7):
            part("Vent louver", (x, 6.57 + i * .044, -3.20), (2.29, .018, .083), dark, .004)

    bpy.ops.export_scene.gltf(filepath=str(OUT / "cold_chain_hall.glb"),
                              export_format="GLB", export_apply=True, export_animations=False)


if __name__ == "__main__":
    build()
