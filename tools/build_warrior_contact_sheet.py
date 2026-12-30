"""Обзорный лист 3D-воинов: четыре этапа пайплайна для каждого героя.

Запуск:
    python tools/build_warrior_contact_sheet.py
Результат: blender/warrior_assets_contact_sheet.png
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


WORKSPACE = Path(__file__).resolve().parent.parent
BLENDER = WORKSPACE / "blender"
FONT_REGULAR = WORKSPACE / "assets" / "fonts" / "AlegreyaSans-Regular.ttf"
FONT_BOLD = WORKSPACE / "assets" / "fonts" / "AlegreyaSans-Bold.ttf"
OUT = BLENDER / "warrior_assets_contact_sheet.png"

WARRIORS = [
    ("kirill", "Кирилл", "щитоносец, танк"),
    ("egor", "Егор", "стрелок пробками"),
    ("lev", "Лев", "бочкобой, стенолом"),
    ("artem", "Артём", "герой атаки и защиты"),
]
STAGES = [
    ("01_blocking", "01 · блокинг"),
    ("02_instances", "02 · детали"),
    ("03_pbr", "03 · PBR-текстуры"),
    ("04_lighting", "04 · свет и финал"),
]
CELL = 340
LABEL_HEIGHT = 48
ROW_LABEL_WIDTH = 270
HEADER = 104
BACKGROUND = (244, 240, 232)
TEXT = (52, 40, 28)
MUTED = (116, 96, 74)
TITLE = "Пивная деревня · новые 3D-воины и текстуры"
SUBTITLE = "Четыре этапа, как у построек: глиняный блокинг → детали → PBR → золотой час"


def build_contact_sheet() -> Path:
    width = ROW_LABEL_WIDTH + len(STAGES) * CELL
    height = HEADER + len(WARRIORS) * (CELL + LABEL_HEIGHT) + 18
    sheet = Image.new("RGBA", (width, height), BACKGROUND + (255,))
    draw = ImageDraw.Draw(sheet)
    title_font = ImageFont.truetype(str(FONT_BOLD), 36)
    subtitle_font = ImageFont.truetype(str(FONT_REGULAR), 20)
    row_font = ImageFont.truetype(str(FONT_BOLD), 27)
    role_font = ImageFont.truetype(str(FONT_REGULAR), 19)
    label_font = ImageFont.truetype(str(FONT_BOLD), 19)
    draw.text((24, 20), TITLE, font=title_font, fill=TEXT)
    draw.text((26, 64), SUBTITLE, font=subtitle_font, fill=MUTED)
    for row, (kind, label, role) in enumerate(WARRIORS):
        y = HEADER + row * (CELL + LABEL_HEIGHT)
        draw.text((24, y + CELL // 2 - 42), label, font=row_font, fill=TEXT)
        draw.text((24, y + CELL // 2 - 4), role, font=role_font, fill=MUTED)
        for column, (stage, caption) in enumerate(STAGES):
            source = BLENDER / "unit_upgrade" / ("warrior_%s_%s.png" % (kind, stage))
            if not source.is_file():
                raise FileNotFoundError("Нет рендера этапа: %s" % source)
            x = ROW_LABEL_WIDTH + column * CELL
            with Image.open(source) as image:
                rendered = image.convert("RGBA")
                # В кадре 1024 × 1024 персонаж занимает лишь центр (камера общая
                # со зданиями), поэтому для обзора обрезаем прозрачные поля.
                alpha_box = rendered.getchannel("A").getbbox()
                if alpha_box is not None:
                    margin = 14
                    rendered = rendered.crop((
                        max(0, alpha_box[0] - margin), max(0, alpha_box[1] - margin),
                        min(rendered.width, alpha_box[2] + margin), min(rendered.height, alpha_box[3] + margin),
                    ))
                rendered.thumbnail((CELL - 24, CELL - 24), Image.Resampling.LANCZOS)
                sheet.alpha_composite(
                    rendered,
                    (x + (CELL - rendered.width) // 2, y + (CELL - rendered.height) // 2),
                )
            box = draw.textbbox((0, 0), caption, font=label_font)
            draw.text((x + (CELL - (box[2] - box[0])) // 2, y + CELL - 10), caption, font=label_font, fill=TEXT)
    sheet.convert("RGB").save(OUT)
    print("WARRIOR_SHEET", OUT, sheet.size)
    return OUT


if __name__ == "__main__":
    build_contact_sheet()
