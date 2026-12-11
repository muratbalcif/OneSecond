"""Build the REFLEX RUSH vector branding. Run with Python 3; then run tools/rasterize_brand.gd for the PNGs.

Letters are original geometric polygons on an 80x100 grid (ThorVG does not render SVG <text>).
"""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BRANDING = ROOT / "assets" / "branding"
HOME = ROOT / "assets" / "home"

CYAN = "#3CF2FF"
MINT = "#5BEBB0"
MAGENTA = "#FF3DCB"
VIOLET = "#8B5CFF"
NIGHT = "#0B0D1C"
NAVY = "#141633"

GLYPHS = {
    "R": "M0 0H64L80 16V46L69 56L80 100H59L49 60H20V100H0ZM20 20V40H56L60 36V24L56 20Z",
    "E": "M0 0H76L80 5V21H20V40H68V60H20V79H80V95L75 100H0Z",
    "F": "M0 0H76L80 5V21H20V41H66V61H20V100H0Z",
    "L": "M0 0H20V79H80V100H0Z",
    "X": "M0 0H23L40 32L57 0H80L52 50L80 100H57L40 68L23 100H0L28 50Z",
    "U": "M0 0H20V75L24 79H56L60 75V0H80V84L64 100H16L0 84Z",
    "S": "M16 0H76L80 5V21H24L20 25V36L24 40H64L80 56V84L64 100H4L0 95V79H56L60 75V64L56 60H16L0 44V16Z",
    "H": "M0 0H20V40H60V0H80V100H60V60H20V100H0Z",
}
ADVANCE = 93
SKEW = -12  # forward lean for speed


def word(text: str, x: float, y: float) -> str:
    parts = []
    for index, letter in enumerate(text):
        parts.append(f'<path transform="translate({x + index * ADVANCE} {y})" d="{GLYPHS[letter]}"/>')
    return "".join(parts)


def width(text: str) -> int:
    return len(text) * ADVANCE - 13


def gradient(identifier: str, start: str, end: str, x2: str = "1", y2: str = "0") -> str:
    return (f'<linearGradient id="{identifier}" x1="0" y1="0" x2="{x2}" y2="{y2}">'
            f'<stop offset="0" stop-color="{start}"/><stop offset="1" stop-color="{end}"/></linearGradient>')


def neon(letters: str, fill: str, glow: str) -> str:
    """Layered strokes fake a neon bloom without filters, which ThorVG renders inconsistently."""
    return (f'<g fill="none" stroke="{glow}" stroke-linejoin="round" opacity=".18" stroke-width="22">{letters}</g>'
            f'<g fill="none" stroke="{glow}" stroke-linejoin="round" opacity=".35" stroke-width="10">{letters}</g>'
            f'<g fill="{fill}" fill-rule="evenodd" stroke="#FFFFFF" stroke-opacity=".55" stroke-width="2">{letters}</g>')


def bolt(x: float, y: float, scale: float, fill: str) -> str:
    return (f'<path transform="translate({x} {y}) scale({scale})" fill="{fill}" '
            f'd="M38 0H74L52 40H80L22 110L36 58H8Z"/>')


def stacked(fill: str, glow: str, defs: str = "") -> tuple[int, int, str]:
    top, bottom = "REFLEX", "RUSH"
    w = width(top)
    pad = 40
    rush_x = pad + (w - width(bottom)) / 2 + 30
    letters = word(top, pad, pad) + word(bottom, rush_x, pad + 122)
    body = f'<g transform="skewX({SKEW}) translate(52 0)">{neon(letters, fill, glow)}</g>'
    lines = (f'<g stroke="{glow}" stroke-linecap="round" stroke-width="7" opacity=".8">'
             f'<path d="M{pad - 10} {pad + 150}H{rush_x - 28}"/><path d="M{pad + 20} {pad + 178}H{rush_x - 40}"/>'
             f'<path d="M{rush_x + width(bottom) + 30} {pad + 150}H{w + pad + 40}"/></g>')
    return w + pad * 2 + 40, 222 + pad * 2, defs + lines + body


def svg(w: float, h: float, body: str, defs: str = "") -> str:
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w:g}" height="{h:g}" viewBox="0 0 {w:g} {h:g}">'
            f'<defs>{defs}</defs>{body}</svg>\n')


def write(path: Path, text: str) -> None:
    path.write_text(text, encoding="utf-8")
    print("wrote", path.relative_to(ROOT))


