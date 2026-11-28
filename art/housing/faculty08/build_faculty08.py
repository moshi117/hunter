"""Build the original District 08 faculty flat with Blender 4.5."""
from pathlib import Path

import bpy

OUT = Path(__file__).parent


def material(name, color, roughness=.65, metallic=0):
    result = bpy.data.materials.new(name)
    result.diffuse_color = (*color, 1)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = result.diffuse_color
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metallic
    return result


def mesh(name, surface, radius, collides):
    obj = bpy.context.object
    obj.name = name + ("-col" if collides else "")
    obj.data.materials.append(surface)
    if radius > 0:
        bevel = obj.modifiers.new("Soft edges", "BEVEL")
        bevel.width = radius
        bevel.segments = 3
        normals = obj.modifiers.new("Planar normals", "WEIGHTED_NORMAL")
        normals.keep_sharp = True
    return obj


def box(name, at, size, surface, radius=.018, collides=False):
    x, y, z = at
    w, h, d = size
    bpy.ops.mesh.primitive_cube_add(size=1, location=(x, -z, y))
    bpy.context.object.scale = (w, d, h)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return mesh(name, surface, radius, collides)


def round_piece(name, at, r, height, surface):
    x, y, z = at
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=r, depth=height, location=(x, -z, y))
    return mesh(name, surface, .008, False)


