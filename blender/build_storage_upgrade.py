"""Склады Мельника и Бадлайта в стиле утверждённой Пивоварни.

Параметры: --resource melnik|badlight, --tier 1|2|3,
--stage blocking|instances|pbr|lighting.
Сохраняются игровой след 3 x 3, основание 2,92 x 2,92 м и камера спрайтов.
"""

import math
import sys
from pathlib import Path


HERE = Path(__file__).resolve().parent
WORKSPACE = HERE.parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

import tuscan_kit as T  # noqa: E402


STAGE = "blocking"
RESOURCE = "melnik"
TIER = 1
RES = 1024
SAMPLES = 64


def parse_args():
    global STAGE, RESOURCE, TIER, RES, SAMPLES
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--stage":
            STAGE = value
        elif key == "--resource":
            RESOURCE = value
        elif key == "--tier":
            TIER = int(value)
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        index += 2
    if STAGE not in {"blocking", "instances", "pbr", "lighting"}:
        raise SystemExit("Неизвестный этап: %s" % STAGE)
    if RESOURCE not in {"melnik", "badlight"}:
        raise SystemExit("Неизвестный ресурс: %s" % RESOURCE)
    if TIER not in {1, 2, 3}:
        raise SystemExit("Поддерживаются ступени 1, 2 и 3")


parse_args()

scene, camera = T.open_template()
CAMERA_BEFORE = T.camera_signature(camera)
TITLE = "Melnik" if RESOURCE == "melnik" else "Badlight"
collection, root = T.begin_asset("%sStorage_T%d" % (TITLE, TIER))
font_path = WORKSPACE / "assets" / "fonts" / "CormorantGaramond-Bold.ttf"
serif_font = bpy.data.fonts.load(str(font_path), check_existing=True)

HONEY = RESOURCE == "melnik"
BODY = "stucco" if HONEY else "stucco_cream"
ACCENT = "gold" if HONEY else "blue_paint"
GLOW = "glass" if HONEY else "glass_blue"
BRAND = "GRANO" if HONEY else "LUCE"

# ---------------------------------------------------------------------------
# Основание, стены и общие габариты
# ---------------------------------------------------------------------------

FOOTPRINT_HALF = 1.50
BASE_LOWER_H = 0.14
BASE_UPPER_H = 0.08
BASE_TOP = BASE_LOWER_H + BASE_UPPER_H

W_HALF = 1.26
D_HALF = 1.10
WALL_T = 0.16
INNER_X = W_HALF - WALL_T
INNER_Y = D_HALF - WALL_T
STONE_BAND_Z = 0.62

EAVE_Z = {1: 1.54, 2: 1.72, 3: 1.92}[TIER]
ROOF_EAVE_X = 1.455
ROOF_EAVE_Y = 1.32
ROOF_EAVE_Z = EAVE_Z + 0.055
ROOF_APEX_Z = ROOF_EAVE_Z + {1: 0.80, 2: 0.82, 3: 0.86}[TIER]
RIDGE_HALF_X = {1: 0.40, 2: 0.48, 3: 0.54}[TIER]
LANTERN_SIDES = 8 if TIER < 3 else 12

T.add_box(
    "Plinth_Lower", (0.0, 0.0, BASE_LOWER_H * 0.5), (2.92, 2.92, BASE_LOWER_H),
    "trim", bevel=0.03,
)
T.add_box(
    "Plinth_Upper", (0.0, 0.0, BASE_LOWER_H + BASE_UPPER_H * 0.5),
    (2.78, 2.78, BASE_UPPER_H), "stone", bevel=0.022,
)

bands = {}
for side in ("front", "back", "right", "left"):
    if side in {"front", "back"}:
        sign_y = -1.0 if side == "front" else 1.0
        center_x = 0.0
        center_y = sign_y * (D_HALF - WALL_T * 0.5)
        size_x = W_HALF * 2.0
        size_y = WALL_T
    else:
        sign_x = 1.0 if side == "right" else -1.0
        center_x = sign_x * (W_HALF - WALL_T * 0.5)
        center_y = 0.0
        size_x = WALL_T
        size_y = (D_HALF - WALL_T) * 2.0
    label = side.capitalize()
    lower = T.add_box(
        "Walls_%s_Stone" % label,
        (center_x, center_y, (BASE_TOP + STONE_BAND_Z) * 0.5),
        (size_x, size_y, STONE_BAND_Z - BASE_TOP), "stone",
    )
    upper = T.add_box(
        "Walls_%s_Stucco" % label,
        (center_x, center_y, (STONE_BAND_Z + EAVE_Z) * 0.5),
        (size_x, size_y, EAVE_Z - STONE_BAND_Z), BODY,
    )
    bands[side] = (lower, upper)

T.add_box(
    "Socle_Ledge", (0.0, 0.0, STONE_BAND_Z + 0.015), (2.60, 2.28, 0.060), "trim", bevel=0.014,
)
T.add_box(
    "Accent_Band", (0.0, 0.0, EAVE_Z - 0.060), (2.58, 2.26, 0.066), ACCENT, bevel=0.014,
)
T.add_box(
    "Accent_Bead", (0.0, 0.0, EAVE_Z - 0.098), (2.59, 2.27, 0.022), "gold", bevel=0.006,
)
T.add_box(
    "Eave_Cornice", (0.0, 0.0, EAVE_Z + 0.028), (2.72, 2.40, 0.082), "trim", bevel=0.020,
)

