"""Refit the rigged cast with Blender 4.5 using the approved turnaround sheets.

blender -b -t 4 --python tools/art/refine_turnaround_cast.py -- Kuse-Ritsu-Expanded.blend art/kuse-ritsu.glb shiramine_shiori.glb enemy_captain.glb art/characters
The three inputs are the existing rig sources. No action or rest bone is rebuilt.
For animation-preserving close-up adjustments applied to the existing refined pair:
blender -b --python tools/art/refine_turnaround_cast.py -- --closeup-pair baseline/art/characters output/art/characters
"""

import argparse
import json
from math import atan2, cos, sin
from pathlib import Path
import struct
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector


def lerp(a, b, t):
    return a + (b - a) * t


def ease(low, high, value):
    t = max(0, min(1, (value - low) / (high - low)))
    return t * t * (3 - 2 * t)


def move_vertices(obj, sculpt):
    transform = obj.matrix_world.copy()
    inverse = transform.inverted()
    for vertex in obj.data.vertices:
        vertex.co = inverse @ sculpt(transform @ vertex.co)
    obj.data.update()


def sculpt_hair(point, strength):
    angle = atan2(point.x, point.y - 0.008)
    fringe = ease(1.68, 1.83, point.z)
    # Lift existing sections independently to break the single dome silhouette.
    lift = (0.016 + 0.022 * sin(2.8 * angle + 0.23) + 0.013 * cos(5.4 * angle)) * fringe
    point.x *= 1.0 + strength * 0.057 * sin(2.2 * angle + 0.7)
    point.z += strength * lift
    point.y -= strength * 0.013 * fringe * sin(2.0 * angle + 0.6)
    return point


def fit_hair_foundation(p):
    # Keep the cap behind the forehead in the opening between the fringe locks.
    front = 1 - ease(-0.067, -0.022, p.y)
    center = 1 - ease(0.046, 0.071, abs(p.x))
    low = 1 - ease(1.784, 1.816, p.z)
    p.y += 0.028 * front * center * low
    return p


def polish_chin(obj):
    def round_profile(p):
        rounded = (1 - ease(1.576, 1.612, p.z)) * (1 - ease(0.017, 0.056, abs(p.x)))
        front = 1 - ease(-0.047, -0.014, p.y)
        underjaw = ease(-0.063, -0.032, p.y) * (1 - ease(-0.028, -0.014, p.y))
        p.z += (0.004 * front + 0.013 * underjaw) * rounded
        p.y += 0.007 * rounded * front
        p.x *= 1 + 0.16 * rounded
        return p

    move_vertices(obj, round_profile)
    mesh = obj.data
    basis = obj.matrix_world.to_3x3()
    inv_normal = basis.transposed()
    normals = []
    for loop in mesh.loops:
        p = obj.matrix_world @ mesh.vertices[loop.vertex_index].co
        blend = (1 - ease(1.592, 1.632, p.z)) * (1 - ease(-0.042, -0.018, p.y))
        forward = inv_normal @ Vector((p.x * 8.0, -1.0, -0.30))
        normal = mesh.corner_normals[loop.index].vector
        normals.append(normal.lerp(forward.normalized(), blend * 0.72).normalized())
    mesh.normals_split_custom_set(normals)


def fit_neck_to_jaw(p):
    upper = ease(1.56, 1.619, p.z)
    p.y -= 0.010 * upper * ease(0.004, 0.047, p.y)
    p.z += 0.008 * upper * ease(0.000, 0.043, p.y)
    return p


def fit_eyes(p):
    # Scale the whites, irises, and eyelid rims together to keep their contours registered.
    eye = 1 - ease(1.708, 1.717, p.z)
    pivot = -0.036 if p.x < 0 else 0.036
    p.x = pivot + (p.x - pivot) * (1 + 0.09 * eye)
    p.z = 1.698 + (p.z - 1.698) * (1 + 0.25 * eye)
    p.y -= 0.002 * eye
    return p


def round_coat_shoulder(p):
    # Ease the flat top of the sleeve into the slope of the upper arm.
    outer = ease(0.125, 0.239, abs(p.x))
    top = ease(1.40, 1.498, p.z)
    p.z -= 0.017 * outer * top
    p.x *= 1 - 0.025 * outer * top
    return p


