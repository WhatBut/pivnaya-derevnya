"""Собирает кадры анимаций зданий в спрайт-листы и пишет манифест.

Вход:  blender/building_anims/frames/<asset>/<state>_y<yaw>_<frame>.png
Выход: assets/building_anims/<asset>/<asset>_<state>.png
       assets/building_anims/building_animations_manifest.json

Лист — сетка: столбцы = кадры, строки = направления поворота (yaws).
У обычных зданий yaws = 1; у пушки 16 направлений башни.

Запуск:
    python tools/pack_building_animations.py
"""

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parent.parent
CONFIG_PATH = ROOT / "blender" / "building_animations_config.json"
FRAME_DIR = ROOT / "blender" / "building_anims" / "frames"
ASSET_DIR = ROOT / "assets" / "building_anims"
MANIFEST_PATH = ASSET_DIR / "building_animations_manifest.json"


def main():
    config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    frame_size = tuple(int(v) for v in config["frame_size_px"])
    manifest = {
        "schema": config.get("schema", 1),
        "generator": "blender/build_building_animations.py",
        "packer": "tools/pack_building_animations.py",
        "camera": {
            "type": "orthographic 2:1 isometric, same first sprite camera as buildings",
            "frame_size_px": list(frame_size),
            "frame_anchor_px": [float(v) for v in config["frame_anchor_px"]],
            "design_size_px": list(config["design_size_px"]),
            "design_anchor_px": [float(v) for v in config["design_anchor_px"]],
            "display_scale": float(config["display_scale"]),
        },
        "assets": {},
    }
    total_frames = 0
    total_sheets = 0
    for asset, spec in config["assets"].items():
        states_out = {}
        for state, state_spec in spec["states"].items():
            frames = int(state_spec["frames"])
            yaws = int(state_spec["yaws"])
            sheet = Image.new("RGBA", (frame_size[0] * frames, frame_size[1] * yaws), (0, 0, 0, 0))
            for yaw in range(yaws):
                for frame in range(frames):
                    path = FRAME_DIR / asset / ("%s_y%02d_%02d.png" % (state, yaw, frame))
                    if not path.is_file():
                        raise FileNotFoundError("Не хватает кадра: %s" % path)
                    with Image.open(path) as image:
                        rendered = image.convert("RGBA")
                        if rendered.size != frame_size:
                            raise ValueError("Кадр %s имеет размер %s вместо %s" % (path, rendered.size, frame_size))
                        if rendered.getchannel("A").getbbox() is None:
                            raise ValueError("Пустой кадр: %s" % path)
                        sheet.paste(rendered, (frame * frame_size[0], yaw * frame_size[1]))
                    total_frames += 1
            target_dir = ASSET_DIR / asset
            target_dir.mkdir(parents=True, exist_ok=True)
            target = target_dir / ("%s_%s.png" % (asset, state))
            sheet.save(target, optimize=True)
            total_sheets += 1
            state_out = {
                "frames": frames,
                "fps": float(state_spec["fps"]),
                "yaws": yaws,
                "sheet": "res://assets/building_anims/%s/%s" % (asset, target.name),
            }
            if yaws > 1:
                state_out["yaw_step_deg"] = 360.0 / float(yaws)
            states_out[state] = state_out
            print("PACKED", asset, state, "frames", frames, "yaws", yaws)
        manifest["assets"][asset] = {
            "kind": spec["kind"],
            "level": int(spec["level"]),
            "label": spec["label"],
            "resource": spec.get("resource", ""),
            "animator": spec["animator"],
            "states": states_out,
        }
    ASSET_DIR.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("MANIFEST", MANIFEST_PATH)
    print("TOTAL", total_sheets, "sheets", total_frames, "frames")


if __name__ == "__main__":
    main()
