"""Render three original salon-style cues to stereo Ogg Vorbis (requires ffmpeg)."""

from array import array
from math import exp, pi, sin
from pathlib import Path
import subprocess
import sys

RATE = 44100
CHORDS = [(48, 55, 60), (45, 52, 60), (50, 57, 65), (43, 55, 59),
          (48, 55, 64), (41, 53, 57), (43, 55, 62), (48, 55, 60)]
MELODY = [(72, 76, 79), (76, 74, 72), (74, 77, 81), (79, 74, 71),
          (72, 76, 84), (81, 77, 76), (74, 71, 74), (72,)]


def render(name, tempo, transpose, bars):
    beat = 60.0 / tempo
    buffer = array("f", [0.0]) * (int((len(bars) * 3 * beat + 1.8) * RATE) * 2)

    def strike(key, time, length, gain, pan):
        start = int(time * RATE) * 2
        frequency = 440 * 2 ** ((key + transpose - 69) / 12)
        for frame in range(int(length * RATE)):
            t = frame / RATE
            phase = 2 * pi * frequency * t
            hammer = min(1.0, t * 420) * min(1.0, (length - t) * 15)
            tone = sin(phase) + 0.34 * sin(phase * 2.003) * exp(-3.2 * t)
            tone += 0.13 * sin(phase * 3.018) * exp(-8 * t)
            sample = gain * hammer * tone * exp(-3.4 * t)
            buffer[start + frame * 2] += sample * (1 - pan)
            buffer[start + frame * 2 + 1] += sample * pan

    for measure, index in enumerate(bars):
        start = measure * 3 * beat
        bass, tenor, alto = CHORDS[index]
        strike(bass, start, 1.3, 0.15, 0.35)
        for beat_index in [1, 2]:
            strike(tenor, start + beat_index * beat, 0.5, 0.085, 0.43)
            strike(alto, start + beat_index * beat + 0.009, 0.5, 0.082, 0.50)
        for offset, note in enumerate(MELODY[index]):
            strike(note, start + offset * beat + 0.015, 1.17, 0.20, 0.61)

    destination = Path(__file__).resolve().parents[2] / "resources/audio/music" / (name + ".ogg")
    destination.parent.mkdir(exist_ok=True, parents=True)
    if sys.byteorder != "little":
        buffer.byteswap()
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar",
                    str(RATE), "-ac", "2", "-i", "-", "-c:a", "libvorbis", "-q:a", "5",
                    str(destination)], input=buffer.tobytes(), check=True)


if __name__ == "__main__":
    render("salon", 105, 0, list(range(8)) * 2)
    render("promenade", 86, -2, list(range(8)))
    render("resolution", 93, 2, [4, 5, 6, 7])