def fit_sleeve_shoulder(p):
    p = round_coat_shoulder(p)
    join = ease(1.420, 1.485, p.z) * (1 - ease(0.197, 0.236, abs(p.x)))
    p.x *= 1 - 0.075 * join
    p.z += 0.005 * join
    return p


def material(name, color, roughness=0.72):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = mat.diffuse_color
    shader.inputs['Roughness'].default_value = roughness
    return mat


def duplicate(obj, name):
    result = obj.copy()
    result.data = obj.data.copy()
    result.name = name
    bpy.context.collection.objects.link(result)
    return result


def rigid_weights(obj, rig, bone):
    obj.vertex_groups.clear()
    group = obj.vertex_groups.new(name=bone)
    group.add(list(range(len(obj.data.vertices))), 1.0, 'REPLACE')
    for modifier in list(obj.modifiers):
        if modifier.type == 'ARMATURE':
            obj.modifiers.remove(modifier)
    modifier = obj.modifiers.new('Skin', 'ARMATURE')
    modifier.object = rig


def jacket_point(point, side):
    height = point.z
    point.z = 1.003 + (height - 0.694) * 0.637
    front = 1 - ease(-0.068, 0.012, point.y)
    edge = 1 - ease(0.040, 0.148, abs(point.x))
    # Overlapping front follows the asymmetrical closure in the night sheet.
    closure = (0.091 if side < 0 else 0.059) * front * edge
    point.x -= side * closure
    point.y -= front * (0.024 if side < 0 else 0.014)
    point.y += ease(0.03, 0.15, point.y) * -0.019
    point.x *= lerp(0.91, 1.0, ease(1.003, 1.33, point.z))
    return point


def apply_original_palette(path):
    with path.open('rb') as stream:
        magic, version, _, length, kind = struct.unpack('<4sIII4s', stream.read(20))
        if (magic, version, kind) != (b'glTF', 2, b'JSON'):
            raise ValueError(f'Expected a glTF 2.0 palette: {path}')
        contents = json.loads(stream.read(length))
    for source in contents['materials']:
        target = bpy.data.materials.get(source['name'])
        if target is None:
            continue
        palette = source.get('pbrMetallicRoughness', {})
        target.use_nodes = True
        tree = target.node_tree
        tree.nodes.clear()
        shader = tree.nodes.new('ShaderNodeBsdfPrincipled')
        shader.inputs['Base Color'].default_value = palette.get('baseColorFactor', (1, 1, 1, 1))
        shader.inputs['Roughness'].default_value = palette.get('roughnessFactor', 1.0)
        shader.inputs['Metallic'].default_value = palette.get('metallicFactor', 0.0)
        target.diffuse_color = shader.inputs['Base Color'].default_value
        tree.links.new(shader.outputs['BSDF'], tree.nodes.new('ShaderNodeOutputMaterial').inputs['Surface'])


