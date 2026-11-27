"""Normalize anime albedo tiles and bake matching material data on a periodic grid.

blender -b --python tools/art/build_city_surfaces.py -- source_folder art/textures/city
Input names: paver.png, asphalt.png, concrete.png, wood.png, curtain.png.
The output files use 1024px resolution, with a separate 2048px pavement base color.
"""

from pathlib import Path
import sys

import bpy
import numpy as np


SIZE = 1024
TILES = {
    'paver': (.64, .80, 2048),
    'asphalt': (.22, .88, 1024),
    'concrete': (.59, .71, 1024),
    'wood': (.43, .66, 1024),
    'curtain': (.25, .22, 1024),
}


def read_albedo(path, size):
    image = bpy.data.images.load(str(path))
    image.colorspace_settings.name = 'sRGB'
    image.scale(size, size)
    data = np.empty(size * size * 4, dtype=np.float32)
    image.pixels.foreach_get(data)
    bpy.data.images.remove(image)
    return data.reshape(size, size, 4)[:, :, :3].copy()


def match_edges(data, width=14):
    """Feather a narrow mirrored band across each pair of natural tile boundaries."""
    for axis in (0, 1):
        view = np.swapaxes(data, 0, axis)
        low = view[:width].copy()
        high = view[-width:][::-1].copy()
        weight = np.linspace(0.5, 0.0, width, dtype=np.float32)
        weight = weight * weight * (3.0 - 2.0 * weight)
        weight = weight.reshape((width,) + (1,) * (data.ndim - 1))
        view[:width] = low + (high - low) * weight
        view[-width:] = (high + (low - high) * weight)[::-1]
    return data


def save_rgb(path, samples, is_color=False):
    width = samples.shape[1]
    height = samples.shape[0]
    image = bpy.data.images.new(path.stem, width, height, alpha=False)
    image.colorspace_settings.name = 'sRGB' if is_color else 'Non-Color'
    pixels = np.ones((height, width, 4), dtype=np.float32)
    pixels[:, :, :3] = np.clip(samples, 0, 1)
    image.pixels.foreach_set(pixels.ravel())
    image.filepath_raw = str(path)
    image.file_format = 'PNG'
    image.save()
    bpy.data.images.remove(image)


def tangent_normal(height, strength):
    dx = (-np.roll(height, -2, axis=1) + np.roll(height, 2, axis=1)) * strength
    dy = (-np.roll(height, -2, axis=0) + np.roll(height, 2, axis=0)) * strength
    direction = np.stack((dx, dy, np.ones_like(dx)), axis=-1)
    direction /= np.linalg.norm(direction, axis=-1, keepdims=True)
    return direction * 0.5 + 0.5


def build(source, out):
    out.mkdir(parents=True, exist_ok=True)
    for tile, (strength, rough, base_size) in TILES.items():
        color = match_edges(read_albedo(source / f'{tile}.png', base_size), 14 * (base_size // SIZE))
        save_rgb(out / f'{tile}_base.png', color, True)
        if base_size != SIZE:
            color = color[::2, ::2, :]
        height = (color @ np.array([.23, .66, .11], dtype=np.float32))
        if tile == 'curtain':
            # Warm frames stand proud of low-relief glass.
            height = np.clip(.35 + 1.75 * (color[:, :, 0] - color[:, :, 2]), 0, 1)
        if tile == 'asphalt':
            # Road paint is continuous and very shallow, with a slight aggregate texture.
            height = np.minimum(.48, height)
        save_rgb(out / f'{tile}_normal.png', tangent_normal(height, strength))
        gloss = np.clip(rough + (.54-height) * (.36 if tile != 'curtain' else .22), .09, .96)
        save_rgb(out / f'{tile}_rough.png', gloss[:, :, None])
        print(f'CITY_TILE {tile}: {base_size}px albedo / {SIZE}px normal and roughness')
    coord = np.arange(SIZE, dtype=np.float32) * (2 * np.pi / SIZE)
    x, y = np.meshgrid(coord, coord)
    # A separate looping tangent field for moving surface ripples.
    wave = np.sin(10*x + 13*y + .9*np.sin(4*y-3*x)) * .40
    wave += np.cos(16*x - 7*y + .7*np.sin(5*x+8*y)) * .27
    wave += np.sin(27*y + 11*x) * .19
    save_rgb(out / 'water_normal.png', tangent_normal(wave, 1.7))
    print(f'CITY_TILE water: {SIZE}px normal')


if __name__ == '__main__':
    src, dst = (Path(value).resolve() for value in sys.argv[sys.argv.index('--') + 1:])
    build(src, dst)
