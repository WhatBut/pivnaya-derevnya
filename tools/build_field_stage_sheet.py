"""Собирает обзорный лист четырёх этапов оформления поля вокруг деревни.

Запуск из корня проекта:
    python tools/build_field_stage_sheet.py

Вход: blender/field_upgrade/field_01_blocking.png … field_04_lighting.png
Выход: docs/screenshots/field_pipeline_stages.png
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "blender" / "field_upgrade"
OUTPUT = ROOT / "docs" / "screenshots" / "field_pipeline_stages.png"
FONT_TITLE = ROOT / "assets" / "fonts" / "CormorantGaramond-Bold.ttf"
FONT_LABEL = ROOT / "assets" / "fonts" / "AlegreyaSans-Medium.ttf"

STAGES = [
    ("field_01_blocking.png", "1 · Blocking", "глиняные массы, основания участков, русло реки, берега и мост"),
    ("field_02_instances.png", "2 · Instances", "95 участков, 44 дерева, река с бликами, камнями и мостом"),
    ("field_03_pbr.png", "3 · PBR", "процедурные материалы: земля, листва, злаки, лаванда, дерево и черепица"),
    ("field_04_lighting.png", "4 · Lighting", "тёплый закатный свет; финальный кадр 6144 × 3072 для игры"),
]

TILE_W, TILE_H = 1024, 512
CAPTION_H = 42
GAP = 18
MARGIN = 26
TITLE_H = 74
BG = (18, 30, 22)
GOLD = (232, 196, 132)
CREAM = (242, 233, 214)
MUTED = (176, 188, 168)


def main() -> None:
    width = MARGIN * 2 + TILE_W * 2 + GAP
    height = MARGIN * 2 + TITLE_H + (TILE_H + CAPTION_H) * 2 + GAP
    sheet = Image.new("RGB", (width, height), BG)
    draw = ImageDraw.Draw(sheet)
    title = ImageFont.truetype(str(FONT_TITLE), 46)
    label = ImageFont.truetype(str(FONT_LABEL), 23)
    note = ImageFont.truetype(str(FONT_LABEL), 18)
    draw.text((MARGIN, MARGIN - 2), "Оформление поля вокруг деревни", font=title, fill=GOLD)
    draw.text(
        (MARGIN + 2, MARGIN + 50),
        "Blender → blocking → instances → PBR → lighting → Godot · один запечённый изометрический кадр",
        font=note, fill=MUTED,
    )
    for index, (file_name, stage, caption) in enumerate(STAGES):
        column = index % 2
        row = index // 2
        x = MARGIN + column * (TILE_W + GAP)
        y = MARGIN + TITLE_H + row * (TILE_H + CAPTION_H + GAP)
        image = Image.open(SOURCE / file_name).convert("RGB").resize((TILE_W, TILE_H), Image.Resampling.LANCZOS)
        sheet.paste(image, (x, y))
        draw.rectangle((x, y + TILE_H, x + TILE_W, y + TILE_H + CAPTION_H), fill=(30, 48, 35))
        draw.text((x + 12, y + TILE_H + 9), stage, font=label, fill=CREAM)
        draw.text((x + 220, y + TILE_H + 9), caption, font=note, fill=MUTED)
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(OUTPUT, format="PNG")
    print("FIELD_STAGE_SHEET", OUTPUT, sheet.size)


if __name__ == "__main__":
    main()