def make_ritsu(source, palette):
    bpy.ops.wm.open_mainfile(filepath=str(source))
    rig = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
    apply_original_palette(palette)
    for name in ['Hair foundation', 'Hair locks', 'Fine hair strands']:
        move_vertices(bpy.data.objects[name], lambda p: sculpt_hair(p, 0.77))
    move_vertices(bpy.data.objects['Hair foundation'], fit_hair_foundation)
    def fit_nose(p):
        bridge = (1.0 - ease(0.010, 0.028, abs(p.x))) * ease(1.638, 1.654, p.z) * (1.0 - ease(1.669, 1.698, p.z))
        p.y += 0.0065 * bridge * (1.0 - ease(-0.087, -0.062, p.y))
        return p
    move_vertices(bpy.data.objects['Face'], fit_nose)
    polish_chin(bpy.data.objects['Face'])
    move_vertices(bpy.data.objects['Neck'], fit_neck_to_jaw)
    for name in ['Eyes', 'Eyebrows and lashes']:
        move_vertices(bpy.data.objects[name], fit_eyes)
    night_cloth = material('Night_Jacket', (0.059, 0.077, 0.124))
    night_trim = material('Night_Seam', (0.10, 0.13, 0.185))
    night_lining = material('Night_Deep', (0.026, 0.039, 0.065))

    for suffix, side in [('Left', -1), ('Right', 1)]:
        for stem, fabric in [('Lab coat', night_cloth), ('Lab coat lining', night_lining)]:
            old = bpy.data.objects[stem + ' - ' + suffix]
            new = duplicate(old, 'Night_' + stem + '_' + suffix)
            move_vertices(old, round_coat_shoulder)
            move_vertices(new, lambda p: jacket_point(p, side))
            new.data.materials[0] = fabric
            hips = new.vertex_groups['hips']
            tail = new.vertex_groups['coat.L' if side < 0 else 'coat.R']
            for v in new.data.vertices:
                tail_weight = next((g.weight for g in v.groups if g.group == tail.index), 0)
                hip_weight = next((g.weight for g in v.groups if g.group == hips.index), 0)
                if tail_weight > 0:
                    hips.add([v.index], min(1.0, tail_weight + hip_weight), 'REPLACE')
            tail.remove(list(range(len(new.data.vertices))))

        for stem, fabric in [('Sleeve', night_cloth), ('Sleeve cuffs', night_trim)]:
            old = bpy.data.objects[stem + ' - ' + suffix]
            new = duplicate(old, 'Night_' + stem + '_' + suffix)
            new.data.materials[0] = fabric
            if stem == 'Sleeve':
                def broaden_join(p):
                    shoulder = ease(1.26, 1.49, p.z)
                    p.x -= side * 0.022 * shoulder
                    p.y *= 1 + 0.22 * shoulder
                    return p
                move_vertices(new, broaden_join)
            # Public outfit has rolled cuffs, retaining the original full sleeves for nightwear.
            def roll_cuff(p):
                amount = 1 - ease(0.994, 1.25, p.z)
                p.z += 0.039 * amount
                p.x -= side * 0.009 * amount
                return p
            move_vertices(old, roll_cuff)
            if stem == 'Sleeve':
                move_vertices(old, fit_sleeve_shoulder)
            old.name = 'Day_' + old.name
        wrist = bpy.data.objects['Hands - ' + suffix]
        def extend_wrist(p):
            amount = ease(0.952, 1.014, p.z)
            p.z += 0.057 * amount
            p.x -= side * 0.009 * amount
            return p
        move_vertices(wrist, extend_wrist)
        wrist_bone = wrist.vertex_groups['hand.L' if side < 0 else 'hand.R']
        forearm_bone = wrist.vertex_groups['forearm.L' if side < 0 else 'forearm.R']
        for vertex in wrist.data.vertices:
            blend = ease(0.99, 1.057, (wrist.matrix_world @ vertex.co).z)
            if blend > 0.001:
                wrist_bone.add([vertex.index], 1 - blend, 'REPLACE')
                forearm_bone.add([vertex.index], blend, 'REPLACE')
        for stem in ['Sneakers', 'Laces']:
            shoe = bpy.data.objects[stem + ' - ' + suffix]
            boot = duplicate(shoe, 'Night_' + stem + '_' + suffix)
            def fit_boot(p):
                ankle = ease(-0.10, -0.018, p.y) * ease(0.052, 0.132, p.z)
                p.z += ankle * 0.070
                p.x = lerp(side * 0.102, p.x, 1.06)
                return p
            move_vertices(boot, fit_boot)
            shoe.name = 'Day_' + shoe.name

    gusset = duplicate(bpy.data.objects['Knit sweater'], 'Night_ShoulderGussets')
    def fit_gusset(p):
        wrap = ease(1.26, 1.47, p.z) * (1.0 - ease(1.47, 1.53, p.z))
        p.x *= 1.00 + 0.24 * wrap
        p.y *= 1.00 + 0.14 * wrap
        return p
    move_vertices(gusset, fit_gusset)
    gusset.data.materials[0] = night_lining
    bpy.data.objects['Knit sweater'].name = 'Day_Knit sweater'

    waistband = bpy.data.objects['Waistband']
    trouser_top = duplicate(waistband, 'Night_Waistband')
    def fit_waist(p):
        p.z = 0.96 + (p.z - 0.902) * 0.59
        p.y *= 0.86
        return p
    move_vertices(trouser_top, fit_waist)
    waistband.name = 'Day_Waistband'

    collar = duplicate(bpy.data.objects['Ribbed knit collar'], 'Night_StandCollar')
    def stand_collar(p):
        p.x *= 1.35
        p.y = p.y * 1.42 - 0.006
        p.z = 1.519 + (p.z - 1.535) * 2.91
        return p
    move_vertices(collar, stand_collar)
    collar.data.materials[0] = night_trim
    lapel = duplicate(bpy.data.objects['Folded lapels'], 'Night_CrossFront')
    def cross_front(p):
        p = jacket_point(p, -1 if p.x < 0 else 1)
        p.x = p.x * 0.32 + (p.z - 1.44) * 0.38
        p.y -= 0.037
        return p
    move_vertices(lapel, cross_front)
    lapel.data.materials[0] = night_trim
    rigid_weights(lapel, rig, 'chest')

    for obj in list(bpy.context.scene.objects):
        if obj.type != 'MESH' or not obj.vertex_groups:
            continue
        if obj.name.startswith(('Lab coat', 'Hem and collar', 'Folded lapels', 'Lapel creases', 'Patch pockets', 'Pocket edge', 'Coat buttons', 'Breast pocket', 'Instruments in pocket', 'ID holder')):
            obj.name = 'Day_' + obj.name
    return rig


