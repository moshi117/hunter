"""Render HUNTER's original score and effects at 48 kHz with NumPy and FFmpeg."""

import argparse
import subprocess
import wave
from pathlib import Path

import numpy as np


RATE = 48000
TAU = 2 * np.pi
DESTINATION = Path(__file__).resolve().parents[2] / "art" / "audio"


def time(seconds):
    return np.arange(round(seconds * RATE)) / RATE


def oscillator(freq, t, phase=0):
    return np.sin(TAU * freq * t + phase)


def noise(t, rng, low, high):
    spectrum = np.fft.rfft(rng.standard_normal(len(t)))
    freq = np.fft.rfftfreq(len(t), 1 / RATE)
    band = (freq**2 / (freq**2 + low**2)) / (1 + (freq / high)**4)
    signal = np.fft.irfft(spectrum * band, len(t))
    return signal / max(0.001, np.std(signal))


def fade(t, attack=0.006, release=0.025):
    return np.minimum(t / attack, 1) * np.minimum((t[-1] - t) / release, 1)


def voice(kind, note, seconds, rng):
    t = time(seconds)
    f = 440 * 2 ** ((note - 69) / 12)
    p = TAU * f * t
    if kind in ("piano", "rhodes"):
        warmth = 0.7 if kind == "rhodes" else 1.4
        body = np.sin(p + warmth * np.exp(-3 * t) * np.sin(2.001 * p))
        body += 0.17 * np.sin(p * 1.003) + 0.09 * np.exp(-6 * t) * np.sin(p * 5.01)
        return body * np.exp(-2.1 * t) * fade(t, 0.008, 0.16)
    if kind == "pluck":
        pick = rng.uniform(0.16, 0.32)
        strings = sum(
            np.sin(p * harmonic * (1 + 0.00016 * harmonic)) * np.sin(pick * np.pi * harmonic)
            * np.exp(-t * (2.3 + harmonic * 0.66)) / harmonic**1.12
            for harmonic in range(1, 13)
        )
        attack = 0.045 * noise(t, rng, 1200, 5700) * np.exp(-90 * t)
        return (strings + attack) * fade(t, 0.003, 0.07)
    if kind == "pad":
        layer = np.sin(p) + 0.28 * np.sin(2.003 * p + 1) + 0.16 * np.sin(3.012 * p)
        layer += 0.20 * np.sin(0.998 * p + 0.7)
        return layer * fade(t, 0.44, 0.65) * (0.91 + 0.09 * oscillator(0.65, t))
    if kind == "bass":
        return (np.sin(p) + 0.25 * np.sin(2 * p) + 0.1 * np.sin(3 * p)) * np.exp(-1.9 * t) * fade(t, 0.012, 0.045)
    if kind == "drive":
        pulse = np.sin(p) + 0.45 * np.sin(2.002 * p) + 0.32 * np.sin(3.008 * p + 0.24)
        pulse += 0.2 * np.sin(5.013 * p) + 0.075 * noise(t, rng, 430, 3900) * np.exp(-15 * t)
        amp = np.tanh(2.05 * pulse) * (0.61 + 0.39 * np.exp(-6 * t))
        # Soft speaker rolloff limits the high end of the distorted harmonics.
        freq = np.fft.rfftfreq(len(t), 1 / RATE)
        amp = np.fft.irfft(np.fft.rfft(amp) / (1 + (freq / 3100)**2), len(t))
        return amp * fade(t, 0.007, 0.05)
    shimmer = np.sin(p + 0.55 * oscillator(f * 2.003, t) * np.exp(-6 * t))
    return shimmer * np.exp(-3.1 * t) * fade(t, 0.025, 0.12)


def drum(kind, rng):
    if kind == "kick":
        t = time(0.29)
        phase = TAU * (46 * t + 5.4 * (1 - np.exp(-27 * t)))
        return (np.sin(phase) * np.exp(-15 * t) + 0.11 * noise(t, rng, 700, 4300) * np.exp(-110 * t)) * fade(t)
    if kind == "snare":
        t = time(0.21)
        shell = (oscillator(176, t) + 0.45 * oscillator(309, t)) * np.exp(-23 * t)
        wire = noise(t, rng, 830, 7200) * np.exp(-22 * t)
        return (0.48 * shell + 0.39 * wire) * fade(t, 0.003)
    t = time(0.15 if kind == "open" else 0.082)
    return noise(t, rng, 4700, 12500) * np.exp((-29 if kind == "open" else -70) * t) * fade(t, 0.002)


