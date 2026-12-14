"""Render a quiet stereo exterior from two CC0 crowd recordings.

Pass the original Eguobyte WAV, Unfa FLAC and an output .ogg (see audio-licenses.md).
Requires NumPy, SciPy and ffmpeg. No intelligible greeting is deliberately looped.
"""
import subprocess
import sys

import numpy as np
from scipy.signal import butter, sosfiltfilt

RATE = 32000


def crowd(path, start, lower, upper):
    raw = subprocess.check_output([
        "ffmpeg", "-v", "error", "-ss", str(start), "-i", path, "-t", "47",
        "-ar", str(RATE), "-ac", "2", "-f", "f32le", "-",
    ])
    audio = np.frombuffer(raw, dtype="<f4").reshape(-1, 2)
    filt = butter(3, [lower, upper], fs=RATE, btype="bandpass", output="sos")
    audio = sosfiltfilt(filt, audio, axis=0)
    # Keep isolated foreground voices from jumping out of the distant crowd.
    audio = np.tanh(audio / (3 * np.sqrt(np.mean(audio ** 2))))
    overlap = 3 * RATE
    angle = np.linspace(0, np.pi / 2, overlap)[:, None]
    audio[:overlap] = audio[-overlap:] * np.cos(angle) + audio[:overlap] * np.sin(angle)
    return audio[:-overlap]


def render(large, small, output):
    mix = crowd(large, 4, 185, 1850) * 0.6 + crowd(small, 1, 130, 2360) * 0.8
    mix *= 0.069 / np.sqrt(np.mean(mix ** 2))
    subprocess.run([
        "ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2",
        "-i", "-", "-c:a", "libvorbis", "-q:a", "5", output,
    ], input=mix.astype("<f4").tobytes(), check=True)


if __name__ == "__main__":
    render(*sys.argv[1:])
