#!/usr/bin/env python3
"""Duels screen art: two hooded rivals facing off over glowing crossed swords, plus neon duel icons.

Writes assets/duels/*.svg with the Game Modes / Statistics neon helpers (ThorVG-safe: no transforms on
gradient-filled paths). The "VS" badge is a localized Label in the screen, not part of the art.
Run from the repository root: python3 tools/generate_duels_art.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import generate_game_mode_art as gm  # noqa: E402
import generate_statistics_art as st  # noqa: E402

gm.OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "duels")


def rival(cx, cy, grad, color, light, facing):
    """Hooded figure bust centred on (cx, cy); facing 1 looks right, -1 looks left."""
    hood = (f"M{cx - 92} {cy + 120}C{cx - 100} {cy + 40} {cx - 70} {cy - 20} {cx - 56} {cy - 50}"
            f"C{cx - 40} {cy - 100} {cx + 40} {cy - 100} {cx + 56} {cy - 50}"
            f"C{cx + 70} {cy - 20} {cx + 100} {cy + 40} {cx + 92} {cy + 120}Z")
    face = (f"M{cx - 38} {cy - 6}C{cx - 38} {cy - 52} {cx + 38} {cy - 52} {cx + 38} {cy - 6}"
            f"C{cx + 38} {cy + 30} {cx + 18} {cy + 46} {cx} {cy + 46}C{cx - 18} {cy + 46} {cx - 38} {cy + 30} {cx - 38} {cy - 6}Z")
    eye = cx + facing * 6
    out = [gm.glow_stroke(f'<path d="{hood}"/>', color, 5, layers=4, base=0.3),
           f'<path d="{hood}" fill="url(#{grad})" stroke="{light}" stroke-opacity="0.8" stroke-width="3"/>',
           f'<path d="{face}" fill="#070A18"/>',
           gm.glow_stroke(f'<path d="M{eye - 22} {cy - 4}H{eye - 8}M{eye + 8} {cy - 4}H{eye + 22}"/>', color, 4, layers=3, base=0.4),
           f'<path d="M{eye - 22} {cy - 4}H{eye - 8}M{eye + 8} {cy - 4}H{eye + 22}" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>',
           f'<path d="M{cx - 70} {cy + 112}Q{cx} {cy + 70} {cx + 70} {cy + 112}" fill="none" stroke="{light}" stroke-opacity="0.45" stroke-width="4"/>']
    return "".join(out)


def sword(x0, y0, x1, y1, color):
    """Straight blade from hilt (x0, y0) to tip (x1, y1) with a crossguard; drawn as strokes, no transforms."""
    dx, dy = x1 - x0, y1 - y0
    length = (dx * dx + dy * dy) ** 0.5
    ux, uy = dx / length, dy / length
    gx, gy = x0 + ux * 34, y0 + uy * 34
    px, py = -uy * 30, ux * 30
    blade = f'<path d="M{gx:.1f} {gy:.1f}L{x1:.1f} {y1:.1f}"/>'
    return (gm.glow_stroke(blade, color, 12, layers=4, base=0.3)
            + blade.replace("/>", f' stroke="url(#blade)" stroke-width="12" stroke-linecap="round"/>')
            + f'<path d="M{gx - px:.1f} {gy - py:.1f}L{gx + px:.1f} {gy + py:.1f}" stroke="#FCD34D" stroke-width="10" stroke-linecap="round"/>'
            + f'<path d="M{x0:.1f} {y0:.1f}L{gx:.1f} {gy:.1f}" stroke="#8B5A2B" stroke-width="12" stroke-linecap="round"/>'
            + f'<circle cx="{x0:.1f}" cy="{y0:.1f}" r="9" fill="#FCD34D"/>')


def hero():
    body = ("<defs>" + gm.linear("cyanhood", "#5FF6FF", "#1A6FB8", 0, 0, 1, 1)
            + gm.linear("pinkhood", "#FF8AD8", "#9D1C8A", 1, 0, 0, 1)
            + gm.linear("blade", "#FFFFFF", "#9BF7FF") + gm.radial("lspot", "#22E6EF", 0.42, 0.4)
            + gm.radial("rspot", "#F43FC1", 0.42, 0.4) + gm.radial("cspot", "#A855F7", 0.5, 0.35) + "</defs>")
    body += '<ellipse cx="200" cy="230" rx="190" ry="180" fill="url(#lspot)"/>'
    body += '<ellipse cx="568" cy="230" rx="190" ry="180" fill="url(#rspot)"/>'
    body += '<ellipse cx="384" cy="200" rx="150" ry="150" fill="url(#cspot)"/>'
    body += gm.platform(190, 400, 120, ("#22E6EF", "#329DFF"))
    body += gm.platform(578, 400, 120, ("#F43FC1", "#A855F7"))
    body += rival(190, 272, "cyanhood", "#22E6EF", "#C8FCFF", 1)
    body += rival(578, 272, "pinkhood", "#F43FC1", "#FFD1F0", -1)
    body += sword(300, 330, 470, 90, "#22E6EF")
    body += sword(468, 330, 298, 90, "#F43FC1")
    body += gm.particles([(80, 90, 4), (690, 80, 5), (384, 40, 4), (330, 380, 3), (440, 390, 3), (700, 300, 3), (60, 320, 3)],
                         "#FFE58A", 0.7)
    gm.write("duels_hero", body, (768, 480), 1.5)


def icons():
    st.neon("du_handshake", '<path d="M14 58L36 36L56 44L72 36L114 58L94 84L64 100L34 84Z"/>', "#E9D5FF", "#A855F7", extra=
            '<path d="M48 70L62 82M58 62L74 76M68 56L82 68" stroke="#FFFFFF" stroke-width="6" stroke-linecap="round"/>')
    st.neon("du_users", '<circle cx="48" cy="46" r="18"/>', "#E9D5FF", "#A855F7", extra=
            '<path d="M16 100C16 78 30 68 48 68S80 78 80 100Z" fill="#C084FC"/>'
            '<circle cx="86" cy="50" r="14" fill="#F472D0"/><path d="M70 100C72 84 78 74 90 74S112 84 112 100Z" fill="#F43FC1"/>')
    st.neon("du_robot", '<rect x="26" y="40" width="76" height="60" rx="16"/>', "#5FF6FF", "#22B8EF", extra=
            '<path d="M64 40V24" stroke="#9BF7FF" stroke-width="6" stroke-linecap="round"/><circle cx="64" cy="20" r="7" fill="#FFFFFF"/>'
            '<circle cx="48" cy="66" r="9" fill="#071022"/><circle cx="80" cy="66" r="9" fill="#071022"/>'
            '<circle cx="48" cy="66" r="4" fill="#FFFFFF"/><circle cx="80" cy="66" r="4" fill="#FFFFFF"/>'
            '<path d="M50 86H78" stroke="#071022" stroke-width="5" stroke-linecap="round"/>')
    st.neon("du_swords", '<path d="M28 100L96 32M100 100L32 32"/>', "#5FF6FF", "#F43FC1", False,
            '<path d="M22 84L44 106M106 84L84 106" stroke="#FCD34D" stroke-width="9" stroke-linecap="round"/>')
    st.neon("du_mail", '<rect x="20" y="34" width="88" height="62" rx="12"/>', "#F472D0", "#A855F7", False,
            '<path d="M24 40L64 70L104 40" fill="none" stroke="#FFD1F0" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>')
    st.neon("du_history", '<circle cx="64" cy="64" r="40"/>', "#C084FC", "#7954E8", False,
            '<path d="M64 42V64L80 74" fill="none" stroke="#FFFFFF" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>'
            '<path d="M18 40L24 58L42 52" fill="none" stroke="#E9D5FF" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>')


if __name__ == "__main__":
    os.makedirs(gm.OUT, exist_ok=True)
    hero()
    icons()
    print("wrote", len([f for f in os.listdir(gm.OUT) if f.endswith(".svg")]), "svg files to", os.path.normpath(gm.OUT))
