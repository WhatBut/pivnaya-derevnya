"""Build and render the complete 3D building set for the village.

Examples:
    blender --background --factory-startup --python blender/build_village_buildings.py -- --only bar --res 512 --samples 24 --preview
    blender --background --factory-startup --python blender/build_village_buildings.py -- --only all --save

The models use ``sprite_template.blend``: orthographic 2:1 camera, same lights,
base-plane centre at the origin and the anchor at (128, 171) in the 256 px
texture.  Every rendered model is kept in the saved master file on a grid.
"""

from __future__ import annotations

import argparse
import math
import os
import sys
import time

import bpy
from mathutils import Vector


HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import village_kit as K  # noqa: E402


WORKSPACE = os.path.dirname(HERE)
TEMPLATE = os.path.join(HERE, "sprite_template.blend")
RENDERS = os.path.join(HERE, "renders")
MODEL_PREVIEWS = os.path.join(HERE, "model_previews")
MASTER = os.path.join(HERE, "village_models.blend")


def args_after_dash():
    if "--" in sys.argv:
        return sys.argv[sys.argv.index("--") + 1:]
    return []


def make_model(name, scene):
    collection = bpy.data.collections.new(name)
    scene.collection.children.link(collection)
    root = bpy.data.objects.new(name + "_ROOT", None)
    root.empty_display_type = "PLAIN_AXES"
    root.empty_display_size = 0.25
    collection.objects.link(root)
    K.set_target(collection, root)
    return collection, root


# ---------------------------------------------------------------------------
# Bar / tavern
# ---------------------------------------------------------------------------

def add_door_details(prefix, side, width, depth, u, zbase, border, opening_width, opening_height, outer_thickness=0.055, planks=3):
    front = outer_thickness + 0.004 + 0.022
    inner_w = opening_width
    spring = opening_height - inner_w * 0.5
    plate_height = max(0.05, spring - 0.035)
    for index in range(1, planks):
        pos = -inner_w * 0.5 + inner_w * index / planks
        K.face_box(f"{prefix}_Groove{index}", side, width, depth, u + pos, zbase + border + plate_height * 0.5 + 0.015, 0.018, plate_height, 0.022, K.M.wood_dark, out=front, bevel=0.005)
    # central dark panel inside the round head
    K.face_box(prefix + "_HeadPanel", side, width, depth, u, zbase + border + opening_height - inner_w * 0.27, inner_w * 0.26, inner_w * 0.32, 0.02, K.M.wood_dark, out=front, bevel=0.012)


def add_hanging_bar_sign(root_width, root_depth, x_pos, z_board):
    board_y = -root_depth * 0.5 - 0.36
    K.beam_between("Sign_Bracket", (x_pos, -root_depth * 0.5, z_board + 0.23), (x_pos, board_y - 0.02, z_board + 0.23), 0.045, 0.045, K.M.iron, bevel=0.012)
    K.cyl_between("Sign_Stay", (x_pos, -root_depth * 0.5, z_board + 0.46), (x_pos, board_y, z_board + 0.235), 0.018, K.M.iron, vertices=8)
    for index, shift in enumerate((-0.14, 0.14)):
        K.cyl(f"Sign_Chain{index}", (x_pos + shift, board_y, z_board + 0.15), 0.012, 0.16, K.M.iron, vertices=8)
    K.box("Sign_GoldFrame", (x_pos, board_y, z_board), (0.46, 0.065, 0.36), K.M.gold, bevel=0.055)
    K.box("Sign_Board", (x_pos, board_y - 0.04, z_board), (0.385, 0.055, 0.285), K.M.wood_dark, bevel=0.045)
    # small raised beer mug relief on the board front
    front_y = board_y - 0.075
    K.box("Sign_Mug", (x_pos - 0.015, front_y, z_board - 0.015), (0.13, 0.035, 0.155), K.M.gold, bevel=0.03)
    K.torus("Sign_MugHandle", (x_pos + 0.085, front_y, z_board - 0.02), 0.052, 0.022, K.M.gold, normal=(0, -1, 0), major_segments=18, minor_segments=6)
    K.sphere("Sign_Foam", (x_pos - 0.015, front_y - 0.012, z_board + 0.072), 0.062, K.M.foam, scale=(1.25, 0.42, 0.58), segments=16, rings=8)
    K.sphere("Sign_Finial", (x_pos, board_y, z_board + 0.25), 0.055, K.M.gold, segments=16, rings=8)


def add_barrels_for_bar():
    K.barrel("Barrel_FrontA", (-1.02, -1.26), 0.14, radius=0.20, height=0.45, wood_material=K.M.wood, band_material=K.M.bronze_dark)
    K.barrel("Barrel_FrontB", (-0.61, -1.34), 0.14, radius=0.175, height=0.41, wood_material=K.M.wood_light, band_material=K.M.iron)
    K.barrel("Barrel_FrontC", (-1.24, -0.92), 0.14, radius=0.155, height=0.37, wood_material=K.M.wood, band_material=K.M.iron)
    # crate with two bottle tops on the other side of the entrance
    K.box("Crate", (0.96, -1.27, 0.275), (0.34, 0.30, 0.27), K.M.wood_light, bevel=0.035)
    K.box("Crate_Lid", (0.96, -1.27, 0.427), (0.37, 0.33, 0.035), K.M.wood, bevel=0.015)
    for index in range(2):
        bx = 0.89 + index * 0.13
        K.cyl(f"Bottle{index}_Body", (bx, -1.27, 0.57), 0.042, 0.25, K.M.blue_glaze, vertices=14)
        K.cyl(f"Bottle{index}_Neck", (bx, -1.27, 0.725), 0.018, 0.10, K.M.blue_glaze, vertices=10)
        K.cyl(f"Bottle{index}_Cap", (bx, -1.27, 0.785), 0.022, 0.025, K.M.gold, vertices=10)
    for index in range(2):
        K.box(f"Crate_Slat{index}", (0.84 + index * 0.24, -1.275, 0.275), (0.04, 0.31, 0.275), K.M.wood_dark, bevel=0.008)