# Chord voicings and lead phrases are written for each scene. MIDI pitches and beat offsets.
SCORES = {
    "menu_theme": (
        106, "piano",
        [(53, 60, 64, 67, 69), (50, 57, 60, 64, 65), (55, 62, 65, 69, 72), (48, 58, 62, 65, 67),
         (46, 57, 60, 62, 65), (45, 55, 60, 64, 67), (50, 57, 60, 65, 69), (48, 56, 62, 64, 67)],
        [(0, 72), (0.75, 76), (1.5, 79), (2.5, 81), (3.5, 79), (4.5, 77), (5.25, 76), (6.5, 72), (7.25, 69),
         (9, 74), (9.5, 77), (10.5, 81), (11.5, 84), (12.5, 79), (14, 77), (15.25, 74)],
    ),
    "district_day": (
        116, "pluck",
        [(50, 57, 62, 66, 69), (47, 54, 59, 62, 66), (43, 55, 59, 62, 66), (45, 57, 61, 64, 69),
         (42, 54, 57, 62, 69), (47, 54, 59, 64, 66), (43, 55, 59, 62, 69), (45, 55, 61, 64, 67)],
        [(0.5, 74), (1.5, 78), (2, 81), (3, 83), (4, 78), (5, 74), (6.5, 71), (7.5, 74),
         (8.5, 78), (9, 81), (10.5, 86), (11.5, 83), (12.75, 81), (13.5, 76), (14.5, 73)],
    ),
    "district_evening": (
        92, "rhodes",
        [(44, 55, 60, 63, 70), (41, 51, 56, 60, 67), (46, 53, 56, 60, 65), (51, 55, 61, 65, 72),
         (49, 56, 60, 63, 68), (48, 55, 58, 63, 67), (41, 51, 56, 60, 63), (51, 55, 61, 64, 70)],
        [(0.5, 70), (1.25, 72), (2, 75), (3.25, 72), (4.5, 67), (5.5, 68), (6.25, 72), (7.5, 75),
         (8.5, 77), (9.25, 75), (10, 72), (11.25, 70), (12.5, 73), (13, 72), (14.5, 67)],
    ),
    "district_night": (
        76, "pad",
        [(38, 50, 53, 57, 64), (36, 48, 55, 62, 64), (35, 47, 53, 57, 62), (33, 45, 52, 55, 60),
         (34, 46, 53, 57, 64), (41, 48, 53, 57, 62), (43, 50, 53, 58, 62), (33, 45, 52, 58, 62)],
        [(0.75, 69), (2.5, 76), (5, 74), (7.25, 67), (8.75, 74), (11, 77), (13.5, 72), (15, 64)],
    ),
    "combat_drive": (
        146, "drive",
        [(42, 49, 54, 57, 61), (38, 45, 50, 57, 62), (40, 47, 52, 56, 59), (37, 44, 49, 53, 61),
         (42, 49, 54, 57, 61), (45, 52, 57, 61, 64), (38, 45, 50, 54, 57), (40, 47, 52, 56, 61)],
        [(0, 73), (0.75, 76), (1.5, 78), (2.5, 81), (3, 83), (3.5, 81), (4, 78), (5.5, 74), (6.5, 76),
         (8, 71), (9, 73), (9.5, 76), (10.5, 78), (12, 80), (13, 77), (14, 73), (15.5, 76)],
    ),
}


