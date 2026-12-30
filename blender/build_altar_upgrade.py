"""Алтарь Артёма в стиле новой «Пивной деревни».

Параметры: --stage blocking|instances|pbr|lighting.
Сохраняются игровой след 3 x 3, основание 2,94 x 2,94 м и камера спрайтов.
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
RES = 1024
SAMPLES = 64


def parse_args():
    global STAGE, RES, SAMPLES
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--stage":
            STAGE = value
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        index += 2
    if STAGE not in {"blocking", "instances", "pbr", "lighting"}:
        raise SystemExit("Неизвестный этап: %s" % STAGE)


parse_args()

scene, camera = T.open_template()
CAMERA_BEFORE = T.camera_signature(camera)
collection, root = T.begin_asset("Altar_Artyom")

FOOTPRINT_HALF = 1.50
BASE_TOP = 0.325
STATUE_BASE = 1.155
COLUMN_X = 1.000
FRONT_Y = -0.320
BACK_Y = 0.560
ARCH_RADIUS = 0.780
ARCH_SPRING = 2.280
ARCH_BOTTOM = 0.640

# ---------------------------------------------------------------------------
# Три marble-ступени, золотая инкрустация и постамент
# ---------------------------------------------------------------------------

T.add_box("Step_Lower", (0.0, 0.0, 0.070), (2.94, 2.94, 0.140), "trim", bevel=0.045)
T.add_box("Step_Mid", (0.0, 0.0, 0.180), (2.68, 2.68, 0.080), "stone", bevel=0.032)
T.add_box("Step_Top", (0.0, 0.0, 0.275), (2.42, 2.42, 0.100), "marble", bevel=0.030)
T.add_cylinder("Step_Inlay_Rim", 0.950, 0.022, (0.0, 0.0, BASE_TOP + 0.006), "gold", segments=48)
T.add_cylinder(
    "Step_Inlay_Inner", 0.875, 0.024, (0.0, 0.0, BASE_TOP + 0.010), "marble", segments=48,
)
T.add_torus_horizontal(
    "Step_Inlay_Line", (0.0, 0.0, BASE_TOP + 0.024), 0.800, 0.015, "gold",
    major_segments=48, minor_segments=8,
)

T.add_box("Pedestal_Base", (0.0, 0.0, 0.395), (1.06, 0.98, 0.140), "marble", bevel=0.035)
T.add_box("Pedestal_Shaft", (0.0, 0.0, 0.755), (0.82, 0.76, 0.580), "marble", bevel=0.035)
T.add_box("Pedestal_Cap", (0.0, 0.0, 1.100), (1.02, 0.94, 0.110), "trim", bevel=0.038)
T.add_box("Pedestal_BandLow", (0.0, 0.0, 0.480), (0.86, 0.80, 0.034), "gold", bevel=0.014)
T.add_box("Pedestal_BandHigh", (0.0, 0.0, 1.035), (0.86, 0.80, 0.034), "gold", bevel=0.014)
T.add_torus_horizontal(
    "Pedestal_Crown", (0.0, 0.0, STATUE_BASE + 0.010), 0.330, 0.026, "gold",
    major_segments=36, minor_segments=8,
)
for label, sx in (("L", -1.0), ("R", 1.0)):
    T.add_box(
        "Pedestal_Pilaster_%s" % label, (sx * 0.355, -0.392, 0.755),
        (0.070, 0.050, 0.540), "trim", bevel=0.020,
    )

# Золотая плакетка с рельефной пивной кружкой.
T.add_cylinder(
    "Plaque_Rim", 0.155, 0.055, (0.0, -0.405, 0.750), "gold", segments=32,
    rotation=(math.pi * 0.5, 0.0, 0.0), bevel=0.020,
)
T.add_cylinder(
    "Plaque_Field", 0.116, 0.028, (0.0, -0.443, 0.750), "blue_glaze", segments=32,
    rotation=(math.pi * 0.5, 0.0, 0.0),
)
T.add_box("Plaque_Mug", (0.0, -0.463, 0.735), (0.083, 0.028, 0.105), "gold", bevel=0.020)
T.add_torus_xz("Plaque_MugHandle", (0.062, -0.465, 0.735), 0.036, 0.013, "gold")
T.add_sphere(
    "Plaque_Foam", 0.040, (0.0, -0.474, 0.793), "foam", segments=16, rings=8,
    scale=(1.15, 0.40, 0.52),
)

# ---------------------------------------------------------------------------
# Мраморная адикула: колонны и архитрав
# ---------------------------------------------------------------------------

COLUMNS = []
for row_label, y_pos in (("Front", FRONT_Y), ("Back", BACK_Y)):
    for side_label, sx in (("L", -1.0), ("R", 1.0)):
        cx = sx * COLUMN_X
        T.add_cylinder(
            "Column_Base_%s_%s" % (row_label, side_label), 0.180, 0.100,
            (cx, y_pos, 0.375), "trim", segments=28, bevel=0.020,
        )
        T.add_torus_horizontal(
            "Column_BaseRing_%s_%s" % (row_label, side_label),
            (cx, y_pos, 0.432), 0.160, 0.024, "gold", major_segments=28, minor_segments=8,
        )
        T.add_cylinder(
            "Column_Plinth_%s_%s" % (row_label, side_label), 0.140, 0.070,
            (cx, y_pos, 0.478), "marble", segments=28, bevel=0.016,
        )
        T.add_cylinder(
            "Column_Shaft_%s_%s" % (row_label, side_label), 0.080, 2.430,
            (cx, y_pos, 1.700), "marble", segments=24, bevel=0.010,
        )
        T.add_torus_horizontal(
            "Column_LowBand_%s_%s" % (row_label, side_label),
            (cx, y_pos, 0.580), 0.091, 0.018, "gold", major_segments=24, minor_segments=8,
        )
        T.add_cylinder(
            "Column_Capital_%s_%s" % (row_label, side_label), 0.145, 0.150,
            (cx, y_pos, 2.940), "marble", segments=28, bevel=0.018,
        )
        T.add_torus_horizontal(
            "Column_CapitalRing_%s_%s" % (row_label, side_label),
            (cx, y_pos, 2.875), 0.132, 0.022, "gold", major_segments=28, minor_segments=8,
        )
        T.add_box(
            "Column_Abacus_%s_%s" % (row_label, side_label), (cx, y_pos, 3.035),
            (0.320, 0.320, 0.075), "marble", bevel=0.022,
        )
        T.add_box(
            "Column_Impost_%s_%s" % (row_label, side_label), (cx, y_pos, 3.075),
            (0.350, 0.350, 0.040), "gold", bevel=0.014,
        )
        COLUMNS.append({"x": cx, "y": y_pos, "label": row_label + side_label})

T.add_box("Entablature_Architrave", (0.0, 0.12, 3.135), (2.32, 1.56, 0.100), "trim", bevel=0.020)
T.add_box("Entablature_Frieze", (0.0, 0.12, 3.225), (2.32, 1.56, 0.140), "marble", bevel=0.018)
T.add_box("Entablature_Cornice", (0.0, 0.12, 3.325), (2.50, 1.74, 0.100), "trim", bevel=0.026)
T.add_box(
    "Frieze_BlueInlay", (0.0, -0.675, 3.225), (1.88, 0.028, 0.090), "blue_glaze", bevel=0.010,
)
T.add_box(
    "Frieze_GoldLineTop", (0.0, -0.695, 3.274), (1.94, 0.014, 0.018), "gold", bevel=0.006,
)
T.add_box(
    "Frieze_GoldLineBottom", (0.0, -0.695, 3.176), (1.94, 0.014, 0.018), "gold", bevel=0.006,
)

# ---------------------------------------------------------------------------
# Фронтон, терракотовая кровля и солнечный медальон
# ---------------------------------------------------------------------------

pediment_points = [(-1.160, 3.380), (1.160, 3.380), (0.0, 3.820)]
T.add_xz_prism("Pediment", pediment_points, -0.935, 0.860, "trim", bevel=0.024)
roof_eave_z = 3.420
roof_ridge_z = 3.840
east_roof = T.new_mesh_object(
    "Roof_East",
    [(1.260, -0.960, roof_eave_z), (1.260, 0.960, roof_eave_z),
     (0.0, 0.960, roof_ridge_z), (0.0, -0.960, roof_ridge_z)],
    [(0, 1, 2, 3)], "roof",
)
east_roof.modifiers.new("Roof_Thickness", "SOLIDIFY").thickness = 0.035
west_roof = T.new_mesh_object(
    "Roof_West",
    [(-1.260, -0.960, roof_eave_z), (0.0, -0.960, roof_ridge_z),
     (0.0, 0.960, roof_ridge_z), (-1.260, 0.960, roof_eave_z)],
    [(0, 1, 2, 3)], "roof",
)
west_roof.modifiers.new("Roof_Thickness", "SOLIDIFY").thickness = 0.035
T.add_cylinder_between(
    "Roof_Ridge", (0.0, -0.960, roof_ridge_z + 0.018), (0.0, 0.960, roof_ridge_z + 0.018),
    0.032, "roof", segments=14,
)
for label, y_pos in (("Front", -0.975), ("Back", 0.975)):
    T.add_box(
        "Roof_Fascia_%s" % label, (0.0, y_pos, roof_eave_z - 0.005),
        (2.58, 0.040, 0.065), "trim", bevel=0.014,
    )
T.add_sphere(
    "Pediment_Finial", 0.070, (0.0, 0.120, roof_ridge_z + 0.060), "gold", segments=20, rings=10,
)
T.add_cylinder(
    "Pediment_Spire", 0.014, 0.090, (0.0, 0.120, roof_ridge_z + 0.135), "gold", segments=10,
)

SUN_Y = -0.955
SUN_Z = 3.630
T.add_cylinder(
    "Sun_Disc", 0.200, 0.040, (0.0, SUN_Y, SUN_Z), "gold", segments=36,
    rotation=(math.pi * 0.5, 0.0, 0.0), bevel=0.006,
)
T.add_cylinder(
    "Sun_InnerDisc", 0.150, 0.046, (0.0, SUN_Y - 0.006, SUN_Z), "blue_glaze", segments=36,
    rotation=(math.pi * 0.5, 0.0, 0.0),
)
T.add_sphere(
    "Sun_Gem", 0.054, (0.0, SUN_Y - 0.036, SUN_Z), "glass_blue", segments=18, rings=10,
    scale=(1.0, 0.65, 1.0),
)
T.add_torus_xz(
    "Sun_Halo", (0.0, SUN_Y - 0.024, SUN_Z), 0.214, 0.016, "gold",
    major_segments=32, minor_segments=8,
)

# ---------------------------------------------------------------------------
# Голубая арочная ниша на задней стене
# ---------------------------------------------------------------------------

T.add_box("Backwall", (0.0, 0.580, (BASE_TOP + 3.100) * 0.5), (2.16, 0.150, 3.100 - BASE_TOP), "marble", bevel=0.020)
T.add_arch_solid(
    "Niche_Blue", ARCH_RADIUS, ARCH_SPRING, ARCH_BOTTOM, -0.030, 0.015,
    (0.0, 0.490, 0.0), 0.0, "blue_paint",
)

# ---------------------------------------------------------------------------
# Статуя Артёма: бронзовый герой с золотыми доспехами, щитом и кружкой-молотом
# ---------------------------------------------------------------------------

B = STATUE_BASE
for label, sx in (("L", -1.0), ("R", 1.0)):
    x = sx * 0.115
    T.add_sphere(
        "Statue_Boot_%s" % label, 0.100, (x, -0.055, B + 0.070), "oak_dark",
        segments=20, rings=10, scale=(0.98, 1.40, 0.76),
    )
    T.add_cylinder(
        "Statue_Greave_%s" % label, 0.080, 0.330, (x, -0.005, B + 0.280), "bronze",
        segments=18, bevel=0.016,
    )
    T.add_torus_horizontal(
        "Statue_GreaveBand_%s" % label, (x, -0.005, B + 0.430), 0.085, 0.017, "gold",
        major_segments=20, minor_segments=8,
    )
    T.add_sphere("Statue_Knee_%s" % label, 0.090, (x, -0.020, B + 0.480), "bronze", segments=18, rings=9)

T.add_lathe_vertical(
    "Statue_Tunic", (0.0, 0.0),
    [
        (B + 0.360, 0.0), (B + 0.360, 0.250), (B + 0.470, 0.340),
        (B + 0.600, 0.320), (B + 0.660, 0.270), (B + 0.660, 0.0),
    ],
    "blue_paint", segments=30, bevel=0.008,
)
T.add_torus_horizontal(
    "Statue_TunicHem", (0.0, 0.0, B + 0.390), 0.252, 0.030, "gold",
    major_segments=30, minor_segments=8,
)
T.add_sphere(
    "Statue_Cuirass", 1.0, (0.0, -0.015, B + 0.800), "gold", segments=28, rings=14,
    scale=(0.360, 0.255, 0.360),
)
T.add_torus_horizontal(
    "Statue_Belt", (0.0, -0.010, B + 0.610), 0.305, 0.038, "gold",
    major_segments=32, minor_segments=8,
)
T.add_box("Statue_Buckle", (0.0, -0.270, B + 0.610), (0.145, 0.060, 0.130), "gold", bevel=0.030)
T.add_sphere(
    "Statue_ChestGem", 0.047, (0.0, -0.270, B + 0.865), "glass_blue", segments=18, rings=9,
    scale=(1.0, 0.70, 1.0),
)

cape_points = [
    (-0.190, B + 1.070), (0.190, B + 1.070), (0.350, B + 0.300),
    (0.290, B + 0.200), (0.150, B + 0.255), (0.010, B + 0.180),
    (-0.140, B + 0.255), (-0.290, B + 0.200), (-0.360, B + 0.300),
]
T.add_xz_prism("Statue_Cape", cape_points, 0.240, 0.290, "blue_paint", bevel=0.0)

for label, sx in (("L", -1.0), ("R", 1.0)):
    T.add_sphere(
        "Statue_Pauldron_%s" % label, 0.130, (sx * 0.330, -0.010, B + 1.005), "gold",
        segments=20, rings=10, scale=(1.08, 1.0, 0.90),
    )
T.add_cylinder("Statue_Neck", 0.076, 0.145, (0.0, -0.035, B + 1.130), "bronze", segments=18)
T.add_sphere(
    "Statue_Head", 0.165, (0.0, -0.035, B + 1.300), "bronze", segments=24, rings=14,
    scale=(0.95, 0.90, 1.06),
)
T.add_sphere(
    "Statue_Hair", 0.174, (0.0, 0.015, B + 1.350), "oak_dark", segments=24, rings=12,
    scale=(1.0, 0.94, 0.86),
)
for index, offset in enumerate((-0.105, -0.040, 0.040, 0.105)):
    T.add_sphere(
        "Statue_HairCurl_%d" % index, 0.055,
        (offset, -0.125, B + 1.405 - abs(offset) * 0.18), "oak_dark", segments=14, rings=8,
    )
T.add_sphere(
    "Statue_Beard", 0.112, (0.0, -0.125, B + 1.190), "oak_dark", segments=20, rings=11,
    scale=(0.98, 0.78, 1.06),
)
T.add_sphere(
    "Statue_BeardTip", 0.056, (0.0, -0.158, B + 1.105), "oak_dark", segments=16, rings=9,
    scale=(0.9, 0.7, 1.30),
)
T.add_sphere("Statue_Moustache_L", 0.047, (-0.060, -0.170, B + 1.260), "oak_dark", segments=14, rings=8, scale=(1.4, 0.55, 0.58))
T.add_sphere("Statue_Moustache_R", 0.047, (0.060, -0.170, B + 1.260), "oak_dark", segments=14, rings=8, scale=(1.4, 0.55, 0.58))
T.add_sphere("Statue_Nose", 0.036, (0.0, -0.195, B + 1.282), "bronze", segments=16, rings=9, scale=(0.9, 1.0, 1.15))
for label, sx in (("L", -1.0), ("R", 1.0)):
    T.add_sphere(
        "Statue_Eye_%s" % label, 0.018, (sx * 0.060, -0.178, B + 1.323), "iron", segments=12, rings=6,
    )
T.add_torus_horizontal(
    "Statue_Laurel", (0.0, -0.010, B + 1.420), 0.170, 0.021, "gold",
    major_segments=32, minor_segments=8,
)

# Щит в левой руке.
shield_center = Vector((-0.530, -0.270, B + 0.850))
T.add_cylinder(
    "Shield_Rim", 0.302, 0.055, (shield_center.x, -0.300, shield_center.z), "gold",
    segments=34, rotation=(math.pi * 0.5, 0.0, 0.0), bevel=0.018,
)
T.add_cylinder(
    "Shield_Field", 0.252, 0.040, (shield_center.x, -0.335, shield_center.z), "blue_glaze",
    segments=34, rotation=(math.pi * 0.5, 0.0, 0.0),
)
T.add_sphere(
    "Shield_Boss", 0.078, (shield_center.x, -0.370, shield_center.z), "gold",
    segments=20, rings=10, scale=(1.0, 0.50, 1.0),
)
T.add_box(
    "Shield_CrossV", (shield_center.x, -0.365, shield_center.z), (0.040, 0.026, 0.420), "gold", bevel=0.012,
)
T.add_box(
    "Shield_CrossH", (shield_center.x, -0.367, shield_center.z), (0.420, 0.026, 0.040), "gold", bevel=0.012,
)

shoulder_l = Vector((-0.340, -0.020, B + 1.000))
elbow_l = Vector((-0.510, -0.075, B + 0.820))
hand_l = Vector((-0.460, -0.230, B + 0.800))
shoulder_r = Vector((0.340, -0.020, B + 1.000))
elbow_r = Vector((0.470, -0.180, B + 1.190))
hand_r = Vector((0.510, -0.340, B + 1.360))
for label, points in (("L", (shoulder_l, elbow_l, hand_l)), ("R", (shoulder_r, elbow_r, hand_r))):
    shoulder, elbow, hand = points
    T.add_cylinder_between("Statue_UpperArm_%s" % label, shoulder, elbow, 0.084, "bronze", segments=16)
    T.add_sphere("Statue_Elbow_%s" % label, 0.088, elbow, "bronze", segments=18, rings=9)
    T.add_cylinder_between("Statue_Forearm_%s" % label, elbow, hand, 0.076, "bronze", segments=16)
    T.add_sphere("Statue_Hand_%s" % label, 0.080, hand, "bronze", segments=18, rings=9)
bracer_a = elbow_r.lerp(hand_r, 0.30)
bracer_b = elbow_r.lerp(hand_r, 0.76)
T.add_cylinder_between("Statue_Bracer", bracer_a, bracer_b, 0.093, "gold", segments=18)

handle_bottom = hand_r + Vector((0.015, -0.005, -0.020))
mug_bottom = Vector((0.540, -0.410, B + 1.490))
mug_height = 0.280
mug_center = mug_bottom + Vector((0.0, 0.0, mug_height * 0.5))
T.add_cylinder_between("Statue_HammerHandle", handle_bottom, mug_bottom + Vector((0.0, 0.0, 0.018)), 0.031, "oak", segments=16)
T.add_cylinder("Statue_HammerMug", 0.155, mug_height, mug_center, "copper", segments=28, bevel=0.028)
for index, dz in enumerate((-0.105, 0.0, 0.105)):
    T.add_torus_horizontal(
        "Statue_HammerMugBand_%d" % index, mug_center + Vector((0.0, 0.0, dz)),
        0.161, 0.022, "gold", major_segments=28, minor_segments=8,
    )
T.add_torus_xz(
    "Statue_HammerMugHandle", (mug_center.x + 0.165, mug_center.y, mug_center.z),
    0.118, 0.033, "gold",
)
T.add_cylinder(
    "Statue_HammerMugBottom", 0.140, 0.052, mug_center + Vector((0.0, 0.0, -mug_height * 0.5 - 0.015)),
    "gold", segments=24, bevel=0.016,
)
for index, (dx, dy, dz, radius) in enumerate((
    (-0.075, -0.030, 0.165, 0.092), (0.055, -0.045, 0.175, 0.098), (0.100, 0.040, 0.155, 0.084),
    (-0.035, 0.055, 0.155, 0.092), (0.0, 0.0, 0.205, 0.082),
)):
    T.add_sphere(
        "Statue_HammerFoam_%d" % index, radius,
        (mug_bottom.x + dx, mug_bottom.y + dy, mug_bottom.z + dz), "foam",
        segments=18, rings=9, scale=(1.0, 1.0, 0.78),
    )


# ---------------------------------------------------------------------------
# Шаг 2: каннелюры, зубцы карниза, лучи солнца и золотые заклёпки
# ---------------------------------------------------------------------------

def build_details():
    # --- Двойное обрамление голубой ниши: травертин снаружи, золото внутри ---
    outer_arch = T.make_arch_family(
        "AltarArchOuter", 0.800, 0.065, ARCH_SPRING, ARCH_BOTTOM,
        with_sill=False, material="trim",
    )
    T.place_arch_instances(
        "AltarArchOuter", outer_arch,
        [{
            "face_x": 0.0, "face_y": 0.490, "yaw": 0.0,
            "radius": 0.800, "thickness": 0.065, "spring": ARCH_SPRING, "bottom": ARCH_BOTTOM,
        }],
    )
    inner_arch = T.make_arch_family(
        "AltarArchGold", 0.772, 0.028, ARCH_SPRING, ARCH_BOTTOM,
        with_sill=False, material="gold",
    )
    T.place_arch_instances(
        "AltarArchGold", inner_arch,
        [{
            "face_x": 0.0, "face_y": 0.474, "yaw": 0.0,
            "radius": 0.772, "thickness": 0.028, "spring": ARCH_SPRING, "bottom": ARCH_BOTTOM,
        }],
    )

    # --- Каннелюры колонн ---
    flute_proto = T.finalize_proto(
        T.add_cylinder("AltarFluteProto", 0.013, 2.250, (0.0, 0.0, 0.0), "trim", segments=8, bevel=0.003),
        "PROTO_AltarFlute",
    )
    for column in COLUMNS:
        for index in range(8):
            angle = 2.0 * math.pi * index / 8.0 + 0.2
            matrix = (
                Matrix.Translation((
                    column["x"] + math.cos(angle) * 0.080,
                    column["y"] + math.sin(angle) * 0.080,
                    1.690,
                ))
                @ Matrix.Rotation(angle, 4, "Z")
            )
            T.spawn_instance(flute_proto, "AltarFlute", matrix)

    # --- Зубцы под карнизом ---
    dentil_proto = T.finalize_proto(
        T.add_box("AltarDentilProto", (0.0, 0.0, 0.0), (0.060, 0.072, 0.075), "trim", bevel=0.012),
        "PROTO_AltarDentil",
    )
    for y_sign in (-1.0, 1.0):
        x_cursor = -1.08
        while x_cursor <= 1.08 + 1e-5:
            T.spawn_instance(
                dentil_proto, "AltarDentil",
                Matrix.Translation((x_cursor, 0.12 + y_sign * 0.805, 3.312)),
            )
            x_cursor += 0.145
    for x_sign in (-1.0, 1.0):
        y_cursor = -0.60
        while y_cursor <= 0.84 + 1e-5:
            T.spawn_instance(
                dentil_proto, "AltarDentil",
                Matrix.Translation((x_sign * 1.170, y_cursor, 3.312)) @ Matrix.Rotation(math.pi * 0.5, 4, "Z"),
            )
            y_cursor += 0.150

    # --- Лучи солнечного медальона ---
    for index in range(16):
        angle = 2.0 * math.pi * index / 16.0
        direction = Vector((math.cos(angle), 0.0, math.sin(angle)))
        inner_radius = 0.208
        ray_length = 0.210 if index % 2 == 0 else 0.145
        start = Vector((0.0, SUN_Y - 0.012, SUN_Z)) + direction * inner_radius
        end = start + direction * ray_length
        T.add_cylinder_between(
            "Altar_SunRay_%02d" % index, start, end,
            0.019 if index % 2 == 0 else 0.013, "gold", segments=8,
        )
        T.add_sphere(
            "Altar_SunRayBead_%02d" % index, 0.023, end, "gold", segments=12, rings=6,
        )

    # --- Золотые заклёпки венцов постамента ---
    stud_proto = T.finalize_proto(
        T.add_sphere("AltarStudProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=12, rings=6),
        "PROTO_AltarStud",
    )
    for index in range(12):
        angle = 2.0 * math.pi * index / 12.0 + 0.15
        position = Vector((math.cos(angle) * 0.990, math.sin(angle) * 0.990, 0.390))
        T.spawn_instance(
            stud_proto, "AltarStud",
            Matrix.Translation(position) @ Matrix.Diagonal((0.070, 0.070, 0.070, 1.0)),
        )

    # --- Золотые навершия-звёзды на синем фризе ---
    star_proto = T.finalize_proto(
        T.add_sphere("AltarStarProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=12, rings=6),
        "PROTO_AltarStar",
    )
    for x_pos in (-0.72, -0.36, 0.0, 0.36, 0.72):
        T.spawn_instance(
            star_proto, "AltarFriezeStar",
            Matrix.Translation((x_pos, -0.700, 3.225)) @ Matrix.Diagonal((0.050, 0.032, 0.050, 1.0)),
        )


# ---------------------------------------------------------------------------
# Приборка, свет и сохранение
# ---------------------------------------------------------------------------

if STAGE != "blocking":
    build_details()
T.finish_prototypes()
if STAGE in {"pbr", "lighting"}:
    T.apply_pbr_materials()
if STAGE == "lighting":
    T.setup_golden_hour_lighting(
        target_z=1.72,
        interior_lights=[
            {
                "position": (0.0, -1.25, 2.20),
                "target": (0.0, 0.0, 1.95),
                "energy": 28.0,
                "color": "#FFD0A0",
                "size": 1.15,
            },
            {
                "position": (0.0, -0.15, 2.72),
                "target": (0.0, 0.48, 2.10),
                "energy": 13.0,
                "color": "#86C7FF",
                "size": 0.85,
            },
        ],
    )

for obj in collection.objects:
    if obj is not root and obj.parent is None:
        obj.parent = root

# Вертикальная компрессия 7% подгоняет высокий алтарь под неизменный
# спрайтовый кадр: пропорции читаются, а верхушка не обрезается.
root.scale = (1.0, 1.0, 0.93)
root["vertical_fit_scale"] = 0.93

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
    raise RuntimeError("Алтарь вышел за игровой след 3 x 3: %s .. %s" % (bounds_min, bounds_max))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли: %.5f" % bounds_min.z)

OUT_DIR = HERE / "altar_upgrade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
stage_files = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
}
stem = "altar_%s" % stage_files[STAGE]
blend_path = OUT_DIR / (stem + ".blend")
render_path = OUT_DIR / (stem + ".png")
scene.render.filepath = str(render_path)

root["stage"] = STAGE
root["footprint_cells"] = (3, 3)
root["base_m"] = (2.94, 2.94)
root["camera_signature"] = str(CAMERA_AFTER)
root["measured_bounds_min"] = tuple(round(float(v), 5) for v in bounds_min)
root["measured_bounds_max"] = tuple(round(float(v), 5) for v in bounds_max)
root["geometry_count"] = geometry_count
root["instance_objects"] = len(T.STATE.get("spawned_instances", []))
root["prototype_objects"] = len(T.STATE["prototypes"].objects)

bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), check_existing=False)

print("STAGE", STAGE)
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
