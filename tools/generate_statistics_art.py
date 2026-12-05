#!/usr/bin/env python3
"""Statistics screen art: gold trophy hero with purple laurels on a neon platform, and neon stat icons.

Writes assets/statistics/*.svg, reusing the Game Modes generator's helpers (same neon language, ThorVG-safe:
no transforms on gradient-filled paths, glow from layered translucent strokes).
Run from the repository root: python3 tools/generate_statistics_art.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import generate_game_mode_art as gm  # noqa: E402

gm.OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "statistics")


def laurel(cx, cy, side, count=8, radius=178, color="#B266FF", light="#EBD5FF"):
    """Arc of leaves around (cx, cy); side -1 = left, 1 = right. Leaf points rotated by hand (no transform)."""
    out = []
    for i in range(count):
        t = i / (count - 1)
        angle = math.radians(200 - t * 120) if side < 0 else math.radians(-20 + t * 120)
        x = cx + radius * math.cos(angle)
        y = cy + radius * math.sin(angle) * 0.9
        tangent = angle + (math.pi / 2 if side < 0 else -math.pi / 2)
        leaf = 52 - i * 3
        out_dir = (math.cos(angle) * 0.35 + math.cos(tangent), math.sin(angle) * 0.35 + math.sin(tangent))
        norm = math.hypot(*out_dir)
        dx, dy = out_dir[0] / norm * leaf, out_dir[1] / norm * leaf
        px, py = -dy * 0.42, dx * 0.42
        tip = (x + dx, y + dy)
        d = (f"M{x:.1f} {y:.1f}Q{x + dx / 2 + px:.1f} {y + dy / 2 + py:.1f} {tip[0]:.1f} {tip[1]:.1f}"
             f"Q{x + dx / 2 - px:.1f} {y + dy / 2 - py:.1f} {x:.1f} {y:.1f}Z")
        out.append(gm.glow_stroke(f'<path d="{d}"/>', color, 4, layers=3, base=0.35))
        out.append(f'<path d="{d}" fill="url(#leaf)" stroke="{light}" stroke-opacity="0.7" stroke-width="2"/>')
    start = math.radians(200) if side < 0 else math.radians(-20)
    end = math.radians(80) if side < 0 else math.radians(100)
    x0, y0 = cx + radius * math.cos(start), cy + radius * math.sin(start) * 0.9
    x1, y1 = cx + radius * math.cos(end), cy + radius * math.sin(end) * 0.9
    sweep = 0 if side < 0 else 1
    out.insert(0, f'<path d="M{x0:.1f} {y0:.1f}A{radius} {radius * 0.9:.1f} 0 0 {sweep} {x1:.1f} {y1:.1f}" '
                  f'fill="none" stroke="{color}" stroke-width="4" stroke-linecap="round"/>')
    return "".join(out)


def trophy(cx, top, w, h):
    """Gold cup: bowl, handles, stem, two-step base, star emblem and gloss."""
    bowl_h = h * 0.5
    d_bowl = (f"M{cx - w / 2:.1f} {top:.1f}H{cx + w / 2:.1f}V{top + bowl_h * 0.35:.1f}"
              f"C{cx + w / 2:.1f} {top + bowl_h * 1.05:.1f} {cx + w * 0.12:.1f} {top + bowl_h * 1.1:.1f} {cx:.1f} {top + bowl_h * 1.1:.1f}"
              f"C{cx - w * 0.12:.1f} {top + bowl_h * 1.1:.1f} {cx - w / 2:.1f} {top + bowl_h * 1.05:.1f} {cx - w / 2:.1f} {top + bowl_h * 0.35:.1f}Z")
    out = [gm.glow_stroke(f'<path d="{d_bowl}"/>', "#FCD34D", 5, layers=4, base=0.3)]
    for side in (-1, 1):
        hx = cx + side * w / 2
        out.append(f'<path d="M{hx:.1f} {top + h * 0.06:.1f}C{hx + side * w * 0.32:.1f} {top + h * 0.02:.1f} '
                   f'{hx + side * w * 0.3:.1f} {top + h * 0.36:.1f} {hx - side * w * 0.04:.1f} {top + h * 0.42:.1f}" '
                   f'fill="none" stroke="url(#gold)" stroke-width="{w * 0.07:.1f}" stroke-linecap="round"/>')
    out.append(f'<path d="{d_bowl}" fill="url(#gold)" stroke="#FFF3B0" stroke-width="3"/>')
    out.append(f'<rect x="{cx - w * 0.07:.1f}" y="{top + bowl_h * 1.05:.1f}" width="{w * 0.14:.1f}" height="{h * 0.18:.1f}" fill="url(#goldv)"/>')
    out.append(f'<rect x="{cx - w * 0.26:.1f}" y="{top + h * 0.72:.1f}" width="{w * 0.52:.1f}" height="{h * 0.1:.1f}" rx="5" fill="url(#gold)" stroke="#FFF3B0" stroke-width="2"/>')
    out.append(f'<rect x="{cx - w * 0.36:.1f}" y="{top + h * 0.82:.1f}" width="{w * 0.72:.1f}" height="{h * 0.14:.1f}" rx="7" fill="url(#goldv)" stroke="#FFE08A" stroke-width="2"/>')
    out.append(f'<polygon points="{gm.star_points(cx, top + bowl_h * 0.5, w * 0.16, w * 0.07)}" fill="#FFF8D6" opacity="0.9"/>')
    out.append(f'<path d="M{cx - w * 0.36:.1f} {top + bowl_h * 0.2:.1f}Q{cx - w * 0.34:.1f} {top + bowl_h * 0.8:.1f} {cx - w * 0.12:.1f} {top + bowl_h * 0.98:.1f}" '
               f'stroke="#FFFFFF" stroke-opacity="0.55" stroke-width="{w * 0.04:.1f}" fill="none" stroke-linecap="round"/>')
    return "".join(out)


def hero():
    body = ("<defs>" + gm.linear("gold", "#FFF1A8", "#E89B0C", 0, 0, 1, 1) + gm.linear("goldv", "#FFD966", "#B86E05")
            + gm.linear("leaf", "#E9D5FF", "#8B3FE0") + gm.radial("spot", "#A855F7", 0.5, 0.4)
            + gm.radial("gglow", "#FCD34D", 0.45, 0.35) + "</defs>")
    body += '<ellipse cx="384" cy="250" rx="300" ry="220" fill="url(#spot)"/>'
    body += '<ellipse cx="384" cy="210" rx="170" ry="150" fill="url(#gglow)"/>'
    body += gm.energy_rings(384, 420, 190, 36, "#22E6EF", opacity=0.45)
    body += gm.platform(384, 414, 165, ("#22E6EF", "#A855F7"))
    body += laurel(384, 236, -1)
    body += laurel(384, 236, 1)
    body += trophy(384, 92, 190, 320)
    body += gm.particles([(150, 120, 4), (620, 110, 5), (660, 260, 3), (110, 280, 3), (250, 60, 3), (520, 50, 4)],
                         "#FFE58A", 0.7)
    gm.write("stats_trophy_hero", body, (768, 512), 1.5)


def neon(name, shape, a, b, fill=True, extra=""):
    """128 px neon icon: soft glow, gradient-filled (or stroked) shape, light rim, optional detail on top."""
    body = "<defs>" + gm.linear("g", a, b, 0, 0, 1, 1) + gm.radial("h", a, 0.35, 0.4) + "</defs>"
    body += '<circle cx="64" cy="64" r="62" fill="url(#h)"/>'
    body += gm.glow_stroke(shape, a, 4, layers=3, base=0.28)
    if fill:
        body += shape.replace("/>", ' fill="url(#g)" stroke="#FFFFFF" stroke-opacity="0.55" stroke-width="2.5" stroke-linejoin="round"/>')
    else:
        body += shape.replace("/>", ' fill="none" stroke="url(#g)" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>')
    gm.write(name, body + extra, (128, 128), 1.0)


def icons():
    neon("st_trophy", '<path d="M38 26H90V44C90 62 79 74 64 74S38 62 38 44Z"/>', "#FFE58A", "#F59E0B", extra=
         '<path d="M38 32H26C26 46 32 52 40 54M90 32H102C102 46 96 52 88 54" fill="none" stroke="#FCD34D" stroke-width="6" stroke-linecap="round"/>'
         '<rect x="58" y="74" width="12" height="14" fill="#F5B700"/><rect x="42" y="88" width="44" height="12" rx="4" fill="#FCD34D"/>')
    neon("st_play", '<path d="M42 30L96 64L42 98Z"/>', "#5FF6FF", "#22B8EF")
    neon("st_target", '<circle cx="64" cy="64" r="38"/>', "#F472D0", "#C026D3", False,
         '<circle cx="64" cy="64" r="20" fill="none" stroke="#F43FC1" stroke-width="8"/><circle cx="64" cy="64" r="7" fill="#FFD1F0"/>')
    neon("st_flame", '<path d="M64 18C70 38 92 48 92 76C92 94 79 106 64 106S36 94 36 76C36 60 46 52 50 40C54 52 58 56 62 58C60 44 60 30 64 18Z"/>',
         "#FFB347", "#F43F5E", extra=
         '<path d="M64 62C68 72 78 78 78 88C78 96 72 102 64 102S50 96 50 88C50 80 56 76 58 70C60 76 62 76 64 62Z" fill="#FFE58A"/>')
    neon("st_bars", '<path d="M30 96V70M54 96V52M78 96V38M102 96V24"/>', "#C084FC", "#7954E8", False)
    neon("st_crown", '<path d="M24 92L18 40L44 62L64 30L84 62L110 40L104 92Z"/>', "#FFE58A", "#F59E0B")
    neon("st_gamepad", '<path d="M30 46H98C110 46 116 58 116 72C116 88 108 96 100 96C92 96 88 86 80 86H48C40 86 36 96 28 96C20 96 12 88 12 72C12 58 18 46 30 46Z"/>',
         "#C084FC", "#7954E8", extra=
         '<path d="M34 66H50M42 58V74" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>'
         '<circle cx="84" cy="62" r="5" fill="#FFFFFF"/><circle cx="94" cy="72" r="5" fill="#FFFFFF"/>')
    neon("st_check", '<circle cx="64" cy="64" r="40"/>', "#5EF7CF", "#14B98F", False,
         '<path d="M46 66L58 78L84 50" fill="none" stroke="#9BFFE2" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>')
    neon("st_cross", '<circle cx="64" cy="64" r="40"/>', "#FB7185", "#F43FC1", False,
         '<path d="M50 50L78 78M78 50L50 78" stroke="#FFB4C8" stroke-width="9" stroke-linecap="round"/>')
    neon("st_bolt", f'<polygon points="{gm.bolt_points(64, 64, 92)}"/>', "#FFF3B0", "#F59E0B")
    neon("st_stopwatch", '<circle cx="64" cy="70" r="38"/>', "#5FF6FF", "#22B8EF", False,
         '<path d="M52 20H76M64 20V32M64 70V48M64 70L78 80M96 36L102 30" stroke="#9BF7FF" stroke-width="8" stroke-linecap="round" fill="none"/>')
    neon("st_calendar", '<rect x="24" y="30" width="80" height="74" rx="12"/>', "#5FF6FF", "#7954E8", False,
         '<path d="M24 52H104M46 20V38M82 20V38" stroke="#9BF7FF" stroke-width="8" stroke-linecap="round"/>'
         '<path d="M48 76L60 88L82 64" fill="none" stroke="#FFFFFF" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>')
    neon("st_clock", '<circle cx="64" cy="64" r="40"/>', "#7DD3FC", "#329DFF", False,
         '<path d="M64 40V64L80 74" fill="none" stroke="#FFFFFF" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>')
    neon("st_medal", '<circle cx="64" cy="76" r="30"/>', "#FFE58A", "#F59E0B", extra=
         '<path d="M44 14L58 48M84 14L70 48" stroke="#A855F7" stroke-width="10" stroke-linecap="round"/>'
         f'<polygon points="{gm.star_points(64, 78, 16, 7)}" fill="#FFF8D6"/>')
    neon("st_star", f'<polygon points="{gm.star_points(64, 66, 46, 20)}"/>', "#E9D5FF", "#A855F7")
    neon("st_level", '<path d="M30 70L64 40L98 70M30 98L64 68L98 98"/>', "#5EF7CF", "#22E6EF", False)
    neon("st_reaction", f'<polygon points="{gm.bolt_points(64, 64, 92)}"/>', "#5FF6FF", "#7954E8")


if __name__ == "__main__":
    os.makedirs(gm.OUT, exist_ok=True)
    hero()
    icons()
    print("wrote", len([f for f in os.listdir(gm.OUT) if f.endswith(".svg")]), "svg files to", os.path.normpath(gm.OUT))
