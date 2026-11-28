"""Polish the existing Kuse Ritsu rig in Blender's Z-up working space.

Run from the project root with Blender 4.5:
    blender -b --python-exit-code 1 --python tools/art/refine_kuse_visual.py

Reference: art/turnarounds/kuse_ritsu_casual_turnaround.png.
All distances are in metres. The original GLB remains the comparison asset.
"""

from pathlib import Path
import struct
import sys

from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

sys.path.insert(0, str(Path(__file__).resolve().parent))
from refine_turnaround_cast import deform_surface, ease, read_glb, to_gltf, to_sculpt, vector_buffer, write_glb


HAIR_SURFACES = ("Hair foundation", "Hair locks", "Fine hair strands")


def polish_hair(point):
    """Bring the existing strands closer to the silhouette in the side view."""
    x, depth, height = point
    # The widest locks should hug the temples while the crown retains its outline.
    temple = ease(0.047, 0.105, abs(x))
    below_crown = 1.0 - ease(1.823, 1.895, height)
    side_lift = ease(1.685, 1.743, height)
    point.x *= 1.0 - 0.071 * temple * below_crown * side_lift

    # Pull the broad overhanging fringe inward. Leave the tips and exposed brows alone.
    front = 1.0 - ease(-0.102, -0.060, depth)
    fringe = ease(1.710, 1.772, height) * (1.0 - ease(1.818, 1.884, height))
    point.y += 0.012 * front * fringe
    point.z -= 0.004 * front * fringe

    # Reduce cap thickness over the rear/side profile without moving the nape.
    crown = ease(1.776, 1.887, height)
    overhang = max(ease(0.052, 0.099, depth), temple * 0.70)
    point.z -= 0.011 * crown * overhang

    # Taper the square nape into the existing rear locks instead of hiding its edge.
    nape = ease(0.038, 0.105, depth) * (1.0 - ease(1.658, 1.833, height))
    point.y -= 0.014 * nape
    point.z += 0.010 * nape * ease(0.021, 0.075, abs(x))
    return point


def shoulder_cap(point):
    # 让袖山内缘跟上胸固定，沿外肩和袖长平滑过渡到上臂。
    height = ease(1.384, 1.491, point.z)
    inward = 1 - ease(0.161, 0.242, abs(point.x))
    return height * inward


def fit_sleeve_cap(point):
    # 让开放的袖山内缘埋在外衣下方，压低分片相交处的凸沿。
    cap = shoulder_cap(point)
    point.x -= (0.010 if point.x >= 0 else -0.010) * cap
    point.z -= 0.012 * cap
    return point


def accessor_layout(doc, accessor, item):
    entry = doc["accessors"][accessor]
    view = doc["bufferViews"][entry["bufferView"]]
    offset = view.get("byteOffset", 0) + entry.get("byteOffset", 0)
    return offset, view.get("byteStride", item.size), entry["count"]


def shoulder_surface(doc, blob, primitive):
    attrs = primitive["attributes"]
    start, stride, count = vector_buffer(doc, attrs["POSITION"])
    points = [to_sculpt(struct.unpack_from("<3f", blob, start + i * stride)) for i in range(count)]
    item = struct.Struct("<H")
    start, stride, count = accessor_layout(doc, primitive["indices"], item)
    indices = [item.unpack_from(blob, start + i * stride)[0] for i in range(count)]
    triangles = list(zip(indices[::3], indices[1::3], indices[2::3]))
    start, stride, count = vector_buffer(doc, attrs["NORMAL"])
    normals = [to_sculpt(struct.unpack_from("<3f", blob, start + i * stride)) for i in range(count)]
    return BVHTree.FromPolygons(points, triangles, all_triangles=True), points, normals, triangles