for label, sx in (("FrontL", -1.0), ("FrontR", 1.0), ("BackR", 1.0), ("BackL", -1.0)):
    sy = -1.0 if label.startswith("Front") else 1.0
    T.add_box(
        "Pilaster_%s" % label,
        (sx * (W_HALF - 0.055), sy * (D_HALF - 0.055), (BASE_TOP + EAVE_Z) * 0.5 - 0.02),
        (0.17, 0.17, EAVE_Z - BASE_TOP - 0.08), "trim", bevel=0.020,
    )

OPENINGS = {
    "front": [
        {"name": "MainDoor", "offset": -0.30, "radius": 0.27, "bottom": 0.24, "spring": 0.74, "kind": "door"},
    ],
    "right": [
        {"name": "SideDoor", "offset": 0.30, "radius": 0.24, "bottom": 0.24, "spring": 0.75, "kind": "door"},
        {"name": "LoftWindow", "offset": -0.52, "radius": 0.16,
         "bottom": EAVE_Z - 0.58, "spring": EAVE_Z - 0.40, "kind": "window"},
    ],
}
if TIER >= 2:
    OPENINGS["front"].append(
        {"name": "FrontLoftWindow", "offset": -0.30, "radius": 0.15,
         "bottom": 1.10, "spring": 1.27, "kind": "window"},
    )


def opening_face(side, offset):
    if side == "front":
        return (offset, -D_HALF, 0.0), 0.0
    if side == "back":
        return (offset, D_HALF, 0.0), math.pi
    if side == "right":
        return (W_HALF, offset, 0.0), math.pi * 0.5
    return (-W_HALF, offset, 0.0), -math.pi * 0.5


for side, specs in OPENINGS.items():
    for spec in specs:
        face, yaw = opening_face(side, spec["offset"])
        for target in bands[side]:
            cutter = T.add_arch_prism(
                "CUT_%s_%s" % (side, spec["name"]), spec["radius"], spec["spring"],
                spec["bottom"], -0.06, WALL_T + 0.08, face, yaw,
            )
            T.boolean_cut(target, cutter)
for band_pair in bands.values():
    for band_obj in band_pair:
        T.add_bevel(band_obj, 0.005, segments=2, angle=34.0)

for side, specs in OPENINGS.items():
    for spec in specs:
        face, yaw = opening_face(side, spec["offset"])
        if spec["kind"] == "door":
            leaf = T.add_arch_solid(
                spec["name"] + "_Leaf", spec["radius"], spec["spring"], spec["bottom"],
                0.058, 0.116, face, yaw, "oak",
            )
            T.add_bevel(leaf, 0.004, segments=2, angle=35.0)
            handle_pos = (
                face[0] + (0.0 if side == "front" else 0.13),
                face[1] - (0.13 if side == "front" else 0.0),
                (spec["bottom"] + spec["spring"]) * 0.5 + 0.10,
            )
            if side == "front":
                T.add_torus_xz(
                    spec["name"] + "_Ring", handle_pos, 0.040, 0.011, "gold",
                )
            else:
                T.add_sphere(
                    spec["name"] + "_Knob", 0.038, handle_pos, "gold", segments=18, rings=9,
                )
        else:
            T.add_arch_glass(
                "Glass_%s_%s" % (side, spec["name"]), spec["radius"], spec["spring"],
                spec["bottom"], 0.096, face, yaw, GLOW,
            )

# ---------------------------------------------------------------------------
# Вывеска и подвесной фонарь
# ---------------------------------------------------------------------------

SIGN_X = 0.55
SIGN_Z = EAVE_Z - 0.33
SIGN_W = 0.78
SIGN_H = 0.20
T.add_box(
    "Storage_Sign_Board", (SIGN_X, -D_HALF - 0.018, SIGN_Z), (SIGN_W, 0.034, SIGN_H),
    "oak", bevel=0.012,
)
T.add_box(
    "Storage_Sign_Top", (SIGN_X, -D_HALF - 0.037, SIGN_Z + SIGN_H * 0.5 - 0.012),
    (SIGN_W - 0.012, 0.008, 0.013), "gold", bevel=0.003,
)
T.add_box(
    "Storage_Sign_Bottom", (SIGN_X, -D_HALF - 0.037, SIGN_Z - SIGN_H * 0.5 + 0.012),
    (SIGN_W - 0.012, 0.008, 0.013), "gold", bevel=0.003,
)
T.add_text(
    "Storage_Sign_Text", BRAND, 0.108, (SIGN_X, -D_HALF - 0.041, SIGN_Z - 0.004),
    (math.pi * 0.5, 0.0, 0.0), "gold", extrude=0.004, font=serif_font,
)