def import_asset(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    return next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')


def soften(obj, strength=0.16):
    # Real mesh smoothing, preserving connected seams and UV assignments.
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    vertices = [vertex for vertex in mesh.verts if vertex.is_manifold and not vertex.is_boundary]
    bmesh.ops.smooth_vert(mesh, verts=vertices, factor=strength, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    mesh.to_mesh(obj.data)
    mesh.free()


def make_shiori(source):
    rig = import_asset(source)
    hair = bpy.data.objects['Hair_foundation']
    def drape(p):
        zone = ease(0.005, 0.072, p.y) * (1.0 - ease(1.382, 1.516, p.z))
        p.z -= 0.245 * zone
        p.x *= 1 + 0.69 * zone
        p.y += 0.035 * zone
        return p
    move_vertices(hair, drape)
    root_weights = hair.vertex_groups['head']
    tips = hair.vertex_groups['chest']
    for vertex in hair.data.vertices:
        world = hair.matrix_world @ vertex.co
        weight = 0.80 * (1.0 - ease(1.14, 1.38, world.z)) * ease(0.061, 0.103, world.y)
        if weight > 0.01:
            root_weights.add([vertex.index], 1 - weight, 'REPLACE')
            tips.add([vertex.index], weight, 'REPLACE')
    for name in ['Side braid', 'Braid band']:
        def lengthen(p):
            t = 1 - ease(1.379, 1.453, p.z)
            p.z -= 0.097 * t
            p.y -= 0.039 * t
            return p
        move_vertices(bpy.data.objects[name], lengthen)
    for name in ['Folded socks', 'Sock cuffs']:
        def pull_socks_up(p):
            along = ease(0.07, 0.207, p.z)
            p.z += 0.102 * along
            midpoint = 0.080 if p.x > 0 else -0.080
            p.x = lerp(midpoint, p.x, 1.0 + 0.22 * along)
            p.y *= 1.0 + 0.29 * along
            return p
        move_vertices(bpy.data.objects[name], pull_socks_up)
    for name in ['Sleeve_R', 'Sleeve_L', 'V-neck vest']:
        obj = bpy.data.objects[name]
        soften(obj, 0.12)
        for face in obj.data.polygons:
            face.use_smooth = True
    return rig


def make_captain_loaded(rig, heads):
    for name in ['Armor_Helmet', 'Mask vents', 'Crown ribs', 'Helmet earpieces', 'Helmet faceplate']:
        bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)
    # Refit the visor without the old full-face helmet plate.
    visor = bpy.data.objects['Glowing visor']
    def align_visor(p):
        p.z = 1.722 + (p.z - 1.754) * 3.82
        p.y = p.y * 0.82 + 0.003 + abs(p.x) * 0.22
        p.x *= 1.57
        return p
    move_vertices(visor, align_visor)
    visor.name = 'Armor_OpticalVisor'
    visor.data.materials[0] = material('Visor_TintedGlass', (0.047, 0.034, 0.075), 0.29)
    for name in ['Collar', 'Armor collar']:
        def open_front(p):
            front = (1 - ease(-0.061, 0.009, p.y)) * (1 - ease(0.057, 0.105, abs(p.x)))
            p.z -= 0.100 * front * ease(1.57, 1.684, p.z)
            return p
        move_vertices(bpy.data.objects[name], open_front)
    for head in heads:
        bpy.context.collection.objects.link(head)
        head.parent = rig
        rigid_weights(head, rig, 'neck' if head.name == 'Character_Neck' else 'head')
        def captain_head(p):
            p.x *= 1.045
            p.z += 0.029
            return p
        move_vertices(head, captain_head)
    for name in ['Coat panels R', 'Coat panels L']:
        obj = bpy.data.objects[name]
        def fit_tail(p):
            p.y -= 0.043 * (1 - ease(0.53, 0.98, p.z)) * ease(0.17, 0.29, p.y)
            return p
        move_vertices(obj, fit_tail)
        soften(obj, 0.12)
    return rig


def export(rig, path):
    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    for child in rig.children_recursive:
        if child.type in ('MESH', 'EMPTY'):
            child.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True,
                              export_animation_mode='NLA_TRACKS', export_skins=True,
                              export_morph=False)
    print(f'Wrote {path.name}: {len(rig.data.bones)} bones, {len(rig.animation_data.nla_tracks)} animation tracks')


