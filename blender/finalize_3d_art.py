"""Turn raw 3D renders into the in-game building, terrain and decor textures.

* building renders -> 256 x 256 RGBA sprites + sprites_manifest.json;
* eight terrain tiles -> assets/tiles/terrain_atlas.png (256 x 64);
* plaza square render -> assets/decor/plaza_avenues.png (1920 x 960, 30 x 30 cells);
* cypress/planter renders -> 256 x 256 RGBA decor sprites.
"""

from __future__ import annotations

import json
import os

from PIL import Image, ImageDraw, ImageEnhance, ImageFont


HERE = os.path.dirname(os.path.abspath(__file__))
WORKSPACE = os.path.dirname(HERE)
RENDERS = os.path.join(HERE, "renders")
MAP_RENDERS = os.path.join(RENDERS, "map")
BUILDINGS = os.path.join(WORKSPACE, "assets", "buildings")
DECOR = os.path.join(WORKSPACE, "assets", "decor")
CONTRAST = 1.15
SATURATION = 1.15
ANCHOR = [128, 171]


BUILDING_SOURCES = {
    "brewery_lvl1": ("brewery_lvl1_source_1024.png", "пивоварня, уровень 1"),
    "brewery_lvl2": ("brewery_lvl2_source_1024.png", "пивоварня, уровень 2"),
    "bar_lvl1": ("renders/Bar_L1.png", "бар, уровень 1"),
    "bar_lvl2": ("renders/Bar_L2.png", "бар, уровень 2"),
    "melnik_storage_tier1": ("renders/MelnikStorage_T1.png", "хранилище Мельника, ур. 1–3"),
    "melnik_storage_tier2": ("renders/MelnikStorage_T2.png", "хранилище Мельника, ур. 4–6"),
    "melnik_storage_tier3": ("renders/MelnikStorage_T3.png", "хранилище Мельника, ур. 7–8"),
    "badlight_storage_tier1": ("renders/BadlightStorage_T1.png", "хранилище Бадлайта, ур. 1–3"),
    "badlight_storage_tier2": ("renders/BadlightStorage_T2.png", "хранилище Бадлайта, ур. 4–6"),
    "badlight_storage_tier3": ("renders/BadlightStorage_T3.png", "хранилище Бадлайта, ур. 7–8"),
    "melnik_well_tier1": ("renders/MelnikWell_T1.png", "скважина Мельника, ур. 1–2"),
    "melnik_well_tier2": ("renders/MelnikWell_T2.png", "скважина Мельника, ур. 3–4"),
    "badlight_well_tier1": ("renders/BadlightWell_T1.png", "скважина Бадлайта, ур. 1–2"),
    "badlight_well_tier2": ("renders/BadlightWell_T2.png", "скважина Бадлайта, ур. 3–4"),
    "cannon_lvl1": ("renders/Cannon_L1.png", "пивная пушка, уровень 1"),
    "cannon_lvl2": ("renders/Cannon_L2.png", "пивная пушка, уровень 2"),
    "crane_lvl1": ("renders/Crane_L1.png", "пивной кран, уровень 1"),
    "crane_lvl2": ("renders/Crane_L2.png", "пивной кран, уровень 2"),
    "altar_lvl1": ("renders/Altar_Artyom.png", "алтарь Артёма, уровень 1"),
    "wall_lvl1": ("renders/Wall_Yellow.png", "жёлтая стена, уровень 1"),
    "wall_lvl2": ("renders/Wall_Blue.png", "синяя стена, уровень 2"),
}