# Resource medallion bel ow the sign, right of the door.
MED_X = 0.82
MED_Z = 0.88
MED_Y = -D_HALF - 0.020
T.add_cylinder(
    "Resource_Medallion_Rim", 0.108, 0.030, (MED_X, MED_Y, MED_Z), "gold", segments=24,
    rotation=(math.pi * 0.5, 0.0, 0.0), bevel=0.006,
)
T.add_cylinder(
    "Resource_Medallion_Glass", 0.075, 0.038, (MED_X, MED_Y - 0.004, MED_Z), GLOW,
    segments=24, rotation=(math.pi * 0.5, 0.0, 0.0),
)
T.add_sphere(
    "Resource_Medallion_Boss", 0.026, (MED_X, MED_Y - 0.032, MED_Z), "gold",
    segments=14, rings=8, scale=(1.0, 0.55, 1.0),
)

LANT_X = 1.04
LANT_Z = EAVE_Z - 0.43
LANT_Y = -D_HALF - 0.18
T.add_cylinder_between(
    "WallLantern_Arm", (LANT_X, -D_HALF, LANT_Z + 0.19), (LANT_X, LANT_Y, LANT_Z + 0.19),
    0.016, "iron", segments=10,
)
T.add_cylinder_between(
    "WallLantern_Brace", (LANT_X, -D_HALF, LANT_Z + 0.02), (LANT_X, LANT_Y + 0.02, LANT_Z + 0.19),
    0.010, "iron", segments=8,
)
T.add_cylinder_between(
    "WallLantern_Rod", (LANT_X, LANT_Y, LANT_Z + 0.19), (LANT_X, LANT_Y, LANT_Z + 0.085),
    0.009, "iron", segments=8,
)
T.add_cylinder(
    "WallLantern_Glass", 0.060, 0.145, (LANT_X, LANT_Y, LANT_Z), GLOW, segments=8,
    smooth=False, bevel=0.006,
)
T.add_cylinder(
    "WallLantern_Base", 0.077, 0.028, (LANT_X, LANT_Y, LANT_Z - 0.085), "iron", segments=8,
    smooth=False, bevel=0.006,
)
T.add_cylinder(
    "WallLantern_Crown", 0.085, 0.025, (LANT_X, LANT_Y, LANT_Z + 0.083), "iron", segments=8,
    smooth=False, bevel=0.006,
)
cap = T.radial_pyramid(
    "WallLantern_Cap", 4, 0.108, 0.012, LANT_Z + 0.092, LANT_Z + 0.185, math.pi * 0.25,
    "iron", center=(LANT_X, LANT_Y),
)
T.add_sphere(
    "WallLantern_Finial", 0.026, (LANT_X, LANT_Y, LANT_Z + 0.198), "gold", segments=14, rings=8,
)

# ---------------------------------------------------------------------------
# Вальмовая терракотовая кровля
# ---------------------------------------------------------------------------

ex, ey, ez = ROOF_EAVE_X, ROOF_EAVE_Y, ROOF_EAVE_Z
rx, rz = RIDGE_HALF_X, ROOF_APEX_Z
roof_verts = [
    (-ex, -ey, ez), (ex, -ey, ez), (ex, ey, ez), (-ex, ey, ez),
    (rx, 0.0, rz), (-rx, 0.0, rz),
]
roof_faces = [
    (0, 1, 4, 5),
    (2, 3, 5, 4),
    (1, 2, 4),
    (3, 0, 5),
]
roof = T.new_mesh_object("Roof_Hip", roof_verts, roof_faces, "roof")
T.recalc_normals(roof)
roof.modifiers.new("Roof_Thickness", "SOLIDIFY").thickness = 0.04
roof.modifiers.new("Roof_Bevel", "BEVEL").width = 0.010
roof.modifiers["Roof_Bevel"].segments = 2

for label, y_pos in (("Front", -ey - 0.010), ("Back", ey + 0.010)):
    T.add_box(
        "Roof_Fascia_%s" % label, (0.0, y_pos, ez - 0.012),
        (ex * 2.0 + 0.06, 0.050, 0.070), "trim", bevel=0.014,
    )
for label, x_pos in (("Right", ex + 0.010), ("Left", -ex - 0.010)):
    T.add_box(
        "Roof_Fascia_%s" % label, (x_pos, 0.0, ez - 0.012),
        (0.050, ey * 2.0 + 0.06, 0.070), "trim", bevel=0.014,
    )
T.add_cylinder_between(
    "Roof_Ridge", (-rx, 0.0, rz + 0.022), (rx, 0.0, rz + 0.022), 0.034, "roof",
    segments=12,
)

# ---------------------------------------------------------------------------
# Кровельный фонарь: у ступени 1 золотое навершие, у 2–3 — остеклённый барабан
# ---------------------------------------------------------------------------

if TIER == 1:
    T.add_cylinder(
        "Roof_Finial_Stem", 0.026, 0.16, (0.0, 0.0, rz + 0.07), "gold", segments=14,
    )
    T.add_sphere(
        "Roof_Finial_Ball", 0.060, (0.0, 0.0, rz + 0.175), "gold", segments=20, rings=10,
    )
    T.add_cylinder(
        "Roof_Finial_Spire", 0.012, 0.11, (0.0, 0.0, rz + 0.285), "gold", segments=10,
    )
    LANTERN_DRUM_R = 0.0
    LANTERN_TOP_Z = rz + 0.28
