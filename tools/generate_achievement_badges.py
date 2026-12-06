#!/usr/bin/env python3
"""One badge glyph per achievement (ACH_001..ACH_050), drawn from what the achievement asks for.

Glyphs are near-white two-tone (full + 35 % layers) so the card tints them with the rarity colour when
unlocked and a muted grey when locked; the rarity ring around them is drawn by the card.
Each category has its own motif and every tier changes the drawing (count, frame or ornament), so no
two badges are the same. ThorVG-safe: plain paths, circles, rects and polygons, no text.
Run from the repository root: python3 tools/generate_achievement_badges.py
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import generate_game_mode_art as gm  # noqa: E402

gm.OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "achievements")
W = "#FFFFFF"


def soft(shape):
    return shape.replace("/>", ' fill-opacity="0.35"/>', 1)


def stroke(d, width=4.0, opacity=1.0):
    return (f'<path d="{d}" fill="none" stroke="{W}" stroke-width="{width}" stroke-linecap="round" '
            f'stroke-linejoin="round" stroke-opacity="{opacity}"/>')


def fill(d, opacity=1.0):
    return f'<path d="{d}" fill="{W}" fill-opacity="{opacity}"/>'


def circle(cx, cy, r, opacity=1.0):
    return f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="{r:.2f}" fill="{W}" fill-opacity="{opacity}"/>'


def ring(cx, cy, r, width=3.0, opacity=1.0):
    return (f'<circle cx="{cx:.2f}" cy="{cy:.2f}" r="{r:.2f}" fill="none" stroke="{W}" stroke-width="{width}" '
            f'stroke-opacity="{opacity}"/>')


def poly(points, opacity=1.0):
    text = " ".join(f"{x:.2f},{y:.2f}" for x, y in points)
    return f'<polygon points="{text}" fill="{W}" fill-opacity="{opacity}"/>'


def star(cx, cy, outer, inner=None, opacity=1.0, tips=5):
    inner = inner or outer * 0.45
    points = []
    for index in range(tips * 2):
        radius = outer if index % 2 == 0 else inner
        angle = -math.pi / 2 + index * math.pi / tips
        points.append((cx + radius * math.cos(angle), cy + radius * math.sin(angle)))
    return poly(points, opacity)


def pips(count, y=58.0, radius=2.2, gap=6.0, opacity=1.0):
    start = 32 - gap * (count - 1) / 2
    return "".join(circle(start + gap * i, y, radius, opacity) for i in range(count))


def sparkles(points):
    return "".join(star(x, y, r, r * 0.35, 0.9, 4) for x, y, r in points)


# --- motifs -----------------------------------------------------------------------------------------------

def trophy(scale=1.0, dy=0.0):
    s, o = scale, dy
    cup = fill(f"M{32-14*s} {14*s+o} H{32+14*s} V{24*s+o} C{32+14*s} {34*s+o} {32+8*s} {40*s+o} 32 {40*s+o} "
               f"C{32-8*s} {40*s+o} {32-14*s} {34*s+o} {32-14*s} {24*s+o} Z")
    handles = stroke(f"M{32-14*s} {18*s+o} H{32-20*s} V{22*s+o} C{32-20*s} {28*s+o} {32-16*s} {31*s+o} {32-11*s} {32*s+o} "
                     f"M{32+14*s} {18*s+o} H{32+20*s} V{22*s+o} C{32+20*s} {28*s+o} {32+16*s} {31*s+o} {32+11*s} {32*s+o}",
                     3.2 * s)
    base = (f'<rect x="{32-3*s:.2f}" y="{40*s+o:.2f}" width="{6*s:.2f}" height="{7*s:.2f}" fill="{W}"/>'
            + f'<rect x="{32-11*s:.2f}" y="{47*s+o:.2f}" width="{22*s:.2f}" height="{5*s:.2f}" rx="{2*s:.2f}" fill="{W}" fill-opacity="0.35"/>')
    return cup + handles + base


def gamepad():
    body = fill("M18 22 H46 C54 22 58 30 58 38 C58 46 54 50 49 50 C45 50 43 46 40 43 H24 C21 46 19 50 15 50 "
                "C10 50 6 46 6 38 C6 30 10 22 18 22 Z", 0.35)
    outline = stroke("M18 22 H46 C54 22 58 30 58 38 C58 46 54 50 49 50 C45 50 43 46 40 43 H24 C21 46 19 50 15 50 "
                     "C10 50 6 46 6 38 C6 30 10 22 18 22 Z", 3.4)
    cross = (f'<rect x="14" y="33" width="12" height="4" rx="1.5" fill="{W}"/>'
             f'<rect x="18" y="29" width="4" height="12" rx="1.5" fill="{W}"/>')
    return body + outline + cross + circle(42, 31, 3) + circle(48, 37, 3) + circle(36, 37, 2.2, 0.6)


def target(arrow=True):
    out = ring(30, 34, 22, 4) + ring(30, 34, 13, 4) + circle(30, 34, 5)
    if arrow:
        out += stroke("M30 34 L52 12", 3.4) + poly([(52, 12), (53, 4), (60, 11)]) + stroke("M47 9 L44 6 M55 17 L58 20", 2.6)
    return out


def crown(dy=0.0, jewels=True):
    d = (f"M10 {44+dy} L8 {20+dy} L21 {31+dy} L32 {14+dy} L43 {31+dy} L56 {20+dy} L54 {44+dy} Z")
    out = fill(d) + f'<rect x="10" y="{46+dy}" width="44" height="6" rx="2.5" fill="{W}" fill-opacity="0.35"/>'
    if jewels:
        out += circle(8, 18 + dy, 3.5) + circle(32, 11 + dy, 3.5) + circle(56, 18 + dy, 3.5)
    return out


def medal():
    ribbon = poly([(20, 4), (30, 4), (36, 24), (26, 24)], 0.35) + poly([(44, 4), (34, 4), (28, 24), (38, 24)], 0.6)
    return ribbon + circle(32, 40, 18) + ring(32, 40, 13, 2, 0.0) + star(32, 40, 11, 5, 0.35)


def bolt(cx=32, cy=32, s=1.0, opacity=1.0):
    pts = [(4, -26), (-14, 4), (-2, 4), (-6, 26), (14, -6), (2, -6), (8, -26)]
    return poly([(cx + x * s, cy + y * s) for x, y in pts], opacity)


def shield(opacity=0.35, outline=True):
    d = "M32 5 L54 13 V31 C54 45 44 54 32 59 C20 54 10 45 10 31 V13 Z"
    return fill(d, opacity) + (stroke(d, 3.2) if outline else "")


def flame(cx=32, cy=34, s=1.0, opacity=1.0, core=True):
    def p(x, y):
        return f"{cx + x * s:.2f} {cy + y * s:.2f}"
    d = (f"M{p(0, 24)} C{p(-14, 24)} {p(-20, 12)} {p(-17, 0)} C{p(-14, -10)} {p(-6, -12)} {p(-6, -24)} "
         f"C{p(4, -18)} {p(8, -10)} {p(7, -2)} C{p(11, -6)} {p(13, -10)} {p(13, -14)} "
         f"C{p(19, -6)} {p(20, 4)} {p(18, 10)} C{p(15, 19)} {p(9, 24)} {p(0, 24)} Z")
    out = fill(d, opacity)
    if core:
        c = (f"M{p(0, 22)} C{p(-7, 22)} {p(-10, 15)} {p(-8, 9)} C{p(-6, 4)} {p(-1, 2)} {p(0, -4)} "
             f"C{p(6, 2)} {p(9, 8)} {p(8, 13)} C{p(7, 19)} {p(4, 22)} {p(0, 22)} Z")
        out += f'<path d="{c}" fill="#0B1020" fill-opacity="0.45"/>'
    return out


def diamond(cx=32, cy=33, s=1.0, opacity=1.0, facets=False):
    pts = [(-20, -8), (-10, -20), (10, -20), (20, -8), (0, 22)]
    out = poly([(cx + x * s, cy + y * s) for x, y in pts], opacity)
    if facets:
        out += stroke(f"M{cx-20*s:.2f} {cy-8*s:.2f} H{cx+20*s:.2f} M{cx-8*s:.2f} {cy-8*s:.2f} L{cx:.2f} {cy+22*s:.2f} "
                      f"L{cx+8*s:.2f} {cy-8*s:.2f} M{cx-10*s:.2f} {cy-20*s:.2f} L{cx-8*s:.2f} {cy-8*s:.2f} "
                      f"M{cx+10*s:.2f} {cy-20*s:.2f} L{cx+8*s:.2f} {cy-8*s:.2f}", 1.8 * s).replace(f'stroke="{W}"', 'stroke="#0B1020"')
    return out


def laurel_pair(opacity=0.6):
    out = ""
    for side in (-1, 1):
        for index in range(4):
            angle = math.radians(200 - index * 28) if side < 0 else math.radians(-20 + index * 28)
            x = 32 + math.cos(angle) * 25
            y = 36 - math.sin(angle) * 22 + 4
            out += (f'<ellipse cx="{x:.2f}" cy="{y:.2f}" rx="3" ry="6" fill="{W}" fill-opacity="{opacity}" '
                    f'transform="rotate({(-side) * (30 + index * 25):.1f} {x:.2f} {y:.2f})"/>')
    return out


def heart():
    d = "M32 54 C18 44 6 35 6 22 C6 13 13 7 21 7 C26 7 30 10 32 14 C34 10 38 7 43 7 C51 7 58 13 58 22 C58 35 46 44 32 54 Z"
    return fill(d) + stroke("M14 30 H22 L26 22 L32 38 L36 28 H50", 3.0).replace(f'stroke="{W}"', 'stroke="#0B1020"')


def flag():
    pole = f'<rect x="12" y="6" width="4" height="52" rx="2" fill="{W}"/>'
    cells = ""
    for row in range(3):
        for col in range(4):
            cells += (f'<rect x="{16 + col * 9}" y="{8 + row * 8}" width="9" height="8" fill="{W}" '
                      f'fill-opacity="{1.0 if (row + col) % 2 == 0 else 0.3}"/>')
    return pole + cells + stroke("M16 8 H52 V32 H16", 2.0, 0.8)


def moon():
    d = "M40 8 C26 10 16 22 16 36 C16 49 27 58 40 58 C47 58 53 55 57 50 C33 52 24 26 40 8 Z"
    return fill(d) + sparkles([(46, 22, 6), (54, 34, 4)]) + circle(36, 40, 2, 0.35)


def burst():
    pts = []
    for index in range(16):
        radius = 28 if index % 2 == 0 else 15
        angle = -math.pi / 2 + index * math.pi / 8
        pts.append((32 + radius * math.cos(angle), 33 + radius * math.sin(angle)))
    return (poly(pts, 0.35) + stroke("M32 18 V36", 5) + circle(32, 45, 3))


def grid_master():
    out = ""
    for row in range(2):
        for col in range(2):
            out += f'<rect x="{8 + col * 26}" y="{8 + row * 26}" width="22" height="22" rx="5" fill="{W}" fill-opacity="0.35"/>'
    return out + f'<circle cx="32" cy="32" r="15" fill="#0B1020" fill-opacity="0.6"/>' + star(32, 32, 13)


def stopwatch(seconds):
    out = ring(32, 36, 20, 4) + f'<rect x="28" y="6" width="8" height="6" rx="2" fill="{W}"/>' + stroke("M46 18 L50 14", 3.2)
    angle = math.radians(-90 + seconds * 72)
    out += fill(f"M32 36 L{32 + 13 * math.cos(angle - 1.4):.2f} {36 + 13 * math.sin(angle - 1.4):.2f} "
                f"A13 13 0 0 1 {32 + 13 * math.cos(angle):.2f} {36 + 13 * math.sin(angle):.2f} Z", 0.35)
    out += stroke(f"M32 36 L{32 + 14 * math.cos(angle):.2f} {36 + 14 * math.sin(angle):.2f}", 3.2) + circle(32, 36, 3)
    for index in range(5):
        tick = math.radians(-90 + index * 72)
        filled = index < seconds
        out += circle(32 + 17.5 * math.cos(tick), 36 + 17.5 * math.sin(tick), 2.2 if filled else 1.4,
                      1.0 if filled else 0.4)
    return out


def calendar(filled, total_cells=15, mark=None):
    out = (f'<rect x="8" y="12" width="48" height="44" rx="7" fill="{W}" fill-opacity="0.35"/>'
           f'<rect x="8" y="12" width="48" height="12" rx="6" fill="{W}"/>'
           f'<rect x="17" y="6" width="5" height="12" rx="2.5" fill="{W}"/>'
           f'<rect x="42" y="6" width="5" height="12" rx="2.5" fill="{W}"/>')
    if mark == "check":
        return out + stroke("M20 40 L28 48 L44 32", 5)
    if mark == "star":
        return out + star(32, 40, 13)
    for index in range(total_cells):
        row, col = divmod(index, 5)
        on = index < filled
        out += (f'<rect x="{12.5 + col * 8}" y="{28 + row * 8.5}" width="6" height="6" rx="1.5" fill="{W}" '
                f'fill-opacity="{1.0 if on else 0.25}"/>')
    return out


def weekly(stars, crowned=False, wings=False):
    out = shield()
    if wings:
        out = (fill("M10 20 C2 24 0 34 4 42 C6 36 9 33 12 32 Z", 0.6)
               + fill("M54 20 C62 24 64 34 60 42 C58 36 55 33 52 32 Z", 0.6) + out)
    if crowned:
        out += poly([(20, 26), (20, 14), (26, 20), (32, 11), (38, 20), (44, 14), (44, 26)]) + star(32, 40, 9)
        return out
    positions = {1: [(32, 32, 11)], 3: [(22, 28, 6.5), (42, 28, 6.5), (32, 42, 7.5)],
                 5: [(21, 22, 5), (43, 22, 5), (32, 30, 6.5), (23, 42, 5), (41, 42, 5)]}[stars]
    for x, y, r in positions:
        out += star(x, y, r)
    return out


def chevrons(count, top_star=False):
    out = ""
    base = 50 - (count - 1) * 4
    for index in range(count):
        y = base - index * 11 + (count - 1) * 4
        out += stroke(f"M12 {y + 6} L32 {y - 6} L52 {y + 6}", 6)
    if top_star:
        out += star(32, 13, 9)
    return out


def level_legend():
    return star(32, 34, 27, 12, 0.35) + stroke("M20 38 L32 26 L44 38 M20 48 L32 36 L44 48", 5) + crown_small()


def crown_small():
    return poly([(22, 14), (22, 4), (27, 9), (32, 2), (37, 9), (42, 4), (42, 14)])


def chain(links):
    out = ""
    width = 44 / links
    for index in range(links):
        x = 10 + index * width
        out += (f'<rect x="{x:.2f}" y="24" width="{width + 6:.2f}" height="16" rx="8" fill="none" stroke="{W}" '
                f'stroke-width="4" stroke-opacity="{1.0 if index % 2 == 0 else 0.6}"/>')
    return out


def sun(rays, inner=10.0):
    out = circle(32, 32, inner)
    for index in range(rays):
        angle = index * 2 * math.pi / rays
        x1, y1 = 32 + (inner + 5) * math.cos(angle), 32 + (inner + 5) * math.sin(angle)
        x2, y2 = 32 + (inner + 14) * math.cos(angle), 32 + (inner + 14) * math.sin(angle)
        out += stroke(f"M{x1:.2f} {y1:.2f} L{x2:.2f} {y2:.2f}", 3.2 if rays < 10 else 2.4,
                      1.0 if index % 2 == 0 or rays < 10 else 0.55)
    return out


def sun_moon():
    return sun(8, 9).replace("32 32", "24 32") + fill(
        "M46 14 C38 16 33 23 33 31 C33 40 40 46 48 46 C52 46 56 44 58 41 C45 41 39 25 46 14 Z")


def infinity():
    d = "M32 32 C26 22 12 20 10 32 C12 44 26 42 32 32 C38 22 52 20 54 32 C52 44 38 42 32 32 Z"
    return stroke(d, 5) + star(32, 12, 7) + sparkles([(12, 50, 3.5), (52, 50, 3.5)])


BADGES = {
    # first_steps: first win, first game, 10 / 50 / 100 correct rounds
    "ach_001": trophy(),
    "ach_002": gamepad(),
    "ach_003": target(),
    "ach_004": crown(4),
    "ach_005": medal(),
    # reflex_mastery: 250 .. 10000 correct rounds
    "ach_006": bolt(),
    "ach_007": ring(32, 32, 26, 3.5, 0.6) + bolt(s=0.8),
    "ach_008": bolt(22, 32, 0.75, 0.45) + bolt(38, 32, 0.85),
    "ach_009": shield() + bolt(32, 32, 0.7),
    "ach_010": sun(12, 18).replace(circle(32, 32, 18), circle(32, 32, 18, 0.35)) + bolt(32, 32, 0.68),
    # correct_streaks: 5 .. 100 in a row
    "ach_011": flame(s=0.85),
    "ach_012": flame(24, 36, 0.7, 0.45, False) + flame(37, 34, 0.85),
    "ach_013": flame(18, 40, 0.55, 0.45, False) + flame(46, 40, 0.55, 0.45, False) + flame(32, 32, 0.85),
    "ach_014": ring(32, 32, 27, 3.5, 0.6) + flame(32, 33, 0.75) + sparkles([(10, 14, 4), (54, 14, 4)]),
    "ach_015": fill("M30 40 C18 40 6 32 2 18 C12 24 20 26 28 26 Z", 0.5)
    + fill("M34 40 C46 40 58 32 62 18 C52 24 44 26 36 26 Z", 0.5) + flame(32, 34, 0.8),
    # classic_mastery: 10 .. 200 classic runs
    "ach_016": diamond(s=0.9).replace(f'fill="{W}" fill-opacity="1.0"', f'fill="{W}" fill-opacity="0.35"')
    + stroke("M14 25 L23 13 H41 L50 25 L32 53 Z", 3.4),
    "ach_017": diamond(facets=True),
    "ach_018": diamond(22, 36, 0.6, 0.45) + diamond(38, 31, 0.8, 1.0, True),
    "ach_019": diamond(32, 35, 0.85, 1.0, True) + sparkles([(52, 12, 7), (12, 18, 4.5), (54, 44, 4)]),
    "ach_020": laurel_pair() + diamond(32, 30, 0.7, 1.0, True) + crown_small().replace("2)", "2)"),
    # mode_exploration: Survival, Marathon, Zen, Extreme, Category Master
    "ach_021": heart(),
    "ach_022": flag(),
    "ach_023": moon(),
    "ach_024": burst(),
    "ach_025": grid_master(),
    # duration_mastery: 10 classic runs at 1 .. 5 seconds
    "ach_026": stopwatch(1),
    "ach_027": stopwatch(2),
    "ach_028": stopwatch(3),
    "ach_029": stopwatch(4),
    "ach_030": stopwatch(5),
    # daily_challenges: 1, 5, 10, 30 dailies, 10 perfect days
    "ach_031": calendar(0, mark="check"),
    "ach_032": calendar(5, 5),
    "ach_033": calendar(10, 10),
    "ach_034": calendar(15, 15),
    "ach_035": calendar(0, mark="star") + sparkles([(56, 8, 5)]),
    # weekly_challenges: 1, 3, 5, 10, 20 weeklies
    "ach_036": weekly(1),
    "ach_037": weekly(3),
    "ach_038": weekly(5),
    "ach_039": weekly(0, crowned=True),
    "ach_040": weekly(0, crowned=True, wings=True),
    # player_progression: level 5 .. 100
    "ach_041": chevrons(1),
    "ach_042": chevrons(2),
    "ach_043": chevrons(3),
    "ach_044": chevrons(3, True),
    "ach_045": level_legend(),
    # playing_consistency: 3 .. 100 day login streak
    "ach_046": chain(3),
    "ach_047": sun(7),
    "ach_048": sun(14),
    "ach_049": sun_moon(),
    "ach_050": infinity(),
}


# Card status marks (tinted at runtime) and the gold summary hexagon (full colour).
EXTRAS = {
    "ach_status_done": ring(32, 32, 26, 4.5) + stroke("M20 33 L28 41 L44 24", 5.5),
    "ach_status_locked": stroke("M21 28 V20 C21 13 26 8 32 8 C38 8 43 13 43 20 V28", 5)
    + f'<rect x="13" y="27" width="38" height="30" rx="7" fill="{W}"/>'
    + '<circle cx="32" cy="40" r="4" fill="#0B1020" fill-opacity="0.7"/>'
    + '<rect x="30" y="41" width="4" height="9" rx="2" fill="#0B1020" fill-opacity="0.7"/>',
}


def summary_hex():
    hexagon = [(32 + 27 * math.cos(math.radians(a)), 32 + 27 * math.sin(math.radians(a))) for a in range(-90, 270, 60)]
    inner = [(32 + 20 * math.cos(math.radians(a)), 32 + 20 * math.sin(math.radians(a))) for a in range(-90, 270, 60)]
    body = ("<defs>" + gm.radial("halo", "#FFD166", 0.55, 0.5)
            + '<linearGradient id="gold" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFE9A8"/>'
            '<stop offset="1" stop-color="#E9A52A"/></linearGradient></defs>')
    body += '<circle cx="32" cy="32" r="32" fill="url(#halo)"/>'
    body += poly(hexagon).replace(f'fill="{W}" fill-opacity="1.0"', 'fill="url(#gold)"')
    body += poly(inner).replace(f'fill="{W}" fill-opacity="1.0"', 'fill="#6B3D0A"')
    body += star(32, 33, 13, 6).replace(f'fill="{W}" fill-opacity="1.0"', 'fill="url(#gold)"')
    body += sparkles([(8, 10, 3), (57, 12, 2.5), (55, 54, 3)]).replace(f'fill="{W}"', 'fill="#FFF2C2"')
    return body


if __name__ == "__main__":
    os.makedirs(gm.OUT, exist_ok=True)
    for name, body in {**BADGES, **EXTRAS}.items():
        gm.write(name, body, (64, 64), 3.0)
    gm.write("ach_summary_hex", summary_hex(), (64, 64), 3.0)
    assert len(BADGES) == 50 and len(set(BADGES.values())) == 50, "every achievement needs its own badge"
    print("wrote", len(BADGES), "badges to", os.path.normpath(gm.OUT))