def closeup_ritsu_hair(p):
    forehead = (1.0 - ease(-.050, -.017, p.y)) * (1.0 - ease(.055, .096, abs(p.x)))
    fringe = ease(1.707, 1.755, p.z) * (1.0 - ease(1.812, 1.87, p.z))
    p.z -= (.016 + .010 * ease(-.042, .046, p.x)) * forehead * fringe
    p.y -= .006 * forehead * fringe
    p.x += .005 * forehead * fringe
    return p


def closeup_shiori_hair(p):
    forehead = (1 - ease(-.045, -.018, p.y)) * (1 - ease(.049, .094, abs(p.x)))
    fringe = ease(1.473, 1.512, p.z) * (1 - ease(1.557, 1.607, p.z))
    p.z -= (.012 + .007 * ease(-.052, .055, p.x)) * forehead * fringe
    p.y -= .004 * forehead * fringe
    return p


def closeup_coat(p):
    shoulder = ease(.075, .185, abs(p.x)) * ease(1.398, 1.509, p.z)
    shoulder *= 1 - ease(.211, .305, abs(p.x))
    # Continue the existing sleeve slope with a shallow rounded crown.
    front_back = 1 - ease(.048, .151, abs(p.y))
    p.z -= .008 * shoulder * front_back
    p.x *= 1 + .009 * shoulder
    p.y += .004 * shoulder * ease(-.078, .100, p.y)
    return p


def closeup_ritsu_face(p):
    lip = (1 - ease(.020, .053, abs(p.x))) * (1 - ease(1.609, 1.644, p.z))
    chin = ease(1.578, 1.606, p.z) * (1 - ease(1.615, 1.632, p.z))
    front = 1 - ease(-.044, -.022, p.y)
    p.x *= 1 + .060 * lip
    p.y += .0035 * chin * front
    cheek = ease(.033, .066, abs(p.x)) * ease(1.638, 1.672, p.z)
    p.y -= .003 * cheek * (1 - ease(1.682, 1.722, p.z)) * front
    return p


def closeup_shiori_face(p):
    cheeks = ease(.030, .061, abs(p.x)) * ease(1.387, 1.431, p.z)
    cheeks *= 1 - ease(1.449, 1.478, p.z)
    p.x *= 1 + .016 * cheeks
    p.y -= .0018 * cheeks * (1 - ease(-.041, -.017, p.y))
    return p