else:
    LANTERN_DRUM_R = 0.20 if TIER == 2 else 0.245
    LANTERN_DRUM_H = 0.22 if TIER == 2 else 0.27
    LANTERN_BASE_Z = rz + 0.005
    T.add_cylinder(
        "RoofLantern_Base", LANTERN_DRUM_R + 0.105, 0.075, (0.0, 0.0, LANTERN_BASE_Z + 0.015),
        "trim", segments=LANTERN_SIDES, smooth=False, bevel=0.012,
    )
    T.add_cylinder(
        "RoofLantern_GoldBase", LANTERN_DRUM_R + 0.035, 0.024, (0.0, 0.0, LANTERN_BASE_Z + 0.065),
        "gold", segments=LANTERN_SIDES, smooth=False,
    )
    DRUM_START = LANTERN_BASE_Z + 0.077
    T.add_cylinder(
        "RoofLantern_Glass", LANTERN_DRUM_R, LANTERN_DRUM_H,
        (0.0, 0.0, DRUM_START + LANTERN_DRUM_H * 0.5), GLOW,
        segments=LANTERN_SIDES, smooth=False, bevel=0.006,
    )
    DRUM_TOP = DRUM_START + LANTERN_DRUM_H
    T.add_cylinder(
        "RoofLantern_GoldTop", LANTERN_DRUM_R + 0.035, 0.024, (0.0, 0.0, DRUM_TOP + 0.012),
        "gold", segments=LANTERN_SIDES, smooth=False,
    )
    T.add_cylinder(
        "RoofLantern_Eave", LANTERN_DRUM_R + 0.125, 0.065, (0.0, 0.0, DRUM_TOP + 0.057),
        "trim", segments=LANTERN_SIDES, smooth=False, bevel=0.010,
    )
    CONE_BOTTOM = DRUM_TOP + 0.085
    CONE_TOP = CONE_BOTTOM + (0.37 if TIER == 2 else 0.43)
    T.radial_pyramid(
        "RoofLantern_Cone", LANTERN_SIDES, LANTERN_DRUM_R + 0.16, 0.018,
        CONE_BOTTOM, CONE_TOP, math.pi / LANTERN_SIDES, "roof", center=(0.0, 0.0),
    )
    T.add_sphere(
        "RoofLantern_Finial", 0.048 if TIER == 2 else 0.055,
        (0.0, 0.0, CONE_TOP + 0.045), "gold", segments=18, rings=9,
    )
    T.add_cylinder(
        "RoofLantern_Spire", 0.011, 0.10, (0.0, 0.0, CONE_TOP + 0.125), "gold", segments=10,
    )
    LANTERN_TOP_Z = CONE_TOP + 0.17

# ---------------------------------------------------------------------------
# Товар у входа: мешки зерна или ящик с синими бутылками, бочка у левого угла
# ---------------------------------------------------------------------------


def add_barrel(prefix, x, y, base_z, radius, height):
    rings = [
        (base_z, radius * 0.80),
        (base_z + height * 0.10, radius * 0.94),
        (base_z + height * 0.34, radius),
        (base_z + height * 0.66, radius),
        (base_z + height * 0.90, radius * 0.94),
        (base_z + height, radius * 0.80),
    ]
    T.add_lathe_vertical(prefix + "_Body", (x, y), rings, "oak", segments=24, bevel=0.004)
    for index, (z_offset, hoop_radius) in enumerate(((0.18, 0.94), (0.50, 1.01), (0.82, 0.94))):
        T.add_cylinder(
            "%s_Hoop_%d" % (prefix, index), radius * hoop_radius, 0.017,
            (x, y, base_z + height * z_offset), "iron", segments=24, bevel=0.003,
        )
    T.add_cylinder(
        prefix + "_Head", radius * 0.78, 0.012, (x, y, base_z + height + 0.004),
        "oak", segments=24,
    )
    T.add_cylinder(
        prefix + "_Bung", radius * 0.15, 0.016, (x, y, base_z + height + 0.016),
        "soot", segments=14,
    )


add_barrel("Cask_Front", -1.18, -1.19, BASE_TOP, 0.115, 0.36)

GOODS = []
if HONEY:
    sack_positions = [(0.77, -1.19, BASE_TOP, 0.150, 0.29), (1.05, -1.17, BASE_TOP, 0.145, 0.27)]
    if TIER >= 2:
        sack_positions.append((0.91, -1.19, BASE_TOP + 0.245, 0.135, 0.26))
    if TIER >= 3:
        sack_positions.append((1.19, -1.04, BASE_TOP, 0.140, 0.27))
    for index, (x, y, z0, radius, height) in enumerate(sack_positions):
        # Мягкий мешок с округлым пузом и перехваченной горловиной.
        rings = [
            (z0, radius * 0.48),
            (z0 + height * 0.045, radius * 0.82),
            (z0 + height * 0.20, radius),
            (z0 + height * 0.66, radius),
            (z0 + height * 0.87, radius * 0.80),
            (z0 + height * 0.96, radius * 0.44),
            (z0 + height, radius * 0.56),
        ]
        T.add_lathe_vertical(
            "Sack_%d_Body" % index, (x, y), rings, "fabric_cream", segments=24, bevel=0.005,
        )
        T.add_cylinder(
            "Sack_%d_Tie" % index, radius * 0.53, 0.024,
            (x, y, z0 + height * 0.952), "gold", segments=18, bevel=0.004,
        )
        for ear_index, ear_x in enumerate((-radius * 0.34, radius * 0.34)):
            T.add_sphere(
                "Sack_%d_Ear_%d" % (index, ear_index), radius * 0.34,
                (x + ear_x, y, z0 + height + 0.012), "fabric_cream",
                segments=16, rings=8, scale=(0.86, 0.82, 0.64),
            )
        GOODS.append({"kind": "sack", "index": index, "center": (x, y, z0 + height)})
