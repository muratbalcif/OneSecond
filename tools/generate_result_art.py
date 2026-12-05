#!/usr/bin/env python3
"""Result screen art: a neutral laurel wreath (tinted per league at runtime) and a neon platform stage.

The Classic result reuses assets/statistics/stats_trophy_hero.svg; the Ranked result stacks
result_platform + result_laurels (self_modulate = league colour) + the existing league badge.
Writes assets/result/*.svg with the shared neon helpers (ThorVG-safe: no transforms on gradient paths).
Run from the repository root: python3 tools/generate_result_art.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import generate_game_mode_art as gm  # noqa: E402
import generate_statistics_art as st  # noqa: E402

gm.OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "result")


def laurels():
    # Near-white leaves so a runtime tint shows the league colour; same canvas and centre as the trophy hero.
    body = "<defs>" + gm.linear("leaf", "#FFFFFF", "#C9CCD8") + "</defs>"
    body += st.laurel(384, 236, -1, color="#E6E8F0", light="#FFFFFF")
    body += st.laurel(384, 236, 1, color="#E6E8F0", light="#FFFFFF")
    gm.write("result_laurels", body, (768, 512), 1.5)


def platform():
    body = "<defs>" + gm.radial("spot", "#A855F7", 0.5, 0.4) + "</defs>"
    body += '<ellipse cx="384" cy="300" rx="300" ry="190" fill="url(#spot)"/>'
    body += gm.energy_rings(384, 420, 190, 36, "#22E6EF", opacity=0.45)
    body += gm.platform(384, 414, 165, ("#22E6EF", "#A855F7"))
    body += gm.particles([(150, 120, 4), (620, 110, 5), (660, 260, 3), (110, 280, 3), (250, 60, 3), (520, 50, 4)],
                         "#E9D5FF", 0.7)
    gm.write("result_platform", body, (768, 512), 1.5)


if __name__ == "__main__":
    os.makedirs(gm.OUT, exist_ok=True)
    laurels()
    platform()
    print("wrote", len([f for f in os.listdir(gm.OUT) if f.endswith(".svg")]), "svg files to", os.path.normpath(gm.OUT))
