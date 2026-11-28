"""Build the original staff apartment in Blender 4.5.
Run headless with --python; the GLB is written alongside this script.
"""
from math import atan2, cos, hypot, pi, sin
from pathlib import Path

import bpy

OUT = Path(__file__).parent

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for block in list(bpy.data.materials):
    bpy.data.materials.remove(block)

def material(name, rgb, rough=.67, metal=0, emit=0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Emission Color"].default_value = (*rgb, 1)
    shader.inputs["Emission Strength"].default_value = emit
    return mat

plaster = material("Porcelain plaster", (.84, .85, .78))
clay = material("Glazed mint ceramic", (.24, .48, .44), .43)
steel = material("Powder-coated bay frame", (.07, .12, .15), .48, .27)
stone = material("Honed gray green terrazzo", (.39, .48, .46))
stone_dark = material("Deep terrazzo grouting", (.25, .32, .31))
oak = material("Honey oak veneer", (.68, .42, .24))
oak_light = material("White oak trim", (.79, .57, .36))
oak_dark = material("Oak end grain", (.36, .23, .17))
warm = material("Warm ceramic counter", (.89, .80, .67), .52)
paper = material("Frosted milk glass", (.80, .93, .89), .25, .05, .27)
glass = material("Steel blue privacy glazing", (.12, .34, .49), .16, .44)
verdigris = material("Sage fabric", (.25, .41, .33), .84)
indigo = material("Blue quilt", (.14, .25, .36), .84)
cream = material("Linen", (.92, .87, .74), .85)
coral = material("Terracotta", (.69, .28, .17))
olive = material("Olive leaves", (.21, .40, .19))
fresh = material("New leaves", (.31, .49, .24))
white_lamp = material("Warm globe", (1.0, .81, .56), .27, 0, .39)
screen = material("Blue terminal glass", (.19, .52, .55), .31, .1, .36)
rug = material("Terracotta woven rug", (.47, .23, .22), .92)
ink = material("Book cloth", (.12, .24, .29), .76)

serial = 0

def xyz(v):
    x, y, z = v
    return x, -z, y

def finish(obj, name, mat, bevel=0, collision=False):
    global serial
    serial += 1
    obj.name = f"{name}_{serial:03d}" + ("-col" if collision else "")
    obj.data.materials.append(mat)
    if bevel:
        chamfer = obj.modifiers.new("Corner radius", "BEVEL")
        chamfer.width = bevel
        chamfer.segments = 3 if bevel > .02 else 2
        normals = obj.modifiers.new("Weighted planar normals", "WEIGHTED_NORMAL")
        normals.keep_sharp = True
    return obj

def box(name, at, size, mat, bevel=0, collision=False):
    bpy.ops.mesh.primitive_cube_add(size=1, location=xyz(at))
    obj = bpy.context.object
    obj.dimensions = size[0], size[2], size[1]
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finish(obj, name, mat, bevel, collision)

def panel(at, size, mat=plaster):
    return box("Wall", at, size, mat, .015, True)

def cylinder(name, at, radius, height, mat, bevel=.008, verts=20):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=height, location=xyz(at))
    return finish(bpy.context.object, name, mat, bevel)

def rod(name, a, b, radius, mat):
    start, end = xyz(a), xyz(b)
    from mathutils import Vector
    direction = Vector(end) - Vector(start)
    obj = cylinder(name, [(x+y)*.5 for x,y in zip(a,b)], radius, direction.length, mat, .002, 10)
    obj.rotation_euler = direction.to_track_quat("Z", "Y").to_euler()
    return obj

def segment(name, a, b, bottom, height, thickness, mat, collision=False):
    x, z = (a[0]+b[0])*.5, (a[1]+b[1])*.5
    obj = box(name, (x, bottom + height*.5, z), (hypot(b[0]-a[0], b[1]-a[1]), height, thickness), mat, .013, collision)
    obj.rotation_euler.z = -atan2(b[1]-a[1], b[0]-a[0])
    return obj

def potted(x, y, z, factor=1):
    cylinder("Clay planter", (x, y+.19*factor, z), .28*factor, .38*factor, coral)
    cylinder("Soil", (x, y+.38*factor, z), .24*factor, .02*factor, oak_dark, 0)
    for i in range(8):
        a = 2*pi*i/8
        leaf = (x+cos(a)*.23*factor, y+(.66 + .13*(i%3))*factor, z+sin(a)*.26*factor)
        rod("Stem", (x, y+.33*factor, z), leaf, .013*factor, olive)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=7, radius=.17*factor, location=xyz(leaf))
        obj = bpy.context.object
        obj.scale = (1.25, .72, .27)
        obj.rotation_euler = (a, .75, a)
        finish(obj, "Leaf", fresh if i%2 else olive)

