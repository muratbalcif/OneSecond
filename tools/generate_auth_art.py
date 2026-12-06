#!/usr/bin/env python3
"""Auth screen art (sign in / register / recovery share it): light streaks behind the brand and the outlined
field/button glyphs (user, lock, key, eye, eye-off, shield, home, gamepad). Glyphs are near-white strokes so the
screen tints them; the streaks are full colour. The brand itself is the real wordmark + onboarding gamepad.
Run from the repository root: python3 tools/generate_auth_art.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import generate_game_mode_art as gm  # noqa: E402

gm.OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "auth")
W = "#FFFFFF"


def ring(cx, cy, r, width=2.4):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="{W}" stroke-width="{width}"/>'


def line(d, width=2.4):
    return (f'<path d="{d}" fill="none" stroke="{W}" stroke-width="{width}" stroke-linecap="round" '
            f'stroke-linejoin="round"/>')


GLYPHS = {
    "user": ring(12, 8, 4) + line("M4.5 21 C5.5 16.8 8.5 15 12 15 C15.5 15 18.5 16.8 19.5 21"),
    "lock": line("M7.5 10.5 V7.5 C7.5 5 9.5 3 12 3 C14.5 3 16.5 5 16.5 7.5 V10.5")
    + line("M5.5 10.5 H18.5 V20 C18.5 20.6 18.1 21 17.5 21 H6.5 C5.9 21 5.5 20.6 5.5 20 Z") + line("M12 14.5 V17"),
    "key": ring(8, 15.5, 4) + line("M11.3 10.2 L20 3 M17 5.5 L19.5 8 M14.8 7.3 L16.8 9.3"),
    "eye": line("M2.5 12 C5 7 8.5 5 12 5 C15.5 5 19 7 21.5 12 C19 17 15.5 19 12 19 C8.5 19 5 17 2.5 12 Z")
    + ring(12, 12, 3),
    "eye_off": line("M2.5 12 C5 7 8.5 5 12 5 C15.5 5 19 7 21.5 12 C19 17 15.5 19 12 19 C8.5 19 5 17 2.5 12 Z")
    + ring(12, 12, 3) + line("M4 20 L20 4"),
    "shield": line("M12 3 L19.5 6 V11.5 C19.5 16 16.3 19.3 12 21 C7.7 19.3 4.5 16 4.5 11.5 V6 Z") + line("M9 12 L11.2 14.2 L15.5 9.8"),
    "home": line("M4 11 L12 4 L20 11") + line("M6.5 9.5 V20 H10 V14.5 H14 V20 H17.5 V9.5"),
    "gamepad": line("M7 7.5 H17 C20 7.5 22 10.5 22 14 C22 17 20.5 18.5 18.7 18.5 C17 18.5 16.3 16.8 15.3 15.5 H8.7 "
                    "C7.7 16.8 7 18.5 5.3 18.5 C3.5 18.5 2 17 2 14 C2 10.5 4 7.5 7 7.5 Z")
    + line("M7.5 11 V15 M5.5 13 H9.5") + f'<circle cx="15.5" cy="12" r="1.1" fill="{W}"/><circle cx="17.8" cy="14.2" r="1.1" fill="{W}"/>',
    "back": line("M19 12 H5.5 M11 6 L5 12 L11 18", 2.6),
}


def streaks():
    body = "<defs>" + gm.radial("halo", "#8B5CF6", 0.5, 0.4) + gm.linear("left", "#22D3EE", "#22D3EE", 0, 0, 1, 0) + "</defs>"
    body += '<ellipse cx="390" cy="190" rx="300" ry="150" fill="url(#halo)"/>'
    for x1, y1, x2, y2, color in [(60, 230, 230, 120, "#22D3EE"), (90, 170, 200, 110, "#8B5CF6"),
                                  (720, 210, 560, 110, "#C084FC"), (690, 120, 600, 70, "#22D3EE")]:
        body += gm.glow_stroke(f'<path d="M{x1} {y1} L{x2} {y2}"/>', color, 3, layers=3, spread=2.4, base=0.2)
        body += f'<path d="M{x1} {y1} L{x2} {y2}" stroke="{color}" stroke-width="3" stroke-linecap="round"/>'
        body += (f'<polygon points="{x2},{y2 - 7} {x2 + 3},{y2 - 2} {x2 + 8},{y2} {x2 + 3},{y2 + 2} {x2},{y2 + 7} '
                 f'{x2 - 3},{y2 + 2} {x2 - 8},{y2} {x2 - 3},{y2 - 2}" fill="#FFFFFF"/>')
    body += gm.particles([(150, 60, 3), (640, 260, 3), (300, 30, 2), (520, 300, 2), (110, 300, 2)], "#E9D5FF", 0.7)
    gm.write("streaks", body, (780, 340), 1.0)


if __name__ == "__main__":
    os.makedirs(gm.OUT, exist_ok=True)
    for name, body in GLYPHS.items():
        gm.write(name, body, (24, 24), 4.0)
    streaks()
    print("wrote", len(GLYPHS) + 1, "svg files to", os.path.normpath(gm.OUT))
