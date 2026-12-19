"""Fast, beat-synced vertical ads (1080x1920, 60 fps): real gameplay in a phone with zoom hits and flashes.

python3 tools/promo_arcade.py <footage folder> <output folder>
Footage comes from tests/promo_capture.gd, per language <l> = tr, en:
  <l>         1000 11 26
  <l>_memory  2000 5 19 color_choice,odd_shape,memory_grid,tap_target,largest_shape
  <l>_bar     1000 5 24 color_choice,odd_shape,stop_the_bar,dodge_obstacle,tap_target,moving_target
The beat is synthesized here and the hits are the game's own sounds, so nothing needs a licence.
"""
import json
import math
import random
import subprocess
import sys
import wave
from array import array
from concurrent.futures import ProcessPoolExecutor
from functools import cache
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = "/System/Library/Fonts/Supplemental/Arial Black.ttf"
FPS, RATE, W, H = 60, 48000, 1080, 1920
BEAT = 24  # frames: 150 BPM
SCREEN = (756, 1344)
BEZEL = 20
CENTER = (540, 1040)
END_BEATS = 7
INK = "#0B0D1C"
PURPLE, CYAN, GREEN, PINK, GOLD, RED = "#7C3CFF", "#12A8E0", "#17C98A", "#F0359B", "#F59E1B", "#F0284A"

# (footage, round, beats, caption, colour[, frames shown before the round starts])
ADS = {
    "4_speed_up": [
        ("", 18, 4, "second", PURPLE), ("", 20, 4, "second", CYAN), ("", 16, 3, "second", PINK),
        ("", 22, 3, "keep", GREEN), ("", 24, 3, "keep", GOLD), ("", 23, 2, "keep", PURPLE), ("", 25, 3, "keep", CYAN),
        ("", 17, 2, "last", PINK), ("", 14, 2, "last", GREEN), ("", 15, 2, "last", GOLD), ("", 13, 1, "last", PURPLE),
        ("", 10, 1, "last", CYAN), ("", 9, 1, "last", PINK), ("", 7, 1, "last", GOLD)],
    "5_mini_games": [
        ("", 7, 4, "color", PINK), ("_memory", 16, 5, "memory", CYAN, 40), ("_bar", 22, 4, "timing", GOLD, 45),
        ("", 20, 4, "dodge", GREEN), ("", 25, 3, "rounds", PURPLE), ("", 22, 2, "rounds", CYAN),
        ("", 24, 2, "rounds", PINK), ("", 21, 2, "rounds", GOLD), ("", 16, 2, "rounds", GREEN), ("", 23, 2, "rounds", PURPLE)],
    "6_miss_restart": [
        ("", 25, 3, "wrong", PURPLE), ("", 26, 6, "wrong", PURPLE),
        ("", 1, 3, "again", CYAN), ("", 2, 3, "again", GREEN), ("", 3, 2, "streak", GOLD), ("", 4, 2, "streak", PURPLE),
        ("", 5, 2, "streak", PINK), ("", 6, 2, "streak", CYAN), ("", 7, 2, "streak", GREEN), ("", 8, 1, "streak", GOLD),
        ("", 9, 1, "streak", PURPLE), ("", 10, 1, "streak", PINK), ("", 11, 1, "streak", CYAN)],
}
TEXT = {
    "tr": {"second": "SADECE\n1 SANİYEN VAR", "keep": "YETİŞEBİLİR\nMİSİN?", "last": "KAÇ TUR\nDAYANIRSIN?",
           "color": "RENK", "memory": "HAFIZA", "timing": "ZAMANLAMA", "dodge": "KAÇIŞ", "rounds": "HER TUR\nYENİ BİR OYUN",
           "wrong": "TEK YANLIŞ\nDOKUNUŞ...", "miss": "YANDIN!", "again": "HEMEN\nTEKRAR DENE", "streak": "SERİYİ\nBÜYÜT",
           "end": "ÜCRETSİZ İNDİR"},
    "en": {"second": "YOU GET JUST\n1 SECOND", "keep": "CAN YOU\nKEEP UP?", "last": "HOW LONG CAN\nYOU SURVIVE?",
           "color": "COLOR", "memory": "MEMORY", "timing": "TIMING", "dodge": "DODGE", "rounds": "EVERY ROUND\nIS A NEW GAME",
           "wrong": "ONE WRONG\nTAP...", "miss": "GAME OVER!", "again": "JUMP RIGHT\nBACK IN", "streak": "BUILD YOUR\nSTREAK",
           "end": "DOWNLOAD FREE"},
}


