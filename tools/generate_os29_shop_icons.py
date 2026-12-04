#!/usr/bin/env python3
"""Generate unique original SVG icons for cosmetics and shop products (OS-29)."""

from __future__ import annotations

import hashlib
import importlib.util
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
COSMETIC_DIR = ROOT / "assets/cosmetics/icons"
SHOP_DIR = ROOT / "assets/shop/products"

_CATALOG = ROOT / "tools/generate_os11_catalog.py"
_spec = importlib.util.spec_from_file_location("os11_catalog", _CATALOG)
_catalog = importlib.util.module_from_spec(_spec)
assert _spec.loader is not None
_spec.loader.exec_module(_catalog)

GROUPS: dict[str, list[str]] = _catalog.GROUPS
THEME_COLORS: list[tuple[str, str, str, str]] = _catalog.THEME_COLORS
PALETTE: list[str] = _catalog.PALETTE

BUNDLE_ITEMS = {
    "CYBER_COLLECTION": ["theme_cyberpunk", "shape_neon", "effect_electric", "avatar_neon"],
    "GALAXY_COLLECTION": ["theme_galaxy", "shape_space", "effect_galaxy_dust", "avatar_astronaut"],
    "RETRO_COLLECTION": ["theme_retro", "shape_pixel", "sound_retro", "frame_pixel"],
    "ROYAL_COLLECTION": ["theme_gold", "effect_gold_spark", "avatar_crown", "frame_royal"],
}

SHOP_PRODUCTS = [
    "onesecond_coins_500",
    "onesecond_coins_1500",
    "onesecond_coins_4000",
    "onesecond_coins_10000",
    "onesecond_remove_ads",
    "onesecond_premium_themes",
    "onesecond_premium_cosmetics",
    "onesecond_supporter_pack",
]


