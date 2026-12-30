"""Контактный лист анимаций новых воинов (для документации).

Берёт готовые спрайт-листы из assets/units и показывает по три выразительных
кадра из каждого состояния (вид «вниз-вправо», направление 0).

Запуск:
    python tools/build_warrior_animation_sheet.py
Результат: docs/screenshots/warriors_animations.png
"""

import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets" / "units"
MANIFEST = ASSETS / "unit_sprites_manifest.json"
OUT = ROOT / "docs" / "screenshots" / "warriors_animations.png"
FONT_REGULAR = ROOT / "assets" / "fonts" / "AlegreyaSans-Regular.ttf"
FONT_BOLD = ROOT / "assets" / "fonts" / "AlegreyaSans-Bold.ttf"

WARRIORS = [
    ("kirill", "Кирилл", "щитоносец"),
    ("egor", "Егор", "стрелок"),
    ("lev", "Лев", "бочкобой"),
    ("artem", "Артём", "герой"),
]
STATES = [
    ("idle", "ПОКОЙ", [0, 1, 2]),
    ("walk", "ХОДЬБА", [0, 2, 4]),
    ("attack", "АТАКА", [1, 3, 5]),
    ("ability", "СПОСОБНОСТЬ", [0, 2, 4]),
    ("death", "ГИБЕЛЬ", [1, 3, 5]),
]
CELL_W = 380
CELL_H = 220
HEADER = 140
LEFT = 0
BACKGROUND = (244, 240, 232)
TEXT = (52, 40, 28)
MUTED = (116, 96, 74)


def load_manifest():
    return json.loads(MANIFEST.read_text(encoding="utf-8"))


def union_bbox(manifest, kind):
    frame_w = int(manifest["camera"]["frame_size_px"][0])
    frame_h = int(manifest["camera"]["frame_size_px"][1])
    extra = 12
    box = [frame_w, frame_h, 0, 0]
    for direction in range(4):
        for state in manifest["states"]:
            path = ROOT / manifest["warriors"][kind]["sheets"]["d%d_%s" % (direction, state)].replace("res://", "")
            with Image.open(path) as sheet:
                count = int(manifest["state_frames"][state])
                for index in range(count):
                    frame = sheet.crop((index * frame_w, 0, (index + 1) * frame_w, frame_h)).convert("RGBA")
                    bbox = frame.getchannel("A").getbbox()
                    if bbox is None:
                        continue
                    box[0] = min(box[0], bbox[0] - extra)
                    box[1] = min(box[1], bbox[1] - extra)
                    box[2] = max(box[2], bbox[2] + extra)
                    box[3] = max(box[3], bbox[3] + extra)
    box[0] = max(0, box[0])
    box[1] = max(0, box[1])
    box[2] = min(frame_w, box[2])
    box[3] = min(frame_h, box[3])
    return tuple(box)


def build():
    manifest = load_manifest()
    frame_w = int(manifest["camera"]["frame_size_px"][0])
    frame_h = int(manifest["camera"]["frame_size_px"][1])
    width = CELL_W * len(WARRIORS)
    height = HEADER + CELL_H * len(STATES) + 12
    sheet = Image.new("RGBA", (width, height), BACKGROUND + (255,))
    draw = ImageDraw.Draw(sheet)
    title_font = ImageFont.truetype(str(FONT_BOLD), 34)
    subtitle_font = ImageFont.truetype(str(FONT_REGULAR), 19)
    header_font = ImageFont.truetype(str(FONT_BOLD), 25)
    role_font = ImageFont.truetype(str(FONT_REGULAR), 17)
    state_font = ImageFont.truetype(str(FONT_BOLD), 16)
    draw.text((24, 16), "ВОИНЫ · АНИМАЦИИ ИЗ 3D-МОДЕЛЕЙ", font=title_font, fill=TEXT)
    draw.text((26, 58), "Покой · ходьба · атака · способность · гибель; направление «вниз-вправо»", font=subtitle_font, fill=MUTED)
    for column, (kind, label, role) in enumerate(WARRIORS):
        x = column * CELL_W
        draw.text((x + 34, 86), label, font=header_font, fill=TEXT)
        box = draw.textbbox((0, 0), label, font=header_font)
        draw.text((x + 34 + box[2] - box[0] + 10, 95), role, font=role_font, fill=MUTED)
    bboxes = {kind: union_bbox(manifest, kind) for kind, _label, _role in WARRIORS}
    for row, (state, caption, frames) in enumerate(STATES):
        y = HEADER + row * CELL_H
        for column, (kind, _label, _role) in enumerate(WARRIORS):
            x = column * CELL_W
            if column == 0:
                draw.text((x + 12, y + 8), caption, font=state_font, fill=MUTED)
            sheet_path = ROOT / manifest["warriors"][kind]["sheets"]["d0_%s" % state].replace("res://", "")
            with Image.open(sheet_path) as source:
                count = int(manifest["state_frames"][state])
                selected = [min(index, count - 1) for index in frames]
                crops = []
                for index in selected:
                    frame = source.crop((index * frame_w, 0, (index + 1) * frame_w, frame_h)).convert("RGBA")
                    crops.append(frame.crop(bboxes[kind]))
                max_h = CELL_H - 42
                max_w = (CELL_W - 28) // len(crops)
                scale = min(max_w / max(c.width for c in crops), max_h / max(c.height for c in crops))
                scaled = [
                    c.resize((max(1, int(c.width * scale)), max(1, int(c.height * scale))), Image.Resampling.LANCZOS)
                    for c in crops
                ]
                total_w = sum(c.width for c in scaled) + 8 * (len(scaled) - 1)
                cursor_x = x + (CELL_W - total_w) // 2
                for crop in scaled:
                    sheet.alpha_composite(crop, (cursor_x, y + 32 + (max_h - crop.height) // 2))
                    cursor_x += crop.width + 8
    OUT.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(OUT)
    print("ANIMATION_SHEET", OUT, sheet.size)


if __name__ == "__main__":
    build()
