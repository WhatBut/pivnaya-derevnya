"""Собирает кадры Blender в спрайт-листы воинов и пишет манифест.

Вход: blender/unit_upgrade/frames/<вид>/<вид>_d<0..3>_<состояние>_<кадр>.png
Выход: assets/units/<вид>/<вид>_d<0..3>_<состояние>.png (горизонтальная лента)
       assets/units/unit_sprites_manifest.json

Запуск:
    python tools/pack_warrior_animations.py
    python tools/pack_warrior_animations.py --preview
"""

import json
import sys
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parent.parent
BLENDER_DIR = ROOT / "blender" / "unit_upgrade"
FRAME_DIR = BLENDER_DIR / "frames"
ASSET_DIR = ROOT / "assets" / "units"
MANIFEST_PATH = ASSET_DIR / "unit_sprites_manifest.json"

WARRIORS = {
    "kirill": {"label": "Кирилл", "role": "щитоносец, танк", "height_m": 1.65},
    "egor": {"label": "Егор", "role": "стрелок пробками", "height_m": 1.78},
    "lev": {"label": "Лев", "role": "бочкобой, стенолом", "height_m": 1.85},
    "artem": {"label": "Артём", "role": "герой атаки и защиты", "height_m": 2.05},
}
STATES = ["idle", "walk", "attack", "ability", "death"]
STATE_FRAMES = {"idle": 4, "walk": 6, "attack": 6, "ability": 6, "death": 6}
DIRECTIONS = [
    {"index": 0, "name": "down_right", "label": "вниз-вправо", "facing": [1, 0], "yaw_deg": 0},
    {"index": 1, "name": "down_left", "label": "вниз-влево", "facing": [0, 1], "yaw_deg": -90},
    {"index": 2, "name": "up_left", "label": "вверх-влево", "facing": [-1, 0], "yaw_deg": 180},
    {"index": 3, "name": "up_right", "label": "вверх-вправо", "facing": [0, -1], "yaw_deg": 90},
]
DESIGN_SIZE = (256, 256)
DESIGN_ANCHOR = (128, 171)
ELEVATION_DEG = 30.0
AZIMUTH_DEG = -45.0


def parse_args():
    return "--preview" in sys.argv


def frame_source_resolution(kind, direction):
    for state in STATES:
        path = FRAME_DIR / kind / ("%s_d%d_%s_00.png" % (kind, direction, state))
        if path.is_file():
            with Image.open(path) as image:
                return image.size
    raise FileNotFoundError("Нет кадров для %s d%d" % (kind, direction))


def pack_kind(kind):
    sheets = {}
    frame_size = None
    for direction in range(4):
        frame_size = frame_source_resolution(kind, direction)
        for state in STATES:
            count = STATE_FRAMES[state]
            frames = []
            for index in range(count):
                path = FRAME_DIR / kind / ("%s_d%d_%s_%02d.png" % (kind, direction, state, index))
                if not path.is_file():
                    raise FileNotFoundError("Не хватает кадра: %s" % path)
                with Image.open(path) as image:
                    frame = image.convert("RGBA")
                    if frame.size != frame_size:
                        raise ValueError("Разный размер кадров: %s" % path)
                    frames.append(frame.copy())
                visible = frames[-1].getchannel("A").getbbox()
                if visible is None:
                    raise ValueError("Пустой кадр: %s" % path)
            sheet = Image.new("RGBA", (frame_size[0] * count, frame_size[1]), (0, 0, 0, 0))
            for index, frame in enumerate(frames):
                sheet.paste(frame, (index * frame_size[0], 0))
            target_dir = ASSET_DIR / kind
            target_dir.mkdir(parents=True, exist_ok=True)
            target = target_dir / ("%s_d%d_%s.png" % (kind, direction, state))
            sheet.save(target, optimize=True)
            sheets["d%d_%s" % (direction, state)] = "res://assets/units/%s/%s" % (kind, target.name)
        print("PACKED", kind, "direction", direction, "frame", frame_size)
    return sheets, frame_size


def main():
    make_preview = parse_args()
    if not FRAME_DIR.is_dir():
        raise SystemExit("Нет кадров: %s" % FRAME_DIR)
    manifest = {
        "generator": "blender/build_warriors.py",
        "packer": "tools/pack_warrior_animations.py",
        "camera": {
            "type": "orthographic 2:1 isometric, first sprite camera",
            "elevation_deg": ELEVATION_DEG,
            "azimuth_deg": AZIMUTH_DEG,
            "design_size_px": list(DESIGN_SIZE),
            "design_anchor_px": list(DESIGN_ANCHOR),
        },
        "states": STATES,
        "state_frames": STATE_FRAMES,
        "directions": DIRECTIONS,
        "warriors": {},
    }
    for kind, meta in WARRIORS.items():
        sheets, frame_size = pack_kind(kind)
        manifest["camera"]["frame_size_px"] = list(frame_size)
        manifest["camera"]["frame_anchor_px"] = [
            frame_size[0] * DESIGN_ANCHOR[0] / DESIGN_SIZE[0],
            frame_size[1] * DESIGN_ANCHOR[1] / DESIGN_SIZE[1],
        ]
        manifest["warriors"][kind] = {
            "label": meta["label"],
            "role": meta["role"],
            "height_m": meta["height_m"],
            "sheets": sheets,
            "pipeline_dir": "blender/unit_upgrade/warrior_%s_*" % kind,
        }
    manifest["camera"]["display_scale"] = DESIGN_SIZE[0] / float(manifest["camera"]["frame_size_px"][0])
    ASSET_DIR.mkdir(parents=True, exist_ok=True)
    MANIFEST_PATH.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("MANIFEST", MANIFEST_PATH)
    if make_preview:
        from build_warrior_contact_sheet import build_contact_sheet

        build_contact_sheet()


if __name__ == "__main__":
    main()