LEVEL_KEYS = {
    "brewery": {1: "brewery_lvl1", 2: "brewery_lvl2"},
    "bar": {1: "bar_lvl1", 2: "bar_lvl2"},
    "melnik_storage": {1: "melnik_storage_tier1", 2: "melnik_storage_tier1", 3: "melnik_storage_tier1", 4: "melnik_storage_tier2", 5: "melnik_storage_tier2", 6: "melnik_storage_tier2", 7: "melnik_storage_tier3", 8: "melnik_storage_tier3"},
    "badlight_storage": {1: "badlight_storage_tier1", 2: "badlight_storage_tier1", 3: "badlight_storage_tier1", 4: "badlight_storage_tier2", 5: "badlight_storage_tier2", 6: "badlight_storage_tier2", 7: "badlight_storage_tier3", 8: "badlight_storage_tier3"},
    "melnik_well": {1: "melnik_well_tier1", 2: "melnik_well_tier1", 3: "melnik_well_tier2", 4: "melnik_well_tier2"},
    "badlight_well": {1: "badlight_well_tier1", 2: "badlight_well_tier1", 3: "badlight_well_tier2", 4: "badlight_well_tier2"},
    "cannon": {1: "cannon_lvl1", 2: "cannon_lvl2"},
    "crane": {1: "crane_lvl1", 2: "crane_lvl2"},
    "altar": {1: "altar_lvl1"},
    "wall": {1: "wall_lvl1", 2: "wall_lvl2"},
}
FOOTPRINTS = {
    "brewery": [4, 4], "bar": [3, 3], "melnik_storage": [3, 3], "badlight_storage": [3, 3],
    "melnik_well": [2, 2], "badlight_well": [2, 2], "cannon": [2, 2], "crane": [2, 2],
    "altar": [3, 3], "wall": [1, 1],
}


def enhance_rgba(image, contrast=CONTRAST, saturation=SATURATION):
    alpha = image.getchannel("A")
    rgb = ImageEnhance.Contrast(image.convert("RGB")).enhance(contrast)
    rgb = ImageEnhance.Color(rgb).enhance(saturation)
    return Image.merge("RGBA", (*rgb.split(), alpha))