else:
    crate_x, crate_y = 0.92, -1.16
    T.add_box(
        "BottleCrate", (crate_x, crate_y, BASE_TOP + 0.12), (0.38, 0.24, 0.24),
        "oak", bevel=0.014,
    )
    T.add_box(
        "BottleCrate_SlatFront", (crate_x, crate_y - 0.125, BASE_TOP + 0.15), (0.36, 0.018, 0.035),
        "oak_dark", bevel=0.006,
    )
    T.add_box(
        "BottleCrate_SlatFrontLow", (crate_x, crate_y - 0.125, BASE_TOP + 0.075), (0.36, 0.018, 0.035),
        "oak_dark", bevel=0.006,
    )
    bottle_offsets = [(-0.10, -0.04), (0.0, -0.04), (0.10, -0.04)]
    if TIER >= 2:
        bottle_offsets += [(-0.05, 0.055)]
    if TIER >= 3:
        bottle_offsets += [(0.05, 0.055)]
    for index, (dx, dy) in enumerate(bottle_offsets):
        bx, by = crate_x + dx, crate_y + dy
        T.add_cylinder(
            "BlueBottle_%d_Body" % index, 0.032, 0.17, (bx, by, BASE_TOP + 0.325),
            "glass_blue", segments=16, bevel=0.006,
        )
        T.add_cylinder(
            "BlueBottle_%d_Neck" % index, 0.014, 0.055, (bx, by, BASE_TOP + 0.437),
            "glass_blue", segments=12,
        )
        T.add_cylinder(
            "BlueBottle_%d_Cap" % index, 0.018, 0.018, (bx, by, BASE_TOP + 0.474),
            "gold", segments=12,
        )
        GOODS.append({"kind": "bottle", "index": index, "center": (bx, by, BASE_TOP + 0.47)})

# Небольшая голубая бутыль-кристалл у ступени 2–3.
if not HONEY and TIER >= 2:
    T.add_lathe_vertical(
        "BlueCarafe_Body", (-1.18, -1.19),
        [
            (BASE_TOP, 0.075), (BASE_TOP + 0.06, 0.10), (BASE_TOP + 0.18, 0.095),
            (BASE_TOP + 0.26, 0.060), (BASE_TOP + 0.31, 0.040),
        ],
        "glass_blue", segments=20, bevel=0.004,
    )
    T.add_cylinder(
        "BlueCarafe_Stopper", 0.040, 0.035, (-1.18, -1.19, BASE_TOP + 0.33),
        "gold", segments=16, bevel=0.006,
    )


# ---------------------------------------------------------------------------
# Шаг 2: инстансы — обрамления, ставни, черепица, кронштейны, руст, товар
# ---------------------------------------------------------------------------

def frame_spec(side, spec, thickness):
    face, yaw = opening_face(side, spec["offset"])
    return {
        "face_x": face[0], "face_y": face[1], "yaw": yaw,
        "radius": spec["radius"], "thickness": thickness,
        "spring": spec["spring"], "bottom": spec["bottom"],
    }


def spawn_local(proto, label, face, yaw, local_offset):
    matrix = (
        Matrix.Translation((face[0], face[1], 0.0))
        @ Matrix.Rotation(yaw, 4, "Z")
        @ Matrix.Translation(local_offset)
    )
    return T.spawn_instance(proto, label, matrix)