def compose(name, seed):
    bpm, instrument, chords, motif = SCORES[name]
    beat = 60 / bpm
    loop = np.zeros((round(64 * beat * RATE), 2))
    room = np.zeros_like(loop)
    rng = np.random.default_rng(seed)
    combat = instrument == "drive"
    night = instrument == "pad"
    evening = instrument == "rhodes"

    def mix(samples, beats, gain, pan=0, send=0.15):
        start = round(beats * beat * RATE) % len(loop)
        n = min(len(samples), len(loop) - start)
        stereo = samples[:, None] * gain * np.array([np.sqrt((1 - pan) / 2), np.sqrt((1 + pan) / 2)])
        loop[start:start + n] += stereo[:n]
        loop[:len(samples) - n] += stereo[n:]
        room[start:start + n] += send * stereo[:n]
        room[:len(samples) - n] += send * stereo[n:]

    for bar in range(16):
        chord = chords[bar % 8]
        downbeat = 4 * bar
        if combat:
            riff = [(0, 0.46), (0.5, 0.26), (0.75, 0.20), (1.25, 0.36), (2, 0.64), (3, 0.26), (3.5, 0.37)]
            for offset, length in riff:
                for side in (-1, 1):
                    for note in chord[:2]:
                        mix(voice("drive", note, length * beat, rng), downbeat + offset + (0.018 if side == 1 else 0),
                            0.082, side * 0.81, 0.08)
                mix(voice("bass", chord[0] - 12, length * beat, rng), downbeat + offset, 0.19, send=0)
        elif night:
            for index, note in enumerate(chord):
                mix(voice("pad", note, 5.1 * beat, rng), downbeat + index * 0.11,
                    0.047 if index else 0.096, (index - 2) * 0.29, 0.55)
            for index in range(4):
                mix(voice("bell", chord[2 + index % 3] + 12, 1.55 * beat, rng),
                    downbeat + 0.75 + index * 0.8, 0.035, (-1)**index * 0.52, 0.55)
        else:
            for offset in (0, 1.55, 2.5) if evening else (0, 2.5):
                mix(voice("bass", chord[0] - (12 if chord[0] > 47 else 0), 1.38 * beat, rng),
                    downbeat + offset, 0.175, send=0.04)
            if instrument == "pluck":
                arpeggio = [(0, 1), (0.5, 2), (1, 3), (1.5, 4), (2, 1), (2.5, 3), (3, 2), (3.5, 4)]
                for offset, index in arpeggio:
                    mix(voice("pluck", chord[index], 1.9 * beat, rng), downbeat + offset, 0.14, -0.53, 0.25)
                    if index > 1 and bar % 4 >= 2:
                        mix(voice("pluck", chord[index], beat, rng), downbeat + offset + 0.035, 0.06, 0.7, 0.20)
                for i, note in enumerate(chord[1:]):
                    mix(voice("pad", note, 4.35 * beat, rng), downbeat + i * 0.023, 0.028, 0.52)
            else:
                for offset in (0, 1.57, 2.82) if evening else (0, 1.5, 3):
                    for index, note in enumerate(chord[1:]):
                        mix(voice(instrument, note, 1.65 * beat, rng), downbeat + offset + index * 0.017,
                            0.062 if offset else 0.081, (index - 1.4) * 0.29, 0.30)
        if night:
            mix(drum("kick", rng), downbeat, 0.14, send=0.18)
            mix(drum("open", rng), downbeat + 2.5, 0.032, -0.46, 0.63)
        else:
            kicks = (0, 0.75, 2, 2.75, 3.5) if combat else ((0, 1.57, 2.5) if evening else (0, 2.5))
            for offset in kicks:
                mix(drum("kick", rng), downbeat + offset, 0.25 if combat else 0.18, send=0.02)
            for offset in (1, 3, 3.75) if combat and bar % 4 == 3 else (1, 3):
                mix(drum("snare", rng), downbeat + offset, 0.21 if combat else 0.091, -0.12, 0.20)
            for index in range(8):
                offset = index * 0.5 + (0.071 if evening and index % 2 else 0)
                mix(drum("open" if index == 7 else "hat", rng), downbeat + offset,
                    (0.064 if combat else 0.042) * (1 if index % 2 else 0.69), (-1)**index * 0.46, 0.12)

    lead = "piano" if instrument == "piano" else "bell" if night or combat else instrument
    for phrase in range(4):
        for index, (offset, note) in enumerate(motif):
            if phrase == 1 and (index + 1) % 4 == 0:
                continue
            pitch = note + (12 if phrase == 2 and index % 5 == 1 and not combat else 0)
            if phrase == 3 and offset >= 14:
                pitch = note - (5 if index % 2 else 0)
            gain = (0.16 if combat or night else 0.19) * (1 if phrase in (0, 2) else 0.76)
            mix(voice(lead, pitch, beat * (2.25 if night else 0.95), rng),
                phrase * 16 + offset, gain, 0.13, 0.55 if night else 0.34)

    # Wrap the ambience around the arrangement so the last bar flows into the first.
    for seconds, gain in [(0.043, 0.25), (0.073, 0.17), (0.119, 0.13),
                          (0.189, 0.14), (beat * 0.75, 0.25), (beat * 1.5, 0.10), (beat * 2.25, 0.047)]:
        loop += gain * np.roll(room[:, ::-1], round(seconds * RATE), axis=0)
    return master(loop, rms=0.135 if combat else 0.119 if not night else 0.098, peak=0.68)