def window_strip(x0, x1, base, z, height, mat=glass):
    box("Glazing", ((x0+x1)*.5,base+height*.5,z), (x1-x0,height,.07), mat, .013, True)
    for x in (x0, (x0+x1)*.5, x1):
        box("Mullion", (x,base+height*.5,z-.035), (.069,height,.12), steel, .008)
    for y in (base,base+height):
        box("Transom", ((x0+x1)*.5,y,z-.035), (x1-x0+.07,.075,.14), steel, .012)

def lantern(x, z, y):
    cylinder("Lamp bezel", (x,y,z), .19, .10, steel)
    cylinder("Warm diffuser", (x,y-.095,z), .16, .13, white_lamp)

def slatted_bench(x, y, z, depth=.55):
    for zz in (z-.21, z, z+.21):
        box("Bench oak slat", (x,y+.44,zz), (1.65,.095,.18), oak_light, .034, zz==z)
    for xx in (x-.60,x+.60):
        box("Bench support", (xx,y+.20,z), (.11,.37,depth*.72), steel, .026)

# Exterior and double-height entry recess. The chamfered bay adds a sheltered porch.
box("Front approach", (0,-.17,7.8), (16.2,.34,3.65), stone, .04, True)
box("Ground floor", (0,-.18,0), (14.0,.36,12.4), stone, .021, True)
panel((-7,1.53,0), (.28,3.06,12.3))
panel((7,1.53,0), (.28,3.06,12.3))
panel((0,1.53,-6), (13.8,3.06,.23))
for x in (-5.8,-3.45,-1.12,1.18,3.5,5.8):
    for y in (4.42,7.58,10.73):
        box("Facade raised sill", (x,y-.86,6.15), (1.90,.17,.45), clay, .046)
        if y == 4.42:
            window_strip(x-.87,x+.87,y-.80,6.1,1.68)
        else:
            box("Shaded high window", (x,y,6.14), (1.71,1.56,.06), glass, .026)
            box("Vertical mullion", (x,y,6.20), (.075,1.56,.08), steel, .008)
for y in (3.10,6.30,9.43,12.36):
    box("Horizontal stone belt", (0,y,6.13), (14.28,.28,.44), warm, .057)
box("Upper building", (0,9.46,-.04), (14.1,6.10,12.18), plaster, .11)
box("Roof parapet cap", (0,12.49,.00), (14.50,.22,12.58), steel, .062)
for x in (-6.9,-4.60,-2.30,0,2.30,4.60,6.9):
    box("Vertical ceramic pier", (x,7.68,6.30), (.14,9.20,.16), clay, .026)
for x in (-5.1,4.95):
    panel((x,1.47,6.0), (3.90,2.94,.23), warm)
a,b,c,d=(-3.15,6.0),(-2.29,7.07),(2.22,7.07),(3.02,6.00)
for e1,e2 in ((a,b),(c,d)):
    segment("Angled entrance screen", e1,e2,0,2.72,.14,glass,True)
    for y in (.14,2.67):
        segment("Screen rail",e1,e2,y,.085,.19,steel)
for xx in (b[0],c[0]):
    cylinder("Porch post",(xx,1.45,7.05),.079,2.90,steel)
canopy=box("Recessed entrance canopy",(0,2.91,6.83),(6.87,.25,2.49),clay,.115)
box("Canopy soffit",(0,2.766,6.98),(4.46,.11,1.64),oak_light,.035)
for x in (-1.6,0,1.6):
    lantern(x,7.12,2.71)
potted(3.66,0,7.11,1.25)
potted(-3.58,0,7.11,1.12)

# Distinct floor bands, letterbox wall and a recessed elevator.
for x in range(-3,8):
    box("Floor joint", (x,.006,2.95), (.013,.007,5.98), stone_dark)
for i in range(6):
    box("Floor joint", (1.8,.006,.8+i*.99), (10.3,.007,.013), stone_dark)
box("Lobby welcome mat", (0,.018,5.32), (2.75,.024,1.27), rug, .055)
for z in (4.83,4.89,5.76,5.82):
    box("Mat stitch", (0,.032,z), (2.54,.003,.012), cream)
panel((1.8,1.46,-2.35), (10.3,2.92,.22))
panel((-3.96,1.44,3.73), (.16,2.88,2.70), clay)
panel((-3.96,1.44,-2.30), (.16,2.88,3.21), clay)
box("Slatted reception backing", (4.72,1.58,-2.20), (3.65,2.63,.14), oak, .04)
for j in range(19):
    box("Reception rib", (2.98+j*.19,1.58,-2.09), (.065,2.51,.085), oak_light, .012)
