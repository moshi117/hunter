"""Polish the existing Kuse Ritsu rig in Blender's Z-up working space.

Run from the project root with Blender 4.5:
    blender -b --python-exit-code 1 --python tools/art/refine_kuse_visual.py

References: art/turnarounds/kuse_ritsu_casual_turnaround.png and
art/portraits/kuse_ritsu_casual_neutral.png.
All distances are in metres. The original GLB remains the comparison asset.
"""

from math import exp
from pathlib import Path
import struct
import sys

from mathutils import Vector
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


def polish_hair_foundation(point):
    point = polish_hair(point)
    x, depth, height = point
    # 只补额鬓底片与头皮相交的浅区，保留刘海前缘和外层发束。
    side = ease(0.039, 0.059, abs(x))
    temple = ease(-0.047, -0.029, depth) * (1 - ease(0.023, 0.049, depth))
    height_fade = ease(1.706, 1.728, height) * (1 - ease(1.817, 1.841, height))
    point.x += (0.0038 if x >= 0 else -0.0038) * side * temple * height_fade
    return point


def polish_face(point):
    x, depth, height = point
    width = abs(x)
    front = 1 - ease(-0.055, -0.025, depth)

    # 用宽缓的纵向过渡压低鼻尖，横向渐隐以保留鼻翼。
    nose = exp(-(width / 0.014) ** 2) * (1 - ease(0.024, 0.034, width))
    tip = exp(-((height - 1.665) / 0.0095) ** 2)
    bridge = exp(-((height - 1.678) / 0.006) ** 2)
    point.y += nose * front * (0.0077 * tip - 0.0018 * bridge)

    # 下巴保留成人轮廓，减弱中心尖点和两侧突起。
    chin = (1 - ease(1.586, 1.620, height)) * (1 - ease(0.013, 0.058, width))
    chin *= 1 - ease(-0.029, -0.012, depth)
    point.z += 0.007 * chin
    point.x *= 1 + 0.12 * chin
    point.y += 0.004 * chin

    jaw = ease(0.032, 0.059, width) * (1 - ease(0.067, 0.080, width))
    jaw *= ease(1.592, 1.620, height) * (1 - ease(1.642, 1.675, height))
    point.x *= 1 - 0.029 * jaw
    cheek = ease(0.027, 0.058, width) * (1 - ease(0.062, 0.075, width))
    cheek *= ease(1.625, 1.648, height) * (1 - ease(1.659, 1.687, height))
    point.y += 0.0022 * cheek * front
    lip_chin = exp(-((height - 1.614) / 0.007) ** 2) * (1 - ease(0.015, 0.038, width))
    point.y -= 0.0014 * lip_chin * front
    return point


def polish_brow(point):
    width = abs(point.x)
    ridge = 1.717 + 0.010 * ease(0.013, 0.049, width)
    # 压低眉峰并略收线宽，保留眉头到眉尾的走势。
    arch = ease(0.020, 0.038, width) * (1 - ease(0.045, 0.066, width))
    point.z = ridge + 0.75 * (point.z - ridge) - 0.0032 * arch
    return point


def polish_mouth(point):
    centerline = 1.6266 + 0.0015 * ease(0.012, 0.024, abs(point.x))
    point.x *= 0.94
    point.z = centerline + 0.74 * (point.z - centerline)
    return point


def polish_nostril(point):
    point.x *= 0.94
    return point


def face_depth(tree, point):
    # 从正前方取同一平面坐标的皮肤，避免线条随面部更新后浮起。
    hit, _, _, _ = tree.ray_cast(Vector((point.x, -0.15, point.z)), Vector((0, 1, 0)), 0.22)
    if hit is None:
        raise ValueError(f"Facial feature has no supporting skin at {tuple(point)}")
    return hit.y


def fit_face(doc, blob, meshes):
    face = meshes["Face"][0]
    attrs = face["attributes"]
    original = sample_surface(doc, blob, face)[0]
    deform_surface(doc, blob, attrs["POSITION"], attrs["NORMAL"], polish_face)
    fitted = sample_surface(doc, blob, face)[0]

    for name, material, shape, relief in (
        ("Eyebrows and lashes", "Hair shade", polish_brow, 0.84),
        ("Face details", "Ear folds", polish_nostril, 0.54),
        ("Lips", "Skin warmth", polish_mouth, 0.56),
        ("Lips", "Lips", polish_mouth, 0.68),
    ):
        def fit_feature(point):
            offset = point.y - face_depth(original, point)
            point = shape(point)
            point.y = face_depth(fitted, point) + relief * offset
            return point

        primitive = next(item for item in meshes[name] if doc["materials"][item["material"]]["name"] == material)
        attrs = primitive["attributes"]
        deform_surface(doc, blob, attrs["POSITION"], attrs["NORMAL"], fit_feature)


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


def sample_surface(doc, blob, primitive):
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
    coat_surface = sample_surface(doc, blob, coat)
    sleeve_surface = sample_surface(doc, blob, sleeve)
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
                sculpt = polish_hair_foundation if name == "Hair foundation" else polish_hair
                deform_surface(doc, blob, *pair, sculpt)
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
    face_meshes = {name: doc["meshes"][nodes[name]["mesh"]]["primitives"]
                   for name in ("Face", "Eyebrows and lashes", "Face details", "Lips")}
    fit_face(doc, blob, face_meshes)
    destination = characters / "kuse_ritsu_visual.glb"
    write_glb(destination, doc, blob)
    print(f'CLOSEUP_CAST {destination.name}: {len(doc["animations"])} action clips preserved')


if __name__ == "__main__":
    main()
