"""Собирает атлас земли высокого разрешения из исходных рендеров 512 x 512.

Старый `finalize_3d_art.py` уменьшал каждый тайл-ромб до 64 x 32. Здесь тот же
центральный ромб (512 x 256) кладётся в атлас без уменьшения — 4 колонки x 2 ряда,
итого 2048 x 512. `terrain.gd` задаёт `texture_region_size = 512 x 256`, а
`TileSet.tile_size` остаётся 64 x 32, поэтому в мире тайлы занимают прежнее место,
но при приближении камеры остаются чёткими.

Запуск:
    python tools/rebuild_terrain_atlas.py
"""

from pathlib import Path
from PIL import Image


WORKSPACE = Path(__file__).resolve().parent.parent
SOURCE_DIR = WORKSPACE / "blender" / "renders" / "map"
TARGET = WORKSPACE / "assets" / "tiles" / "terrain_atlas.png"
TILE_SIZE = (512, 256)


def main() -> int:
    atlas = Image.new("RGBA", (TILE_SIZE[0] * 4, TILE_SIZE[1] * 2), (0, 0, 0, 0))
    for row, name in ((0, "sand"), (1, "grass")):
        for variant in range(4):
            source = SOURCE_DIR / f"tile_{name}_{variant}.png"
            if not source.is_file():
                print("MISSING", source)
                return 1
            image = Image.open(source).convert("RGBA")
            # В квадрате 512 x 512 ромб занимает центральные 512 x 256 px.
            image = image.crop((0, 128, 512, 384))
            atlas.paste(image, (variant * TILE_SIZE[0], row * TILE_SIZE[1]))
    TARGET.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(TARGET, optimize=True)
    print("TERRAIN_ATLAS_HD", TARGET, atlas.size, "tile", TILE_SIZE)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
