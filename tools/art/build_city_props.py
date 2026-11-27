"""Build HUNTER's reusable street furniture and facade modules in Blender 4.5+.

blender -b --python tools/art/build_city_props.py -- [repository root]
The authored patterns use X width, Y depth (front is -Y), and Z height in meters.
Each model uses one pigmented surface and, where needed, one laminated-glass surface.
"""

from math import cos, pi, sin
from pathlib import Path
from random import Random
import sys

import bpy
from mathutils import Vector


SHELL = 'e0dfd0'
TRIM = '425e69'
GREEN = '427f65'
MINT = '80b7a5'
ICE = 'b5dae2'
GLASS = 'acdde7'
OCHRE = 'e3ac64'
PINK = 'eb949f'
BLACK = '263d48'
WOOD = 'b78a59'
IVORY = 'fff0ce'
BRICK = 'a76f64'


def linear(code):
    rgb = [int(code[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(v / 12.92 if v < .04045 else ((v + .055) / 1.055) ** 2.4 for v in rgb)


def init_material(name, glass=False):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    surface = tree.nodes.get('Principled BSDF')
    shade = tree.nodes.new('ShaderNodeVertexColor')
    shade.layer_name = 'Pigment'
    tree.links.new(shade.outputs['Color'], surface.inputs['Base Color'])
    surface.inputs['Roughness'].default_value = .21 if glass else .64
    surface.inputs['Metallic'].default_value = .08 if glass else .04
    if glass:
        surface.inputs['Alpha'].default_value = .38
        material.surface_render_method = 'BLENDED'
    return material


class Module:
    def __init__(self):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.parts = []
        self.paint = init_material('City_Cel_Pigment')
        self.glass = init_material('City_Laminated_Glass', True)

    def finish_part(self, obj, color, glass=False, bevel=0.0, smooth=False):
        obj.data.materials.append(self.glass if glass else self.paint)
        if bevel:
            bevel_mod = obj.modifiers.new('Manufactured edge radii', 'BEVEL')
            bevel_mod.width = bevel
            bevel_mod.segments = 2
            bpy.ops.object.modifier_apply(modifier=bevel_mod.name)
            normal_mod = obj.modifiers.new('Plane weighted normals', 'WEIGHTED_NORMAL')
            normal_mod.keep_sharp = True
            bpy.ops.object.modifier_apply(modifier=normal_mod.name)
        tint = obj.data.color_attributes.new(name='Pigment', type='BYTE_COLOR', domain='CORNER')
        rgba = (*linear(color), 1.0)
        for polygon in obj.data.polygons:
            polygon.use_smooth = smooth
            for index in polygon.loop_indices:
                tint.data[index].color = rgba
        self.parts.append(obj)

    def box(self, xyz, dims, color, bevel=.018, yaw=0.0, glass=False):
        bpy.ops.mesh.primitive_cube_add(size=1, location=xyz, rotation=(0, 0, yaw))
        obj = bpy.context.object
        obj.dimensions = dims
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        self.finish_part(obj, color, glass, bevel)
        return obj

    def rod(self, a, b, radius, color, sides=10):
        start, end = Vector(a), Vector(b)
        direction = end - start
        bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=radius, depth=direction.length, location=(start + end) / 2)
        obj = bpy.context.object
        obj.rotation_euler = direction.to_track_quat('Z', 'Y').to_euler()
        self.finish_part(obj, color, smooth=True)

    def rail(self, points, radius, color):
        for a, b in zip(points, points[1:]):
            self.rod(a, b, radius, color)

    def panel(self, vertices, faces, color, glass=False, smooth=False):
        mesh = bpy.data.meshes.new('Pattern')
        mesh.from_pydata(vertices, [], faces)
        mesh.update()
        obj = bpy.data.objects.new('Pattern', mesh)
        bpy.context.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        self.finish_part(obj, color, glass, smooth=smooth)

    def leaf(self, center, extent, angle, color):
        # Folded four/five-sided leaf prism with a central raised vein.
        long = Vector((cos(angle), sin(angle), .22)).normalized() * extent
        wide = Vector((-sin(angle), cos(angle), .0)) * extent * .54
        mid = Vector(center)
        vertices = [mid - long, mid - wide, mid + long, mid + wide, mid + Vector((0, 0, extent * .27))]
        self.panel(vertices, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], color)

    def save(self, path):
        bpy.ops.object.select_all(action='DESELECT')
        for obj in self.parts:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = self.parts[0]
        bpy.ops.object.join()
        obj = bpy.context.object
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        obj.name = path.stem
        obj.data.name = obj.name
        if obj.data.validate():
            raise ValueError(f'Invalid mesh pattern: {path.stem}')
        obj.data.calc_loop_triangles()
        print(f'CITY_PROP {path.stem}: {len(obj.data.loop_triangles)} triangles')
        bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True)


