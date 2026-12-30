"""Add the blue ceremonial banners and render the level-2 brewery sprite.

Run:
    blender --background --python blender/build_brewery_lvl2.py

Starts from the prepared level-1 export, adds only new flag geometry (the
brewery model itself is untouched), saves a separate .blend and renders a
transparent 1024 px source with the template camera and lights.
"""

import math
import os
import sys

import bpy


HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import village_kit as K  # noqa: E402


WORKSPACE = os.path.dirname(HERE)
LEVEL1 = os.path.join(HERE, "brewery_lvl1_export.blend")
LEVEL2 = os.path.join(HERE, "brewery_lvl2_export.blend")
SOURCE = os.path.join(HERE, "brewery_lvl2_source_1024.png")


def add_banner_poles(scene):
    K.init_palette()
    M = K.M
    collection = bpy.data.collections.new("Level2_BlueBanners")
    scene.collection.children.link(collection)
    root = bpy.data.objects.new("Level2_BlueBanners_ROOT", None)
    root.empty_display_type = "PLAIN_AXES"
    collection.objects.link(root)
    K.set_target(collection, root)
    pole_base = 0.24
    pole_height = 2.84
    z_rod = 2.73
    for label, sx, sy, axis in (("L", -1, -1, "x"), ("R", 1, 1, "y")):
        px, py = sx * 1.90, sy * 1.90
        K.cyl(f"BluePole_{label}", (px, py, pole_base + pole_height * 0.5), 0.034, pole_height, M.gold, vertices=16)
        K.torus(f"BluePole_Foot_{label}", (px, py, pole_base + 0.035), 0.065, 0.026, M.gold_dark, major_segments=22, minor_segments=7)
        K.torus(f"BluePole_Collar_{label}", (px, py, z_rod + 0.04), 0.052, 0.026, M.gold_dark, major_segments=22, minor_segments=7)
        K.sphere(f"BluePole_Finial_{label}", (px, py, pole_base + pole_height + 0.065), 0.085, M.gold, scale=(1.0, 1.0, 1.1), segments=20, rings=10)
        K.cyl(f"BluePole_Tip_{label}", (px, py, pole_base + pole_height + 0.18), 0.015, 0.14, M.gold, vertices=10)
        if axis == "x":
            rod_a = (px, py, z_rod)
            rod_b = (px + 0.45, py, z_rod)
            cloth_center = (px + 0.235, py - 0.035, z_rod - 0.34)
            cloth_size = (0.40, 0.038, 0.62)
            trim_center = (px + 0.235, py - 0.06, z_rod - 0.665)
            trim_size = (0.41, 0.024, 0.045)
            edge_a = (px + 0.050, py - 0.06, z_rod - 0.34)
            edge_b = (px + 0.420, py - 0.06, z_rod - 0.34)
            emblem = (px + 0.235, py - 0.066, z_rod - 0.30)
            emblem_scale = (1.0, 0.34, 1.0)
        else:
            rod_a = (px, py, z_rod)
            rod_b = (px, py - 0.45, z_rod)
            cloth_center = (px + 0.035, py - 0.235, z_rod - 0.34)
            cloth_size = (0.038, 0.40, 0.62)
            trim_center = (px + 0.06, py - 0.235, z_rod - 0.665)
            trim_size = (0.024, 0.41, 0.045)
            edge_a = (px + 0.06, py - 0.050, z_rod - 0.34)
            edge_b = (px + 0.06, py - 0.420, z_rod - 0.34)
            emblem = (px + 0.066, py - 0.235, z_rod - 0.30)
            emblem_scale = (0.34, 1.0, 1.0)
        K.cyl_between(f"BlueBanner_Rod_{label}", rod_a, rod_b, 0.026, M.gold, vertices=12)
        K.sphere(f"BlueBanner_RodCap_{label}", rod_b, 0.052, M.gold, segments=18, rings=9)
        K.box(f"BlueBanner_Cloth_{label}", cloth_center, cloth_size, M.blue_cloth, bevel=0.018)
        K.box(f"BlueBanner_Trim_{label}", trim_center, trim_size, M.gold, bevel=0.012)
        # Two narrow gold edges and a golden lozenge emblem.
        if axis == "x":
            K.box(f"BlueBanner_EdgeA_{label}", edge_a, (0.022, 0.022, 0.58), M.gold, bevel=0.008)
            K.box(f"BlueBanner_EdgeB_{label}", edge_b, (0.022, 0.022, 0.58), M.gold, bevel=0.008)
        else:
            K.box(f"BlueBanner_EdgeA_{label}", edge_a, (0.022, 0.022, 0.58), M.gold, bevel=0.008)
            K.box(f"BlueBanner_EdgeB_{label}", edge_b, (0.022, 0.022, 0.58), M.gold, bevel=0.008)
        K.sphere(f"BlueBanner_Star_{label}", emblem, 0.080, M.gold, scale=emblem_scale, segments=20, rings=10)
        # Small golden tassels at the bottom corners.
        for tassel in (-1, 1):
            if axis == "x":
                tp = (px + 0.235 + tassel * 0.185, py - 0.035, z_rod - 0.725)
            else:
                tp = (px + 0.035, py - 0.235 + tassel * 0.185, z_rod - 0.725)
            K.sphere(f"BlueBanner_Tassel_{label}_{tassel}", tp, 0.035, M.gold, scale=(0.8, 0.8, 1.5), segments=14, rings=8)
    # Draw the new bunting on top of the existing model hierarchy.
    root.parent = bpy.data.objects.get("Brewery_Root")
    return collection


def main():
    bpy.ops.wm.open_mainfile(filepath=LEVEL1)
    scene = bpy.context.scene
    add_banner_poles(scene)
    scene.render.resolution_x = 1024
    scene.render.resolution_y = 1024
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True
    scene.render.filepath = SOURCE
    # Metadata on the existing root records the new material set without touching the model.
    old_root = bpy.data.objects.get("Brewery_Root")
    if old_root is not None:
        old_root["sprite_level"] = 2
        old_root["level2_blue_banners"] = True
    bpy.ops.wm.save_as_mainfile(filepath=LEVEL2, check_existing=False)
    bpy.ops.render.render(write_still=True)
    print("BREWERY_LVL2_RENDERED", SOURCE)


if __name__ == "__main__":
    main()
