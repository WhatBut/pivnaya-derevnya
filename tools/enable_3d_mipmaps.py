"""Enable mipmaps for the 3D building/decor/terrain textures after import.

Godot generates .png.import files with mipmaps disabled by default.  The 3D
sprites are displayed below 1:1 at normal camera zooms, so they need mipmaps;
their Sprite2D nodes use TEXTURE_FILTER_LINEAR_WITH_MIPMAPS.

Run once after the first ``godot --import`` and then import again::

    python tools/enable_3d_mipmaps.py
    godot --headless --path . --import --quit
"""

from pathlib import Path


WORKSPACE = Path(__file__).resolve().parent.parent


def main() -> int:
    paths = (
        list((WORKSPACE / "assets" / "buildings").glob("*.png.import"))
        + list((WORKSPACE / "assets" / "decor").glob("*.png.import"))
        + list((WORKSPACE / "assets" / "units").glob("*/*.png.import"))
        + list((WORKSPACE / "assets" / "building_anims").glob("*/*.png.import"))
        + [WORKSPACE / "assets" / "tiles" / "terrain_atlas.png.import"]
    )
    missing = [str(path) for path in paths if not path.exists()]
    if missing:
        print("No .import file yet; run 'godot --headless --path . --import --quit' first:")
        for item in missing:
            print(" ", item)
        return 1
    changed = 0
    for path in paths:
        text = path.read_text(encoding="utf-8")
        updated = text.replace("mipmaps/generate=false", "mipmaps/generate=true")
        if updated != text:
            path.write_text(updated, encoding="utf-8")
            changed += 1
    print(f"MIPMAPS: checked {len(paths)} import files, enabled in {changed}.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