def closeup_ritsu_eyes(p):
    lid = 1 - ease(1.710, 1.716, p.z)
    p.z = 1.699 + (p.z - 1.699) * (1 - .23 * lid)
    return p


def closeup_ritsu_lips(p):
    p.x *= .89
    p.z = 1.627 + (p.z - 1.627) * .62
    return p


def closeup_shiori_iris(p):
    pivot = -.034 if p.x < 0 else .034
    p.x = pivot + (p.x - pivot) * 1.08
    p.z = 1.464 + (p.z - 1.464) * 1.04
    return p


def read_glb(path):
    with path.open('rb') as stream:
        magic, version, total = struct.unpack('<4sII', stream.read(12))
        if (magic, version) != (b'glTF', 2):
            raise ValueError(f'Invalid glTF: {path}')
        size, kind = struct.unpack('<I4s', stream.read(8))
        if kind != b'JSON':
            raise ValueError(f'Missing metadata: {path}')
        document = json.loads(stream.read(size))
        size, kind = struct.unpack('<I4s', stream.read(8))
        if kind != b'BIN\0':
            raise ValueError(f'Missing binary data: {path}')
        payload = bytearray(stream.read(size))
        if stream.tell() != total:
            raise ValueError(f'Unexpected chunks: {path}')
        return document, payload