box("Reception front", (4.27,.48,-.86), (2.40,.96,.59), clay, .065, True)
box("Reception top", (4.27,.99,-.86), (2.55,.13,.74), warm, .041)
box("Terminal stand",(4.86,1.11,-.87),(.20,.16,.14),steel,.027)
box("Terminal face",(4.86,1.35,-.94),(.47,.34,.082),screen,.029)
for col in range(6):
    for row in range(3):
        x=-2.97+col*.42
        y=.70+row*.43
        box("Parcel locker", (x,y,-2.16), (.39,.40,.17), warm if row!=2 else clay, .024)
        box("Locker keyed pull", (x+.11,y,-2.059), (.074,.04,.025), steel, .006)
box("Parcel cabinet plinth",(-1.92,.26,-2.13),(2.71,.16,.28),steel,.028)
for y in (0,3.2):
    floor_wall_z = -2.17 if y==0 else 1.97
    skin_z = floor_wall_z+.095 if y==0 else floor_wall_z-.095
    base = -0.01+y
    box("Elevator door frame",(.58,base+1.13,floor_wall_z),(1.62,2.29,.19),steel,.052,True)
    for x in (.26,.90):
        box("Brushed lift door",(x,base+1.09,skin_z),(.61,2.07,.083),glass,.018)
    box("Elevator lintel lamp",(.58,base+2.27,skin_z),(1.35,.078,.09),paper,.023)
    box("Call panel",(1.55,base+1.19,skin_z),(.19,.38,.10),screen,.026)
slatted_bench(5.84,0,2.54)
slatted_bench(5.70,3.2,1.18)
potted(6.13,0,-1.83,.89)
potted(6.22,3.2,-1.04,.79)

# Structural roof between floors and an unobstructed straight staircase.
box("Upper slab east",(1.50,3.06,0),(10.88,.28,12.12),plaster,.011,True)
box("Upper stair landing",(-5.46,3.06,-3.65),(3.05,.28,4.87),plaster,.016)
box("Upper bridge west",(-4.36,3.06,-1.92),(.86,.28,.83),plaster,.016,True)
for i in range(16):
    tread=.30
    rise=.20*(i+1)
    z=3.36-i*tread
    box("Oak stair riser",(-5.49,rise*.5-.03,z),(2.18,rise+.06,tread+.012),plaster,.005)
    box("Slip strip",(-5.49,rise+.012,z+.136),(2.20,.024,.052),oak_light,.008)
# The dedicated smooth collider preserves normal third-person walking coupled with visible treads.
def walk_surface(name, vertices):
    mesh=bpy.data.meshes.new(name)
    mesh.from_pydata([xyz(v) for v in vertices],[],[(0,1,2,3),(3,2,1,0)])
    plane=bpy.data.objects.new(f"{name}-colonly",mesh)
    bpy.context.collection.objects.link(plane)

walk_surface("Continuous stairs", [
    (-6.58,0.0,3.42),(-4.38,0.0,3.42),(-4.38,3.20,-1.28),(-6.58,3.20,-1.28)
])
walk_surface("Flush landing", [
    (-6.99,3.20,-1.275),(-3.95,3.20,-1.275),(-3.95,3.20,-6.05),(-6.99,3.20,-6.05)
])
for x in (-6.61,-4.32):
    rod("Stair rail",(x,.85,3.49),(x,4.04,-1.35),.043,oak_light)
    for i in range(8):
        t=i/7
        z=3.49+( -1.35-3.49)*t
        y=3.2*t
        rod("Stair baluster",(x,y,z),(x,y+.84,z),.026,steel)
for a,b in (((-4.20,-1.4),(-4.20,6.02)),((-6.81,3.67),(-4.21,3.67))):
    segment("Upper stair void barrier",a,b,3.19,.91,.10,glass,True)
    segment("Round-edge safety cap",a,b,4.10,.08,.15,oak_light)