def master(signal, rms, peak):
    signal = signal - np.mean(signal, axis=0)
    signal = signal * rms / max(0.001, np.sqrt(np.mean(signal**2)))
    return peak * np.tanh(signal / peak)


def effect(name, rng):
    if name.startswith("step_"):
        surface = name.split("_")[1]
        t = time(0.19 if surface != "metal" else 0.27)
        thud = oscillator(109 if surface == "metal" else 82, t) * np.exp(-35 * t)
        interval = rng.uniform(0.027, 0.042)
        heel = np.exp(-29 * t) + 0.4 * np.exp(-900 * (t - interval)**2)
        bands = {"asphalt": (380, 3700), "grass": (820, 5200), "metal": (490, 3700)}
        cloth = noise(t, rng, *bands[surface]) * heel
        if surface == "metal":
            ring = sum(oscillator(f, t) for f in (310, 771, 1363, 1910)) * np.exp(-20 * t) / 4
            signal = 0.38 * thud + 0.22 * cloth + 0.47 * ring
        elif surface == "grass":
            signal = 0.22 * thud + 0.47 * cloth * (1 + 0.30 * oscillator(62, t))
        else:
            signal = 0.45 * thud + 0.31 * cloth
        return signal * fade(t, 0.003), 0.075, 0.33
    if name in ("wind_field", "air", "dodge"):
        t = time({"wind_field": 1.1, "air": 0.32, "dodge": 0.72}[name])
        band = noise(t, rng, 210, 3600) * 0.47 + noise(t, rng, 60, 470) * 0.33
        direction = -1 if name == "dodge" else 1
        rising = np.sin(TAU * (138 * t + direction * 122 * t**2)) * 0.21
        envelope = np.sin(np.pi * (t / (t[-1] + 1 / RATE))**0.56)**1.45
        return (band + rising) * envelope * fade(t), 0.15, 0.55
    if name in ("shield_break", "heavy", "light", "hurt"):
        t = time(0.59 if name == "shield_break" else 0.32 if name == "heavy" else 0.21)
        f = {"shield_break": 74, "heavy": 67, "light": 126, "hurt": 86}[name]
        down = np.sin(TAU * (f * t + 1.9 * (1 - np.exp(-25 * t)))) * np.exp(-17 * t)
        hit = noise(t, rng, 420, 3900) * np.exp(-29 * t)
        ring = sum(oscillator(fr, t, 0.6) * np.exp(-t * (7 + i * 3))
                   for i, fr in enumerate((327, 498, 831, 1098, 1741, 2311))) / 6
        signal = 0.54 * down + 0.38 * hit
        if name in ("shield_break", "heavy"):
            signal += ring * (1.06 if name == "shield_break" else 0.42)
        if name == "shield_break":
            signal += 0.18 * noise(t, rng, 1800, 7700) * (np.exp(-900 * (t - 0.044)**2) + 0.5 * np.exp(-630 * (t - 0.159)**2))
        return signal * fade(t, 0.003), 0.18 if name != "light" else 0.115, 0.61
    if name in ("rail_pass", "rail_cabin"):
        cabin = name == "rail_cabin"
        t = time(1.45 if cabin else 4.0)
        wheel = noise(t, rng, 85, 2100)
        rolling = noise(t, rng, 29, 480) * (0.65 + 0.35 * oscillator(15, t))
        marks = (0.17, 0.32, 0.61, 0.77, 1.04, 1.16) if cabin else (0.67, 0.83, 1.42, 1.57, 2.31, 2.46, 3.03, 3.18)
        joint = sum(np.exp(-1500 * (t - mark)**2) for mark in marks)
        motor = oscillator(76, t) + 0.30 * oscillator(154, t)
        signal = (0.28 * wheel + 0.21 * rolling + 0.20 * joint * wheel + 0.30 * motor)
        if cabin:
            signal *= fade(t, 0.10, 0.18)
            width = 0.10 * noise(t, rng, 370, 1550) * fade(t, 0.10, 0.18)
            return np.column_stack((signal + width, signal - width)), 0.13, 0.48
        return signal * fade(t, 0.30, 0.46), 0.17, 0.56
    t = time({"anchor": 1.08, "ui_hover": 0.105, "ui_click": 0.198}[name])
    signal = np.zeros_like(t)
    notes = {"anchor": [(0, 76), (0.087, 81), (0.192, 85), (0.31, 88)],
             "ui_hover": [(0, 79)], "ui_click": [(0, 69), (0.035, 76)]}[name]
    for offset, note in notes:
        local = t - offset
        f = 440 * 2 ** ((note - 69) / 12)
        tone = oscillator(f, local) + 0.29 * oscillator(f * 2.68, local) * np.exp(-11 * np.maximum(local, 0))
        shape = np.clip(local / 0.004, 0, 1) * np.exp((-9 if name == "anchor" else -30) * np.maximum(local, 0))
        signal += tone * shape
    return signal * fade(t, 0.003, 0.045 if name == "anchor" else 0.016), (0.14 if name == "anchor" else 0.085), 0.43


