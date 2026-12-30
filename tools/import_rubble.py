"""Импорт 3D-спрайтов обломков: 1024 -> 512, предумноженная альфа LANCZOS.

Результат: assets/decor/rubble_{size}_{variant}.png (size 1..4, variant 1..2)
и раздел "rubble" в decor_manifest.json. В игре RubbleView выбирает спрайт по
размеру следа разрушенной постройки и по её id.

Запуск:
    python tools/import_rubble.py
"""

from pathlib import Path
import json

from PIL import Image

from import_upgrade_sprites import downsample_premultiplied


WORKSPACE = Path(__file__).resolve().parent.parent
BLENDER = WORKSPACE / "blender" / "rubble_upgrade"
DECOR = WORKSPACE / "assets" / "decor"
MANIFEST = DECOR / "decor_manifest.json"
TARGET_SIZE = (512, 512)


def main() -> int:
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    entries = manifest.setdefault("rubble", {})
    for size in (1, 2, 3, 4):
        for variant in (1, 2):
            key = f"rubble_{size}_{variant}"
            source = BLENDER / f"rubble_{size}_{variant}.png"
            if not source.is_file():
                print("MISSING", source)
                return 1
            with Image.open(source) as render:
                if render.size != (1024, 1024):
                    print("UNEXPECTED RENDER SIZE", source, render.size)
                    return 1
                small = downsample_premultiplied(render, TARGET_SIZE)
            target = DECOR / f"{key}.png"
            small.save(target)
            bbox = list(small.getchannel("A").getbbox())
            entries[key] = {
                "texture": f"res://assets/decor/{key}.png",
                "source": f"rubble_upgrade/rubble_{size}_{variant}.png",
                "size_cells": [size, size],
                "variant": variant,
                "alpha_bbox_px": bbox,
                "art_top_px": bbox[1],
                "anchor_px": [256, 342],
                "texture_size_px": [512, 512],
            }
            print(f"{key}: bbox={bbox}")
    manifest["rubble_note"] = (
        "3D rubble sprites with beer puddles; selected by footprint size and building id in rubble_view.gd"
    )
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("RUBBLE MANIFEST UPDATED", MANIFEST)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
