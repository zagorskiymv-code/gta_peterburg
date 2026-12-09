"""Render city.ogg from the credited game recordings using FFmpeg."""
from array import array
from math import exp, pi, sin, sqrt
from pathlib import Path
import random
import subprocess
import sys
import wave

RATE = 24_000
FRAMES = 32 * RATE
ROOT = Path(__file__).resolve().parents[2] / "resources/audio"


def recorded(name, low, high):
    data = subprocess.check_output([
        "ffmpeg", "-v", "error", "-i", str(ROOT / name), "-ac", "1",
        "-ar", str(RATE), "-af", f"highpass=f={low},lowpass=f={high}",
        "-f", "s16le", "-",
    ])
    samples = array("h", data)
    if sys.byteorder == "big":
        samples.byteswap()
    peak = max(map(abs, samples))
    return [sample / peak for sample in samples]


def impact(hz, decay, rng):
    noise = 0.0
    samples = []
    for index in range(round(0.18 * RATE)):
        time = index / RATE
        noise += (rng.uniform(-1, 1) - noise) * 0.19
        tone = sin(2 * pi * hz * time) + 0.29 * sin(2 * pi * hz * 2.71 * time)
        samples.append((tone * 0.46 + noise) * min(1.0, time * 460) * exp(-decay * time))
    return samples


def render(destination):
    rng = random.Random(1899)
    mix = array("f", [0.0]) * (FRAMES * 2)

    def place(clip, time, pan, gain, speed=1.0):
        start = round(time * RATE)
        left = gain * sqrt((1 - pan) / 2)
        right = gain * sqrt((1 + pan) / 2)
        length = int((len(clip) - 1) / speed)
        for offset in range(length):
            source = offset * speed
            index = int(source)
            sample = clip[index] + (clip[index + 1] - clip[index]) * (source - index)
            sample *= min(1.0, min(offset, length - 1 - offset) / 760)
            frame = (start + offset) % FRAMES * 2
            mix[frame] += sample * left
            mix[frame + 1] += sample * right

    steps = recorded("footsteps/gravel_recording.wav", 170, 1800)
    names = ("greeting_andrey.wav", "greeting_doctorandus.wav", "greeting_kerbush.wav")
    voices = [recorded("voices/" + name, 220, 1050) for name in names]
    hooves = [impact(hz, 26, rng) for hz in (119, 147, 174, 193)]
    rattle = [impact(hz, 39, rng) for hz in (184, 275, 342)]

    for time, direction in ((1.2, 1), (12.8, -1), (24.9, 1)):
        for beat in range(24):
            progress = beat / 23
            near = sin(pi * progress) ** 1.5
            pan = (progress * 1.5 - 0.75) * direction
            place(hooves[beat % 4], time + rng.uniform(-0.02, 0.02), pan,
                  near * 0.42, rng.uniform(0.90, 1.10))
            place(rattle[beat % 3], time + 0.12, pan, near * rng.uniform(0.045, 0.14))
            time += (0.18, 0.32, 0.20, 0.36)[beat % 4]

    for start, direction in ((0.4, -1), (7.5, 1), (18.2, -1), (28.5, 1)):
        for beat in range(7):
            place(steps, start + beat * 0.43 + rng.uniform(-0.026, 0.026),
                  direction * (0.65 - beat * 0.20), sin(pi * (beat + 1) / 8) * 0.10,
                  rng.uniform(0.88, 1.20))

    for start, pan in ((1.7, -0.5), (6.7, 0.45), (11.4, -0.2), (17.7, 0.55), (23.6, -0.6), (29.3, 0.18)):
        for index, voice in enumerate(voices):
            place(voice, start + index * rng.uniform(0.27, 0.47), pan + (index - 1) * 0.15,
                  rng.uniform(0.075, 0.14), rng.uniform(0.84, 1.09))

    gain = min(3.2, 0.68 / max(map(abs, mix)))
    output = array("h", (round(sample * gain * 32767) for sample in mix))
    if sys.byteorder == "big":
        output.byteswap()
    with wave.open(str(destination), "wb") as track:
        track.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
        track.writeframes(output.tobytes())


if __name__ == "__main__":
    render(Path(sys.argv[1]))