def build_details():
    # --- Каменные обрамления дверей и окон ---
    main_door = next(s for s in OPENINGS["front"] if s["name"] == "MainDoor")
    T.place_arch_instances(
        "StorageMainDoor",
        T.make_arch_family("StorageMainDoor", 0.27, 0.055, 0.74, 0.24, with_sill=False, material="trim"),
        [frame_spec("front", main_door, 0.055)],
    )
    side_door = next(s for s in OPENINGS["right"] if s["name"] == "SideDoor")
    T.place_arch_instances(
        "StorageSideDoor",
        T.make_arch_family("StorageSideDoor", 0.24, 0.050, 0.75, 0.24, with_sill=False, material="trim"),
        [frame_spec("right", side_door, 0.050)],
    )
    side_window = next(s for s in OPENINGS["right"] if s["name"] == "LoftWindow")
    T.place_arch_instances(
        "StorageLoftWindow",
        T.make_arch_family(
            "StorageLoftWindow", 0.16, 0.042, side_window["spring"], side_window["bottom"],
            with_sill=True, material="trim",
        ),
        [frame_spec("right", side_window, 0.042)],
    )
    if TIER >= 2:
        front_window = next(s for s in OPENINGS["front"] if s["name"] == "FrontLoftWindow")
        T.place_arch_instances(
            "StorageFrontLoftWindow",
            T.make_arch_family(
                "StorageFrontLoftWindow", 0.15, 0.042, front_window["spring"], front_window["bottom"],
                with_sill=True, material="trim",
            ),
            [frame_spec("front", front_window, 0.042)],
        )

    # --- Ставни: зелёные у Мельника, синие у Бадлайта ---
    shutter_width = 0.082
    shutter_height = 0.30
    shutter_parts = [
        ((0.0, -0.012, 0.0), (shutter_width, 0.022, shutter_height)),
        ((-(shutter_width * 0.5 - 0.008), -0.014, 0.0), (0.016, 0.028, shutter_height)),
        (((shutter_width * 0.5 - 0.008), -0.014, 0.0), (0.016, 0.028, shutter_height)),
        ((0.0, -0.015, shutter_height * 0.5 - 0.009), (shutter_width, 0.030, 0.018)),
        ((0.0, -0.015, -shutter_height * 0.5 + 0.009), (shutter_width, 0.030, 0.018)),
    ]
    for louver_z in (-0.104, -0.052, 0.0, 0.052, 0.104):
        shutter_parts.append(((0.0, -0.025, louver_z), (shutter_width - 0.028, 0.009, 0.015)))
    shutter_proto = T.finalize_proto(
        T.add_combined_boxes(
            "StorageShutterProto", shutter_parts, "green" if HONEY else "blue_paint", bevel=0.003,
        ),
        "PROTO_StorageShutter",
    )
    for side, specs in OPENINGS.items():
        for spec in specs:
            if spec["kind"] != "window":
                continue
            face, yaw = opening_face(side, spec["offset"])
            center_z = (spec["bottom"] + spec["spring"]) * 0.5
            offset = spec["radius"] + 0.042 + 0.004 + shutter_width * 0.5
            base = Matrix.Translation((face[0], face[1], center_z)) @ Matrix.Rotation(yaw, 4, "Z")
            for side_sign in (-1.0, 1.0):
                T.spawn_instance(
                    shutter_proto, "StorageShutter",
                    base @ Matrix.Translation((side_sign * offset, 0.0, 0.0)),
                )

    # --- Доски и железные/золотые накладки на дверях ---
    plank_proto = T.finalize_proto(
        T.add_box("StorageDoorPlankProto", (0.0, 0.0, 0.0), (0.032, 0.018, 0.45), "oak", bevel=0.005),
        "PROTO_StorageDoorPlank",
    )
    strap_proto = T.finalize_proto(
        T.add_box("StorageStrapProto", (0.0, 0.0, 0.0), (0.40, 0.016, 0.034), "gold" if HONEY else "iron", bevel=0.006),
        "PROTO_StorageStrap",
    )
    stud_proto = T.finalize_proto(
        T.add_sphere("StorageStudProto", 0.017, (0.0, 0.0, 0.0), "gold", segments=12, rings=6),
        "PROTO_StorageStud",
    )
    for side in ("front", "right"):
        for spec in OPENINGS[side]:
            if spec["kind"] != "door":
                continue
            face, yaw = opening_face(side, spec["offset"])
            center_z = (spec["bottom"] + spec["spring"]) * 0.5
            plank_xs = (-0.15, -0.05, 0.05, 0.15) if spec["radius"] > 0.25 else (-0.11, 0.0, 0.11)
            for local_x in plank_xs:
                spawn_local(
                    plank_proto, "StorageDoorPlank", face, yaw,
                    (local_x, -0.066, center_z),
                )
            for strap_z in (spec["bottom"] + 0.21, spec["bottom"] + 0.42):
                spawn_local(strap_proto, "StorageDoorStrap", face, yaw, (0.0, -0.080, strap_z))
                for local_x in (-0.13, 0.0, 0.13):
                    spawn_local(stud_proto, "StorageDoorStud", face, yaw, (local_x, -0.091, strap_z))

    # --- Черепичные рёбра четырёх скатов ---
    roof_rib_proto = T.finalize_proto(
        T.add_box("StorageRoofRibProto", (0.0, 0.5, 0.018), (0.044, 1.0, 0.032), "tile", bevel=0.011),
        "PROTO_StorageRoofRib",
    )

    def spawn_rib(eave, ridge, label="StorageRoofRib"):
        direction = ridge - eave
        length = direction.length
        y_axis = direction.normalized()
        x_axis = Vector((0.0, 0.0, 1.0)).cross(y_axis)
        if x_axis.length < 1e-5:
            x_axis = Vector((1.0, 0.0, 0.0))
        x_axis.normalize()
        z_axis = x_axis.cross(y_axis).normalized()
        origin = eave + y_axis * 0.010 + Vector((0.0, 0.0, 0.012))
        T.spawn_instance(
            roof_rib_proto, label,
            T.make_frame_matrix(x_axis, y_axis, z_axis, origin, length - 0.028),
        )

    cursor = -ex + 0.10
    while cursor <= ex - 0.10 + 1e-5:
        ridge_x = max(-rx, min(rx, cursor))
        for sy in (-1.0, 1.0):
            spawn_rib(
                Vector((cursor, sy * ey, ez)),
                Vector((ridge_x, 0.0, rz)),
            )
        cursor += 0.130
    cursor = -ey + 0.10
    while cursor <= ey - 0.10 + 1e-5:
        for sx in (-1.0, 1.0):
            spawn_rib(
                Vector((sx * ex, cursor, ez)),
                Vector((sx * rx, 0.0, rz)),
            )
        cursor += 0.130

    # --- Коньковые черепицы ---
    ridge_proto = T.finalize_proto(
        T.add_cylinder(
            "StorageRidgeCapProto", 0.034, 0.17, (0.0, 0.0, 0.0), "tile",
            segments=12, rotation=(0.0, math.pi * 0.5, 0.0), smooth=True,
        ),
        "PROTO_StorageRidgeCap",
    )
    ridge_x = -rx + 0.035
    while ridge_x <= rx - 0.035 + 1e-5:
        T.spawn_instance(
            ridge_proto, "StorageRidgeCap", Matrix.Translation((ridge_x, 0.0, rz + 0.040)),
        )
        ridge_x += 0.155

    # --- Кронштейны-дентекулы под свесом ---
    dentil_proto = T.finalize_proto(
        T.add_box("StorageDentilProto", (0.0, 0.0, 0.0), (0.075, 0.082, 0.090), "trim", bevel=0.012),
        "PROTO_StorageDentil",
    )
    for label, y_pos in (("Front", -D_HALF - 0.040), ("Back", D_HALF + 0.040)):
        cursor = -W_HALF + 0.11
        while cursor <= W_HALF - 0.11 + 1e-5:
            T.spawn_instance(
                dentil_proto, "StorageDentil", Matrix.Translation((cursor, y_pos, EAVE_Z - 0.085)),
            )
            cursor += 0.175
    for label, x_pos in (("Right", W_HALF + 0.040), ("Left", -W_HALF - 0.040)):
        cursor = -D_HALF + 0.13
        while cursor <= D_HALF - 0.13 + 1e-5:
            T.spawn_instance(
                dentil_proto, "StorageDentil", Matrix.Translation((x_pos, cursor, EAVE_Z - 0.085)),
            )
            cursor += 0.175

    # --- Рустованные углы ---
    quoin_proto = T.finalize_proto(
        T.add_box("StorageQuoinProto", (0.0, 0.0, 0.0), (0.205, 0.205, 0.095), "trim", bevel=0.016),
        "PROTO_StorageQuoin",
    )
    quoin_levels = []
    z_cursor = BASE_TOP + 0.24
    while z_cursor <= EAVE_Z - 0.19 + 1e-5:
        quoin_levels.append(z_cursor)
        z_cursor += 0.235
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            for level, qz in enumerate(quoin_levels):
                offset = 0.018 if level % 2 == 0 else 0.0
                T.spawn_instance(
                    quoin_proto, "StorageQuoin",
                    Matrix.Translation((sx * (W_HALF - 0.020 + offset), sy * (D_HALF - 0.020 + offset), qz)),
                )

    # --- Стёкла фонаря: переплёты и рёбра шатровой кровли ---
    if TIER >= 2:
        lantern_bottom = DRUM_START + 0.008
        lantern_top = DRUM_TOP - 0.008
        mullion_proto = T.finalize_proto(
            T.add_box(
                "StorageLanternMullionProto", (0.0, 0.0, 0.0),
                (0.028, 0.028, LANTERN_DRUM_H - 0.010), "iron", bevel=0.005,
            ),
            "PROTO_StorageLanternMullion",
        )
        for index in range(LANTERN_SIDES):
            angle = 2.0 * math.pi * (index + 0.5) / LANTERN_SIDES
            radius = LANTERN_DRUM_R + 0.010
            matrix = (
                Matrix.Translation((math.cos(angle) * radius, math.sin(angle) * radius, (lantern_bottom + lantern_top) * 0.5))
                @ Matrix.Rotation(angle, 4, "Z")
            )
            T.spawn_instance(mullion_proto, "StorageLanternMullion", matrix)
        rib_start_r = LANTERN_DRUM_R + 0.15
        rib_end_r = 0.045
        rib_proto = T.finalize_proto(
            T.add_cylinder_between(
                "StorageLanternRibProto",
                (rib_start_r, 0.0, CONE_BOTTOM + 0.012),
                (rib_end_r, 0.0, CONE_TOP - 0.020),
                0.011, "tile", segments=8,
            ),
            "PROTO_StorageLanternRib",
        )
        for index in range(LANTERN_SIDES):
            angle = 2.0 * math.pi * (index + 0.5) / LANTERN_SIDES
            T.spawn_instance(
                rib_proto, "StorageLanternRib", Matrix.Rotation(angle, 4, "Z"),
            )

    # --- Пшеничные колосья у мешков (Мельник) ---
    if HONEY:
        sheath_x, sheath_y = 0.35, -1.205
        kernel_proto = T.finalize_proto(
            T.add_sphere("StorageGrainProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=10, rings=6),
            "PROTO_StorageGrain",
        )
        for stem_index in range(7):
            azimuth = -0.65 + stem_index * 0.22
            lean = 0.12 + 0.015 * stem_index
            base_point = Vector((
                sheath_x + 0.035 * math.cos(stem_index * 1.7),
                sheath_y - 0.020 * stem_index * 0.2,
                BASE_TOP + 0.005,
            ))
            top_point = Vector((
                sheath_x + lean,
                sheath_y - 0.04,
                BASE_TOP + 0.46 + 0.025 * math.sin(stem_index * 1.3),
            ))
            T.add_cylinder_between(
                "Wheat_Stem_%d" % stem_index, base_point, top_point, 0.007, "ivory", segments=6,
            )
            direction = (top_point - base_point).normalized()
            for kernel_index in range(3):
                t = 0.80 + kernel_index * 0.075
                center = base_point.lerp(top_point, t)
                side = Vector((-direction.z, 0.0, direction.x)).normalized()
                center = center + side * (0.015 if kernel_index % 2 == 0 else -0.015)
                matrix = (
                    Matrix.Translation(center)
                    @ direction.to_track_quat("Z", "Y").to_matrix().to_4x4()
                    @ Matrix.Diagonal((0.044, 0.032, 0.090, 1.0))
                )
                T.spawn_instance(kernel_proto, "StorageGrain", matrix)


# ---------------------------------------------------------------------------
# Приборка, проверки и сохранение
# ---------------------------------------------------------------------------

if STAGE != "blocking":
    build_details()
T.finish_prototypes()
if STAGE in {"pbr", "lighting"}:
    T.apply_pbr_materials()
if STAGE == "lighting":
    interior_lights = [
        {
            "position": (LANT_X, LANT_Y - 0.16, LANT_Z),
            "target": (LANT_X, -D_HALF, LANT_Z - 0.04),
            "energy": 4.0 if HONEY else 5.0,
            "color": "#FFC07A" if HONEY else "#8BC8FF",
            "size": 0.42,
        },
    ]
    T.setup_golden_hour_lighting(
        target_z=1.15 if TIER == 1 else (1.35 if TIER == 2 else 1.52),
        interior_lights=interior_lights,
        sign_target=(SIGN_X, -D_HALF - 0.045, SIGN_Z),
        sign_energy=16.0,
    )

for obj in collection.objects:
    if obj is not root and obj.parent is None:
        obj.parent = root

scene.render.resolution_x = RES
scene.render.resolution_y = RES
scene.render.resolution_percentage = 100
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = SAMPLES
scene.cycles.use_denoising = True
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.color_depth = "8"
scene.render.image_settings.compression = 35

bpy.context.view_layer.update()
CAMERA_AFTER = T.camera_signature(camera)
if CAMERA_AFTER != CAMERA_BEFORE:
    raise RuntimeError("Камера изменилась: %s -> %s" % (CAMERA_BEFORE, CAMERA_AFTER))

bounds_min, bounds_max, geometry_count = T.mesh_bounds(collection)
size = bounds_max - bounds_min
if bounds_min.z < -1e-4:
    lowest = []
    for candidate in collection.all_objects:
        if candidate.type not in {"MESH", "CURVE", "FONT"}:
            continue
        lowest.append((
            min((candidate.matrix_world @ Vector(corner)).z for corner in candidate.bound_box),
            candidate.name,
        ))
    print("LOWEST_Z", sorted(lowest)[:10])
if (
    bounds_min.x < -FOOTPRINT_HALF - 1e-4 or bounds_min.y < -FOOTPRINT_HALF - 1e-4
    or bounds_max.x > FOOTPRINT_HALF + 1e-4 or bounds_max.y > FOOTPRINT_HALF + 1e-4
):
    raise RuntimeError("Склад вышел за игровой след 3 x 3: %s .. %s" % (bounds_min, bounds_max))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли: %.5f" % bounds_min.z)

OUT_DIR = HERE / "storage_upgrade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
stage_files = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
}
stem = "%s_storage_t%d_%s" % (RESOURCE, TIER, stage_files[STAGE])
blend_path = OUT_DIR / (stem + ".blend")
render_path = OUT_DIR / (stem + ".png")
scene.render.filepath = str(render_path)

