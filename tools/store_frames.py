#!/usr/bin/env python3
"""App Store marketing frames: headline over a neon gradient with the raw screenshot inside a phone frame.

Usage: python3 tools/store_frames.py   (reads docs/store/appstore_<lang>/, writes docs/store/appstore_<lang>_framed/)
Raw shots come from tests/store_capture.gd. Output is 1290x2796 RGB (6.9" iPhone), plus the wide creative assets
in docs/store/appstore_<lang>_creative/ (product page header, search results, universal).
"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

W, H = 1290, 2796
ROOT = Path(__file__).resolve().parent.parent / "docs" / "store"
FONT = "/System/Library/Fonts/Supplemental/Arial Black.ttf"
SUB_FONT = "/System/Library/Fonts/Supplemental/Arial Bold.ttf"
# file stem -> (headline, subline, accent) per language
CAPTIONS = {
    "tr": {
        "01_home": ("Refleksini Test Et", "Saniyelik mini oyunlarla hızlı eğlence", (64, 240, 200)),
        "02_gameplay": ("Her Saniye Önemli", "Dokun, seç, eşleştir — hızlı ol", (255, 90, 190)),
        "03_modes": ("Farklı Oyun Modları", "Klasik, Hayatta Kalma, Maraton ve fazlası", (120, 170, 255)),
        "04_arena": ("Arenada Yarış", "Dereceli maçlar, düellolar ve sıralamalar", (255, 200, 70)),
        "05_ai_battle": ("Yapay Zekâya Meydan Oku", "5 zorluk seviyesi, çevrimdışı oyna", (64, 240, 200)),
        "06_missions": ("Görevleri Tamamla", "Günlük ve haftalık hedeflerle seviye atla", (190, 120, 255)),
        "07_customize": ("Tarzını Yansıt", "Temalar, şekiller, efektler ve avatarlar", (255, 90, 190)),
    },
    "en": {
        "01_home": ("Test Your Reflexes", "Fast fun with one-second mini games", (64, 240, 200)),
        "02_gameplay": ("Every Second Counts", "Tap, pick, match — be quick", (255, 90, 190)),
        "03_modes": ("Many Game Modes", "Classic, Survival, Marathon and more", (120, 170, 255)),
        "04_arena": ("Compete in the Arena", "Ranked matches, duels and leaderboards", (255, 200, 70)),
        "05_ai_battle": ("Challenge the AI", "5 difficulty levels, play offline", (64, 240, 200)),
        "06_missions": ("Complete Missions", "Level up with daily and weekly goals", (190, 120, 255)),
        "07_customize": ("Show Your Style", "Themes, shapes, effects and avatars", (255, 90, 190)),
    },
}


def background(accent: tuple[int, int, int]) -> Image.Image:
    top, bottom = (38, 16, 92), (10, 8, 34)
    img = Image.new("RGB", (W, H))
    draw = ImageDraw.Draw(img)
    for y in range(H):
        t = y / H
        draw.line([(0, y), (W, y)], fill=tuple(int(top[i] * (1 - t) + bottom[i] * t) for i in range(3)))
    glow = Image.new("RGB", (W, H), (0, 0, 0))
    ImageDraw.Draw(glow).ellipse([-200, 380, W + 200, 1900], fill=tuple(c // 3 for c in accent))
    return ImageChops.add(img, glow.filter(ImageFilter.GaussianBlur(220)))


def fit_text(draw: ImageDraw.ImageDraw, text: str, path: str, size: int, max_width: int) -> ImageFont.FreeTypeFont:
    while size > 40:
        font = ImageFont.truetype(path, size)
        if draw.textlength(text, font=font) <= max_width:
            return font
        size -= 4
    return ImageFont.truetype(path, size)


def frame(shot: Image.Image, headline: str, sub: str, accent: tuple[int, int, int]) -> Image.Image:
    img = background(accent)
    draw = ImageDraw.Draw(img)
    head_font = fit_text(draw, headline, FONT, 116, W - 140)
    draw.text((W / 2, 250), headline, font=head_font, fill=(255, 255, 255), anchor="mm")
    sub_font = fit_text(draw, sub, SUB_FONT, 58, W - 160)
    draw.text((W / 2, 380), sub, font=sub_font, fill=accent, anchor="mm")

    # Phone: screen keeps the shot's 1290:2796 ratio, inside a dark bezel (no dynamic island: it would cover screen titles).
    screen_w = 960
    screen_h = round(screen_w * shot.height / shot.width)
    bezel = 34
    x = (W - screen_w) // 2
    y = 520
    radius = 120
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).rounded_rectangle([x - bezel, y - bezel, x + screen_w + bezel, y + screen_h + bezel], radius + bezel, fill=200)
    img.paste(Image.new("RGB", (W, H), accent), (0, 0), glow.filter(ImageFilter.GaussianBlur(60)))
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle([x - bezel, y - bezel, x + screen_w + bezel, y + screen_h + bezel], radius + bezel, fill=(18, 18, 26),
                           outline=(90, 90, 110), width=6)
    mask = Image.new("L", (screen_w, screen_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, screen_w, screen_h], radius, fill=255)
    img.paste(shot.resize((screen_w, screen_h), Image.LANCZOS), (x, y), mask)
    return img


TAGLINE = {"tr": "Hızlı Refleks Oyunları", "en": "Fast Reflex Games"}
CYAN, PINK, PURPLE = (60, 242, 255), (255, 61, 203), (150, 90, 255)


def stage(w: int, h: int) -> Image.Image:
    """The game's neon arena backdrop: purple gradient, spotlight beams and a soft centre glow."""
    strip = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / h
        strip.putpixel((0, y), tuple(int(a * (1 - t) + b * t) for a, b in zip((52, 24, 118), (10, 8, 34))))
    small = (w // 4, h // 4)
    light = Image.new("RGB", small)
    draw = ImageDraw.Draw(light)
    sw, sh = small
    for x0, x1, color in ((0.02, 0.34, PURPLE), (0.98, 0.66, (70, 110, 255)), (0.2, 0.1, (90, 50, 190)), (0.8, 0.9, (60, 60, 190))):
        beam = Image.new("RGB", small)
        ImageDraw.Draw(beam).polygon([(x0 * sw - 12, 0), (x0 * sw + 12, 0), (x1 * sw + sw * 0.07, sh), (x1 * sw - sw * 0.07, sh)],
                                     fill=tuple(c // 3 for c in color))
        light = ImageChops.add(light, beam.filter(ImageFilter.GaussianBlur(14)))
    glow = Image.new("RGB", small)
    ImageDraw.Draw(glow).ellipse([sw * 0.22, sh * 0.15, sw * 0.78, sh * 0.95], fill=(50, 22, 84))
    light = ImageChops.add(light, glow.filter(ImageFilter.GaussianBlur(sw // 10)))
    return ImageChops.add(strip.resize((w, h)), light.resize((w, h), Image.BICUBIC))


def phone(img: Image.Image, shot: Image.Image, cx: int, y: int, screen_w: int, accent: tuple[int, int, int]) -> None:
    screen_h = round(screen_w * shot.height / shot.width)
    bezel, radius, x = screen_w // 28, screen_w // 8, cx - screen_w // 2
    box = [x - bezel, y - bezel, x + screen_w + bezel, y + screen_h + bezel]
    glow = Image.new("L", img.size, 0)
    ImageDraw.Draw(glow).rounded_rectangle(box, radius + bezel, fill=190)
    img.paste(Image.new("RGB", img.size, accent), (0, 0), glow.filter(ImageFilter.GaussianBlur(70)))
    ImageDraw.Draw(img).rounded_rectangle(box, radius + bezel, fill=(18, 18, 26), outline=(90, 90, 110), width=8)
    mask = Image.new("L", (screen_w, screen_h), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, screen_w, screen_h], radius, fill=255)
    img.paste(shot.resize((screen_w, screen_h), Image.LANCZOS), (x, y), mask)


def logo(img: Image.Image, mark: Image.Image, cx: int, cy: int, width: int) -> None:
    mark = mark.resize((width, round(width * mark.height / mark.width)), Image.LANCZOS)
    img.paste(mark, (cx - mark.width // 2, cy - mark.height // 2), mark)


def glow_shape(img: Image.Image, kind: str, cx: int, cy: int, r: int, color: tuple[int, int, int]) -> None:
    """A minigame target (circle, square, swipe arrow) with a neon halo."""
    mask = Image.new("L", img.size, 0)
    draw = ImageDraw.Draw(mask)
    if kind == "circle":
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
    elif kind == "square":
        draw.rounded_rectangle([cx - r, cy - r, cx + r, cy + r], r // 5, fill=255)
    else:
        draw.polygon([(cx, cy - r), (cx + r, cy), (cx + r * 0.42, cy), (cx + r * 0.42, cy + r), (cx - r * 0.42, cy + r),
                      (cx - r * 0.42, cy), (cx - r, cy)], fill=255)
    fill = Image.new("RGB", img.size, color)
    img.paste(fill, (0, 0), mask.filter(ImageFilter.GaussianBlur(r // 3)).point(lambda v: v * 6 // 10))
    img.paste(fill, (0, 0), mask.filter(ImageFilter.GaussianBlur(2)))


def creative(lang: str) -> None:
    source, target = ROOT / f"appstore_{lang}", ROOT / f"appstore_{lang}_creative"
    target.mkdir(exist_ok=True)
    mark = Image.open(source / "wordmark.png").convert("RGBA")
    plays = [Image.open(source / f"play_{i}.png").convert("RGB") for i in (1, 2, 3)]
    white = (255, 255, 255)

    # Product page header: one idea, the brand. Everything essential sits in the middle half.
    w, h = 3840, 1646
    img = stage(w, h)
    for kind, x, y, r, color in (("circle", 420, 480, 150, (255, 95, 125)), ("square", 760, 1180, 130, (120, 165, 255)),
                                 ("arrow", 3420, 500, 170, (120, 232, 175)), ("circle", 3080, 1190, 140, (255, 220, 100))):
        glow_shape(img, kind, x, y, r, color)
    logo(img, mark, w // 2, 730, 1750)
    ImageDraw.Draw(img).text((w / 2, 1290), TAGLINE[lang], font=ImageFont.truetype(FONT, 120), fill=white, anchor="mm")
    img.save(target / "header_3840x1646.png")

    # Search results: say what it is, then show real gameplay.
    w, h = 3840, 2560
    img = stage(w, h)
    ImageDraw.Draw(img).text((w / 2, 290), TAGLINE[lang], font=ImageFont.truetype(FONT, 210), fill=white, anchor="mm")
    phone(img, plays[1], w // 2 - 1010, 640, 780, CYAN)
    phone(img, plays[2], w // 2 + 1010, 640, 780, PURPLE)
    phone(img, plays[0], w // 2, 540, 890, PINK)
    img.save(target / "search_3840x2560.png")

    # Universal: survives a centre crop to both 3840:1646 and 3:2 (inner 4425x2248 box).
    w, h = 5244, 2950
    img = stage(w, h)
    logo(img, mark, 1500, 1330, 1900)
    ImageDraw.Draw(img).text((1500, 1960), TAGLINE[lang], font=ImageFont.truetype(FONT, 124), fill=white, anchor="mm")
    phone(img, plays[0], 3120, 500, 900, PINK)
    phone(img, plays[1], 4220, 500, 900, CYAN)
    img.save(target / "universal_5244x2950.png")
    print("wrote", target)


def main() -> None:
    for lang in CAPTIONS:
        creative(lang)
    for lang, captions in CAPTIONS.items():
        source = ROOT / f"appstore_{lang}"
        target = ROOT / f"appstore_{lang}_framed"
        target.mkdir(exist_ok=True)
        for stem, (headline, sub, accent) in captions.items():
            shot = Image.open(source / f"{stem}.png").convert("RGB")
            out = frame(shot, headline, sub, accent)
            assert out.size == (W, H)
            out.save(target / f"{stem}.png")
        print("wrote", target)


if __name__ == "__main__":
    main()