def plan(shots: list, lang: str, footage: Path) -> list[dict]:
    """One entry per output frame: which source picture, how long since the cut and since the tap."""
    frames = []
    for number, (run, round_number, beats, key, tint, *lead) in enumerate(shots):
        events = json.loads((footage / f"{lang}{run}.json").read_text())["events"]
        start = [e for e in events if e["kind"] == "start"][round_number - 1]["frame"]
        end = [e for e in events if e["kind"] == "end"][round_number - 1]
        hit, miss, length = end["frame"], not end["success"], beats * BEAT
        # The tap lands on a beat and the footage before it is sped up to fit.
        tap = length // 2 if miss else (length * 2 // 3 if beats < 3 else length - BEAT)
        first = start - (lead[0] if lead else 8)
        speed = max(1.0, (hit - first) / tap)
        for f in range(length):
            source = hit + (f - tap) * speed if f < tap else hit + (f - tap)
            late = miss and f >= tap
            if late:
                source = hit + min(f - tap, 26)
            frames.append({"source": (lang + run, round(source)), "cut": f, "hit": f - tap, "miss": miss, "shot": number,
                           "key": "miss" if late else key, "tint": RED if late else tint})
    previous, age = None, 0
    for frame in frames:
        age = age + 1 if frame["key"] == previous else 0
        previous, frame["age"] = frame["key"], age
    return frames


