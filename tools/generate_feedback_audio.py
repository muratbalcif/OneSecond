#!/usr/bin/env python3
"""Build Reflex Rush's original assets. Python 3 and FFmpeg (Vorbis) are required."""
from array import array
from math import exp, pi, sin
from pathlib import Path
import subprocess
import sys
import tempfile
import wave

ROOT = Path(__file__).resolve().parents[1] / "assets" / "audio"
SAMPLE_RATE = 24_000
TAU = 2 * pi

# (start frequency, end frequency, duration ms, gain), one short note per entry.
CUES = {
    "ui_click": [(520, 360, 48, 0.28)],
    "round_ready": [(325, 435, 90, 0.25)],
    "round_go": [(390, 590, 90, 0.33)],
    "target_hit": [(665, 520, 58, 0.25)],
    "partial_success": [(440, 520, 66, 0.24), (587, 620, 56, 0.20)],
    "round_success": [(470, 510, 58, 0.32), (610, 690, 112, 0.32)],
    "round_failure": [(355, 245, 145, 0.29)],
    "round_timeout": [(288, 228, 102, 0.26), (215, 172, 100, 0.22)],
    "time_warning": [(488, 466, 87, 0.20)],
    "combo_small": [(450, 470, 60, 0.28), (570, 600, 72, 0.31), (700, 730, 96, 0.29)],
    "combo_large": [(400, 425, 50, 0.31), (515, 560, 60, 0.30), (640, 680, 65, 0.30), (765, 790, 125, 0.31)],
    "level_up": [(350, 390, 68, 0.27), (440, 480, 61, 0.27), (620, 650, 106, 0.27)],
    "new_record": [(463, 490, 75, 0.31), (580, 620, 75, 0.31), (698, 731, 82, 0.31), (830, 840, 160, 0.34)],
    "game_over": [(308, 290, 95, 0.25), (252, 228, 150, 0.24)],
}

PROGRESSIONS = {
    "menu": ((48, 55, 62), (45, 52, 60), (41, 48, 57), (43, 50, 59)),
    "gameplay": ((45, 52, 57), (45, 52, 60), (41, 48, 57), (43, 50, 55)),
    "game_over": ((50, 57, 64), (46, 53, 62), (43, 50, 57), (45, 52, 60)),
}


def note(start, end, milliseconds, gain):
    count = SAMPLE_RATE * milliseconds // 1000
    for index in range(count):
        portion = index / count
        t = index / SAMPLE_RATE
        phase = TAU * t * (start + 0.5 * (end - start) * portion)
        envelope = min(1.0, t / 0.007) * ((1.0 - portion) ** 1.8)
        yield (0.86 * sin(phase) + 0.14 * sin(2.0 * phase)) * envelope * gain


def write_wave(path, samples):
    pcm = array("h", (round(max(-1.0, min(1.0, value)) * 32767) for value in samples))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(path), "wb") as output:
        output.setparams((1, 2, SAMPLE_RATE, len(pcm), "NONE", "not compressed"))
        output.writeframes(pcm.tobytes())


def music(state, chords):
    # Four slow, equal-length phrases. The smooth envelope is zero at loop edges.
    frequencies = [[440 * 2 ** ((n - 69) / 12) for n in chord] for chord in chords]
    length = 2.0
    for i in range(round(SAMPLE_RATE * length * len(chords))):
        absolute = i / SAMPLE_RATE
        index = int(absolute / length)
        t = absolute % length
        envelope = sin(pi * t / length) ** 2
        freqs = frequencies[index]
        pad = sum(sin(TAU * f * t) + 0.1 * sin(TAU * f * 2 * t) for f in freqs) / 3.3
        pluck_time = (t + 0.25) % 1.0
        pluck = sin(TAU * freqs[2] * 2 * pluck_time) * exp(-7 * pluck_time) * min(1, pluck_time / 0.014)
        yield envelope * (0.22 * pad + (0.012 if state == "gameplay" else 0.035) * pluck)


def main():
    for directory in ("sfx", "music"):
        (ROOT / directory).mkdir(parents=True, exist_ok=True)
    for cue, notes in CUES.items():
        write_wave(ROOT / "sfx" / f"{cue}.wav", (value for n in notes for value in note(*n)))
    with tempfile.TemporaryDirectory() as tmp:
        for state, chords in PROGRESSIONS.items():
            source = Path(tmp) / f"{state}.wav"
            write_wave(source, music(state, chords))
            subprocess.run(
                ["ffmpeg", "-v", "error", "-y", "-i", str(source), "-map_metadata", "-1",
                 "-c:a", "vorbis", "-strict", "experimental", "-ac", "2", "-q:a", "3", "-fflags", "+bitexact",
                 str(ROOT / "music" / f"{state}.ogg")],
                check=True,
            )


if __name__ == "__main__":
    main()