def write_glb(path, doc, payload):
    metadata = json.dumps(doc, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    metadata += b' ' * (-len(metadata) % 4)
    with path.open('wb') as stream:
        stream.write(struct.pack('<4sIII4s', b'glTF', 2, 28+len(metadata)+len(payload), len(metadata), b'JSON'))
        stream.write(metadata)
        stream.write(struct.pack('<I4s', len(payload), b'BIN\0'))
        stream.write(payload)


def vector_buffer(doc, accessor):
    entry = doc['accessors'][accessor]
    if entry['type'] != 'VEC3' or entry['componentType'] != 5126 or 'sparse' in entry:
        raise ValueError(f'Close-up sculpt expects packed float VEC3: accessor {accessor}')
    view = doc['bufferViews'][entry['bufferView']]
    start = view.get('byteOffset', 0) + entry.get('byteOffset', 0)
    return start, view.get('byteStride', 12), entry['count']


def to_sculpt(co):
    x, y, z = co
    return Vector((x, -z, y))


def to_gltf(p):
    return (p.x, p.z, -p.y)


def deform_surface(doc, blob, position, normal, sculpt):
    vstart, vstride, count = vector_buffer(doc, position)
    nstart, nstride, normals = vector_buffer(doc, normal)
    if normals != count:
        raise ValueError('Close-up sculpt has mismatched normal count')
    delta = 0.00014
    basis = [Vector((delta,0,0)), Vector((0,delta,0)), Vector((0,0,delta))]
    bounds = [[], [], []]
    for i in range(count):
        vptr = vstart + i * vstride
        nptr = nstart + i * nstride
        rest = to_sculpt(struct.unpack_from('<3f', blob, vptr))
        changed = sculpt(rest.copy())
        if (changed - rest).length_squared > 1.0e-15:
            normal_at = to_sculpt(struct.unpack_from('<3f', blob, nptr))
            gradient = Matrix(tuple((sculpt(rest + step) - sculpt(rest - step)) / (2.0 * delta) for step in basis)).transposed()
            normal_at = (gradient.inverted_safe().transposed() @ normal_at).normalized()
            struct.pack_into('<3f', blob, nptr, *to_gltf(normal_at))
            struct.pack_into('<3f', blob, vptr, *to_gltf(changed))
        for axis, number in enumerate(to_gltf(changed)):
            bounds[axis].append(number)
    doc['accessors'][position]['min'] = [min(v) for v in bounds]
    doc['accessors'][position]['max'] = [max(v) for v in bounds]


def apply_closeup(source, destination, surfaces):
    # Sculpt only positions and normals. Index, UV, weight, inverse bind and action
    # buffers are retained from the rigged original, along with exact key times.
    doc, payload = read_glb(source)
    edited = set()
    for node in doc['nodes']:
        sculpt = surfaces.get(node['name'])
        if sculpt is None or 'mesh' not in node:
            continue
        for primitive in doc['meshes'][node['mesh']]['primitives']:
            vertex = primitive['attributes']
            pair = vertex['POSITION'], vertex['NORMAL']
            if pair not in edited:
                deform_surface(doc, payload, *pair, sculpt)
                edited.add(pair)
    if len(edited) == 0:
        raise ValueError(f'No target surfaces in {source}')
    write_glb(destination, doc, payload)
    print(f'CLOSEUP_CAST {destination.name}: {len(edited)} sculpted surfaces, {len(doc["animations"])} action clips preserved')


def closeup_pair(folder, destination):
    destination.mkdir(parents=True, exist_ok=True)
    ritsu_surfaces = {name: closeup_ritsu_hair for name in ['Hair foundation', 'Hair locks', 'Fine hair strands']}
    ritsu_surfaces['Face'] = closeup_ritsu_face
    ritsu_surfaces.update({'Eyes': closeup_ritsu_eyes, 'Eyebrows and lashes': closeup_ritsu_eyes,
                           'Lips': closeup_ritsu_lips})
    for side in ['Left', 'Right']:
        for part in ['Lab coat', 'Lab coat lining', 'Sleeve']:
            ritsu_surfaces[f'Day_{part} - {side}'] = closeup_coat
    ritsu_surfaces['Day_Hem and collar piping'] = closeup_coat
    shiori_surfaces = {'Hair_foundation': closeup_shiori_hair, 'Fringe pencil lines': closeup_shiori_hair,
                       'Face': closeup_shiori_face, 'Iris': closeup_shiori_iris, 'Catchlights': closeup_shiori_iris}
    for name, surfaces in [('kuse_ritsu_refined.glb', ritsu_surfaces), ('shiramine_shiori_refined.glb', shiori_surfaces)]:
        apply_closeup(folder / name, destination / name, surfaces)


def main():
    cli = sys.argv[sys.argv.index('--') + 1:]
    if cli[:1] == ['--closeup-pair']:
        args = argparse.ArgumentParser(description='Sculpt the two existing GLBs and preserve all animation buffers.')
        args.add_argument('baseline', type=Path)
        args.add_argument('destination', type=Path)
        closeup = args.parse_args(cli[1:])
        closeup_pair(closeup.baseline, closeup.destination)
        return
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ['ritsu', 'palette', 'shiori', 'captain', 'destination']:
        parser.add_argument(key, type=Path)
    parser.add_argument('--ritsu-only', action='store_true')
    args = parser.parse_args(cli)
    args.destination.mkdir(parents=True, exist_ok=True)
    ritsu = make_ritsu(args.ritsu, args.palette)
    export(ritsu, args.destination / 'kuse_ritsu_refined.glb')
    if args.ritsu_only:
        return
    # Persist the newly fitted facial topology as a temporary Blender library.
    # This retains the source shape, materials, and custom normals for the captain.
    import tempfile
    with tempfile.TemporaryDirectory(prefix='hunter-head-') as directory:
        library = Path(directory) / 'head.blend'
        names = ['Face', 'Neck', 'Ears', 'Lips', 'Hair foundation', 'Hair locks', 'Fine hair strands']
        data = {bpy.data.objects[name].data for name in names}
        bpy.data.libraries.write(str(library), data)
        import_asset(args.captain)
        old = {mesh.name for mesh in bpy.data.meshes}
        with bpy.data.libraries.load(str(library), link=False) as (inputs, outputs):
            outputs.meshes = list(inputs.meshes)
        heads = [bpy.data.objects.new('Character_' + mesh.name, mesh) for mesh in outputs.meshes
                 if mesh and mesh.name not in old]
        # Opening a file invalidates data blocks, so mutate the loaded captain from here.
        captain = next(o for o in bpy.context.scene.objects if o.type == 'ARMATURE')
        make_captain_loaded(captain, heads)
        export(captain, args.destination / 'kurosaki_captain_refined.glb')
    export(make_shiori(args.shiori), args.destination / 'shiramine_shiori_refined.glb')


if __name__ == '__main__':
    main()