def build_bar(level, scene):
    name = f"Bar_L{level}"
    collection, root = make_model(name, scene)
    M = K.M
    W, D = 2.45, 2.20
    steps = [((0, 0, 0.07), (2.86, 2.86, 0.14), M.stone_cream), ((0, 0, 0.17), (2.66, 2.66, 0.08), M.stone_light)]
    for index, (center, size, material) in enumerate(steps):
        K.box(f"Step_{index}", center, size, material, bevel=0.05 if index == 0 else 0.035)
    z0 = 0.22
    z1 = 1.62
    K.box("LowerWalls", (0, 0, (z0 + z1) * 0.5), (W, D, z1 - z0), M.plaster_honey, bevel=0.055)
    K.box("StoneSkirt", (0, 0, z0 + 0.145), (W + 0.055, D + 0.055, 0.29), M.stone_warm, bevel=0.035)
    K.box("Skirt_ShadowLine", (0, 0, z0 + 0.305), (W + 0.07, D + 0.07, 0.035), M.stone_cream, bevel=0.014)
    # Quoins on all four corners.
    for label, sx, sy in (("FL", -1, -1), ("FR", 1, -1), ("BR", 1, 1), ("BL", -1, 1)):
        K.box(f"Quoin_{label}", (sx * (W * 0.5 - 0.01), sy * (D * 0.5 - 0.01), (z0 + z1) * 0.5 + 0.02), (0.17, 0.17, z1 - z0 - 0.08), M.stone_cream, bevel=0.03)
        for index in range(4):
            z = z0 + 0.24 + index * 0.29
            K.box(f"QuoinBlock_{label}_{index}", (sx * (W * 0.5 - 0.005), sy * (D * 0.5 - 0.005), z), (0.22, 0.22, 0.085), M.stone_light, bevel=0.022)
    K.box("StringCourse", (0, 0, z1 + 0.035), (W + 0.15, D + 0.15, 0.09), M.stone_light, bevel=0.035)
    # Lower floor: front door to the right of centre, two windows to its left.
    K.arch_opening("Door_Front", "front", W, D, 0.49, 0.24, 0.52, 1.00, 0.12, M.stone_cream, M.wood_dark, bars=False)
    add_door_details("Door_Front", "front", W, D, 0.49, 0.24, 0.12, 0.52, 1.00)
    K.face_torus("Door_Ring", "front", W, D, 0.60, 0.86, 0.045, 0.012, M.gold, out=0.09)
    K.face_box("Door_Step", "front", W, D, 0.49, 0.20, 0.95, 0.12, 0.22, M.stone_cream, out=0.0, bevel=0.03)
    for label, u in (("A", -0.85), ("B", -0.38)):
        K.arch_opening("Win_Front_" + label, "front", W, D, u, 0.55, 0.36, 0.66, 0.08, M.stone_light, M.glass_amber, bar_material=M.wood)
        K.window_box("Win_Front_" + label, "front", W, D, u, 0.46, box_width=0.42)
    for label, u in (("A", -0.48), ("B", 0.26)):
        K.arch_opening("Win_Side_" + label, "right", W, D, u, 0.52, 0.42, 0.70, 0.08, M.stone_light, M.glass_amber, bar_material=M.wood)
        K.window_box("Win_Side_" + label, "right", W, D, u, 0.43, box_width=0.46)
    K.lantern("Lantern_Front", "front", W, D, 0.10, 1.43, out=0.02)
    K.lantern("Lantern_Side", "right", W, D, -0.84, 1.43, out=0.02)
    add_hanging_bar_sign(W, D, 1.02, 1.35)
    add_barrels_for_bar()

    if level == 1:
        # Single-storey tavern: broad tiled roof with a little rooftop lantern.
        eave = 1.74
        K.hip_roof("Roof", (0, 0, eave), 2.86, 2.64, 1.04, M.roof, M.roof_rib, M.roof_rib_alt, trim_material=M.stone_cream, finial_material=None, rib_step=0.19)
        # eave brackets under the roof
        for label, sx in (("L", -1), ("R", 1)):
            K.beam_between(f"EaveBracket_{label}", (sx * 1.08, -1.10, eave - 0.02), (sx * 1.25, -1.25, eave - 0.24), 0.075, 0.075, M.wood_dark, bevel=0.018)
        # Cupola / rooftop lantern sitting at the roof apex.
        base_z = 2.72
        K.cyl("Cupola_Base", (0, 0, base_z + 0.04), 0.42, 0.10, M.stone_cream, vertices=24, bevel=0.02)
        K.cyl("Cupola_Drum", (0, 0, base_z + 0.23), 0.29, 0.28, M.plaster_cream, vertices=24)
        for side in ("front", "right", "back", "left"):
            K.face_box(f"Cupola_WinFrame_{side}", side, 0.58, 0.58, 0, base_z + 0.25, 0.16, 0.215, 0.028, M.stone_light, out=0.0, bevel=0.02)
            K.face_box(f"Cupola_Win_{side}", side, 0.58, 0.58, 0, base_z + 0.25, 0.105, 0.16, 0.03, M.glass_amber, out=0.024, bevel=0.018)
        K.lathe("Cupola_Cone", [(0, base_z + 0.37), (0.43, base_z + 0.37), (0.43, base_z + 0.42), (0.035, base_z + 0.73), (0, base_z + 0.73)], M.roof, sides=28)
        for index in range(8):
            angle = math.tau * index / 8.0
            p0 = Vector((0.405 * math.cos(angle), 0.405 * math.sin(angle), base_z + 0.415))
            p1 = Vector((0.03 * math.cos(angle), 0.03 * math.sin(angle), base_z + 0.725))
            K.cyl_between(f"Cupola_Rib{index}", p0, p1, 0.026, M.roof_rib, vertices=8)
        K.cyl("Cupola_Neck", (0, 0, base_z + 0.79), 0.043, 0.16, M.gold_dark, vertices=12)
        K.sphere("Cupola_Ball", (0, 0, base_z + 0.90), 0.085, M.gold, segments=20, rings=10)
        K.cyl("Cupola_Spire", (0, 0, base_z + 1.025), 0.016, 0.15, M.gold, vertices=10)
    else:
        # Upper floor with an open balcony, timber framing and a blue valance.
        W2, D2 = 2.30, 2.04
        zu0, zu1 = 1.70, 2.61
        K.box("UpperWalls", (0, 0, (zu0 + zu1) * 0.5), (W2, D2, zu1 - zu0), M.plaster_cream, bevel=0.045)
        # Timber frame on the two visible faces.
        K.box("Beam_Front_Bottom", (0, -D2 * 0.5 - 0.035, zu0 + 0.09), (W2 - 0.14, 0.07, 0.09), M.wood_dark, bevel=0.018)
        K.box("Beam_Front_Top", (0, -D2 * 0.5 - 0.035, zu1 - 0.09), (W2 - 0.10, 0.07, 0.08), M.wood_dark, bevel=0.018)
        K.box("Beam_Side_Bottom", (W2 * 0.5 + 0.035, 0, zu0 + 0.09), (0.07, D2 - 0.14, 0.09), M.wood_dark, bevel=0.018)
        K.box("Beam_Side_Top", (W2 * 0.5 + 0.035, 0, zu1 - 0.09), (0.07, D2 - 0.12, 0.08), M.wood_dark, bevel=0.018)
        for label, sx in (("L", -1), ("R", 1)):
            K.box(f"Post_Front_{label}", (sx * 0.57, -D2 * 0.5 - 0.04, (zu0 + zu1) * 0.5), (0.075, 0.075, zu1 - zu0 - 0.18), M.wood_dark, bevel=0.018)
        # upper front windows and central balcony door
        K.arch_opening("Upper_BalconyDoor", "front", W2, D2, 0.0, 1.72, 0.54, 0.86, 0.085, M.stone_light, M.glass_amber, bar_material=M.wood)
        for label, u in (("A", -0.80), ("B", 0.80)):
            K.arch_opening("Upper_Win_Front_" + label, "front", W2, D2, u, 1.90, 0.34, 0.58, 0.07, M.stone_light, M.glass_amber, bar_material=M.wood)
            K.window_box("Upper_Win_Front_" + label, "front", W2, D2, u, 1.86, box_width=0.36)
        for label, u in (("A", -0.50), ("B", 0.26)):
            K.arch_opening("Upper_Win_Side_" + label, "right", W2, D2, u, 1.87, 0.40, 0.62, 0.075, M.stone_light, M.glass_amber, bar_material=M.wood)
            K.window_box("Upper_Win_Side_" + label, "right", W2, D2, u, 1.83, box_width=0.44)
        # balcony slab, brackets, iron railing
        bal_y = -D * 0.5 - 0.21
        K.box("Balcony_Slab", (0, bal_y, 1.68), (1.74, 0.50, 0.09), M.stone_light, bevel=0.035)
        K.box("Balcony_Lip", (0, -D * 0.5 - 0.445, 1.665), (1.80, 0.045, 0.12), M.stone_cream, bevel=0.02)
        for label, sx in (("L", -1), ("R", 1)):
            K.beam_between(f"Balcony_Bracket{label}", (sx * 0.66, -D * 0.5, 1.42), (sx * 0.66, -D * 0.5 - 0.38, 1.64), 0.075, 0.075, M.wood_dark, bevel=0.018)
        front_y = -D * 0.5 - 0.43
        K.box("Rail_Top", (0, front_y, 2.22), (1.74, 0.055, 0.055), M.iron, bevel=0.018)
        K.box("Rail_Low", (0, front_y, 1.78), (1.80, 0.045, 0.045), M.iron, bevel=0.014)
        for index in range(9):
            x = -0.80 + index * 0.20
            K.cyl(f"Baluster{index}", (x, front_y, 2.0), 0.018, 0.43, M.iron, vertices=8)
        for label, sx in (("L", -1), ("R", 1)):
            K.box(f"Rail_Side_{label}", (sx * 0.86, -D * 0.5 - 0.20, 2.22), (0.055, 0.48, 0.055), M.iron, bevel=0.018)
            sphere_x = sx * 0.86
            K.sphere(f"Rail_Finial_{label}", (sphere_x, front_y, 2.26), 0.06, M.gold, segments=16, rings=8)
        # blue valance and two narrow hanging banners
        K.box("Balcony_Valance", (0, front_y - 0.035, 2.15), (1.68, 0.035, 0.12), M.blue_cloth, bevel=0.016)
        K.box("Balcony_ValanceTrim", (0, front_y - 0.06, 2.092), (1.70, 0.022, 0.035), M.gold, bevel=0.01)
        for label, bx in (("L", -0.66), ("R", 0.66)):
            K.box("Banner_" + label, (bx, front_y - 0.075, 1.96), (0.28, 0.03, 0.56), M.blue_cloth, bevel=0.018)
            K.box("BannerTrim_" + label, (bx, front_y - 0.10, 1.694), (0.29, 0.018, 0.05), M.gold, bevel=0.012)
            K.sphere("BannerEmblem_" + label, (bx, front_y - 0.10, 2.02), 0.055, M.gold, scale=(1.0, 0.35, 1.0), segments=16, rings=8)
        eave = 2.72
        K.hip_roof("Roof", (0, 0, eave), 2.72, 2.50, 0.76, M.roof, M.roof_rib, M.roof_rib_alt, trim_material=M.stone_cream, finial_material=M.gold, rib_step=0.18, finial_scale=0.95)
        # A small round oculus in a curved roof dormer on the front slope.
        dome_y = -0.62
        dome_z = 2.98
        K.box("Roof_OcculusFrame", (0.0, dome_y, dome_z + 0.05), (0.38, 0.20, 0.36), M.stone_cream, bevel=0.085)
        K.face_disc("Roof_OcculusRing", "front", 0.38, 0.80, 0.0, dome_z + 0.08, 0.105, 0.035, M.stone_light, out=0.34)
        K.face_disc("Roof_OcculusGlass", "front", 0.38, 0.80, 0.0, dome_z + 0.08, 0.075, 0.04, M.glass_amber, out=0.37)
    return name, collection, root


# ---------------------------------------------------------------------------
# Resource storages
# ---------------------------------------------------------------------------

def add_resource_sign(resource, x_pos, wall_y, z_board):
    """Hanging sign with a golden mug for Melnik or a blue crystal for Badlight."""
    board_y = wall_y - 0.34
    K.beam_between("ResSign_Bracket", (x_pos, wall_y, z_board + 0.21), (x_pos, board_y - 0.02, z_board + 0.21), 0.05, 0.05, K.M.iron, bevel=0.014)
    K.cyl_between("ResSign_Stay", (x_pos, wall_y, z_board + 0.45), (x_pos, board_y, z_board + 0.215), 0.018, K.M.iron, vertices=8)
    for index, shift in enumerate((-0.15, 0.15)):
        K.cyl(f"ResSign_Chain{index}", (x_pos + shift, board_y, z_board + 0.15), 0.012, 0.16, K.M.iron, vertices=8)
    accent = K.M.gold if resource == "melnik" else K.M.blue_glaze
    K.box("ResSign_Frame", (x_pos, board_y, z_board), (0.54, 0.07, 0.42), accent, bevel=0.055)
    K.box("ResSign_Wood", (x_pos, board_y - 0.046, z_board), (0.455, 0.055, 0.335), K.M.wood_dark, bevel=0.045)
    front_y = board_y - 0.085
    if resource == "melnik":
        K.box("ResSign_Mug", (x_pos - 0.02, front_y, z_board - 0.025), (0.14, 0.035, 0.175), K.M.gold, bevel=0.03)
        K.torus("ResSign_MugHandle", (x_pos + 0.095, front_y, z_board - 0.025), 0.057, 0.022, K.M.gold, normal=(0, -1, 0), major_segments=18, minor_segments=6)
        K.sphere("ResSign_Foam", (x_pos - 0.02, front_y - 0.015, z_board + 0.07), 0.072, K.M.foam, scale=(1.25, 0.42, 0.58), segments=16, rings=8)
    else:
        K.box("ResSign_Crystal", (x_pos, front_y, z_board - 0.01), (0.17, 0.055, 0.17), K.M.glass_blue, bevel=0.04, rotation=(0.0, math.pi * 0.25, 0.0))
        K.box("ResSign_CrystalSmall", (x_pos, front_y - 0.02, z_board + 0.09), (0.055, 0.04, 0.055), K.M.blue_light, bevel=0.02, rotation=(0.0, math.pi * 0.25, 0.0))
        K.torus("ResSign_CrystalRing", (x_pos, front_y - 0.005, z_board - 0.01), 0.115, 0.017, K.M.gold, normal=(0, -1, 0), major_segments=20, minor_segments=6)
    K.sphere("ResSign_Finial", (x_pos, board_y, z_board + 0.29), 0.055, accent, segments=16, rings=8)


def add_resource_goods(resource, tier):
    """Barrels and resource-specific cargo in front of a storage cellar."""
    base_z = 0.23
    positions = [(-1.04, -1.16, 0.205, 0.45), (-0.64, -1.27, 0.18, 0.40), (-1.26, -0.78, 0.16, 0.36)]
    count = min(3, tier + 1)
    for index in range(count):
        x, y, radius, height = positions[index]
        band = K.M.gold_dark if resource == "melnik" else K.M.blue_glaze
        K.barrel(f"StorageBarrel{index}", (x, y), base_z, radius=radius, height=height, wood_material=K.M.wood_light if index % 2 else K.M.wood, band_material=band if index == 0 else K.M.iron)
    if resource == "melnik":
        K.sack("Sack_A", (0.93, -1.22, base_z), scale=1.0)
        K.sack("Sack_B", (0.55, -1.31, base_z), scale=0.78)
        K.sack("Sack_C", (1.22, -0.88, base_z), scale=0.68)
        if tier >= 2:
            K.sack("Sack_Top", (0.90, -1.22, base_z + 0.38), scale=0.68)
    else:
        for crate_index, cx in enumerate((0.88, 0.52)):
            if crate_index > 0 and tier < 2:
                continue
            cy = -1.25
            K.box(f"BlueCrate{crate_index}", (cx, cy, base_z + 0.15), (0.34, 0.29, 0.30), K.M.wood_light, bevel=0.035)
            K.box(f"BlueCrate{crate_index}_RailTop", (cx, cy, base_z + 0.31), (0.37, 0.32, 0.045), K.M.blue_glaze, bevel=0.015)
            for b in range(2):
                bx = cx - 0.075 + b * 0.15
                K.cyl(f"BlueBottle{crate_index}_{b}_Body", (bx, cy, base_z + 0.47), 0.044, 0.27, K.M.blue_glaze, vertices=14)
                K.cyl(f"BlueBottle{crate_index}_{b}_Neck", (bx, cy, base_z + 0.635), 0.019, 0.09, K.M.blue_glaze, vertices=10)
                K.cyl(f"BlueBottle{crate_index}_{b}_Cap", (bx, cy, base_z + 0.69), 0.023, 0.025, K.M.gold, vertices=10)
        if tier >= 3:
            K.sphere("Badlight_Lantern", (1.10, -1.02, base_z + 0.22), 0.13, K.M.glass_blue, scale=(1.0, 1.0, 1.25), segments=18, rings=10)
            K.torus("Badlight_LanternBase", (1.10, -1.02, base_z + 0.10), 0.11, 0.035, K.M.gold, major_segments=20, minor_segments=6)
            K.sphere("Badlight_LanternTop", (1.10, -1.02, base_z + 0.37), 0.075, K.M.gold_dark, scale=(1, 1, 0.65), segments=16, rings=8)