def pcm(signal):
    return np.rint(32767 * np.clip(signal, -1, 1)).astype("<i2")


def write_wave(path, signal):
    with wave.open(str(path), "wb") as file:
        file.setnchannels(1 if signal.ndim == 1 else signal.shape[1])
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes(pcm(signal).tobytes())


def weather_loop(kind):
    rng = np.random.default_rng(9183 if kind == "rain" else 9184)
    t = time(16)
    depth = noise(t, rng, 45, 560)
    if kind == "wind":
        breath = 0.66 + 0.18 * oscillator(3 / 16, t, 0.9) + 0.16 * oscillator(5 / 16, t)
        bed = (0.67 * depth + 0.25 * noise(t, rng, 290, 1650)) * breath
        sides = 0.17 * noise(t, rng, 120, 1100) * breath
    else:
        bed = 0.24 * depth + 0.54 * noise(t, rng, 280, 5100) + 0.10 * noise(t, rng, 1820, 9200)
        sides = 0.24 * noise(t, rng, 360, 4600)
    track = np.column_stack((bed + sides, bed - sides))
    if kind == "rain":
        for _ in range(98):
            tail = time(rng.uniform(0.018, 0.10))
            drop = (oscillator(rng.uniform(620, 3250), tail) * 0.23 + noise(tail, rng, 1100, 6300) * 0.66)
            drop *= np.exp(-rng.uniform(65, 155) * tail) * fade(tail, 0.001, 0.013)
            indexes = (rng.integers(len(t)) + np.arange(len(tail))) % len(t)
            pan = rng.uniform(0.24, 0.76)
            track[indexes] += drop[:, None] * rng.uniform(0.24, 0.86) * np.array([pan, 1 - pan])
    return master(track, rms=0.135 if kind == "rain" else 0.10, peak=0.60)


def encode_ogg(path, track, ffmpeg):
    subprocess.run([ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
                    "-f", "s16le", "-ar", str(RATE), "-ac", "2", "-i", "pipe:0",
                    "-c:a", "libvorbis", "-q:a", "7", str(path)],
                   input=pcm(track).tobytes(), check=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ffmpeg", default="ffmpeg")
    parser.add_argument("--sample", type=Path, help="Optional stereo compilation of the five original themes")
    parser.add_argument("--ambience-only", action="store_true", help="Render only the two weather loops")
    args = parser.parse_args()
    DESTINATION.mkdir(parents=True, exist_ok=True)
    for kind in ("rain", "wind"):
        encode_ogg(DESTINATION / f"weather_{kind}.ogg", weather_loop(kind), args.ffmpeg)
    if args.ambience_only:
        return
    excerpts = []
    for index, name in enumerate(SCORES):
        track = compose(name, 5120 + index)
        encode_ogg(DESTINATION / f"{name}.ogg", track, args.ffmpeg)
        print(f"{name:18} {len(track) / RATE:5.2f}s stereo, peak {np.max(np.abs(track)):.3f}", flush=True)
        excerpt = track[:RATE * 7].copy()
        excerpt *= fade(time(7), 0.18, 0.35)[:, None]
        excerpts.append(excerpt)
    names = [f"step_{surface}_{i}" for surface in ("asphalt", "grass", "metal") for i in range(1, 4)]
    names += ["light", "heavy", "hurt", "air", "wind_field", "shield_break", "dodge", "rail_pass", "anchor", "ui_hover", "ui_click", "rail_cabin"]
    for index, name in enumerate(names):
        signal, rms, peak = effect(name, np.random.default_rng(741 + index))
        signal = master(signal, rms, peak)
        envelope = fade(time(len(signal) / RATE), 0.001, 0.005)
        signal *= envelope[:, None] if signal.ndim == 2 else envelope
        write_wave(DESTINATION / f"{name}.wav", signal)
    if args.sample:
        write_wave(args.sample, np.concatenate(excerpts))


if __name__ == "__main__":
    main()