def bedding(m, flowering):
    rng = Random(2406 if flowering else 840)
    m.box((0, 0, .12), (2.38, .82, .24), SHELL, .070)
    m.box((0, 0, .238), (2.43, .86, .11), 'eeece0', .036)
    m.box((0, 0, .302), (2.20, .69, .04), '575649', .024)
    shades = ['315c52', '43725a', '4b886c', '71a87c', '8fb082', '699772']
    for lane in range(3):
        for step in range(15):
            x = (step-7)*.148 + rng.uniform(-.06, .06)
            y = (lane-1)*.21 + rng.uniform(-.045, .045)
            top = .45 + .18 * (1 - (lane-1)**2) + rng.uniform(-.03, .16)
            for layer in range(3):
                m.leaf((x, y, top-layer*.086), rng.uniform(.135, .209), rng.uniform(0, 2*pi), rng.choice(shades))
            if flowering and (lane+step) % 2 == 0:
                for idx in range(5):
                    angle = idx * 2*pi/5
                    m.leaf((x + .042*cos(angle), y + .042*sin(angle), top+.08), .061, angle,
                           [PINK, 'f0b6a8', 'ecd090', 'e9d8dc'][step%4])


def lamp(m):
    m.rod((0,0,0), (0,0,.22), .18, TRIM, 12)
    m.rod((0,0,.20), (0,0,3.94), .066, TRIM, 12)
    m.rod((0,0,.19), (0,0,.54), .094, GREEN, 12)
    m.rail([(0,0,3.66), (0,-.17,4.01), (0,-.46,4.14), (0,-.94,4.10)], .042, TRIM)
    m.box((0,-.94,4.075), (.34,.44,.10), TRIM, .045)
    m.box((0,-.94,4.012), (.28,.36,.034), IVORY, .018)
    m.box((0,.001,.86), (.16,.024,.27), MINT, .009)


def signal(m):
    m.rod((0,0,0), (0,0,.22), .15, TRIM)
    m.rod((0,0,.15), (0,0,3.49), .071, TRIM)
    m.rail([(0,0,3.39),(.30,0,3.58),(1.22,0,3.58)], .056, TRIM)
    m.box((1.10,-.075,3.52), (.62,.22,.29), BLACK, .045)
    for i,(x,color) in enumerate(zip((.89,1.10,1.31),('529679','b48d4e','ed736c'))):
        m.rod((x,-.20,3.52),(x,-.239,3.52), .070, color, 16)
        m.box((x,-.214,3.60), (.137,.12,.027), TRIM, .009)
    m.box((0,-.108,1.30), (.24,.13,.34), TRIM, .030)
    m.box((0,-.185,1.33), (.124,.028,.186), '82cfac', .022)
    m.box((0,-.09,.90), (.11,.039,.11), OCHRE, .025)


def bench(m, sheltered=False):
    for x in [-.96, .96]:
        m.rail([(x,.32,.04), (x,.26,.42), (x,-.23,.44), (x,-.28,.13)], .042, TRIM)
        m.rail([(x,.28,.40), (x,.29,.76), (x,.32,.94)], .032, TRIM)
        m.rail([(x,-.22,.50), (x,-.22,.71), (x,.17,.71)], .037, GREEN)
    for i in range(6):
        m.box((0,-.25+i*.103,.477), (2.35,.083,.060), WOOD if i%2==0 else 'c39765', .017)
    for index in range(4):
        m.box((0,.281+index*.020,.645+index*.084), (2.36,.05,.068), WOOD, .011)
    if sheltered:
        for x in [-1.32,1.32]:
            m.rod((x,.44,.02),(x,.44,2.32), .052, TRIM)
            m.rail([(x,.49,2.19),(x,.12,2.36),(x,-.82,2.41)], .039, TRIM)
        m.box((0,-.14,2.395), (2.82,1.36,.09), MINT, .085)


