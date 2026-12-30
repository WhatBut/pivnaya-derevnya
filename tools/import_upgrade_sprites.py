"""Переносит обновлённые 3D-рендеры (Blender `*_upgrade/…_04_lighting.png`,
а также модульные стены `wall_upgrade/wall_*_post|arm_*_04_lighting.png`)
в игровые спрайты 512 x 512 и обновляет `sprites_manifest.json`.

Камера и композиция не меняются: рендеры выполнены той же ортокамерой 2:1.
Логическая вёрстка остаётся в растре 256 x 256 (якорь 128, 171), а манифест
хранит фактические координаты 512-растра: 90.509668 px/м, якорь (256, 342).
В игре текстура масштабируется на 0,5, поэтому здания занимают прежние клетки,
но при приближении 2,2x остаются чёткими. Уменьшение идёт с предумножением
альфы (LANCZOS), чтобы по краям не появлялась тёмная кайма.

Запуск (после рендеров Blender):
    python tools/import_upgrade_sprites.py
"""

from pathlib import Path
import json
import shutil

import numpy as np
from PIL import Image


WORKSPACE = Path(__file__).resolve().parent.parent
BLENDER = WORKSPACE / "blender"
SPRITES = WORKSPACE / "assets" / "buildings"
MANIFEST = SPRITES / "sprites_manifest.json"
BACKUP = BLENDER / "renders" / "legacy_game_sprites_256"

## Игровые текстуры теперь 512 x 512: при максимальном приближении 2,2x
## спрайт почти не растягивается. Логическая вёрстка (якорь 128, 171 и
## art_top_px в 256-пиксельном растре) остаётся прежней и пересчитывается
## в world_art_top_px()/display_scale() в building_sprites.gd.
TARGET_SIZE = (512, 512)
DESIGN_SIZE = (256, 256)

# имя спрайта -> файл рендера относительно blender/
SOURCES = {
    "brewery_lvl1": "brewery_upgrade/04_lighting.png",
    "brewery_lvl2": "brewery_upgrade/brewery_lvl2_04_lighting.png",
    "bar_lvl1": "bar_upgrade/bar_l1_04_lighting.png",
    "bar_lvl2": "bar_upgrade/bar_l2_04_lighting.png",
    "melnik_storage_tier1": "storage_upgrade/melnik_storage_t1_04_lighting.png",
    "melnik_storage_tier2": "storage_upgrade/melnik_storage_t2_04_lighting.png",
    "melnik_storage_tier3": "storage_upgrade/melnik_storage_t3_04_lighting.png",
    "badlight_storage_tier1": "storage_upgrade/badlight_storage_t1_04_lighting.png",
    "badlight_storage_tier2": "storage_upgrade/badlight_storage_t2_04_lighting.png",
    "badlight_storage_tier3": "storage_upgrade/badlight_storage_t3_04_lighting.png",
    "melnik_well_tier1": "well_upgrade/melnik_well_t1_04_lighting.png",
    "melnik_well_tier2": "well_upgrade/melnik_well_t2_04_lighting.png",
    "badlight_well_tier1": "well_upgrade/badlight_well_t1_04_lighting.png",
    "badlight_well_tier2": "well_upgrade/badlight_well_t2_04_lighting.png",
    "cannon_lvl1": "cannon_upgrade/cannon_l1_04_lighting.png",
    "cannon_lvl2": "cannon_upgrade/cannon_l2_04_lighting.png",
    "crane_lvl1": "crane_upgrade/crane_l1_04_lighting.png",
    "crane_lvl2": "crane_upgrade/crane_l2_04_lighting.png",
    "altar_lvl1": "altar_upgrade/altar_04_lighting.png",
    "wall_lvl1": "wall_upgrade/wall_yellow_post_04_lighting.png",
    "wall_lvl2": "wall_upgrade/wall_blue_post_04_lighting.png",
}

# Стены теперь модульные: тумба в центре клетки и секции-лучи к соседям.
# Сеть стен занимает всю клетку 1x1, логическая клетка — тоже 1x1.
VISUAL_FOOTPRINT_M = {
    "wall_lvl1": [1.0, 1.0],
    "wall_lvl2": [1.0, 1.0],
}

# Дополнительные спрайты стен: четыре низкие секции к соседям (+x, -x, +y, -y).
# В kinds они не входят (уровень стены по-прежнему выбирает тумбу wall_lvl1/2),
# а BuildingView подгружает их по имени wall_arm_{xp|xn|yp|yn}_lvl{1|2}.png.
ARM_SOURCES = {
    "wall_arm_xp_lvl1": "wall_upgrade/wall_yellow_arm_xp_04_lighting.png",
    "wall_arm_xn_lvl1": "wall_upgrade/wall_yellow_arm_xn_04_lighting.png",
    "wall_arm_yp_lvl1": "wall_upgrade/wall_yellow_arm_yp_04_lighting.png",
    "wall_arm_yn_lvl1": "wall_upgrade/wall_yellow_arm_yn_04_lighting.png",
    "wall_arm_xp_lvl2": "wall_upgrade/wall_blue_arm_xp_04_lighting.png",
    "wall_arm_xn_lvl2": "wall_upgrade/wall_blue_arm_xn_04_lighting.png",
    "wall_arm_yp_lvl2": "wall_upgrade/wall_blue_arm_yp_04_lighting.png",
    "wall_arm_yn_lvl2": "wall_upgrade/wall_blue_arm_yn_04_lighting.png",
    "wall_straight_x_lvl1": "wall_upgrade/wall_yellow_straight_x_04_lighting.png",
    "wall_straight_y_lvl1": "wall_upgrade/wall_yellow_straight_y_04_lighting.png",
    "wall_straight_x_lvl2": "wall_upgrade/wall_blue_straight_x_04_lighting.png",
    "wall_straight_y_lvl2": "wall_upgrade/wall_blue_straight_y_04_lighting.png",
}
ARM_LABELS = {
    "wall_arm_xp_lvl1": "жёлтая стена, низкая секция +x",
    "wall_arm_xn_lvl1": "жёлтая стена, низкая секция -x",
    "wall_arm_yp_lvl1": "жёлтая стена, низкая секция +y",
    "wall_arm_yn_lvl1": "жёлтая стена, низкая секция -y",
    "wall_arm_xp_lvl2": "синяя стена, низкая секция +x",
    "wall_arm_xn_lvl2": "синяя стена, низкая секция -x",
    "wall_arm_yp_lvl2": "синяя стена, низкая секция +y",
    "wall_arm_yn_lvl2": "синяя стена, низкая секция -y",
    "wall_straight_x_lvl1": "жёлтая стена, цельная прямая плита вдоль x",
    "wall_straight_y_lvl1": "жёлтая стена, цельная прямая плита вдоль y",
    "wall_straight_x_lvl2": "синяя стена, цельная прямая плита вдоль x",
    "wall_straight_y_lvl2": "синяя стена, цельная прямая плита вдоль y",
}


