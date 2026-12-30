"""Генерация тайл-атласа карты для этапа 1.

Атлас: 4 колонки x 2 ряда, каждая плитка 64 x 32 пикселя (ромб 2:1).
  ряд 0 — центральная зона строительства (тёплый песчаник);
  ряд 1 — внешняя полоса (луг).

Это временная «простая графика»: цветные изометрические плитки с фаской,
без спрайтов. Скрипт детерминированный, его можно запускать повторно.

Запуск (Python с Pillow):
    python tools/generate_terrain_atlas.py
"""

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "assets" / "tiles" / "terrain_atlas.png"

TILE_W, TILE_H = 64, 32
COLS, ROWS = 4, 2
SS = 4  # суперсэмплинг для гладких краёв при последующем BOX-усреднении

# Ромб клетки в локальных пикселях плитки.
DIAMOND = [(32.0, 0.0), (64.0, 16.0), (32.0, 32.0), (0.0, 16.0)]


def sc(points):
    return [(x * SS, y * SS) for x, y in points]


def rgba(rgb, alpha):
    return (rgb[0], rgb[1], rgb[2], alpha)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def draw_base(draw, base):
    draw.polygon(sc(DIAMOND), fill=rgba(base, 255))


def draw_bevel(draw, highlight, shadow, hl_alpha, sh_alpha):
    # Свет сверху слева: верхние кромки светлее, нижние — темнее.
    draw.line(sc([(32.0, 1.3), (2.2, 16.0)]), fill=rgba(highlight, hl_alpha), width=int(1.25 * SS))
    draw.line(sc([(32.0, 1.3), (61.8, 16.0)]), fill=rgba(highlight, int(hl_alpha * 0.55)), width=int(1.1 * SS))
    draw.line(sc([(32.0, 30.7), (2.2, 16.0)]), fill=rgba(shadow, int(sh_alpha * 0.55)), width=int(1.1 * SS))
    draw.line(sc([(32.0, 30.7), (61.8, 16.0)]), fill=rgba(shadow, sh_alpha), width=int(1.25 * SS))


def draw_grid(draw, color, width=1.0):
    draw.line(sc(DIAMOND + [DIAMOND[0]]), fill=color, width=max(1, int(round(width * SS))))


def dot(draw, x, y, r, color):
    draw.ellipse(
        [(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS],
        fill=color,
    )


def draw_village_tile(draw, variant, base, lighter, darker):
    draw_base(draw, base)

    if variant == 2:
        # Редкие крапинки песчаника.
        speck = rgba(darker, 70)
        for x, y, r in [(24.5, 14.5, 0.9), (39.0, 19.0, 1.1), (36.5, 11.5, 0.7),
                        (28.0, 21.5, 0.8), (42.0, 15.0, 0.6)]:
            dot(draw, x, y, r, speck)
        dot(draw, 31.5, 13.5, 0.7, rgba(lighter, 95))
        dot(draw, 35.0, 21.0, 0.6, rgba(lighter, 80))
    elif variant == 3:
        # Терракотовая инкрустация — редкий нарядный камень.
        terracotta = (166, 96, 62)
        outer = [(32.0, 10.4), (38.4, 16.0), (32.0, 21.6), (25.6, 16.0)]
        inner = [(32.0, 12.0), (36.6, 16.0), (32.0, 20.0), (27.4, 16.0)]
        draw.polygon(sc(outer), fill=rgba(darker, 150))
        draw.polygon(sc(inner), fill=rgba(terracotta, 205))
        draw.line(sc([(32.0, 12.2), (27.7, 16.0), (32.0, 19.8)]),
                  fill=rgba((236, 181, 128), 125), width=int(0.8 * SS))
        dot(draw, 32.0, 16.0, 1.15, rgba((240, 214, 160), 215))
        dot(draw, 32.35, 16.35, 0.6, rgba((130, 72, 46), 140))

    draw_bevel(draw, lighter, darker, 88, 82)
    draw_grid(draw, rgba((98, 72, 44), 128))


def draw_meadow_tile(draw, variant, base, lighter, darker):
    draw_base(draw, base)

    tuft_dark = rgba((42, 65, 39), 200)
    tuft_light = rgba((135, 156, 99), 150)

    def tuft(x, y, scale=1.0, flip=1.0):
        w = max(1, int(round(1.15 * SS * scale)))
        draw.line(sc([(x, y), (x - 2.1 * flip, y - 4.0 * scale)]), fill=tuft_dark, width=w)
        draw.line(sc([(x, y), (x + 0.2 * flip, y - 5.3 * scale)]), fill=tuft_dark, width=w)
        draw.line(sc([(x, y), (x + 2.2 * flip, y - 3.4 * scale)]), fill=tuft_light, width=w)

    if variant == 2:
        tuft(24.5, 18.5, 0.95, 1.0)
        tuft(41.0, 21.0, 0.75, -1.0)
        dot(draw, 32.5, 13.0, 0.55, rgba(lighter, 105))
    elif variant == 3:
        # Полевые цветы: светлый и пыльно-розовый.
        flower_a = rgba((244, 228, 176), 235)
        flower_b = rgba((231, 164, 146), 225)
        for x, y, r, color in [(27.0, 15.0, 1.15, flower_a), (38.5, 19.5, 1.1, flower_b),
                               (34.5, 12.5, 0.8, flower_a), (23.0, 20.0, 0.75, flower_b)]:
            dot(draw, x, y, r + 0.45, rgba((44, 66, 41), 135))
            dot(draw, x, y, r, color)
            dot(draw, x - 0.25, y - 0.25, r * 0.34, rgba((255, 249, 225), 180))
    elif variant == 1:
        # Едва заметная травинка, чтобы чётные/нечётные плитки различались мягче.
        tuft(39.5, 22.0, 0.6, 1.0)

    draw_bevel(draw, lighter, darker, 75, 88)
    draw_grid(draw, rgba((33, 51, 34), 112))


def build_atlas():
    atlas = Image.new("RGBA", (TILE_W * COLS, TILE_H * ROWS), (0, 0, 0, 0))

    village = {
        "even": (216, 190, 140),
        "odd": (207, 180, 129),
        "lighter": (247, 227, 183),
        "darker": (105, 79, 51),
        "row": 0,
    }
    meadow = {
        "even": (100, 124, 78),
        "odd": (92, 116, 73),
        "lighter": (178, 194, 133),
        "darker": (31, 48, 34),
        "row": 1,
    }

    for palette in (village, meadow):
        for variant in range(COLS):
            x0 = variant * TILE_W
            y0 = palette["row"] * TILE_H
            # Рисуем в увеличенном тайле, затем уменьшаем.
            big = Image.new("RGBA", (TILE_W * SS, TILE_H * SS), (0, 0, 0, 0))
            draw = ImageDraw.Draw(big, "RGBA")
            base = palette["even"] if variant % 2 == 0 else palette["odd"]
            if palette["row"] == 0:
                draw_village_tile(draw, variant, base, palette["lighter"], palette["darker"])
            else:
                draw_meadow_tile(draw, variant, base, palette["lighter"], palette["darker"])
            tile = big.resize((TILE_W, TILE_H), Image.Resampling.BOX)
            atlas.paste(tile, (x0, y0))

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(OUT_PATH)
    print(f"Готово: {OUT_PATH} ({atlas.width}x{atlas.height})")
    return atlas


if __name__ == "__main__":
    build_atlas()
