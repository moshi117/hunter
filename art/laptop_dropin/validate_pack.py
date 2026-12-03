"""Validate the asset pack in place. Run: python validate_pack.py (requires Pillow)."""

from array import array
import json
import math
from pathlib import Path
import sys
import wave

from PIL import Image


PACK_ROOT = "art/laptop_dropin"
CONTACT_SHEET_SIZE = (1920, 1660)
PORTRAITS = (
    "firefly_smile", "firefly_think", "firefly_shy", "firefly_alert",
    "firefly_combat", "sam_alert", "sam_combat",
)
ICONS = ("icon_hot_corn_soup", "icon_hot_roasted_tea", "icon_yuzu_soda", "icon_terminal_mail")
PRINTS = {
    "poster_dahaiseisai": (1024, 1536),
    "poster_tokiwadai_lab": (1024, 1536),
    "painting_gallery_01": (1024, 1024),
    "painting_gallery_02": (1024, 1024),
    "painting_gallery_03": (1024, 1024),
}
AUDIO = {
    "vending_dispense": 1.1,
    "terminal_notify": 0.45,
    "terminal_send": 0.30,
    "sam_ignite": 1.4,
    "tea_pour": 1.2,
    "door_chime": 0.9,
}


def expect(condition, message):
    if not condition:
        raise ValueError(message)


def check_png(path, size, mode):
    with Image.open(path) as image:
        expect(image.format == "PNG" and image.mode == mode, f"expected {mode} PNG")
        expect(image.size == size, f"expected {size}, got {image.size}")
        image.load()
        if mode != "RGBA":
            return
        width, height = size
        alpha = image.getchannel("A")
        corners = ((0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1))
        expect(all(alpha.getpixel(corner) == 0 for corner in corners), "corners must have zero alpha")
        histogram = alpha.histogram()
        expect(histogram[0] >= width * height * 0.15, "too little transparent background")
        expect(sum(histogram[240:]) >= width * height * 0.08, "missing opaque foreground")

        # Sample a perimeter band so four cleared pixels cannot hide a solid matte.
        pixels = image.load()
        band = max(4, width // 32)
        perimeter = (
            (x, y) for y in range(0, height, 4) for x in range(0, width, 4)
            if y < band or x < band or x >= width - band
        )
        solid_matte = 0
        total = 0
        for x, y in perimeter:
            r, g, b, a = pixels[x, y]
            solid_matte += a >= 230 and (min(r, g, b) >= 250 or max(r, g, b) <= 5)
            total += 1
        expect(solid_matte / total < 0.02, "possible solid white or black matte at the perimeter")


def check_wav(path, seconds):
    with wave.open(str(path), "rb") as wav:
        channels = wav.getnchannels()
        expect(channels in (1, 2), "expected mono or stereo")
        expect(wav.getsampwidth() == 2 and wav.getcomptype() == "NONE", "expected 16-bit PCM")
        expect(wav.getframerate() == 44100, "expected 44,100 Hz")
        frames = wav.getnframes()
        expect(frames == round(seconds * 44100), f"expected {seconds:.2f} s")
        samples = array("h")
        samples.frombytes(wav.readframes(frames))
    if sys.byteorder != "little":
        samples.byteswap()
    expect(len(samples) == frames * channels, "truncated PCM data")
    peak = max(abs(min(samples)), max(samples))
    expect(0 < peak < 32767, "silent or clipped signal")
    db = 20 * math.log10(peak / 32768)
    expect(-3 <= db <= -1, f"peak {db:.2f} dBFS is outside [-3, -1]")
    endpoints = samples[:channels] + samples[-channels:]
    expect(max(map(abs, endpoints)) <= 1, "non-silent file boundary")
    return channels, db


def main():
    root = Path(__file__).resolve().parent
    pictures = {
        **{f"portraits/{name}.png": ((1024, 1536), "RGBA") for name in PORTRAITS},
        **{f"textures/{name}.png": ((512, 512), "RGBA") for name in ICONS},
        **{f"textures/{name}.png": (size, "RGB") for name, size in PRINTS.items()},
    }
    sounds = {f"audio/{name}.wav": seconds for name, seconds in AUDIO.items()}
    required = {*pictures, *sounds, "audio/ATTRIBUTION.md", "contact_sheet.png", "manifest.json", "validate_pack.py"}
    failures = []
    checked_metadata = {}

    def run(label, check):
        try:
            check()
        except (OSError, ValueError, KeyError, TypeError, EOFError, wave.Error) as error:
            failures.append(f"{label}: {error}")

    def picture(entry, size, mode):
        check_png(root / entry, size, mode)
        checked_metadata[entry] = {"width": size[0], "height": size[1], "mode": mode}
        print(f"OK  {entry:<36} {size[0]:4} x {size[1]:4}  {mode}")

    def sound(entry, duration):
        channels, peak = check_wav(root / entry, duration)
        checked_metadata[entry] = {
            "duration_seconds": duration,
            "sample_rate_hz": 44100,
            "bit_depth": 16,
            "channels": channels,
            "peak_dbfs": round(peak, 2),
        }
        print(f"OK  {entry:<36} {duration:.2f}s, {channels}ch, 44100 Hz, 16-bit PCM, {peak:.2f} dBFS")

    for entry, (size, mode) in pictures.items():
        run(entry, lambda: picture(entry, size, mode))
    for entry, duration in sounds.items():
        run(entry, lambda: sound(entry, duration))

    def contact_sheet():
        picture("contact_sheet.png", CONTACT_SHEET_SIZE, "RGB")

    def manifest():
        data = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
        expect(data["root"] == PACK_ROOT, "incorrect repository path")
        expect(data["asset_count"] == len(pictures) + len(sounds), "incorrect asset count")
        entries = data["files"]
        indexed = {item["path"]: item for item in entries}
        expect(len(indexed) == len(entries), "duplicate manifest paths")
        expect(required == indexed.keys(), "manifest paths differ from the requested file list")
        for entry, item in indexed.items():
            expect((root / entry).is_file(), f"file missing: {entry}")
            expect(isinstance(item["usage"], str) and item["usage"].strip(), f"missing usage: {entry}")
            for field, value in checked_metadata.get(entry, {}).items():
                expect(item.get(field) == value, f"incorrect {field}: {entry}")

    run("contact sheet", contact_sheet)
    run("manifest", manifest)
    run("attribution", lambda: expect((root / "audio/ATTRIBUTION.md").stat().st_size > 0, "file is empty"))
    for failure in failures:
        print(f"FAIL  {failure}", file=sys.stderr)
    print(f"{len(pictures) + len(sounds) - sum(entry in checked_metadata for entry in (*pictures, *sounds))} asset failures; "
          f"{len(failures)} total failures")
    return bool(failures)


if __name__ == "__main__":
    sys.exit(main())
