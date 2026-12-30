"""Переносит обновлённые спрайты кипарисов, олив и кашпо в `assets/decor/`
и обновляет `decor_manifest.json`.

Деревья (рендеры 1024 x 1024) и кашпо (768 x 768) уменьшаются до 512 x 512 с
предумножением альфы. В манифесте — фактические координаты 512-растра (якорь
256, 342); `decor_layer.gd` рисует их в логическом растре 256 x 256 (якорь 128, 171).
Камера и масштаб совпадают со спрайтами построек, поэтому декор стоит на клетках
без подгонки.

Запуск:
    python tools/import_decor_upgrade.py
"""

from pathlib import Path
import json
import shutil

from PIL import Image

from import_upgrade_sprites import downsample_premultiplied


WORKSPACE = Path(__file__).resolve().parent.parent
BLENDER = WORKSPACE / "blender"
DECOR = WORKSPACE / "assets" / "decor"
MANIFEST = DECOR / "decor_manifest.json"
BACKUP = BLENDER / "renders" / "legacy_game_sprites_256" / "decor"
TARGET_SIZE = (512, 512)

SPRITES = {
    "cypress_1": "decor_upgrade/cypress_1.png",
    "cypress_2": "decor_upgrade/cypress_2.png",
    "cypress_3": "decor_upgrade/cypress_3.png",
    "olive_1": "decor_upgrade/olive_1.png",
    "olive_2": "decor_upgrade/olive_2.png",
    "olive_3": "decor_upgrade/olive_3.png",
    "planter_1": "renders/map/planter_1.png",
    "planter_2": "renders/map/planter_2.png",
}


def main() -> int:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    sprites = manifest.setdefault("sprites", {})
    BACKUP.mkdir(parents=True, exist_ok=True)
    for key, relative in SPRITES.items():
        source = BLENDER / relative
        if not source.is_file():
            print("MISSING RENDER:", source)
            return 1
        target = DECOR / f"{key}.png"
        if target.is_file() and not (BACKUP / target.name).exists():
            shutil.copy2(target, BACKUP / target.name)
        with Image.open(source) as render:
            if render.size[0] != render.size[1] or render.size[0] < 512:
                print("UNEXPECTED RENDER SIZE:", source, render.size)
                return 1
            small = downsample_premultiplied(render, TARGET_SIZE)
        small.save(target)
        bbox = list(small.getchannel("A").getbbox())
        entry = sprites.setdefault(key, {})
        entry["texture"] = f"res://assets/decor/{key}.png"
        entry["source"] = relative
        entry["alpha_bbox_px"] = bbox
        entry["art_top_px"] = bbox[1]
        entry["reference_height_px"] = 342 - bbox[1]
        entry["anchor_px"] = [256, 342]
        entry["texture_size_px"] = [512, 512]
        print(f"{key}: bbox={bbox} reference_height={342 - bbox[1]}")
    manifest["description"] = (
        "Village decor sprites rendered with the shared 2:1 sprite camera; runtime "
        "textures 512x512, logical layout raster 256x256 (anchor 128,171); "
        "layered cypresses and olive trees from blender/build_decor_upgrade.py"
    )
    manifest["logical_design_px"] = [256, 256, 128, 171]
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("DECOR MANIFEST UPDATED", MANIFEST)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