# Upper corridor and quiet one-bedroom. Public access stops at the unopened neighbor doors.
panel((0,4.70,-6.05),(13.92,3.05,.19))
panel((-7,4.70,0),(.19,3.05,12.0))
panel((7,4.70,0),(.19,3.05,12.0))
panel((0,4.66,5.99),(14.0,2.92,.17))
panel((0,4.68,2.08),(13.8,2.96,.18))
panel((0,4.69,-1.58),(4.42,2.98,.21))
panel((5.39,4.69,-1.58),(3.19,2.98,.21))
panel((3.00,5.87,-1.58),(1.58,.50,.21))
panel((-2.22,4.69,-3.83),(.18,2.98,4.51))
box("Brass residence threshold",(3,3.227,-1.58),(1.59,.037,.31),oak_light,.022)
for x in (-1.50,2.68,5.55):
    box("Apartment door",(x,4.28,1.95),(1.13,2.12,.14),oak,.038)
    box("Door trim",(x,5.34,1.86),(1.25,.108,.14),oak_dark,.014)
    box("Door handle",(x+.35,4.18,1.835),(.16,.045,.105),steel,.015)
    box("Door plate",(x+.72,4.75,1.95),(.23,.16,.09),clay,.028)
# Interior windows are backlit privacy glazing inset in the north wall.
for x in (-1.25,1.72,4.79):
    window_strip(x-.64,x+.64,4.03,-5.935,1.34,paper)
    box("Wide oak window stool",(x,4.0,-5.82),(1.41,.10,.34),oak_light,.031)
for i in range(16):
    x=-2.0+i*.54
    box("Oak plank floor",(x,3.212,-3.78),(.521,.024,4.33),oak_light if i%3 else oak,.008)
    z=-5.08+(i%4)*.83
    box("Plank join",(x,3.226,z),(.515,.002,.011),oak_dark)
panel((.76,4.67,-5.13),(.16,2.91,1.62),plaster)
panel((.76,4.66,-2.04),(.16,2.89,.84),plaster)
panel((.76,5.92,-3.24),(.16,.42,1.62))
box("Bedroom bed frame",(-1.23,3.43,-4.91),(1.25,.45,1.80),oak,.068,True)
box("Mattress",(-1.23,3.70,-4.91),(1.21,.20,1.78),cream,.090)
box("Quilt",(-1.23,3.82,-4.58),(1.25,.10,1.11),indigo,.083)
box("Pillow",(-1.24,3.84,-5.51),(.69,.12,.35),cream,.11)
box("Headboard",(-1.23,3.86,-5.79),(1.43,.62,.10),oak,.044)
box("Bedroom wardrobe",(-1.91,4.23,-2.62),(.50,2.05,1.35),oak_light,.039,True)
for zz in (-2.9,-2.43):
    box("Wardrobe handle",(-1.63,4.23,zz),(.072,.15,.045),steel,.015)

# Kitchen and living split with textiles, task lighting and personal details.
for j in range(4):
    x=4.30+j*.54
    box("Kitchen base",(x,3.62,-5.51),(.514,.79,.66),clay,.027)
    box("Kitchen pull",(x,3.77,-5.14),(.24,.038,.055),steel,.012)
    box("Kitchen upper cabinet",(x,5.11,-5.69),(.51,.53,.44),oak_light,.030)
box("Kitchen worktop",(5.11,4.060,-5.49),(2.31,.096,.77),warm,.035,True)
box("Kitchen sink",(4.37,4.113,-5.51),(.43,.024,.40),steel,.027)
rod("Faucet upright",(4.37,4.12,-5.76),(4.37,4.32,-5.76),.027,steel)
rod("Faucet mouth",(4.37,4.32,-5.76),(4.37,4.32,-5.61),.027,steel)
for x in (5.67,6.05):
    cylinder("Induction ring",(x,4.113,-5.47),.16,.024,steel,.007)
box("Reading rug",(3.97,3.24,-3.23),(2.47,.026,1.83),rug,.085)
for x in (2.93,3,4.95,5.02):
    box("Rug trim",(x,3.258,-3.23),(.021,.006,1.68),cream)
box("Sofa base",(5.98,3.49,-3.59),(.91,.51,1.77),verdigris,.13,True)
box("Sofa back",(6.33,3.83,-3.59),(.28,.63,1.76),verdigris,.11)
for z in (-4.32,-2.84):
    box("Sofa arm",(5.98,3.68,z),(.83,.40,.23),verdigris,.082)
for z in (-3.98,-3.31):
    box("Sofa seat",(5.89,3.76,z),(.77,.19,.67),verdigris,.09)
for z,mat in ((-3.91,cream),(-3.36,coral)):
    cushion=box("Throw cushion",(6.15,3.98,z),(.18,.40,.41),mat,.078)
    cushion.rotation_euler.y = -.22
for x,z in ((4.31,-3.53),(4.78,-3.53),(4.31,-3.02),(4.78,-3.02)):
    cylinder("Table leg",(x,3.40,z),.048,.36,steel)
