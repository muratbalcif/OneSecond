"""Cuts the vertical ads (1080x1920, 60 fps) from tests/promo_capture.gd footage.

python3 tools/promo_video.py <folder with tr.avi/tr.json/en.avi/en.json/wordmark.png> <output folder>
Footage has to come from seed 11 with 26 one second rounds: rounds are picked by game and number below.
"""
import json
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = "/System/Library/Fonts/Supplemental/Arial Black.ttf"
FPS = 60
SIZE = (1080, 1920)
CROP_TOP, CROP_HEIGHT = 170, 1740  # leaves out the pause and help buttons
GAME = (800, 1290)
GAME_AT = (140, 330)  # keeps clear of the app buttons TikTok and Reels draw at the top and bottom
END_SECONDS = 2.6

TEXT = {
    "tr": {"second": "Sadece 1 saniyen var", "mistake": "Tek hata, oyun biter", "arrow": "Farklı oku bulabilir misin?",
           "rounds": "Her tur yeni bir oyun", "last": "Kaç tur dayanırsın?", "beat": "25 tur.\nGeçebilir misin?",
           "end": "Ücretsiz indir", "stores": "App Store  •  Google Play"},
    "en": {"second": "You get just 1 second", "mistake": "One mistake and it's over", "arrow": "Can you spot the odd arrow?",
           "rounds": "Every round is a new game", "last": "How many can you survive?", "beat": "25 rounds.\nCan you beat it?",
           "end": "Download free", "stores": "App Store  •  Google Play"},
}
# (caption, round number, frames before the round starts, frames after it ends, frames to hold the first picture)
BODY = [("rounds", 20, 6, 14, 0), ("rounds", 21, 10, 14, 0), ("rounds", 22, 6, 12, 0), ("rounds", 23, 6, 14, 0),
        ("rounds", 24, 6, 12, 0), ("rounds", 25, 6, 14, 0)]
LOSS = ("last", 26, 30, 26, 0)
ADS = {
    "1_one_second": [("second", 18, 30, 14, 0), ("second", 19, 4, 14, 0), *BODY, LOSS],
    "2_one_mistake": [("mistake", 26, 34, 40, 0), *BODY],
    "3_odd_arrow": [("arrow", 16, 24, 20, 60), *BODY, LOSS],
}


def background() -> Image.Image:
    img = Image.new("RGB", SIZE, "#0B0D1C")
    glow = Image.new("RGB", SIZE, "#0B0D1C")
    draw = ImageDraw.Draw(glow)
    draw.ellipse((-400, -500, 900, 600), fill="#4A2A9C")
    draw.ellipse((400, 1400, 1500, 2300), fill="#0E5A7A")
    return Image.blend(img, glow.filter(ImageFilter.GaussianBlur(220)), 0.85)


def caption(draw: ImageDraw.ImageDraw, text: str, center: tuple[int, int], size: int, fill: str = "white") -> None:
    font = ImageFont.truetype(FONT, size)
    words, lines = text.split(), text.split("\n")
    if len(lines) == 1 and draw.textlength(text, font=font) > 940:  # two lines of similar length
        cut = min(range(1, len(words)), key=lambda i: abs(
            draw.textlength(" ".join(words[:i]), font=font) - draw.textlength(" ".join(words[i:]), font=font)))
        lines = [" ".join(words[:cut]), " ".join(words[cut:])]
    for row, line in enumerate(lines):
        y = center[1] + (row - (len(lines) - 1) / 2) * size * 1.12
        draw.text((center[0], y), line, font=font, fill=fill, anchor="mm", stroke_width=3, stroke_fill="#0B0D1C")