def smooth_join_normals(doc, blob, surface, neighboring_surface):
    tree, points, normals, triangles = neighboring_surface
    attrs = surface["attributes"]
    start, stride, count = vector_buffer(doc, attrs["POSITION"])
    normal_start, normal_stride, _ = vector_buffer(doc, attrs["NORMAL"])
    for i in range(count):
        point = to_sculpt(struct.unpack_from("<3f", blob, start + i * stride))
        zone = ease(1.324, 1.435, point.z) * ease(0.135, 0.176, abs(point.x))
        if zone == 0.0:
            continue
        hit, _, triangle, distance = tree.find_nearest(point, 0.046)
        if hit is None:
            continue
        corners = triangles[triangle]
        target = barycentric_transform(hit, *(points[j] for j in corners),
                                       *(normals[j] for j in corners)).normalized()
        normal_ptr = normal_start + i * normal_stride
        normal = to_sculpt(struct.unpack_from("<3f", blob, normal_ptr))
        alignment = ease(-0.10, 0.65, normal.dot(target))
        blend = 0.54 * zone * alignment * (1 - ease(0.008, 0.046, distance))
        blended = normal.lerp(target, blend).normalized()
        struct.pack_into("<3f", blob, normal_ptr, *to_gltf(blended))


def fit_armhole(doc, blob, sleeve, coat, chest, arm):
    attrs = sleeve["attributes"]
    position, normal = attrs["POSITION"], attrs["NORMAL"]
    start, stride, count = vector_buffer(doc, position)
    rest = [to_sculpt(struct.unpack_from("<3f", blob, start + i * stride)) for i in range(count)]
    deform_surface(doc, blob, position, normal, fit_sleeve_cap)
    joint_item, weight_item = struct.Struct("<4B"), struct.Struct("<4f")
    joint_start, joint_stride, _ = accessor_layout(doc, attrs["JOINTS_0"], joint_item)
    weight_start, weight_stride, _ = accessor_layout(doc, attrs["WEIGHTS_0"], weight_item)

    for i, point in enumerate(rest):
        cap = shoulder_cap(point)
        if cap == 0.0:
            continue
        joint_ptr = joint_start + i * joint_stride
        weight_ptr = weight_start + i * weight_stride
        joints = joint_item.unpack_from(blob, joint_ptr)
        weights = weight_item.unpack_from(blob, weight_ptr)
        if joints[0] != arm or weights[0] != 1.0:
            raise ValueError("Shoulder cap expects rigid upper-arm weights in the base asset")
        joint_item.pack_into(blob, joint_ptr, arm, chest, 0, 0)
        weight_item.pack_into(blob, weight_ptr, 1 - cap, cap, 0, 0)

    # 两片外布在交接处共享法线过渡；从原始光照采样，避免互相累计。
    coat_surface = shoulder_surface(doc, blob, coat)
    sleeve_surface = shoulder_surface(doc, blob, sleeve)
    smooth_join_normals(doc, blob, sleeve, coat_surface)
    smooth_join_normals(doc, blob, coat, sleeve_surface)


def main():
    characters = Path(__file__).resolve().parents[2] / "art/characters"
    doc, blob = read_glb(characters / "kuse_ritsu_refined.glb")
    nodes = {node["name"]: node for node in doc["nodes"]}
    edited = set()
    for name in HAIR_SURFACES:
        for primitive in doc["meshes"][nodes[name]["mesh"]]["primitives"]:
            attrs = primitive["attributes"]
            pair = attrs["POSITION"], attrs["NORMAL"]
            if pair not in edited:
                deform_surface(doc, blob, *pair, polish_hair)
                edited.add(pair)

    # 直接更新目标缓冲区，保留动作、骨骼、挂点、索引和 UV 的原始数据。
    for side in ("Left", "Right"):
        sleeve = nodes[f"Day_Sleeve - {side}"]
        coat = nodes[f"Day_Lab coat - {side}"]
        skin = doc["skins"][sleeve["skin"]]
        joints = {doc["nodes"][node]["name"]: i for i, node in enumerate(skin["joints"])}
        fit_armhole(doc, blob, doc["meshes"][sleeve["mesh"]]["primitives"][0],
                    doc["meshes"][coat["mesh"]]["primitives"][0],
                    joints["chest"], joints[f"upper_arm.{side[0]}"])
    destination = characters / "kuse_ritsu_visual.glb"
    write_glb(destination, doc, blob)
    print(f'CLOSEUP_CAST {destination.name}: {len(doc["animations"])} action clips preserved')


if __name__ == "__main__":
    main()
