#!/usr/bin/env python3
"""Generates the shop artwork for avatars, frames, badges, titles, effects and bundles.

Run from the repository root: python3 tools/generate_cosmetic_art.py
Rarity comes from data/cosmetics/definitions/*.tres so the rim colour always matches the catalog.
Godot rasterises these with ThorVG: gradients only, no filters and no <text>.
"""
import math
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
ICONS = ROOT / "assets/cosmetics/icons"
PRODUCTS = ROOT / "assets/shop/products"
RARITY = ["#AAB4CC", "#22D3EE", "#A879FF", "#FBBF24"]  # common, rare, epic, legendary


def rarity_of(cosmetic_id: str) -> int:
    path = ROOT / f"data/cosmetics/definitions/{cosmetic_id}.tres"
    match = re.search(r"^rarity = (\d)", path.read_text(), re.M) if path.exists() else None
    return int(match.group(1)) if match else 0


def mix(a: str, b: str, t: float) -> str:
    ca = [int(a[i:i + 2], 16) for i in (1, 3, 5)]
    cb = [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#" + "".join(f"{round(x + (y - x) * t):02X}" for x, y in zip(ca, cb))


def light(c: str, t: float = 0.35) -> str:
    return mix(c, "#FFFFFF", t)


def dark(c: str, t: float = 0.35) -> str:
    return mix(c, "#000000", t)


class Svg:
    def __init__(self, asset_id: str, size: int = 96):
        self.id = asset_id
        self.size = size
        self.defs: list[str] = []
        self.body: list[str] = []
        self._n = 0

    def _gid(self) -> str:
        self._n += 1
        return f"{self.id}_g{self._n}"

    def lin(self, top: str, bottom: str, x2: float = 0, y2: float = 1, mid: str | None = None) -> str:
        gid = self._gid()
        stops = f"<stop offset='0' stop-color='{top}'/>"
        if mid:
            stops += f"<stop offset='0.5' stop-color='{mid}'/>"
        stops += f"<stop offset='1' stop-color='{bottom}'/>"
        self.defs.append(f"<linearGradient id='{gid}' x1='0' y1='0' x2='{x2}' y2='{y2}'>{stops}</linearGradient>")
        return f"url(#{gid})"

    def rad(self, inner: str, outer: str, cx: float = 0.5, cy: float = 0.5, r: float = 0.5,
            inner_alpha: float = 1.0, outer_alpha: float = 1.0) -> str:
        gid = self._gid()
        self.defs.append(f"<radialGradient id='{gid}' cx='{cx}' cy='{cy}' r='{r}'>"
                         f"<stop offset='0' stop-color='{inner}' stop-opacity='{inner_alpha}'/>"
                         f"<stop offset='1' stop-color='{outer}' stop-opacity='{outer_alpha}'/></radialGradient>")
        return f"url(#{gid})"

    def add(self, *parts: str) -> None:
        self.body.extend(parts)

    def glow(self, cx: float, cy: float, r: float, color: str, alpha: float = 0.55) -> None:
        self.add(f"<circle cx='{cx}' cy='{cy}' r='{r}' fill='{self.rad(color, color, inner_alpha=alpha, outer_alpha=0)}'/>")

    def sparkle(self, x: float, y: float, s: float, color: str = "#FFFFFF", alpha: float = 0.95) -> None:
        self.add(f"<path d='M{x} {y - s} Q{x + s * .18} {y - s * .18} {x + s} {y} Q{x + s * .18} {y + s * .18} {x} {y + s} "
                 f"Q{x - s * .18} {y + s * .18} {x - s} {y} Q{x - s * .18} {y - s * .18} {x} {y - s}Z' "
                 f"fill='{color}' opacity='{alpha}'/>")

    def write(self, folder: pathlib.Path) -> None:
        s = self.size
        text = (f"<svg xmlns='http://www.w3.org/2000/svg' width='{s}' height='{s}' viewBox='0 0 {s} {s}' "
                f"data-asset-id='{self.id}'>\n<defs>{''.join(self.defs)}</defs>\n" + "\n".join(self.body) + "\n</svg>\n")
        (folder / f"{self.id}.svg").write_text(text)


def star_points(cx: float, cy: float, outer: float, inner: float, n: int = 5, turn: float = -90) -> str:
    pts = []
    for i in range(n * 2):
        r = outer if i % 2 == 0 else inner
        a = math.radians(turn + i * 180 / n)
        pts.append(f"{cx + r * math.cos(a):.1f},{cy + r * math.sin(a):.1f}")
    return " ".join(pts)


# ---------------------------------------------------------------------------------------------------------
# Avatars
# ---------------------------------------------------------------------------------------------------------

def face(svg: Svg, cy: float = 52, gap: float = 9, eye: float = 4.2, smile: bool = True, cheeks: bool = True,
         ink: str = "#141521") -> None:
    for x in (48 - gap, 48 + gap):
        svg.add(f"<ellipse cx='{x}' cy='{cy}' rx='{eye}' ry='{eye * 1.15}' fill='{ink}'/>",
                f"<circle cx='{x + eye * .35}' cy='{cy - eye * .4}' r='{eye * .38}' fill='#FFFFFF'/>")
    if cheeks:
        for x in (48 - gap - 6, 48 + gap + 6):
            svg.add(f"<ellipse cx='{x}' cy='{cy + 7}' rx='4' ry='2.4' fill='#FF6F91' opacity='0.45'/>")
    if smile:
        svg.add(f"<path d='M{48 - 5} {cy + 8} Q48 {cy + 13} {48 + 5} {cy + 8}' fill='none' stroke='{ink}' "
                f"stroke-width='2.6' stroke-linecap='round'/>")


def head(svg: Svg, color: str, cx: float = 48, cy: float = 54, rx: float = 22, ry: float = 21) -> None:
    svg.add(f"<ellipse cx='{cx}' cy='{cy}' rx='{rx}' ry='{ry}' fill='{svg.lin(light(color, .25), dark(color, .2))}'/>",
            f"<ellipse cx='{cx - rx * .35}' cy='{cy - ry * .5}' rx='{rx * .38}' ry='{ry * .22}' fill='#FFFFFF' opacity='0.22'/>")


def avatar_base(svg: Svg, bg: str, rarity: int) -> None:
    svg.add(f"<circle cx='48' cy='48' r='46' fill='{svg.rad(light(bg, .1), dark(bg, .72), .5, .32, .7)}'/>")
    svg.glow(48, 40, 34, light(bg, .2), .5)
    for i, (x, y, s) in enumerate([(20, 24, 2.2), (76, 30, 1.6), (72, 72, 1.8), (22, 66, 1.3)]):
        svg.sparkle(x, y, s, "#FFFFFF", .5 if i % 2 else .7)


def avatar_rim(svg: Svg, rarity: int) -> None:
    rim = RARITY[rarity]
    svg.add(f"<ellipse cx='48' cy='84' rx='22' ry='3.5' fill='#000000' opacity='0.25'/>",
            f"<circle cx='48' cy='48' r='45' fill='none' stroke='{svg.lin(light(rim, .45), dark(rim, .25))}' stroke-width='3'/>",
            "<circle cx='48' cy='48' r='42.6' fill='none' stroke='#FFFFFF' stroke-opacity='0.12' stroke-width='1.2'/>")
    if rarity >= 2:
        svg.sparkle(80, 16, 5 if rarity == 3 else 4, light(rim, .5))
    if rarity == 3:
        svg.sparkle(14, 78, 3.5, light(rim, .5))


def ears(svg: Svg, color: str, inner: str, kind: str) -> None:
    if kind == "round":
        for x in (31, 65):
            svg.add(f"<circle cx='{x}' cy='36' r='9' fill='{dark(color, .1)}'/><circle cx='{x}' cy='36' r='5' fill='{inner}'/>")
    elif kind == "pointy":
        for sign in (-1, 1):
            x = 48 + sign * 14
            svg.add(f"<path d='M{x - 9} 42 L{x + sign * 4} 20 L{x + 9} 42Z' fill='{dark(color, .05)}'/>",
                    f"<path d='M{x - 5} 40 L{x + sign * 3} 26 L{x + 5} 40Z' fill='{inner}'/>")


AVATARS: dict[str, tuple] = {}


def avatar(name: str, bg: str):
    def register(fn):
        AVATARS[name] = (bg, fn)
        return fn
    return register


@avatar("default", "#1BAA8C")
def _default(s: Svg) -> None:
    head(s, "#5EF2C2", cy=52, rx=24, ry=24)
    face(s, cy=50)


@avatar("alien", "#2E7D32")
def _alien(s: Svg) -> None:
    for x, tip in ((38, 26), (58, 70)):
        s.add(f"<path d='M{x} 36 Q{x - 4 if x < 48 else x + 4} 24 {tip} 16' stroke='#7CF29A' stroke-width='3' fill='none' "
              f"stroke-linecap='round'/>")
        s.glow(tip, 16, 8, "#C6FF7A", .8)
        s.add(f"<circle cx='{tip}' cy='16' r='4' fill='#E8FFB0'/>")
    s.add(f"<path d='M48 28 C70 28 74 50 66 64 C60 76 36 76 30 64 C22 50 26 28 48 28Z' "
          f"fill='{s.lin('#B5FF9A', '#3CB55E')}'/>")
    for sign in (-1, 1):
        s.add(f"<ellipse cx='{48 + sign * 10}' cy='50' rx='7' ry='10' transform='rotate({sign * 25} {48 + sign * 10} 50)' "
              f"fill='{s.lin('#2B1D3A', '#0B0612')}'/>",
              f"<ellipse cx='{48 + sign * 10 + 2}' cy='45' rx='2.2' ry='3' fill='#FFFFFF' opacity='0.9'/>")
    s.add("<path d='M44 66 Q48 69 52 66' stroke='#1E5E2E' stroke-width='2.4' fill='none' stroke-linecap='round'/>")


@avatar("astronaut", "#1E3A8A")
def _astronaut(s: Svg) -> None:
    s.add(f"<rect x='28' y='66' width='40' height='18' rx='8' fill='{s.lin('#F1F5FF', '#A9B4CF')}'/>",
          f"<circle cx='48' cy='48' r='27' fill='{s.lin('#FFFFFF', '#AEB8D2')}'/>",
          f"<rect x='29' y='35' width='38' height='28' rx='14' fill='{s.lin('#1B2B6B', '#050A24')}'/>",
          "<path d='M33 44 Q40 37 52 38' stroke='#8FD3FF' stroke-width='3' fill='none' stroke-linecap='round' opacity='0.8'/>",
          "<circle cx='60' cy='55' r='2' fill='#8FD3FF' opacity='0.7'/>",
          f"<circle cx='71' cy='44' r='4' fill='{s.lin('#FF9AA8', '#E0445E')}'/>")
    s.glow(71, 44, 7, "#FF6F91", .5)


@avatar("bear", "#7A4A24")
def _bear(s: Svg) -> None:
    ears(s, "#B97A47", "#E8B98A", "round")
    head(s, "#C68A55", cy=55, rx=23, ry=21)
    s.add("<ellipse cx='48' cy='62' rx='11' ry='8' fill='#F1D1A8'/><ellipse cx='48' cy='58' rx='4' ry='3' fill='#3A2214'/>")
    face(s, cy=50, gap=10, smile=False)
    s.add("<path d='M44 64 Q48 67 52 64' stroke='#3A2214' stroke-width='2.2' fill='none' stroke-linecap='round'/>")


@avatar("cat", "#B45309")
def _cat(s: Svg) -> None:
    ears(s, "#FFB45C", "#FF9CB4", "pointy")
    head(s, "#FFB45C", cy=55, rx=23, ry=20)
    for sign in (-1, 1):
        for dy in (-2, 3):
            s.add(f"<path d='M{48 + sign * 9} {60 + dy} L{48 + sign * 24} {58 + dy * 1.6}' stroke='#7A3E0A' stroke-width='1.3' "
                  f"stroke-linecap='round' opacity='0.7'/>")
    s.add("<path d='M45 57 L51 57 L48 60Z' fill='#E05C7A'/>")
    face(s, cy=51, gap=9, smile=True)


@avatar("crown", "#4C1D95")
def _crown(s: Svg) -> None:
    s.glow(48, 50, 30, "#FFD34D", .45)
    s.add(f"<path d='M22 64 L18 32 L34 46 L48 24 L62 46 L78 32 L74 64Z' fill='{s.lin('#FFF0A0', '#D98B00', mid='#FFC53A')}' "
          f"stroke='#8A5200' stroke-width='1.5' stroke-linejoin='round'/>",
          f"<rect x='21' y='62' width='54' height='12' rx='4' fill='{s.lin('#FFD34D', '#B86E00')}'/>")
    for x, c in ((32, "#FF4D8D"), (48, "#36DDE8"), (64, "#7CF29A")):
        s.add(f"<circle cx='{x}' cy='68' r='3.6' fill='{c}'/><circle cx='{x - 1}' cy='67' r='1.2' fill='#FFFFFF'/>")
    for x, y in ((18, 32), (48, 24), (78, 32)):
        s.add(f"<circle cx='{x}' cy='{y}' r='3.4' fill='#FFF4C2'/>")
    s.sparkle(62, 36, 4)


@avatar("crystal", "#0E4D6E")
def _crystal(s: Svg) -> None:
    s.glow(48, 50, 30, "#5FE6FF", .5)
    s.add("<polygon points='48,18 70,40 48,80 26,40' fill='#7FE9FF'/>",
          "<polygon points='48,18 58,40 48,80' fill='#3BB9E8'/>",
          "<polygon points='48,18 38,40 48,80' fill='#B8F5FF'/>",
          "<polygon points='26,40 70,40 58,40 48,18 38,40' fill='#D8FBFF' opacity='0.85'/>",
          "<polygon points='26,40 38,40 48,80' fill='#5FD3F5'/>",
          "<polygon points='70,40 58,40 48,80' fill='#2196C8'/>")
    s.sparkle(40, 30, 4)
    s.sparkle(64, 62, 3)


@avatar("dog", "#92400E")
def _dog(s: Svg) -> None:
    for sign in (-1, 1):
        s.add(f"<ellipse cx='{48 + sign * 22}' cy='50' rx='8' ry='16' transform='rotate({-sign * 18} {48 + sign * 22} 50)' "
              f"fill='{s.lin('#9A5B2B', '#5E3214')}'/>")
    head(s, "#E2A869", cy=53, rx=21, ry=21)
    s.add("<ellipse cx='48' cy='62' rx='12' ry='8.5' fill='#FBE3C3'/><ellipse cx='48' cy='57.5' rx='4.6' ry='3.4' fill='#2B1A10'/>",
          "<path d='M46 66 Q48 72 50 66Z' fill='#FF6F91'/>")
    face(s, cy=48, gap=9, smile=False)


@avatar("dragon", "#065F46")
def _dragon(s: Svg) -> None:
    for sign in (-1, 1):
        s.add(f"<path d='M{48 + sign * 12} 34 Q{48 + sign * 22} 22 {48 + sign * 26} 14 Q{48 + sign * 18} 28 {48 + sign * 18} 38Z' "
              f"fill='{s.lin('#FFE7A0', '#D9A52E')}'/>")
    s.add(f"<path d='M48 28 C68 28 72 46 70 58 C68 72 58 78 48 78 C38 78 28 72 26 58 C24 46 28 28 48 28Z' "
          f"fill='{s.lin('#6FF0B0', '#13895A')}'/>",
          "<path d='M40 30 L44 22 L48 30 L52 22 L56 30' fill='#FFB547'/>",
          "<ellipse cx='48' cy='66' rx='13' ry='8' fill='#B9FADB'/>",
          "<circle cx='44' cy='64' r='1.6' fill='#0B4D33'/><circle cx='52' cy='64' r='1.6' fill='#0B4D33'/>")
    for sign in (-1, 1):
        x = 48 + sign * 10
        s.add(f"<ellipse cx='{x}' cy='48' rx='5' ry='5.5' fill='#FFE066'/><ellipse cx='{x}' cy='48' rx='1.6' ry='4.4' fill='#1A1A1A'/>")


@avatar("fox", "#9A3412")
def _fox(s: Svg) -> None:
    for sign in (-1, 1):
        x = 48 + sign * 15
        s.add(f"<path d='M{x - 9} 44 L{x + sign * 5} 16 L{x + 9} 44Z' fill='{s.lin('#FF9548', '#D9480F')}'/>",
              f"<path d='M{x + sign * 5 - 3} 22 L{x + sign * 5} 16 L{x + sign * 5 + 3} 22Z' fill='#2B1408'/>")
    s.add(f"<path d='M24 44 Q48 30 72 44 Q70 70 48 80 Q26 70 24 44Z' fill='{s.lin('#FF9C55', '#E2560F')}'/>",
          "<path d='M30 56 Q40 58 48 70 Q56 58 66 56 Q62 74 48 80 Q34 74 30 56Z' fill='#FFF3E6'/>",
          "<ellipse cx='48' cy='70' rx='3.6' ry='2.6' fill='#2B1408'/>")
    face(s, cy=52, gap=10, smile=False, cheeks=False)


@avatar("frog", "#166534")
def _frog(s: Svg) -> None:
    head(s, "#6EE07A", cy=58, rx=27, ry=19)
    for x in (34, 62):
        s.add(f"<circle cx='{x}' cy='40' r='10' fill='{s.lin('#8EF29A', '#3FB04F')}'/>",
              f"<circle cx='{x}' cy='40' r='6.5' fill='#FFFFFF'/><circle cx='{x + 1}' cy='41' r='3.6' fill='#141521'/>",
              f"<circle cx='{x + 2.2}' cy='39' r='1.3' fill='#FFFFFF'/>")
    s.add("<path d='M34 62 Q48 72 62 62' stroke='#1F6B2A' stroke-width='2.8' fill='none' stroke-linecap='round'/>",
          "<ellipse cx='30' cy='62' rx='4.5' ry='2.6' fill='#FF6F91' opacity='0.5'/>",
          "<ellipse cx='66' cy='62' rx='4.5' ry='2.6' fill='#FF6F91' opacity='0.5'/>")


@avatar("ghost", "#3730A3")
def _ghost(s: Svg) -> None:
    s.glow(48, 50, 30, "#C7D2FE", .45)
    s.add(f"<path d='M26 76 L26 46 C26 30 36 22 48 22 C60 22 70 30 70 46 L70 76 Q64 70 59 76 Q53 82 48 76 Q43 70 37 76 "
          f"Q31 82 26 76Z' fill='{s.lin('#FFFFFF', '#B9C3F5')}'/>",
          "<ellipse cx='40' cy='34' rx='7' ry='4' fill='#FFFFFF' opacity='0.6'/>")
    face(s, cy=48, gap=8, eye=4.6, smile=False, ink="#2A2470")
    s.add("<ellipse cx='48' cy='60' rx='4' ry='5' fill='#2A2470'/>")


@avatar("knight", "#374151")
def _knight(s: Svg) -> None:
    s.add(f"<path d='M48 10 Q64 14 60 32 Q56 22 48 24Z' fill='{s.lin('#FF5A6E', '#B5122A')}'/>",
          f"<path d='M26 48 C26 30 36 24 48 24 C60 24 70 30 70 48 L70 70 Q48 80 26 70Z' fill='{s.lin('#F3F6FB', '#7C889E')}'/>",
          "<rect x='30' y='46' width='36' height='7' rx='3' fill='#141A26'/>",
          "<path d='M48 26 L48 72' stroke='#FFFFFF' stroke-opacity='0.35' stroke-width='2'/>",
          "<rect x='34' y='58' width='4' height='10' rx='2' fill='#141A26' opacity='0.6'/>",
          "<rect x='58' y='58' width='4' height='10' rx='2' fill='#141A26' opacity='0.6'/>")
    s.glow(40, 49, 5, "#7FE9FF", .8)
    s.glow(56, 49, 5, "#7FE9FF", .8)


@avatar("lightning", "#1E3A8A")
def _lightning(s: Svg) -> None:
    s.glow(48, 48, 34, "#5FE6FF", .55)
    s.add(f"<path d='M54 14 L30 52 H46 L40 82 L68 40 H52 L60 14Z' fill='{s.lin('#FFFBD1', '#FFB800', mid='#FFE14D')}' "
          f"stroke='#FFFFFF' stroke-opacity='0.7' stroke-width='1.5' stroke-linejoin='round'/>")
    s.sparkle(28, 30, 4, "#BFF6FF")
    s.sparkle(70, 66, 3.5, "#BFF6FF")


@avatar("lion", "#92400E")
def _lion(s: Svg) -> None:
    for i in range(14):
        a = math.radians(i * 360 / 14)
        x, y = 48 + 24 * math.cos(a), 52 + 24 * math.sin(a)
        s.add(f"<circle cx='{x:.1f}' cy='{y:.1f}' r='9' fill='{'#D9631A' if i % 2 else '#B84A0E'}'/>")
    head(s, "#FFC85A", cy=53, rx=19, ry=19)
    s.add("<ellipse cx='48' cy='61' rx='9' ry='6' fill='#FFF0CC'/><path d='M44.5 57 L51.5 57 L48 61Z' fill='#5A2A0A'/>")
    face(s, cy=49, gap=8, eye=3.6, smile=False)
    s.add("<path d='M44 64 Q48 67 52 64' stroke='#5A2A0A' stroke-width='2' fill='none' stroke-linecap='round'/>")


def crescent(cx: float, cy: float, r: float, ix: float, iy: float, ir: float) -> str:
    """Outer disc minus the inner disc, as one path between the two circle intersections."""
    dx, dy = ix - cx, iy - cy
    d = math.hypot(dx, dy)
    a = (r * r - ir * ir + d * d) / (2 * d)
    h = math.sqrt(r * r - a * a)
    mx, my = cx + a * dx / d, cy + a * dy / d
    p1 = (mx + h * dy / d, my - h * dx / d)
    p2 = (mx - h * dy / d, my + h * dx / d)
    return (f"M{p1[0]:.1f} {p1[1]:.1f} A{r} {r} 0 1 0 {p2[0]:.1f} {p2[1]:.1f} "
            f"A{ir} {ir} 0 0 1 {p1[0]:.1f} {p1[1]:.1f}Z")


@avatar("moon", "#1E1B4B")
def _moon(s: Svg) -> None:
    s.glow(46, 48, 32, "#FFE9A8", .45)
    s.add(f"<path d='{crescent(44, 50, 26, 58, 42, 22)}' fill='{s.lin('#FFF6C9', '#F2B53A')}'/>",
          "<circle cx='34' cy='56' r='4' fill='#E0A133' opacity='0.6'/><circle cx='42' cy='70' r='2.6' fill='#E0A133' opacity='0.6'/>",
          "<circle cx='30' cy='40' r='2' fill='#E0A133' opacity='0.5'/>",
          "<path d='M36 50 Q39 53 42 50' stroke='#7A4A0A' stroke-width='2' fill='none' stroke-linecap='round'/>",
          "<path d='M38 61 Q42 64 46 61' stroke='#7A4A0A' stroke-width='2' fill='none' stroke-linecap='round'/>")
    for x, y, r in ((70, 26, 3), (76, 40, 2), (64, 80, 2.4)):
        s.sparkle(x, y, r, "#FFF6C9")


@avatar("neon", "#3B0764")
def _neon(s: Svg) -> None:
    s.add(f"<rect x='24' y='26' width='48' height='48' rx='16' fill='{s.lin('#2A1B4A', '#0D0820')}' stroke='#36DDE8' "
          f"stroke-width='2.5'/>")
    s.glow(48, 46, 22, "#FF4DD8", .5)
    s.add("<rect x='30' y='40' width='36' height='10' rx='5' fill='#FF4DD8'/>",
          "<rect x='32' y='42' width='12' height='3' rx='1.5' fill='#FFFFFF' opacity='0.8'/>",
          "<path d='M38 62 H58' stroke='#36DDE8' stroke-width='3' stroke-linecap='round'/>",
          "<path d='M24 34 H16 M72 58 H80' stroke='#36DDE8' stroke-width='2' stroke-linecap='round' opacity='0.8'/>")


@avatar("ninja", "#111827")
def _ninja(s: Svg) -> None:
    s.add(f"<circle cx='48' cy='50' r='25' fill='{s.lin('#3A4150', '#11141C')}'/>",
          "<path d='M70 40 Q82 36 86 44 Q78 42 72 48Z' fill='#E11D48'/><path d='M70 46 Q80 50 82 58 Q76 52 70 50Z' fill='#BE123C'/>",
          "<rect x='23' y='38' width='50' height='7' rx='3' fill='#E11D48'/>",
          "<rect x='27' y='46' width='42' height='13' rx='6.5' fill='#F6D2B0'/>")
    for x in (40, 56):
        s.add(f"<path d='M{x - 5} 52 Q{x} 48 {x + 5} 52 Q{x} 55 {x - 5} 52Z' fill='#141521'/>",
              f"<circle cx='{x + 1.5}' cy='51' r='1' fill='#FFFFFF'/>")


@avatar("octopus", "#831843")
def _octopus(s: Svg) -> None:
    for i, x in enumerate((28, 38, 48, 58, 68)):
        curl = 1 if i % 2 else -1
        s.add(f"<path d='M{x} 58 Q{x + curl * 2} 74 {x + curl * 8} 78' stroke='#E0569B' stroke-width='7' fill='none' "
              f"stroke-linecap='round'/>")
    s.add(f"<ellipse cx='48' cy='46' rx='24' ry='22' fill='{s.lin('#FF9AD0', '#C73E85')}'/>",
          "<ellipse cx='40' cy='34' rx='8' ry='5' fill='#FFFFFF' opacity='0.3'/>",
          "<circle cx='34' cy='38' r='2.5' fill='#FFD1EA'/><circle cx='62' cy='36' r='3' fill='#FFD1EA'/>")
    face(s, cy=50, gap=9)


@avatar("owl", "#78350F")
def _owl(s: Svg) -> None:
    for sign in (-1, 1):
        s.add(f"<path d='M{48 + sign * 12} 30 L{48 + sign * 22} 18 L{48 + sign * 22} 34Z' fill='#7A4A24'/>")
    s.add(f"<ellipse cx='48' cy='54' rx='25' ry='26' fill='{s.lin('#B98250', '#6B3F1C')}'/>",
          "<ellipse cx='48' cy='66' rx='14' ry='12' fill='#F1D9B5' opacity='0.85'/>")
    for x in (38, 58):
        s.add(f"<circle cx='{x}' cy='46' r='10' fill='#FFF4E0'/><circle cx='{x}' cy='46' r='6.5' fill='#FFB627'/>",
              f"<circle cx='{x}' cy='46' r='3.8' fill='#141521'/><circle cx='{x + 1.6}' cy='44.4' r='1.4' fill='#FFFFFF'/>")
    s.add("<path d='M44 54 L52 54 L48 61Z' fill='#FFB627'/>")


@avatar("panda", "#334155")
def _panda(s: Svg) -> None:
    for x in (29, 67):
        s.add(f"<circle cx='{x}' cy='34' r='9' fill='#1E1E24'/>")
    head(s, "#FFFFFF", cy=54, rx=24, ry=22)
    for sign in (-1, 1):
        x = 48 + sign * 10
        s.add(f"<ellipse cx='{x}' cy='51' rx='7' ry='8.5' transform='rotate({sign * -30} {x} 51)' fill='#1E1E24'/>",
              f"<circle cx='{x}' cy='51' r='3' fill='#FFFFFF'/><circle cx='{x + .8}' cy='51.6' r='1.6' fill='#141521'/>")
    s.add("<ellipse cx='48' cy='61' rx='4' ry='3' fill='#1E1E24'/>",
          "<path d='M44 66 Q48 69 52 66' stroke='#1E1E24' stroke-width='2.2' fill='none' stroke-linecap='round'/>",
          "<ellipse cx='32' cy='64' rx='4' ry='2.4' fill='#FF6F91' opacity='0.5'/><ellipse cx='64' cy='64' rx='4' ry='2.4' fill='#FF6F91' opacity='0.5'/>")


@avatar("penguin", "#0C4A6E")
def _penguin(s: Svg) -> None:
    s.add(f"<ellipse cx='48' cy='52' rx='26' ry='27' fill='{s.lin('#3A4560', '#0E1424')}'/>",
          "<path d='M30 56 C30 40 40 36 48 44 C56 36 66 40 66 56 C66 70 58 78 48 78 C38 78 30 70 30 56Z' fill='#FFFFFF'/>",
          "<path d='M43 58 L53 58 L48 64Z' fill='#FFA62B'/>")
    face(s, cy=52, gap=8, smile=False)


@avatar("phoenix", "#7F1D1D")
def _phoenix(s: Svg) -> None:
    s.glow(48, 48, 34, "#FF8A3D", .6)
    for i, (dx, h) in enumerate(((-16, 26), (-8, 32), (0, 36), (8, 32), (16, 26))):
        s.add(f"<path d='M{48 + dx - 6} 44 Q{48 + dx} {44 - h} {48 + dx + 6} 44Z' "
              f"fill='{s.lin('#FFF3A0', '#FF3D2E', mid='#FF9A1F')}'/>")
    s.add(f"<ellipse cx='48' cy='56' rx='20' ry='20' fill='{s.lin('#FFB13B', '#E2361B')}'/>",
          "<path d='M44 60 L52 60 L48 68Z' fill='#FFE066'/>")
    for x in (41, 55):
        s.add(f"<path d='M{x - 5} 52 Q{x} 47 {x + 5} 52 Q{x} 55 {x - 5} 52Z' fill='#2B0A05'/>",
              f"<circle cx='{x + 1.5}' cy='51' r='1.1' fill='#FFFFFF'/>")


@avatar("pixel", "#4338CA")
def _pixel(s: Svg) -> None:
    rows = ["..####..", ".######.", "##.##.##", "########", "##.##.##", "#..##..#", ".#....#.", "..####.."]
    palette = {0: "#FFB547", 1: "#FF8A3D"}
    for r, row in enumerate(rows):
        for c, cell in enumerate(row):
            if cell == "#":
                s.add(f"<rect x='{20 + c * 7}' y='{20 + r * 7}' width='7' height='7' fill='{palette[(r + c) % 2]}'/>")
    for x in (34, 55):
        s.add(f"<rect x='{x}' y='34' width='7' height='7' fill='#141521'/>")
    s.add("<rect x='20' y='20' width='14' height='4' fill='#FFFFFF' opacity='0.35'/>")


@avatar("rabbit", "#9D174D")
def _rabbit(s: Svg) -> None:
    for x, rot in ((38, -10), (58, 10)):
        s.add(f"<ellipse cx='{x}' cy='26' rx='7' ry='18' transform='rotate({rot} {x} 30)' fill='{s.lin('#FFFFFF', '#E7DDF0')}'/>",
              f"<ellipse cx='{x}' cy='27' rx='3.5' ry='13' transform='rotate({rot} {x} 30)' fill='#FF9CC2'/>")
    head(s, "#FFFFFF", cy=58, rx=21, ry=19)
    s.add("<path d='M45.5 60 L50.5 60 L48 63Z' fill='#FF6F91'/>",
          "<rect x='45' y='65' width='6' height='5' rx='1.5' fill='#FFFFFF' stroke='#D7CDE5'/>")
    face(s, cy=54, gap=8, smile=False)


@avatar("robot", "#1F2937")
def _robot(s: Svg) -> None:
    s.add("<path d='M48 26 V16' stroke='#B8C4DA' stroke-width='3'/>")
    s.glow(48, 14, 7, "#FF4D6D", .8)
    s.add("<circle cx='48' cy='14' r='3.6' fill='#FF8FA3'/>",
          f"<rect x='24' y='26' width='48' height='46' rx='12' fill='{s.lin('#E6ECF7', '#8592AC')}'/>",
          "<rect x='18' y='42' width='6' height='14' rx='3' fill='#8592AC'/><rect x='72' y='42' width='6' height='14' rx='3' fill='#8592AC'/>",
          f"<rect x='30' y='34' width='36' height='20' rx='8' fill='{s.lin('#1B2236', '#070A14')}'/>")
    for x in (40, 56):
        s.glow(x, 44, 7, "#36DDE8", .7)
        s.add(f"<circle cx='{x}' cy='44' r='3.8' fill='#9BF5FF'/>")
    for i in range(5):
        s.add(f"<rect x='{35 + i * 5.5}' y='60' width='3.5' height='6' rx='1' fill='#4A5570'/>")


@avatar("star", "#78350F")
def _star(s: Svg) -> None:
    s.glow(48, 50, 34, "#FFD34D", .55)
    s.add(f"<polygon points='{star_points(48, 52, 32, 14)}' fill='{s.lin('#FFF6B0', '#F59E0B')}' stroke='#FFFFFF' "
          f"stroke-opacity='0.6' stroke-width='1.5' stroke-linejoin='round'/>")
    face(s, cy=52, gap=7, eye=3.4, ink="#6B3A00")


@avatar("sun", "#9A3412")
def _sun(s: Svg) -> None:
    s.glow(48, 48, 36, "#FFB13B", .55)
    for i in range(12):
        a = math.radians(i * 30)
        x1, y1 = 48 + 26 * math.cos(a), 48 + 26 * math.sin(a)
        x2, y2 = 48 + 36 * math.cos(a), 48 + 36 * math.sin(a)
        s.add(f"<path d='M{x1:.1f} {y1:.1f} L{x2:.1f} {y2:.1f}' stroke='#FFC93A' stroke-width='5' stroke-linecap='round'/>")
    s.add(f"<circle cx='48' cy='48' r='22' fill='{s.lin('#FFF3A0', '#FF9A1F')}'/>")
    face(s, cy=47, gap=8, eye=3.6, ink="#7A3A00")


@avatar("tiger", "#9A3412")
def _tiger(s: Svg) -> None:
    ears(s, "#FF9A3D", "#FFE0C2", "round")
    head(s, "#FF9A3D", cy=55, rx=24, ry=21)
    for sign in (-1, 1):
        for dy in (0, 7):
            s.add(f"<path d='M{48 + sign * 24} {46 + dy} L{48 + sign * 15} {49 + dy}' stroke='#2B1408' stroke-width='3' "
                  f"stroke-linecap='round'/>")
    s.add("<path d='M44 36 L48 44 L52 36' stroke='#2B1408' stroke-width='3' fill='none' stroke-linecap='round'/>",
          "<ellipse cx='48' cy='63' rx='11' ry='8' fill='#FFF3E6'/><path d='M45 59 L51 59 L48 62Z' fill='#2B1408'/>")
    face(s, cy=51, gap=9, smile=False, cheeks=False)


@avatar("wizard", "#4C1D95")
def _wizard(s: Svg) -> None:
    s.add(f"<path d='M30 46 L52 10 L66 46Z' fill='{s.lin('#9B6BFF', '#4B1FB8')}'/>",
          f"<ellipse cx='48' cy='46' rx='26' ry='6' fill='{s.lin('#8B5CF6', '#3B1590')}'/>")
    s.sparkle(50, 26, 3.5, "#FFE066")
    s.sparkle(58, 36, 2.4, "#FFE066")
    s.add("<circle cx='48' cy='56' r='13' fill='#F6D2B0'/>",
          f"<path d='M34 60 Q48 92 62 60 Q56 66 48 64 Q40 66 34 60Z' fill='{s.lin('#FFFFFF', '#C9CEDB')}'/>")
    face(s, cy=55, gap=5.5, eye=2.6, smile=False, cheeks=False)


def build_avatars() -> None:
    for name, (bg, draw) in AVATARS.items():
        asset = f"avatar_{name}"
        rarity = rarity_of(asset)
        svg = Svg(asset)
        avatar_base(svg, bg, rarity)
        draw(svg)
        avatar_rim(svg, rarity)
        svg.write(ICONS)


# ---------------------------------------------------------------------------------------------------------
# Frames: transparent centre (r < 37) so the equipped avatar stays visible underneath.
# ---------------------------------------------------------------------------------------------------------

def ring(svg: Svg, a: str, b: str, width: float = 5, r: float = 42, mid: str | None = None) -> None:
    svg.add(f"<circle cx='48' cy='48' r='{r}' fill='none' stroke='{svg.lin(a, b, 1, 1, mid)}' stroke-width='{width}'/>",
            f"<circle cx='48' cy='48' r='{r - width / 2 + .6}' fill='none' stroke='#000000' stroke-opacity='0.35' stroke-width='1.2'/>",
            f"<circle cx='48' cy='48' r='{r + width / 2 - .6}' fill='none' stroke='#FFFFFF' stroke-opacity='0.35' stroke-width='1'/>")


def gems(svg: Svg, color: str, count: int = 4, r: float = 42, size: float = 4, offset: float = -90) -> None:
    for i in range(count):
        a = math.radians(offset + i * 360 / count)
        x, y = 48 + r * math.cos(a), 48 + r * math.sin(a)
        svg.add(f"<polygon points='{x:.1f},{y - size:.1f} {x + size:.1f},{y:.1f} {x:.1f},{y + size:.1f} {x - size:.1f},{y:.1f}' "
                f"fill='{svg.lin(light(color, .5), dark(color, .2))}' stroke='#FFFFFF' stroke-opacity='0.6' stroke-width='0.8'/>")


def metal_frame(svg: Svg, base: str, gem: str | None, ornaments: int) -> None:
    ring(svg, light(base, .55), dark(base, .35), 6.5, mid=base)
    ring(svg, light(base, .3), dark(base, .5), 2, r=36.5)
    if gem:
        gems(svg, gem, ornaments, size=4.4)


def frame_flames(svg: Svg) -> None:
    ring(svg, "#FFD34D", "#E2361B", 4.5, r=38, mid="#FF8A1F")
    for i in range(14):
        a = math.radians(i * 360 / 14 - 90)
        x, y = 48 + 38 * math.cos(a), 48 + 38 * math.sin(a)
        tip_x, tip_y = 48 + 47.5 * math.cos(a - .22), 48 + 47.5 * math.sin(a - .22)
        w = 7 if i % 2 else 5
        svg.add(f"<path d='M{x - w * math.sin(a):.1f} {y + w * math.cos(a):.1f} Q{48 + 44 * math.cos(a + .05):.1f} "
                f"{48 + 44 * math.sin(a + .05):.1f} {tip_x:.1f} {tip_y:.1f} Q{48 + 41 * math.cos(a - .2):.1f} "
                f"{48 + 41 * math.sin(a - .2):.1f} {x + w * math.sin(a):.1f} {y - w * math.cos(a):.1f}Z' "
                f"fill='{svg.lin('#FFE066', '#FF3D1F', 1, 1, '#FF9A1F')}'/>")


def frame_ice(svg: Svg) -> None:
    ring(svg, "#E8FDFF", "#2C9ED8", 5, mid="#8FE5FF")
    for i in range(8):
        a = math.radians(i * 45 - 90)
        x, y = 48 + 44 * math.cos(a), 48 + 44 * math.sin(a)
        ox, oy = 48 + 38 * math.cos(a), 48 + 38 * math.sin(a)
        px, py = 4 * -math.sin(a), 4 * math.cos(a)
        svg.add(f"<polygon points='{x + (x - ox) * .6:.1f},{y + (y - oy) * .6:.1f} {ox + px:.1f},{oy + py:.1f} "
                f"{ox - px:.1f},{oy - py:.1f}' fill='{svg.lin('#FFFFFF', '#5FD3F5')}' opacity='0.95'/>")
    svg.sparkle(20, 22, 3.5)
    svg.sparkle(76, 74, 3)


def frame_forest(svg: Svg) -> None:
    ring(svg, "#9AE07A", "#2E7D32", 5, mid="#5FBF4A")
    for i in range(10):
        a = math.radians(i * 36 - 90)
        x, y = 48 + 42 * math.cos(a), 48 + 42 * math.sin(a)
        rot = i * 36
        svg.add(f"<ellipse cx='{x:.1f}' cy='{y:.1f}' rx='7' ry='3.4' transform='rotate({rot + 45} {x:.1f} {y:.1f})' "
                f"fill='{svg.lin('#B9F58F', '#2F8F3A')}'/>")
    for x, y, c in ((48, 6, "#FF6F91"), (8, 48, "#FFE066"), (88, 48, "#FF6F91")):
        svg.add(f"<circle cx='{x}' cy='{y}' r='3.6' fill='{c}'/><circle cx='{x}' cy='{y}' r='1.4' fill='#FFF6C9'/>")


def frame_galaxy(svg: Svg) -> None:
    ring(svg, "#E3C6FF", "#3B1590", 6, mid="#8B5CF6")
    for i in range(9):
        a = math.radians(i * 40 - 70)
        r = 42 + (3 if i % 2 else -2)
        svg.sparkle(48 + r * math.cos(a), 48 + r * math.sin(a), 2.4 if i % 3 else 3.6, "#FFFFFF")
    svg.add("<circle cx='84' cy='22' r='5' fill='#FF9AD0'/><ellipse cx='84' cy='22' rx='9' ry='2.2' fill='none' "
            "stroke='#FFD1EA' stroke-width='1.2' transform='rotate(-20 84 22)'/>")


def frame_neon(svg: Svg) -> None:
    for r, c, w in ((44, "#FF4DD8", 3), (39.5, "#36DDE8", 2.5)):
        svg.add(f"<circle cx='48' cy='48' r='{r}' fill='none' stroke='{c}' stroke-width='{w + 3}' stroke-opacity='0.25'/>",
                f"<circle cx='48' cy='48' r='{r}' fill='none' stroke='{c}' stroke-width='{w}'/>")
    for a in (-90, 30, 150):
        x, y = 48 + 44 * math.cos(math.radians(a)), 48 + 44 * math.sin(math.radians(a))
        svg.add(f"<circle cx='{x:.1f}' cy='{y:.1f}' r='3' fill='#FFFFFF'/>")


def frame_pixel(svg: Svg) -> None:
    steps = [(14, 6), (6, 14), (6, 82), (14, 90), (82, 90), (90, 82), (90, 14), (82, 6)]
    for i, (x, y) in enumerate(steps):
        svg.add(f"<rect x='{x - 3}' y='{y - 3}' width='6' height='6' fill='#FFE066'/>")
    for x in range(14, 84, 6):
        for y in (4, 86):
            svg.add(f"<rect x='{x}' y='{y}' width='6' height='6' fill='{'#5B8CFF' if (x // 6) % 2 else '#36DDE8'}'/>")
    for y in range(14, 84, 6):
        for x in (4, 86):
            svg.add(f"<rect x='{x}' y='{y}' width='6' height='6' fill='{'#5B8CFF' if (y // 6) % 2 else '#36DDE8'}'/>")


def frame_royal(svg: Svg) -> None:
    metal_frame(svg, "#E0A526", "#E11D48", 6)
    svg.add(f"<path d='M34 12 L36 0 L42 7 L48 -2 L54 7 L60 0 L62 12Z' fill='{svg.lin('#FFF0A0', '#D98B00')}' "
            f"stroke='#8A5200' stroke-width='1' transform='translate(0 2)'/>")
    svg.add("<circle cx='48' cy='6' r='2' fill='#36DDE8'/>")


def frame_crystal(svg: Svg) -> None:
    pts = []
    for i in range(12):
        a = math.radians(i * 30 - 90)
        r = 46 if i % 2 == 0 else 41
        pts.append(f"{48 + r * math.cos(a):.1f},{48 + r * math.sin(a):.1f}")
    inner = [f"{48 + 36 * math.cos(math.radians(i * 30 - 90)):.1f},{48 + 36 * math.sin(math.radians(i * 30 - 90)):.1f}"
             for i in range(12)]
    svg.add(f"<path d='M{' L'.join(pts)}Z M{' L'.join(reversed(inner))}Z' fill='{svg.lin('#F2FDFF', '#3BB9E8', 1, 1, '#9AE5FF')}' "
            f"fill-rule='evenodd' stroke='#FFFFFF' stroke-opacity='0.6' stroke-width='1'/>")
    gems(svg, "#C084FC", 4, r=41, size=3.6, offset=-45)


def frame_legendary(svg: Svg) -> None:
    for sign in (-1, 1):
        for i in range(4):
            y = 40 + i * 9
            svg.add(f"<path d='M{48 + sign * 40} {y} Q{48 + sign * (50 + i * 1.5)} {y - 8} {48 + sign * (46 - i * 2)} {y - 14}' "
                    f"stroke='#FFE9A0' stroke-width='3.6' fill='none' stroke-linecap='round'/>")
    metal_frame(svg, "#F5B70A", "#36DDE8", 8)
    svg.sparkle(48, 4, 5, "#FFF6C9")


def frame_simple(svg: Svg) -> None:
    ring(svg, "#9BA6C4", "#4A5570", 4, mid="#7380A0")


FRAMES = {
    "default": frame_simple,
    "bronze": lambda s: metal_frame(s, "#C9783A", None, 0),
    "silver": lambda s: metal_frame(s, "#C9D1E0", "#5FA8FF", 4),
    "gold": lambda s: metal_frame(s, "#F5B70A", "#E11D48", 4),
    "platinum": lambda s: metal_frame(s, "#E6ECF7", "#36DDE8", 6),
    "diamond": lambda s: (metal_frame(s, "#9AE5FF", "#FFFFFF", 8), s.sparkle(80, 14, 4.5)),
    "fire": frame_flames,
    "ice": frame_ice,
    "forest": frame_forest,
    "galaxy": frame_galaxy,
    "neon": frame_neon,
    "pixel": frame_pixel,
    "royal": frame_royal,
    "crystal": frame_crystal,
    "legendary": frame_legendary,
}


def build_frames() -> None:
    for name, draw in FRAMES.items():
        svg = Svg(f"frame_{name}")
        draw(svg)
        svg.write(ICONS)


# ---------------------------------------------------------------------------------------------------------
# Badges: tiered medal + emblem + ribbon. Titles: winged nameplate with emblem.
# ---------------------------------------------------------------------------------------------------------

def emblem(svg: Svg, kind: str, cx: float, cy: float, r: float, ink: str = "#FFFFFF") -> None:
    if kind == "star":
        svg.add(f"<polygon points='{star_points(cx, cy, r, r * .45)}' fill='{ink}'/>")
    elif kind == "bolt":
        svg.add(f"<path d='M{cx + r * .2} {cy - r} L{cx - r * .55} {cy + r * .15} H{cx} L{cx - r * .2} {cy + r} "
                f"L{cx + r * .6} {cy - r * .2} H{cx + r * .05}Z' fill='{ink}'/>")
    elif kind == "flame":
        svg.add(f"<path d='M{cx} {cy - r} C{cx + r * .9} {cy - r * .2} {cx + r * .8} {cy + r} {cx} {cy + r} "
                f"C{cx - r * .8} {cy + r} {cx - r * .9} {cy} {cx - r * .3} {cy - r * .3} C{cx - r * .2} {cy} {cx} {cy} "
                f"{cx} {cy - r}Z' fill='{ink}'/>")
    elif kind == "target":
        for k, rr in enumerate((r, r * .64, r * .28)):
            svg.add(f"<circle cx='{cx}' cy='{cy}' r='{rr}' fill='none' stroke='{ink}' stroke-width='{r * .17:.1f}'/>"
                    if k < 2 else f"<circle cx='{cx}' cy='{cy}' r='{rr}' fill='{ink}'/>")
    elif kind == "calendar":
        svg.add(f"<rect x='{cx - r}' y='{cy - r * .75}' width='{2 * r}' height='{1.75 * r}' rx='{r * .25}' fill='{ink}'/>",
                f"<rect x='{cx - r}' y='{cy - r * .75}' width='{2 * r}' height='{r * .5}' rx='{r * .2}' fill='#000000' opacity='0.25'/>",
                f"<path d='M{cx - r * .45} {cy + r * .3} L{cx - r * .05} {cy + r * .65} L{cx + r * .55} {cy - r * .05}' "
                f"stroke='#000000' stroke-opacity='0.45' stroke-width='{r * .2:.1f}' fill='none' stroke-linecap='round'/>")
    elif kind == "heart":
        svg.add(f"<path d='M{cx} {cy + r * .9} C{cx - r * 1.3} {cy} {cx - r * .8} {cy - r * 1.1} {cx} {cy - r * .35} "
                f"C{cx + r * .8} {cy - r * 1.1} {cx + r * 1.3} {cy} {cx} {cy + r * .9}Z' fill='{ink}'/>")
    elif kind == "crown":
        svg.add(f"<path d='M{cx - r} {cy + r * .6} L{cx - r} {cy - r * .5} L{cx - r * .45} {cy} L{cx} {cy - r * .8} "
                f"L{cx + r * .45} {cy} L{cx + r} {cy - r * .5} L{cx + r} {cy + r * .6}Z' fill='{ink}'/>")
    elif kind == "gem":
        svg.add(f"<polygon points='{cx},{cy + r} {cx - r},{cy - r * .25} {cx - r * .5},{cy - r * .8} {cx + r * .5},{cy - r * .8} "
                f"{cx + r},{cy - r * .25}' fill='{ink}'/>",
                f"<path d='M{cx - r} {cy - r * .25} H{cx + r} M{cx} {cy + r} L{cx - r * .3} {cy - r * .25} L{cx} {cy - r * .8} "
                f"L{cx + r * .3} {cy - r * .25}Z' stroke='#000000' stroke-opacity='0.25' stroke-width='1.2' fill='none'/>")
    elif kind == "stopwatch":
        svg.add(f"<circle cx='{cx}' cy='{cy + r * .1}' r='{r * .85}' fill='none' stroke='{ink}' stroke-width='{r * .2:.1f}'/>",
                f"<rect x='{cx - r * .2}' y='{cy - r}' width='{r * .4}' height='{r * .25}' fill='{ink}'/>",
                f"<path d='M{cx} {cy + r * .1} L{cx + r * .35} {cy - r * .35}' stroke='{ink}' stroke-width='{r * .18:.1f}' "
                f"stroke-linecap='round'/>")
    elif kind == "arrows":
        for dy in (-r * .45, r * .45):
            svg.add(f"<path d='M{cx - r} {cy + dy} H{cx + r * .3} M{cx + r * .05} {cy + dy - r * .35} L{cx + r * .5} {cy + dy} "
                    f"L{cx + r * .05} {cy + dy + r * .35}' stroke='{ink}' stroke-width='{r * .2:.1f}' fill='none' "
                    f"stroke-linecap='round' stroke-linejoin='round'/>")
    elif kind == "leaf":
        svg.add(f"<path d='M{cx - r * .8} {cy + r * .8} C{cx - r} {cy - r * .6} {cx} {cy - r} {cx + r * .9} {cy - r * .9} "
                f"C{cx + r * .9} {cy} {cx + r * .2} {cy + r} {cx - r * .8} {cy + r * .8}Z' fill='{ink}'/>",
                f"<path d='M{cx - r * .8} {cy + r * .8} L{cx + r * .4} {cy - r * .4}' stroke='#000000' stroke-opacity='0.3' "
                f"stroke-width='1.4'/>")
    elif kind == "lotus":
        for dx, h in ((-r * .6, .7), (r * .6, .7), (0, 1.0)):
            svg.add(f"<path d='M{cx + dx} {cy + r * .6} Q{cx + dx - r * .45} {cy - r * h * .2} {cx + dx} {cy - r * h} "
                    f"Q{cx + dx + r * .45} {cy - r * h * .2} {cx + dx} {cy + r * .6}Z' fill='{ink}'/>")
    elif kind == "infinity":
        svg.add(f"<path d='M{cx} {cy} C{cx - r * .4} {cy - r * .6} {cx - r} {cy - r * .6} {cx - r} {cy} "
                f"C{cx - r} {cy + r * .6} {cx - r * .4} {cy + r * .6} {cx} {cy} C{cx + r * .4} {cy - r * .6} {cx + r} {cy - r * .6} "
                f"{cx + r} {cy} C{cx + r} {cy + r * .6} {cx + r * .4} {cy + r * .6} {cx} {cy}Z' fill='none' stroke='{ink}' "
                f"stroke-width='{r * .22:.1f}'/>")
    elif kind == "chevron":
        for dy in (-r * .35, r * .35):
            svg.add(f"<path d='M{cx - r * .7} {cy + dy + r * .3} L{cx} {cy + dy - r * .3} L{cx + r * .7} {cy + dy + r * .3}' "
                    f"stroke='{ink}' stroke-width='{r * .26:.1f}' fill='none' stroke-linecap='round' stroke-linejoin='round'/>")
    elif kind == "shapes":
        svg.add(f"<circle cx='{cx - r * .45}' cy='{cy - r * .35}' r='{r * .4}' fill='{ink}'/>",
                f"<rect x='{cx + r * .05}' y='{cy - r * .75}' width='{r * .75}' height='{r * .75}' rx='2' fill='{ink}' opacity='0.85'/>",
                f"<polygon points='{cx},{cy + r * .05} {cx + r * .6},{cy + r * .9} {cx - r * .6},{cy + r * .9}' fill='{ink}' opacity='0.9'/>")
    elif kind == "palette":
        for i, c in enumerate(("#FF4D6D", "#FFD34D", "#36DDE8", "#7CF29A")):
            a = math.radians(-90 + i * 90)
            svg.add(f"<circle cx='{cx + r * .5 * math.cos(a):.1f}' cy='{cy + r * .5 * math.sin(a):.1f}' r='{r * .38:.1f}' "
                    f"fill='{c}' stroke='#FFFFFF' stroke-width='1.2'/>")
    elif kind == "one":
        svg.add(f"<path d='M{cx - r * .45} {cy - r * .4} L{cx + r * .1} {cy - r} V{cx * 0 + cy + r * .75} "
                f"M{cx - r * .45} {cy + r * .8} H{cx + r * .6}' stroke='{ink}' stroke-width='{r * .3:.1f}' fill='none' "
                f"stroke-linecap='round' stroke-linejoin='round'/>")
    elif kind == "finger":
        svg.add(f"<rect x='{cx - r * .3}' y='{cy - r}' width='{r * .6}' height='{r * 1.4}' rx='{r * .3}' fill='{ink}'/>",
                f"<rect x='{cx - r * .75}' y='{cy - r * .1}' width='{r * 1.5}' height='{r * 1.05}' rx='{r * .4}' fill='{ink}'/>")
        for k in (1, 2):
            svg.add(f"<circle cx='{cx}' cy='{cy - r}' r='{r * .35 * k + r * .25}' fill='none' stroke='{ink}' stroke-opacity='{.6 / k}' "
                    f"stroke-width='1.6'/>")
    elif kind == "shield":
        svg.add(f"<path d='M{cx} {cy - r} L{cx + r * .85} {cy - r * .6} V{cy} Q{cx + r * .85} {cy + r * .7} {cx} {cy + r} "
                f"Q{cx - r * .85} {cy + r * .7} {cx - r * .85} {cy} V{cy - r * .6}Z' fill='{ink}'/>")


TIERS = {  # medal metal per badge
    "rookie": "#C9783A", "silver": "#C9D1E0", "gold": "#F5B70A", "diamond": "#9AE5FF", "legendary": "#FF9A1F",
}
BADGES = {
    "daily": ("#5B8CFF", "calendar"), "diamond": ("#9AE5FF", "gem"), "extreme": ("#FF4D6D", "flame"),
    "gold": ("#F5B70A", "star"), "legendary": ("#FF9A1F", "crown"), "marathon": ("#FFAA70", "infinity"),
    "precision": ("#B879FF", "target"), "reflex": ("#36DDE8", "bolt"), "rookie": ("#7CF29A", "chevron"),
    "silver": ("#C9D1E0", "star"), "speed": ("#FFD34D", "arrows"), "streak": ("#FF8A3D", "flame"),
    "survival": ("#FF6F91", "heart"), "weekly": ("#A879FF", "calendar"), "zen": ("#5EF2C2", "lotus"),
}


def build_badges() -> None:
    for name, (color, kind) in BADGES.items():
        asset = f"badge_{name}"
        rim = RARITY[rarity_of(asset)]
        s = Svg(asset)
        s.glow(48, 44, 46, color, .35)
        for sign in (-1, 1):  # ribbon tails
            s.add(f"<path d='M{48 + sign * 6} 62 L{48 + sign * 18} 92 L{48 + sign * 11} 86 L{48 + sign * 6} 93 L{48 - sign * 4} 64Z' "
                  f"fill='{s.lin(light(color, .1), dark(color, .45))}'/>")
        hexagon = " ".join(f"{48 + 34 * math.cos(math.radians(a)):.1f},{44 + 34 * math.sin(math.radians(a)):.1f}"
                           for a in range(-90, 270, 60))
        inner = " ".join(f"{48 + 27 * math.cos(math.radians(a)):.1f},{44 + 27 * math.sin(math.radians(a)):.1f}"
                         for a in range(-90, 270, 60))
        s.add(f"<polygon points='{hexagon}' fill='{s.lin(light(rim, .5), dark(rim, .35), 1, 1, rim)}' stroke-linejoin='round'/>",
              f"<polygon points='{inner}' fill='{s.lin(light(color, .15), dark(color, .55))}'/>",
              f"<polygon points='{inner}' fill='none' stroke='#000000' stroke-opacity='0.3' stroke-width='1.5'/>")
        s.glow(48, 44, 20, light(color, .5), .5)
        emblem(s, kind, 48, 44, 13, "#FFFFFF")
        s.add("<path d='M30 26 Q48 14 66 26' stroke='#FFFFFF' stroke-opacity='0.35' stroke-width='2.5' fill='none' "
              "stroke-linecap='round'/>")
        s.sparkle(74, 18, 4)
        s.write(ICONS)


TITLES = {
    "color_master": ("#FF4D8D", "palette"), "daily_champion": ("#5B8CFF", "calendar"), "elite": ("#FFAA70", "shield"),
    "extreme_player": ("#FF4D6D", "flame"), "grandmaster": ("#F5B70A", "crown"), "legend": ("#FF9A1F", "star"),
    "marathon_runner": ("#FFAA70", "infinity"), "neon_runner": ("#FF4DD8", "bolt"), "one_second": ("#36DDE8", "one"),
    "precision_master": ("#B879FF", "target"), "quick_finger": ("#FFD34D", "finger"), "reflex_master": ("#36DDE8", "bolt"),
    "rookie": ("#7CF29A", "chevron"), "shape_master": ("#5EF2C2", "shapes"), "speedster": ("#FFD34D", "arrows"),
    "streak_master": ("#FF8A3D", "flame"), "survivor": ("#FF6F91", "heart"), "unstoppable": ("#A879FF", "chevron"),
    "weekly_champion": ("#A879FF", "calendar"), "zen_master": ("#5EF2C2", "lotus"),
}


def build_titles() -> None:
    for name, (color, kind) in TITLES.items():
        asset = f"title_{name}"
        rarity = rarity_of(asset)
        rim = RARITY[rarity]
        s = Svg(asset)
        s.glow(48, 50, 46, color, .3)
        # Laurel wings grow with rarity.
        for sign in (-1, 1):
            for i in range(2 + rarity):
                y = 60 - i * 9
                x = 48 + sign * (30 + i * 2)
                s.add(f"<ellipse cx='{x}' cy='{y}' rx='7' ry='3' transform='rotate({sign * (40 + i * 12)} {x} {y})' "
                      f"fill='{s.lin(light(rim, .4), dark(rim, .2))}'/>")
        # Nameplate ribbon with folded ends.
        for sign in (-1, 1):
            s.add(f"<path d='M{48 + sign * 30} 58 L{48 + sign * 44} 58 L{48 + sign * 38} 66 L{48 + sign * 44} 74 L{48 + sign * 30} 74Z' "
                  f"fill='{dark(color, .45)}'/>")
        s.add(f"<rect x='16' y='54' width='64' height='22' rx='6' fill='{s.lin(light(color, .2), dark(color, .35))}' "
              f"stroke='{rim}' stroke-width='2'/>",
              "<rect x='20' y='57' width='56' height='5' rx='2.5' fill='#FFFFFF' opacity='0.25'/>",
              "<path d='M30 68 H66' stroke='#FFFFFF' stroke-opacity='0.55' stroke-width='3' stroke-linecap='round'/>")
        s.add(f"<circle cx='48' cy='32' r='20' fill='{s.lin(light(rim, .45), dark(rim, .3), 1, 1, rim)}'/>",
              f"<circle cx='48' cy='32' r='16' fill='{s.lin(light(color, .1), dark(color, .55))}'/>")
        s.glow(48, 32, 14, light(color, .5), .45)
        emblem(s, kind, 48, 32, 9.5, "#FFFFFF")
        if rarity >= 2:
            s.sparkle(72, 18, 4.2, light(rim, .5))
        s.write(ICONS)


# ---------------------------------------------------------------------------------------------------------
# Effects: same silhouettes FeedbackPlayer draws in-game for each renderer_style.
# ---------------------------------------------------------------------------------------------------------

EFFECTS = {
    "default": ("#48E8B2", "dot"), "star_burst": ("#FFD34D", "star"), "electric": ("#36DDE8", "bolt"),
    "confetti": ("#FF8BA0", "confetti"), "galaxy_dust": ("#A879FF", "dust"), "pixel_burst": ("#48E8B2", "pixel"),
    "fireworks": ("#FFAA70", "streak"), "ice_shards": ("#9AE5FF", "shard"), "gold_spark": ("#FBBF24", "glint"),
    "soft_ripple": ("#A3E6C7", "bubble"),
}
CONFETTI = ["#FF8BA0", "#FFD34D", "#36DDE8", "#B879FF", "#36F59B"]


def build_effects() -> None:
    for name, (color, kind) in EFFECTS.items():
        asset = f"effect_{name}"
        rim = RARITY[rarity_of(asset)]
        s = Svg(asset)
        s.add(f"<rect x='3' y='3' width='90' height='90' rx='20' fill='{s.rad('#20244A', '#0A0C1E', .5, .45, .7)}' "
              f"stroke='{rim}' stroke-opacity='0.8' stroke-width='2'/>")
        s.glow(48, 48, 40, color, .45)
        if kind == "bubble":
            for r, a in ((14, 1), (24, .7), (34, .4)):
                s.add(f"<circle cx='48' cy='48' r='{r}' fill='none' stroke='{color}' stroke-opacity='{a}' stroke-width='3'/>")
        else:
            s.add(f"<circle cx='48' cy='48' r='16' fill='none' stroke='{color}' stroke-width='{3 if kind == 'bolt' else 4}'/>",
                  "<path d='M41 48 L46 53 L56 42' stroke='#FFFFFF' stroke-width='4' fill='none' stroke-linecap='round' "
                  "stroke-linejoin='round'/>")
        for i in range(10):
            a = math.radians(i * 36 + 12)
            r = 30 + (i % 3) * 4
            x, y = 48 + r * math.cos(a), 48 + r * math.sin(a)
            hx, hy = math.cos(a), math.sin(a)
            if kind == "star":
                s.add(f"<polygon points='{star_points(x, y, 6 - i % 2 * 2, 2.6 - i % 2, turn=i * 20)}' fill='{color}'/>")
            elif kind == "bolt":
                ox, oy = -hy * 4, hx * 4
                tx, ty = x - hx * 16, y - hy * 16
                s.add(f"<polyline points='{tx:.1f},{ty:.1f} {tx + (x - tx) * .4 + ox:.1f},{ty + (y - ty) * .4 + oy:.1f} "
                      f"{tx + (x - tx) * .6 - ox:.1f},{ty + (y - ty) * .6 - oy:.1f} {x:.1f},{y:.1f}' fill='none' "
                      f"stroke='{color}' stroke-width='2.6' stroke-linejoin='round' stroke-linecap='round'/>")
            elif kind == "confetti":
                s.add(f"<rect x='{x - 5:.1f}' y='{y - 2.5:.1f}' width='10' height='5' rx='1' fill='{CONFETTI[i % 5]}' "
                      f"transform='rotate({i * 47} {x:.1f} {y:.1f})'/>")
            elif kind == "dust":
                s.add(f"<circle cx='{x:.1f}' cy='{y:.1f}' r='5' fill='{color}' opacity='0.25'/>",
                      f"<circle cx='{x:.1f}' cy='{y:.1f}' r='{1.6 + i % 3}' fill='{light(color, .4)}'/>")
            elif kind == "pixel":
                px, py = round(x / 4) * 4, round(y / 4) * 4
                size = 4 + (i % 2) * 4
                s.add(f"<rect x='{px}' y='{py}' width='{size}' height='{size}' fill='{color}'/>")
            elif kind == "streak":
                s.add(f"<path d='M{x - hx * 16:.1f} {y - hy * 16:.1f} L{x:.1f} {y:.1f}' stroke='{color}' stroke-width='3' "
                      f"stroke-linecap='round'/>", f"<circle cx='{x:.1f}' cy='{y:.1f}' r='2.4' fill='#FFFFFF'/>")
            elif kind == "shard":
                ox, oy = -hy * 3.5, hx * 3.5
                s.add(f"<polygon points='{x + hx * 9:.1f},{y + hy * 9:.1f} {x + ox:.1f},{y + oy:.1f} {x - hx * 7:.1f},{y - hy * 7:.1f} "
                      f"{x - ox:.1f},{y - oy:.1f}' fill='{s.lin('#FFFFFF', color)}'/>")
            elif kind == "glint":
                arm = 5 + i % 3 * 2
                s.add(f"<path d='M{x - arm:.1f} {y:.1f} H{x + arm:.1f} M{x:.1f} {y - arm:.1f} V{y + arm:.1f}' stroke='{light(color, .3)}' "
                      f"stroke-width='2' stroke-linecap='round'/>")
            elif kind == "bubble":
                s.add(f"<circle cx='{x:.1f}' cy='{y:.1f}' r='{4 + i % 3}' fill='none' stroke='{color}' stroke-opacity='0.7' "
                      f"stroke-width='1.5'/>")
            else:
                s.add(f"<circle cx='{x:.1f}' cy='{y:.1f}' r='{3 + i % 4}' fill='{color}'/>")
        s.write(ICONS)


# ---------------------------------------------------------------------------------------------------------
# Bundles: glowing showcase box with the four real item artworks.
# ---------------------------------------------------------------------------------------------------------

BUNDLES = {
    "CYBER_COLLECTION": ("#FF4DD8", "#36DDE8", ["theme_cyberpunk", "shape_neon", "effect_electric", "avatar_neon"]),
    "GALAXY_COLLECTION": ("#8B5CF6", "#5FE6FF", ["theme_galaxy", "shape_space", "effect_galaxy_dust", "avatar_astronaut"]),
    "RETRO_COLLECTION": ("#FF8A3D", "#5B8CFF", ["theme_retro", "shape_pixel", "sound_retro", "frame_pixel"]),
    "ROYAL_COLLECTION": ("#F5B70A", "#E11D48", ["theme_gold", "effect_gold_spark", "avatar_crown", "frame_royal"]),
}


def inner_svg(path: pathlib.Path) -> str:
    text = path.read_text()
    text = re.sub(r"<svg[^>]*>", "<svg width='96' height='96' viewBox='0 0 96 96'>", text, count=1)
    return text


def build_bundles() -> None:
    for bundle, (a, b, items) in BUNDLES.items():
        s = Svg(f"bundle_{bundle}")
        s.add(f"<rect x='2' y='2' width='92' height='92' rx='18' fill='{s.rad(dark(a, .55), '#07081A', .5, .3, .8)}' "
              f"stroke='{s.lin(light(a, .3), b, 1, 1)}' stroke-width='3'/>")
        s.glow(48, 48, 44, a, .4)
        for i, item in enumerate(items):
            x, y = (8 if i % 2 == 0 else 50), (8 if i < 2 else 50)
            s.add(f"<rect x='{x}' y='{y}' width='38' height='38' rx='9' fill='#0B0D22' stroke='{light(a, .2)}' "
                  f"stroke-opacity='0.6' stroke-width='1.2'/>",
                  f"<g transform='translate({x + 2} {y + 2}) scale(0.354)'>{inner_svg(ICONS / f'{item}.svg')}</g>")
        s.sparkle(14, 14, 5)
        s.write(PRODUCTS)


if __name__ == "__main__":
    build_avatars()
    build_frames()
    build_badges()
    build_titles()
    build_effects()
    build_bundles()
