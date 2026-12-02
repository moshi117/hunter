"""Join the back of the coat without closing its front opening."""

from collections import Counter, defaultdict

import bmesh
import bpy


def rear_edge(piece):
    mesh = piece.data
    counts = Counter(edge for face in mesh.polygons for edge in face.edge_keys)
    boundary = defaultdict(list)
    for (left, right), faces in counts.items():
        if faces == 1:
            boundary[left].append(right)
            boundary[right].append(left)
    candidates = [vertex for vertex in mesh.vertices
                  if vertex.index in boundary and abs(vertex.co.x) < .024 and vertex.co.y > .085]
    start = min(candidates, key=lambda vertex: (vertex.co.z, abs(vertex.co.x)))
    rail = [start.index]
    while True:
        point = mesh.vertices[rail[-1]].co
        forward = [mesh.vertices[index] for index in boundary[rail[-1]]
                   if mesh.vertices[index].co.z > point.z + .003
                   and abs(mesh.vertices[index].co.x) < .025 and mesh.vertices[index].co.y > .055]
        if not forward:
            return rail
        rail.append(min(forward, key=lambda vertex: abs(vertex.co.x)).index)


def join_pair(left, right, left_index, right_index):
    a = left.data.vertices[left_index]
    b = right.data.vertices[right_index]
    midpoint = (a.co + b.co) * .5
    midpoint.x = 0.0
    weights = defaultdict(float)
    for panel, vertex in ((left, a), (right, b)):
        for group in vertex.groups:
            weights[panel.vertex_groups[group.group].name] += group.weight * .5
    total = sum(weights.values())
    for panel, vertex in ((left, a), (right, b)):
        vertex.co = midpoint
        index = vertex.index
        for layer in [influence.group for influence in vertex.groups]:
            panel.vertex_groups[layer].remove([index])
        for name, weight in weights.items():
            group = panel.vertex_groups.get(name) or panel.vertex_groups.new(name=name)
            group.add([index], weight / total, "REPLACE")


def weld_center(piece, min_y, max_z=float("inf")):
    mesh = piece.data
    before = len(mesh.vertices)
    bm = bmesh.new()
    try:
        bm.from_mesh(mesh)
        rail = [v for v in bm.verts if abs(v.co.x) < .000001 and v.co.y > min_y and v.co.z < max_z]
        bmesh.ops.remove_doubles(bm, verts=rail, dist=.00002)
        bm.to_mesh(mesh)
    finally:
        bm.free()
    mesh.update()
    return before - len(mesh.vertices)


def sew_research_coat_back(pieces):
    total = 0
    for part in ("_Lab coat -", "_Lab coat lining -"):
        left, right = [next(piece for piece in pieces if piece.name.endswith(part + " " + side))
                       for side in ("Left", "Right")]
        a, b = rear_edge(left), rear_edge(right)
        if len(a) != len(b) or len(a) < 20:
            raise RuntimeError("Coat back panel boundaries do not match")
        for i, j in zip(a, b):
            if abs(left.data.vertices[i].co.z - right.data.vertices[j].co.z) > .013:
                raise RuntimeError("Coat back vertices do not share sewing rows")
            join_pair(left, right, i, j)
        bpy.ops.object.select_all(action="DESELECT")
        left.select_set(True)
        right.select_set(True)
        bpy.context.view_layer.objects.active = left
        pieces.remove(right)
        bpy.ops.object.join()
        left.name = left.name.removesuffix("Left") + "continuous back"
        left.data.name = left.name
        welded = weld_center(left, .055)
        if welded != len(a):
            raise RuntimeError(f"Expected {len(a)} sewn back vertices, got {welded}")
        total += welded
    # 底边织带也闭合，避免背面收边在原开衩位置留下两截。
    piping = next(piece for piece in pieces if "_Hem and collar piping" in piece.name)
    ends = [[v.index for v in piping.data.vertices
             if 0.0 < v.co.x * side < .023 and v.co.y > .15 and v.co.z < .655]
            for side in (-1.0, 1.0)]
    if len(ends[0]) != len(ends[1]) or not ends[0]:
        raise RuntimeError("Coat hem binding endpoints do not match")
    for indices in ends:
        indices.sort(key=lambda i: (round(piping.data.vertices[i].co.z, 3), piping.data.vertices[i].co.y))
    for i, j in zip(*ends):
        join_pair(piping, piping, i, j)
    welded = weld_center(piping, .15, .655)
    if welded != len(ends[0]):
        raise RuntimeError("Coat hem binding did not close")
    print(f"RESEARCH_COAT_BACK_SEWN panel_vertices={total} binding_vertices={welded}")
