"""Пошаговая переработка Бара в стиле утверждённой Пивоварни.

Поддерживаются этапы blocking / instances / pbr / lighting для Бара L1 и L2.
Камера, масштаб спрайтового пайплайна и игровой след 3 x 3 сохраняются;
плита основания — 2,90 x 2,90 м на отметке z = 0.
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
LEVEL = 1
RES = 1024
SAMPLES = 64


def parse_args():
    global STAGE, LEVEL, RES, SAMPLES
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--stage":
            STAGE = value
        elif key == "--level":
            LEVEL = int(value)
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        index += 2
    if STAGE not in {"blocking", "instances", "pbr", "lighting"}:
        raise SystemExit("Поддерживаются этапы blocking, instances, pbr и lighting")
    if LEVEL not in {1, 2}:
        raise SystemExit("Поддерживаются только уровни Бара 1 и 2")


parse_args()

scene, camera = T.open_template()
CAMERA_BEFORE = T.camera_signature(camera)
collection, root = T.begin_asset(f"Bar_L{LEVEL}")
font_path = WORKSPACE / "assets" / "fonts" / "CormorantGaramond-Bold.ttf"
serif_font = bpy.data.fonts.load(str(font_path), check_existing=True)

# ---------------------------------------------------------------------------
# Габариты и неизменный след 3 x 3
# ---------------------------------------------------------------------------

FOOTPRINT_HALF = 1.50
BASE_HALF = 1.45
PLINTH_LOWER_H = 0.14
PLINTH_UPPER_H = 0.08
BASE_TOP = PLINTH_LOWER_H + PLINTH_UPPER_H

W_HALF = 1.22
D_HALF = 1.12
WALL_T = 0.16
INNER_X = W_HALF - WALL_T
INNER_Y = D_HALF - WALL_T
STONE_TOP = 1.10
EAVE_Z = 1.82

# Параметры второго этажа. Нижний этаж и основание остаются общими.
W2_HALF = 1.18
D2_HALF = 1.08
WALL2_T = 0.14
UPPER_BASE_Z = 1.90
UPPER_EAVE_Z = 2.78
BALCONY_Y = -1.275
BALCONY_Z = 1.90

if LEVEL == 1:
    ROOF_W_HALF = W_HALF
    ROOF_D_HALF = D_HALF
    ROOF_EAVE_Z = EAVE_Z
    RIDGE_Z = 2.78
    ROOF_EAVE_X = 1.40
    ROOF_EAVE_Y = 1.33
else:
    ROOF_W_HALF = W2_HALF
    ROOF_D_HALF = D2_HALF
    ROOF_EAVE_Z = UPPER_EAVE_Z
    RIDGE_Z = 3.55
    ROOF_EAVE_X = 1.36
    ROOF_EAVE_Y = 1.28
ROOF_SLOPE = (RIDGE_Z - ROOF_EAVE_Z) / ROOF_EAVE_X
GABLE_SHOULDER_Z = RIDGE_Z - ROOF_SLOPE * ROOF_W_HALF

T.add_box("Plinth_Lower", (0.0, 0.0, PLINTH_LOWER_H * 0.5), (2.90, 2.90, PLINTH_LOWER_H), "trim", bevel=0.03)
T.add_box(
    "Plinth_Upper", (0.0, 0.0, PLINTH_LOWER_H + PLINTH_UPPER_H * 0.5),
    (2.76, 2.76, PLINTH_UPPER_H), "stone", bevel=0.022,
)


# ---------------------------------------------------------------------------
# Стены: нижний каменный пояс и верхняя тёплая штукатурка
# ---------------------------------------------------------------------------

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
        size_y = INNER_Y * 2.0
    label = side.capitalize()
    lower = T.add_box(
        "Walls_%s_Stone" % label, (center_x, center_y, (BASE_TOP + STONE_TOP) * 0.5),
        (size_x, size_y, STONE_TOP - BASE_TOP), "stone",
    )
    upper = T.add_box(
        "Walls_%s_Stucco" % label, (center_x, center_y, (STONE_TOP + EAVE_Z) * 0.5),
        (size_x, size_y, EAVE_Z - STONE_TOP), "stucco",
    )
    bands[side] = (lower, upper)


OPENINGS = {
    "front": [
        {"name": "Door", "offset": 0.48, "radius": 0.27, "bottom": 0.24, "spring": 1.00, "kind": "door"},
        {"name": "WindowL", "offset": -0.87, "radius": 0.18, "bottom": 0.55, "spring": 0.88, "kind": "window"},
        {"name": "WindowC", "offset": -0.23, "radius": 0.18, "bottom": 0.55, "spring": 0.88, "kind": "window"},
    ],
    "right": [
        {"name": "Hatch", "offset": -0.32, "radius": 0.24, "bottom": 0.80, "spring": 1.02, "kind": "open"},
        {"name": "Window", "offset": 0.40, "radius": 0.19, "bottom": 0.62, "spring": 0.93, "kind": "window"},
    ],
}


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

# Дверное полотно, стекла видимых окон и открытая стойка-окно.
door_face, door_yaw = opening_face("front", 0.48)
door = T.add_arch_solid("Door_Leaf", 0.27, 1.00, 0.24, 0.060, 0.120, door_face, door_yaw, "oak")
T.add_bevel(door, 0.004, segments=2, angle=35.0)
T.add_torus_xz("Door_Ring", (0.61, -D_HALF + 0.055, 0.92), 0.042, 0.012, "gold")

for spec in OPENINGS["front"]:
    if spec["kind"] == "window":
        face, yaw = opening_face("front", spec["offset"])
        T.add_arch_glass(
            "Glass_Front_%s" % spec["name"], spec["radius"], spec["spring"], spec["bottom"],
            0.100, face, yaw, "glass",
        )
for spec in OPENINGS["right"]:
    if spec["kind"] == "window":
        face, yaw = opening_face("right", spec["offset"])
        T.add_arch_glass(
            "Glass_Right_%s" % spec["name"], spec["radius"], spec["spring"], spec["bottom"],
            0.100, face, yaw, "glass",
        )


# ---------------------------------------------------------------------------
# Второй этаж: пояс, верхние стены с проёмами, балкон и синие акценты
# ---------------------------------------------------------------------------

UPPER_OPENINGS = {}


def upper_opening_face(side, offset):
    if side == "front":
        return (offset, -D2_HALF, 0.0), 0.0
    if side == "back":
        return (offset, D2_HALF, 0.0), math.pi
    if side == "right":
        return (W2_HALF, offset, 0.0), math.pi * 0.5
    return (-W2_HALF, offset, 0.0), -math.pi * 0.5


if LEVEL == 2:
    T.add_box(
        "Storey_Cornice", (0.0, 0.0, 1.86), (2.64, 2.44, 0.08), "trim", bevel=0.018,
    )
    T.add_box(
        "Storey_Cornice_Lip", (0.0, 0.0, 1.905), (2.52, 2.32, 0.035), "trim", bevel=0.010,
    )
    upper_bands = {}
    for side in ("front", "back", "right", "left"):
        if side in {"front", "back"}:
            sign_y = -1.0 if side == "front" else 1.0
            center_x = 0.0
            center_y = sign_y * (D2_HALF - WALL2_T * 0.5)
            size_x = W2_HALF * 2.0
            size_y = WALL2_T
        else:
            sign_x = 1.0 if side == "right" else -1.0
            center_x = sign_x * (W2_HALF - WALL2_T * 0.5)
            center_y = 0.0
            size_x = WALL2_T
            size_y = (D2_HALF - WALL2_T) * 2.0
        label = side.capitalize()
        upper = T.add_box(
            "Walls_Upper_%s" % label,
            (center_x, center_y, (UPPER_BASE_Z + UPPER_EAVE_Z) * 0.5),
            (size_x, size_y, UPPER_EAVE_Z - UPPER_BASE_Z), "stucco",
        )
        upper_bands[side] = upper

    UPPER_OPENINGS = {
        "front": [
            {"name": "BalconyDoor", "offset": 0.0, "radius": 0.23, "bottom": 1.94, "spring": 2.39, "kind": "door"},
            {"name": "WinL", "offset": -0.70, "radius": 0.15, "bottom": 2.02, "spring": 2.38, "kind": "window"},
            {"name": "WinR", "offset": 0.70, "radius": 0.15, "bottom": 2.02, "spring": 2.38, "kind": "window"},
        ],
        "right": [
            {"name": "WinRear", "offset": -0.42, "radius": 0.16, "bottom": 2.02, "spring": 2.40, "kind": "window"},
            {"name": "WinFront", "offset": 0.34, "radius": 0.16, "bottom": 2.02, "spring": 2.40, "kind": "window"},
        ],
    }

    for side, specs in UPPER_OPENINGS.items():
        for spec in specs:
            face, yaw = upper_opening_face(side, spec["offset"])
            cutter = T.add_arch_prism(
                "CUT_Upper_%s_%s" % (side, spec["name"]), spec["radius"], spec["spring"],
                spec["bottom"], -0.06, WALL2_T + 0.08, face, yaw,
            )
            T.boolean_cut(upper_bands[side], cutter)
    for band_obj in upper_bands.values():
        T.add_bevel(band_obj, 0.005, segments=2, angle=34.0)

    upper_door_face, upper_door_yaw = upper_opening_face("front", 0.0)
    upper_door = T.add_arch_solid(
        "BalconyDoor_Leaf", 0.23, 2.39, 1.94, 0.055, 0.110,
        upper_door_face, upper_door_yaw, "oak",
    )
    T.add_bevel(upper_door, 0.004, segments=2, angle=35.0)
    T.add_torus_xz("BalconyDoor_Ring", (0.15, -D2_HALF + 0.052, 2.17), 0.037, 0.011, "gold")
    for spec in UPPER_OPENINGS["front"]:
        if spec["kind"] != "window":
            continue
        face, yaw = upper_opening_face("front", spec["offset"])
        T.add_arch_glass(
            "Glass_Upper_Front_%s" % spec["name"], spec["radius"], spec["spring"],
            spec["bottom"], 0.100, face, yaw, "glass",
        )
    for spec in UPPER_OPENINGS["right"]:
        face, yaw = upper_opening_face("right", spec["offset"])
        T.add_arch_glass(
            "Glass_Upper_Right_%s" % spec["name"], spec["radius"], spec["spring"],
            spec["bottom"], 0.100, face, yaw, "glass",
        )

    # Балкон: каменная плита, деревянный настил, стойки и поручни.
    T.add_box(
        "Balcony_Slab", (0.0, BALCONY_Y, BALCONY_Z), (2.06, 0.40, 0.09), "trim", bevel=0.018,
    )
    T.add_box(
        "Balcony_Deck", (0.0, BALCONY_Y - 0.005, BALCONY_Z + 0.052), (1.98, 0.35, 0.016),
        "oak_dark", bevel=0.006,
    )
    for index, x_pos in enumerate((-0.82, 0.0, 0.82)):
        T.add_box(
            "Balcony_Corbel_%d" % index, (x_pos, -1.145, 1.81), (0.13, 0.30, 0.10),
            "trim", bevel=0.022,
        )
    for label, x_pos in (("L", -1.0), ("R", 1.0)):
        T.add_box(
            "Balcony_Newel_%s" % label, (x_pos, -1.445, 2.14), (0.075, 0.075, 0.40),
            "trim", bevel=0.012,
        )
        T.add_sphere(
            "Balcony_Newel_Finial_%s" % label, 0.052, (x_pos, -1.445, 2.385),
            "gold", segments=20, rings=10,
        )
    T.add_box(
        "Balcony_TopRail", (0.0, -1.44, 2.305), (2.04, 0.050, 0.060), "oak", bevel=0.012,
    )
    T.add_box(
        "Balcony_MidRail", (0.0, -1.44, 2.115), (1.96, 0.032, 0.034), "oak", bevel=0.006,
    )
    T.add_box(
        "Balcony_BottomRail", (0.0, -1.44, 1.965), (1.96, 0.036, 0.042), "oak", bevel=0.006,
    )

    # Синий вальанс, две парчовые ленты с золотой отделкой.
    for index, x_pos in enumerate((-0.66, 0.0, 0.66)):
        T.add_box(
            "Blue_Valance_%d" % index, (x_pos, -1.452, 2.246), (0.62, 0.018, 0.095),
            "blue", bevel=0.018,
        )
        T.add_box(
            "Blue_Valance_Fringe_%d" % index, (x_pos, -1.464, 2.196), (0.60, 0.010, 0.018),
            "gold", bevel=0.004,
        )
    for label, x_pos in (("L", -0.72), ("R", 0.72)):
        T.add_box(
            "Blue_Banner_%s" % label, (x_pos, -1.471, 2.13), (0.20, 0.016, 0.34),
            "blue", bevel=0.010,
        )
        T.add_box(
            "Blue_Banner_TopTrim_%s" % label, (x_pos, -1.481, 2.29), (0.205, 0.010, 0.026),
            "gold", bevel=0.004,
        )
        T.add_box(
            "Blue_Banner_BottomTrim_%s" % label, (x_pos, -1.481, 1.973), (0.205, 0.010, 0.022),
            "gold", bevel=0.004,
        )
        T.add_cylinder_between(
            "Blue_Banner_Rod_%s" % label, (x_pos - 0.14, -1.476, 2.31), (x_pos + 0.14, -1.476, 2.31),
            0.012, "gold", segments=12,
        )
        T.add_cylinder(
            "Blue_Banner_Emblem_%s" % label, 0.043, 0.012, (x_pos, -1.483, 2.15),
            "gold", segments=24, rotation=(math.pi * 0.5, 0.0, 0.0),
        )
        T.add_cylinder(
            "Blue_Banner_EmblemInset_%s" % label, 0.025, 0.016, (x_pos, -1.485, 2.15),
            "blue", segments=24, rotation=(math.pi * 0.5, 0.0, 0.0),
        )

    # Тёмный дубовый каркас: балки под кровлей и стойки между проёмами.
    beam_z = 2.675
    for label, y_pos in (("Front", -D2_HALF - 0.020), ("Back", D2_HALF + 0.020)):
        T.add_box(
            "Timber_Beam_%s" % label, (0.0, y_pos, beam_z), (2.26, 0.036, 0.085),
            "oak_dark", bevel=0.008,
        )
    for label, x_pos in (("Right", W2_HALF + 0.020), ("Left", -W2_HALF - 0.020)):
        T.add_box(
            "Timber_Beam_%s" % label, (x_pos, 0.0, beam_z), (0.036, 2.06, 0.085),
            "oak_dark", bevel=0.008,
        )
    front_post_ys = (-D2_HALF - 0.022,)
    for label, x_pos in (("FrontL", -0.365), ("FrontR", 0.365)):
        T.add_box(
            "Timber_Post_%s" % label, (x_pos, front_post_ys[0], 2.30), (0.060, 0.038, 0.74),
            "oak_dark", bevel=0.008,
        )
    for label, x_sign in (("FrontCornerL", -1.0), ("FrontCornerR", 1.0)):
        T.add_box(
            "Timber_Post_%s" % label, (x_sign * (W2_HALF - 0.025), -D2_HALF - 0.022, 2.30),
            (0.060, 0.038, 0.74), "oak_dark", bevel=0.008,
        )
    for label, x_pos in (("East", W2_HALF + 0.020), ("West", -W2_HALF - 0.020)):
        for post_label, y_pos in (("Mid", 0.0), ("Front", -D2_HALF + 0.03), ("Back", D2_HALF - 0.03)):
            T.add_box(
                "Timber_Post_%s_%s" % (label, post_label), (x_pos, y_pos, 2.30),
                (0.038, 0.060, 0.74), "oak_dark", bevel=0.008,
            )


# ---------------------------------------------------------------------------
# Двускатная кровля и фронтоны
# ---------------------------------------------------------------------------

gable_points = [
    (-ROOF_W_HALF, ROOF_EAVE_Z), (ROOF_W_HALF, ROOF_EAVE_Z),
    (ROOF_W_HALF, GABLE_SHOULDER_Z), (0.0, RIDGE_Z), (-ROOF_W_HALF, GABLE_SHOULDER_Z),
]
GABLE_T = WALL_T if LEVEL == 1 else WALL2_T
T.add_xz_prism("Gable_South", gable_points, -ROOF_D_HALF, -ROOF_D_HALF + GABLE_T, "stucco")
T.add_xz_prism("Gable_North", gable_points, ROOF_D_HALF, ROOF_D_HALF - GABLE_T, "stucco")

east_roof = T.new_mesh_object(
    "Roof_East",
    [(ROOF_EAVE_X, -ROOF_EAVE_Y, ROOF_EAVE_Z), (ROOF_EAVE_X, ROOF_EAVE_Y, ROOF_EAVE_Z),
     (0.0, ROOF_EAVE_Y, RIDGE_Z), (0.0, -ROOF_EAVE_Y, RIDGE_Z)],
    [(0, 1, 2, 3)], "roof",
)
east_roof.modifiers.new("Roof_Thickness", "SOLIDIFY").thickness = 0.04
west_roof = T.new_mesh_object(
    "Roof_West",
    [(-ROOF_EAVE_X, -ROOF_EAVE_Y, ROOF_EAVE_Z), (0.0, -ROOF_EAVE_Y, RIDGE_Z),
     (0.0, ROOF_EAVE_Y, RIDGE_Z), (-ROOF_EAVE_X, ROOF_EAVE_Y, ROOF_EAVE_Z)],
    [(0, 1, 2, 3)], "roof",
)
west_roof.modifiers.new("Roof_Thickness", "SOLIDIFY").thickness = 0.04
T.add_cylinder_between(
    "Roof_Ridge", (0.0, -ROOF_EAVE_Y, RIDGE_Z + 0.015), (0.0, ROOF_EAVE_Y, RIDGE_Z + 0.015),
    0.030, "roof", segments=12,
)


# ---------------------------------------------------------------------------
# Слуховое окно в южном фронтоне, вывеска OSTERIA и труба
# ---------------------------------------------------------------------------

if LEVEL == 1:
    OCULUS_Z = 2.45
    OCULUS_R = 0.105
    OCULUS_RING = 0.122
    OSTERIA_Z = 2.10
    SIGN_HALF_WIDTH = 0.50
    SIGN_HEIGHT = 0.24
    SIGN_TEXT_SIZE = 0.155
else:
    OCULUS_Z = 3.245
    OCULUS_R = 0.085
    OCULUS_RING = 0.101
    OSTERIA_Z = 2.985
    SIGN_HALF_WIDTH = 0.46
    SIGN_HEIGHT = 0.22
    SIGN_TEXT_SIZE = 0.142

T.add_cylinder(
    "Gable_Oculus_Glass", OCULUS_R, 0.018, (0.0, -ROOF_D_HALF - 0.008, OCULUS_Z), "glass",
    segments=32, rotation=(math.pi * 0.5, 0.0, 0.0), smooth=False,
)
T.add_torus_xz(
    "Gable_Oculus_Ring", (0.0, -ROOF_D_HALF - 0.020, OCULUS_Z), OCULUS_RING, 0.024, "trim",
)
T.add_box(
    "Osteria_Sign_Board", (0.0, -ROOF_D_HALF - 0.018, OSTERIA_Z),
    (SIGN_HALF_WIDTH * 2.0, 0.036, SIGN_HEIGHT), "oak", bevel=0.012,
)
T.add_box(
    "Osteria_Sign_Top_Border", (0.0, -ROOF_D_HALF - 0.037, OSTERIA_Z + SIGN_HEIGHT * 0.5 - 0.013),
    (SIGN_HALF_WIDTH * 2.0 - 0.01, 0.008, 0.014), "gold", bevel=0.003,
)
T.add_box(
    "Osteria_Sign_Bottom_Border", (0.0, -ROOF_D_HALF - 0.037, OSTERIA_Z - SIGN_HEIGHT * 0.5 + 0.013),
    (SIGN_HALF_WIDTH * 2.0 - 0.01, 0.008, 0.014), "gold", bevel=0.003,
)
T.add_text(
    "Osteria_Sign_Text", "OSTERIA", SIGN_TEXT_SIZE,
    (0.0, -ROOF_D_HALF - 0.044, OSTERIA_Z - 0.004),
    (math.pi * 0.5, 0.0, 0.0), "gold", extrude=0.005, font=serif_font,
)

CHIMNEY_X = 0.54 if LEVEL == 1 else 0.56
CHIMNEY_Y = 0.38 if LEVEL == 1 else 0.34
if LEVEL == 1:
    CHIMNEY_STACK_Z = 2.65
    CHIMNEY_STACK_H = 0.90
    CHIMNEY_CAP_Z = 3.13
    CHIMNEY_POT_Z = 3.23
    CHIMNEY_MOUTH_Z = 3.314
else:
    CHIMNEY_STACK_Z = 2.96
    CHIMNEY_STACK_H = 1.22
    CHIMNEY_CAP_Z = 3.605
    CHIMNEY_POT_Z = 3.705
    CHIMNEY_MOUTH_Z = 3.789
T.add_box(
    "Chimney_Stack", (CHIMNEY_X, CHIMNEY_Y, CHIMNEY_STACK_Z), (0.24, 0.24, CHIMNEY_STACK_H),
    "stone", bevel=0.012,
)
T.add_box(
    "Chimney_Cap", (CHIMNEY_X, CHIMNEY_Y, CHIMNEY_CAP_Z), (0.36, 0.36, 0.06), "trim", bevel=0.014,
)
T.add_cylinder(
    "Chimney_Pot", 0.082, 0.16, (CHIMNEY_X, CHIMNEY_Y, CHIMNEY_POT_Z), "roof", segments=22, bevel=0.01,
)
T.add_cylinder(
    "Chimney_Mouth", 0.060, 0.012, (CHIMNEY_X, CHIMNEY_Y, CHIMNEY_MOUTH_Z), "soot", segments=22,
)


# ---------------------------------------------------------------------------
# Крыльцо-стойка: прилавок, открытая маркиза и поддержка
# ---------------------------------------------------------------------------

T.add_box(
    "Serving_Counter", (1.05, -0.32, 0.785), (0.46, 0.70, 0.055), "oak", bevel=0.010,
)
awning_verts = [
    (W_HALF, -0.80, 1.50), (1.485, -0.80, 1.28),
    (1.485, 0.12, 1.28), (W_HALF, 0.12, 1.50),
]
awning = T.new_mesh_object("Serving_Awning", awning_verts, [(0, 1, 2, 3)], "fabric_cream")
awning.modifiers.new("Awning_Thickness", "SOLIDIFY").thickness = 0.022
T.add_cylinder_between(
    "Awning_Front_Rail", (1.478, -0.80, 1.274), (1.478, 0.12, 1.274), 0.012, "iron", segments=10,
)
for index, y_pos in enumerate((-0.74, 0.06)):
    T.add_cylinder_between(
        "Awning_Bracket_%d" % index, (W_HALF, y_pos, 1.42), (1.478, y_pos, 1.29),
        0.011, "iron", segments=10,
    )


# ---------------------------------------------------------------------------
# Интерьер: пол, тёплые стены, потолок, внутренняя бочка
# ---------------------------------------------------------------------------

T.add_box(
    "Interior_Floor", (0.0, 0.0, 0.230), (INNER_X * 2.0, INNER_Y * 2.0, 0.020), "floor",
)
T.add_box(
    "Interior_Ceiling", (0.0, 0.0, 1.790), (INNER_X * 2.0, INNER_Y * 2.0, 0.030), "oak_dark",
)
T.add_box(
    "Interior_NorthWall", (0.0, INNER_Y - 0.015, (BASE_TOP + EAVE_Z) * 0.5),
    (INNER_X * 2.0, 0.030, EAVE_Z - BASE_TOP), "interior",
)
T.add_box(
    "Interior_WestWall", (-INNER_X + 0.015, 0.0, (BASE_TOP + EAVE_Z) * 0.5),
    (0.030, INNER_Y * 2.0, EAVE_Z - BASE_TOP), "interior",
)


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
            "%s_Hoop_%d" % (prefix, index), radius * hoop_radius, 0.018,
            (x, y, base_z + height * z_offset), "iron", segments=24, bevel=0.003,
        )
    T.add_cylinder(
        prefix + "_Head", radius * 0.78, 0.012, (x, y, base_z + height + 0.004), "oak", segments=24,
    )
    T.add_cylinder(
        prefix + "_Bung", radius * 0.15, 0.018, (x, y, base_z + height + 0.018), "soot", segments=14,
    )


add_barrel("Cask_Inside", 0.58, -0.32, 0.240, 0.220, 0.80)


# ---------------------------------------------------------------------------
# Уличная бочка-стопка, ящик с бутылками, цветочные ящики
# ---------------------------------------------------------------------------

add_barrel("Cask_Front_Lower", -1.255, -1.255, 0.220, 0.130, 0.400)
add_barrel("Cask_Front_Upper", -1.255, -1.255, 0.620, 0.110, 0.280)

T.add_box(
    "Crate_Right", (1.01, -1.215, 0.335), (0.32, 0.22, 0.24), "oak", bevel=0.014,
)
for index, bottle_x in enumerate((0.94, 1.08)):
    T.add_cylinder(
        "Bottle_%d_Body" % index, 0.032, 0.17, (bottle_x, -1.215, 0.535), "glass_blue",
        segments=16, bevel=0.006,
    )
    T.add_cylinder(
        "Bottle_%d_Neck" % index, 0.014, 0.055, (bottle_x, -1.215, 0.647), "glass_blue",
        segments=12,
    )
    T.add_cylinder(
        "Bottle_%d_Cap" % index, 0.018, 0.018, (bottle_x, -1.215, 0.684), "gold", segments=12,
    )


PLANTERS = []


def add_flower_box(face, tangent_center, width):
    if face == "front":
        box_center = (tangent_center, -D_HALF - 0.065, 0.47)
        box_dims = (width, 0.12, 0.14)
        foliage_positions = [
            (tangent_center + shift, -D_HALF - 0.125, 0.575)
            for shift in (-0.14, 0.0, 0.14)
        ]
    else:
        box_center = (W_HALF + 0.065, tangent_center, 0.47)
        box_dims = (0.12, width, 0.14)
        foliage_positions = [
            (W_HALF + 0.125, tangent_center + shift, 0.575)
            for shift in (-0.14, 0.0, 0.14)
        ]
    T.add_box(
        "FlowerBox_%s_%s" % (face, str(tangent_center)), box_center, box_dims, "oak", bevel=0.012,
    )
    PLANTERS.append({"face": face, "centers": list(foliage_positions)})
    if STAGE == "blocking":
        for index, position in enumerate(foliage_positions):
            T.add_sphere(
                "Foliage_%s_%s_%d" % (face, str(tangent_center), index), 0.072, position, "leaves",
                segments=16, rings=8, scale=(1.08, 0.86, 0.84),
            )


add_flower_box("front", -0.87, 0.46)
add_flower_box("front", -0.23, 0.46)
add_flower_box("right", 0.40, 0.46)


def add_upper_flower_box(face, tangent_center, width):
    if face == "right":
        box_center = (W2_HALF + 0.065, tangent_center, 1.95)
        box_dims = (0.12, width, 0.14)
        foliage_positions = [
            (W2_HALF + 0.125, tangent_center + shift, 2.055)
            for shift in (-0.14, 0.0, 0.14)
        ]
    else:
        box_center = (tangent_center, -D2_HALF - 0.065, 1.95)
        box_dims = (width, 0.12, 0.14)
        foliage_positions = [
            (tangent_center + shift, -D2_HALF - 0.125, 2.055)
            for shift in (-0.14, 0.0, 0.14)
        ]
    T.add_box(
        "Upper_FlowerBox_%s_%s" % (face, str(tangent_center)), box_center, box_dims,
        "oak", bevel=0.012,
    )
    PLANTERS.append({"face": face, "centers": list(foliage_positions)})
    if STAGE == "blocking":
        for index, position in enumerate(foliage_positions):
            T.add_sphere(
                "Upper_Foliage_%s_%s_%d" % (face, str(tangent_center), index), 0.068, position,
                "leaves", segments=16, rings=8, scale=(1.08, 0.86, 0.84),
            )


if LEVEL == 2:
    add_upper_flower_box("right", -0.42, 0.42)
    add_upper_flower_box("right", 0.34, 0.42)


# ---------------------------------------------------------------------------
# Подвесная вывеска с пивной кружкой
# ---------------------------------------------------------------------------

SIGN_X = -0.96
SIGN_ARM_Z = 1.62
SIGN_BOARD_Z = 1.39
T.add_cylinder_between(
    "BarSign_Iron_Arm", (SIGN_X, -D_HALF, SIGN_ARM_Z), (SIGN_X, -1.405, SIGN_ARM_Z),
    0.015, "iron", segments=10,
)
T.add_cylinder_between(
    "BarSign_Iron_Brace", (SIGN_X, -D_HALF, 1.48), (SIGN_X, -1.37, 1.612),
    0.010, "iron", segments=8,
)
for label, shift in (("L", -0.13), ("R", 0.13)):
    T.add_cylinder_between(
        "BarSign_Hanger_%s" % label, (SIGN_X + shift, -1.402, 1.612),
        (SIGN_X + shift, -1.402, 1.526), 0.007, "iron", segments=8,
    )
T.add_box(
    "BarSign_Oak_Board", (SIGN_X, -1.405, SIGN_BOARD_Z), (0.36, 0.028, 0.30), "oak", bevel=0.014,
)
T.add_box(
    "BarSign_Top_Border", (SIGN_X, -1.421, SIGN_BOARD_Z + 0.137), (0.35, 0.008, 0.014),
    "gold", bevel=0.003,
)
T.add_box(
    "BarSign_Bottom_Border", (SIGN_X, -1.421, SIGN_BOARD_Z - 0.137), (0.35, 0.008, 0.014),
    "gold", bevel=0.003,
)
T.add_box(
    "BarSign_Mug_Body", (SIGN_X, -1.429, SIGN_BOARD_Z), (0.090, 0.018, 0.128), "gold", bevel=0.010,
)
T.add_torus_xz("BarSign_Mug_Handle", (SIGN_X + 0.056, -1.430, SIGN_BOARD_Z), 0.039, 0.010, "gold")
for suffix, shift in (("L", -0.028), ("C", 0.0), ("R", 0.028)):
    T.add_sphere(
        "BarSign_Mug_Foam_%s" % suffix, 0.023, (SIGN_X + shift, -1.430, SIGN_BOARD_Z + 0.070),
        "ivory", segments=16, rings=8, scale=(1.0, 0.78, 0.88),
    )


# ---------------------------------------------------------------------------
# Шаг 2: повторяющиеся детали через связанные инстансы
# ---------------------------------------------------------------------------

def _frame_openings(side, kinds, thickness, upper=False):
    result = []
    specs = UPPER_OPENINGS.get(side, []) if upper else OPENINGS.get(side, [])
    for spec in specs:
        if spec["kind"] not in kinds:
            continue
        face_fn = upper_opening_face if upper else opening_face
        face, yaw = face_fn(side, spec["offset"])
        result.append({
            "face_x": face[0], "face_y": face[1], "yaw": yaw,
            "radius": spec["radius"], "thickness": thickness,
            "spring": spec["spring"], "bottom": spec["bottom"],
        })
    return result


def build_details():
    # --- Обрамления двери, окон и стойки ---
    front_windows = _frame_openings("front", {"window"}, 0.045)
    front_window_family = T.make_arch_family(
        "BarFrontWindow", 0.18, 0.045, 0.88, 0.55, with_sill=True, material="trim",
    )
    T.place_arch_instances("BarFrontWindow", front_window_family, front_windows)

    door_specs = _frame_openings("front", {"door"}, 0.055)
    door_family = T.make_arch_family(
        "BarDoor", 0.27, 0.055, 1.00, 0.24, with_sill=False, material="trim",
    )
    T.place_arch_instances("BarDoor", door_family, door_specs)

    east_window_specs = _frame_openings("right", {"window"}, 0.045)
    east_window_family = T.make_arch_family(
        "BarEastWindow", 0.19, 0.045, 0.93, 0.62, with_sill=True, material="trim",
    )
    T.place_arch_instances("BarEastWindow", east_window_family, east_window_specs)

    hatch_specs = _frame_openings("right", {"open"}, 0.045)
    hatch_family = T.make_arch_family(
        "BarHatch", 0.24, 0.045, 1.02, 0.80, with_sill=False, material="trim",
    )
    T.place_arch_instances("BarHatch", hatch_family, hatch_specs)

    if LEVEL == 2:
        upper_front_windows = _frame_openings("front", {"window"}, 0.042, upper=True)
        upper_front_family = T.make_arch_family(
            "BarUpperFrontWindow", 0.15, 0.042, 2.38, 2.02, with_sill=True, material="trim",
        )
        T.place_arch_instances("BarUpperFrontWindow", upper_front_family, upper_front_windows)

        upper_door_specs = _frame_openings("front", {"door"}, 0.052, upper=True)
        upper_door_family = T.make_arch_family(
            "BarUpperDoor", 0.23, 0.052, 2.39, 1.94, with_sill=False, material="trim",
        )
        T.place_arch_instances("BarUpperDoor", upper_door_family, upper_door_specs)

        upper_east_windows = _frame_openings("right", {"window"}, 0.042, upper=True)
        upper_east_family = T.make_arch_family(
            "BarUpperEastWindow", 0.16, 0.042, 2.40, 2.02, with_sill=False, material="trim",
        )
        T.place_arch_instances("BarUpperEastWindow", upper_east_family, upper_east_windows)

    # --- Зелёные ставни: одна створка с рамой и ламелями ---
    shutter_width = 0.090
    shutter_height = 0.340
    shutter_parts = [
        ((0.0, -0.012, 0.0), (shutter_width, 0.024, shutter_height)),
        ((-(shutter_width * 0.5 - 0.009), -0.014, 0.0), (0.018, 0.030, shutter_height)),
        (((shutter_width * 0.5 - 0.009), -0.014, 0.0), (0.018, 0.030, shutter_height)),
        ((0.0, -0.015, shutter_height * 0.5 - 0.010), (shutter_width, 0.032, 0.020)),
        ((0.0, -0.015, -shutter_height * 0.5 + 0.010), (shutter_width, 0.032, 0.020)),
    ]
    for louver_z in (-0.116, -0.058, 0.0, 0.058, 0.116):
        shutter_parts.append(((0.0, -0.027, louver_z), (shutter_width - 0.030, 0.010, 0.017)))
    shutter_proto = T.finalize_proto(
        T.add_combined_boxes("BarShutterProto", shutter_parts, "green", bevel=0.003),
        "PROTO_BarShutter",
    )
    for side in ("front", "right"):
        for spec in OPENINGS[side]:
            if spec["kind"] != "window":
                continue
            face, yaw = opening_face(side, spec["offset"])
            center_z = (spec["bottom"] + spec["spring"]) * 0.5
            offset = spec["radius"] + 0.045 + 0.004 + shutter_width * 0.5
            base = Matrix.Translation((face[0], face[1], center_z)) @ Matrix.Rotation(yaw, 4, "Z")
            for side_sign in (-1.0, 1.0):
                T.spawn_instance(
                    shutter_proto, "BarShutter",
                    base @ Matrix.Translation((side_sign * offset, 0.0, 0.0)),
                )

    if LEVEL == 2:
        # Верхние ставни — синие, как акценты балкона.
        upper_shutter_proto = T.finalize_proto(
            T.add_combined_boxes("BarUpperShutterProto", shutter_parts, "blue_paint", bevel=0.003),
            "PROTO_BarUpperShutter",
        )
        for side in ("front", "right"):
            for spec in UPPER_OPENINGS[side]:
                if spec["kind"] != "window":
                    continue
                face, yaw = upper_opening_face(side, spec["offset"])
                center_z = (spec["bottom"] + spec["spring"]) * 0.5
                offset = spec["radius"] + 0.042 + 0.004 + shutter_width * 0.5
                base = Matrix.Translation((face[0], face[1], center_z)) @ Matrix.Rotation(yaw, 4, "Z")
                for side_sign in (-1.0, 1.0):
                    T.spawn_instance(
                        upper_shutter_proto, "BarUpperShutter",
                        base @ Matrix.Translation((side_sign * offset, 0.0, 0.0)),
                    )

        # --- Балясины и золотые кисти балкона ---
        baluster_proto = T.finalize_proto(
            T.add_cylinder(
                "BarBalusterProto", 0.015, 0.292, (0.0, 0.0, 0.0), "iron", segments=10, bevel=0.003,
            ),
            "PROTO_BarBaluster",
        )
        for index in range(16):
            T.spawn_instance(
                baluster_proto, "BarBaluster",
                Matrix.Translation((-0.9 + index * 0.12, -1.44, 2.135)),
            )
        tassel_proto = T.finalize_proto(
            T.add_sphere("BarTasselProto", 0.022, (0.0, 0.0, 0.0), "gold", segments=12, rings=6),
            "PROTO_BarTassel",
        )
        for index, x_pos in enumerate((-0.94, -0.76, -0.58, -0.38, -0.20, 0.0, 0.20, 0.38, 0.58, 0.76, 0.94)):
            T.spawn_instance(
                tassel_proto, "BarTassel", Matrix.Translation((x_pos, -1.466, 2.19)),
            )

    # --- Черепичные рёбра двух скатов ---
    roof_rib_proto = T.finalize_proto(
        T.add_box("BarRoofRibProto", (0.0, 0.5, 0.018), (0.048, 1.0, 0.036), "tile", bevel=0.012),
        "PROTO_BarRoofRib",
    )
    roof_rise = RIDGE_Z - ROOF_EAVE_Z
    roof_length = math.hypot(ROOF_EAVE_X, roof_rise)
    rows = []
    cursor = -ROOF_EAVE_Y + 0.05
    while cursor <= ROOF_EAVE_Y - 0.05 + 1e-4:
        rows.append(round(cursor, 4))
        cursor += 0.115
    for sign in (1.0, -1.0):
        if sign > 0:
            x_axis = Vector((0.0, 1.0, 0.0))
            y_axis = Vector((-ROOF_EAVE_X, 0.0, roof_rise)).normalized()
        else:
            x_axis = Vector((0.0, -1.0, 0.0))
            y_axis = Vector((ROOF_EAVE_X, 0.0, roof_rise)).normalized()
        z_axis = x_axis.cross(y_axis).normalized()
        for row_y in rows:
            origin = Vector((sign * ROOF_EAVE_X, row_y, ROOF_EAVE_Z)) + y_axis * 0.018
            T.spawn_instance(
                roof_rib_proto, "BarRoofRib",
                T.make_frame_matrix(x_axis, y_axis, z_axis, origin, roof_length - 0.030),
            )

    # --- Коньковые черепицы ---
    ridge_proto = T.finalize_proto(
        T.add_cylinder(
            "BarRidgeCapProto", 0.036, 0.18, (0.0, 0.0, 0.0), "tile",
            segments=12, rotation=(math.pi * 0.5, 0.0, 0.0), smooth=True,
        ),
        "PROTO_BarRidgeCap",
    )
    ridge_y = -ROOF_EAVE_Y + 0.10
    while ridge_y <= ROOF_EAVE_Y - 0.10 + 1e-4:
        T.spawn_instance(
            ridge_proto, "BarRidgeCap", Matrix.Translation((0.0, ridge_y, RIDGE_Z + 0.032)),
        )
        ridge_y += 0.16

    # --- Стропила под свесами ---
    rafter_proto = T.finalize_proto(
        T.add_box("BarRafterProto", (0.0, 0.0, 0.0), (0.27, 0.045, 0.055), "oak_dark", bevel=0.008),
        "PROTO_BarRafter",
    )
    rafter_y = -ROOF_EAVE_Y + 0.14
    while rafter_y <= ROOF_EAVE_Y - 0.14 + 1e-4:
        for sign in (-1.0, 1.0):
            T.spawn_instance(
                rafter_proto, "BarRafter",
                Matrix.Translation((sign * (ROOF_EAVE_X - 0.13), rafter_y, ROOF_EAVE_Z + 0.05)),
            )
        rafter_y += 0.20

    # --- Полосатая маркиза: терракотовые полосы поверх кремового полотна ---
    slope_x = 1.485 - W_HALF
    slope_z = 1.28 - 1.50
    slope_normal = Vector((-slope_z, 0.0, slope_x)).normalized()
    stripe_half = 0.036
    stripe_offset = 0.007
    stripe_verts = []
    for x_value, z_value in ((W_HALF, 1.50), (1.485, 1.28)):
        for y_value in (-stripe_half, stripe_half):
            point = Vector((x_value, y_value, z_value)) + slope_normal * stripe_offset
            stripe_verts.append(tuple(point))
    stripe_proto = T.finalize_proto(
        T.new_mesh_object("BarAwningStripeProto", stripe_verts, [(0, 1, 3, 2)], "fabric_terracotta"),
        "PROTO_BarAwningStripe",
    )
    for y_center in (-0.72, -0.56, -0.40, -0.24, -0.08, 0.08):
        T.spawn_instance(
            stripe_proto, "BarAwningStripe", Matrix.Translation((0.0, y_center, 0.0)),
        )

    # --- Листва и цветы в ящиках ---
    foliage_proto = T.finalize_proto(
        T.add_sphere("BarFoliageProto", 0.5, (0.0, 0.0, 0.0), "leaves", segments=18, rings=10),
        "PROTO_BarFoliage",
    )
    flower_proto = T.finalize_proto(
        T.add_sphere("BarFlowerProto", 0.5, (0.0, 0.0, 0.0), "flowers", segments=12, rings=8),
        "PROTO_BarFlower",
    )
    for planter_index, planter in enumerate(PLANTERS):
        for center_index, center in enumerate(planter["centers"]):
            center_vector = Vector(center)
            T.spawn_instance(
                foliage_proto, "BarFoliageCore",
                Matrix.Translation(center_vector) @ Matrix.Diagonal((0.150, 0.130, 0.120, 1.0)),
            )
            elevations = (math.radians(-8.0), math.radians(22.0), math.radians(52.0), math.radians(74.0))
            for leaf_index in range(10):
                azimuth = 2.0 * math.pi * leaf_index / 10.0 + center_index * 0.43 + planter_index * 0.21
                elevation = elevations[leaf_index % len(elevations)]
                direction = Vector((
                    math.cos(azimuth) * math.cos(elevation),
                    math.sin(azimuth) * math.cos(elevation),
                    math.sin(elevation),
                ))
                side_axis = Vector((-math.sin(azimuth), math.cos(azimuth), 0.0))
                normal_axis = direction.cross(side_axis).normalized()
                origin = center_vector + direction * 0.052 + Vector((0.0, 0.0, 0.013))
                leaf_matrix = Matrix((
                    (direction.x * 0.080, side_axis.x * 0.036, normal_axis.x * 0.012, origin.x),
                    (direction.y * 0.080, side_axis.y * 0.036, normal_axis.y * 0.012, origin.y),
                    (direction.z * 0.080, side_axis.z * 0.036, normal_axis.z * 0.012, origin.z),
                    (0.0, 0.0, 0.0, 1.0),
                ))
                T.spawn_instance(foliage_proto, "BarLeaf", leaf_matrix)
            for flower_index in range(3):
                azimuth = 2.0 * math.pi * flower_index / 3.0 + center_index * 0.8
                origin = center_vector + Vector((
                    math.cos(azimuth) * 0.052, math.sin(azimuth) * 0.052, 0.064,
                ))
                T.spawn_instance(
                    flower_proto, "BarFlower",
                    Matrix.Translation(origin) @ Matrix.Diagonal((0.046, 0.046, 0.036, 1.0)),
                )


# ---------------------------------------------------------------------------
# Приборка и проверки
# ---------------------------------------------------------------------------

if STAGE != "blocking":
    build_details()
T.finish_prototypes()
if STAGE in {"pbr", "lighting"}:
    T.apply_pbr_materials()
if STAGE == "lighting":
    interior_lights = [
        {
            "position": (0.72, -0.40, 1.04),
            "target": (0.50, -0.32, 0.60),
            "energy": 7.5,
            "color": "#FFAD66",
            "size": 0.75,
        },
    ]
    if LEVEL == 2:
        interior_lights.append({
            "position": (0.12, -1.34, 2.35),
            "target": (0.0, -D2_HALF, 2.25),
            "energy": 6.0,
            "color": "#FFB070",
            "size": 0.55,
        })
    T.setup_golden_hour_lighting(
        target_z=1.05 if LEVEL == 1 else 1.56,
        interior_lights=interior_lights,
        sign_target=(0.0, -ROOF_D_HALF - 0.03, 1.85 if LEVEL == 1 else OSTERIA_Z + 0.05),
        sign_energy=22.0,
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
if (
    bounds_min.x < -FOOTPRINT_HALF - 1e-4 or bounds_min.y < -FOOTPRINT_HALF - 1e-4
    or bounds_max.x > FOOTPRINT_HALF + 1e-4 or bounds_max.y > FOOTPRINT_HALF + 1e-4
):
    raise RuntimeError("Бар вышел за игровой след 3 x 3: %s .. %s" % (bounds_min, bounds_max))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли: %.5f" % bounds_min.z)

OUT_DIR = HERE / "bar_upgrade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
stage_files = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
}
blend_path = OUT_DIR / ("bar_l%d_%s.blend" % (LEVEL, stage_files[STAGE]))
render_path = OUT_DIR / ("bar_l%d_%s.png" % (LEVEL, stage_files[STAGE]))
scene.render.filepath = str(render_path)

root["stage"] = STAGE
root["level"] = LEVEL
root["footprint_cells"] = (3, 3)
root["base_m"] = (2.90, 2.90)
root["camera_signature"] = str(CAMERA_AFTER)
root["measured_bounds_min"] = tuple(round(float(v), 5) for v in bounds_min)
root["measured_bounds_max"] = tuple(round(float(v), 5) for v in bounds_max)
root["geometry_count"] = geometry_count
root["brand"] = "OSTERIA"
root["instance_objects"] = len(T.STATE.get("spawned_instances", []))
root["prototype_objects"] = len(T.STATE["prototypes"].objects)

bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), check_existing=False)

print("STAGE", STAGE, "LEVEL", LEVEL)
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
