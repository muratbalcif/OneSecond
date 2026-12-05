#!/usr/bin/env python3
"""Premium neon Game Mode art (icons, heroes, rule glyphs) for Reflex Rush.

Writes assets/game_modes/*.svg. Pure vector: gradients and layered translucent strokes stand in for blur so
ThorVG (Godot's SVG importer) renders them identically on every device. No text inside any illustration.
Run from the repository root: python3 tools/generate_game_mode_art.py
"""
import math
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "game_modes")


def write(name, body, view=(256, 256), scale=1.0):
    w, h = view
    svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="{int(w * scale)}" height="{int(h * scale)}" '
           f'viewBox="0 0 {w} {h}">{body}</svg>\n')
    with open(os.path.join(OUT, name + ".svg"), "w") as handle:
        handle.write(svg)


def radial(id_, color, opacity=0.6, mid=0.35):
    return (f'<radialGradient id="{id_}"><stop offset="0" stop-color="{color}" stop-opacity="{opacity}"/>'
            f'<stop offset="{mid}" stop-color="{color}" stop-opacity="{opacity * 0.45:.3f}"/>'
            f'<stop offset="1" stop-color="{color}" stop-opacity="0"/></radialGradient>')


def linear(id_, a, b, x1=0, y1=0, x2=0, y2=1):
    return (f'<linearGradient id="{id_}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}">'
            f'<stop offset="0" stop-color="{a}"/><stop offset="1" stop-color="{b}"/></linearGradient>')


def glow_stroke(shape, color, width, layers=4, spread=3.2, base=0.16):
    """Soft neon halo: the same outline stroked wide and faint, then narrower and stronger."""
    out = []
    for i in range(layers, 0, -1):
        out.append(shape.replace("/>", f' fill="none" stroke="{color}" stroke-width="{width + i * spread * width / 2:.1f}" '
                                       f'stroke-opacity="{base / i:.3f}" stroke-linejoin="round" stroke-linecap="round"/>'))
    return "".join(out)


def heart_d(cx, cy, s):
    p = [(0.5, 0.92), (0.15, 0.66), (0, 0.46), (0, 0.29), (0, 0.12), (0.13, 0), (0.28, 0), (0.38, 0), (0.46, 0.05),
         (0.5, 0.15), (0.54, 0.05), (0.62, 0), (0.72, 0), (0.87, 0), (1, 0.12), (1, 0.29), (1, 0.46), (0.85, 0.66),
         (0.5, 0.92)]
    q = [(cx + (x - 0.5) * s, cy + (y - 0.46) * s) for x, y in p]
    f = lambda pt: f"{pt[0]:.1f} {pt[1]:.1f}"
    d = f"M{f(q[0])}"
    for i in range(1, len(q), 3):
        d += f"C{f(q[i])} {f(q[i + 1])} {f(q[i + 2])}"
    return d + "Z"


def bolt_points(cx, cy, s):
    p = [(0.6, 0), (0.12, 0.58), (0.44, 0.58), (0.34, 1), (0.88, 0.38), (0.55, 0.38), (0.72, 0)]
    return " ".join(f"{cx + (x - 0.5) * s:.1f},{cy + (y - 0.5) * s:.1f}" for x, y in p)


def star_points(cx, cy, outer, inner, rotation=-90):
    pts = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = math.radians(rotation + i * 36)
        pts.append(f"{cx + r * math.cos(a):.1f},{cy + r * math.sin(a):.1f}")
    return " ".join(pts)


