#!/usr/bin/env python3
"""Generate the deterministic OS-11 cosmetic resources and lightweight original assets."""

from __future__ import annotations

import math
import re
import struct
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

GROUPS = {
    "theme": "original cyberpunk ocean sunset minimal_light minimal_dark gold forest galaxy ice volcano candy retro midnight aurora".split(),
    "shape": "classic neon crystal pixel candy metal outline glass retro space".split(),
    "effect": "default star_burst electric confetti galaxy_dust pixel_burst fireworks ice_shards gold_spark soft_ripple".split(),
    "sound": "default arcade soft retro space".split(),
    "avatar": "default robot fox cat dog panda owl penguin lion tiger bear rabbit frog octopus alien astronaut ghost ninja knight wizard dragon phoenix pixel crystal neon sun moon star lightning crown".split(),
    "frame": "default bronze silver gold platinum diamond neon galaxy fire ice forest pixel crystal royal legendary".split(),
    "title": "rookie quick_finger reflex_master speedster unstoppable one_second survivor marathon_runner zen_master extreme_player shape_master color_master daily_champion weekly_champion streak_master neon_runner precision_master elite legend grandmaster".split(),
    "badge": "rookie reflex speed precision survival marathon zen extreme daily weekly streak silver gold diamond legendary".split(),
}

DEFAULTS = {"theme_original", "shape_classic", "effect_default", "sound_default", "avatar_default", "frame_default", "title_rookie", "badge_rookie"}
LEVEL_REWARDS = {"badge_rookie": 5, "badge_reflex": 10, "avatar_neon": 15, "title_speedster": 20,
                 "badge_silver": 25, "badge_gold": 50, "title_legend": 75, "badge_legendary": 100}
ACHIEVEMENT_REWARDS = {"title_precision_master": "ACH_020", "badge_diamond": "ACH_050"}
LEVEL_REWARDS.pop("avatar_neon")
LEVEL_REWARDS.pop("badge_rookie")
RARITIES = ["COMMON", "RARE", "EPIC", "LEGENDARY"]
PRICES = {"COMMON": 180, "RARE": 550, "EPIC": 1100, "LEGENDARY": 2200}
PALETTE = ["#79E8B0", "#79A9FF", "#FF8BA0", "#FFD66B", "#B89BFF", "#63D6C2", "#FFAA70", "#80C5FF"]
THEME_COLORS = [
    ("#141521", "#202231", "#79E8B0", "#79A9FF"), ("#100E1B", "#21172D", "#FF63D8", "#62F2FF"),
    ("#0E1C29", "#163047", "#6AE0D0", "#74B7FF"), ("#241522", "#382039", "#FF9B77", "#FFD275"),
    ("#F4F5F7", "#FFFFFF", "#267D62", "#315FAC"), ("#171923", "#202231", "#A3E6C7", "#91A9D9"),
    ("#201B12", "#332817", "#FFD36F", "#FFE7A0"), ("#101C19", "#1A2C25", "#83D68D", "#73C9C6"),
    ("#131127", "#211D3C", "#B39CFF", "#74C8FF"), ("#101A25", "#1A2A3A", "#9AE5FF", "#C9F3FF"),
    ("#24120F", "#3B1D18", "#FF8069", "#FFC05B"), ("#24152A", "#392145", "#FF9AD2", "#A8EDFF"),
    ("#191720", "#282431", "#FF6D75", "#F8CE74"), ("#10121B", "#1A1D2B", "#8996D7", "#B1B8E8"),
    ("#11182A", "#1B2940", "#9AF3CF", "#A5B8FF"),
]