def shelter(m):
    m.box((0,0,.064), (6.15,3.10,.128), SHELL, .055)
    for x in [-2.76,0,2.76]:
        m.rod((x,1.22,.06), (x,1.22,3.10), .092, TRIM, 12)
        m.rail([(x,1.36,3.02),(x,.68,3.32),(x,-.14,3.37),(x,-.98,3.27),(x,-1.47,3.04)], .064, TRIM)
    for x in [-1.38,1.38]:
        m.box((x,1.21,1.40), (2.62,.036,2.34), GLASS, .009, glass=True)
        for y in [-.99,-.49,.03,.55,1.03]:
            h = 3.37 - .17*y*y
            m.box((x,y,h), (2.69,.50,.045), ICE, .024)
    for z in [.22,2.59]:
        m.rod((-2.80,1.22,z),(2.80,1.22,z), .036, TRIM)
    for x in [-1.70,.0,1.70]:
        m.box((x,.93,.55), (1.55,.41,.080), WOOD, .032)
        m.box((x,.93,.31), (.14,.21,.44), TRIM, .016)
    m.rod((-2.94,-1.38,3.04),(2.94,-1.38,3.04), .060, TRIM)
    m.box((0,-1.399,3.045), (4.15,.087,.26), GREEN, .032)
    for x in [-1.6,0,1.6]:
        m.box((x,-1.447,2.989), (1.46,.024,.035), IVORY, .009)


def bikes(m):
    for xpos in [-1.10,0,1.10]:
        m.rail([(xpos,-.20,.03),(xpos,-.20,.91),(xpos,.25,.91),(xpos,.25,.03)], .034, TRIM)
    for i,xpos in enumerate([-.86,.32]):
        color = ['5c929e','ba7664'][i]
        circles = []
        for y in [-.65,.65]:
            circle = [(xpos,y+.323*cos(i*pi/12),.345+.323*sin(i*pi/12)) for i in range(25)]
            m.rail(circle,.023,BLACK)
            for j in range(6):
                m.rod((xpos,y,.345),circle[j*4],.008,'a1b7bc',6)
        a=(xpos,-.65,.345); b=(xpos,.03,.34); c=(xpos,.27,.89); d=(xpos,-.36,.84); e=(xpos,.65,.345)
        for u,v in [(a,b),(b,c),(a,c),(b,d),(c,d),(c,e)]:
            m.rod(u,v,.019,color)
        m.rod(d,(xpos,-.43,1.02),.020,TRIM)
        m.rod((xpos-.20,-.44,1.018),(xpos+.19,-.44,1.018),.017,BLACK)
        m.box((xpos,.31,.942),(.19,.251,.057),BLACK,.027)


def vending(m):
    m.box((-.68,0,1.02), (1.21,.78,2.04), 'e0e8e8', .067)
    m.box((-.68,-.411,1.29), (.93,.056,1.18), '405a70', .038)
    for row in range(4):
        z=.88+row*.245
        m.box((-.68,-.435,z-.091), (.876,.05,.045), '7ca8b7', .009)
        for col in range(5):
            x=-1.025+col*.174
            m.rod((x,-.442,z-.055),(x,-.442,z+.07),.046,['f0b168','9bc7ba','edabab','a7cde8','d2c877'][(row*3+col)%5],10)
            m.rod((x,-.442,z+.07),(x,-.442,z+.084),.045,'e3e7d8',10)
    m.box((-.68,-.500,1.29), (.92,.020,1.17), GLASS, .027, glass=True)
    m.box((-.68,-.419,.34), (.76,.065,.26), BLACK, .019)
    m.box((-.68,-.472,.265), (.65,.088,.056), ICE, .010)
    m.box((.67,0,.97), (.66,.31,1.94), MINT, .076)
    m.box((.67,-.169,1.18), (.53,.036,1.13), BLACK, .037)
    for x,z,ww in [(.67,1.54,.37),(.67,1.35,.27),(.61,1.12,.18),(.74,.91,.19)]:
        m.box((x,-.195,z), (ww,.018,.070), '84bbaf', .018)