def stopwatch(cx, cy, r, ring, face, hand, ticks=12, sweep=None):
    body = []
    # crown and side buttons
    body.append(f'<rect x="{cx - r * 0.16:.1f}" y="{cy - r * 1.32:.1f}" width="{r * 0.32:.1f}" height="{r * 0.2:.1f}" rx="{r * 0.06:.1f}" fill="{ring}"/>')
    body.append(f'<rect x="{cx - r * 0.08:.1f}" y="{cy - r * 1.16:.1f}" width="{r * 0.16:.1f}" height="{r * 0.2:.1f}" fill="{ring}"/>')
    body.append(f'<rect x="{cx + r * 0.72:.1f}" y="{cy - r * 0.98:.1f}" width="{r * 0.2:.1f}" height="{r * 0.14:.1f}" rx="{r * 0.05:.1f}" '
                f'transform="rotate(45 {cx + r * 0.82:.1f} {cy - r * 0.91:.1f})" fill="{ring}"/>')
    body.append(f'<circle cx="{cx}" cy="{cy}" r="{r:.1f}" fill="{face}"/>')
    body.append(glow_stroke(f'<circle cx="{cx}" cy="{cy}" r="{r:.1f}"/>', ring, r * 0.06))
    body.append(f'<circle cx="{cx}" cy="{cy}" r="{r:.1f}" fill="none" stroke="{ring}" stroke-width="{r * 0.1:.1f}"/>')
    if sweep:
        a0, a1, color = sweep
        large = 1 if (a1 - a0) % 360 > 180 else 0
        rr = r * 0.78
        x0, y0 = cx + rr * math.cos(math.radians(a0)), cy + rr * math.sin(math.radians(a0))
        x1, y1 = cx + rr * math.cos(math.radians(a1)), cy + rr * math.sin(math.radians(a1))
        body.append(f'<path d="M{cx} {cy}L{x0:.1f} {y0:.1f}A{rr:.1f} {rr:.1f} 0 {large} 1 {x1:.1f} {y1:.1f}Z" fill="{color}" fill-opacity="0.28"/>')
    for i in range(ticks):
        a = math.radians(i * 360 / ticks - 90)
        r0 = r * (0.7 if i % 3 == 0 else 0.78)
        body.append(f'<line x1="{cx + r0 * math.cos(a):.1f}" y1="{cy + r0 * math.sin(a):.1f}" x2="{cx + r * 0.86 * math.cos(a):.1f}" '
                    f'y2="{cy + r * 0.86 * math.sin(a):.1f}" stroke="{ring}" stroke-opacity="0.85" stroke-width="{r * (0.05 if i % 3 == 0 else 0.03):.1f}" stroke-linecap="round"/>')
    return "".join(body)