def add_storage_lantern(prefix, center_x, radius, drum_height, cone_height, apex, material_glass, base_z=None):
    z = apex if base_z is None else base_z
    K.cyl(prefix + "_Ring", (center_x, 0, z + 0.02), radius * 1.30, 0.08, K.M.stone_cream, vertices=24, bevel=0.02)
    K.cyl(prefix + "_Drum", (center_x, 0, z + 0.09 + drum_height * 0.5), radius, drum_height, K.M.plaster_cream, vertices=24)
    for side in ("front", "right", "back", "left"):
        K.face_box(f"{prefix}_WinFrame_{side}", side, radius * 2.0, radius * 2.0, 0.0, z + 0.09 + drum_height * 0.52, radius * 0.55, drum_height * 0.70, 0.025, K.M.stone_light, out=0.0, bevel=0.018)
        K.face_box(f"{prefix}_Win_{side}", side, radius * 2.0, radius * 2.0, 0.0, z + 0.09 + drum_height * 0.52, radius * 0.35, drum_height * 0.5, 0.03, material_glass, out=0.02, bevel=0.016)
    roof_start = z + 0.09 + drum_height
    K.lathe(prefix + "_Cone", [(0, roof_start), (radius * 1.42, roof_start), (radius * 1.42, roof_start + 0.05), (0.035, roof_start + cone_height), (0, roof_start + cone_height)], K.M.roof, location=(center_x, 0, 0), sides=26)
    for index in range(8):
        angle = math.tau * index / 8.0
        p0 = Vector((center_x + radius * 1.35 * math.cos(angle), radius * 1.35 * math.sin(angle), roof_start + 0.05))
        p1 = Vector((center_x + 0.03 * math.cos(angle), 0.03 * math.sin(angle), roof_start + cone_height - 0.005))
        K.cyl_between(f"{prefix}_ConeRib{index}", p0, p1, 0.024, K.M.roof_rib, vertices=8)
    top = roof_start + cone_height
    K.cyl(prefix + "_Neck", (center_x, 0, top + 0.07), 0.035, 0.14, K.M.gold_dark, vertices=12)
    K.sphere(prefix + "_Ball", (center_x, 0, top + 0.17), 0.072, K.M.gold, segments=20, rings=10)
    return top + 0.25


def build_storage(resource, tier, scene):
    title = "Melnik" if resource == "melnik" else "Badlight"
    name = f"{title}Storage_T{tier}"
    collection, root = make_model(name, scene)
    M = K.M
    honey = resource == "melnik"
    accent = M.gold if honey else M.blue_glaze
    glow = M.glass_amber if honey else M.glass_blue
    body = M.plaster_honey if honey else M.plaster_cream
    W, D = 2.56, 2.24
    z0 = 0.24
    wall_h = {1: 1.16, 2: 1.36, 3: 1.54}[tier]
    z1 = z0 + wall_h
    # Stepped stone socle.
    K.box("Step_Lower", (0, 0, 0.075), (2.92, 2.92, 0.15), M.stone_cream, bevel=0.05)
    K.box("Step_Upper", (0, 0, 0.19), (2.72, 2.72, 0.08), M.stone_light, bevel=0.035)
    K.box("Walls", (0, 0, (z0 + z1) * 0.5), (W, D, wall_h), body, bevel=0.055)
    K.box("StoneSocle", (0, 0, z0 + 0.25), (W + 0.06, D + 0.06, 0.50), M.stone_warm, bevel=0.04)
    K.box("Socle_Ledge", (0, 0, z0 + 0.515), (W + 0.10, D + 0.10, 0.055), M.stone_cream, bevel=0.018)
    for label, sx, sy in (("FL", -1, -1), ("FR", 1, -1), ("BR", 1, 1), ("BL", -1, 1)):
        K.box(f"Pilaster_{label}", (sx * (W * 0.5 - 0.005), sy * (D * 0.5 - 0.005), (z0 + z1) * 0.5), (0.18, 0.18, wall_h), M.stone_cream, bevel=0.03)
        for index in range(3):
            z = z0 + 0.50 + index * 0.31
            if z + 0.05 < z1:
                K.box(f"Quoin_{label}_{index}", (sx * (W * 0.5), sy * (D * 0.5), z), (0.23, 0.23, 0.085), M.stone_light, bevel=0.024)
    K.box("AccentBand", (0, 0, z1 - 0.075), (W + 0.10, D + 0.10, 0.115), accent, bevel=0.03)
    K.box("EaveCornice", (0, 0, z1 + 0.035), (W + 0.19, D + 0.19, 0.12), M.stone_light, bevel=0.035)
    # Main front doorway and side doorway.
    door_h = wall_h - 0.34
    K.arch_opening("MainDoor", "front", W, D, -0.12, 0.25, 0.66, door_h, 0.12, M.stone_light, M.wood_dark, bars=False)
    add_door_details("MainDoor", "front", W, D, -0.12, 0.25, 0.12, 0.66, door_h, planks=4)
    K.face_torus("MainDoor_Ring", "front", W, D, 0.12, 0.25 + 0.12 + door_h * 0.45, 0.047, 0.012, M.gold, out=0.09)
    for index in range(3):
        K.face_box(f"MainDoor_Hinge{index}", "front", W, D, -0.12 - 0.25, 0.43 + index * 0.20, 0.12, 0.035, 0.022, M.gold_dark if honey else M.iron, out=0.085, bevel=0.008)
    K.face_box("MainDoor_Lintel", "front", W, D, -0.12, 0.25 + 0.12 + door_h + 0.035, 0.98, 0.10, 0.16, M.wood_dark, out=0.0, bevel=0.025)
    side_door_h = wall_h - 0.48
    K.arch_opening("SideDoor", "right", W, D, 0.32, 0.25, 0.50, side_door_h, 0.10, M.stone_light, M.wood, bars=False)
    add_door_details("SideDoor", "right", W, D, 0.32, 0.25, 0.10, 0.50, side_door_h, planks=3)
    K.face_torus("SideDoor_Ring", "right", W, D, 0.48, 0.25 + 0.10 + side_door_h * 0.45, 0.036, 0.010, M.gold, out=0.09)
    # A small arched ventilation window high on the side wall.
    K.arch_opening("SideLoftWindow", "right", W, D, -0.55, min(0.82, 0.25 + wall_h * 0.55), 0.32, 0.34, 0.065, M.stone_light, glow, bars=True, bar_material=M.wood_dark)
    # Low glowing slit on the front wall above the door.
    # (The door head reaches close to the cornice at tier 1, so only tiers 2-3 get it.)
    if tier >= 2:
        K.arch_opening("FrontSlit", "front", W, D, 0.0, z1 - 0.39, 0.25, 0.26, 0.06, M.stone_light, glow, bars=False)
    # Lantern on the front corner, opposite the hanging sign.
    K.lantern("StorageLantern", "front", W, D, -1.02, z1 - 0.45, out=0.01, cool=not honey)
    K.lantern("StorageLanternSide", "right", W, D, -0.82, z1 - 0.45, out=0.01, cool=not honey)
    add_resource_sign(resource, 1.04, -D * 0.5, z1 - 0.47)
    add_resource_goods(resource, tier)
    # Corbel table under the eave; denser on higher tiers.
    corbel_count = {1: 0, 2: 3, 3: 5}[tier]
    if corbel_count:
        for index in range(corbel_count):
            u = -1.0 + 2.0 * index / max(1, corbel_count - 1)
            K.face_box(f"Corbel_F{index}", "front", W, D, u, z1 - 0.115, 0.12, 0.15, 0.15, M.stone_cream, out=0.01, bevel=0.025)
            K.face_box(f"Corbel_R{index}", "right", W, D, u * (D / W), z1 - 0.115, 0.12, 0.15, 0.15, M.stone_cream, out=0.01, bevel=0.025)
    # Roof.
    eave_to_apex = {1: 0.94, 2: 0.92, 3: 0.88}[tier]
    eave_z = z1 + 0.15
    apex = K.hip_roof("Roof", (0, 0, eave_z), 2.90, 2.58, eave_to_apex, M.roof, M.roof_rib, M.roof_rib_alt, trim_material=M.stone_cream, finial_material=accent if tier == 1 else None, rib_step=0.19, finial_scale=0.95)
    if tier >= 2:
        radius = 0.27 if tier == 2 else 0.35
        drum_h = 0.23 if tier == 2 else 0.30
        cone_h = 0.32 if tier == 2 else 0.39
        add_storage_lantern("RoofLantern", 0.0, radius, drum_h, cone_h, apex.z, glow, base_z=apex.z - 0.03)
    return name, collection, root


# ---------------------------------------------------------------------------
# Wells / decorative fountains
# ---------------------------------------------------------------------------

