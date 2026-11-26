# HUNTER audio credits

All recordings in this directory were produced for HUNTER by the included
`tools/audio/generate_hunter_audio.py` synthesizer. The compositions, rhythm
patterns, voices and effects use code-generated oscillators and seeded noise.
They contain no third-party recordings, sample libraries, or transcribed tracks.

| Music | In-game use |
| --- | --- |
| `menu_theme.ogg` | Main menu, electronic piano |
| `district_day.ogg` | Districts 7 and 3, guitar and synth |
| `district_evening.ogg` | District 15, City Pop / Lo-Fi |
| `district_night.ogg` | District 11, science-fiction ambience |
| `combat_drive.ogg` | Warehouse, training and street sparring, electronic rock |

The WAV files include asphalt, grass and metal footsteps, combat responses,
air currents, rail movement, anchor chimes and menu feedback. All recordings
use 48 kHz audio. The music is stereo. Spatial effects are mono sources
positioned by Godot at runtime.

`weather_rain.ogg` and `weather_wind.ogg` are original 16-second stereo loops
made with circular filtered noise and synthesized raindrops. Use
`--ambience-only` to regenerate those two files by themselves.

Rebuild with Python 3, NumPy and FFmpeg with libvorbis enabled:

```sh
python tools/audio/generate_hunter_audio.py --ffmpeg ffmpeg
```

FFmpeg is used for encoding only. The generator and its dependencies are
not needed to play the Windows build.
