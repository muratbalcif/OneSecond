#!/usr/bin/env python3
"""Regenerates the cosmetic sound packs so each pack has its own timbre.

Run from the repository root: python3 tools/generate_sound_packs.py
default/ui_click.wav is the hand-tuned soft pop and is left untouched.
"""
import math
import struct
import wave

SR = 24000
EVENTS = ["ui_click", "round_start", "correct", "incorrect", "timeout", "combo", "level_up", "new_record",
          "reward_claim"]

# Each event is a list of (semitones from the pack's root, note length in seconds).
MELODIES = {
    "ui_click": [(12, 0.05)],
    "round_start": [(0, 0.08), (7, 0.12)],
    "correct": [(4, 0.07), (11, 0.12)],
    "incorrect": [(3, 0.1), (-2, 0.18)],
    "timeout": [(0, 0.12), (-5, 0.12), (-12, 0.22)],
    "combo": [(7, 0.05), (11, 0.05), (14, 0.09)],
    "level_up": [(0, 0.08), (4, 0.08), (7, 0.08), (12, 0.2)],
    "new_record": [(0, 0.1), (7, 0.1), (12, 0.1), (16, 0.12), (19, 0.3)],
    "reward_claim": [(12, 0.06), (16, 0.06), (19, 0.06), (24, 0.18)],
}

PACKS = {
    # root Hz, waveform, attack s, decay rate, gain, vibrato depth, echo
    "default": dict(root=523.0, wave="triangle", attack=0.004, decay=14.0, gain=0.30, vibrato=0.0, echo=0.0),
    "arcade": dict(root=659.0, wave="square", attack=0.002, decay=10.0, gain=0.16, vibrato=0.0, echo=0.0),
    "retro": dict(root=392.0, wave="pulse", attack=0.001, decay=6.0, gain=0.15, vibrato=0.0, echo=0.0),
    "soft": dict(root=440.0, wave="sine", attack=0.012, decay=22.0, gain=0.28, vibrato=0.0, echo=0.0),
    "space": dict(root=587.0, wave="sine", attack=0.02, decay=8.0, gain=0.24, vibrato=0.012, echo=0.35),
}


def oscillator(kind: str, phase: float) -> float:
    cycle = (phase / (2 * math.pi)) % 1.0
    if kind == "sine":
        return math.sin(phase) + 0.2 * math.sin(2 * phase)
    if kind == "triangle":
        return 4 * abs(cycle - 0.5) - 1
    if kind == "square":
        return 1.0 if cycle < 0.5 else -1.0
    if kind == "pulse":
        # 8-bit flavour: 25 % duty cycle, quantised to 16 levels.
        return round((1.0 if cycle < 0.25 else -1.0) * 8) / 8
    raise ValueError(kind)


def render(pack: dict, melody: list) -> list:
    out: list = []
    for semitones, length in melody:
        freq = pack["root"] * 2 ** (semitones / 12)
        phase = 0.0
        for i in range(int(SR * length)):
            t = i / SR
            wobble = 1 + pack["vibrato"] * math.sin(2 * math.pi * 6 * t)
            phase += 2 * math.pi * freq * wobble / SR
            envelope = min(1.0, t / pack["attack"]) * math.exp(-t * pack["decay"])
            release = min(1.0, (length - t) / 0.006)  # avoid clicks between notes
            out.append(pack["gain"] * envelope * release * oscillator(pack["wave"], phase))
    if pack["echo"] > 0:
        delay = int(SR * 0.09)
        out += [0.0] * delay * 3
        for i in range(delay, len(out)):
            out[i] += out[i - delay] * pack["echo"]
    return out


def write(path: str, samples: list) -> None:
    peak = max(1e-9, max(abs(v) for v in samples))
    scale = 0.32 / peak  # same -10 dB peak as the previous packs
    with wave.open(path, "wb") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(SR)
        handle.writeframes(b"".join(struct.pack("<h", int(v * scale * 32767)) for v in samples))


def main() -> None:
    for name, pack in PACKS.items():
        for event in EVENTS:
            if name == "default" and event == "ui_click":
                continue
            write(f"assets/cosmetics/audio/{name}/{event}.wav", render(pack, MELODIES[event]))


if __name__ == "__main__":
    main()
