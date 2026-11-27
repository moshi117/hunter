"""Tailor the in-repository skinned anime meshes and export the pedestrian cast.

blender -b --python tools/art/export_street_cast.py -- [repository root] [role ...]
The input assets are the two committed *_refined.glb files. Coordinates used by
the accessory patterns are Blender rest coordinates (front -Y, up +Z).
"""

from math import cos, pi, sin
from pathlib import Path
import sys

import bpy
from mathutils import Vector


FEMALE = 'shiramine_shiori_refined'
MALE = 'kuse_ritsu_refined'
CAST = {
    'student_female': (FEMALE, 1.59, '30263d', 'fae0d4', '6c834d', '85a9c6', '293751', 'cb6470'),
    'student_male': (MALE, 1.72, '54463f', 'efcbbb', '665239', '6689a5', '283c54', 'bf9063'),
    'researcher': (MALE, 1.67, '243b3f', 'f2d2c5', '63816f', 'e8f1f1', '354b58', '75b9ad'),
    'shopkeeper': (FEMALE, 1.66, '874736', 'f0c9ae', '997036', 'ece1c8', '315353', '873b4d'),
    'volunteer': (FEMALE, 1.64, '283750', 'f2d1bf', '537a8b', '579e98', '304855', 'e8b557'),
    'port_engineer': (MALE, 1.81, '2b3339', 'ce9c7b', '634a34', '353f58', '293b54', 'e99339'),
}
DETAILS = {
    'Face', 'Neck', 'Ears', 'Eyes', 'Eyebrows and lashes', 'Lips', 'Face details',
    'Hair foundation', 'Hair locks', 'Fine hair strands', 'Face', 'Hair_foundation',
    'Eyebrows', 'Eyelash', 'Sclera', 'Iris', 'Catchlights', 'Lip line', 'Lip lower',
    'Collar edge', 'Collar stand', 'Folded lapel', 'Blouse', 'V-neck vest',
    'Vest bound edges', 'Pleated skirt', 'Safety shorts', 'Neckerchief', 'Neckerchief knot',
    'Sleeve_L', 'Sleeve_R', 'Sleeve cuff L', 'Sleeve cuff R', 'Arms', 'Legs', 'Hands',
    'Folded socks', 'Loafer sole', 'Loafer upper', 'Enamel comb',
}