@cache
def backdrop(tint: str) -> Image.Image:
    glow = Image.new("RGB", (W // 4, H // 4), INK)
    draw = ImageDraw.Draw(glow)
    draw.ellipse((-60, -90, 250, 190), fill=tint)
    draw.ellipse((60, 310, 350, 560), fill=tint)
    return Image.blend(Image.new("RGB", (W, H), INK), glow.filter(ImageFilter.GaussianBlur(45)).resize((W, H)), 0.8)


@cache
def phone_mask() -> Image.Image:
    mask = Image.new("L", (SCREEN[0] + BEZEL * 2, SCREEN[1] + BEZEL * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, mask.width - 1, mask.height - 1), 92, fill=255)
    return mask


@cache
def screen_mask() -> Image.Image:
    mask = Image.new("L", SCREEN, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SCREEN[0] - 1, SCREEN[1] - 1), 74, fill=255)
    return mask


@cache
def caption(text: str, fill: str) -> Image.Image:
    lines = text.split("\n")
    size = 150
    probe = ImageDraw.Draw(Image.new("L", (1, 1)))
    while max(probe.textlength(line, font=ImageFont.truetype(FONT, size)) for line in lines) > 930 or size * len(lines) > 215:
        size -= 2
    img = Image.new("RGBA", (W, 330), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    for row, line in enumerate(lines):
        draw.text((W / 2, 165 + (row - (len(lines) - 1) / 2) * size * 1.08), line, font=ImageFont.truetype(FONT, size),
                  fill=fill if row == len(lines) - 1 else "white", anchor="mm", stroke_width=9, stroke_fill=INK)
    return img


def place(canvas: Image.Image, img: Image.Image, mask: Image.Image, center: tuple[float, float], scale: float,
          degrees: float = 0.0) -> None:
    """Pastes img scaled and turned around its centre, with sub-pixel movement."""
    c, s = math.cos(math.radians(degrees)) / scale, math.sin(math.radians(degrees)) / scale
    cx, cy = img.width / 2, img.height / 2
    matrix = (c, s, cx - c * center[0] - s * center[1], -s, c, cy + s * center[0] - c * center[1])
    canvas.paste(img.transform((W, H), Image.AFFINE, matrix, Image.BICUBIC), (0, 0),
                 mask.transform((W, H), Image.AFFINE, matrix, Image.BICUBIC))


def streaks(canvas: Image.Image, frame: int, tint: str) -> None:
    layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    rng = random.Random(3)
    for _ in range(26):
        x, speed, length = rng.randrange(W), rng.uniform(28, 60), rng.randrange(120, 420)
        y = (rng.randrange(H + 500) + frame * speed) % (H + 500) - 450
        draw.line((x, y, x, y + length), fill=tint if rng.random() < 0.6 else "white", width=rng.randrange(3, 8))
    layer.putalpha(layer.getchannel("A").point(lambda a: a * 90 // 255))
    canvas.paste(layer, (0, 0), layer)


def game_frame(info: dict, index: int, footage: Path) -> Image.Image:
    canvas = backdrop(info["tint"]).copy()
    streaks(canvas, index, info["tint"])
    cut, hit, miss = info["cut"], info["hit"], info["miss"]
    punch = math.exp(-hit / 6) if hit >= 0 else 0.0
    side = -1 if info["shot"] % 2 else 1
    arrive = math.exp(-cut / 3.0) if index >= BEAT else 0.0  # the first picture is clean, it is also the thumbnail
    beat = math.exp(-(index % BEAT) / 5)
    x = CENTER[0] + side * 420 * arrive
    y = CENTER[1]
    if miss and 0 <= hit < 30:
        shake = 34 * (1 - hit / 30)
        x += shake * math.sin(hit * 2.3)
        y += shake * math.cos(hit * 2.9)
    device = Image.new("RGB", phone_mask().size, "#05060D")
    ImageDraw.Draw(device).rounded_rectangle((3, 3, device.width - 4, device.height - 4), 90, outline="#8E96B8", width=5)
    run, number = info["source"]
    screen = Image.open(footage / "frames" / run / f"{number:05d}.jpg")
    device.paste(screen, (BEZEL, BEZEL), screen_mask())
    place(canvas, device, phone_mask(), (x, y), 1 + 0.015 * beat + 0.09 * punch + 0.10 * arrive,
          side * (1.6 + 7 * arrive) * (0.4 if miss else 1))
    # Full-screen flashes stay soft and under three a second, for photosensitive viewers.
    if miss and hit >= 0:
        canvas = Image.blend(canvas, Image.new("RGB", (W, H), RED), 0.62 * math.exp(-hit / 9))
    elif hit >= 0 and punch > 0.05:
        canvas = Image.blend(canvas, Image.new("RGB", (W, H), info["tint"]), 0.20 * punch)
    words = caption(TEXT[info["lang"]][info["key"]], "white" if info["key"] == "miss" else "#FFE04A")
    place(canvas, words.convert("RGB"), words.getchannel("A"), (540, 200), 1 + 0.30 * math.exp(-info["age"] / 3.5) * (index >= BEAT))
    return canvas


def end_frame(f: int, index: int, lang: str, logo: Image.Image) -> Image.Image:
    canvas = backdrop(PURPLE).copy()
    streaks(canvas, index, CYAN)
    pop = 1 + 0.5 * math.exp(-f / 5) + 0.02 * math.exp(-(f % BEAT) / 6)
    place(canvas, logo.convert("RGB"), logo.getchannel("A"), (540, 760), pop)
    button = Image.new("RGBA", (860, 180), (0, 0, 0, 0))
    draw = ImageDraw.Draw(button)
    draw.rounded_rectangle((4, 4, 855, 175), 86, fill="#5BF0B0")
    draw.text((430, 88), TEXT[lang]["end"], font=ImageFont.truetype(FONT, 68), fill=INK, anchor="mm")
    place(canvas, button.convert("RGB"), button.getchannel("A"), (540, 1160), 1 + 0.06 * math.exp(-(f % (2 * BEAT)) / 8))
    ImageDraw.Draw(canvas).text((540, 1330), "App Store  •  Google Play", font=ImageFont.truetype(FONT, 46), fill="white", anchor="mm")
    return Image.blend(canvas, Image.new("RGB", (W, H), "white"), 0.35 * math.exp(-f / 5))


def sample(name: str) -> array:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(ROOT / f"assets/audio/sfx/{name}.wav"), "-ac", "1", "-ar",
                          str(RATE), "-f", "s16le", "-"], check=True, capture_output=True).stdout
    return array("h", raw)


def soundtrack(frames: list[dict], total: int, path: Path) -> None:
    step = RATE // FPS
    mix = [0.0] * ((total + 60) * step)
    noise = random.Random(1)

    def add(frame: float, seconds: float, voice) -> None:
        at = int(frame * step)
        for i in range(min(int(seconds * RATE), len(mix) - at)):
            mix[at + i] += voice(i / RATE)

    def effect(frame: int, name: str, gain: float) -> None:
        for i, value in enumerate(sample(name)):
            if frame * step + i < len(mix):
                mix[frame * step + i] += value / 32768 * gain

    taps = [(i, f) for i, f in enumerate(frames) if f["hit"] == 0]
    missed = next((i for i, f in taps if f["miss"]), -1)
    silent = range(missed, missed + 2 * BEAT) if missed >= 0 else range(0)  # the beat drops out after the miss
    roots = [55.0, 55.0, 65.41, 49.0]
    for n in range(total // BEAT):
        at = n * BEAT
        if at in silent or at > total - 2 * BEAT:
            continue
        add(at, 0.22, lambda t: 0.75 * math.sin(2 * math.pi * (48 * t + 5.5 * (1 - math.exp(-t * 28)))) * math.exp(-t * 14))
        if n % 2:
            add(at, 0.16, lambda t: 0.26 * noise.uniform(-1, 1) * math.exp(-t * 26))
        add(at + BEAT / 2, 0.05, lambda t: 0.14 * noise.uniform(-1, 1) * math.exp(-t * 80))
        root = roots[n // 4 % 4]
        for half in (0, 0.5):
            for note, gain in ((root * 2, 0.16), (root * (8 if half else 6), 0.05)):
                add(at + half * BEAT, 0.17, lambda t: gain * (1 if math.sin(2 * math.pi * note * t) > 0 else -1)
                    * math.exp(-t * 11) * min(1, t * 400))
    for i, frame in taps:
        effect(i, "round_failure" if frame["miss"] else "round_success", 1.6 if frame["miss"] else 0.75)
    effect(len(frames), "combo_large", 1.0)
    peak = max(map(abs, mix))
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(array("h", (int(v / peak * 30000) for v in mix)).tobytes())


def render(name: str, lang: str, footage: Path, out: Path) -> str:
    frames = plan(ADS[name], lang, footage)
    total = len(frames) + END_BEATS * BEAT
    logo = Image.open(footage / "wordmark.png").convert("RGBA")
    logo = logo.crop(logo.getbbox())
    logo = logo.resize((840, round(840 * logo.height / logo.width)), Image.LANCZOS)
    sound = footage / f"{name}_{lang}.wav"
    soundtrack(frames, total, sound)
    target = out / f"reflex_rush_{name}_{lang}.mp4"
    encoder = subprocess.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-r",
                                str(FPS), "-i", "-", "-i", str(sound), "-af", f"volume=4dB,alimiter=limit=0.75:level=0,afade=t=out:st={total / FPS - 0.5}:d=0.5",
                                "-t", str(total / FPS), "-c:v", "libx264", "-crf", "18", "-preset", "medium", "-pix_fmt", "yuv420p",
                                "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-movflags", "+faststart", str(target)], stdin=subprocess.PIPE)
    for i in range(total):
        picture = game_frame({**frames[i], "lang": lang}, i, footage) if i < len(frames) \
            else end_frame(i - len(frames), i, lang, logo)
        encoder.stdin.write(picture.tobytes())
    encoder.stdin.close()
    if encoder.wait():
        raise RuntimeError(f"ffmpeg failed for {target.name}")
    return f"{target.name} {total / FPS:.1f}s"


if __name__ == "__main__":
    source, destination = Path(sys.argv[1]), Path(sys.argv[2])
    destination.mkdir(parents=True, exist_ok=True)
    for clip in (language + run for language in TEXT for run in ("", "_memory", "_bar")):
        folder = source / "frames" / clip
        if not folder.exists():
            # macOS stops drawing a covered window, which leaves a frozen recording that still looks valid.
            check = subprocess.run(["ffmpeg", "-hide_banner", "-i", str(source / f"{clip}.avi"), "-vf", "scale=378:-1,freezedetect=n=0.0005:d=2.5",
                                    "-an", "-f", "null", "-"], check=True, capture_output=True, text=True).stderr
            if "freeze_start" in check:
                sys.exit(f"{clip}.avi has frozen pictures, record it again with the window visible")
            folder.mkdir(parents=True)
            subprocess.run(["ffmpeg", "-v", "error", "-i", str(source / f"{clip}.avi"), "-vf", f"scale={SCREEN[0]}:{SCREEN[1]}:flags=lanczos",
                            "-q:v", "2", "-start_number", "0", str(folder / "%05d.jpg")], check=True)
    with ProcessPoolExecutor(6) as pool:
        jobs = [pool.submit(render, ad, language, source, destination) for language in TEXT for ad in ADS]
        for job in jobs:
            print(job.result())