root["stage"] = STAGE
root["tier"] = TIER
root["resource"] = RESOURCE
root["brand"] = BRAND
root["footprint_cells"] = (3, 3)
root["base_m"] = (2.92, 2.92)
root["camera_signature"] = str(CAMERA_AFTER)
root["measured_bounds_min"] = tuple(round(float(v), 5) for v in bounds_min)
root["measured_bounds_max"] = tuple(round(float(v), 5) for v in bounds_max)
root["geometry_count"] = geometry_count
root["instance_objects"] = len(T.STATE.get("spawned_instances", []))
root["prototype_objects"] = len(T.STATE["prototypes"].objects)

bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), check_existing=False)

print("STAGE", STAGE, "RESOURCE", RESOURCE, "TIER", TIER)
print("CAMERA_UNCHANGED", CAMERA_BEFORE == CAMERA_AFTER)
print("BOUNDS", tuple(round(float(v), 5) for v in bounds_min), tuple(round(float(v), 5) for v in bounds_max))
print("SIZE", tuple(round(float(v), 5) for v in size))
print("GEOMETRY_COUNT", geometry_count)
print("INSTANCE_OBJECTS", root["instance_objects"])
print("PROTOTYPE_OBJECTS", root["prototype_objects"])
print("PBR_APPLIED", STAGE in {"pbr", "lighting"})
print("LIGHTING_APPLIED", STAGE == "lighting")
print("BLEND", blend_path)
print("RENDER", render_path)
bpy.ops.render.render(write_still=True)
print("STAGE_RENDERED", render_path)