TITLE_EN = {
    "theme": "Theme", "shape": "Shape pack", "effect": "Effect pack", "sound": "Sound pack",
    "avatar": "Avatar", "frame": "Profile frame", "title": "Player title", "badge": "Profile badge",
}
TITLE_TR = {
    "theme": "Tema", "shape": "Şekil paketi", "effect": "Efekt paketi", "sound": "Ses paketi",
    "avatar": "Avatar", "frame": "Profil çerçevesi", "title": "Oyuncu unvanı", "badge": "Profil rozeti",
}
DESC_EN = {
    "theme": "A complete menu color palette. Gameplay answer colors stay unchanged.",
    "shape": "A decorative shape rendering style. Hitboxes and logical dimensions stay unchanged.",
    "effect": "A bounded cosmetic celebration style. It never delays input or changes timing.",
    "sound": "A cosmetic sound palette. Game settings and audio limits remain in effect.",
    "avatar": "An original profile illustration.", "frame": "A decorative profile frame.",
    "title": "A profile title displayed beside your player name.", "badge": "A profile emblem with no gameplay effect.",
}
DESC_TR = {
    "theme": "Menü renk paleti. Oyun içindeki cevap renkleri değişmez.",
    "shape": "Dekoratif şekil görünümü. Vuruş alanı ve mantıksal boyut değişmez.",
    "effect": "Sınırlı kozmetik kutlama efekti. Girdiyi veya zamanlamayı etkilemez.",
    "sound": "Kozmetik ses paleti. Oyun ayarları ve ses sınırları geçerlidir.",
    "avatar": "Özgün profil çizimi.", "frame": "Dekoratif profil çerçevesi.",
    "title": "Oyuncu adının yanında görünen profil unvanı.", "badge": "Oynanışı etkilemeyen profil simgesi.",
}
TRANSLATED_NAMES = {
    "original": "Orijinal", "cyberpunk": "Siberpunk", "ocean": "Okyanus", "sunset": "Gün Batımı",
    "minimal_light": "Açık Minimal", "minimal_dark": "Koyu Minimal", "gold": "Altın", "forest": "Orman",
    "galaxy": "Galaksi", "ice": "Buz", "volcano": "Yanardağ", "candy": "Şeker", "retro": "Retro",
    "midnight": "Gece Yarısı", "aurora": "Kutup Işığı", "classic": "Klasik", "crystal": "Kristal",
    "pixel": "Piksel", "metal": "Metal", "outline": "Kontur", "glass": "Cam", "space": "Uzay",
    "default": "Varsayılan", "star_burst": "Yıldız Patlaması", "electric": "Elektrik", "confetti": "Konfeti",
    "galaxy_dust": "Galaksi Tozu", "pixel_burst": "Piksel Patlaması", "fireworks": "Havai Fişek",
    "ice_shards": "Buz Kristalleri", "gold_spark": "Altın Kıvılcım", "soft_ripple": "Yumuşak Dalga",
    "arcade": "Atari", "soft": "Yumuşak", "fox": "Tilki", "cat": "Kedi", "dog": "Köpek", "panda": "Panda",
    "owl": "Baykuş", "penguin": "Penguen", "lion": "Aslan", "tiger": "Kaplan", "bear": "Ayı",
    "rabbit": "Tavşan", "frog": "Kurbağa", "octopus": "Ahtapot", "alien": "Uzaylı", "astronaut": "Astronot",
    "ghost": "Hayalet", "ninja": "Ninja", "knight": "Şövalye", "wizard": "Büyücü", "dragon": "Ejderha",
    "phoenix": "Anka Kuşu", "sun": "Güneş", "moon": "Ay", "star": "Yıldız", "lightning": "Şimşek",
    "crown": "Taç", "bronze": "Bronz", "silver": "Gümüş", "platinum": "Platin", "diamond": "Elmas",
    "fire": "Ateş", "royal": "Kraliyet", "legendary": "Efsanevi", "rookie": "Çaylak", "quick_finger": "Çevik Parmak",
    "reflex_master": "Refleks Ustası", "speedster": "Hızlı Oyuncu", "unstoppable": "Durdurulamaz",
    "one_second": "Bir Saniye", "survivor": "Hayatta Kalan", "marathon_runner": "Maraton Koşucusu",
    "zen_master": "Zen Ustası", "extreme_player": "Ekstrem Oyuncu", "shape_master": "Şekil Ustası",
    "color_master": "Renk Ustası", "daily_champion": "Günlük Şampiyon", "weekly_champion": "Haftalık Şampiyon",
    "streak_master": "Seri Ustası", "neon_runner": "Neon Koşucusu", "precision_master": "Hassasiyet Ustası",
    "elite": "Elit", "legend": "Efsane", "grandmaster": "Büyük Usta", "reflex": "Refleks", "speed": "Hız",
    "precision": "Hassasiyet", "survival": "Hayatta Kalma", "marathon": "Maraton", "zen": "Zen",
    "daily": "Günlük", "weekly": "Haftalık",
}


