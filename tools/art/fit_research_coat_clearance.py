"""Fit the skinned garment against the actual animated uniform surfaces."""

from collections import defaultdict

import bpy
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform
from mathutils.kdtree import KDTree


CONTACT_GAP = .004
LOCAL_SEARCH = .040
MAX_LIFT = .022
SAMPLE_MOTIONS = ("Idle", "Walk", "Run", "Turn")


def overcoat_skirt_pressure(rig):
    roots = {bone.name: (rig.matrix_world @ bone.head_local).xy
             for bone in rig.data.bones if bone.name.startswith("裙_0_")}
    center = sum(roots.values(), Vector((0.0, 0.0))) / len(roots)
    pressure = {}
    for name, root in roots.items():
        rear = (root - center).normalized().y
        blend = max(0.0, min(1.0, (rear + .34) / 1.14))
        pressure[name] = .66 * blend * blend * (3.0 - 2.0 * blend)
    return pressure


def tailor_patch_pockets(pieces):
    pocket = next(piece for piece in pieces if piece.name.endswith("_Patch pockets"))
    shell_parts = tuple(piece for piece in pieces if "_Lab coat -" in piece.name)
    faces = []
    for shell in shell_parts:
        mesh = shell.data
        mesh.calc_loop_triangles()
        vertices = [vertex.co.copy() for vertex in mesh.vertices]
        triangles = [tuple(tri.vertices) for tri in mesh.loop_triangles]
        faces.append((shell, vertices, triangles, BVHTree.FromPolygons(vertices, triangles, all_triangles=True)))

    top = max(vertex.co.z for vertex in pocket.data.vertices)
    pocket_groups = {group.name: group for group in pocket.vertex_groups}
    existing_groups = tuple(pocket.vertex_groups)
    for vertex in pocket.data.vertices:
        position = vertex.co.copy()
        position.z = top - (top - position.z) * 1.74
        origin = Vector((position.x, -.52, position.z))
        surfaces = []
        for shell, points, triangles, tree in faces:
            hit, normal, index, distance = tree.ray_cast(origin, (0, 1, 0), .57)
            if hit is not None and normal.y < -.22:
                surfaces.append((distance, hit, normal, shell, points, triangles[index]))
        if not surfaces:
            continue
        _, hit, normal, shell, points, indices = min(surfaces, key=lambda surface: surface[0])
        vertex.co = hit + normal * .0018
        # 下放到膝上长衣的插袋仍沿衣片骨骼变形，袋边不会在跑动时浮起。
        fractions = barycentric_transform(hit, *(points[i] for i in indices),
                                          Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)))
        weights = defaultdict(float)
        for index, fraction in zip(indices, fractions):
            for weight in shell.data.vertices[index].groups:
                weights[shell.vertex_groups[weight.group].name] += max(0.0, fraction) * weight.weight
        total = sum(weights.values())
        for group in existing_groups:
            group.remove([vertex.index])
        for name, weight in weights.items():
            if weight < .0001:
                continue
            if name not in pocket_groups:
                pocket_groups[name] = pocket.vertex_groups.new(name=name)
            pocket_groups[name].add([vertex.index], weight / total, "REPLACE")
    pocket.data.normals_split_custom_set([(0, 0, 0)] * len(pocket.data.loops))
    pocket.data.update()


def uniform_surface(character, depsgraph):
    evaluated = character.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    mesh.calc_loop_triangles()
    slots = {index for index, slot in enumerate(evaluated.material_slots)
             if slot.material is not None and slot.material.name in ("衣", "裙")}
    triangles = [tuple(triangle.vertices) for triangle in mesh.loop_triangles
                 if triangle.material_index in slots]
    points = [evaluated.matrix_world @ vertex.co for vertex in mesh.vertices]
    evaluated.to_mesh_clear()
    return BVHTree.FromPolygons(points, triangles, all_triangles=True)


def measure_piece(piece, depsgraph, surface, lifts):
    evaluated = piece.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    transform = evaluated.matrix_world
    normal_transform = transform.to_3x3().inverted().transposed()
    for vertex in mesh.vertices:
        point = transform @ vertex.co
        closest, normal, _, distance = surface.find_nearest(point, LOCAL_SEARCH)
        if closest is None:
            continue
        outward = (normal_transform @ vertex.normal).normalized()
        if normal.dot(outward) < .57:
            continue
        signed = (point - closest).dot(normal)
        if signed < CONTACT_GAP:
            lifts[vertex.index] = max(lifts[vertex.index], min(MAX_LIFT, CONTACT_GAP - signed))
    evaluated.to_mesh_clear()


def smooth_lifts(mesh, lifts):
    neighbors = [[] for _ in lifts]
    for edge in mesh.edges:
        left, right = edge.vertices
        neighbors[left].append(right)
        neighbors[right].append(left)
    # 周围布料随局部净空自然过渡，避免抬出单顶点尖峰。
    for _ in range(3):
        lifts = [max(lift * .80, .73 * sum(lifts[index] for index in nearby) / len(nearby))
                 if nearby else lift for lift, nearby in zip(lifts, neighbors)]
    return lifts


def apply_coat_clearance(rig, character, pieces):
    shells = [piece for piece in pieces if any(marker in piece.name for marker in ("_Lab coat -", "_Sleeve -"))]
    lifts = {piece: [0.0] * len(piece.data.vertices) for piece in shells}
    animation = rig.animation_data
    scene = bpy.context.scene
    pressure = overcoat_skirt_pressure(rig)
    neutral = Quaternion()
    for name in SAMPLE_MOTIONS:
        strip = animation.nla_tracks[name].strips[0]
        animation.action = strip.action
        animation.action_slot = strip.action_slot
        start, end = strip.action_frame_start, strip.action_frame_end
        for i in range(9):
            frame = start + (end - start) * i / 8
            scene.frame_set(int(frame), subframe=frame % 1.0)
            # 碰撞采样使用和 Godot 换装相同的裙摆约束，直接试外套里的身形。
            for bone_name, compression in pressure.items():
                bone = rig.pose.bones[bone_name]
                bone.rotation_quaternion = bone.rotation_quaternion.slerp(neutral, compression)
            depsgraph = bpy.context.evaluated_depsgraph_get()
            surface = uniform_surface(character, depsgraph)
            for piece in shells:
                measure_piece(piece, depsgraph, surface, lifts[piece])
    animation.action = None
    scene.frame_set(1)
    for bone in rig.pose.bones:
        bone.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()

    reference = KDTree(sum(len(piece.data.vertices) for piece in shells))
    offsets = []
    for piece in shells:
        mesh = piece.data
        smoothed = smooth_lifts(mesh, lifts[piece])
        displacements = [vertex.normal * lift for vertex, lift in zip(mesh.vertices, smoothed)]
        for vertex, delta in zip(mesh.vertices, displacements):
            reference.insert(vertex.co, len(offsets))
            offsets.append(delta)
            vertex.co += delta
        mesh.update()
    reference.balance()
    for piece in pieces:
        if piece in shells:
            continue
        # 领片、里衬和缝线使用同一组偏移，保持叠层关系。
        for vertex in piece.data.vertices:
            nearest = reference.find_n(vertex.co, 3)
            nearby = [(offsets[index], 1.0 / max(distance, .001)) for _, index, distance in nearest
                      if distance < .028]
            if not nearby:
                continue
            vertex.co += sum((delta * weight for delta, weight in nearby), Vector()) / sum(
                weight for _, weight in nearby)
        piece.data.update()
    print(f"RESEARCH_COAT_CLEARANCE_OK changed_vertices={sum(delta.length > .001 for delta in offsets)}")