def shop_awning(m):
    m.box((0,.035,2.74), (4.22,.17,.55), TRIM, .065)
    m.box((0,-.067,2.74), (3.99,.047,.37), SHELL, .046)
    m.box((0,-.100,2.74), (1.08,.014,.038), MINT, .005)
    for i in range(12):
        x=-1.98+i*.36
        color=MINT if i%2==0 else IVORY
        m.panel([(x,.04,2.46),(x+.36,.04,2.46),(x+.36,-1.08,2.11),(x,-1.08,2.11)],[(0,1,2,3)],color)
        m.box((x+.18,-1.082,2.07), (.35,.065,.155), color, .031)
    for x in [-2.04,2.04]:
        m.rail([(x,.07,1.68),(x,-1.05,2.10),(x,.07,2.46)], .028, TRIM)


def cafe_set(m):
    m.rod((0,0,0),(0,0,2.81),.033,TRIM)
    m.rod((0,0,.744),(0,0,.803),.63,WOOD,32)
    m.rod((0,0,.801),(0,0,.82),.61,'c79c66',32)
    for idx in range(8):
        a=idx*pi/4
        b=(idx+1)*pi/4
        start=(cos(a)*1.42,sin(a)*1.42,2.23)
        end=(cos(b)*1.42,sin(b)*1.42,2.23)
        center=(cos(a)*.75,sin(a)*.75,2.64)
        other=(cos(b)*.75,sin(b)*.75,2.64)
        m.panel([(0,0,2.8),center,start,end,other],[(0,1,4),(1,2,3,4)], IVORY if idx%2==0 else 'a1bba9')
        m.rail([(0,0,2.77),center,start],.015,TRIM)
    for x in [-.96,.96]:
        direction=-1 if x<0 else 1
        m.box((x,0,.459),(.49,.46,.064),WOOD,.039)
        for y in [-.18,.18]:
            m.rail([(x-direction*.18,y,.035),(x-direction*.17,y,.41),(x+direction*.17,y,.43),
                    (x+direction*.19,y,.87)],.023,TRIM)
        for z in [.63,.77]:
            m.box((x+direction*.194,0,z),(.049,.43,.095),'c79c66',.017)


def rail_glass(m):
    for x in [-1.48,1.48]:
        m.box((x,0,.56), (.085,.12,1.12), TRIM, .019)
        m.box((x,0,.05), (.17,.21,.10), TRIM, .015)
    m.box((0,0,.64), (2.89,.035,.77), GLASS, .012, glass=True)
    m.rod((-1.53,0,1.14),(1.53,0,1.14),.046,TRIM)
    m.rod((-1.46,0,.20),(1.46,0,.20),.028,MINT)


def truss(m):
    # Five-meter repeat. Structural diagonal bracing and gullwing arc glazing.
    for y in [-2.28,2.28]:
        for x in [-2.44,2.44]:
            m.rod((x,y,-.12),(x,y,3.24), .104, TRIM)
        m.rod((-2.5,y,3.17),(2.5,y,3.17),.078,TRIM)
        m.rod((-2.5,y,.17),(2.5,y,.17),.045,MINT)
        m.rod((-2.42,y,1.30),(0,y,3.17),.047,TRIM)
        m.rod((0,y,3.17),(2.42,y,1.30),.047,TRIM)
        for x in [-1.24,1.24]:
            m.box((x,y,.66), (2.41,.026,.89), GLASS, .015, glass=True)
    arch=[(-2.30,3.20),(-1.57,3.56),(-.79,3.74),(0,3.80),(.79,3.74),(1.57,3.56),(2.30,3.20)]
    for x in [-2.46,2.46]:
        m.rail([(x,y,z) for y,z in arch], .081, TRIM)
    for (y,z),(yy,zz) in zip(arch,arch[1:]):
        m.panel([(-2.5,y,z),(2.5,y,z),(2.5,yy,zz),(-2.5,yy,zz)],[(0,1,2,3)],ICE)
        m.rod((-2.5,y,z),(2.5,y,z), .029, MINT)