def build_well(resource, tier, scene):
    title = "Melnik" if resource == "melnik" else "Badlight"
    name = f"{title}Well_T{tier}"
    collection, root = make_model(name, scene)
    M = K.M
    honey = resource == "melnik"
    liquid = M.water_honey if honey else M.water_blue
    foam = M.foam if honey else M.foam_blue
    accent = M.gold if honey else M.blue_light
    accent_dark = M.gold_dark if honey else M.blue_glaze
    big = tier == 2
    # Round stepped platform.
    K.cyl("Platform_Lower", (0, 0, 0.045), 0.94 if not big else 0.97, 0.09, M.stone_cream, vertices=40, bevel=0.025)
    K.cyl("Platform_Upper", (0, 0, 0.12), 0.86 if not big else 0.90, 0.06, M.stone_light, vertices=40, bevel=0.018)
    # Basin: a thick hollow bowl of revolution.
    r_out = 0.84 if not big else 0.88
    r_rim = 0.91 if not big else 0.95
    r_in = 0.74 if not big else 0.78
    z_top = 0.48
    basin_profile = [
        (0.0, 0.10), (r_out - 0.03, 0.10), (r_out, 0.15), (r_out, z_top - 0.11),
        (r_rim, z_top - 0.06), (r_rim, z_top), (r_rim - 0.055, z_top + 0.025),
        (r_in + 0.055, z_top), (r_in, z_top - 0.05), (r_in, 0.24), (r_in - 0.06, 0.19), (0.0, 0.19),
    ]
    K.lathe("Basin", basin_profile, M.stone_cream if not big else M.stone_light, sides=44)
    # rim trim, resource-coloured ceramic/gold band
    K.torus("Basin_RimBead", (0, 0, z_top + 0.006), r_rim - 0.045, 0.032, accent, major_segments=44, minor_segments=8)
    K.torus("Basin_OuterBand", (0, 0, 0.31), r_out + 0.015, 0.028, accent_dark, major_segments=44, minor_segments=8)
    water_z = 0.33
    K.cyl("Basin_Water", (0, 0, water_z), r_in - 0.004, 0.028, liquid, vertices=44)
    # concentric ripples and foam bubbles
    K.torus("Ripple_A", (0.10, -0.08, water_z + 0.016), 0.26, 0.012, foam, major_segments=32, minor_segments=6)
    K.torus("Ripple_B", (-0.22, 0.16, water_z + 0.016), 0.15, 0.01, foam, major_segments=28, minor_segments=6)
    bubble_positions = [(-0.44, -0.30, 0.032), (-0.28, 0.42, 0.024), (0.48, 0.10, 0.028), (0.32, -0.44, 0.026), (0.05, 0.55, 0.022), (0.58, -0.22, 0.034), (-0.55, 0.06, 0.026), (0.12, -0.56, 0.02)]
    for index, (bx, by, br) in enumerate(bubble_positions):
        if bx * bx + by * by < (r_in - 0.10) ** 2:
            K.sphere(f"Bubble{index}", (bx, by, water_z + 0.03), br, foam, scale=(1.0, 1.0, 0.75), segments=12, rings=7)
    # Little side medallions on the basin wall (four, visible on the two front quadrants).
    for index, angle in enumerate((-2.55, -1.85, -1.20, -0.60, 0.1, 0.8, 1.45)):
        px = math.cos(angle) * (r_out + 0.015)
        py = math.sin(angle) * (r_out + 0.015)
        K.sphere(f"BasinBoss{index}", (px, py, 0.40), 0.055, accent, scale=(0.8, 0.8, 1.0), segments=14, rings=8)
    # central column
    base_column_z = 0.20
    column_top = 1.20 if not big else 1.34
    column_profile = [
        (0.0, base_column_z), (0.25, base_column_z), (0.25, base_column_z + 0.06),
        (0.17, base_column_z + 0.14), (0.145, base_column_z + 0.32), (0.125, column_top - 0.22),
        (0.19, column_top - 0.16), (0.195, column_top - 0.10), (0.13, column_top - 0.05), (0.0, column_top - 0.05),
    ]
    K.lathe("Column", column_profile, M.stone_cream, sides=28)
    for index, band_z in enumerate((base_column_z + 0.36, column_top - 0.36)):
        K.torus(f"ColumnBand{index}", (0, 0, band_z), 0.148, 0.024, accent, major_segments=32, minor_segments=8)
    # fluting ribs
    for index in range(12):
        angle = math.tau * index / 12.0
        p0 = Vector((0.132 * math.cos(angle), 0.132 * math.sin(angle), base_column_z + 0.44))
        p1 = Vector((0.118 * math.cos(angle), 0.118 * math.sin(angle), column_top - 0.41))
        K.cyl_between(f"Flute{index}", p0, p1, 0.016, M.stone_light, vertices=6)
    # upper bowl(s)
    bowl_z = column_top - 0.05
    upper_r = 0.36 if not big else 0.42
    bowl_top = bowl_z + 0.24
    bowl_profile = [
        (0.0, bowl_z), (0.10, bowl_z), (0.16, bowl_z + 0.035), (upper_r - 0.06, bowl_z + 0.10),
        (upper_r, bowl_z + 0.18), (upper_r - 0.02, bowl_z + 0.225), (upper_r - 0.07, bowl_z + 0.24),
        (0.10, bowl_z + 0.24), (0.0, bowl_z + 0.24),
    ]
    K.lathe("UpperBowl", bowl_profile, M.stone_light, sides=32)
    K.cyl("UpperBowl_Water", (0, 0, bowl_top + 0.012), upper_r - 0.075, 0.025, liquid, vertices=32)
    K.torus("UpperBowl_Rim", (0, 0, bowl_top - 0.005), upper_r - 0.035, 0.022, accent, major_segments=36, minor_segments=8)
    # a few bubbles/foam in the upper bowl
    for index in range(4):
        ang = 0.9 + index * 1.3
        K.sphere(f"UpperBubble{index}", (math.cos(ang) * 0.14, math.sin(ang) * 0.14, bowl_top + 0.035), 0.035, foam, scale=(1.0, 1.0, 0.7), segments=12, rings=7)
    # gold finial, taller and more ornate on tier 2
    finial_z = bowl_top
    K.cyl("Finial_Stem", (0, 0, finial_z + 0.08), 0.045, 0.16, M.gold_dark, vertices=14)
    K.torus("Finial_Cup", (0, 0, finial_z + 0.02), 0.09, 0.035, M.gold, major_segments=24, minor_segments=8)
    K.sphere("Finial_Ball", (0, 0, finial_z + 0.20), 0.115 if not big else 0.135, M.gold, scale=(1.0, 1.0, 1.05), segments=24, rings=12)
    K.torus("Finial_Ring", (0, 0, finial_z + 0.27), 0.09, 0.018, M.gold_dark, major_segments=24, minor_segments=7)
    tip_z = finial_z + 0.30
    if big:
        # second tiny bowl and a crystal/drop over the top
        K.lathe("TopCup", [(0, tip_z), (0.09, tip_z), (0.15, tip_z + 0.09), (0.15, tip_z + 0.11), (0.0, tip_z + 0.085)], M.stone_light, sides=24)
        K.cyl("TopCup_Water", (0, 0, tip_z + 0.088), 0.12, 0.022, liquid, vertices=24)
        K.cyl("TopCup_Neck", (0, 0, tip_z + 0.15), 0.03, 0.10, M.gold_dark, vertices=12)
        glow_mat = M.glass_amber if honey else M.glass_blue
        K.sphere("TopCrystal", (0, 0, tip_z + 0.26), 0.075, glow_mat, scale=(0.8, 0.8, 1.25), segments=18, rings=10)
        # four little corner posts with gold balls frame the column on the rim
        for index, ang in enumerate((0.65, 2.15, 3.65, 5.15)):
            px = math.cos(ang) * (r_rim - 0.11)
            py = math.sin(ang) * (r_rim - 0.11)
            K.cyl(f"RimPost{index}", (px, py, z_top + 0.06), 0.035, 0.15, accent_dark, vertices=12)
            K.sphere(f"RimPostBall{index}", (px, py, z_top + 0.16), 0.065, M.gold, segments=18, rings=9)
    else:
        K.cyl("Finial_Spire", (0, 0, tip_z + 0.045), 0.025, 0.09, M.gold, vertices=10)
    return name, collection, root


# ---------------------------------------------------------------------------
# Spoked wheels and the beer cannon
# ---------------------------------------------------------------------------

def add_wheel(prefix, center, normal, radius, hub_material, spokes=8, tire_material=None, wood_material=None):
    M = K.M
    tire_material = tire_material or M.wood_dark
    wood_material = wood_material or M.wood_light
    normal = Vector(normal).normalized()
    center = Vector(center)
    K.torus(prefix + "_Tire", center, radius, 0.052, tire_material, normal=normal, major_segments=32, minor_segments=10)
    K.torus(prefix + "_Felloe", center, radius - 0.047, 0.032, wood_material, normal=normal, major_segments=32, minor_segments=8)
    quat = Vector((0, 0, 1)).rotation_difference(normal)
    K.cyl(prefix + "_Hub", center, radius * 0.25, 0.14, hub_material, vertices=18, quat=quat, bevel=0.018)
    K.sphere(prefix + "_HubCap", center + normal * 0.08, radius * 0.13, M.gold, segments=16, rings=9)
    u = Vector((1.0, 0.0, 0.0))
    if abs(u.dot(normal)) > 0.85:
        u = Vector((0.0, 1.0, 0.0))
    u = (u - normal * u.dot(normal)).normalized()
    v = normal.cross(u)
    for index in range(spokes):
        angle = math.tau * index / spokes
        direction = (u * math.cos(angle) + v * math.sin(angle)).normalized()
        K.cyl_between(f"{prefix}_Spoke{index}", center + direction * radius * 0.20, center + direction * (radius - 0.055), 0.028, wood_material, vertices=8)


