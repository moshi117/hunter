"""Polish the existing Kuse Ritsu rig in Blender's Z-up working space.

Run from the project root with Blender 4.5:
    blender -b --python-exit-code 1 --python tools/art/refine_kuse_visual.py

Reference: art/turnarounds/kuse_ritsu_casual_turnaround.png.
All distances are in metres. The original GLB remains the comparison asset.
"""

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent))
from refine_turnaround_cast import apply_closeup, ease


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


def main():
    characters = Path(__file__).resolve().parents[2] / "art/characters"
    surfaces = dict.fromkeys(HAIR_SURFACES, polish_hair)

    # Reuse the close-up pipeline so exact animation, UV and skin buffers survive export.
    apply_closeup(characters / "kuse_ritsu_refined.glb", characters / "kuse_ritsu_visual.glb", surfaces)


if __name__ == "__main__":
    main()
