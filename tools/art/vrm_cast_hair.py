"""Silhouette edits on the cast's original textured hair meshes."""

import math

import bpy
from mathutils import Vector


HAIR_CAST = ("misaka_mikoto", "shirai_kuroko", "kamijou_touma")


def hair_mesh():
    return next(o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith("Hair"))


def strands(mesh):
    """Find the independent cards/strands in the imported VRoid hair mesh."""
    parent = list(range(len(mesh.vertices)))

    def root(i):
        while i != parent[i]:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for edge in mesh.edges:
        a, b = edge.vertices
        parent[root(a)] = root(b)
    groups = {}
    for v in mesh.vertices:
        groups.setdefault(root(v.index), []).append(v.index)
    return groups.values()


def shoulder_length(obj):
    world = obj.matrix_world
    local = world.inverted()
    shoulder_transition = 1.375
    bottom = min((world @ v.co).z for v in obj.data.vertices)
    span = shoulder_transition - bottom
    for v in obj.data.vertices:
        p = world @ v.co
        if p.z >= shoulder_transition:
            continue
        t = min((shoulder_transition - p.z) / span, 1.0)
        # Continuous tangent at the transition keeps split UV vertices coincident.
        p.z = shoulder_transition - span * t * (0.26 + 0.74 * (1.0 - t)**3)
        p.x *= 1.0 - 0.16 * t * t
        p.y += 0.01 * t * t
        v.co = local @ p
    obj.data.update()


def lifted_twintails(obj):
    world = obj.matrix_world
    local = world.inverted()
    mesh = obj.data
    for group in strands(mesh):
        positions = [world @ mesh.vertices[i].co for i in group]
        if min(p.z for p in positions) > 1.19 or sum(p.y for p in positions) < len(group) * .02:
            continue
        side = 1 if sum(p.x for p in positions) >= 0 else -1
        for i, p in zip(group, positions):
            t = min(max((1.505 - p.z) / 0.76, 0.0), 1.0)
            lift = min(t / .24, 1.0)
            lift = lift * lift * (3.0 - 2.0 * lift)
            twist = t * 13.8
            p.x += side * ((0.075 * (1.0 - t) + 0.028 * math.sin(twist)) * lift)
            p.y += (0.024 * math.cos(twist) - 0.018) * lift
            p.z += (0.085 * (1.0 - t) + 0.115 * t) * lift
            mesh.vertices[i].co = local @ p
    mesh.update()


def borrow_quills(obj, arm, attach_mesh_to_bone):
    mesh = obj.data
    # Borrow the widest existing front strand so the tips carry the same hand-drawn UV grain.
    source = max(strands(mesh), key=len)
    positions = sorted((obj.matrix_world @ mesh.vertices[i].co for i in source), key=lambda p: p.z)
    count = max(1, len(positions)//9)
    tip = sum(positions[:count], Vector()) / count
    root = sum(positions[-count:], Vector()) / count
    direction = tip-root
    axis = direction.normalized()
    source_indices = {vertex: i for i, vertex in enumerate(source)}
    faces = [p for p in mesh.polygons if all(v in source_indices for v in p.vertices)]
    vertices, quads = [], []
    # Authored crown placements fan outward along the existing front, side and rear hairline.
    layout = [
        ((-.043,-.040,1.710),(-.068,-.052,.058)),
        ((-.018,-.045,1.721),(-.028,-.055,.063)),
        (( .024,-.042,1.721),( .042,-.056,.058)),
        (( .045,-.022,1.699),( .079,-.029,.046)),
        ((-.052, .005,1.690),(-.080, .013,.035)),
        ((-.030, .032,1.715),(-.043, .077,.052)),
        (( .010, .036,1.718),( .024, .068,.061)),
        (( .049, .018,1.699),( .070, .051,.048)),
    ]
    for placement, shape in layout:
        shape = Vector(shape)
        rotation = direction.rotation_difference(shape)
        offset = len(vertices)
        for i in source:
            radial = obj.matrix_world @ mesh.vertices[i].co - root
            along = radial.dot(axis)
            fraction = along / direction.length
            taper = 1.15 - 0.9 * min(max(fraction, 0.0), 1.0)
            # Retain the UV island and narrow the tip across its original strand width.
            vertices.append(Vector(placement) + shape * fraction +
                            rotation @ (radial - axis * along) * taper)
        quads.extend([offset + source_indices[i] for i in p.vertices] for p in faces)
    out = bpy.data.meshes.new("Touma textured crown strands")
    out.from_pydata(vertices, [], quads)
    out.update()
    out.materials.append(mesh.materials[faces[0].material_index])
    old_uv = mesh.uv_layers.active
    uv = out.uv_layers.new(name=old_uv.name)
    for i, p in enumerate(out.polygons):
        old = faces[i % len(faces)]
        p.use_smooth = old.use_smooth
        for k, v in zip(p.loop_indices, old.loop_indices):
            uv.data[k].uv = old_uv.data[v].uv
    quills = bpy.data.objects.new("Hair crown strands", out)
    bpy.context.collection.objects.link(quills)
    head = next(b.name for b in arm.data.bones if b.name.lower().endswith("_head"))
    attach_mesh_to_bone(quills, arm, head)


def polish(cid, arm, attach_mesh_to_bone):
    if cid == "misaka_mikoto":
        shoulder_length(hair_mesh())
    elif cid == "shirai_kuroko":
        lifted_twintails(hair_mesh())
    elif cid == "kamijou_touma":
        borrow_quills(hair_mesh(), arm, attach_mesh_to_bone)