def build():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    paint = material("Warm ivory limewash", (.83, .78, .67))
    frame = material("Oxidized window frame", (.11, .16, .17), .39, .25)
    timber = material("Old chestnut", (.45, .26, .14))
    maple = material("Oiled maple", (.69, .46, .26))
    cork = material("Warm cork", (.62, .42, .24))
    plum = material("Plum cotton", (.35, .18, .24))
    linen = material("Unbleached linen", (.88, .81, .67))
    tile = material("Petrol ceramic", (.22, .44, .45), .39)
    stone = material("Warm cream terrazzo", (.64, .59, .48))
    leaf = material("Herb leaves", (.28, .45, .21))
    brass = material("Aged brass", (.58, .34, .14), .34, .42)
    sky = material("Courtyard sky blue", (.53, .77, .84))
    facing = material("Roof sage", (.30, .43, .42))
    floor_colors = [maple, cork, material("Soft amber plank", (.66, .43, .23)),
                    material("Pale honey plank", (.72, .48, .27))]

    box("Flat floor", (0, -.15, 0), (10.5, .30, 8.1), maple, .0, True)
    box("Public stoop", (0, -.15, 4.83), (10.5, .30, 1.56), stone, .0, True)
    box("Ceiling", (0, 3.25, 0), (10.5, .22, 8.1), paint, .0, True)
    for x in (-5.25, 5.25):
        box("Side wall", (x, 1.57, .8), (.18, 3.14, 9.7), paint, .0, True)
        box("Timber skirting", (x * .976, .10, -.10), (.056, .20, 7.4), timber)
    for x, width in ((-3.06, 4.38), (3.13, 4.23)):
        box("Porch wall", (x, 1.57, 3.77), (width, 3.14, .17), paint, .0, True)
    box("Front door lintel", (0, 2.82, 3.77), (1.85, .64, .17), paint, .0, True)
    box("Raised threshold", (0, .023, 3.77), (1.87, .046, .31), brass)
    for x in (-.92, .99):
        box("Genkan jamb", (x, 1.24, 3.77), (.085, 2.48, .24), timber)
    for x in (-4.12, 4.18):
        box("Covered porch post", (x, 1.56, 5.32), (.20, 3.12, .20), timber, .028, True)
    box("Roof over porch", (0, 3.15, 4.71), (10.65, .23, 1.96), tile, .055, True)
    box("Closed neighboring unit door", (3.25, 1.11, 3.88), (1.18, 2.23, .12), timber)
    round_piece("Brass knob", (3.59, 1.08, 3.99), .055, .052, brass)
    box("Apartment nameplate", (1.55, 1.61, 3.88), (.49, .25, .050), brass)
    for i in range(3):
        box("Mail slot", (-4.49 + i * .54, 1.33, 3.95), (.49, .32, .18), tile)
        box("Mail shutter", (-4.49 + i * .54, 1.37, 4.05), (.36, .028, .025), frame)
    box("Door mat", (0, .018, 4.45), (1.60, .036, .67), plum, .055)

    # Stagger the seams to read as planks without baked perspective or noise.
    for row in range(22):
        for col in range(5):
            left = max(-5.16, -6.72 + 2.25 * col + (row % 3) * .65)
            right = min(5.16, -6.72 + 2.25 * (col + 1) + (row % 3) * .65)
            if col == 4:
                right = 5.16
            if right - left > .02:
                surface = floor_colors[(row + 3 * col) % len(floor_colors)]
                box("Plank", ((left + right) / 2, .006, -3.86 + .349 * row),
                    (right - left - .010, .012, .342), surface, .002)

    # Panoramic sash windows frame a small authored roofscape outside the unit.
    box("Back sill wall", (0, .41, -4.05), (10.5, .82, .19), paint, .0, True)
    box("Back header", (0, 2.83, -4.05), (10.5, .61, .19), paint, .0, True)
    box("Window camera barrier", (0, 1.67, -4.07), (10.5, 1.72, .075), sky, 0, True).hide_render = True
    barrier = bpy.context.object
    barrier.name = "Window glazing-colonly"
    for x in (-5.20, -2.59, 0, 2.59, 5.20):
        box("Window vertical", (x, 1.66, -4.01), (.080, 1.76, .21), frame)
    for y in (.84, 1.66, 2.49):
        box("Window horizontal", (0, y, -4.01), (10.48, .077, .22), frame)
    box("Window seat sill", (0, .78, -3.82), (10.40, .102, .50), timber, .031)
    box("Sky backdrop", (0, 3.10, -10.65), (23.0, 10.0, .20), sky)
    for i in range(5):
        x = -8.0 + 3.65 * i
        y = -.9 + .32 * (i % 3)
        z = -8.2 - .30 * (i % 2)
        box("Across street plaster", (x, y, z), (3.4, 3.45, 2.05), paint)
        box("Across street roof", (x, y + 1.75, z), (3.6, .25, 2.3), facing, .044)
        for offset in (-.95, .11, 1.04):
            box("Across street sash", (x + offset, y + .82, z + 1.04), (.57, .74, .044), tile, .008)

    # Separate the bed alcove from the study with open timber slats.
    box("Alcove screen plinth", (-1.94, .18, -2.47), (.18, .35, 2.76), timber, .022, True)
    for idx in range(11):
        box("Alcove screen slat", (-1.94, 1.56, -3.73 + idx * .249), (.12, 2.49, .10), maple)
    box("Alcove screen head", (-1.94, 2.85, -2.47), (.18, .13, 2.76), timber)
    box("Bed wrapped base", (-4, .27, -2.35), (1.86, .52, 2.70), timber, .06, True)
    box("Bed cotton ticking", (-4, .57, -2.35), (1.78, .22, 2.64), linen, .09)
    box("Plum quilt", (-4, .70, -1.97), (1.84, .10, 1.85), plum, .058)
    box("Pillow", (-4, .76, -3.18), (1.03, .23, .55), linen, .110)
    for index in range(5):
        box("Quilt top seam", (-4.72 + index * .36, .754, -1.97), (.012, .005, 1.65), cork, .004)
    box("Wardrobe", (-4.69, 1.02, 1.90), (.91, 2.04, 1.58), timber, .049, True)
    for z in (1.51, 2.28):
        box("Wardrobe panel", (-4.21, 1.06, z), (.084, 1.86, .69), maple)
        box("Wardrobe pull", (-4.14, 1.06, z), (.062, .23, .040), brass)

    # Window worktop, plans and books.
    box("Writing desk", (-.37, .78, -3.40), (2.45, .13, .98), maple, .044, True)
    for x in (-1.40, .67):
        box("Desk leg profile", (x, .37, -3.40), (.12, .74, .73), frame)
    box("Blue drafting pad", (-.26, .854, -3.42), (.95, .024, .58), tile)
    for i in range(4):
        box("Printed plan corner", (-.34 + i * .045, .870 + i * .006, -3.43),
            (.52, .010, .38), linen, .003)
    round_piece("Architect lamp foot", (.68, .88, -3.59), .12, .042, brass)
    round_piece("Architect lamp arm", (.68, 1.12, -3.59), .025, .50, brass)
    round_piece("Architect lamp shade", (.68, 1.37, -3.59), .14, .16, plum)
    box("Bookcase", (2.79, .64, -3.51), (1.96, 1.28, .69), timber, .037, True)
    for level in (.29, .76, 1.28):
        box("Bookcase shelf", (2.79, level, -3.13), (1.90, .084, .103), maple)
    for i in range(11):
        box("Book spine", (1.95 + i * .157, .97, -3.075), (.113, .28 + .057 * (i % 3), .078),
            (plum, tile, linen, brass)[i % 4], .008)

    # Deep counter and banquette along the opposite wall.
    box("Kitchen kickboard", (4.63, .42, 1.45), (1.08, .84, 3.80), tile, .039, True)
    box("Kitchen worktop", (4.60, .92, 1.45), (1.24, .13, 3.99), stone, .042)
    for i in range(5):
        z = -.03 + i * .76
        box("Kitchen drawer front", (4.06, .60, z), (.068, .50, .69), tile)
        box("Kitchen handle", (4.01, .74, z), (.053, .039, .22), brass)
    box("Sink inset", (4.57, .994, 2.31), (.64, .04, .79), frame, .065)
    round_piece("Water tap", (4.97, 1.126, 2.51), .038, .26, brass)
    for z in (.13, .58):
        round_piece("Stovetop iron ring", (4.56, 1.001, z), .177, .022, frame)
    for z in (1.07, 1.46, 1.85):
        round_piece("Countertop herb pot", (4.91, 1.08, z), .093, .18, cork)
        for leaf_index in range(3):
            box("Herb frond", (4.86 + leaf_index * .048, 1.23, z + leaf_index * .024),
                (.073, .16, .067), leaf, .026).rotation_euler.y = -.28 + leaf_index * .3

    box("Living wool rug", (2.24, .027, -.85), (3.23, .028, 2.40), tile, .072)
    for z in (-1.94, -1.88, .18, .24):
        box("Woven border", (2.24, .043, z), (3.03, .005, .021), linen)
    box("Sofa base", (4.34, .36, -1.91), (1.37, .68, 2.32), plum, .126, True)
    box("Sofa back", (4.79, .86, -1.91), (.38, .72, 2.28), plum, .12)
    for z in (-2.79, -1.03):
        box("Rolled arm", (4.32, .63, z), (1.19, .32, .36), plum, .118)
    for z in (-2.27, -1.54):
        box("Seat cushion", (4.18, .67, z), (.81, .18, .65), plum, .088)
    box("Throw pillow", (4.55, .97, -2.47), (.27, .37, .47), linen, .108)
    round_piece("Coffee table pedestal", (2.25, .26, -1.30), .21, .51, frame)
    round_piece("Coffee table", (2.25, .54, -1.30), .54, .106, maple).name = "Coffee table-col"
    round_piece("Tea saucer", (2.18, .606, -1.42), .11, .014, linen)
    round_piece("Tea cup", (2.18, .657, -1.42), .061, .090, tile)

    box("Property notice backboard", (-1.91, 1.43, 3.64), (.85, .68, .073), timber, .028)
    box("Property notice paper", (-1.91, 1.46, 3.593), (.51, .46, .025), linen, .013)
    for i in range(5):
        box("Notice rule", (-1.93, 1.37 + .054 * i, 3.579), (.35, .010, .004), tile, .001)
    for x, z in ((0.0, 4.55), (-2.8, -1.29), (1.1, 1.19), (3.52, -1.72)):
        round_piece("Pendant cap", (x, 3.07, z), .19, .12, frame)
        round_piece("Opal pendant", (x, 2.87, z), .25, .23, linen)

    bpy.context.preferences.filepaths.save_version = 0
    (OUT / "source").mkdir(exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "source" / "faculty08.blend"))
    bpy.ops.export_scene.gltf(filepath=str(OUT / "faculty08.glb"), export_format="GLB",
                              export_apply=True, export_animations=False)


if __name__ == "__main__":
    build()