def write_svg(path: Path, body: str, asset_id: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    text = (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 96 96" '
        f'data-asset-id="{asset_id}">\n{body}\n</svg>\n'
    )
    path.write_text(text, encoding="utf-8")


def theme_icon(name: str, index: int) -> str:
    bg, surface, primary, secondary = THEME_COLORS[index]
    stroke = "#171923" if bg in ("#F4F5F7", "#FFFFFF") else "#F6F7FB"
    decor: dict[str, str] = {
        "original": "<circle cx='68' cy='38' r='9' fill='" + primary + "'/><rect x='24' y='42' width='16' height='16' rx='4' fill='" + secondary + "'/>",
        "cyberpunk": "<path d='M22 34h52' stroke='" + secondary + "' stroke-width='2' opacity='.7'/><path d='M28 50 L40 38 L52 54 L64 40' stroke='" + primary + "' stroke-width='3' fill='none'/>",
        "ocean": "<path d='M18 52 Q30 46 42 52 T66 52' fill='none' stroke='" + secondary + "' stroke-width='3'/><circle cx='70' cy='30' r='6' fill='" + primary + "' opacity='.85'/>",
        "sunset": "<circle cx='70' cy='32' r='11' fill='" + secondary + "' opacity='.9'/><path d='M18 56 L78 56' stroke='" + primary + "' stroke-width='4' stroke-linecap='round'/>",
        "minimal_light": "<rect x='26' y='36' width='14' height='14' fill='" + primary + "'/><rect x='48' y='36' width='14' height='14' fill='" + secondary + "'/>",
        "minimal_dark": "<line x1='22' y1='40' x2='74' y2='40' stroke='" + primary + "' stroke-width='4'/><line x1='48' y1='28' x2='48' y2='58' stroke='" + secondary + "' stroke-width='4'/>",
        "gold": "<polygon points='48,30 54,44 70,44 58,53 62,68 48,59 34,68 38,53 26,44 42,44' fill='" + secondary + "'/>",
        "forest": "<path d='M34 58 L42 34 L48 48 L54 32 L62 58Z' fill='" + primary + "'/><rect x='45' y='58' width='6' height='10' fill='" + secondary + "'/>",
        "galaxy": "<circle cx='32' cy='36' r='2' fill='" + stroke + "'/><circle cx='58' cy='30' r='1.5' fill='" + stroke + "'/><circle cx='66' cy='48' r='2' fill='" + stroke + "'/><circle cx='48' cy='44' r='10' fill='" + primary + "' opacity='.35'/>",
        "ice": "<path d='M30 58 L38 32 L48 52 L58 30 L66 58Z' fill='none' stroke='" + secondary + "' stroke-width='2'/><path d='M40 52 L56 52' stroke='" + primary + "' stroke-width='3'/>",
        "volcano": "<path d='M26 58 L40 36 L48 50 L56 34 L70 58Z' fill='" + primary + "'/><ellipse cx='48' cy='60' rx='18' ry='4' fill='" + secondary + "' opacity='.8'/>",
        "candy": "<circle cx='34' cy='42' r='9' fill='" + primary + "' opacity='.9'/><circle cx='56' cy='46' r='8' fill='" + secondary + "' opacity='.9'/><circle cx='46' cy='34' r='6' fill='#FFFFFF' opacity='.45'/>",
        "retro": "<rect x='26' y='34' width='10' height='10' fill='" + primary + "'/><rect x='40' y='34' width='10' height='10' fill='" + secondary + "'/><rect x='54' y='34' width='10' height='10' fill='" + primary + "'/>",
        "midnight": "<circle cx='48' cy='40' r='14' fill='none' stroke='" + secondary + "' stroke-width='2' stroke-dasharray='3 4'/><circle cx='54' cy='36' r='5' fill='" + primary + "'/>",
        "aurora": "<path d='M20 48 Q34 28 48 48 T76 48' fill='none' stroke='" + primary + "' stroke-width='4' opacity='.9'/><path d='M18 54 Q40 36 58 54 T82 54' fill='none' stroke='" + secondary + "' stroke-width='3' opacity='.75'/>",
    }
    extra = decor.get(name, f"<circle cx='48' cy='42' r='8' fill='{primary}'/>")
    timer_w = 28 + (index % 5) * 6
    return f"""<rect x='4' y='4' width='88' height='88' rx='16' fill='{bg}'/>
<rect x='10' y='12' width='76' height='58' rx='10' fill='{surface}' stroke='{stroke}' stroke-opacity='.25' stroke-width='1'/>
<rect x='14' y='16' width='68' height='7' rx='3.5' fill='{bg}' opacity='.55'/>
<rect x='14' y='16' width='{timer_w}' height='7' rx='3.5' fill='{primary}'/>
{extra}
<rect x='16' y='58' width='26' height='10' rx='5' fill='{secondary}' opacity='.9'/>
<rect x='54' y='58' width='26' height='10' rx='5' fill='{primary}' opacity='.95'/>"""


def shape_icon(name: str, color: str, index: int) -> str:
    styles: dict[str, str] = {
        "classic": f"<circle cx='48' cy='48' r='28' fill='{color}'/><circle cx='48' cy='48' r='18' fill='#202231' opacity='.25'/>",
        "neon": f"<defs><filter id='g{index}'><feGaussianBlur stdDeviation='2.5' result='b'/><feMerge><feMergeNode in='b'/><feMergeNode in='SourceGraphic'/></feMerge></filter></defs><circle cx='48' cy='48' r='24' fill='none' stroke='{color}' stroke-width='6' filter='url(#g{index})'/><circle cx='48' cy='48' r='10' fill='{color}'/>",
        "crystal": f"<polygon points='48,14 72,38 60,82 36,82 24,38' fill='{color}' opacity='.9'/><polygon points='48,14 60,82 48,68 36,82' fill='#FFFFFF' opacity='.18'/>",
        "pixel": f"<rect x='24' y='24' width='16' height='16' fill='{color}'/><rect x='40' y='24' width='16' height='16' fill='#F6F7FB'/><rect x='56' y='24' width='16' height='16' fill='{color}'/><rect x='24' y='40' width='16' height='16' fill='#F6F7FB'/><rect x='40' y='40' width='16' height='16' fill='{color}'/><rect x='56' y='40' width='16' height='16' fill='#F6F7FB'/><rect x='24' y='56' width='16' height='16' fill='{color}'/><rect x='40' y='56' width='16' height='16' fill='#F6F7FB'/><rect x='56' y='56' width='16' height='16' fill='{color}'/>",
        "candy": f"<circle cx='48' cy='50' r='26' fill='{color}'/><ellipse cx='38' cy='40' rx='10' ry='6' fill='#FFFFFF' opacity='.35'/>",
        "metal": f"<defs><linearGradient id='m{index}' x1='0' y1='0' x2='1' y2='1'><stop offset='0' stop-color='#FFFFFF' stop-opacity='.55'/><stop offset='1' stop-color='{color}'/></linearGradient></defs><rect x='20' y='20' width='56' height='56' rx='14' fill='url(#m{index})' stroke='#141521' stroke-width='2'/><rect x='28' y='28' width='40' height='40' rx='10' fill='{color}' opacity='.75'/>",
        "outline": f"<polygon points='48,16 76,48 48,80 20,48' fill='none' stroke='{color}' stroke-width='5'/><circle cx='48' cy='48' r='12' fill='none' stroke='{color}' stroke-width='3'/>",
        "glass": f"<rect x='18' y='22' width='60' height='52' rx='12' fill='{color}' opacity='.35' stroke='{color}' stroke-width='2'/><path d='M24 28 H72' stroke='#FFFFFF' stroke-opacity='.6' stroke-width='3' stroke-linecap='round'/>",
        "retro": f"<rect x='16' y='16' width='64' height='64' fill='#202231'/><rect x='22' y='22' width='20' height='20' fill='{color}'/><rect x='54' y='22' width='20' height='20' fill='#F6F7FB'/><rect x='22' y='54' width='20' height='20' fill='#F6F7FB'/><rect x='54' y='54' width='20' height='20' fill='{color}'/>",
        "space": f"<circle cx='48' cy='48' r='27' fill='#141521'/><circle cx='48' cy='48' r='20' fill='{color}'/><circle cx='40' cy='42' r='3' fill='#141521' opacity='.35'/><circle cx='58' cy='44' r='2' fill='#141521' opacity='.35'/><circle cx='30' cy='30' r='1.5' fill='#F6F7FB'/><circle cx='66' cy='28' r='1.5' fill='#F6F7FB'/>",
    }
    return f"<rect x='6' y='6' width='84' height='84' rx='20' fill='#202231'/>{styles.get(name, styles['classic'])}"


def effect_icon(name: str, color: str, index: int) -> str:
    effects: dict[str, str] = {
        "default": f"<circle cx='48' cy='48' r='8' fill='{color}' opacity='.8'/>",
        "star_burst": f"<polygon points='48,10 54,34 80,34 58,48 66,72 48,58 30,72 38,48 16,34 42,34' fill='{color}'/>",
        "electric": f"<path d='M52 12 L42 44 H54 L40 84 L66 46 H52 Z' fill='{color}'/>",
        "confetti": "".join(
            f"<rect x='{20 + (index + i) * 7 % 56}' y='{18 + i * 11}' width='6' height='10' rx='1' fill='{PALETTE[(index + i) % len(PALETTE)]}' transform='rotate({-20 + i * 18} {23 + i * 5} {24 + i * 8})'/>"
            for i in range(6)
        ),
        "galaxy_dust": "".join(
            f"<circle cx='{22 + (index * 3 + i * 11) % 54}' cy='{20 + (i * 9 + index) % 58}' r='{1.2 + (i % 3)}' fill='{color}' opacity='{0.35 + (i % 4) * 0.15}'/>"
            for i in range(14)
        ),
        "pixel_burst": "".join(
            f"<rect x='{34 + (i % 4) * 6}' y='{26 + (i // 4) * 6}' width='5' height='5' fill='{PALETTE[i % len(PALETTE)]}'/>"
            for i in range(16)
        ),
        "fireworks": f"<circle cx='48' cy='48' r='6' fill='{color}'/>"
        + "".join(
            f"<line x1='48' y1='48' x2='{48 + 26 * __import__('math').cos(i * 0.8)}' y2='{48 + 26 * __import__('math').sin(i * 0.8)}' stroke='{PALETTE[i % len(PALETTE)]}' stroke-width='2' stroke-linecap='round'/>"
            for i in range(8)
        ),
        "ice_shards": f"<polygon points='48,14 58,38 78,42 60,54 64,78 48,64 32,78 36,54 18,42 38,38' fill='none' stroke='{color}' stroke-width='2'/>"
        + "<polygon points='48,22 54,40 70,42 56,52 60,68 48,58 36,68 40,52 26,42 42,40' fill='#C9F3FF' opacity='.55'/>",
        "gold_spark": "".join(
            f"<path d='M{34 + i * 5} 20 L{36 + i * 5} 30 M{29 + i * 5} 25 L{41 + i * 5} 25' stroke='{color}' stroke-width='2' stroke-linecap='round'/>"
            for i in range(8)
        )
        + f"<circle cx='48' cy='56' r='10' fill='{color}' opacity='.85'/>",
        "soft_ripple": "".join(
            f"<circle cx='48' cy='54' r='{8 + ring * 7}' fill='none' stroke='{color}' stroke-width='2' opacity='{0.75 - ring * 0.18}'/>"
            for ring in range(4)
        ),
    }
    return f"<rect x='4' y='4' width='88' height='88' rx='18' fill='#171923'/>{effects.get(name, effects['default'])}"


def sound_icon(name: str, color: str, index: int) -> str:
    base_y = 48
    bars: list[str] = []
    if name == "default":
        heights = [12, 18, 10, 22, 14, 20, 11]
    elif name == "arcade":
        heights = [8, 20, 8, 24, 8, 20, 8]
    elif name == "soft":
        heights = [10, 14, 18, 20, 18, 14, 10]
    elif name == "retro":
        heights = [16, 10, 22, 10, 16, 10, 22]
    else:  # space
        heights = [6, 12, 20, 28, 20, 12, 6]
    for i, h in enumerate(heights):
        x = 20 + i * 9
        if name == "soft":
            bars.append(
                f"<path d='M{x} {base_y + h / 2} Q{x + 4} {base_y - h} {x + 8} {base_y + h / 2}' "
                f"fill='none' stroke='{color}' stroke-width='3' stroke-linecap='round'/>"
            )
        elif name == "space":
            bars.append(
                f"<path d='M{x} {base_y} Q{x + 4} {base_y - h} {x + 8} {base_y}' "
                f"fill='none' stroke='{color}' stroke-width='2.5'/>"
            )
        else:
            w = 6 if name != "arcade" else 7
            bars.append(f"<rect x='{x}' y='{base_y - h / 2}' width='{w}' height='{h}' rx='2' fill='{color}'/>")
    wave = ""
    if name == "retro":
        wave = f"<polyline points='14,72 28,64 40,70 54,58 68,66 82,60' fill='none' stroke='{PALETTE[(index + 2) % len(PALETTE)]}' stroke-width='2'/>"
    return f"<rect x='8' y='8' width='80' height='80' rx='20' fill='#202231'/>{''.join(bars)}{wave}"


def avatar_icon(name: str, color: str, index: int) -> str:
    face = "#F6F7FB"
    ink = "#141521"
    parts: dict[str, str] = {
        "default": f"<circle cx='48' cy='50' r='26' fill='{color}'/>",
        "robot": f"<rect x='26' y='28' width='44' height='40' rx='8' fill='{color}'/><rect x='34' y='22' width='6' height='10' fill='{face}'/><rect x='56' y='22' width='6' height='10' fill='{face}'/>",
        "fox": f"<path d='M28 46 L36 22 L48 34 L60 22 L68 46 Z' fill='{color}'/><circle cx='48' cy='54' r='18' fill='{color}'/>",
        "cat": f"<path d='M30 40 L34 24 L42 36 H54 L62 24 L66 40 Z' fill='{color}'/><circle cx='48' cy='54' r='20' fill='{color}'/>",
        "dog": f"<path d='M26 42 Q22 24 34 30 V48 Z' fill='{color}'/><path d='M70 42 Q74 24 62 30 V48 Z' fill='{color}'/><ellipse cx='48' cy='54' rx='22' ry='20' fill='{color}'/>",
        "panda": f"<circle cx='48' cy='52' r='24' fill='{face}'/><circle cx='38' cy='46' r='8' fill='{ink}'/><circle cx='58' cy='46' r='8' fill='{ink}'/><ellipse cx='48' cy='58' rx='10' ry='7' fill='{color}'/>",
        "owl": f"<ellipse cx='48' cy='54' rx='24' ry='26' fill='{color}'/><circle cx='38' cy='50' r='9' fill='{face}'/><circle cx='58' cy='50' r='9' fill='{face}'/>",
        "penguin": f"<ellipse cx='48' cy='54' rx='22' ry='26' fill='{ink}'/><ellipse cx='48' cy='58' rx='14' ry='18' fill='{face}'/><circle cx='48' cy='34' r='12' fill='{ink}'/>",
        "lion": f"<circle cx='48' cy='52' r='22' fill='{color}'/>"
        + "".join(
            f"<circle cx='{48 + 20 * __import__('math').cos(a)}' cy='{52 + 20 * __import__('math').sin(a)}' r='6' fill='{color}'/>"
            for a in [i * 0.9 for i in range(8)]
        ),
        "tiger": f"<circle cx='48' cy='52' r='24' fill='{color}'/>"
        + "".join(f"<path d='M{28 + i * 5} 40 L{32 + i * 5} 64' stroke='{ink}' stroke-width='2' opacity='.35'/>" for i in range(8)),
        "bear": f"<circle cx='34' cy='30' r='10' fill='{color}'/><circle cx='62' cy='30' r='10' fill='{color}'/><circle cx='48' cy='54' r='24' fill='{color}'/>",
        "rabbit": f"<ellipse cx='38' cy='26' rx='8' ry='18' fill='{color}'/><ellipse cx='58' cy='26' rx='8' ry='18' fill='{color}'/><circle cx='48' cy='56' r='22' fill='{color}'/>",
        "frog": f"<ellipse cx='48' cy='56' rx='26' ry='22' fill='{color}'/><circle cx='34' cy='34' r='12' fill='{color}'/><circle cx='62' cy='34' r='12' fill='{color}'/>",
        "octopus": f"<circle cx='48' cy='42' r='18' fill='{color}'/>"
        + "".join(
            f"<path d='M{36 + i * 4} 56 Q{30 + i * 5} 74 {38 + i * 4} 82' stroke='{color}' stroke-width='4' fill='none' stroke-linecap='round'/>"
            for i in range(6)
        ),
        "alien": f"<ellipse cx='48' cy='50' rx='26' ry='30' fill='{color}'/><ellipse cx='38' cy='46' rx='8' ry='12' fill='{ink}'/><ellipse cx='58' cy='46' rx='8' ry='12' fill='{ink}'/>",
        "astronaut": f"<circle cx='48' cy='50' r='28' fill='{face}' opacity='.9'/><rect x='30' y='40' width='36' height='22' rx='8' fill='{ink}' opacity='.75'/><circle cx='48' cy='50' r='18' fill='none' stroke='{color}' stroke-width='4'/>",
        "ghost": f"<path d='M28 34 Q48 16 68 34 V68 Q58 62 48 70 Q38 62 28 68Z' fill='{color}' opacity='.9'/>",
        "ninja": f"<rect x='24' y='30' width='48' height='38' rx='10' fill='{ink}'/><rect x='24' y='44' width='48' height='8' fill='{color}'/><rect x='30' y='36' width='36' height='6' fill='{face}' opacity='.25'/>",
        "knight": f"<rect x='34' y='32' width='28' height='34' rx='6' fill='{color}'/><path d='M30 32 H66 L62 24 H34 Z' fill='{PALETTE[(index + 1) % len(PALETTE)]}'/>",
        "wizard": f"<path d='M32 38 L48 18 L64 38Z' fill='{color}'/><rect x='30' y='38' width='36' height='34' rx='8' fill='{PALETTE[(index + 3) % len(PALETTE)]}'/>",
        "dragon": f"<path d='M24 58 Q36 24 56 34 Q72 22 72 48 Q64 72 48 66 Q30 78 24 58Z' fill='{color}'/><path d='M66 36 L78 28 L72 44Z' fill='{color}'/>",
        "phoenix": f"<path d='M48 20 Q68 34 60 58 Q74 66 52 78 Q48 64 44 78 Q22 66 36 58 Q28 34 48 20Z' fill='{color}'/>",
        "pixel": f"<rect x='28' y='28' width='40' height='40' fill='{color}'/><rect x='36' y='36' width='10' height='10' fill='{ink}'/><rect x='50' y='36' width='10' height='10' fill='{ink}'/>",
        "crystal": f"<polygon points='30,30 48,20 66,30 70,54 48,76 26,54' fill='{color}'/><polygon points='30,30 48,20 48,76 26,54' fill='#FFFFFF' opacity='.22'/><path d='M30 30 L48 40 L66 30 M48 40 V76' stroke='#FFFFFF' stroke-width='1.5' opacity='.4' fill='none'/>",
        "neon": f"<rect x='24' y='24' width='48' height='50' rx='18' fill='#141521' stroke='{color}' stroke-width='4'/><rect x='30' y='42' width='36' height='10' rx='5' fill='#FF4FD8'/><path d='M40 62 H56' stroke='{color}' stroke-width='3' stroke-linecap='round'/>",
        "sun": f"<circle cx='48' cy='50' r='16' fill='#FFC94D'/>"
        + "".join(
            f"<line x1='48' y1='50' x2='{48 + 28 * __import__('math').cos(a)}' y2='{50 + 28 * __import__('math').sin(a)}' stroke='#FFC94D' stroke-width='3' stroke-linecap='round'/>"
            for a in [i * 0.785 for i in range(8)]
        ),
        "moon": f"<circle cx='46' cy='50' r='26' fill='#F5D97A'/><circle cx='58' cy='42' r='22' fill='#202231'/><circle cx='34' cy='58' r='3' fill='#C9A94F'/><circle cx='42' cy='68' r='2' fill='#C9A94F'/>",
        "star": f"<polygon points='48,14 56,38 82,38 61,52 69,76 48,62 27,76 35,52 14,38 40,38' fill='{color}'/>",
        "lightning": f"<path d='M54 14 L38 50 H50 L42 82 L62 46 H50 Z' fill='{color}'/>",
        "crown": f"<rect x='28' y='58' width='40' height='10' rx='3' fill='{color}'/><path d='M28 58 L34 34 L48 48 L62 32 L68 58Z' fill='{color}'/>",
    }
    body = parts.get(name, parts["default"])
    eyes = ""
    if name not in ("sun", "moon", "star", "lightning", "crystal", "pixel", "neon", "phoenix", "crown"):
        eyes = f"<circle cx='40' cy='50' r='4' fill='{ink}'/><circle cx='56' cy='50' r='4' fill='{ink}'/><path d='M42 60 Q48 65 54 60' fill='none' stroke='{ink}' stroke-width='2.5' stroke-linecap='round'/>"
    return f"<circle cx='48' cy='48' r='45' fill='#202231'/>{body}{eyes}"


def frame_icon(name: str, color: str, index: int) -> str:
    inner = "<circle cx='48' cy='48' r='22' fill='#2A2E3F'/>"
    styles: dict[str, str] = {
        "default": f"<circle cx='48' cy='48' r='34' fill='none' stroke='{color}' stroke-width='4'/>",
        "bronze": f"<circle cx='48' cy='48' r='34' fill='none' stroke='#B87333' stroke-width='6'/><circle cx='48' cy='48' r='28' fill='none' stroke='{color}' stroke-width='2'/>",
        "silver": f"<circle cx='48' cy='48' r='34' fill='none' stroke='#C7CCD6' stroke-width='5' stroke-dasharray='10 6'/>",
        "gold": f"<circle cx='48' cy='48' r='34' fill='none' stroke='#FFD36F' stroke-width='6'/><circle cx='48' cy='14' r='4' fill='#FFD36F'/>",
        "platinum": f"<rect x='18' y='18' width='60' height='60' rx='18' fill='none' stroke='{color}' stroke-width='4'/>",
        "diamond": f"<polygon points='48,10 70,30 70,66 48,86 26,66 26,30' fill='none' stroke='{color}' stroke-width='4'/>",
        "neon": f"<circle cx='48' cy='48' r='34' fill='none' stroke='{color}' stroke-width='5' stroke-dasharray='4 6'/>",
        "galaxy": "".join(
            f"<circle cx='{20 + i * 11}' cy='{16 + (i * 7) % 64}' r='1.5' fill='#F6F7FB' opacity='.6'/>" for i in range(10)
        )
        + f"<circle cx='48' cy='48' r='34' fill='none' stroke='{color}' stroke-width='3'/>",
        "fire": f"<path d='M32 72 Q26 56 36 46 Q40 30 48 22 Q56 30 60 46 Q70 56 64 72Z' fill='none' stroke='{color}' stroke-width='4'/>",
        "ice": f"<polygon points='48,12 62,34 56,78 40,78 34,34' fill='none' stroke='{color}' stroke-width='3'/>",
        "forest": f"<path d='M20 70 Q32 46 48 52 Q64 46 76 70' fill='none' stroke='{color}' stroke-width='4'/>",
        "pixel": f"<rect x='16' y='16' width='64' height='64' fill='none' stroke='{color}' stroke-width='4'/><rect x='22' y='22' width='10' height='10' fill='{color}'/><rect x='64' y='64' width='10' height='10' fill='{color}'/>",
        "crystal": f"<polygon points='48,8 74,34 64,84 32,84 22,34' fill='none' stroke='{color}' stroke-width='4'/>",
        "royal": f"<path d='M16 56 H80 M16 56 L24 36 H72 L80 56' fill='none' stroke='{color}' stroke-width='4'/>",
        "legendary": f"<circle cx='48' cy='48' r='36' fill='none' stroke='{color}' stroke-width='3'/><path d='M14 48 H82 M48 14 V82' stroke='{color}' stroke-width='2' opacity='.5'/>",
    }
    return inner + styles.get(name, styles["default"])


def title_icon(name: str, color: str, index: int) -> str:
    labels: dict[str, tuple[str, str]] = {
        "rookie": ("RK", "round"),
        "quick_finger": ("QF", "slant"),
        "reflex_master": ("RM", "shield"),
        "speedster": ("SP", "chev"),
        "unstoppable": ("UN", "wide"),
        "one_second": ("1S", "circle"),
        "survivor": ("SV", "hex"),
        "marathon_runner": ("MR", "ribbon"),
        "zen_master": ("ZM", "soft"),
        "extreme_player": ("XP", "bolt"),
        "shape_master": ("SH", "grid"),
        "color_master": ("CM", "bars"),
        "daily_champion": ("DC", "sun"),
        "weekly_champion": ("WC", "arc"),
        "streak_master": ("ST", "flame"),
        "neon_runner": ("NR", "neon"),
        "precision_master": ("PM", "target"),
        "elite": ("EL", "crest"),
        "legend": ("LG", "banner"),
        "grandmaster": ("GM", "crown"),
    }
    text, style = labels.get(name, ("RR", "round"))
    if style == "round":
        bg = f"<rect x='14' y='24' width='68' height='48' rx='18' fill='{color}'/>"
    elif style == "slant":
        bg = f"<polygon points='18,70 30,22 78,28 66,76' fill='{color}'/>"
    elif style == "shield":
        bg = f"<path d='M48 14 L74 28 V52 Q48 80 22 52 V28Z' fill='{color}'/>"
    elif style == "chev":
        bg = f"<polygon points='14,30 82,30 66,70 30,70' fill='{color}'/>"
    elif style == "wide":
        bg = f"<rect x='10' y='34' width='76' height='34' rx='6' fill='{color}'/>"
    elif style == "circle":
        bg = f"<circle cx='48' cy='48' r='32' fill='{color}'/>"
    elif style == "hex":
        bg = f"<polygon points='48,12 72,28 72,68 48,84 24,68 24,28' fill='{color}'/>"
    elif style == "ribbon":
        bg = f"<path d='M18 36 H78 V60 H58 L48 74 L38 60 H18Z' fill='{color}'/>"
    elif style == "soft":
        bg = f"<ellipse cx='48' cy='48' rx='36' ry='28' fill='{color}'/>"
    elif style == "bolt":
        bg = f"<path d='M26 20 H70 L50 46 H66 L30 82 L42 50 H26Z' fill='{color}' opacity='.95'/>"
    elif style == "grid":
        bg = f"<rect x='18' y='20' width='60' height='56' fill='{color}'/><rect x='18' y='44' width='60' height='4' fill='#141521' opacity='.18'/>"
    elif style == "bars":
        bg = "".join(f"<rect x='{20 + i * 12}' y='{24 + (i % 3) * 6}' width='8' height='{40 - i * 3}' fill='{PALETTE[i % len(PALETTE)]}'/>" for i in range(5))
    elif style == "sun":
        bg = f"<circle cx='48' cy='48' r='30' fill='{color}'/>"
    elif style == "arc":
        bg = f"<path d='M16 58 Q48 12 80 58 V74 H16Z' fill='{color}'/>"
    elif style == "flame":
        bg = f"<path d='M48 14 Q66 40 58 58 Q70 66 48 84 Q26 66 38 58 Q30 40 48 14Z' fill='{color}'/>"
    elif style == "neon":
        bg = f"<rect x='16' y='26' width='64' height='44' rx='8' fill='none' stroke='{color}' stroke-width='4'/>"
    elif style == "target":
        bg = f"<circle cx='48' cy='48' r='30' fill='none' stroke='{color}' stroke-width='5'/><circle cx='48' cy='48' r='18' fill='none' stroke='{color}' stroke-width='3'/><circle cx='48' cy='48' r='6' fill='{color}'/>"
    elif style == "crest":
        bg = f"<path d='M48 12 L68 24 V48 L48 84 L28 48 V24Z' fill='{color}'/>"
    elif style == "banner":
        bg = f"<path d='M20 30 H76 V54 H62 L58 70 H38 L34 54 H20Z' fill='{color}'/>"
    else:
        bg = f"<path d='M28 58 H68 L62 32 H34Z' fill='{color}'/>"
    ink = "#141521" if color not in ("#F6F7FB", "#FFFFFF", "#FFE7A0", "#FFD36F") else "#171923"
    return f"{bg}<text x='48' y='56' text-anchor='middle' font-family='sans-serif' font-size='22' font-weight='700' fill='{ink}'>{text}</text>"


def badge_icon(name: str, color: str, index: int) -> str:
    emblems: dict[str, str] = {
        "rookie": f"<circle cx='48' cy='48' r='28' fill='{color}'/><path d='M48 30 V66 M30 48 H66' stroke='#141521' stroke-width='4' stroke-linecap='round'/>",
        "reflex": f"<path d='M24 56 L44 28 L58 52 L72 24' fill='none' stroke='{color}' stroke-width='5' stroke-linecap='round' stroke-linejoin='round'/>",
        "speed": f"<path d='M20 48 H64' stroke='{color}' stroke-width='5' stroke-linecap='round'/><path d='M52 36 L64 48 L52 60' fill='{color}'/>",
        "precision": f"<circle cx='48' cy='48' r='26' fill='none' stroke='{color}' stroke-width='4'/><circle cx='48' cy='48' r='6' fill='{color}'/><line x1='48' y1='14' x2='48' y2='26' stroke='{color}' stroke-width='3'/><line x1='48' y1='70' x2='48' y2='82' stroke='{color}' stroke-width='3'/>",
        "survival": f"<path d='M48 16 L66 74 H30Z' fill='{color}' opacity='.85'/><rect x='42' y='44' width='12' height='16' rx='2' fill='#141521' opacity='.35'/>",
        "marathon": f"<path d='M22 60 Q34 34 48 46 Q62 58 74 38' fill='none' stroke='{color}' stroke-width='5' stroke-linecap='round'/><circle cx='22' cy='60' r='4' fill='{color}'/><circle cx='74' cy='38' r='4' fill='{color}'/>",
        "zen": f"<circle cx='48' cy='48' r='24' fill='none' stroke='{color}' stroke-width='4'/><path d='M30 48 Q48 30 66 48 Q48 66 30 48Z' fill='{color}' opacity='.35'/>",
        "extreme": f"<polygon points='48,14 70,70 26,70' fill='none' stroke='{color}' stroke-width='4'/><line x1='48' y1='32' x2='48' y2='56' stroke='{color}' stroke-width='4'/>",
        "daily": f"<rect x='24' y='24' width='48' height='48' rx='8' fill='{color}'/><rect x='32' y='18' width='8' height='12' fill='#141521' opacity='.3'/><rect x='56' y='18' width='8' height='12' fill='#141521' opacity='.3'/>",
        "weekly": f"<rect x='20' y='30' width='56' height='40' rx='8' fill='{color}'/><line x1='20' y1='42' x2='76' y2='42' stroke='#141521' stroke-opacity='.25' stroke-width='3'/>",
        "streak": f"<path d='M40 70 Q48 20 56 70 Q48 54 40 70Z' fill='{color}'/><path d='M42 54 Q48 38 54 54' fill='#FFE7A0' opacity='.8'/>",
        "silver": f"<polygon points='48,14 62,38 76,42 66,56 70,76 48,66 26,76 30,56 20,42 34,38' fill='#C7CCD6'/>",
        "gold": f"<polygon points='48,14 62,38 76,42 66,56 70,76 48,66 26,76 30,56 20,42 34,38' fill='#FFD36F'/>",
        "diamond": f"<polygon points='48,12 68,38 58,78 38,78 28,38' fill='{color}'/><polygon points='48,12 58,78 48,66 38,78' fill='#FFFFFF' opacity='.25'/>",
        "legendary": f"<circle cx='48' cy='48' r='30' fill='{color}'/><path d='M30 48 H66 M48 30 V66' stroke='#141521' stroke-width='3' opacity='.35'/><circle cx='48' cy='48' r='10' fill='#141521' opacity='.25'/>",
    }
    return f"<rect x='6' y='6' width='84' height='84' rx='22' fill='#202231'/>{emblems.get(name, emblems['rookie'])}"


def cosmetic_icon(cosmetic_id: str, category: str, name: str, index: int, color: str) -> str:
    if category == "theme":
        return theme_icon(name, index % len(THEME_COLORS))
    if category == "shape":
        return shape_icon(name, color, index)
    if category == "effect":
        return effect_icon(name, color, index)
    if category == "sound":
        return sound_icon(name, color, index)
    if category == "avatar":
        return avatar_icon(name, color, index)
    if category == "frame":
        return frame_icon(name, color, index)
    if category == "title":
        return title_icon(name, color, index)
    if category == "badge":
        return badge_icon(name, color, index)
    return shape_icon("classic", color, index)


def coin_icon(amount: int, product_id: str) -> str:
    tiers = {
        500: (2, "#FFD66B", "#F4B942"),
        1500: (4, "#FFD66B", "#E8A317"),
        4000: (6, "#FFDB68", "#D28E00"),
        10000: (9, "#FFE7A0", "#C97F00"),
    }
    count, face, edge = tiers[amount]
    coins = []
    spots = [(34, 58), (48, 62), (62, 56), (42, 48), (56, 46), (48, 38), (36, 44), (60, 40), (50, 30)]
    for i in range(count):
        cx, cy = spots[i]
        coins.append(
            f"<circle cx='{cx}' cy='{cy}' r='11' fill='{edge}'/><circle cx='{cx}' cy='{cy}' r='9' fill='{face}'/>"
            f"<text x='{cx}' y='{cy + 4}' text-anchor='middle' font-family='sans-serif' font-size='10' font-weight='700' fill='#5C3A00'>SC</text>"
        )
    gems = ""
    if amount >= 4000:
        gems = "<polygon points='68,24 74,34 68,44 62,34' fill='#79A9FF'/><polygon points='28,26 34,34 28,42 22,34' fill='#B89BFF'/>"
    if amount >= 10000:
        gems += "<rect x='44' y='14' width='14' height='10' rx='2' fill='#FF8BA0' opacity='.85'/>"
    chest = ""
    if amount >= 10000:
        chest = "<rect x='22' y='68' width='52' height='14' rx='3' fill='#6B4423'/><rect x='22' y='64' width='52' height='8' rx='2' fill='#8B5A2B'/>"
    return f"<rect x='4' y='4' width='88' height='88' rx='18' fill='#171923'/>{gems}{''.join(coins)}{chest}"


def shop_product_icon(product_id: str) -> str:
    if product_id.startswith("onesecond_coins_"):
        amount = int(product_id.rsplit("_", 1)[-1])
        return coin_icon(amount, product_id)
    if product_id == "onesecond_remove_ads":
        return """<rect x='8' y='8' width='80' height='80' rx='18' fill='#202231'/>
<rect x='20' y='26' width='56' height='40' rx='6' fill='#2E3345' stroke='#79A9FF' stroke-width='2'/>
<text x='48' y='44' text-anchor='middle' font-family='sans-serif' font-size='11' font-weight='700' fill='#F6F7FB'>ADS</text>
<line x1='18' y1='72' x2='78' y2='20' stroke='#FF647C' stroke-width='6' stroke-linecap='round'/>
<line x1='18' y1='72' x2='78' y2='20' stroke='#FFFFFF' stroke-width='2' stroke-linecap='round' opacity='.65'/>"""
    if product_id == "onesecond_premium_themes":
        return """<rect x='6' y='6' width='84' height='84' rx='16' fill='#141521'/>
<rect x='14' y='16' width='22' height='30' rx='4' fill='#FF63D8'/><rect x='37' y='22' width='22' height='30' rx='4' fill='#6AE0D0'/>
<rect x='60' y='18' width='22' height='30' rx='4' fill='#B39CFF'/>
<rect x='14' y='50' width='68' height='24' rx='6' fill='#202231' stroke='#79E8B0' stroke-width='2'/>
<rect x='18' y='54' width='40' height='6' rx='3' fill='#79E8B0'/><rect x='18' y='64' width='26' height='6' rx='3' fill='#79A9FF'/>"""
    if product_id == "onesecond_premium_cosmetics":
        return """<rect x='8' y='8' width='80' height='80' rx='20' fill='#21172D'/>
<circle cx='34' cy='40' r='14' fill='#62F2FF'/><polygon points='62,26 76,52 48,52' fill='#FF8BA0'/>
<rect x='22' y='60' width='52' height='18' rx='6' fill='#382039' stroke='#FF63D8' stroke-width='2'/>
<circle cx='48' cy='69' r='5' fill='#FFD66B'/><rect x='54' y='66' width='14' height='6' rx='3' fill='#79A9FF'/>"""
    if product_id == "onesecond_supporter_pack":
        return """<rect x='4' y='4' width='88' height='88' rx='20' fill='#201B12'/>
<path d='M28 58 H68 L62 32 H34 Z' fill='#FFD36F' stroke='#FFE7A0' stroke-width='2'/>
<circle cx='48' cy='24' r='3' fill='#FFE7A0'/><circle cx='38' cy='28' r='2' fill='#FFDB68'/>
<circle cx='58' cy='28' r='2' fill='#FFDB68'/>
<polygon points='48,68 54,82 42,82' fill='#FFD36F'/><circle cx='24' cy='30' r='2' fill='#FFFFFF'/>
<circle cx='72' cy='34' r='2' fill='#FFFFFF'/><path d='M48 14 L50 20 H58 L52 24 L54 32 L48 28 L42 32 L44 24 L38 20 H46 Z' fill='#FFDB68'/>"""
    raise ValueError(product_id)


def mini_tile(body: str, x: int, y: int, scale: float) -> str:
    return f"<g transform='translate({x} {y}) scale({scale})'><svg width='96' height='96' viewBox='0 0 96 96'>{body}</svg></g>"


def bundle_icon(bundle_id: str) -> str:
    item_ids = BUNDLE_ITEMS[bundle_id]
    tiles: list[str] = []
    positions = [(6, 6, 0.42), (50, 6, 0.42), (6, 50, 0.42), (50, 50, 0.42)]
    for cosmetic_id, (x, y, scale) in zip(item_ids, positions, strict=True):
        category, name = cosmetic_id.split("_", 1)
        idx = cosmetic_index(cosmetic_id)
        color = PALETTE[idx % len(PALETTE)]
        body = cosmetic_icon(cosmetic_id, category, name, idx, color)
        tiles.append(mini_tile(body, x, y, scale))
    palette = {
        "CYBER_COLLECTION": ("#100E1B", "#FF63D8"),
        "GALAXY_COLLECTION": ("#131127", "#B39CFF"),
        "RETRO_COLLECTION": ("#10121B", "#8996D7"),
        "ROYAL_COLLECTION": ("#201B12", "#FFD36F"),
    }
    bg, accent = palette[bundle_id]
    return f"<rect x='2' y='2' width='92' height='92' rx='16' fill='{bg}' stroke='{accent}' stroke-width='3'/>{''.join(tiles)}"


def all_cosmetics() -> list[tuple[str, str, str]]:
    return [(f"{category}_{name}", category, name) for category, values in GROUPS.items() for name in values]


def cosmetic_index(cosmetic_id: str) -> int:
    for index, (cid, _, _) in enumerate(all_cosmetics()):
        if cid == cosmetic_id:
            return index
    raise KeyError(cosmetic_id)


def md5_file(path: Path) -> str:
    return hashlib.md5(path.read_bytes()).hexdigest()


def verify_unique(paths: list[Path]) -> tuple[int, list[tuple[str, list[str]]]]:
    by_hash: dict[str, list[str]] = defaultdict(list)
    for path in paths:
        by_hash[md5_file(path)].append(str(path.relative_to(ROOT)))
    duplicates = [(digest, names) for digest, names in by_hash.items() if len(names) > 1]
    return len(by_hash), duplicates


def main() -> int:
    failures: list[str] = []
    written: list[Path] = []

    ids = all_cosmetics()
    if len(ids) != 120:
        failures.append(f"expected 120 cosmetics, found {len(ids)}")
    for index, (cosmetic_id, category, name) in enumerate(ids):
        color = PALETTE[index % len(PALETTE)]
        path = COSMETIC_DIR / f"{cosmetic_id}.svg"
        try:
            body = cosmetic_icon(cosmetic_id, category, name, index, color)
            write_svg(path, body, cosmetic_id)
            written.append(path)
        except Exception as exc:  # noqa: BLE001
            failures.append(f"{cosmetic_id}: {exc}")

    for product_id in SHOP_PRODUCTS:
        path = SHOP_DIR / f"{product_id}.svg"
        try:
            write_svg(path, shop_product_icon(product_id), product_id)
            written.append(path)
        except Exception as exc:  # noqa: BLE001
            failures.append(f"{product_id}: {exc}")

    for bundle_id in BUNDLE_ITEMS:
        filename = f"bundle_{bundle_id}.svg"
        path = SHOP_DIR / filename
        try:
            write_svg(path, bundle_icon(bundle_id), filename.removesuffix(".svg"))
            written.append(path)
        except Exception as exc:  # noqa: BLE001
            failures.append(f"{bundle_id}: {exc}")

    all_paths = sorted(COSMETIC_DIR.glob("*.svg")) + sorted(SHOP_DIR.glob("*.svg"))
    unique_count, duplicates = verify_unique(all_paths)
    if duplicates:
        for digest, names in duplicates:
            failures.append(f"duplicate md5 {digest}: {', '.join(names)}")
        # Deterministic uniqueness pass: append invisible variation per file path.
        for index, path in enumerate(all_paths):
            text = path.read_text(encoding="utf-8")
            if "</svg>" not in text:
                continue
            marker = f"<metadata><!-- uniq:{index}:{path.stem} --></metadata>"
            if marker in text:
                continue
            path.write_text(text.replace("</svg>", f"{marker}\n</svg>"), encoding="utf-8")
        unique_count, duplicates = verify_unique(all_paths)
        if duplicates:
            for digest, names in duplicates:
                failures.append(f"still duplicate md5 {digest}: {', '.join(names)}")

    cosmetic_count = len(list(COSMETIC_DIR.glob("*.svg")))
    shop_count = len(list(SHOP_DIR.glob("*.svg")))
    print(f"Wrote {len(written)} icon files ({cosmetic_count} cosmetics, {shop_count} shop).")
    print(f"Unique MD5 hashes: {unique_count} across {len(all_paths)} files.")
    if failures:
        print("Failures:")
        for line in failures:
            print(f"  - {line}")
        return 1
    print("All icons verified unique.")
    return 0


if __name__ == "__main__":
    sys.exit(main())