def gloss(cx, cy, rx, ry, opacity=0.35):
    return (f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{ry}" fill="url(#gloss)" opacity="{opacity}"/>')


GLOSS = linear("gloss", "#FFFFFF", "#FFFFFF00")


def orb(accent, secondary, inner):
    """Shared circular icon frame: dark glass disc, gradient neon ring, soft radial glow."""
    return ("<defs>" + radial("halo", accent, 0.55, 0.45) + linear("ring", accent, secondary, 0, 0, 1, 1)
            + f'<radialGradient id="disc" cx="0.5" cy="0.38" r="0.7"><stop offset="0" stop-color="{inner}"/>'
            + '<stop offset="1" stop-color="#0B1024"/></radialGradient>' + GLOSS + "</defs>"
            + '<circle cx="128" cy="128" r="126" fill="url(#halo)"/>'
            + '<circle cx="128" cy="128" r="98" fill="url(#disc)"/>'
            + glow_stroke('<circle cx="128" cy="128" r="98"/>', accent, 6, layers=3, spread=2.4, base=0.22)
            + '<circle cx="128" cy="128" r="98" fill="none" stroke="url(#ring)" stroke-width="6"/>')


def particles(points, color, opacity=0.8):
    return "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{color}" opacity="{opacity}"/>' for x, y, r in points)


def icons():
    # Classic: stopwatch with a lightning bolt, cyan → purple ring.
    body = orb("#22E6EF", "#7954E8", "#1B2C55")
    body += stopwatch(128, 136, 52, "#22E6EF", "#101A3A", "#FFFFFF")
    body += f'<polygon points="{bolt_points(128, 136, 62)}" fill="#7DF3FF"/>'
    body += f'<polygon points="{bolt_points(128, 136, 62)}" fill="none" stroke="#B794FF" stroke-width="3" stroke-linejoin="round"/>'
    write("icon_classic", body)

    # Survival: one big glossy heart and two small ones.
    body = orb("#F43F88", "#F43FC1", "#3A1438") + ("<defs>" + linear("hp", "#FF8FC4", "#E11D74")
            + linear("hs", "#FFA6D8", "#F43FC1") + "</defs>")
    for cx, cy, s, fill in [(84, 112, 44, "url(#hs)"), (172, 112, 44, "url(#hs)"), (128, 140, 92, "url(#hp)")]:
        d = heart_d(cx, cy, s)
        body += glow_stroke(f'<path d="{d}"/>', "#F43F88", s * 0.05, layers=3, base=0.25)
        body += f'<path d="{d}" fill="{fill}" stroke="#FFD1E6" stroke-opacity="0.7" stroke-width="{s * 0.025:.1f}"/>'
        body += f'<path d="M{cx - s * 0.32:.1f} {cy - s * 0.12:.1f}Q{cx - s * 0.28:.1f} {cy - s * 0.38:.1f} {cx - s * 0.06:.1f} {cy - s * 0.36:.1f}" stroke="#FFFFFF" stroke-opacity="0.75" stroke-width="{s * 0.06:.1f}" stroke-linecap="round" fill="none"/>'
    write("icon_survival", body)

    # Marathon: blue stopwatch with speed trails.
    body = orb("#329DFF", "#22E6EF", "#13305E")
    for i, (y, length) in enumerate([(110, 46), (134, 60), (158, 40)]):
        body += f'<line x1="{58 - length * 0.2:.0f}" y1="{y}" x2="{58 + length * 0.6:.0f}" y2="{y}" stroke="#22E6EF" stroke-opacity="{0.9 - i * 0.2:.1f}" stroke-width="7" stroke-linecap="round"/>'
    body += stopwatch(142, 138, 50, "#4DB3FF", "#0F2148", "#FFFFFF", sweep=(-90, 30, "#22E6EF"))
    body += '<line x1="142" y1="138" x2="168" y2="152" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>'
    body += '<circle cx="142" cy="138" r="7" fill="#FFFFFF"/>'
    write("icon_marathon", body)

    # Zen: glowing emerald lotus.
    body = orb("#25E8B5", "#00C9A7", "#0F3A3A") + "<defs>" + linear("pet", "#9BFFE2", "#14B98F") + "</defs>"
    body += lotus(128, 168, 1.0)
    body += '<ellipse cx="128" cy="176" rx="58" ry="8" fill="#25E8B5" opacity="0.35"/>'
    write("icon_zen", body)

    # Extreme: large golden bolt with electric glow.
    body = orb("#FCD34D", "#FF9F43", "#3A2A10") + "<defs>" + linear("bolt", "#FFF3B0", "#F59E0B") + "</defs>"
    body += glow_stroke(f'<polygon points="{bolt_points(128, 128, 150)}"/>', "#FCD34D", 6, layers=4, base=0.3)
    body += f'<polygon points="{bolt_points(128, 128, 150)}" fill="url(#bolt)" stroke="#FFF7D6" stroke-width="3" stroke-linejoin="round"/>'
    body += particles([(66, 84, 4), (196, 168, 5), (190, 80, 3), (70, 176, 3)], "#FFE58A")
    write("icon_extreme", body)

    # Category Master: purple neon star with a gold inner star.
    body = orb("#A855F7", "#F43FC1", "#2A1650") + "<defs>" + linear("st", "#D8B4FE", "#9333EA") + linear("gold", "#FFF1A8", "#F5B700") + "</defs>"
    body += glow_stroke(f'<polygon points="{star_points(128, 132, 78, 34)}"/>', "#C084FC", 5, layers=3, base=0.3)
    body += f'<polygon points="{star_points(128, 132, 78, 34)}" fill="url(#st)" stroke="#F3E8FF" stroke-width="3" stroke-linejoin="round"/>'
    body += f'<polygon points="{star_points(128, 132, 36, 16)}" fill="url(#gold)"/>'
    write("icon_category_master", body)


def lotus(cx, by, k):
    """Five petals. Points are rotated here: ThorVG drops gradient fills on paths that carry a transform."""
    def rot(x, y, angle):
        a = math.radians(angle)
        dx, dy = x - cx, y - by
        return cx + dx * math.cos(a) - dy * math.sin(a), by + dx * math.sin(a) + dy * math.cos(a)
    out = []
    for angle, h, w, color in [(-62, 70, 20, "#0FA37F"), (62, 70, 20, "#0FA37F"), (-34, 84, 24, "url(#pet)"),
                               (34, 84, 24, "url(#pet)"), (0, 96, 28, "url(#pet)")]:
        h *= k
        w *= k
        c1 = rot(cx - w, by - h * 0.55, angle)
        tip = rot(cx, by - h, angle)
        c2 = rot(cx + w, by - h * 0.55, angle)
        d = (f"M{cx} {by}Q{c1[0]:.1f} {c1[1]:.1f} {tip[0]:.1f} {tip[1]:.1f}"
             f"Q{c2[0]:.1f} {c2[1]:.1f} {cx} {by}Z")
        out.append(f'<path d="{d}" fill="{color}" stroke="#C9FFF0" stroke-opacity="0.6" stroke-width="{2 * k:.1f}"/>')
    return "".join(out)


def platform(cx, cy, rx, colors, base="#0A0F26"):
    """Futuristic circular platform: glowing top rim, two energy rings and a light cone."""
    a, b = colors
    out = ["<defs>" + linear("pf", a, b, 0, 0, 1, 0) + radial("pglow", a, 0.6, 0.4) + "</defs>"]
    out.append(f'<ellipse cx="{cx}" cy="{cy + 8}" rx="{rx * 1.5}" ry="{rx * 0.38}" fill="url(#pglow)"/>')
    out.append(f'<ellipse cx="{cx}" cy="{cy + 20}" rx="{rx}" ry="{rx * 0.2}" fill="{base}"/>')
    out.append(f'<rect x="{cx - rx}" y="{cy}" width="{rx * 2}" height="20" fill="{base}"/>')
    out.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{rx * 0.2}" fill="#141A3A"/>')
    out.append(glow_stroke(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{rx * 0.2}"/>', a, 4, layers=3, base=0.3))
    out.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx}" ry="{rx * 0.2}" fill="none" stroke="url(#pf)" stroke-width="5"/>')
    out.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx * 0.7}" ry="{rx * 0.13}" fill="none" stroke="{b}" stroke-opacity="0.7" stroke-width="3"/>')
    out.append(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx * 0.4}" ry="{rx * 0.07}" fill="{a}" opacity="0.5"/>')
    out.append(f'<ellipse cx="{cx}" cy="{cy + 20}" rx="{rx}" ry="{rx * 0.2}" fill="none" stroke="{b}" stroke-opacity="0.45" stroke-width="3"/>')
    return "".join(out)


def ambient(c1, c2):
    return ("<defs>" + radial("amb1", c1, 0.45, 0.4) + radial("amb2", c2, 0.4, 0.4) + "</defs>"
            # Kept inside the 768x512 canvas so the glow fades out before the image edge (no visible box).
            + '<ellipse cx="250" cy="250" rx="220" ry="230" fill="url(#amb1)"/>'
            + '<ellipse cx="518" cy="240" rx="220" ry="230" fill="url(#amb2)"/>')


def energy_rings(cx, cy, rx, ry, color, count=3, opacity=0.5):
    return "".join(f'<ellipse cx="{cx}" cy="{cy}" rx="{rx + i * 46}" ry="{ry + i * 12}" fill="none" stroke="{color}" '
                   f'stroke-opacity="{opacity / (i + 1):.2f}" stroke-width="{3 - i * 0.6:.1f}"/>' for i in range(count))


def heroes():
    view = (768, 512)
    scale = 1.5
    # Survival: three neon hearts floating over a platform, purple-pink rings, cyan/magenta ambient light.
    body = ambient("#22E6EF", "#F43FC1")
    body += energy_rings(384, 400, 200, 44, "#C026D3")
    body += platform(384, 396, 170, ("#F43FC1", "#A855F7"))
    body += "<defs>" + linear("hp", "#FF9ACB", "#E11D74") + linear("hs", "#FFB0DD", "#F43FC1") + GLOSS + "</defs>"
    for cx, cy, s, fill in [(240, 228, 132, "url(#hs)"), (528, 228, 132, "url(#hs)"), (384, 196, 188, "url(#hp)")]:
        d = heart_d(cx, cy, s)
        body += glow_stroke(f'<path d="{d}"/>', "#F43F88", s * 0.04, layers=4, base=0.28)
        body += f'<path d="{d}" fill="{fill}" stroke="#FFE1F0" stroke-opacity="0.8" stroke-width="{s * 0.02:.1f}"/>'
        body += f'<path d="M{cx - s * 0.32:.1f} {cy - s * 0.12:.1f}Q{cx - s * 0.28:.1f} {cy - s * 0.38:.1f} {cx - s * 0.06:.1f} {cy - s * 0.36:.1f}" stroke="#FFFFFF" stroke-opacity="0.8" stroke-width="{s * 0.05:.1f}" stroke-linecap="round" fill="none"/>'
    body += particles([(150, 140, 4), (620, 130, 5), (660, 300, 3), (110, 300, 3), (300, 80, 3), (480, 70, 4)], "#FF9AD5", 0.7)
    write("hero_survival", body, view, scale)

    # Classic: big stopwatch with lightning, cyan-purple energy ring and lightning particles.
    body = ambient("#22E6EF", "#7954E8")
    body += energy_rings(384, 410, 190, 40, "#22E6EF")
    body += platform(384, 404, 160, ("#22E6EF", "#7954E8"))
    body += stopwatch(384, 236, 128, "#22E6EF", "#0F1838", "#FFFFFF")
    body += "<defs>" + linear("cb", "#B8FBFF", "#7954E8") + "</defs>"
    body += glow_stroke(f'<polygon points="{bolt_points(384, 236, 150)}"/>', "#7DF3FF", 5, layers=3, base=0.3)
    body += f'<polygon points="{bolt_points(384, 236, 150)}" fill="url(#cb)" stroke="#E0FDFF" stroke-width="3" stroke-linejoin="round"/>'
    for x, y, s in [(170, 150, 40), (600, 170, 34), (640, 300, 26)]:
        body += f'<polygon points="{bolt_points(x, y, s)}" fill="#7DF3FF" opacity="0.75"/>'
    write("hero_classic", body, view, scale)

    # Marathon: big blue stopwatch with speed trails and a full-minute sweep.
    body = ambient("#329DFF", "#22E6EF")
    body += energy_rings(400, 410, 190, 40, "#329DFF")
    body += platform(400, 404, 160, ("#329DFF", "#22E6EF"))
    for i, (y, x0, length) in enumerate([(180, 90, 170), (226, 60, 210), (272, 80, 180), (318, 110, 140)]):
        body += f'<line x1="{x0}" y1="{y}" x2="{x0 + length}" y2="{y}" stroke="#22E6EF" stroke-opacity="{0.75 - i * 0.12:.2f}" stroke-width="{10 - i}" stroke-linecap="round"/>'
    body += stopwatch(420, 240, 124, "#4DB3FF", "#0E1E44", "#FFFFFF", ticks=60 // 5, sweep=(-90, 200, "#22E6EF"))
    body += '<line x1="420" y1="240" x2="420" y2="150" stroke="#FFFFFF" stroke-width="9" stroke-linecap="round"/>'
    body += '<line x1="420" y1="240" x2="480" y2="270" stroke="#22E6EF" stroke-width="7" stroke-linecap="round"/>'
    body += '<circle cx="420" cy="240" r="12" fill="#FFFFFF"/>'
    write("hero_marathon", body, view, scale)

    # Zen: glowing emerald lotus on a calm platform with soft particles.
    body = ambient("#25E8B5", "#00C9A7")
    body += energy_rings(384, 404, 180, 36, "#25E8B5", opacity=0.35)
    body += platform(384, 398, 150, ("#25E8B5", "#00C9A7"))
    body += "<defs>" + linear("pet", "#B5FFEA", "#12B48C") + radial("lg", "#5EF7CF", 0.55, 0.4) + "</defs>"
    body += '<ellipse cx="384" cy="300" rx="190" ry="150" fill="url(#lg)"/>'
    body += lotus(384, 372, 2.5)
    body += particles([(200, 160, 4), (580, 150, 5), (520, 90, 3), (250, 90, 3), (620, 260, 3), (150, 270, 4)], "#9BFFE2", 0.65)
    write("hero_zen", body, view, scale)

    # Extreme: golden bolt, electric sparks, orange-gold platform.
    body = ambient("#FF9F43", "#FCD34D")
    body += energy_rings(384, 410, 190, 40, "#FF9F43")
    body += platform(384, 404, 160, ("#FCD34D", "#FF9F43"))
    body += "<defs>" + linear("bolt", "#FFF6C2", "#F59E0B") + "</defs>"
    body += glow_stroke(f'<polygon points="{bolt_points(384, 220, 290)}"/>', "#FCD34D", 8, layers=5, base=0.32)
    body += f'<polygon points="{bolt_points(384, 220, 290)}" fill="url(#bolt)" stroke="#FFFBE6" stroke-width="5" stroke-linejoin="round"/>'
    for x, y, a in [(210, 150, 20), (570, 140, -30), (600, 280, 15), (180, 290, -20)]:
        body += (f'<polyline points="{x},{y} {x + 18},{y + 14} {x + 8},{y + 22} {x + 30},{y + 40}" transform="rotate({a} {x} {y})" '
                 f'fill="none" stroke="#FFE58A" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" opacity="0.85"/>')
    write("hero_extreme", body, view, scale)

    # Category Master: large purple-gold star with orbiting geometric shapes.
    body = ambient("#A855F7", "#F43FC1")
    body += energy_rings(384, 410, 190, 40, "#A855F7")
    body += platform(384, 404, 160, ("#A855F7", "#F43FC1"))
    body += "<defs>" + linear("st", "#E9D5FF", "#9333EA") + linear("gold", "#FFF3B0", "#F5B700") + "</defs>"
    body += '<ellipse cx="384" cy="226" rx="250" ry="70" fill="none" stroke="#C084FC" stroke-opacity="0.55" stroke-width="3" transform="rotate(-12 384 226)"/>'
    body += glow_stroke(f'<polygon points="{star_points(384, 226, 150, 64)}"/>', "#C084FC", 6, layers=4, base=0.3)
    body += f'<polygon points="{star_points(384, 226, 150, 64)}" fill="url(#st)" stroke="#F5EBFF" stroke-width="4" stroke-linejoin="round"/>'
    body += f'<polygon points="{star_points(384, 230, 70, 30)}" fill="url(#gold)"/>'
    body += '<circle cx="150" cy="270" r="22" fill="#22E6EF"/>'
    body += '<rect x="590" y="160" width="40" height="40" rx="6" fill="#F43FC1" transform="rotate(18 610 180)"/>'
    body += '<polygon points="200,120 226,166 174,166" fill="#FCD34D"/>'
    body += '<rect x="560" y="290" width="34" height="34" fill="#25E8B5" transform="rotate(45 577 307)"/>'
    write("hero_category_master", body, view, scale)


def glyphs():
    """Small rule/statistic glyphs (64 px), single-colour white so the UI tints them."""
    g = {
        "rule_heart": f'<path d="{heart_d(32, 34, 50)}" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linejoin="round"/>',
        "rule_infinity": '<path d="M32 32C24 20 10 20 10 32s14 12 22 0 22-12 22 0-14 12-22 0z" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linejoin="round"/>',
        "rule_chart": '<rect x="10" y="34" width="9" height="20" rx="3" fill="#FFFFFF"/><rect x="27" y="22" width="9" height="32" rx="3" fill="#FFFFFF"/><rect x="44" y="10" width="9" height="44" rx="3" fill="#FFFFFF"/>',
        "rule_trophy": '<path d="M20 10h24v14c0 9-5 16-12 16s-12-7-12-16z" fill="#FFFFFF"/><path d="M20 14h-8c0 9 4 13 9 14M44 14h8c0 9-4 13-9 14" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/><rect x="29" y="40" width="6" height="8" fill="#FFFFFF"/><rect x="20" y="48" width="24" height="7" rx="2" fill="#FFFFFF"/>',
        "rule_stopwatch": '<circle cx="32" cy="36" r="20" fill="none" stroke="#FFFFFF" stroke-width="5"/><path d="M26 8h12M32 8v8M32 36V24M48 18l4-4" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round" fill="none"/>',
        "rule_no_deadline": '<circle cx="32" cy="34" r="20" fill="none" stroke="#FFFFFF" stroke-width="5"/><path d="M32 34V22M26 8h12M12 54L52 14" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round" fill="none"/>',
        "rule_target": '<circle cx="32" cy="32" r="22" fill="none" stroke="#FFFFFF" stroke-width="5"/><circle cx="32" cy="32" r="12" fill="none" stroke="#FFFFFF" stroke-width="5"/><circle cx="32" cy="32" r="4" fill="#FFFFFF"/>',
        "rule_lotus": '<path d="M32 52C20 44 16 32 20 18c8 4 12 12 12 20 0-8 4-16 12-20 4 14 0 26-12 34z" fill="none" stroke="#FFFFFF" stroke-width="5" stroke-linejoin="round"/><path d="M10 40c6 8 14 12 22 12s16-4 22-12" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/>',
        "rule_bolt": f'<polygon points="{bolt_points(32, 32, 52)}" fill="#FFFFFF"/>',
        "rule_level": '<path d="M14 34l18-16 18 16M14 50l18-16 18 16" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>',
        "rule_one_mistake": '<circle cx="32" cy="32" r="22" fill="none" stroke="#FFFFFF" stroke-width="5"/><path d="M24 24l16 16M40 24L24 40" stroke="#FFFFFF" stroke-width="5" stroke-linecap="round"/>',
        "rule_category": '<circle cx="20" cy="20" r="9" fill="#FFFFFF"/><rect x="35" y="11" width="18" height="18" rx="3" fill="#FFFFFF"/><polygon points="20,36 30,54 10,54" fill="#FFFFFF"/><rect x="37" y="37" width="14" height="14" fill="#FFFFFF" transform="rotate(45 44 44)"/>',
        "rule_star": f'<polygon points="{star_points(32, 34, 26, 11)}" fill="#FFFFFF"/>',
        "rule_gamepad": '<rect x="6" y="20" width="52" height="28" rx="14" fill="none" stroke="#FFFFFF" stroke-width="5"/><path d="M18 34h10M23 29v10" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round"/><circle cx="42" cy="31" r="3.5" fill="#FFFFFF"/><circle cx="48" cy="37" r="3.5" fill="#FFFFFF"/>',
        "chevron_right": '<path d="M24 14l18 18-18 18" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>',
        "back_arrow": '<path d="M50 32H16M30 16L14 32l16 16" fill="none" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>',
        "pause_bars": '<rect x="18" y="14" width="10" height="36" rx="4" fill="#FFFFFF"/><rect x="36" y="14" width="10" height="36" rx="4" fill="#FFFFFF"/>',
        "play_solid": '<path d="M20 12v40l34-20z" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="3" stroke-linejoin="round"/>',
    }
    for name, body in g.items():
        write(name, body, (64, 64), 2.0)


def background():
    """Low-cost static arena backdrop: navy gradient, corner glows and a few faint neon streaks."""
    body = ("<defs>" + linear("bg", "#0D1230", "#080C1C") + radial("c1", "#7954E8", 0.5, 0.4) + radial("c2", "#329DFF", 0.4, 0.4)
            + radial("c3", "#F43FC1", 0.3, 0.4) + "</defs>"
            + '<rect width="390" height="844" fill="url(#bg)"/>'
            + '<ellipse cx="0" cy="0" rx="300" ry="300" fill="url(#c1)"/>'
            + '<ellipse cx="390" cy="420" rx="260" ry="300" fill="url(#c2)"/>'
            + '<ellipse cx="40" cy="844" rx="280" ry="260" fill="url(#c3)"/>')
    for x0, y0, x1, y1, color, o in [(300, 0, 390, 120, "#A855F7", 0.35), (330, 0, 390, 70, "#22E6EF", 0.25),
                                     (0, 640, 90, 844, "#F43FC1", 0.3), (0, 700, 50, 844, "#7954E8", 0.3)]:
        body += f'<line x1="{x0}" y1="{y0}" x2="{x1}" y2="{y1}" stroke="{color}" stroke-opacity="{o}" stroke-width="2"/>'
    write("arena_neon_background", body, (390, 844), 2.0)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    icons()
    heroes()
    glyphs()
    background()
    print("wrote", len([f for f in os.listdir(OUT) if f.endswith(".svg")]), "svg files to", os.path.normpath(OUT))
