"""Контактный лист анимаций зданий из готовых спрайт-листов.

Показывает по четыре характерных кадра для пивоварни, бара, обоих складов,
скважины, крана и алтаря, а для пушки — четыре направления башни и четыре
кадра выстрела.

Запуск:
    python tools/build_building_animation_sheet.py
Результат: docs/screenshots/buildings_animations.png
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parent.parent
ANIM_DIR = ROOT / "assets" / "building_anims"
MANIFEST = ANIM_DIR / "building_animations_manifest.json"
OUT = ROOT / "docs" / "screenshots" / "buildings_animations.png"
CONTACT_OUT = ROOT / "blender" / "building_animations_contact_sheet.png"
FONT_REGULAR = ROOT / "assets" / "fonts" / "AlegreyaSans-Regular.ttf"
FONT_BOLD = ROOT / "assets" / "fonts" / "AlegreyaSans-Bold.ttf"

# (asset, state, подпись, [(yaw, frame), ...])
ROWS = [
    ("brewery_lvl2", "idle", "Пивоварня · пар из труб и качающаяся вывеска", [(0, 0), (0, 2), (0, 4), (0, 6)]),
    ("bar_lvl2", "idle", "Бар · вывеска, дверь и дым из трубы", [(0, 0), (0, 2), (0, 5), (0, 8)]),
    ("melnik_storage_tier2", "idle", "Склад Мельника · пульс медальона и золотые искры", [(0, 0), (0, 2), (0, 4), (0, 6)]),
    ("badlight_storage_tier2", "idle", "Склад Бадлайта · мерцание фонарей и синие искры", [(0, 0), (0, 2), (0, 4), (0, 6)]),
    ("melnik_well_tier2", "idle", "Скважина Мельника · пузыри, вода и вращающийся кристалл", [(0, 0), (0, 2), (0, 4), (0, 6)]),
    ("crane_lvl2", "idle", "Кран · вентиль, манометр, ведро и капли пива", [(0, 0), (0, 2), (0, 4), (0, 6)]),
    ("altar_lvl1", "idle", "Алтарь Артёма · солнечная роза, камень и искры", [(0, 0), (0, 2), (0, 4), (0, 6)]),
    ("cannon_lvl2", "idle", "Пушка · башня поворачивается (из 16 направлений)", [(0, 0), (4, 0), (8, 0), (12, 0)]),
    ("cannon_lvl2", "fire", "Пушка · выстрел: откат, пламя, пар (направление 4)", [(4, 1), (4, 2), (4, 3), (4, 4)]),
]

CELL_W = 300
CELL_H = 250
LEFT = 390
HEADER = 100
BACKGROUND = (244, 240, 232)
TEXT = (52, 40, 28)
MUTED = (116, 96, 74)


def load_manifest():
    import json

    return json.loads(MANIFEST.read_text(encoding="utf-8"))


def frame_image(manifest, asset, state, yaw, frame, bbox_cache):
    camera = manifest["camera"]
    fw, fh = [int(v) for v in camera["frame_size_px"]]
    state_spec = manifest["assets"][asset]["states"][state]
    sheet_path = ROOT / state_spec["sheet"].replace("res://", "")
    with Image.open(sheet_path) as sheet:
        frame_img = sheet.crop((frame * fw, yaw * fh, (frame + 1) * fw, (yaw + 1) * fh)).convert("RGBA")
    if asset not in bbox_cache:
        # Общая рамка персонажа/здания по всем кадрам листа, чтобы кадры не «прыгали».
        box = [fw, fh, 0, 0]
        margin = 10
        for y in range(int(state_spec["yaws"])):
            for x in range(int(state_spec["frames"])):
                part = sheet.crop((x * fw, y * fh, (x + 1) * fw, (y + 1) * fh)).convert("RGBA")
                b = part.getchannel("A").getbbox()
                if b is None:
                    continue
                box[0] = min(box[0], b[0] - margin)
                box[1] = min(box[1], b[1] - margin)
                box[2] = max(box[2], b[2] + margin)
                box[3] = max(box[3], b[3] + margin)
        bbox_cache[asset] = (max(0, box[0]), max(0, box[1]), min(fw, box[2]), min(fh, box[3]))
    return frame_img.crop(bbox_cache[asset])


def build():
    manifest = load_manifest()
    width = LEFT + len(ROWS[0][3]) * CELL_W
    height = HEADER + len(ROWS) * CELL_H + 10
    sheet = Image.new("RGBA", (width, height), BACKGROUND + (255,))
    draw = ImageDraw.Draw(sheet)
    title_font = ImageFont.truetype(str(FONT_BOLD), 34)
    subtitle_font = ImageFont.truetype(str(FONT_REGULAR), 19)
    label_font = ImageFont.truetype(str(FONT_BOLD), 17)
    draw.text((24, 14), "ЗДАНИЯ · АНИМАЦИИ ИЗ 3D-МОДЕЛЕЙ", font=title_font, fill=TEXT)
    draw.text((26, 58), "Постоянная жизнь деревни · пушка целится по 16 направлениям и стреляет", font=subtitle_font, fill=MUTED)
    bbox_cache = {}
    max_h = CELL_H - 24
    max_w = CELL_W - 18
    for row, (asset, state, label, frames_list) in enumerate(ROWS):
        y = HEADER + row * CELL_H
        # Подпись может быть длинной: переносим по словам.
        words = label.split(" ")
        lines = []
        current = ""
        for word in words:
            candidate = (current + " " + word).strip()
            box = draw.textbbox((0, 0), candidate, font=label_font)
            if box[2] - box[0] > LEFT - 48 and current:
                lines.append(current)
                current = word
            else:
                current = candidate
        if current:
            lines.append(current)
        for index, line in enumerate(lines[:3]):
            draw.text((26, y + 94 + index * 22), line, font=label_font, fill=TEXT)
        for column, (yaw, frame) in enumerate(frames_list):
            image = frame_image(manifest, asset, state, yaw, frame, bbox_cache)
            scale = min(max_w / image.width, max_h / image.height)
            rendered = image.resize((max(1, int(image.width * scale)), max(1, int(image.height * scale))), Image.Resampling.LANCZOS)
            x = LEFT + column * CELL_W
            sheet.alpha_composite(rendered, (x + (CELL_W - rendered.width) // 2, y + (CELL_H - rendered.height) // 2))
        if row < len(ROWS) - 1:
            draw.line((24, y + CELL_H - 1, width - 24, y + CELL_H - 1), fill=(218, 208, 190), width=1)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(OUT)
    CONTACT_OUT.parent.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(CONTACT_OUT)
    print("BUILDING_ANIMATION_SHEET", OUT, sheet.size)
    print("BUILDING_ANIMATION_CONTACT", CONTACT_OUT)


if __name__ == "__main__":
    build()