def title_name(value: str) -> str:
    return " ".join(part.capitalize() for part in value.split("_"))


def quote(value: str) -> str:
    return '"' + value.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n") + '"'


def godot_color(value: str) -> str:
    red, green, blue = (int(value[index:index + 2], 16) / 255.0 for index in (1, 3, 5))
    return f"Color({red:.6f}, {green:.6f}, {blue:.6f}, 1.0)"


def write(path: Path, value: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(value, encoding="utf-8")


def resource(script: str, fields: dict[str, str]) -> str:
    script_path = re.sub(r"(?<!^)(?=[A-Z])", "_", script).lower()
    lines = [f'[gd_resource type="Resource" script_class="{script}" load_steps=2 format=3]',
             f'[ext_resource type="Script" path="res://core/cosmetics/{script_path}.gd" id="1"]', "", "[resource]", 'script = ExtResource("1")']
    lines += [f"{key} = {value}" for key, value in fields.items()]
    return "\n".join(lines) + "\n"


def avatar_svg(identifier: str, index: int, color: str) -> str:
    eye = "<circle cx='37' cy='43' r='4' fill='#141521'/><circle cx='59' cy='43' r='4' fill='#141521'/>"
    shape = index % 5
    if shape == 0:
        top = "<path d='M23 34 Q48 4 73 34 L68 57 Q48 76 28 57Z'/>"
    elif shape == 1:
        top = "<path d='M24 31 L37 12 L48 24 L60 10 L72 32 L67 58 Q48 76 29 58Z'/>"
    elif shape == 2:
        top = "<path d='M25 27 Q48 3 71 27 L67 58 Q48 73 29 58Z'/><circle cx='48' cy='31' r='5' fill='#F6F7FB'/>"
    elif shape == 3:
        top = "<path d='M24 30 L31 13 L42 26 L52 10 L64 26 L72 14 L72 54 Q48 79 24 54Z'/>"
    else:
        top = "<path d='M23 36 Q18 11 42 20 Q48 2 54 20 Q78 11 73 36 L68 56 Q48 76 28 56Z'/>"
    return f"<svg xmlns='http://www.w3.org/2000/svg' width='96' height='96' viewBox='0 0 96 96'><circle cx='48' cy='48' r='45' fill='#202231'/><g fill='{color}' stroke='#F6F7FB' stroke-width='2'>{top}</g>{eye}<path d='M40 56 Q48 62 56 56' fill='none' stroke='#141521' stroke-width='3' stroke-linecap='round'/><text x='48' y='88' text-anchor='middle' font-family='sans-serif' font-size='9' fill='#F6F7FB'>{index + 1:02}</text></svg>"


def icon_svg(identifier: str, category: str, index: int, color: str) -> str:
    if category == "frame":
        return f"<svg xmlns='http://www.w3.org/2000/svg' width='96' height='96' viewBox='0 0 96 96'><circle cx='48' cy='48' r='38' fill='none' stroke='{color}' stroke-width='{5 + index % 5}'/><circle cx='48' cy='48' r='28' fill='none' stroke='#F6F7FB' stroke-opacity='.55' stroke-width='2' stroke-dasharray='{4 + index % 6} 5'/><path d='M48 3L52 12 62 10 59 20 68 26 58 31 58 41' fill='none' stroke='{color}' stroke-width='3' stroke-linecap='round'/></svg>"
    if category in ("title", "badge"):
        symbol = "★" if category == "badge" else "I"
        return f"<svg xmlns='http://www.w3.org/2000/svg' width='96' height='96' viewBox='0 0 96 96'><path d='M48 7 58 21 75 18 73 36 88 47 75 59 78 76 59 74 48 89 37 74 18 77 21 59 8 47 23 36 21 18 38 21Z' fill='{color}'/><text x='48' y='58' text-anchor='middle' font-family='sans-serif' font-weight='700' font-size='23' fill='#141521'>{symbol}</text></svg>"
    return f"<svg xmlns='http://www.w3.org/2000/svg' width='96' height='96' viewBox='0 0 96 96'><rect x='8' y='8' width='80' height='80' rx='22' fill='#202231' stroke='{color}' stroke-width='4'/><path d='M48 20 56 39 77 40 61 53 66 74 48 62 30 74 35 53 19 40 40 39Z' fill='{color}'/><circle cx='48' cy='48' r='7' fill='#F6F7FB'/></svg>"


def make_wave(path: Path, pack: int, event: int) -> None:
    rate, duration = 22050, 0.14
    frames = int(rate * duration)
    base = 320 + pack * 47 + event * 23
    samples = bytearray()
    for index in range(frames):
        t = index / rate
        envelope = max(0.0, 1.0 - t / duration) ** (1.4 + (event % 3) * 0.25)
        frequency = base * (1.0 + 0.2 * math.sin(t * (7 + pack)))
        signal = math.sin(2 * math.pi * frequency * t) * 0.55
        signal += math.sin(2 * math.pi * frequency * (1.5 + pack * 0.05) * t) * 0.22
        value = int(max(-1.0, min(1.0, signal * envelope * 0.42)) * 32767)
        samples.extend(struct.pack("<h", value))
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(rate)
        output.writeframes(samples)


def main() -> None:
    ids = [(f"{category}_{name}", category, name) for category, values in GROUPS.items() for name in values]
    assert len(ids) == 120 and len({item[0] for item in ids}) == 120
    definitions: list[str] = []
    item_prices: dict[str, int] = {}
    translations: dict[str, dict[str, str]] = {"en": {}, "tr": {}}

    for index, (cosmetic_id, category, name) in enumerate(ids):
        category_index = sum(1 for previous in ids[:index] if previous[1] == category)
        display = title_name(name)
        title_key, desc_key = f"COS_{cosmetic_id.upper()}_TITLE", f"COS_{cosmetic_id.upper()}_DESC"
        translations["en"][title_key] = display
        translated = TRANSLATED_NAMES.get(name, " ".join(TRANSLATED_NAMES.get(part, title_name(part)) for part in name.split("_")))
        translations["tr"][title_key] = translated if category in ("avatar", "title") else f"{TITLE_TR[category]} {translated}"
        translations["en"][desc_key] = DESC_EN[category]
        translations["tr"][desc_key] = DESC_TR[category]
        rarity = RARITIES[(index // 7) % 4]
        policy, price, level, achievement = "COIN_PURCHASE", PRICES[rarity], 1, ""
        if cosmetic_id in DEFAULTS:
            policy, price = "DEFAULT", 0
        elif cosmetic_id == "avatar_neon":
            policy = "BUNDLE"
        elif cosmetic_id in LEVEL_REWARDS:
            policy, price, level = "PLAYER_LEVEL", 0, LEVEL_REWARDS[cosmetic_id]
        elif cosmetic_id in ACHIEVEMENT_REWARDS:
            policy, price, achievement = "ACHIEVEMENT", 0, ACHIEVEMENT_REWARDS[cosmetic_id]

        color = PALETTE[index % len(PALETTE)]
        preview_path = f"res://assets/cosmetics/icons/{cosmetic_id}.svg"
        resource_path = preview_path
        write(ROOT / preview_path.removeprefix("res://"), icon_svg(cosmetic_id, category, index, color))
        if category == "theme":
            colors = THEME_COLORS[index]
            resource_path = f"res://data/cosmetics/themes/{cosmetic_id}.tres"
            background, surface, primary, secondary = colors
            light_text = background in ("#F4F5F7", "#FFFFFF")
            write(ROOT / resource_path.removeprefix("res://"), resource("ThemeDefinition", {
                "theme_id": quote(cosmetic_id), "background": godot_color(background),
                "surface": godot_color(surface), "elevated_surface": godot_color(surface),
                "primary_accent": godot_color(primary), "secondary_accent": godot_color(secondary),
                "text_primary": godot_color("#171923" if light_text else "#F6F7FB"),
                "text_secondary": godot_color("#494B58" if light_text else "#B2B5C5"),
                "border": godot_color("#45495E"), "reward": godot_color("#FFDB68"), "success": godot_color(primary),
                "error": godot_color("#FF647C"), "focus": godot_color("#A9CCFF"), "timer_track": godot_color(surface),
                "timer_foreground": godot_color(primary),
            }))
        elif category == "shape":
            resource_path = f"res://data/cosmetics/shapes/{cosmetic_id}.tres"
            glass_exclusions = ["largest_shape", "smallest_shape", "odd_shape", "mirror_match", "color_memory", "color_conflict"]
            write(ROOT / resource_path.removeprefix("res://"), resource("ShapeSkinDefinition", {
                "skin_id": quote(cosmetic_id), "renderer_style": str(category_index % 10), "accent": godot_color(color),
                "decoration_strength": str(round(0.06 + (index % 4) * 0.03)),
                "compatible_games": 'PackedStringArray("*")',
                "incompatible_games": 'PackedStringArray(' + ", ".join(quote(game) for game in glass_exclusions) + ')' if cosmetic_id == "shape_glass" else 'PackedStringArray()',
            }))
        elif category == "effect":
            resource_path = f"res://data/cosmetics/effects/{cosmetic_id}.tres"
            write(ROOT / resource_path.removeprefix("res://"), resource("EffectPackDefinition", {
                "pack_id": quote(cosmetic_id), "renderer_style": str(category_index % 10), "duration_seconds": str(round(0.22 + (category_index % 4) * 0.07, 2)),
                "maximum_particles": str(0 if index == 0 else min(18, 6 + index)),
            }))
        elif category == "sound":
            resource_path = f"res://data/cosmetics/sounds/{cosmetic_id}.tres"
            events = "ui_click round_start correct incorrect timeout combo level_up new_record reward_claim".split()
            values = []
            for event_index, event in enumerate(events):
                sound_path = f"res://assets/cosmetics/audio/{name}/{event}.wav"
                make_wave(ROOT / sound_path.removeprefix("res://"), index, event_index)
                values.append(f'"{event}": {quote(sound_path)}')
            write(ROOT / resource_path.removeprefix("res://"), resource("SoundPackDefinition", {
                "pack_id": quote(cosmetic_id), "event_streams": "{" + ", ".join(values) + "}",
            }))
        else:
            svg = avatar_svg(cosmetic_id, index, color) if category == "avatar" else icon_svg(cosmetic_id, category, index, color)
            write(ROOT / preview_path.removeprefix("res://"), svg)

        item_prices[cosmetic_id] = price

        definition_path = f"res://data/cosmetics/definitions/{cosmetic_id}.tres"
        fields = {
            "cosmetic_id": quote(cosmetic_id), "category": str(list(GROUPS).index(category)),
            "rarity": str(RARITIES.index(rarity)), "title_key": quote(title_key), "description_key": quote(desc_key),
            "asset_reference": quote(resource_path), "preview_reference": quote(preview_path),
            "unlock_policy": str(["DEFAULT", "COIN_PURCHASE", "PLAYER_LEVEL", "ACHIEVEMENT", "DAILY_REWARD", "WEEKLY_REWARD", "SEASON_REWARD", "BUNDLE"].index(policy)),
            "price_sc": str(price), "required_player_level": str(level), "required_achievement_id": quote(achievement),
            "availability_policy": "0", "catalog_version": "1", "enabled": "true", "sort_order": str(index),
        }
        write(ROOT / definition_path.removeprefix("res://"), resource("CosmeticDefinition", fields))
        definitions.append(definition_path)

    catalog_fields = {
        "catalog_version": "1",
        "definition_paths": "PackedStringArray(\n\t" + ",\n\t".join(quote(path) for path in definitions) + "\n)",
        "bundle_paths": 'PackedStringArray("res://data/cosmetics/bundles/cyber_collection.tres", "res://data/cosmetics/bundles/galaxy_collection.tres", "res://data/cosmetics/bundles/retro_collection.tres", "res://data/cosmetics/bundles/royal_collection.tres")',
    }
    write(ROOT / "data/cosmetics/catalog.tres", resource("CosmeticCatalog", catalog_fields))

    bundle_items = {
        "cyber_collection": ["theme_cyberpunk", "shape_neon", "effect_electric", "avatar_neon"],
        "galaxy_collection": ["theme_galaxy", "shape_space", "effect_galaxy_dust", "avatar_astronaut"],
        "retro_collection": ["theme_retro", "shape_pixel", "sound_retro", "frame_pixel"],
        "royal_collection": ["theme_gold", "effect_gold_spark", "avatar_crown", "frame_royal"],
    }
    # Bundle sticker prices equal each unowned item's catalog price: no fake discounts.
    for bundle_id, item_ids in bundle_items.items():
        sticker = sum(item_prices[item_id] for item_id in item_ids)
        fields = {"bundle_id": quote(bundle_id.upper()), "title_key": quote("BUNDLE_" + bundle_id.upper() + "_TITLE"),
                  "description_key": quote("BUNDLE_" + bundle_id.upper() + "_DESC"),
                  "item_ids": "PackedStringArray(" + ", ".join(quote(item) for item in item_ids) + ")",
                  "price_sc": str(sticker), "catalog_version": "1", "enabled": "true"}
        write(ROOT / f"data/cosmetics/bundles/{bundle_id}.tres", resource("ShopBundle", fields))
        translations["en"]["BUNDLE_" + bundle_id.upper() + "_TITLE"] = title_name(bundle_id)
        translations["tr"]["BUNDLE_" + bundle_id.upper() + "_TITLE"] = title_name(bundle_id)
        translations["en"]["BUNDLE_" + bundle_id.upper() + "_DESC"] = "A fixed collection of the listed cosmetics. Owned items are never charged twice."
        translations["tr"]["BUNDLE_" + bundle_id.upper() + "_DESC"] = "Listelenen kozmetiklerden oluşan sabit bir set. Sahip olunan ürünler tekrar ücretlendirilmez."

    for locale, values in translations.items():
        output = []
        for key, value in values.items():
            output.extend([f'msgid "{key}"', f'msgstr "{value}"', ""])
        translation_path = ROOT / f"i18n/{locale}.po"
        existing = translation_path.read_text(encoding="utf-8").splitlines()
        filtered: list[str] = []
        skip_block = False
        for line in existing:
            if line.startswith("msgid "):
                key = line.removeprefix('msgid "').removesuffix('"')
                skip_block = key in values
            if not skip_block:
                filtered.append(line)
        translation_path.write_text("\n".join(filtered).rstrip() + "\n\n" + "\n".join(output), encoding="utf-8")

    print(f"Generated {len(definitions)} cosmetics, 4 bundles, {len(translations['en'])} localized keys.")


if __name__ == "__main__":
    main()