def downsample_premultiplied(image: Image.Image, size: tuple[int, int]) -> Image.Image:
    """Уменьшение RGBA с предумножением цвета на альфу (без тёмной каймы)."""
    rgba = image.convert("RGBA")
    source = np.asarray(rgba, dtype=np.float32) / 255.0
    alpha = source[..., 3:4]
    rgb_premultiplied = Image.fromarray(
        np.uint8(np.clip(source[..., :3] * alpha * 255.0 + 0.5, 0.0, 255.0)), "RGB"
    )
    alpha_channel = Image.fromarray(np.uint8(alpha[..., 0] * 255.0 + 0.5), "L")
    rgb_small = np.asarray(rgb_premultiplied.resize(size, Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    alpha_small = np.asarray(alpha_channel.resize(size, Image.Resampling.LANCZOS), dtype=np.float32) / 255.0
    unpremultiplied = np.zeros((size[1], size[0], 4), dtype=np.float32)
    mask = alpha_small > 1.0 / 510.0
    unpremultiplied[..., :3][mask] = rgb_small[mask] / alpha_small[mask][:, None]
    unpremultiplied[..., :3] = np.clip(unpremultiplied[..., :3], 0.0, 1.0)
    unpremultiplied[..., 3] = alpha_small
    return Image.fromarray(np.uint8(unpremultiplied * 255.0 + 0.5), "RGBA")


def main() -> int:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    sprites = manifest["sprites"]
    # Старые секции x/y с зеркальным поворотом больше не используются.
    for obsolete in ("wall_arm_x_lvl1", "wall_arm_y_lvl1", "wall_arm_x_lvl2", "wall_arm_y_lvl2"):
        sprites.pop(obsolete, None)
    known_sources = set(SOURCES) | set(ARM_SOURCES)
    missing = [key for key in sprites if key not in known_sources]
    if missing:
        print("NO SOURCE FOR:", missing)
        return 1

    BACKUP.mkdir(parents=True, exist_ok=True)
    all_sources = dict(SOURCES)
    all_sources.update(ARM_SOURCES)
    for key, relative in all_sources.items():
        source_path = BLENDER / relative
        if not source_path.is_file():
            print("MISSING RENDER:", source_path)
            return 1
        target_path = SPRITES / f"{key}.png"
        if target_path.is_file() and not (BACKUP / target_path.name).exists():
            shutil.copy2(target_path, BACKUP / target_path.name)
        with Image.open(source_path) as render:
            if render.size != (1024, 1024):
                print("UNEXPECTED RENDER SIZE:", source_path, render.size)
                return 1
            small = downsample_premultiplied(render, TARGET_SIZE)
        small.save(target_path)
        bbox = list(small.getchannel("A").getbbox())
        entry = sprites.setdefault(key, {})
        entry["texture"] = f"res://assets/buildings/{key}.png"
        entry["source"] = relative
        if key in ARM_LABELS:
            entry["label"] = ARM_LABELS[key]
        entry["alpha_bbox_px"] = bbox
        entry["art_top_px"] = bbox[1]
        entry["anchor_px"] = [256, 342]
        entry["texture_size_px"] = [512, 512]
        if key in VISUAL_FOOTPRINT_M:
            entry["visual_footprint_m"] = VISUAL_FOOTPRINT_M[key]
        print(f"{key}: bbox={bbox} art_top={bbox[1]}")

    manifest["description"] = (
        "3D-rendered village sprites, shared orthographic 2:1 camera; runtime textures "
        "512x512, logical layout raster 256x256 (anchor 128,171); final lighting stage; "
        "wall posts + 8 low connector segments + 4 seamless full-cell straight tiles for modular connected walls"
    )
    manifest["postprocess"] = {"resample": "LANCZOS (premultiplied alpha)", "contrast": 1.0, "saturation": 1.0}
    manifest["source_pipeline"] = "blender/build_*_upgrade.py, final *_04_lighting.png"
    camera = manifest.setdefault("camera", {})
    camera["texture_size_px"] = [512, 512]
    camera["base_anchor_px"] = [256, 342]
    camera["pixels_per_metre"] = 90.50966799187809
    camera["design_texture_size_px"] = [DESIGN_SIZE[0], DESIGN_SIZE[1]]
    camera["design_base_anchor_px"] = [128, 171]
    camera["design_pixels_per_metre"] = 45.25483399593904
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("MANIFEST UPDATED", MANIFEST)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