def frame_layer(text: str, logo: Image.Image) -> Image.Image:
    """Everything around the game picture; the game shows through a rounded hole."""
    img = background().convert("RGBA")
    box = (*GAME_AT, GAME_AT[0] + GAME[0], GAME_AT[1] + GAME[1])
    hole = Image.new("L", SIZE, 255)
    ImageDraw.Draw(hole).rounded_rectangle(box, 44, fill=0)
    img.putalpha(hole)
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle((box[0] - 4, box[1] - 4, box[2] + 4, box[3] + 4), 48, outline="#7C5CFF", width=6)
    caption(draw, text, (540, 205), 74)
    small = logo.resize((360, round(360 * logo.height / logo.width)), Image.LANCZOS)
    img.alpha_composite(small, (360, 1740 - small.height // 2))
    return img


def end_card(text: dict[str, str], logo: Image.Image) -> Image.Image:
    img = background().convert("RGBA")
    big = logo.resize((860, round(860 * logo.height / logo.width)), Image.LANCZOS)
    img.alpha_composite(big, (110, 700 - big.height // 2))
    draw = ImageDraw.Draw(img)
    draw.rounded_rectangle((190, 1010, 890, 1170), 80, fill="#5BF0B0")
    draw.text((540, 1090), text["end"], font=ImageFont.truetype(FONT, 66), fill="#0B0D1C", anchor="mm")
    draw.text((540, 1250), text["stores"], font=ImageFont.truetype(FONT, 42), fill="white", anchor="mm")
    return img


def cut(name: str, shots: list, lang: str, footage: Path, out: Path) -> None:
    events = json.loads((footage / f"{lang}.json").read_text())["events"]
    starts = [e["frame"] for e in events if e["kind"] == "start"]
    ends = [e["frame"] for e in events if e["kind"] == "end"]
    logo = Image.open(footage / "wordmark.png").convert("RGBA")
    logo = logo.crop(logo.getbbox())
    # The result page after the last round closes every ad.
    cuts = [(key, starts[n - 1] - before, ends[n - 1] + after, hold) for key, n, before, after, hold in shots]
    cuts.append(("beat", ends[-1] + 45, ends[-1] + 145, 0))
    keys = list(dict.fromkeys(c[0] for c in cuts))
    inputs = ["-i", str(footage / f"{lang}.avi")]
    for key in keys:
        path = footage / f"layer_{lang}_{key}.png"
        frame_layer(TEXT[lang][key], logo).save(path)
        inputs += ["-loop", "1", "-framerate", str(FPS), "-i", str(path)]
    end = footage / f"end_{lang}.png"
    end_card(TEXT[lang], logo).save(end)
    inputs += ["-loop", "1", "-framerate", str(FPS), "-t", str(END_SECONDS), "-i", str(end)]
    inputs += ["-i", str(ROOT / "assets/audio/music/gameplay.ogg")]
    graph, joined, spans, clock = [], "", {}, 0.0
    for i, (key, first, last, hold) in enumerate(cuts):
        length = (last - first + hold) / FPS
        spans.setdefault(key, []).append((clock, clock + length))
        clock += length
        graph.append(f"[0:v]trim=start_frame={first}:end_frame={last},setpts=PTS-STARTPTS,"
                     f"tpad=start={hold}:start_mode=clone[v{i}]")
        graph.append(f"[0:a]atrim={first / FPS}:{last / FPS},asetpts=PTS-STARTPTS,adelay={round(hold * 1000 / FPS)}:all=1,"
                     f"afade=t=in:d=0.01,apad=whole_dur={length},atrim=0:{length}[a{i}]")
        joined += f"[v{i}][a{i}]"
    graph.append(f"{joined}concat=n={len(cuts)}:v=1:a=1[raw][fx]")
    graph.append(f"[raw]crop=1080:{CROP_HEIGHT}:0:{CROP_TOP},scale={GAME[0]}:{GAME[1]}:flags=lanczos,"
                 f"pad=1080:1920:{GAME_AT[0]}:{GAME_AT[1]},format=yuv420p[s0]")
    for i, key in enumerate(keys):
        when = "+".join(f"gte(t,{a:.4f})*lt(t,{b:.4f})" for a, b in spans[key])
        graph.append(f"[s{i}][{i + 1}:v]overlay=shortest=1:enable='{when}'[s{i + 1}]")
    total = clock + END_SECONDS
    last = len(keys)
    graph.append(f"[{last + 1}:v]fps={FPS},format=yuv420p,setsar=1[card]")
    graph.append(f"[s{last}]setsar=1,fps={FPS}[game];[game][card]concat=n=2:v=1[video]")
    graph.append(f"[{last + 2}:a]aloop=-1:2e9,atrim=0:{total},volume=0.55,afade=t=out:st={total - 0.8}:d=0.8[music]")
    graph.append(f"[fx]apad=whole_dur={total}[fx2];[fx2][music]amix=2:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11,"
                 "aresample=48000[audio]")
    target = out / f"reflex_rush_{name}_{lang}.mp4"
    subprocess.run(["ffmpeg", "-v", "error", "-y", *inputs, "-filter_complex", ";".join(graph), "-map", "[video]",
                    "-map", "[audio]", "-t", f"{total:.3f}", "-c:v", "libx264", "-crf", "17", "-preset", "slow",
                    "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", str(target)], check=True)
    print(f"{target.name} {total:.1f}s")


if __name__ == "__main__":
    source, destination = Path(sys.argv[1]), Path(sys.argv[2])
    destination.mkdir(parents=True, exist_ok=True)
    for language in TEXT:
        for ad, ad_shots in ADS.items():
            cut(ad, ad_shots, language, source, destination)
