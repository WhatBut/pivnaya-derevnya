"""Генерирует 4 варианта изометрической каменной плиты дорожки 256 x 128.

Стиль подогнан под центральную площадь: тёплый бежевый камень (средний тон
ковра площади — около 185, 163, 134), тёмные швы, лёгкий уклон света
сверху-слева и мелкая крапчатость. Одна плита занимает всю клетку 1 x 1 м;
соседние плиты разделяет общий шов. На экране текстура рисуется в размере
64 x 32 (4-кратный запас детализации), поэтому при приближении камеры до 2,2x
дорожки остаются чёткими.

Запуск:
    python tools/generate_road_tiles.py
"""

from pathlib import Path
import numpy as np
from PIL import Image


WORKSPACE = Path(__file__).resolve().parent.parent
OUT_DIR = WORKSPACE / "assets" / "decor"
SIZE = (256, 128)
SUPERSAMPLE = 4
# Средние тона взяты из ковра площади (кольцо и авеню), но с разбросом между
# четырьмя вариантами, чтобы дорожка не выглядела штампованной.
VARIANTS = [
    (190, 166, 135),
    (186, 162, 131),
    (193, 169, 138),
    (188, 164, 133),
]
JOINT_COLOR = np.array((146, 124, 96), dtype=np.float32)
EDGE_COLOR = np.array((120, 100, 76), dtype=np.float32)
SLAB_EDGE = 0.036          # ширина шва в долях клетки
BEVEL = 0.040              # ширина фаски внутри плиты


def make_tile(variant: int, size=SIZE) -> Image.Image:
    width, height = size
    big_w, big_h = width * SUPERSAMPLE, height * SUPERSAMPLE
    yy, xx = np.mgrid[0:big_h, 0:big_w].astype(np.float32)
    center_x, center_y = (big_w - 1) * 0.5, (big_h - 1) * 0.5
    dx = (xx - center_x) / (big_w * 0.5)
    dy = (yy - center_y) / (big_h * 0.5)
    u = (dx + dy) * 0.5 + 0.5
    v = (-dx + dy) * 0.5 + 0.5
    inside = (u >= 0.0) & (u <= 1.0) & (v >= 0.0) & (v <= 1.0)

    rng = np.random.default_rng(9100 + variant * 131)
    base = np.array(VARIANTS[variant % len(VARIANTS)], dtype=np.float32)
    color = np.empty((big_h, big_w, 3), dtype=np.float32)
    color[:] = base
    # Тёплый уклон: верхний угол ромба светлее нижнего.
    color *= (1.075 - 0.125 * np.clip((u + v) * 0.5, 0.0, 1.0))[..., None]

    # Низкочастотная «неоднородность камня» и мелкая зернистость.
    coarse = rng.normal(0.0, 0.022, size=(big_h // 8 + 1, big_w // 8 + 1)).astype(np.float32)
    coarse = np.asarray(
        Image.fromarray(coarse).resize((big_w, big_h), Image.Resampling.BICUBIC), dtype=np.float32
    )
    fine = rng.normal(0.0, 0.018, size=(big_h, big_w)).astype(np.float32)
    color *= (1.0 + coarse + fine)[..., None]

    # Плита: отступ от края клетки, фаска света сверху-слева и тень снизу-справа.
    distance = np.minimum(np.minimum(u, 1.0 - u), np.minimum(v, 1.0 - v))
    joint = distance < SLAB_EDGE
    bevel = (distance >= SLAB_EDGE) & (distance < SLAB_EDGE + BEVEL)
    lit = bevel & ((u < 0.5) | (v < 0.5)) & ~((u > 0.5) & (v > 0.5))
    shaded = bevel & ~lit
    color[lit] *= 1.07
    color[shaded] *= 0.94

    # Пара тонких трещин/сколов на плиту (детерминированно для каждого варианта).
    for crack_index in range(2):
        start_u = rng.uniform(0.18, 0.75)
        start_v = rng.uniform(0.2, 0.75)
        length_u = rng.uniform(0.10, 0.24) * (1.0 if rng.random() > 0.5 else -1.0)
        length_v = rng.uniform(0.08, 0.2) * (1.0 if rng.random() > 0.5 else -1.0)
        steps = 80
        for step in range(steps):
            t = step / float(steps - 1)
            crack_u = start_u + length_u * t + rng.uniform(-0.008, 0.008)
            crack_v = start_v + length_v * t + rng.uniform(-0.008, 0.008)
            px = int(round((crack_u - crack_v) * 0.5 * (big_w - 1) + center_x))
            py = int(round((crack_u + crack_v - 1.0) * 0.5 * (big_h - 1) + center_y))
            if 0 <= px < big_w and 0 <= py < big_h and not joint[py, px]:
                color[py, px] *= 0.80

    joint_shade = (0.95 + 0.06 * ((u + v) * 0.5))[..., None]
    color = np.where(joint[..., None], JOINT_COLOR * joint_shade, color)
    border = (u < 0.006) | (u > 0.994) | (v < 0.006) | (v > 0.994)
    color[border] = EDGE_COLOR
    color = np.clip(color, 0.0, 255.0)

    rgba = np.dstack((color, np.where(inside, 255.0, 0.0))).astype(np.uint8)
    image = Image.fromarray(rgba, "RGBA").resize(size, Image.Resampling.LANCZOS)
    return image


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for index in range(len(VARIANTS)):
        tile = make_tile(index)
        path = OUT_DIR / f"road_tile_{index + 1}.png"
        tile.save(path)
        print("ROAD_TILE", path, tile.size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
