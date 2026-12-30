"""Собирает обзорный лист итоговых рендеров (21 спрайт построек, стены 40%
клетки, Пивоварня L2 с синей глазурью, кипарис и олива).

Запуск:
    python tools/build_contact_sheet.py
Результат: blender/final_assets_contact_sheet.png
"""

from pathlib import Path
from PIL import Image, ImageDraw, ImageFont


WORKSPACE = Path(__file__).resolve().parent.parent
BLENDER = WORKSPACE / "blender"
FONT_REGULAR = WORKSPACE / "assets" / "fonts" / "AlegreyaSans-Regular.ttf"
FONT_BOLD = WORKSPACE / "assets" / "fonts" / "AlegreyaSans-Bold.ttf"
OUT = BLENDER / "final_assets_contact_sheet.png"

ITEMS = [
    ("brewery_upgrade/04_lighting.png", "Пивоварня · L1"),
    ("brewery_upgrade/brewery_lvl2_04_lighting.png", "Пивоварня · L2 (синяя глазурь)"),
    ("bar_upgrade/bar_l1_04_lighting.png", "Бар · L1"),
    ("bar_upgrade/bar_l2_04_lighting.png", "Бар · L2"),
    ("storage_upgrade/melnik_storage_t1_04_lighting.png", "Склад Мельника · T1"),
    ("storage_upgrade/melnik_storage_t2_04_lighting.png", "Склад Мельника · T2"),
    ("storage_upgrade/melnik_storage_t3_04_lighting.png", "Склад Мельника · T3"),
    ("storage_upgrade/badlight_storage_t1_04_lighting.png", "Склад Бадлайта · T1"),
    ("storage_upgrade/badlight_storage_t2_04_lighting.png", "Склад Бадлайта · T2"),
    ("storage_upgrade/badlight_storage_t3_04_lighting.png", "Склад Бадлайта · T3"),
    ("well_upgrade/melnik_well_t1_04_lighting.png", "Скважина Мельника · T1"),
    ("well_upgrade/melnik_well_t2_04_lighting.png", "Скважина Мельника · T2"),
    ("well_upgrade/badlight_well_t1_04_lighting.png", "Скважина Бадлайта · T1"),
    ("well_upgrade/badlight_well_t2_04_lighting.png", "Скважина Бадлайта · T2"),
    ("cannon_upgrade/cannon_l1_04_lighting.png", "Пушка · L1"),
    ("cannon_upgrade/cannon_l2_04_lighting.png", "Пушка · L2"),
    ("crane_upgrade/crane_l1_04_lighting.png", "Кран · L1"),
    ("crane_upgrade/crane_l2_04_lighting.png", "Кран · L2"),
    ("altar_upgrade/altar_04_lighting.png", "Алтарь Артёма"),
    ("wall_upgrade/wall_yellow_post_04_lighting.png", "Жёлтая стена · тумба"),
    ("wall_upgrade/wall_blue_post_04_lighting.png", "Синяя стена · тумба"),
    ("wall_upgrade/wall_yellow_arm_xp_04_lighting.png", "Жёлтая стена · низкая секция"),
    ("wall_upgrade/wall_blue_arm_xp_04_lighting.png", "Синяя стена · низкая секция"),
    ("wall_upgrade/wall_yellow_straight_x_04_lighting.png", "Жёлтая стена · прямая плита"),
    ("wall_upgrade/wall_blue_straight_x_04_lighting.png", "Синяя стена · прямая плита"),
    ("decor_upgrade/cypress_2.png", "Кипарис · новый декор"),
    ("decor_upgrade/olive_2.png", "Олива · новый декор"),
    ("rubble_upgrade/rubble_1_1.png", "Обломки · 1×1"),
    ("rubble_upgrade/rubble_2_1.png", "Обломки · 2×2"),
    ("rubble_upgrade/rubble_3_1.png", "Обломки · 3×3"),
    ("rubble_upgrade/rubble_4_1.png", "Обломки · 4×4"),
]

COLUMNS = 5
CELL = 300
LABEL_HEIGHT = 46
HEADER = 86
BACKGROUND = (244, 240, 232)
TEXT = (52, 40, 28)
TITLE = "Пивная деревня · итоговые рендеры Blender"


def main() -> int:
    rows = (len(ITEMS) + COLUMNS - 1) // COLUMNS
    width = COLUMNS * CELL
    height = HEADER + rows * (CELL + LABEL_HEIGHT) + 20
    sheet = Image.new("RGBA", (width, height), BACKGROUND + (255,))
    draw = ImageDraw.Draw(sheet)
    title_font = ImageFont.truetype(str(FONT_BOLD), 34)
    label_font = ImageFont.truetype(str(FONT_REGULAR), 21)
    draw.text((24, 22), TITLE, font=title_font, fill=TEXT)
    for index, (relative, label) in enumerate(ITEMS):
        source = BLENDER / relative
        if not source.is_file():
            print("MISSING", source)
            return 1
        column = index % COLUMNS
        row = index // COLUMNS
        x = column * CELL
        y = HEADER + row * (CELL + LABEL_HEIGHT)
        with Image.open(source) as image:
            rendered = image.convert("RGBA")
            # Превью 280 × 280 с предумножением альфы на кремовом фоне.
            rendered.thumbnail((280, 280), Image.Resampling.LANCZOS)
            tile = Image.new("RGBA", (280, 280), BACKGROUND + (255,))
            tile.alpha_composite(rendered, ((280 - rendered.width) // 2, (280 - rendered.height) // 2))
            sheet.alpha_composite(tile, (x + (CELL - 280) // 2, y + (CELL - 280) // 2))
        box = draw.textbbox((0, 0), label, font=label_font)
        text_width = box[2] - box[0]
        draw.text((x + (CELL - text_width) // 2, y + CELL - 4), label, font=label_font, fill=TEXT)
    sheet.convert("RGB").save(OUT)
    print("SHEET", OUT, sheet.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