def save_rgba(image, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.save(path, optimize=True)


def finalize_buildings():
    os.makedirs(BUILDINGS, exist_ok=True)
    entries = {}
    for key, (relative, label) in BUILDING_SOURCES.items():
        source_path = os.path.join(HERE, relative)
        if not os.path.exists(source_path):
            raise FileNotFoundError(source_path)
        source = Image.open(source_path).convert("RGBA")
        sprite = enhance_rgba(source.resize((256, 256), Image.Resampling.LANCZOS))
        bbox = list(sprite.getchannel("A").getbbox())
        out_path = os.path.join(BUILDINGS, key + ".png")
        save_rgba(sprite, out_path)
        if key not in ("brewery_lvl1", "brewery_lvl2"):
            if bbox[0] <= 0 or bbox[1] <= 0 or bbox[2] >= 256 or bbox[3] >= 256:
                raise ValueError(f"Sprite is clipped: {key} bbox={bbox}")
        entries[key] = {
            "texture": f"res://assets/buildings/{key}.png",
            "source": relative.replace("\\", "/"),
            "label": label,
            "alpha_bbox_px": bbox,
            "art_top_px": bbox[1],
            "anchor_px": ANCHOR,
            "texture_size_px": [256, 256],
        }
        print("FINAL_SPRITE", key, "BBOX", bbox)
    manifest = {
        "schema": 1,
        "description": "3D-rendered village sprites, shared orthographic 2:1 camera, 45.254834 px/m",
        "camera": {
            "orthographic": True,
            "azimuth_deg": -45.0,
            "elevation_deg": 30.0,
            "ortho_scale_m": 5.656854249492381,
            "pixels_per_metre": 45.25483399593904,
            "texture_size_px": [256, 256],
            "base_anchor_px": ANCHOR,
            "base_centre_world": [0.0, 0.0, 0.0],
        },
        "postprocess": {"resample": "LANCZOS", "contrast": CONTRAST, "saturation": SATURATION},
        "footprints_cells": FOOTPRINTS,
        "kinds": {
            "brewery": {1: "brewery_lvl1", 2: "brewery_lvl2"},
            "bar": {1: "bar_lvl1", 2: "bar_lvl2"},
            "melnik_storage": {1: "melnik_storage_tier1", 2: "melnik_storage_tier1", 3: "melnik_storage_tier1", 4: "melnik_storage_tier2", 5: "melnik_storage_tier2", 6: "melnik_storage_tier2", 7: "melnik_storage_tier3", 8: "melnik_storage_tier3"},
            "badlight_storage": {1: "badlight_storage_tier1", 2: "badlight_storage_tier1", 3: "badlight_storage_tier1", 4: "badlight_storage_tier2", 5: "badlight_storage_tier2", 6: "badlight_storage_tier2", 7: "badlight_storage_tier3", 8: "badlight_storage_tier3"},
            "melnik_well": {1: "melnik_well_tier1", 2: "melnik_well_tier1", 3: "melnik_well_tier2", 4: "melnik_well_tier2"},
            "badlight_well": {1: "badlight_well_tier1", 2: "badlight_well_tier1", 3: "badlight_well_tier2", 4: "badlight_well_tier2"},
            "cannon": {1: "cannon_lvl1", 2: "cannon_lvl2"},
            "crane": {1: "crane_lvl1", 2: "crane_lvl2"},
            "altar": {1: "altar_lvl1"},
            "wall": {1: "wall_lvl1", 2: "wall_lvl2"},
        },
        "sprites": entries,
    }
    with open(os.path.join(BUILDINGS, "sprites_manifest.json"), "w", encoding="utf-8") as handle:
        json.dump(manifest, handle, ensure_ascii=False, indent=2)
    print("MANIFEST_WRITTEN", os.path.join(BUILDINGS, "sprites_manifest.json"))
    return entries


def finalize_terrain():
    atlas = Image.new("RGBA", (256, 64), (0, 0, 0, 0))
    for row, name in ((0, "sand"), (1, "grass")):
        for variant in range(4):
            source_path = os.path.join(MAP_RENDERS, f"tile_{name}_{variant}.png")
            if not os.path.exists(source_path):
                raise FileNotFoundError(source_path)
            image = Image.open(source_path).convert("RGBA")
            # A 512 px square holds a 512 x 256 isometric diamond in its centre.
            image = image.crop((0, 128, 512, 384)).resize((64, 32), Image.Resampling.LANCZOS)
            atlas.paste(image, (variant * 64, row * 32))
    os.makedirs(os.path.join(WORKSPACE, "assets", "tiles"), exist_ok=True)
    atlas.save(os.path.join(WORKSPACE, "assets", "tiles", "terrain_atlas.png"), optimize=True)
    print("TERRAIN_ATLAS_WRITTEN", atlas.size)


def finalize_plaza():
    source_path = os.path.join(MAP_RENDERS, "plaza_avenues_square.png")
    if not os.path.exists(source_path):
        raise FileNotFoundError(source_path)
    image = Image.open(source_path).convert("RGBA")
    print("PLAZA_SOURCE", image.size)
    # 4096 square contains the 30 x 30 cell village zone as a 3840 x 1920 diamond.
    cropped = image.crop((128, 1088, 3968, 3008)).resize((1920, 960), Image.Resampling.LANCZOS)
    alpha = cropped.getchannel("A")
    rgb = ImageEnhance.Contrast(cropped.convert("RGB")).enhance(1.04)
    rgb = ImageEnhance.Color(rgb).enhance(1.05)
    cropped = Image.merge("RGBA", (*rgb.split(), alpha))
    os.makedirs(DECOR, exist_ok=True)
    cropped.save(os.path.join(DECOR, "plaza_avenues.png"), optimize=True)
    print("PLAZA_OVERLAY_WRITTEN", cropped.size, cropped.getchannel("A").getbbox())


def finalize_decor():
    os.makedirs(DECOR, exist_ok=True)
    entries = {}
    for prefix, count in (("cypress", 3), ("planter", 2)):
        for index in range(1, count + 1):
            source_path = os.path.join(MAP_RENDERS, f"{prefix}_{index}.png")
            if not os.path.exists(source_path):
                raise FileNotFoundError(source_path)
            source = Image.open(source_path).convert("RGBA")
            sprite = enhance_rgba(source.resize((256, 256), Image.Resampling.LANCZOS))
            bbox = list(sprite.getchannel("A").getbbox())
            key = f"{prefix}_{index}"
            save_rgba(sprite, os.path.join(DECOR, key + ".png"))
            entries[key] = {
                "texture": f"res://assets/decor/{key}.png",
                "alpha_bbox_px": bbox,
                "anchor_px": ANCHOR,
                "texture_size_px": [256, 256],
            }
            print("DECOR_SPRITE", key, "BBOX", bbox)
    with open(os.path.join(DECOR, "decor_manifest.json"), "w", encoding="utf-8") as handle:
        json.dump({"schema": 1, "camera": "same as assets/buildings/sprites_manifest.json", "sprites": entries}, handle, ensure_ascii=False, indent=2)


def make_building_sheet(entries):
    order = [
        "brewery_lvl1", "brewery_lvl2", "bar_lvl1", "bar_lvl2", "altar_lvl1",
        "melnik_storage_tier1", "melnik_storage_tier2", "melnik_storage_tier3", "badlight_storage_tier1", "badlight_storage_tier2",
        "badlight_storage_tier3", "melnik_well_tier1", "melnik_well_tier2", "badlight_well_tier1", "badlight_well_tier2",
        "cannon_lvl1", "cannon_lvl2", "crane_lvl1", "crane_lvl2", "wall_lvl1",
        "wall_lvl2",
    ]
    columns = 5
    rows = (len(order) + columns - 1) // columns
    cell_w, cell_h = 286, 304
    margin_x, header, margin_bottom = 24, 92, 24
    width = columns * cell_w + margin_x * 2
    height = header + rows * cell_h + margin_bottom
    background = (228, 217, 198, 255)
    sheet = Image.new("RGBA", (width, height), background)
    draw = ImageDraw.Draw(sheet)
    font_path = os.path.join(WORKSPACE, "assets", "fonts", "AlegreyaSans-Medium.ttf")
    bold_path = os.path.join(WORKSPACE, "assets", "fonts", "CormorantGaramond-Bold.ttf")
    title_font = ImageFont.truetype(bold_path, 38)
    label_font = ImageFont.truetype(font_path, 17)
    small_font = ImageFont.truetype(font_path, 14)
    draw.text((margin_x, 16), "Пивная деревня · 3D-спрайты построек", font=title_font, fill=(58, 42, 28, 255))
    draw.text((margin_x + 2, 64), "Одна ортографическая камера 2:1 · 45,25 px/м · 256 × 256 RGBA · свет сверху-слева", font=small_font, fill=(104, 82, 58, 255))
    for index, key in enumerate(order):
        row = index // columns
        col = index % columns
        x = margin_x + col * cell_w
        y = header + row * cell_h
        sprite = Image.open(os.path.join(BUILDINGS, key + ".png")).convert("RGBA")
        # Soft panel behind each sprite.
        panel = Image.new("RGBA", (264, 264), (239, 230, 214, 255))
        panel.alpha_composite(sprite, (4, 4))
        sheet.alpha_composite(panel, (x + 6, y + 2))
        label = entries[key]["label"]
        bbox = draw.textbbox((0, 0), label, font=label_font)
        text_w = bbox[2] - bbox[0]
        draw.text((x + 6 + (264 - text_w) * 0.5, y + 270), label, font=label_font, fill=(62, 46, 31, 255))
    path = os.path.join(HERE, "buildings_3d_sheet.png")
    sheet.convert("RGB").save(path, optimize=True)
    print("BUILDINGS_SHEET_WRITTEN", path, sheet.size)


def main():
    entries = finalize_buildings()
    finalize_terrain()
    finalize_plaza()
    finalize_decor()
    make_building_sheet(entries)


if __name__ == "__main__":
    main()