def build_cannon(level, scene):
    name = f"Cannon_L{level}"
    collection, root = make_model(name, scene)
    M = K.M
    upgrade = level >= 2
    # Stone bastion plinth and timber turntable.
    K.box("Plinth_Lower", (0, 0, 0.085), (1.80, 1.80, 0.17), M.stone_light if upgrade else M.stone_cream, bevel=0.05)
    K.box("Plinth_Upper", (0, 0, 0.205), (1.62, 1.62, 0.08), M.stone_cream, bevel=0.035)
    if upgrade:
        K.box("Plinth_BlueBand", (0, 0, 0.166), (1.74, 1.74, 0.032), M.blue_glaze, bevel=0.012)
        for sx in (-1, 1):
            for sy in (-1, 1):
                K.box(f"Plinth_GoldCorner_{sx}_{sy}", (sx * 0.83, sy * 0.83, 0.12), (0.16, 0.16, 0.14), M.gold_dark, bevel=0.03)
    K.cyl("Turntable", (0, 0, 0.31), 0.61, 0.11, M.wood_dark, vertices=32, bevel=0.022)
    K.torus("Turntable_Band", (0, 0, 0.30), 0.585, 0.035, M.gold if upgrade else M.bronze_dark, major_segments=36, minor_segments=8)
    # Six deck planks as thin highlights.
    for index in range(5):
        y = -0.42 + index * 0.21
        K.box(f"TurntablePlank{index}", (0, y, 0.370), (0.78, 0.035, 0.012), M.wood_light, bevel=0.006)
    g = Vector((0.70710678, 0.70710678, 0.0))
    n = Vector((0.70710678, -0.70710678, 0.0))
    gun_xy = Vector((-0.18, -0.18, 0.0))
    barrel_length = 1.28 if upgrade else 1.17
    axis = Vector((0.63, 0.63, 0.31 if upgrade else 0.29)).normalized()
    pivot = Vector((gun_xy.x, gun_xy.y, 0.77))
    r_scale = 1.04 if upgrade else 1.0
    # Carriage cheeks, transoms and trunnion.
    for label, sign in (("Near", 1), ("Far", -1)):
        center = Vector((gun_xy.x - g.x * 0.12, gun_xy.y - g.y * 0.12, 0.625)) + n * sign * 0.185
        K.box("Cheek_" + label, center, (0.76, 0.105, 0.30), M.blue_glaze if upgrade else M.wood, bevel=0.035, rotation=(0, 0, math.pi * 0.25))
        K.box("CheekTrim_" + label, center + Vector((0, 0, 0.12)), (0.79, 0.08, 0.035), M.gold if upgrade else M.wood_light, bevel=0.014, rotation=(0, 0, math.pi * 0.25))
    K.box("Carriage_CrossBeam", (gun_xy.x, gun_xy.y, 0.48), (0.24, 0.60, 0.16), M.wood_dark, bevel=0.03, rotation=(0, 0, math.pi * 0.25))
    K.cyl_between("Trunnion", pivot - n * 0.30, pivot + n * 0.30, 0.065, M.bronze_dark, vertices=18)
    K.cyl_between("TrunnionCapNear", pivot + n * 0.30, pivot + n * 0.36, 0.105, M.gold, vertices=18)
    K.cyl_between("TrunnionCapFar", pivot - n * 0.36, pivot - n * 0.30, 0.105, M.gold if upgrade else M.bronze_dark, vertices=18)
    # Two large spoked wheels, perpendicular to the axle.
    wheel_center_z = 0.365 + 0.295 + 0.052
    for label, sign in (("Near", 1), ("Far", -1)):
        center = Vector((gun_xy.x - g.x * 0.08, gun_xy.y - g.y * 0.08, wheel_center_z)) + n * sign * 0.405
        add_wheel(
            "Wheel_" + label, center, n, 0.295,
            M.blue_glaze if upgrade else M.gold_dark, spokes=8,
            tire_material=M.bronze_dark if upgrade else M.wood_dark,
            wood_material=M.wood_light,
        )
    # Bronze barrel with a hollow bore and raised decorative rings.
    profile = [
        (0.0, 0.0), (0.10, 0.004), (0.16, 0.045), (0.19, 0.18), (0.185, 0.45),
        (0.17, 0.70), (0.158, 0.86), (0.168, 0.93), (0.195, 0.965), (0.205, 0.99),
        (0.21, 1.0), (0.19, 1.0), (0.165, 1.0), (0.145, 0.985), (0.14, 0.94),
        (0.13, 0.68), (0.0, 0.68),
    ]
    scaled_profile = [(r * r_scale, z * barrel_length) for r, z in profile]
    barrel_material = M.copper_light if upgrade else M.copper
    K.lathe("Barrel", scaled_profile, barrel_material, location=pivot, quat=Vector((0, 0, 1)).rotation_difference(axis), sides=30)
    K.sphere("BreechKnob", pivot - axis * 0.065, 0.135 * r_scale, M.copper, scale=(1.0, 1.0, 0.9), segments=20, rings=10)
    for index, (t, radius, minor, material) in enumerate((
        (0.095, 0.188, 0.022, M.gold if upgrade else M.bronze_dark),
        (0.47, 0.207, 0.017, M.gold if upgrade else M.bronze_dark),
        (0.71, 0.207, 0.018, M.gold if upgrade else M.bronze_dark),
        (0.93, 0.212, 0.021, M.gold),
        (1.0, 0.233, 0.027, M.gold),
    )):
        center = pivot + axis * (t * barrel_length)
        K.torus(f"BarrelBand{index}", center, radius * r_scale, minor * r_scale, material, normal=axis, major_segments=32, minor_segments=8)
    # Golden touch-hole / vent on top of the breech.
    vent_pos = pivot + axis * (barrel_length * 0.16) + Vector((0, 0, 0.185 * r_scale))
    K.cyl("TouchHole", vent_pos, 0.038, 0.07, M.gold, vertices=12)
    K.sphere("TouchHoleBead", vent_pos + Vector((0, 0, 0.055)), 0.048, M.gold, segments=16, rings=8)
    # Cannonballs on the deck, front-left.
    ball_radius = 0.083
    ball_material = M.bronze_dark
    ball_centers = [(-0.42, -0.55, 0.37 + ball_radius), (-0.25, -0.55, 0.37 + ball_radius), (-0.33, -0.55, 0.37 + ball_radius * 2.55)]
    for index, center in enumerate(ball_centers):
        K.sphere(f"Cannonball{index}", center, ball_radius, ball_material, segments=20, rings=10)
    # Back side accessory: powder keg / bucket.
    K.barrel("PowderKeg", (0.48, -0.58), 0.365, radius=0.145, height=0.31, wood_material=M.wood_dark, band_material=M.gold_dark)
    if upgrade:
        # Blue pennant on a stout pole, visible above the breech.
        pole_xy = (-0.66, 0.48)
        pole_base = 0.24
        pole_height = 1.58
        K.cyl("UpgradePole", (pole_xy[0], pole_xy[1], pole_base + pole_height * 0.5), 0.033, pole_height, M.wood_dark, vertices=14)
        K.sphere("UpgradePoleFinial", (pole_xy[0], pole_xy[1], pole_base + pole_height + 0.06), 0.075, M.gold, segments=18, rings=9)
        # flag projects left/forward from the pole; mostly in X to keep it in frame
        flag_center = (pole_xy[0] + 0.22, pole_xy[1] - 0.02, pole_base + pole_height - 0.25)
        K.box("UpgradeFlag", flag_center, (0.42, 0.035, 0.30), M.blue_cloth, bevel=0.035, rotation=(0, 0.12, 0))
        K.box("UpgradeFlagTrim", (flag_center[0] + 0.02, flag_center[1] - 0.012, flag_center[2] - 0.14), (0.44, 0.045, 0.035), M.gold, bevel=0.014)
        K.sphere("UpgradeFlagEmblem", (flag_center[0] + 0.02, flag_center[1] - 0.04, flag_center[2] + 0.025), 0.068, M.gold, scale=(1.0, 0.35, 1.0), segments=16, rings=8)
        # Gold trim on the barrel's breech with a blue enamel ring.
        K.torus("Barrel_BlueInlay", pivot + axis * (0.27 * barrel_length), 0.205 * r_scale, 0.016, M.blue_glaze, normal=axis, major_segments=32, minor_segments=8)
    return name, collection, root


# ---------------------------------------------------------------------------
# Walls: honey sandstone and glazed blue
# ---------------------------------------------------------------------------

def build_wall(level, scene):
    name = "Wall_Blue" if level >= 2 else "Wall_Yellow"
    collection, root = make_model(name, scene)
    M = K.M
    if level == 1:
        K.box("WallBody", (0, 0, 0.38), (0.94, 0.94, 0.62), M.honey_glaze, bevel=0.055)
        K.box("WallPlinth", (0, 0, 0.065), (0.985, 0.985, 0.13), M.stone_warm, bevel=0.028)
        K.box("WallCoping", (0, 0, 0.72), (0.995, 0.995, 0.115), M.stone_light, bevel=0.04)
        K.box("WallTopInset", (0, 0, 0.787), (0.62, 0.62, 0.035), M.gold_dark, bevel=0.018)
        K.box("WallBelt", (0, 0, 0.39), (0.957, 0.957, 0.045), M.gold_dark, bevel=0.014)
        # Small gold bosses on both visible faces.
        for label, sx in (("L", -0.30), ("R", 0.30)):
            K.sphere(f"WallStud_{label}", (sx, -0.485, 0.56), 0.052, M.gold, scale=(0.75, 0.45, 1.0), segments=16, rings=8)
        # raised diamond on the front face
        K.box("WallDiamond", (0.0, -0.487, 0.54), (0.17, 0.045, 0.17), M.stone_light, bevel=0.024, rotation=(0, math.pi * 0.25, 0))
        K.box("WallDiamondCore", (0.0, -0.52, 0.54), (0.075, 0.035, 0.075), M.gold, bevel=0.018, rotation=(0, math.pi * 0.25, 0))
    else:
        K.box("WallBodyStone", (0, 0, 0.25), (0.94, 0.94, 0.46), M.stone_cream, bevel=0.045)
        K.box("WallBodyBlue", (0, 0, 0.59), (0.90, 0.90, 0.36), M.blue_glaze, bevel=0.04)
        K.box("WallGoldBeltLow", (0, 0, 0.405), (0.955, 0.955, 0.045), M.gold, bevel=0.015)
        K.box("WallGoldBeltHigh", (0, 0, 0.755), (0.95, 0.95, 0.05), M.gold, bevel=0.016)
        K.box("WallCoping", (0, 0, 0.825), (0.995, 0.995, 0.115), M.stone_light, bevel=0.04)
        K.box("WallCopingInset", (0, 0, 0.891), (0.70, 0.70, 0.035), M.blue_light, bevel=0.018)
        # Front crest: gold-framed azure lozenge.
        K.box("WallDiamondGold", (0.0, -0.462, 0.585), (0.23, 0.045, 0.23), M.gold, bevel=0.03, rotation=(0, math.pi * 0.25, 0))
        K.box("WallDiamondBlue", (0.0, -0.492, 0.585), (0.15, 0.04, 0.15), M.glass_blue, bevel=0.03, rotation=(0, math.pi * 0.25, 0))
        # Gilded lantern crystal on the coping.
        K.cyl("WallCrestBase", (0, 0, 0.92), 0.15, 0.06, M.gold_dark, vertices=18, bevel=0.015)
        K.torus("WallCrestRing", (0, 0, 0.955), 0.13, 0.028, M.gold, major_segments=24, minor_segments=7)
        K.sphere("WallCrestCrystal", (0, 0, 1.055), 0.125, M.glass_blue, scale=(0.82, 0.82, 1.35), segments=20, rings=12)
        K.sphere("WallCrestTip", (0, 0, 1.235), 0.055, M.gold, segments=18, rings=9)
        K.cyl("WallCrestSpire", (0, 0, 1.305), 0.012, 0.10, M.gold, vertices=8)
    return name, collection, root


# ---------------------------------------------------------------------------
# Beer crane: timber A-frame, copper boiler, pipe with blue valve
# ---------------------------------------------------------------------------

def add_pressure_gauge(prefix, center, normal, radius=0.085):
    """Round brass gauge with an ivory dial and a red needle."""
    M = K.M
    n = Vector(normal).normalized()
    center = Vector(center)
    quat = Vector((0, 0, 1)).rotation_difference(n)
    K.cyl(prefix + "_Rim", center, radius, 0.065, M.gold, vertices=24, quat=quat, bevel=0.018)
    face_center = center + n * 0.042
    K.cyl(prefix + "_Dial", face_center, radius * 0.76, 0.022, M.foam, vertices=24, quat=quat)
    K.cyl(prefix + "_Needle", face_center + n * 0.18, radius * 0.09, 0.02, M.gold_dark, vertices=12, quat=quat)
    K.sphere(prefix + "_NeedlePivot", face_center + n * 0.21, radius * 0.14, M.iron, segments=14, rings=8)
    # A dark red needle lying on the face, using the screen-right and vertical plane.
    u = Vector((1.0, 0.0, 0.0))
    u = (u - n * u.dot(n)).normalized()
    v = n.cross(u)
    tip = face_center + (u * 0.55 + v * 0.35) * radius * 1.45
    K.cyl_between(prefix + "_NeedleArm", face_center + n * 0.04, tip + n * 0.04, 0.011, M.flower_red, vertices=8)


