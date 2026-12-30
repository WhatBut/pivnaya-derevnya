"""Готовит раздельные слои площади из исходного 3D-рендера.

`plaza_avenues_square.png` (4096 x 4096) содержит площадь с авеню в центральном
кадре 3840 x 1920. Скрипт забирает этот кадр в полном разрешении 2x относительно
игрового оверлея 1920 x 960 и делит его по радиусу в клетках:

* `assets/decor/plaza_circle.png`   — круг площади (радиус до 7,78 клетки);
* `assets/decor/plaza_avenues.png`  — только четыре авеню (радиус больше 7,78).

Так круг можно включать и выключать в игре, а авеню остаются на месте.
Запуск:
    python tools/split_plaza_layers.py
"""

from pathlib import Path
import numpy as np
from PIL import Image, ImageEnhance


WORKSPACE = Path(__file__).resolve().parent.parent
SOURCE = WORKSPACE / "blender" / "renders" / "map" / "plaza_avenues_square.png"
OUT_DIR = WORKSPACE / "assets" / "decor"
SPLIT_RADIUS_CELLS = 7.78
# В игровом оверлее 30 x 30 клеток: 1920 x 960; здесь в 2 раза больше.
CELL_HALF_WIDTH_PX = 64.0
CELL_HALF_HEIGHT_PX = 32.0


def main() -> int:
    if not SOURCE.is_file():
        print("MISSING SOURCE:", SOURCE)
        return 1
    image = Image.open(SOURCE).convert("RGBA").crop((128, 1088, 3968, 3008))
    if image.size != (3840, 1920):
        print("UNEXPECTED CROP:", image.size)
        return 1
    alpha = image.getchannel("A")
    rgb = ImageEnhance.Contrast(image.convert("RGB")).enhance(1.04)
    rgb = ImageEnhance.Color(rgb).enhance(1.05)
    image = Image.merge("RGBA", (*rgb.split(), alpha))

    arr = np.asarray(image, dtype=np.uint8).copy()
    height, width = arr.shape[:2]
    yy, xx = np.mgrid[0:height, 0:width].astype(np.float32)
    dx = (xx + 0.5) - width * 0.5
    dy = (yy + 0.5) - height * 0.5
    # Обратное изометрическое преобразование: пиксель -> клетки от центра.
    cell_x = dx / (CELL_HALF_WIDTH_PX * 2.0) + dy / (CELL_HALF_HEIGHT_PX * 2.0)
    cell_y = -dx / (CELL_HALF_WIDTH_PX * 2.0) + dy / (CELL_HALF_HEIGHT_PX * 2.0)
    radius = np.sqrt(cell_x * cell_x + cell_y * cell_y)
    circle_mask = radius <= SPLIT_RADIUS_CELLS
    avenues_mask = radius > SPLIT_RADIUS_CELLS

    circle = arr.copy()
    circle[~circle_mask, 3] = 0
    avenues = arr.copy()
    avenues[~avenues_mask, 3] = 0

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    circle_path = OUT_DIR / "plaza_circle.png"
    avenues_path = OUT_DIR / "plaza_avenues.png"
    Image.fromarray(circle, "RGBA").save(circle_path, optimize=True)
    Image.fromarray(avenues, "RGBA").save(avenues_path, optimize=True)
    print("PLAZA_CIRCLE", circle_path, arr.shape[1], arr.shape[0], "alpha", Image.open(circle_path).getchannel("A").getbbox())
    print("PLAZA_AVENUES", avenues_path, arr.shape[1], arr.shape[0], "alpha", Image.open(avenues_path).getchannel("A").getbbox())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