def main() -> None:
    word_gradient = gradient("ink", CYAN, MAGENTA)
    w, h, body = stacked("url(#ink)", MAGENTA)
    write(BRANDING / "wordmark.svg", svg(w, h, body, word_gradient))
    w, h, body = stacked("#FFFFFF", "#FFFFFF")
    write(BRANDING / "wordmark_monochrome.svg", svg(w, h, body))

    compact = "REFLEX"
    letters = word(compact, 0, 0) + word("RUSH", ADVANCE * 6 + 40, 0)
    cw = ADVANCE * 6 + 40 + width("RUSH") + 40
    write(BRANDING / "wordmark_compact.svg", svg(cw, 124, (
        f'<g transform="translate(20 12) skewX({SKEW}) translate(22 0)">{neon(letters, "url(#ink)", MAGENTA)}</g>'),
        word_gradient))

    # Home logo: stacked wordmark with sparkles and a bolt, sized like the previous 660x300 art.
    w, h, body = stacked("url(#ink)", MAGENTA)
    sparkles = (f'<g fill="#C9F7FF"><path d="M18 150l5-14 5 14 14 5-14 5-5 14-5-14-14-5z" opacity=".7"/>'
                f'<path d="M{w - 20} 40l3-9 3 9 9 3-9 3-3 9-3-9-9-3z" opacity=".6"/></g>')
    write(HOME / "logo.svg", svg(w, h, sparkles + body + bolt(w - 120, h - 150, 1.0, CYAN), word_gradient))

    # Splash: centred wordmark on the night background used by boot_splash/bg_color.
    sw, sh, splash_body = stacked("url(#ink)", MAGENTA)
    scale = 900 / sw
    splash = (f'<rect width="1080" height="1920" fill="{NIGHT}"/>'
              f'<circle cx="540" cy="900" r="520" fill="url(#halo)"/>'
              f'<g transform="translate({(1080 - sw * scale) / 2:.1f} {900 - sh * scale / 2:.1f}) scale({scale:.4f})">{splash_body}</g>')
    halo = (f'<radialGradient id="halo"><stop offset="0" stop-color="{VIOLET}" stop-opacity=".35"/>'
            f'<stop offset="1" stop-color="{VIOLET}" stop-opacity="0"/></radialGradient>')
    write(BRANDING / "splash_wordmark.svg", svg(1080, 1920, splash, word_gradient + halo))

    # App icon: neon bolt inside a split cyan/magenta ring on deep navy.
    icon_defs = (gradient("ring", CYAN, MAGENTA, "1", "1") + gradient("bolt", "#FFFFFF", CYAN, "0", "1")
                 + f'<radialGradient id="glow"><stop offset="0" stop-color="{VIOLET}" stop-opacity=".55"/>'
                 f'<stop offset="1" stop-color="{VIOLET}" stop-opacity="0"/></radialGradient>')

    def mark(ring_width: int, fill_bolt: str, ring: str) -> str:
        return (f'<circle cx="512" cy="512" r="330" fill="none" stroke="{ring}" stroke-width="{ring_width}" '
                f'stroke-dasharray="1500 574" stroke-linecap="round" transform="rotate(-60 512 512)"/>'
                + bolt(330, 300, 4.6, fill_bolt))

    icon_body = (f'<rect width="1024" height="1024" fill="{NAVY}"/><circle cx="512" cy="512" r="470" fill="url(#glow)"/>'
                 f'<g opacity=".35">{mark(90, MAGENTA, "url(#ring)")}</g>{mark(46, "url(#bolt)", "url(#ring)")}')
    write(BRANDING / "app_icon.svg", svg(1024, 1024, icon_body, icon_defs))
    write(BRANDING / "ios_app_icon.svg", svg(1024, 1024, icon_body, icon_defs))
    # iOS 18+ Home Screen appearances: dark, and tinted (grayscale on black; the system applies the colour).
    write(BRANDING / "ios_app_icon_dark.svg", svg(1024, 1024, (
        f'<rect width="1024" height="1024" fill="{NIGHT}"/><g opacity=".35">{mark(90, MAGENTA, "url(#ring)")}</g>'
        f'{mark(46, "url(#bolt)", "url(#ring)")}'), icon_defs))
    write(BRANDING / "ios_app_icon_tinted.svg", svg(1024, 1024, (
        f'<rect width="1024" height="1024" fill="#000000"/>{mark(46, "#FFFFFF", "url(#gray)")}'),
        gradient("gray", "#E0E0E0", "#8C8C8C", "1", "1")))
    # Adaptive layers keep the mark inside the 66% safe zone of the 1024 canvas.
    write(BRANDING / "android_adaptive_background.svg", svg(1024, 1024,
        f'<rect width="1024" height="1024" fill="{NAVY}"/><circle cx="512" cy="512" r="420" fill="url(#glow)"/>', icon_defs))
    small = f'<g transform="translate(512 512) scale(.72) translate(-512 -512)">{mark(46, "url(#bolt)", "url(#ring)")}</g>'
    write(BRANDING / "android_adaptive_foreground.svg", svg(1024, 1024, small, icon_defs))
    mono = f'<g transform="translate(512 512) scale(.72) translate(-512 -512)">{mark(46, "#FFFFFF", "#FFFFFF")}</g>'
    write(BRANDING / "android_adaptive_monochrome.svg", svg(1024, 1024, mono))


if __name__ == "__main__":
    main()