def build_crane(level, scene):
    name = f"Crane_L{level}"
    collection, root = make_model(name, scene)
    M = K.M
    upgrade = level >= 2
    e = Vector((0.70710678, 0.70710678, 0.0))
    n = Vector((0.70710678, -0.70710678, 0.0))
    # Plinth and round timber deck.
    K.box("Step_Lower", (0, 0, 0.07), (1.84, 1.84, 0.14), M.stone_cream, bevel=0.05)
    K.box("Step_Upper", (0, 0, 0.18), (1.66, 1.66, 0.08), M.stone_light, bevel=0.035)
    if upgrade:
        K.box("Step_BlueBand", (0, 0, 0.145), (1.77, 1.77, 0.028), M.blue_glaze, bevel=0.012)
        for sx in (-1, 1):
            for sy in (-1, 1):
                K.sphere(f"Step_GoldStud_{sx}_{sy}", (sx * 0.77, sy * 0.77, 0.20), 0.065, M.gold, segments=16, rings=8)
    deck_top = 0.315
    K.cyl("Deck", (0, 0, 0.265), 0.70, 0.10, M.wood_dark, vertices=36, bevel=0.02)
    K.torus("Deck_Rim", (0, 0, 0.255), 0.665, 0.032, M.gold if upgrade else M.gold_dark, major_segments=40, minor_segments=8)
    for index in range(6):
        y = -0.50 + index * 0.20
        half = math.sqrt(max(0.0, 0.60 ** 2 - y * y))
        K.box(f"Deck_Plank{index}", (0, y, 0.318), (half * 2.0, 0.032, 0.01), M.wood_light, bevel=0.006)
    # A-frame.  The feet are spread sideways (n); the top is slightly rearward (-e).
    top_joint = Vector((-0.18 * e.x, -0.18 * e.y, 2.12 if not upgrade else 2.22))
    foot_center = Vector((-0.18 * e.x, -0.18 * e.y, deck_top - 0.015))
    foot_l = foot_center - n * 0.43
    foot_r = foot_center + n * 0.43
    top_l = top_joint - n * 0.065
    top_r = top_joint + n * 0.065
    for label, foot, top in (("L", foot_l, top_l), ("R", foot_r, top_r)):
        K.beam_between("AFrame_" + label, foot, top, 0.115, 0.125, M.wood_dark, bevel=0.028)
        K.beam_between("AFrame_Light" + label, foot.lerp(top, 0.18), foot.lerp(top, 0.96), 0.045, 0.052, M.wood, bevel=0.012)
        # shoe and metal strap at the deck
        K.box("AFrame_Shoe" + label, (foot.x, foot.y, deck_top + 0.03), (0.19, 0.19, 0.12), M.bronze_dark, bevel=0.028)
    for sign in (-1, 1):
        foot = Vector((top_joint.x + e.x * sign * 0.34, top_joint.y + e.y * sign * 0.34, deck_top - 0.01))
        K.beam_between(f"AFrame_Outrigger{'L' if sign < 0 else 'R'}", foot, top_joint, 0.09, 0.10, M.wood, bevel=0.022)
        K.box(f"AFrame_OutriggerShoe{'L' if sign < 0 else 'R'}", (foot.x, foot.y, deck_top + 0.02), (0.17, 0.17, 0.09), M.bronze_dark, bevel=0.025)
    for index, t in enumerate((0.36, 0.68)):
        p_l = foot_l.lerp(top_l, t)
        p_r = foot_r.lerp(top_r, t)
        K.beam_between(f"AFrame_Crossbar{index}", p_l, p_r, 0.085, 0.095, M.wood, bevel=0.02)
        K.cyl(f"AFrame_BoltL{index}", p_l + Vector((0.0, 0.055, 0.0)), 0.034, 0.06, M.gold if upgrade else M.gold_dark, vertices=12, rotation=(math.pi * 0.5, 0, 0))
        K.cyl(f"AFrame_BoltR{index}", p_r + Vector((0.055, 0.0, 0.0)), 0.034, 0.06, M.gold if upgrade else M.gold_dark, vertices=12, rotation=(0, math.pi * 0.5, 0))
    # king post and jib
    K.beam_between("KingPost", (top_joint.x, top_joint.y, top_joint.z - 0.02), (top_joint.x, top_joint.y, deck_top + 0.02), 0.11, 0.11, M.wood, bevel=0.026)
    jib_start = top_joint - e * 0.18 + Vector((0, 0, 0.035))
    jib_end = top_joint + e * 1.14 + Vector((0, 0, 0.055))
    K.beam_between("Jib", jib_start, jib_end, 0.12, 0.145, M.wood_dark, bevel=0.028)
    K.beam_between("Jib_Upper", jib_start + e * 0.05 + Vector((0, 0, 0.065)), jib_end - e * 0.06 + Vector((0, 0, 0.065)), 0.055, 0.06, M.wood_light, bevel=0.015)
    K.beam_between("Jib_Strut", (top_joint.x, top_joint.y, 1.52), top_joint + e * 0.42 + Vector((0, 0, 0.03)), 0.075, 0.085, M.wood, bevel=0.02)
    K.cyl_between("Jib_Pin", top_joint - n * 0.115, top_joint + n * 0.115, 0.05, M.gold if upgrade else M.bronze_dark, vertices=16)
    K.sphere("Jib_Finial", jib_end + e * 0.055, 0.075, M.gold if upgrade else M.bronze_dark, segments=18, rings=9)
    if upgrade:
        K.cyl("Jib_Band", jib_start.lerp(jib_end, 0.62), 0.095, 0.07, M.gold, vertices=16, quat=Vector((0, 0, 1)).rotation_difference(e))
        # swallow-tail blue pennant on the jib tip
        flag = K.plate("Crane_Pennant", [(-0.40, 0.10), (0.0, 0.0), (0.0, 0.23), (-0.40, 0.12)], 0.035, M.blue_cloth, location=jib_end + Vector((0.0, -0.035, 0.02)), yaw=0.0, bevel=0.0)
    # Copper boiler at the rear-left of the deck.
    boiler_xy = Vector((-0.47, -0.31))
    boiler_base = deck_top
    boiler_radius = 0.285 if upgrade else 0.27
    boiler_height = 0.61 if upgrade else 0.56
    boiler_profile = [
        (0.0, 0.0), (boiler_radius * 0.72, 0.0), (boiler_radius * 0.94, 0.055),
        (boiler_radius, boiler_height * 0.25), (boiler_radius, boiler_height * 0.55),
        (boiler_radius * 0.94, boiler_height * 0.78), (boiler_radius * 0.72, boiler_height * 0.94),
        (boiler_radius * 0.42, boiler_height), (0.0, boiler_height),
    ]
    K.lathe("Boiler", boiler_profile, M.copper_light if upgrade else M.copper, location=(boiler_xy.x, boiler_xy.y, boiler_base), sides=32)
    for index, t in enumerate((0.13, 0.36, 0.66, 0.88)):
        band_radius = boiler_radius * (1.02 if t in (0.36, 0.66) else 0.98)
        material = M.gold if upgrade or index == 0 else M.bronze_dark
        if upgrade and index == 2:
            material = M.blue_glaze
        K.torus(f"Boiler_Band{index}", (boiler_xy.x, boiler_xy.y, boiler_base + boiler_height * t), band_radius, 0.022, material, major_segments=32, minor_segments=8)
    # rivets on the front
    for index in range(5):
        angle = -2.2 + index * 0.42
        px = boiler_xy.x + math.cos(angle) * boiler_radius * 0.99
        py = boiler_xy.y + math.sin(angle) * boiler_radius * 0.99
        K.sphere(f"Boiler_Rivet{index}", (px, py, boiler_base + boiler_height * 0.52), 0.028, M.gold if upgrade else M.bronze_dark, segments=12, rings=6)
    K.cyl("Boiler_Lid", (boiler_xy.x, boiler_xy.y, boiler_base + boiler_height + 0.015), boiler_radius * 0.45, 0.07, M.copper, vertices=26, bevel=0.02)
    K.sphere("Boiler_LidKnob", (boiler_xy.x, boiler_xy.y, boiler_base + boiler_height + 0.065), 0.065, M.gold, segments=18, rings=9)
    # top of boiler / pipe route
    pipe_top = boiler_base + boiler_height + 0.05
    pipe_xy = boiler_xy + Vector((0.03, 0.03))
    pipe_height = 1.83 if not upgrade else 1.95
    vertical_top = Vector((pipe_xy.x, pipe_xy.y, pipe_height))
    run_end = Vector((pipe_xy.x, pipe_xy.y, pipe_height)) + e * 0.92
    spout_bottom = run_end + Vector((0, 0, -0.31))
    K.cyl_between("Pipe_Riser", (pipe_xy.x, pipe_xy.y, pipe_top), vertical_top, 0.058, M.copper, vertices=16)
    K.cyl_between("Pipe_Run", vertical_top, run_end, 0.058, M.copper, vertices=16)
    K.cyl_between("Pipe_Spout", run_end, spout_bottom, 0.058, M.copper, vertices=16)
    for index, point in enumerate((vertical_top, run_end)):
        K.sphere(f"Pipe_Elbow{index}", point, 0.082, M.copper, segments=18, rings=9)
    K.torus("Pipe_SpoutLip", spout_bottom, 0.07, 0.026, M.gold if upgrade else M.bronze_dark, major_segments=20, minor_segments=7)
    K.torus("Pipe_Flange", (pipe_xy.x, pipe_xy.y, pipe_top + 0.07), 0.075, 0.028, M.bronze_dark, major_segments=22, minor_segments=7)
    # Pressure gauge on the boiler, looking towards the viewer.
    gauge_center = Vector((boiler_xy.x, boiler_xy.y, boiler_base + boiler_height * 0.62)) + n * (boiler_radius + 0.03)
    add_pressure_gauge("Gauge", gauge_center, n, 0.085)
    # Big blue valve hand-wheel mounted on the horizontal pipe.
    valve_pos = pipe_xy.lerp(Vector((run_end.x, run_end.y, pipe_height)), 0.22)
    wheel_center = Vector((valve_pos.x, valve_pos.y, pipe_height)) + n * 0.115
    wheel_radius = 0.155 if upgrade else 0.14
    K.cyl_between("Valve_Stem", Vector((valve_pos.x, valve_pos.y, pipe_height)) + n * 0.045, wheel_center, 0.036, M.copper, vertices=14)
    K.torus("Valve_Wheel", wheel_center, wheel_radius, 0.036, M.blue_glaze, normal=n, major_segments=30, minor_segments=8)
    K.torus("Valve_Grip", wheel_center + n * 0.012, wheel_radius - 0.007, 0.024, M.blue_light, normal=n, major_segments=30, minor_segments=7)
    K.cyl("Valve_Hub", wheel_center, 0.058, 0.09, M.gold, vertices=18, quat=Vector((0, 0, 1)).rotation_difference(n), bevel=0.014)
    for index in range(4):
        angle = math.pi * 0.25 + index * math.pi * 0.5
        direction = e * math.cos(angle) + Vector((0, 0, 1)) * math.sin(angle)
        K.cyl_between(f"Valve_Spoke{index}", wheel_center + n * 0.022 + direction * 0.047, wheel_center + n * 0.022 + direction * (wheel_radius - 0.018), 0.025, M.blue_light, vertices=10)
    # Hanging copper bucket full of foam.
    bucket_center = Vector((jib_end.x - 0.10, jib_end.y - 0.10, 0.0))
    bucket_top = 1.53 if not upgrade else 1.58
    bucket_base = bucket_top - 0.34
    K.cyl_between("Bucket_Rope", jib_end + Vector((0, 0, -0.04)), bucket_center + Vector((0, 0, bucket_top + 0.02)), 0.022, M.rope, vertices=10)
    K.torus("Bucket_Hook", jib_end + Vector((0, 0, -0.09)), 0.055, 0.019, M.gold if upgrade else M.bronze_dark, normal=n, major_segments=20, minor_segments=7)
    bucket_profile = [
        (0.0, 0.0), (0.14, 0.0), (0.21, 0.055), (0.245, 0.30), (0.252, 0.34),
        (0.225, 0.34), (0.21, 0.27), (0.18, 0.10), (0.0, 0.10),
    ]
    K.lathe("Bucket", bucket_profile, M.copper_light if upgrade else M.copper, location=(bucket_center.x, bucket_center.y, bucket_base), sides=28)
    K.torus("Bucket_Rim", bucket_center + Vector((0, 0, bucket_top - 0.005)), 0.238, 0.026, M.gold if upgrade else M.bronze_dark, major_segments=28, minor_segments=8)
    K.torus("Bucket_BaseBand", bucket_center + Vector((0, 0, bucket_base + 0.06)), 0.207, 0.022, M.gold if upgrade else M.bronze_dark, major_segments=28, minor_segments=7)
    # foam heaped above the rim
    K.sphere("Bucket_Beer", bucket_center + Vector((0, 0, bucket_top + 0.005)), 0.21, M.water_honey, scale=(1.0, 1.0, 0.26), segments=24, rings=10)
    for index, (dx, dy, dz, r) in enumerate(((-0.10, -0.03, 0.02, 0.095), (0.03, -0.06, 0.05, 0.11), (0.11, 0.03, 0.025, 0.085), (-0.01, 0.08, 0.03, 0.09))):
        K.sphere(f"Bucket_Foam{index}", bucket_center + Vector((dx, dy, bucket_top + 0.02 + dz)), r, M.foam_blue if upgrade else M.foam, scale=(1.0, 1.0, 0.72), segments=16, rings=8)
    # Beer drop below the spout, catching the light.
    drop = spout_bottom + Vector((0.0, 0.0, -0.14))
    K.sphere("Spout_Drop", drop, 0.055, M.glass_blue if not upgrade else M.water_honey, scale=(0.8, 0.8, 1.35), segments=18, rings=10)
    if upgrade:
        # A second gauge and a gilded pressure vessel top make the level readable.
        K.lathe("Upgrade_Bell", [(0.0, pipe_top - 0.04), (0.19, pipe_top - 0.04), (0.16, pipe_top + 0.04), (0.08, pipe_top + 0.12), (0.0, pipe_top + 0.13)], M.gold_dark, location=(pipe_xy.x, pipe_xy.y, 0), sides=24)
        K.torus("Upgrade_BellBand", (pipe_xy.x, pipe_xy.y, pipe_top - 0.01), 0.195, 0.026, M.gold, major_segments=24, minor_segments=8)
    return name, collection, root