box("Coffee table",(4.55,3.61,-3.27),(.93,.14,.71),oak_light,.068,True)
box("Closed notebook",(4.47,3.697,-3.31),(.28,.032,.20),ink,.014)
cylinder("Cup",(4.73,3.75,-3.28),.055,.11,cream)
box("Desk top",(1.58,3.98,-5.25),(1.28,.11,.65),oak_light,.046,True)
for x in (1.07,2.1):
    box("Desk trestle",(x,3.56,-5.23),(.09,.70,.54),steel,.025)
box("Desk pad",(1.63,4.045,-5.25),(.60,.015,.32),indigo,.015)
box("Desk display",(1.68,4.30,-5.51),(.56,.32,.065),steel,.027)
box("Desk display face",(1.68,4.30,-5.47),(.51,.27,.022),screen,.016)
rod("Task lamp", (1.13,4.05,-5.34),(1.05,4.49,-5.37),.025,steel)
cylinder("Task lampshade",(1.05,4.48,-5.37),.10,.075,white_lamp)
box("Bookshelf",(2.78,4.21,-5.74),(.67,1.98,.38),oak,.036,True)
for y in (3.48,3.92,4.32,4.73,5.16):
    box("Shelf facing",(2.78,y,-5.51),(.69,.063,.072),oak_light,.008)
for i in range(8):
    x=2.53+.08*(i%6)
    y=4.08+.40*(i//6)
    box("Book spine",(x,y,-5.48),(.063,.20+.044*(i%3),.10),(indigo,coral,cream,verdigris)[i%4],.007)
slatted_bench(1.50,3.20,-2.32,.39)
potted(6.30,3.20,-2.02,.82)
potted(3.33,3.20,-5.43,.65)

# Ceiling trim and fixtures belong to the authored building rather than debug markers.
for x,z,y in ((0,3.9,2.88),(.60,.22,2.88),(5.00,-1.08,2.88),
              (-3.5,-.19,6.00),(3.45,.38,6.00),(-1.34,-4.1,6.0),(3.9,-3.78,6.0)):
    lantern(x,z,y)
for z0,z1 in ((-6.1,-1.73),(-1.73,1.87),(2.16,6.08)):
    box("Upper ceiling panel",(1.38,6.11,(z0+z1)*.5),(11.1,.15,z1-z0),plaster,.021)
# Side cornices and balconies give the building a legible stepped silhouette.
for x in (-7.05,7.05):
    for y in (3.30,6.46,9.61):
        box("Side return cornice",(x,y,-.10),(.50,.15,12.45),clay,.046)

# Occupied-room details that remain legible in the third-person camera.
for x in (-1.93,-.60,1.02,2.42):
    for i in range(4):
        offset = .036*(i-1.5)
        box("Light linen curtain fold",(x+offset,4.70,-5.755 + .019*(i%2)),(.057,1.54,.09),cream,.022)
for x in (-1.25,1.72):
    rod("Curtain track",(x-.74,5.49,-5.78),(x+.74,5.49,-5.78),.023,steel)
for at,size in (
    ((-.2,3.33,1.947),(12.8,.13,.07)),
    ((-.22,3.33,-1.452),(4.13,.13,.07)),
    ((5.55,3.33,-1.452),(2.79,.13,.07)),
    ((6.85,3.33,-.02),(.10,.13,11.92)),
    ((6.83,.13,1.83),(.10,.16,8.15)),
):
    box("Ceramic baseboard",at,size,clay,.013)
for x in (3.49,6.23):
    box("Framed wall print",(x,4.97,-1.453),(.39,.47,.055),oak_dark,.022)
    box("Framed wall print matte",(x,4.97,-1.414),(.32,.39,.021),cream,.012)
    box("Framed wall print ink",(x,4.95,-1.399),(.19,.27,.008),ink,.016)
for i in range(10):
    offset=.060*i
    box("Lobby timber ceiling batten",(-2.95+offset,2.89,1.69),(.035,.046,4.07),oak,.008)
for x in (3.24, 6.28):
    cylinder("Exterior bike stand",(x,.32,8.29),.062,.66,steel)
rod("Exterior bike stand",(3.24,.65,8.29),(6.28,.65,8.29),.046,steel)
box("Lobby entry building plaque",(-1.15,2.63,7.80),(1.10,.23,.08),oak_dark,.022)
bpy.context.preferences.filepaths.save_version = 0
(OUT / "source").mkdir(exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(OUT / "source" / "apartment07.blend"))
bpy.ops.export_scene.gltf(filepath=str(OUT / "apartment07.glb"), export_format="GLB",
                          export_apply=True, export_animations=False)