def arcade(m):
    # One full column and one end column per repeat, spaced at the module joints.
    for x in [-2.25,2.25]:
        m.box((x,0,.32), (.46,.71,.64), SHELL, .055)
        m.box((x,0,1.51), (.32,.45,2.17), 'e6deca', .050)
        m.box((x,0,2.65), (.52,.61,.15), SHELL, .035)
    arch=[(-2.25+4.50*i/16, 2.69+1.53*sin(i*pi/16)) for i in range(17)]
    for i, ((x,z),(xx,zz)) in enumerate(zip(arch,arch[1:])):
        # Cut arch stones follow the swept profile with straight planar faces.
        t=.024
        xa, za = x+(xx-x)*t, z+(zz-z)*t
        xb, zb = xx-(xx-x)*t, zz-(zz-z)*t
        span=[(xa,za-.082),(xb,zb-.082),(xb,zb+.094),(xa,za+.094)]
        vertices=[(value_x,y,value_z) for y in (-.30,.30) for value_x,value_z in span]
        faces=[(0,1,2,3),(7,6,5,4),(4,5,1,0),(5,6,2,1),(6,7,3,2),(7,4,0,3)]
        m.panel(vertices, faces, 'ceab90' if i%3==0 else SHELL)
    m.box((0,0,4.245),(.36,.56,.31),OCHRE,.053)


def clockface(m):
    m.rod((0,.055,0),(0,-.10,0),1.28,TRIM,48)
    m.rod((0,-.103,0),(0,-.152,0),1.17,'ede0bd',48)
    for idx in range(48):
        a=idx*pi/24
        r=.95 if idx%4==0 else 1.04
        x,z=sin(a)*r, cos(a)*r
        m.rod((x,-.170,z),(x+sin(a)*.068,-.172,z+cos(a)*.068), .024 if idx%4==0 else .012,TRIM,6)
    m.rod((0,-.196,0),(.34,-.196,.51),.058,BLACK,8)
    m.rod((0,-.205,0),(-.37,-.205,.73),.036,BLACK,8)
    m.rod((0,-.188,0),(0,-.231,0),.092,OCHRE,16)


def campus_bay(m):
    m.box((0,.086,2.08), (4.86,.26,4.16), BRICK, .045)
    for left in [-1.48,0,1.48]:
        m.box((left,-.076,2.35), (1.26,.10,2.68), SHELL, .045)
        m.box((left,-.144,2.36), (1.06,.056,2.40), '78aabb', .024)
        m.rod((left,-.180,1.19),(left,-.180,3.52),.020,SHELL,6)
        for z in [1.88,2.62,3.08]:
            m.rod((left-.54,-.186,z),(left+.54,-.186,z), .023, SHELL,6)
        m.box((left,-.208,1.143),(1.24,.170,.094),SHELL,.023)
    for z in [.18,.59,3.87,4.07]:
        m.box((0,-.07,z),(4.98,.21,.11), SHELL if z>3.8 else 'bd8a77', .023)
    for row in range(4):
        for col in range(7):
            x=-2.06+col*.66+(row%2)*.12
            m.box((x,-.059,.33+row*.17),(.59,.037,.143),[BRICK,'b17b6e','b78371'][((row*2)+col)%3],.01)


ASSETS={
    'hedge':lambda m:bedding(m,False), 'flowerbed':lambda m:bedding(m,True),
    'lamp':lamp, 'signal':signal, 'bench':bench, 'sheltered_bench':lambda m:bench(m,True),
    'station_shelter':shelter, 'bike_rack':bikes, 'vending':vending, 'shop_awning':shop_awning, 'cafe_set':cafe_set,
    'glass_rail':rail_glass, 'bridge_truss':truss, 'arcade_arch':arcade, 'clockface':clockface, 'campus_bay':campus_bay,
}


def main():
    args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    root=Path(args[0]).resolve() if args else Path(__file__).resolve().parents[2]
    destination=root/'art'/'city'
    destination.mkdir(parents=True, exist_ok=True)
    for asset_id in args[1:] or ASSETS:
        module=Module()
        ASSETS[asset_id](module)
        module.save(destination/f'{asset_id}.glb')


if __name__ == '__main__':
    main()
