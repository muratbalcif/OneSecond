#!/usr/bin/env python3
"""Onboarding art (OS-30 onboarding redesign): welcome stage (lightning streaks, floating mini-game symbols,
particles), neon gamepad, golden treasure chest, confetti, and the four difficulty icons.

The logo itself is the real brand art (assets/branding/android_adaptive_foreground.svg + assets/home/logo.svg);
nothing here redraws it. ThorVG-safe: no filters, gradients only on untransformed shapes.
Run from the repository root: python3 tools/generate_onboarding_art.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import generate_game_mode_art as gm  # noqa: E402

gm.OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "onboarding")
CYAN, PURPLE, PINK, GOLD, MINT = "#22D3EE", "#8B5CF6", "#FF4D8D", "#FFD166", "#5CF2C2"


def neon_line(d, color, width=4, opacity=1.0):
    return (gm.glow_stroke(f'<path d="{d}"/>', color, width, layers=3, spread=2.6, base=0.18)
            + f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linecap="round" '
              f'stroke-linejoin="round" opacity="{opacity}"/>')


def symbol_target(cx, cy, r, color):
    return "".join(neon_line(f"M{cx - k} {cy} a{k} {k} 0 1 0 {2 * k} 0 a{k} {k} 0 1 0 {-2 * k} 0", color, 3)
                   for k in (r, r * 0.6)) + f'<circle cx="{cx}" cy="{cy}" r="{r * 0.22}" fill="{color}"/>'


def symbol_grid(cx, cy, s, color):
    out = neon_line(f"M{cx - s} {cy - s} h{2 * s} v{2 * s} h{-2 * s} Z", color, 3)
    for i in range(3):
        for j in range(3):
            x, y = cx - s * 0.62 + i * s * 0.62, cy - s * 0.62 + j * s * 0.62
            out += f'<rect x="{x - s * 0.2:.1f}" y="{y - s * 0.2:.1f}" width="{s * 0.4:.1f}" height="{s * 0.4:.1f}" rx="2" fill="{color}" opacity="{0.9 if (i + j) % 2 == 0 else 0.45}"/>'
    return out


def symbol_calc(cx, cy, s, color):
    out = neon_line(f"M{cx - s * 0.8} {cy - s} h{1.6 * s} v{2 * s} h{-1.6 * s} Z", color, 3)
    out += f'<rect x="{cx - s * 0.55}" y="{cy - s * 0.75}" width="{s * 1.1}" height="{s * 0.45}" rx="2" fill="{color}" opacity="0.6"/>'
    for i in range(2):
        for j in range(2):
            out += f'<circle cx="{cx - s * 0.3 + i * s * 0.6}" cy="{cy + 0.1 * s + j * s * 0.5}" r="{s * 0.13}" fill="{color}"/>'
    return out


def symbol_brain(cx, cy, s, color):
    d = (f"M{cx} {cy + s} C{cx - s * 1.2} {cy + s} {cx - s * 1.3} {cy - s * 0.2} {cx - s * 0.7} {cy - s * 0.6} "
         f"C{cx - s * 0.6} {cy - s * 1.2} {cx} {cy - s * 1.1} {cx} {cy - s * 0.7} "
         f"C{cx} {cy - s * 1.1} {cx + s * 0.6} {cy - s * 1.2} {cx + s * 0.7} {cy - s * 0.6} "
         f"C{cx + s * 1.3} {cy - s * 0.2} {cx + s * 1.2} {cy + s} {cx} {cy + s} Z M{cx} {cy - s * 0.7} V{cy + s}")
    return neon_line(d, color, 3)


def welcome_stage():
    # 390 x 300 logical stage behind the logo: lightning streaks, floating symbols, particles.
    body = "<defs>" + gm.radial("core", PURPLE, 0.55, 0.4) + gm.radial("cyan", CYAN, 0.35, 0.4) + "</defs>"
    body += '<ellipse cx="390" cy="300" rx="330" ry="260" fill="url(#core)"/>'
    body += '<ellipse cx="390" cy="320" rx="200" ry="160" fill="url(#cyan)"/>'
    for d, color in [("M40 420 L150 360 L120 352 L250 300", CYAN), ("M740 430 L640 370 L668 362 L540 310", PINK),
                     ("M70 140 L170 190 L150 200 L260 250", PURPLE), ("M720 130 L620 180 L640 190 L530 245", CYAN)]:
        body += neon_line(d, color, 3, 0.75)
    body += symbol_target(130, 110, 26, PINK) + symbol_calc(660, 100, 26, CYAN)
    body += symbol_brain(110, 300, 24, PURPLE) + symbol_grid(670, 300, 24, GOLD)
    body += gm.particles([(250, 80, 3), (540, 60, 4), (600, 200, 3), (190, 220, 3), (330, 40, 2), (460, 520, 3),
                          (300, 540, 2), (700, 470, 3), (80, 500, 3)], "#E9D5FF", 0.7)
    gm.write("welcome_stage", body, (780, 600), 1.0)


def gamepad():
    body = "<defs>" + gm.linear("pad", "#2A1F66", "#120E33") + gm.linear("edge", CYAN, PINK, 0, 0, 1, 0) + "</defs>"
    shape = ("M90 40 H270 C320 40 350 80 352 130 C354 180 330 205 300 205 C275 205 262 188 245 168 H115 "
             "C98 188 85 205 60 205 C30 205 6 180 8 130 C10 80 40 40 90 40 Z")
    body += gm.glow_stroke(f'<path d="{shape}"/>', PURPLE, 6, layers=4, spread=3.0, base=0.2)
    body += f'<path d="{shape}" fill="url(#pad)" stroke="url(#edge)" stroke-width="6"/>'
    body += f'<rect x="62" y="104" width="64" height="20" rx="6" fill="{CYAN}"/><rect x="84" y="82" width="20" height="64" rx="6" fill="{CYAN}"/>'
    for (x, y, c) in [(270, 92, PINK), (300, 118, GOLD), (240, 118, MINT), (270, 144, CYAN)]:
        body += f'<circle cx="{x}" cy="{y}" r="12" fill="{c}"/>'
    body += f'<polygon points="{gm.bolt_points(180, 118, 54)}" fill="#7DF3FF"/>'
    gm.write("gamepad", body, (360, 220), 1.5)


def chest():
    body = ("<defs>" + gm.radial("halo", GOLD, 0.6, 0.4) + gm.linear("wood", "#B4642A", "#6B3410")
            + gm.linear("lid", "#C97A33", "#7A3E14") + gm.linear("gold", "#FFF1B8", "#E9A52A")
            + gm.linear("glow", "#FFF6C9", "#FFD166") + "</defs>")
    body += '<ellipse cx="200" cy="190" rx="190" ry="150" fill="url(#halo)"/>'
    # open lid behind the coins
    body += '<path d="M78 150 L96 62 C100 44 116 34 134 34 H266 C284 34 300 44 304 62 L322 150 Z" fill="url(#lid)"/>'
    body += '<path d="M78 150 L96 62 C100 44 116 34 134 34 H266 C284 34 300 44 304 62 L322 150" fill="none" stroke="url(#gold)" stroke-width="10" stroke-linejoin="round"/>'
    body += '<path d="M200 34 V150" stroke="url(#gold)" stroke-width="12"/>'
    # light beam and coin pile
    body += '<path d="M110 150 L150 70 H250 L290 150 Z" fill="url(#glow)" opacity="0.55"/>'
    for (x, y, r) in [(130, 150, 22), (165, 140, 24), (200, 134, 26), (236, 140, 24), (270, 150, 22),
                      (150, 122, 18), (250, 122, 18), (200, 110, 20)]:
        body += (f'<circle cx="{x}" cy="{y + 3}" r="{r}" fill="#D98E12"/><circle cx="{x}" cy="{y}" r="{r}" fill="#FFC93A"/>'
                 f'<circle cx="{x}" cy="{y}" r="{r * 0.66:.1f}" fill="#FFB020"/>')
    # chest body
    body += '<rect x="70" y="150" width="260" height="130" rx="16" fill="url(#wood)"/>'
    body += '<rect x="70" y="150" width="260" height="130" rx="16" fill="none" stroke="url(#gold)" stroke-width="10"/>'
    body += '<rect x="70" y="150" width="260" height="22" fill="url(#gold)"/>'
    for x in (118, 282):
        body += f'<rect x="{x - 9}" y="150" width="18" height="130" fill="url(#gold)" opacity="0.9"/>'
    # lightning lock emblem
    body += '<circle cx="200" cy="214" r="34" fill="url(#gold)"/><circle cx="200" cy="214" r="26" fill="#7A3E14"/>'
    body += f'<polygon points="{gm.bolt_points(200, 214, 36)}" fill="#FFE58A"/>'
    body += gm.particles([(60, 70, 4), (350, 60, 5), (30, 200, 3), (372, 210, 3), (120, 20, 3), (290, 16, 4)], "#FFF2C2", 0.85)
    gm.write("chest", body, (400, 300), 1.4)


def confetti():
    rng = [(40, 40, PINK, 20), (110, 18, CYAN, -30), (190, 50, GOLD, 45), (260, 22, PURPLE, 10), (340, 46, MINT, -15),
           (70, 110, GOLD, 60), (330, 120, PINK, -40), (20, 170, CYAN, 25), (380, 180, GOLD, -60), (150, 96, MINT, 70),
           (250, 100, PINK, -20), (60, 240, PURPLE, 35), (350, 250, CYAN, 50)]
    body = ""
    for x, y, color, angle in rng:
        body += (f'<rect x="{x - 6}" y="{y - 3}" width="12" height="6" rx="2" fill="{color}" '
                 f'transform="rotate({angle} {x} {y})"/>')
    body += "".join(f'<circle cx="{x}" cy="{y}" r="3.5" fill="{c}"/>' for x, y, c in
                    [(90, 70, CYAN), (300, 70, GOLD), (200, 16, PINK), (30, 120, MINT), (370, 110, PURPLE)])
    gm.write("confetti", body, (400, 280), 1.4)


def speed_icons():
    leaf = ("<defs>" + gm.linear("leaf", "#B6FFD9", "#22C55E") + "</defs>"
            + gm.glow_stroke('<path d="M20 108 C20 50 60 18 112 16 C110 70 82 108 20 108 Z"/>', "#4ADE80", 4)
            + '<path d="M20 108 C20 50 60 18 112 16 C110 70 82 108 20 108 Z" fill="url(#leaf)"/>'
            + '<path d="M24 104 C50 78 72 58 100 30" fill="none" stroke="#0B3B22" stroke-width="5" stroke-linecap="round"/>')
    gm.write("speed_relaxed", leaf, (128, 128), 1.5)
    bolt = ("<defs>" + gm.linear("bolt", "#E0FBFF", CYAN) + "</defs>"
            + gm.glow_stroke(f'<polygon points="{gm.bolt_points(64, 64, 104)}"/>', CYAN, 5)
            + f'<polygon points="{gm.bolt_points(64, 64, 104)}" fill="url(#bolt)"/>')
    gm.write("speed_balanced", bolt, (128, 128), 1.5)
    marks = '<polygon points="64,14 110,58 110,80 64,38 18,80 18,58"/><polygon points="64,60 110,104 110,120 64,84 18,120 18,104"/>'
    hard = ("<defs>" + gm.linear("hard", "#FFF3C4", GOLD) + "</defs>" + gm.glow_stroke(marks, GOLD, 4)
            + marks.replace("/>", ' fill="url(#hard)"/>'))
    gm.write("speed_hard", hard, (128, 128), 1.5)
    outer = ("M64 120 C34 120 18 98 22 72 C26 50 42 42 44 18 C60 30 66 46 64 60 C72 54 78 44 78 34 "
             "C98 52 108 76 104 94 C100 110 84 120 64 120 Z")
    inner = "M64 116 C48 116 40 104 42 92 C44 80 54 74 58 62 C68 72 72 80 72 88 C76 84 80 80 80 74 C90 86 90 98 86 106 C82 112 74 116 64 116 Z"
    flame = ("<defs>" + gm.linear("fire", "#FFB547", "#FF3B3B") + gm.linear("core", "#FFF3B0", "#FFB547") + "</defs>"
             + gm.glow_stroke(f'<path d="{outer}"/>', "#FF6A3D", 4) + f'<path d="{outer}" fill="url(#fire)"/>'
             + f'<path d="{inner}" fill="url(#core)"/>')
    gm.write("speed_extreme", flame, (128, 128), 1.5)


if __name__ == "__main__":
    os.makedirs(gm.OUT, exist_ok=True)
    welcome_stage()
    gamepad()
    chest()
    confetti()
    speed_icons()
    print("wrote", len([f for f in os.listdir(gm.OUT) if f.endswith(".svg")]), "svg files to", os.path.normpath(gm.OUT))