def linear(hex_color):
    rgb = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple((v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for v in rgb) + (1.0,)


def select(objects):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def tailor(obj, role, female):
    hair = obj.name.startswith(('Hair', 'Fine hair'))
    world = obj.matrix_world.copy()
    local = world.inverted()
    for vert in obj.data.vertices:
        p = world @ vert.co
        if female and obj.name == 'Hair_foundation':
            # Bring the long reference silhouette up into a bob or a close ponytail cap.
            if p.z < 1.48:
                p.z = 1.48 + (p.z - 1.48) * {'student_female': 0.31, 'volunteer': 0.23, 'shopkeeper': 0.36}[role]
                if role == 'volunteer':
                    p.y *= 0.76
                if role == 'shopkeeper':
                    p.x += (1.48 - p.z) * 0.15
        elif female and role in {'volunteer', 'shopkeeper'} and obj.name == 'Arms':
            axis = (1.0 if p.x >= 0.0 else -1.0) * (0.168 + (1.15 - p.z) * 0.145)
            p.x = axis + (p.x - axis) * 1.28
            p.y *= 1.27
        elif hair and role in {'researcher', 'shopkeeper', 'port_engineer'}:
            # Distinct profile and hairline on the shared adult head topology.
            if role == 'port_engineer':
                p.z = min(p.z, 1.826)
                p.x *= 0.84
            elif role == 'researcher':
                # Keep the crown above the reference scalp when seen in profile.
                p.x *= 1.02
                p.z += max(0.0, p.z - 1.70) * 0.08
            else:
                p.x = p.x * 0.96 + max(0.0, p.z - 1.68) * 0.17
                p.z = 1.65 + (p.z - 1.65) * 0.84
        if not female and obj.name.startswith(('Day_Lab coat', 'Day_Patch pockets')):
            hem = {'student_male': 1.01, 'researcher': 0.89}.get(role, 0.99)
            if p.z < 1.19:
                p.z = hem + (p.z - 0.694) * (1.19 - hem) / (1.19 - 0.694)
        if not female and obj.name.startswith('Trousers -'):
            side = -1.0 if obj.name.endswith('Left') else 1.0
            p.x -= side * 0.015 * max(0.0, 1.0 - abs(p.x) / 0.048) * min(1.0, max(0.0, (p.z - 0.73) / 0.10))
            p.z -= max(0.0, 0.22 - p.z) * 0.19
        if role == 'port_engineer' and obj.name.startswith(('Trousers', 'Day_Sleeve')):
            p.x *= 1.045
        if role == 'shopkeeper' and obj.name in {'Face', 'Ears', 'Eyes', 'Eyebrows and lashes', 'Lips', 'Face details'}:
            p.x *= 1.075
        vert.co = local @ p


def pigment(role, name, material):
    _, _, hair, skin, iris, top, bottom, accent = CAST[role]
    key = material.lower()
    if name == 'Arms' and role in {'volunteer', 'shopkeeper'}:
        return top
    if 'skin' in key:
        return skin
    if 'iris' in key:
        return iris
    if 'eye white' in key or name in {'Sclera', 'Catchlights'}:
        return 'fff4e8'
    if 'pupil' in key or name in {'Eyebrows', 'Eyelash', 'Eyebrows and lashes'}:
        return '352d38'
    if 'lip' in key or name.startswith('Lip'):
        return 'a26766'
    if 'hair' in key or name.startswith(('Hair', 'Fine hair')):
        return hair
    if name in {'Neckerchief', 'Neckerchief knot', 'Enamel comb'}:
        return accent
    if name == 'Blouse' and role == 'volunteer':
        return top
    if name in {'Blouse', 'Collar edge', 'Collar stand', 'Folded lapel'}:
        return 'f4eee3'
    if name.startswith(('Day_Knit', 'Ribbed knit')):
        return {'researcher': '274b50', 'port_engineer': top}.get(role, 'ede6d9')
    if name.startswith(('Trousers', 'Pleated skirt', 'Safety shorts', 'Day_Waistband')):
        return bottom
    if 'sock' in name:
        return 'e8e9e8'
    if 'Sneakers' in name or name.startswith('Loafer'):
        return '393242' if role != 'port_engineer' else '252d30'
    if name.startswith('Day_ID'):
        return accent
    if name.startswith('Sleeve cuff'):
        return 'ece9dc'
    return top


def paint(obj, color_at):
    layer = obj.data.color_attributes.new(name='CastColors', type='BYTE_COLOR', domain='CORNER')
    for poly in obj.data.polygons:
        color = linear(color_at(poly))
        for idx in poly.loop_indices:
            layer.data[idx].color = color


def rigid_part(rig, parts, name, coords, faces, bone, color, bevel=0.0):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(coords, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.parent = rig
    group = obj.vertex_groups.new(name=bone)
    group.add(list(range(len(mesh.vertices))), 1.0, 'REPLACE')
    skin = obj.modifiers.new('Skin', 'ARMATURE')
    skin.object = rig
    if bevel:
        select([obj])
        rim = obj.modifiers.new('Rounded seams', 'BEVEL')
        rim.width = bevel
        rim.segments = 2
        obj.modifiers.move(len(obj.modifiers) - 1, 0)
        bpy.ops.object.modifier_apply(modifier=rim.name)
        for poly in obj.data.polygons:
            poly.use_smooth = True
        normals = obj.modifiers.new('Weighted normals', 'WEIGHTED_NORMAL')
        normals.keep_sharp = True
        obj.modifiers.move(len(obj.modifiers) - 1, 0)
        bpy.ops.object.modifier_apply(modifier=normals.name)
    paint(obj, lambda _: color)
    parts.append(obj)


def case(rig, parts, name, center, size, bone, color, corner=0.007):
    verts = [tuple(c + s * n / 2 for c, s, n in zip(center, size, signs))
             for signs in ((-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1))]
    faces = [(3,2,1,0),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7),(4,5,6,7)]
    rigid_part(rig, parts, name, verts, faces, bone, color, corner)


def tape(rig, parts, name, path, width, bone, color):
    verts = []
    for i, point in enumerate(path):
        tangent = Vector(path[min(i + 1, len(path) - 1)]) - Vector(path[max(i - 1, 0)])
        edge = Vector((tangent.z, 0, -tangent.x)).normalized() * width * 0.5
        verts.extend([Vector(point) - edge, Vector(point) + edge])
    faces = [(2*i, 2*i+1, 2*i+3, 2*i+2) for i in range(len(path)-1)]
    # Straps may turn around the shoulder, so retain their back face.
    rigid_part(rig, parts, name, verts, faces + [tuple(reversed(f)) for f in faces], bone, color)


def cap_or_tail(rig, parts, role):
    if role == 'port_engineer':
        rings = [(1.799, .126, .151),(1.811,.125,.146),(1.824,.102,.099),(1.876,.095,.090),
                 (1.919,.061,.067),(1.932,.016,.024)]
        offset = 0.008
        colors = ['d3dcd9', 'f1eee0']
    else:
        # The ponytail follows a backward curve and finishes in two tapered ends.
        rings = [(1.52,.034,.025),(1.46,.043,.035),(1.383,.047,.026),(1.29,.035,.02),(1.231,.013,.012),(1.197,.002,.002)]
        offset = 0.12
        colors = ['576d82' if role == 'volunteer' else '648286', CAST[role][2]]
        if role == 'researcher':
            rings = [(z+.27,x,y) for z,x,y in rings]
    verts = []
    faces = []
    for i, (z, rx, ry) in enumerate(rings):
        for j in range(20):
            a = j * 2 * pi / 20
            center_y = offset if role == 'port_engineer' else offset + 0.016 * i
            verts.append((rx*cos(a), center_y + ry*sin(a), z))
        if i:
            for j in range(20):
                nxt = (j+1)%20
                faces.append(((i-1)*20+j,(i-1)*20+nxt,i*20+nxt,i*20+j))
    if role != 'port_engineer':
        faces = [tuple(reversed(f)) for f in faces]
    rigid_part(rig, parts, 'Helmet' if role == 'port_engineer' else 'Ponytail', verts, faces, 'head', colors[1])
    obj = parts[-1]
    for poly in obj.data.polygons:
        poly.use_smooth = True
    col = obj.data.color_attributes['CastColors']
    for poly in obj.data.polygons:
        if poly.index < (20 if role == 'port_engineer' else 10):
            for loop in poly.loop_indices:
                col.data[loop].color = linear(colors[0])


def accessories(rig, parts, role):
    _, _, _, _, _, top, bottom, accent = CAST[role]
    if role == 'student_female':
        case(rig, parts, 'School backpack', (0,.136,1.065), (.238,.151,.30), 'chest', '2c3b58', .026)
        case(rig, parts, 'Backpack face pocket', (0,.215,1.013), (.174,.038,.118), 'chest', '516887', .012)
        for side in (-1,1):
            tape(rig, parts, 'Padded strap', [(side*.086,.15,1.19),(side*.095,.046,1.291),(side*.103,-.046,1.26),
                                              (side*.097,-.089,1.103),(side*.106,-.062,.965)], .025, 'chest', '394b69')
            tape(rig, parts, 'Ribbon knot loops', [(0,-.096,1.215),(side*.041,-.096,1.226)], .027, 'chest', accent)
    elif role == 'student_male':
        tape(rig, parts, 'Satchel webbing', [(-.13,.045,1.52),(-.118,-.073,1.48),(-.079,-.12,1.36),
                                            (.03,-.126,1.23),(.14,-.08,1.09),(.191,.003,1.055)], .033, 'chest', accent)
        tape(rig, parts, 'Rear webbing', [(-.134,.049,1.52),(-.094,.139,1.41),(.016,.157,1.27),(.17,.124,1.075)], .033, 'chest', accent)
        case(rig, parts, 'Canvas crossbody satchel', (.19,.04,1.033), (.20,.173,.205), 'chest', 'aa784e', .021)
        case(rig, parts, 'Satchel flap', (.19,-.05,1.079), (.18,.024,.109), 'chest', accent, .01)
    elif role == 'researcher':
        cap_or_tail(rig, parts, role)
        for s in (-1,1):
            x = s*.037
            tape(rig, parts, 'Glasses', [(x-.026,-.096,1.748),(x+.026,-.096,1.748),
                 (x+.026,-.098,1.722),(x-.026,-.098,1.722),(x-.026,-.096,1.75)], .003, 'head', '172d36')
        tape(rig, parts, 'Glasses bridge', [(-.012,-.098,1.739),(.012,-.098,1.739)], .0035, 'head', '172d36')
        case(rig, parts, 'Slim tablet', (.286,-.037,.925), (.113,.027,.205), 'hand.R', '394e61', .008)
        case(rig, parts, 'Tablet glass', (.286,-.052,.925), (.097,.003,.178), 'hand.R', '647987', .001)
    elif role == 'shopkeeper':
        # Cut bib and waist panel with rounded corners, following the front of the shirt.
        a=[(-.074,-.106,1.195),(.074,-.106,1.195),(.112,-.115,1.035),(.145,-.126,.753),
           (-.145,-.126,.753),(-.112,-.115,1.035)]
        b=[(x,y+.015,z) for x,y,z in a]
        rigid_part(rig, parts, 'Apron bib', a+b, [(5,4,3,2,1,0),(6,7,8,9,10,11)] +
                   [(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)], 'chest', bottom, .006)
        case(rig, parts, 'Apron pocket', (-.042,-.128,.929), (.111,.017,.079), 'chest', '476e64', .007)
        for s in (-1,1):
            tape(rig, parts, 'Apron shoulder loop', [(s*.064,-.107,1.182),(s*.084,-.046,1.294),
                 (s*.09,.059,1.281),(s*.08,.112,1.155),(s*.109,.091,1.002)], .023, 'chest', bottom)
            tape(rig, parts, 'Bow tie', [(0,-.085,1.247),(s*.042,-.084,1.254)], .029, 'chest', accent)
        case(rig, parts, 'Bow knot', (0,-.091,1.247), (.021,.017,.021), 'chest', 'a45760', .004)
    elif role == 'volunteer':
        cap_or_tail(rig, parts, role)
        case(rig, parts, 'Festival armband', (.177,-.003,1.114), (.090,.079,.042), 'upper_arm.L', accent, .007)
        case(rig, parts, 'Armband square', (.18,-.045,1.115), (.05,.008,.022), 'upper_arm.L', 'fff0c9', .002)
        case(rig, parts, 'Event radio clipboard', (-.231,-.025,.787), (.109,.028,.144), 'hand.R', 'e4e6dd', .008)
        case(rig, parts, 'Clipboard radio strip', (-.23,-.042,.83), (.086,.008,.039), 'hand.R', '53777d', .003)
        tape(rig, parts, 'Contrast zipper', [(0,-.079,1.246),(0,-.094,1.17),(0,-.102,1.082),
             (0,-.092,.995),(0,-.077,.899)], .009, 'chest', 'f0ede0')
        for side, bone in [(-1, 'upper_arm.R'), (1, 'upper_arm.L')]:
            tape(rig, parts, 'Track shoulder piping', [(side*.101,-.02,1.275),(side*.15,-.037,1.246),
                 (side*.187,-.046,1.17),(side*.201,-.047,1.115)], .016, bone, 'f0ede0')
    elif role == 'port_engineer':
        cap_or_tail(rig, parts, role)
        for s in (-1,1):
            tape(rig, parts, 'Reflective shoulder webbing', [(s*.097,-.073,1.525),(s*.099,-.105,1.455),
                 (s*.101,-.13,1.29),(s*.106,-.131,1.135)], .038, 'chest', 'ffedbe')
        tape(rig, parts, 'Reflective chest stripe', [(-.178,-.067,1.244),(-.155,-.114,1.244),
             (-.083,-.139,1.244),(.083,-.139,1.244),(.155,-.114,1.244),(.178,-.067,1.244)], .030, 'chest', 'f5edce')
        tape(rig, parts, 'Reflective waist stripe', [(-.172,-.064,1.047),(-.144,-.106,1.047),
             (0,-.142,1.047),(.144,-.106,1.047),(.172,-.064,1.047)], .024, 'chest', 'eee6d1')
        case(rig, parts, 'Canvas equipment pouch', (-.17,.005,1.012), (.143,.132,.148), 'hips', '374754', .017)
        case(rig, parts, 'Pouch closure', (-.171,-.067,1.038), (.077,.025,.055), 'hips', '69777c', .006)


def included(name, female, role):
    if female:
        if role in {'volunteer', 'shopkeeper'} and name in {'Neckerchief', 'Neckerchief knot', 'Enamel comb', 'Vest bound edges'}:
            return False
        if role == 'shopkeeper' and name == 'V-neck vest':
            return False
        return name in DETAILS
    if name.startswith(('Night_', 'Fingernails', 'Icosphere')):
        return False
    if name.startswith('Day_'):
        keep = ('Day_Knit', 'Day_Sleeve', 'Day_Sneakers', 'Day_Waistband')
        if role != 'shopkeeper':
            keep += ('Day_Lab coat -', 'Day_Folded lapels', 'Day_Coat buttons')
        if role == 'researcher':
            keep += ('Day_ID', 'Day_Patch pockets')
        return name.startswith(keep)
    return name in DETAILS or name.startswith(('Hands', 'Trousers', 'Ribbed knit'))


def export(root, role):
    base, height, *_ = CAST[role]
    female = base == FEMALE
    folder = root / 'art' / 'characters'
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(folder / (base + '.glb')))
    rig = next(obj for obj in bpy.context.scene.objects if obj.type == 'ARMATURE')
    rig.data.pose_position = 'REST'
    for track in list(rig.animation_data.nla_tracks):
        if track.name not in {'Idle', 'Walk', 'Punch1', 'Punch2', 'Stagger', 'Talk'}:
            rig.animation_data.nla_tracks.remove(track)
    bpy.context.view_layer.update()
    parts = []
    for obj in list(bpy.context.scene.objects):
        if obj.type != 'MESH':
            continue
        if not included(obj.name, female, role):
            bpy.data.objects.remove(obj, do_unlink=True)
            continue
        tailor(obj, role, female)
        name = obj.name
        if len(obj.data.polygons) > 190:
            select([obj])
            decimate = obj.modifiers.new('Street silhouette budget', 'DECIMATE')
            detail = name in {'Face', 'Hair_foundation', 'Hair foundation'}
            decimate.ratio = (0.39 if female else 0.28) if detail else (0.24 if female else 0.16)
            obj.modifiers.move(len(obj.modifiers) - 1, 0)
            bpy.ops.object.modifier_apply(modifier=decimate.name)
        color = lambda poly: pigment(role, name, obj.data.materials[poly.material_index].name)
        paint(obj, color)
        parts.append(obj)
    accessories(rig, parts, role)
    if role == 'port_engineer':
        # The lining keeps a shaded separation between the orange vest and the shirt below.
        for obj in parts:
            if obj.name.startswith(('Day_Lab coat -', 'Day_Folded')):
                for entry in obj.data.color_attributes['CastColors'].data:
                    entry.color = linear(CAST[role][-1])
    select(parts)
    bpy.ops.object.join()
    mesh = bpy.context.object
    mesh.name = 'Street_' + role
    mesh.data.name = mesh.name
    mesh.data.materials.clear()
    mat = bpy.data.materials.new('Street_Cel_Pigment')
    mat.use_nodes = True
    vertex = mat.node_tree.nodes.new('ShaderNodeVertexColor')
    vertex.layer_name = 'CastColors'
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value = .87
    mat.node_tree.links.new(vertex.outputs['Color'], shader.inputs['Base Color'])
    mesh.data.materials.append(mat)
    for polygon in mesh.data.polygons:
        polygon.material_index = 0
    mesh.data.calc_loop_triangles()
    triangles = len(mesh.data.loop_triangles)
    if triangles > 12500:
        raise ValueError(f'{role}: {triangles} triangles exceeds crowd budget')
    rig.name = 'StreetRig'
    rig.scale *= height / (1.61 if female else (1.932 if role == 'port_engineer' else 1.897))
    if role == 'researcher':
        rig.scale.x *= 0.90
    rig.data.pose_position = 'POSE'
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(folder / ('npc_' + role + '.glb')), export_format='GLB',
                              use_selection=True, export_animation_mode='NLA_TRACKS',
                              export_skins=True, export_morph=False)
    print(f'STREET_CAST {role}: {triangles} triangles, {len(rig.data.bones)} bones')


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
    project = Path(args[0]).resolve() if args else Path(__file__).resolve().parents[2]
    for person in args[1:] or CAST:
        export(project, person)