# ---------------------------------------------------------------------------
# Altar of Artyom: marble aedicule, sunburst and a hero with a beer-mug hammer
# ---------------------------------------------------------------------------

def add_altar_statue(sb, root):
    M = K.M
    # Boots and armoured legs.
    for label, sx in (("L", -1), ("R", 1)):
        x = sx * 0.115
        K.sphere("Boot_" + label, (x, -0.055, sb + 0.07), 0.105, M.wood_dark, scale=(0.98, 1.42, 0.78), segments=20, rings=10)
        K.cyl("Greave_" + label, (x, -0.005, sb + 0.28), 0.082, 0.34, M.steel, vertices=18, bevel=0.018)
        K.torus("GreaveBand_" + label, (x, -0.005, sb + 0.43), 0.086, 0.018, M.gold, major_segments=20, minor_segments=7)
        K.torus("GreaveAnkle_" + label, (x, -0.005, sb + 0.14), 0.086, 0.017, M.gold_dark, major_segments=20, minor_segments=7)
        K.sphere("Knee_" + label, (x, -0.03, sb + 0.48), 0.092, M.steel, segments=18, rings=9)
    # Blue tunic skirt, belt and cuirass.
    K.lathe("Tunic", [(0.0, sb + 0.36), (0.25, sb + 0.36), (0.34, sb + 0.47), (0.32, sb + 0.60), (0.27, sb + 0.66), (0.0, sb + 0.66)], M.cloth_dark, sides=26)
    K.torus("Tunic_GoldHem", (0, 0, sb + 0.385), 0.255, 0.033, M.gold, major_segments=28, minor_segments=8)
    K.sphere("Cuirass", (0, -0.015, sb + 0.80), 1.0, M.steel, scale=(0.36, 0.255, 0.36), segments=28, rings=14)
    K.torus("Belt", (0, -0.01, sb + 0.61), 0.31, 0.045, M.gold_dark, major_segments=30, minor_segments=8)
    K.box("Belt_Buckle", (0, -0.285, sb + 0.61), (0.16, 0.065, 0.145), M.gold, bevel=0.035)
    K.box("Chest_Diamond", (0, -0.258, sb + 0.89), (0.16, 0.04, 0.16), M.gold, bevel=0.025, rotation=(0, math.pi * 0.25, 0))
    K.sphere("Chest_Gem", (0, -0.292, sb + 0.89), 0.047, M.blue_glaze, segments=18, rings=9)
    # cape behind the body with a wavy lower edge
    cape_points = [
        (-0.19, sb + 1.08), (0.19, sb + 1.08), (0.35, sb + 0.30), (0.29, sb + 0.20),
        (0.15, sb + 0.255), (0.01, sb + 0.18), (-0.14, sb + 0.255), (-0.29, sb + 0.20), (-0.36, sb + 0.30),
    ]
    K.plate("Cape", cape_points, 0.04, M.blue_cloth, location=(0.0, 0.265, 0.0), yaw=0.0, bevel=0.0)
    K.plate("Cape_Inner", [(x * 0.82, (z - sb) * 0.8 + sb + 0.02) for x, z in cape_points], 0.012, M.blue_light, location=(0.0, 0.225, 0.0), yaw=0.0, bevel=0.0)
    # shoulder guards, neck and head
    for label, sx in (("L", -1), ("R", 1)):
        K.sphere("Pauldron_" + label, (sx * 0.33, -0.01, sb + 1.01), 0.135, M.steel, scale=(1.08, 1.0, 0.9), segments=20, rings=10)
        K.torus("PauldronTrim_" + label, (sx * 0.33, -0.01, sb + 0.945), 0.128, 0.021, M.gold, major_segments=24, minor_segments=7)
    K.cyl("Neck", (0, -0.035, sb + 1.13), 0.078, 0.15, M.skin, vertices=18)
    head_center = Vector((0, -0.035, sb + 1.30))
    K.sphere("Head", head_center, 0.165, M.skin, scale=(0.95, 0.90, 1.06), segments=24, rings=14)
    K.sphere("Hair", (0, 0.015, sb + 1.35), 0.174, M.hair, scale=(1.0, 0.94, 0.86), segments=24, rings=12)
    # curly fringe
    for index, offset in enumerate((-0.11, -0.04, 0.04, 0.11)):
        K.sphere(f"HairCurl{index}", (offset, -0.125, sb + 1.405 - abs(offset) * 0.18), 0.058, M.hair, segments=14, rings=8)
    K.sphere("Beard", (0, -0.125, sb + 1.19), 0.112, M.hair, scale=(0.98, 0.78, 1.06), segments=20, rings=11)
    K.sphere("BeardTip", (0, -0.16, sb + 1.115), 0.058, M.hair, scale=(0.9, 0.7, 1.35), segments=16, rings=9)
    K.sphere("Moustache_L", (-0.06, -0.17, sb + 1.262), 0.05, M.hair, scale=(1.4, 0.55, 0.58), segments=14, rings=8)
    K.sphere("Moustache_R", (0.06, -0.17, sb + 1.262), 0.05, M.hair, scale=(1.4, 0.55, 0.58), segments=14, rings=8)
    K.sphere("Nose", (0, -0.198, sb + 1.285), 0.037, M.skin, scale=(0.9, 1.0, 1.15), segments=16, rings=9)
    for label, sx in (("L", -1), ("R", 1)):
        K.sphere("Eye_" + label, (sx * 0.061, -0.178, sb + 1.325), 0.019, M.iron, segments=12, rings=6)
    # laurel wreath
    K.torus("Laurel", (0, -0.01, sb + 1.415), 0.172, 0.022, M.gold, normal=(0, 0.24, 0.97), major_segments=30, minor_segments=8)
    # blue enamel shield on the left arm
    shield_center = Vector((-0.54, -0.27, sb + 0.86))
    K.cyl("Shield_Field", shield_center, 0.285, 0.075, M.blue_glaze, vertices=32, rotation=(math.pi * 0.5, 0, 0), bevel=0.02)
    K.torus("Shield_Rim", shield_center + Vector((0, -0.045, 0)), 0.264, 0.034, M.gold, normal=(0, -1, 0), major_segments=34, minor_segments=8)
    K.sphere("Shield_Boss", shield_center + Vector((0, -0.075, 0)), 0.085, M.gold, scale=(1.0, 0.5, 1.0), segments=20, rings=10)
    K.box("Shield_CrossV", shield_center + Vector((0, -0.067, 0)), (0.045, 0.038, 0.49), M.gold, bevel=0.015)
    K.box("Shield_CrossH", shield_center + Vector((0, -0.077, 0)), (0.48, 0.038, 0.045), M.gold, bevel=0.015)
    # left arm bent to hold the shield
    shoulder_l = Vector((-0.34, -0.02, sb + 1.0))
    elbow_l = Vector((-0.51, -0.075, sb + 0.82))
    hand_l = Vector((-0.46, -0.23, sb + 0.80))
    K.cyl_between("UpperArm_L", shoulder_l, elbow_l, 0.085, M.skin, vertices=16)
    K.sphere("Elbow_L", elbow_l, 0.09, M.skin, segments=16, rings=9)
    K.cyl_between("Forearm_L", elbow_l, hand_l, 0.078, M.skin, vertices=16)
    K.sphere("Hand_L", hand_l, 0.08, M.skin, segments=16, rings=9)
    # right arm raised, golden bracer
    shoulder_r = Vector((0.34, -0.02, sb + 1.0))
    elbow_r = Vector((0.53, -0.075, sb + 1.19))
    hand_r = Vector((0.62, -0.105, sb + 1.43))
    K.cyl_between("UpperArm_R", shoulder_r, elbow_r, 0.088, M.skin, vertices=16)
    K.sphere("Elbow_R", elbow_r, 0.092, M.skin, segments=16, rings=9)
    forearm_mid = elbow_r.lerp(hand_r, 0.45)
    K.cyl_between("Forearm_R", elbow_r, hand_r, 0.08, M.skin, vertices=16)
    K.cyl_between("Bracer", forearm_mid.lerp(elbow_r, 0.28), forearm_mid.lerp(hand_r, 0.72), 0.098, M.gold_dark, vertices=18, bevel=0.015)
    K.torus("Bracer_Ring", forearm_mid, 0.102, 0.019, M.gold, normal=(hand_r - elbow_r).normalized(), major_segments=24, minor_segments=7)
    K.sphere("Hand_R", hand_r, 0.086, M.skin, segments=18, rings=9)
    # the beer-mug hammer
    mug_xy = Vector((0.69, -0.07, 0.0))
    handle_bottom = hand_r + Vector((0.015, -0.005, -0.02))
    mug_bottom = Vector((mug_xy.x, mug_xy.y, sb + 1.66))
    mug_height = 0.28
    mug_center = mug_bottom + Vector((0, 0, mug_height * 0.5))
    K.cyl_between("Hammer_Handle", handle_bottom, mug_bottom + Vector((0, 0, 0.015)), 0.032, M.wood, vertices=16)
    K.cyl("Hammer_Mug", mug_center, 0.155, mug_height, M.copper_light, vertices=28, bevel=0.028)
    for index, dz in enumerate((-0.105, 0.0, 0.105)):
        K.torus(f"Hammer_MugBand{index}", mug_center + Vector((0, 0, dz)), 0.161, 0.022, M.gold, major_segments=28, minor_segments=8)
    K.torus("Hammer_MugHandle", mug_center + Vector((0.165, 0.0, 0.0)), 0.118, 0.034, M.gold, normal=(0, -1, 0), major_segments=24, minor_segments=8)
    K.cyl("Hammer_MugBottom", mug_center + Vector((0, 0, -mug_height * 0.5 - 0.015)), 0.14, 0.055, M.gold_dark, vertices=24, bevel=0.018)
    # foam crown
    foam_centers = [(-0.075, -0.03, 0.165, 0.095), (0.055, -0.045, 0.175, 0.10), (0.10, 0.04, 0.155, 0.085), (-0.035, 0.055, 0.155, 0.095), (0.0, 0.0, 0.205, 0.085)]
    for index, (dx, dy, dz, r) in enumerate(foam_centers):
        K.sphere(f"Hammer_Foam{index}", (mug_xy.x + dx, mug_xy.y + dy, mug_bottom.z + dz), r, M.foam, scale=(1.0, 1.0, 0.78), segments=18, rings=9)
    K.sphere("Hammer_FoamDrip", (mug_xy.x + 0.14, mug_xy.y - 0.06, mug_bottom.z - 0.015), 0.042, M.foam, scale=(0.85, 0.85, 1.25), segments=14, rings=8)


def build_altar(scene):
    name = "Altar_Artyom"
    collection, root = make_model(name, scene)
    M = K.M
    sun_mat = K.make_material("V3D_Altar_Sun", "#F3C86B", "#D69E3C", roughness=0.36, metallic=0.55, noise_scale=10.0, emission="#FFD37A", emission_strength=0.35)
    # Three broad marble steps.
    K.box("Step_Lower", (0, 0, 0.05), (2.88, 2.88, 0.10), M.stone_cream, bevel=0.045)
    K.box("Step_Mid", (0, 0, 0.155), (2.56, 2.56, 0.11), M.marble_shade, bevel=0.032)
    K.box("Step_Top", (0, 0, 0.265), (2.28, 2.28, 0.11), M.marble, bevel=0.032)
    # gilded circular inlay under the pedestal
    K.cyl("Step_GoldInlay", (0, 0, 0.326), 0.88, 0.012, M.gold, vertices=48)
    K.cyl("Step_GoldInlayInner", (0, 0, 0.334), 0.81, 0.010, M.marble_shade, vertices=48)
    # Pedestal.
    K.box("Pedestal_Base", (0, 0, 0.385), (1.06, 0.98, 0.13), M.marble_shade, bevel=0.035)
    K.box("Pedestal_Shaft", (0, 0, 0.735), (0.84, 0.78, 0.58), M.marble, bevel=0.035)
    K.box("Pedestal_Cap", (0, 0, 1.045), (1.03, 0.96, 0.115), M.marble, bevel=0.038)
    K.box("Pedestal_BandLow", (0, 0, 0.535), (0.885, 0.825, 0.035), M.gold, bevel=0.014)
    K.box("Pedestal_BandHigh", (0, 0, 0.925), (0.885, 0.825, 0.035), M.gold, bevel=0.014)
    for label, sx in (("L", -1), ("R", 1)):
        K.box("Pedestal_Pilaster_" + label, (sx * 0.365, -0.395, 0.735), (0.08, 0.06, 0.56), M.marble_shade, bevel=0.022)
        K.box("Pedestal_PilasterRight_" + label, (0.425, sx * 0.33 - 0.033, 0.735), (0.06, 0.08, 0.56), M.marble_shade, bevel=0.022)
    # Gilded medallion with a beer-mug relief on the front.
    K.cyl("Plaque_Rim", (0, -0.405, 0.74), 0.158, 0.065, M.gold, vertices=32, rotation=(math.pi * 0.5, 0, 0), bevel=0.022)
    K.cyl("Plaque_Field", (0, -0.445, 0.74), 0.118, 0.028, M.honey_glaze, vertices=32, rotation=(math.pi * 0.5, 0, 0))
    K.box("Plaque_Mug", (0, -0.467, 0.725), (0.085, 0.03, 0.105), M.gold, bevel=0.022)
    K.torus("Plaque_MugHandle", (0.065, -0.467, 0.725), 0.037, 0.014, M.gold, normal=(0, -1, 0), major_segments=18, minor_segments=6)
    K.sphere("Plaque_Foam", (0, -0.477, 0.782), 0.041, M.foam, scale=(1.15, 0.4, 0.52), segments=14, rings=7)
    # Statue plinth on top of the pedestal.
    statue_base = 1.155
    K.cyl("Statue_Plinth", (0, 0, 1.125), 0.33, 0.07, M.marble_shade, vertices=32, bevel=0.02)
    K.torus("Statue_PlinthBand", (0, 0, 1.158), 0.305, 0.026, M.gold, major_segments=32, minor_segments=8)
    # Rear colonnade and marble arch.
    arch_y = 0.48
    spring_z = 2.40
    for label, sx in (("L", -1), ("R", 1)):
        cx = sx * 0.74
        K.cyl("ColumnBase_" + label, (cx, arch_y, 0.37), 0.18, 0.10, M.marble_shade, vertices=24, bevel=0.02)
        K.torus("ColumnBaseRing_" + label, (cx, arch_y, 0.426), 0.165, 0.022, M.gold, major_segments=26, minor_segments=7)
        K.cyl("ColumnPlinth_" + label, (cx, arch_y, 0.465), 0.142, 0.065, M.marble, vertices=24, bevel=0.015)
        K.cyl("ColumnShaft_" + label, (cx, arch_y, 1.36), 0.080, 1.79, M.marble, vertices=20)
        # raised flutes give the shaft readable vertical rhythm
        for index in range(8):
            angle = math.tau * index / 8.0
            p0 = Vector((cx + 0.079 * math.cos(angle), arch_y + 0.079 * math.sin(angle), 0.50))
            p1 = Vector((cx + 0.079 * math.cos(angle), arch_y + 0.079 * math.sin(angle), 2.21))
            K.cyl_between(f"ColumnFlute_{label}{index}", p0, p1, 0.014, M.stone_light, vertices=6)
        K.torus("ColumnBandLow_" + label, (cx, arch_y, 0.61), 0.085, 0.018, M.gold, major_segments=22, minor_segments=7)
        K.cyl("ColumnCapital_" + label, (cx, arch_y, 2.285), 0.14, 0.15, M.marble, vertices=24)
        K.torus("ColumnCapitalRing_" + label, (cx, arch_y, 2.225), 0.132, 0.022, M.gold, major_segments=24, minor_segments=7)
        K.box("ColumnAbacus_" + label, (cx, arch_y, 2.392), (0.35, 0.35, 0.075), M.marble, bevel=0.028)
        K.box("ColumnImpost_" + label, (cx, arch_y - 0.03, 2.42), (0.39, 0.39, 0.055), M.gold_dark, bevel=0.018)
    # Arch ring, keystone, tie rod and crown.
    K.arch_ring("Arch", 0.63, 0.84, 0.19, M.marble, (0.0, arch_y, spring_z), yaw=0.0, segments=26, bevel=0.022)
    K.box("Arch_Keystone", (0, arch_y - 0.245, spring_z + 0.80), (0.17, 0.11, 0.22), M.gold, bevel=0.035)
    K.sphere("Arch_KeystoneGem", (0, arch_y - 0.305, spring_z + 0.80), 0.055, M.glass_blue, scale=(1.0, 0.6, 1.05), segments=18, rings=9)
    K.cyl_between("Arch_TieRod", (-0.74, arch_y - 0.10, spring_z + 0.005), (0.74, arch_y - 0.10, spring_z + 0.005), 0.022, M.iron, vertices=10)
    K.sphere("Arch_Finial", (0, arch_y - 0.005, spring_z + 0.88), 0.070, M.gold, segments=20, rings=10)
    K.cyl("Arch_Spire", (0, arch_y - 0.005, spring_z + 0.975), 0.014, 0.15, M.gold, vertices=10)
    # Hanging blue banners with gold trim.
    for label, sx in (("L", -1), ("R", 1)):
        K.box("Banner_" + label, (sx * 0.74, arch_y - 0.20, 2.19), (0.20, 0.033, 0.44), M.blue_cloth, bevel=0.014)
        K.box("BannerTrim_" + label, (sx * 0.74, arch_y - 0.223, 1.965), (0.21, 0.022, 0.035), M.gold, bevel=0.01)
        K.sphere("BannerStar_" + label, (sx * 0.74, arch_y - 0.232, 2.20), 0.052, M.gold, scale=(1.0, 0.35, 1.0), segments=16, rings=8)
    # Golden sunburst halo.
    halo_center = Vector((0, arch_y - 0.06, spring_z - 0.21))
    K.cyl("Sun_Disc", halo_center, 0.44, 0.035, sun_mat, vertices=44, rotation=(math.pi * 0.5, 0, 0))
    K.torus("Sun_Ring", halo_center + Vector((0, -0.03, 0)), 0.40, 0.018, M.gold, normal=(0, -1, 0), major_segments=40, minor_segments=7)
    for index in range(16):
        angle = math.tau * index / 16.0
        direction = Vector((math.cos(angle), 0.0, math.sin(angle)))
        half_len = 0.22 if index % 2 == 0 else 0.15
        p0 = halo_center + direction * 0.43
        p1 = halo_center + direction * (0.43 + half_len)
        K.cyl_between(f"Sun_Ray{index:02d}", p0, p1, 0.021 if index % 2 == 0 else 0.015, sun_mat, vertices=8)
    add_altar_statue(statue_base, root)
    return name, collection, root


# ---------------------------------------------------------------------------
# Registry and rendering
# ---------------------------------------------------------------------------

BUILDERS = {
    "bar": lambda scene: [build_bar(level, scene) for level in (1, 2)],
    "storages": lambda scene: [build_storage(resource, tier, scene) for resource in ("melnik", "badlight") for tier in (1, 2, 3)],
    "wells": lambda scene: [build_well(resource, tier, scene) for resource in ("melnik", "badlight") for tier in (1, 2)],
    "cannon": lambda scene: [build_cannon(level, scene) for level in (1, 2)],
    "crane": lambda scene: [build_crane(level, scene) for level in (1, 2)],
    "altar": lambda scene: [build_altar(scene)],
    "wall": lambda scene: [build_wall(level, scene) for level in (1, 2)],
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", default="all")
    parser.add_argument("--res", type=int, default=768)
    parser.add_argument("--samples", type=int, default=64)
    parser.add_argument("--save", action="store_true")
    parser.add_argument("--preview", action="store_true")
    parser.add_argument("--no-render", action="store_true")
    args = parser.parse_args(args_after_dash())
    os.makedirs(RENDERS, exist_ok=True)
    os.makedirs(MODEL_PREVIEWS, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=TEMPLATE)
    scene = bpy.context.scene
    for obj in list(bpy.data.objects):
        if obj.name.startswith("Template_") and obj.type in {"CAMERA", "LIGHT", "EMPTY", "CURVE"}:
            if obj.type in {"EMPTY", "CURVE"}:
                bpy.data.objects.remove(obj, do_unlink=True)
    guides = bpy.data.collections.get("Template_Guides")
    if guides is not None:
        bpy.data.collections.remove(guides)
    scene.render.resolution_x = 256
    scene.render.resolution_y = 256
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = True
    K.init_palette()
    selected = list(BUILDERS.keys()) if args.only == "all" else [item.strip() for item in args.only.split(",") if item.strip()]
    models_meta = []
    for key in selected:
        for name, collection, root in BUILDERS[key](scene):
            models_meta.append((name, collection, root))
    for index, (name, collection, root) in enumerate(models_meta):
        root.location = (0, 0, 0)
        for _, other_collection, _ in models_meta:
            other_collection.hide_render = other_collection != collection
        if not args.no_render:
            scene.render.resolution_x = args.res
            scene.render.resolution_y = args.res
            scene.cycles.samples = args.samples
            target_dir = MODEL_PREVIEWS if args.preview else RENDERS
            os.makedirs(target_dir, exist_ok=True)
            scene.render.filepath = os.path.join(target_dir, name + ".png")
            started = time.time()
            bpy.ops.render.render(write_still=True)
            print(f"VILLAGE_RENDERED {name} res={args.res} samples={args.samples} seconds={time.time() - started:.1f}", flush=True)
    if args.save:
        columns = 6
        spacing = 5.2
        for index, (name, collection, root) in enumerate(models_meta):
            root.location = ((index % columns) * spacing, -(index // columns) * spacing, 0)
            collection.hide_render = False
        scene.render.resolution_x = 256
        scene.render.resolution_y = 256
        scene.cycles.samples = 64
        bpy.ops.wm.save_as_mainfile(filepath=MASTER, check_existing=False)
        print("VILLAGE_MASTER_SAVED", MASTER, "MODELS", len(models_meta), flush=True)


if __name__ == "__main__":
    main()
