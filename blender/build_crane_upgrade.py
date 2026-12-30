"""Пивной кран L1/L2 в стиле новой «Пивной деревни».

Параметры: --level 1|2, --stage blocking|instances|pbr|lighting.
Сохраняются игровой след 2 x 2, основание 1,84 x 1,84 м и камера спрайтов.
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
        raise SystemExit("Неизвестный этап: %s" % STAGE)
    if LEVEL not in {1, 2}:
        raise SystemExit("Поддерживаются уровни 1 и 2")


parse_args()

scene, camera = T.open_template()
CAMERA_BEFORE = T.camera_signature(camera)
collection, root = T.begin_asset("Crane_L%d" % LEVEL)

UPGRADE = LEVEL >= 2
FOOTPRINT_HALF = 1.0
BASE_TOP = 0.255
DECK_RADIUS = 0.700
DECK_TOP = 0.375
Z = Vector((0.0, 0.0, 1.0))
E = Vector((0.70710678, 0.70710678, 0.0))
N = Vector((0.70710678, -0.70710678, 0.0))

TOP_JOINT = Vector((-E.x * 0.16, -E.y * 0.16, 2.18 if UPGRADE else 2.08))
FOOT_L = TOP_JOINT * 0.70 - N * 0.45
FOOT_R = TOP_JOINT * 0.70 + N * 0.45
FOOT_L.z = DECK_TOP - 0.010
FOOT_R.z = DECK_TOP - 0.010
TOP_L = TOP_JOINT - N * 0.065
TOP_R = TOP_JOINT + N * 0.065
JIB_LENGTH = 1.16 if UPGRADE else 1.09
JIB_START = TOP_JOINT - E * 0.18 + Z * 0.035
JIB_END = TOP_JOINT + E * JIB_LENGTH + Z * 0.055


def orient_z_axis(obj, center, axis):
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Z.rotation_difference(Vector(axis).normalized())
    obj.location = center
    return obj


# ---------------------------------------------------------------------------
# Платформа, деревянный настил и его борт
# ---------------------------------------------------------------------------

T.add_box(
    "Plinth_Lower", (0.0, 0.0, 0.075), (1.84, 1.84, 0.15),
    "stone" if UPGRADE else "trim", bevel=0.045,
)
T.add_box(
    "Plinth_Middle", (0.0, 0.0, 0.170), (1.72, 1.72, 0.07), "stone", bevel=0.030,
)
T.add_box(
    "Plinth_Upper", (0.0, 0.0, 0.225), (1.58, 1.58, 0.06), "trim", bevel=0.024,
)
T.add_box(
    "Plinth_LowerBead", (0.0, 0.0, 0.016), (1.86, 1.86, 0.032), "stone", bevel=0.012,
)
if UPGRADE:
    T.add_box(
        "Plinth_BlueBand", (0.0, 0.0, 0.148), (1.854, 1.854, 0.036), "blue_glaze", bevel=0.012,
    )
    for label, sx, sy in (("FL", -1, -1), ("FR", 1, -1), ("BR", 1, 1), ("BL", -1, 1)):
        T.add_box(
            "Plinth_GoldCorner_%s" % label, (sx * 0.82, sy * 0.82, 0.100),
            (0.15, 0.15, 0.090), "gold", bevel=0.024,
        )
        T.add_sphere(
            "Plinth_CornerStud_%s" % label, 0.026, (sx * 0.82, sy * 0.82, 0.158),
            "gold", segments=14, rings=8,
        )
else:
    T.add_box(
        "Plinth_GoldLine", (0.0, 0.0, 0.146), (1.80, 1.80, 0.018), "gold", bevel=0.007,
    )

T.add_cylinder(
    "Deck_Foot", 0.610, 0.055, (0.0, 0.0, BASE_TOP + 0.022), "stone", segments=44, bevel=0.016,
)
T.add_cylinder(
    "Deck", DECK_RADIUS, 0.100, (0.0, 0.0, 0.325), "oak_dark", segments=48, bevel=0.018,
)
T.add_torus_horizontal(
    "Deck_Rim", (0.0, 0.0, DECK_TOP - 0.006), 0.686, 0.030,
    "gold", major_segments=48, minor_segments=8,
)
T.add_cylinder(
    "Deck_Cap", 0.105, 0.026, (0.0, 0.0, DECK_TOP + 0.010), "gold" if UPGRADE else "copper",
    segments=24, bevel=0.008,
)

# Свёрнутая верёвка на настиле.
for index, (radius, z_offset) in enumerate(((0.135, 0.024), (0.102, 0.039), (0.070, 0.054))):
    T.add_torus_horizontal(
        "RopeCoil_%d" % index, (0.315, -0.310, DECK_TOP + z_offset), radius, 0.021,
        "rope", major_segments=28, minor_segments=7,
    )

# ---------------------------------------------------------------------------
# А-образная рама, верхняя балка, стрела и подкосы
# ---------------------------------------------------------------------------

beam_material = "oak_dark" if not UPGRADE else "oak"
light_beam = "oak" if not UPGRADE else "oak_dark"
for label, foot, top in (("L", FOOT_L, TOP_L), ("R", FOOT_R, TOP_R)):
    T.add_beam_between(
        "AFrame_%s" % label, foot, top, 0.112, 0.126, beam_material, bevel=0.026,
    )
    T.add_beam_between(
        "AFrame_Light_%s" % label, foot.lerp(top, 0.16), foot.lerp(top, 0.96),
        0.043, 0.050, light_beam, bevel=0.012,
    )
    T.add_box(
        "AFrame_Shoe_%s" % label, (foot.x, foot.y, DECK_TOP + 0.035),
        (0.185, 0.185, 0.110), "gold" if UPGRADE else "iron", bevel=0.026,
    )
    T.add_sphere(
        "AFrame_FootBolt_%s" % label, 0.038, (foot.x, foot.y, DECK_TOP + 0.095),
        "gold", segments=14, rings=8,
    )

for sign, label in ((-1.0, "Rear"), (1.0, "Front")):
    foot = TOP_JOINT + E * (sign * 0.36)
    foot.z = DECK_TOP - 0.006
    T.add_beam_between(
        "AFrame_Outrigger_%s" % label, foot, TOP_JOINT, 0.086, 0.098,
        "oak", bevel=0.022,
    )
    T.add_box(
        "AFrame_OutriggerShoe_%s" % label, (foot.x, foot.y, DECK_TOP + 0.024),
        (0.170, 0.170, 0.085), "gold" if UPGRADE else "iron", bevel=0.024,
    )
    T.add_sphere(
        "AFrame_OutriggerBolt_%s" % label, 0.034, (foot.x, foot.y, DECK_TOP + 0.071),
        "gold", segments=14, rings=8,
    )

for index, t in enumerate((0.36, 0.69)):
    p_l = FOOT_L.lerp(TOP_L, t)
    p_r = FOOT_R.lerp(TOP_R, t)
    T.add_beam_between(
        "AFrame_Crossbar_%d" % index, p_l, p_r, 0.082, 0.092, "oak", bevel=0.020,
    )
    T.add_sphere(
        "AFrame_CrossBolt_L_%d" % index, 0.036, p_l + Vector((0.0, 0.055, 0.0)),
        "gold" if UPGRADE else "iron", segments=14, rings=8,
    )
    T.add_sphere(
        "AFrame_CrossBolt_R_%d" % index, 0.036, p_r + Vector((0.055, 0.0, 0.0)),
        "gold" if UPGRADE else "iron", segments=14, rings=8,
    )

T.add_beam_between(
    "KingPost", (TOP_JOINT.x, TOP_JOINT.y, TOP_JOINT.z - 0.015),
    (TOP_JOINT.x, TOP_JOINT.y, DECK_TOP + 0.025), 0.105, 0.105, "oak", bevel=0.026,
)
T.add_beam_between("Jib", JIB_START, JIB_END, 0.120, 0.145, beam_material, bevel=0.028)
T.add_beam_between(
    "Jib_Light", JIB_START + E * 0.06 + Z * 0.066, JIB_END - E * 0.07 + Z * 0.066,
    0.050, 0.056, light_beam, bevel=0.014,
)
T.add_beam_between(
    "Jib_Strut", (TOP_JOINT.x, TOP_JOINT.y, 1.55 if not UPGRADE else 1.65),
    TOP_JOINT + E * 0.44 + Z * 0.035, 0.075, 0.085, "oak", bevel=0.022,
)
T.add_cylinder_between(
    "Jib_Pin", TOP_JOINT - N * 0.120, TOP_JOINT + N * 0.120, 0.050,
    "gold" if UPGRADE else "iron", segments=18,
)
T.add_sphere(
    "Jib_Finial", 0.072, JIB_END + E * 0.055, "gold" if UPGRADE else "copper",
    segments=20, rings=10,
)
if UPGRADE:
    T.add_cylinder_between(
        "Jib_GoldBand", JIB_START.lerp(JIB_END, 0.60) - E * 0.025,
        JIB_START.lerp(JIB_END, 0.60) + E * 0.025, 0.101, "gold", segments=20,
    )

# ---------------------------------------------------------------------------
# Медный котёл, трубы, манометр и синий вентиль
# ---------------------------------------------------------------------------

BOILER_XY = Vector((-0.470, -0.310))
BOILER_R = 0.310 if UPGRADE else 0.288
BOILER_H = 0.650 if UPGRADE else 0.590
BOILER_BASE = DECK_TOP
boiler_profile = [
    (BOILER_BASE, 0.0),
    (BOILER_BASE, BOILER_R * 0.70),
    (BOILER_BASE + 0.050, BOILER_R * 0.93),
    (BOILER_BASE + 0.105, BOILER_R),
    (BOILER_BASE + BOILER_H * 0.56, BOILER_R),
    (BOILER_BASE + BOILER_H * 0.80, BOILER_R * 0.95),
    (BOILER_BASE + BOILER_H * 0.94, BOILER_R * 0.70),
    (BOILER_BASE + BOILER_H, BOILER_R * 0.42),
    (BOILER_BASE + BOILER_H + 0.012, 0.0),
]
T.add_lathe_vertical(
    "Boiler", (BOILER_XY.x, BOILER_XY.y), boiler_profile, "copper", segments=36, bevel=0.006,
)
T.add_cylinder(
    "Boiler_Lid", BOILER_R * 0.43, 0.070, (BOILER_XY.x, BOILER_XY.y, BOILER_BASE + BOILER_H + 0.030),
    "copper", segments=28, bevel=0.016,
)
T.add_sphere(
    "Boiler_LidKnob", 0.062, (BOILER_XY.x, BOILER_XY.y, BOILER_BASE + BOILER_H + 0.078),
    "gold", segments=20, rings=10,
)
band_times = (0.13, 0.37, 0.64, 0.89)
band_materials = (
    ("gold", "gold", "blue_glaze", "gold") if UPGRADE else ("gold", "copper", "copper", "gold")
)
for index, (t, material) in enumerate(zip(band_times, band_materials)):
    radius = BOILER_R * (0.98 if t in (0.13, 0.89) else 1.010)
    T.add_torus_horizontal(
        "Boiler_Band_%d" % index,
        (BOILER_XY.x, BOILER_XY.y, BOILER_BASE + BOILER_H * t),
        radius, 0.023, material, major_segments=36, minor_segments=8,
    )

for index in range(6):
    angle = -2.35 + index * 0.52
    px = BOILER_XY.x + math.cos(angle) * BOILER_R
    py = BOILER_XY.y + math.sin(angle) * BOILER_R
    T.add_sphere(
        "Boiler_Rivet_%d" % index, 0.028,
        (px, py, BOILER_BASE + BOILER_H * 0.52),
        "gold" if UPGRADE else "copper", segments=12, rings=6,
    )

PIPE_XY = BOILER_XY + Vector((0.030, 0.030))
PIPE_TOP = DECK_TOP + BOILER_H + 0.060
PIPE_HEIGHT = 2.070 if UPGRADE else 1.950
vertical_top = Vector((PIPE_XY.x, PIPE_XY.y, PIPE_HEIGHT))
run_end = vertical_top + E * 0.920
spout_bottom = run_end - Z * 0.335

T.add_cylinder_between(
    "Pipe_Riser", (PIPE_XY.x, PIPE_XY.y, PIPE_TOP), vertical_top, 0.056, "copper", segments=18,
)
T.add_cylinder_between("Pipe_Run", vertical_top, run_end, 0.056, "copper", segments=18)
T.add_cylinder_between(
    "Pipe_Spout", run_end, spout_bottom, 0.056, "copper", segments=18,
)
for index, point in enumerate((vertical_top, run_end)):
    T.add_sphere("Pipe_Elbow_%d" % index, 0.080, point, "copper", segments=20, rings=10)
T.add_torus_horizontal(
    "Pipe_SpoutLip", spout_bottom, 0.068, 0.026, "gold", major_segments=24, minor_segments=8,
)
T.add_torus_horizontal(
    "Pipe_Flange", (PIPE_XY.x, PIPE_XY.y, PIPE_TOP + 0.075), 0.074, 0.026,
    "gold" if UPGRADE else "copper", major_segments=24, minor_segments=8,
)
if UPGRADE:
    T.add_lathe_vertical(
        "Boiler_PressureBell", (PIPE_XY.x, PIPE_XY.y),
        [
            (PIPE_TOP - 0.045, 0.195),
            (PIPE_TOP - 0.005, 0.195),
            (PIPE_TOP + 0.040, 0.165),
            (PIPE_TOP + 0.100, 0.075),
            (PIPE_TOP + 0.125, 0.0),
        ],
        "gold", segments=28, bevel=0.006,
    )
    T.add_torus_horizontal(
        "Boiler_PressureBellBand", (PIPE_XY.x, PIPE_XY.y, PIPE_TOP + 0.002),
        0.200, 0.026, "gold", major_segments=28, minor_segments=8,
    )


def add_pressure_gauge(prefix, center, normal, radius):
    normal = Vector(normal).normalized()
    rim = T.add_cylinder(
        prefix + "_Rim", radius, 0.060, center, "gold", segments=28, bevel=0.012,
    )
    orient_z_axis(rim, center, normal)
    dial_center = Vector(center) + normal * 0.035
    dial = T.add_cylinder(
        prefix + "_Dial", radius * 0.76, 0.018, dial_center, "ivory", segments=28,
    )
    orient_z_axis(dial, dial_center, normal)
    hub_center = dial_center + normal * 0.018
    T.add_sphere(
        prefix + "_Hub", radius * 0.15, hub_center, "gold", segments=14, rings=7,
    )
    needle_start = hub_center + normal * 0.006
    needle_end = needle_start - E * radius * 0.48 + Z * radius * 0.28
    T.add_cylinder_between(
        prefix + "_Needle", needle_start, needle_end, radius * 0.055, "soot", segments=8,
    )


gauge_center = (
    Vector((BOILER_XY.x, BOILER_XY.y, BOILER_BASE + BOILER_H * 0.62))
    + N * (BOILER_R + 0.030)
)
add_pressure_gauge("Gauge_Main", gauge_center, N, 0.086)
if UPGRADE:
    gauge2_center = (
        Vector((BOILER_XY.x, BOILER_XY.y, BOILER_BASE + BOILER_H * 0.40))
        + (N * 0.78 + E * 0.62).normalized() * (BOILER_R + 0.028)
    )
    add_pressure_gauge("Gauge_Secondary", gauge2_center, (N * 0.78 + E * 0.62), 0.070)

valve_center = (vertical_top + E * 0.210)
valve_wheel_center = valve_center + N * 0.115
VALVE_R = 0.160 if UPGRADE else 0.145
T.add_cylinder_between(
    "Valve_Stem", valve_center + N * 0.040, valve_wheel_center, 0.035, "copper", segments=16,
)
valve_wheel = T.add_torus_horizontal(
    "Valve_Wheel", (0.0, 0.0, 0.0), VALVE_R, 0.034, "blue_glaze",
    major_segments=32, minor_segments=9,
)
orient_z_axis(valve_wheel, valve_wheel_center, N)
T.add_cylinder_between(
    "Valve_Hub", valve_wheel_center - N * 0.040, valve_wheel_center + N * 0.040,
    0.058, "gold", segments=20,
)
for index in range(4):
    angle = math.pi * 0.25 + index * math.pi * 0.5
    direction = E * math.cos(angle) + Z * math.sin(angle)
    T.add_cylinder_between(
        "Valve_Spoke_%d" % index,
        valve_wheel_center + N * 0.016 + direction * 0.045,
        valve_wheel_center + N * 0.016 + direction * (VALVE_R - 0.015),
        0.023, "blue_paint", segments=10,
    )

# ---------------------------------------------------------------------------
# Ведро с пеной под стрелой и струя из крана
# ---------------------------------------------------------------------------

bucket_xy = Vector((JIB_END.x, JIB_END.y, 0.0)) - E * 0.070
BUCKET_TOP = 1.640 if UPGRADE else 1.545
BUCKET_H = 0.360 if UPGRADE else 0.335
BUCKET_BASE = BUCKET_TOP - BUCKET_H
BUCKET_R = 0.252 if UPGRADE else 0.232
T.add_cylinder_between(
    "Bucket_Rope", JIB_END + Z * -0.030, Vector((bucket_xy.x, bucket_xy.y, BUCKET_TOP + 0.050)),
    0.020, "rope", segments=10,
)
T.add_torus_xz(
    "Bucket_Hook", (JIB_END.x, JIB_END.y, JIB_END.z - 0.075), 0.052, 0.018, "gold",
)
bucket_profile = [
    (BUCKET_BASE, 0.0),
    (BUCKET_BASE + 0.015, BUCKET_R * 0.48),
    (BUCKET_BASE + 0.055, BUCKET_R * 0.80),
    (BUCKET_TOP - 0.055, BUCKET_R * 0.94),
    (BUCKET_TOP, BUCKET_R),
    (BUCKET_TOP + 0.006, BUCKET_R * 0.93),
    (BUCKET_TOP - 0.010, BUCKET_R * 0.86),
    (BUCKET_TOP - 0.060, BUCKET_R * 0.77),
    (BUCKET_BASE + 0.115, BUCKET_R * 0.66),
    (BUCKET_BASE + 0.095, 0.0),
]
T.add_lathe_vertical(
    "Bucket", (bucket_xy.x, bucket_xy.y), bucket_profile, "copper", segments=30, bevel=0.004,
)
T.add_torus_horizontal(
    "Bucket_Rim", (bucket_xy.x, bucket_xy.y, BUCKET_TOP + 0.004),
    BUCKET_R * 0.96, 0.025, "gold", major_segments=32, minor_segments=8,
)
T.add_torus_horizontal(
    "Bucket_BaseBand", (bucket_xy.x, bucket_xy.y, BUCKET_BASE + 0.060),
    BUCKET_R * 0.82, 0.020, "gold", major_segments=32, minor_segments=8,
)
T.add_cylinder(
    "Bucket_Beer", BUCKET_R * 0.82, 0.020, (bucket_xy.x, bucket_xy.y, BUCKET_TOP - 0.034),
    "water_honey", segments=30, bevel=0.003,
)
foam_positions = [
    (-0.110, -0.030, 0.025, 0.091),
    (0.030, -0.070, 0.052, 0.106),
    (0.120, 0.030, 0.024, 0.082),
    (-0.010, 0.095, 0.034, 0.094),
    (0.045, 0.020, 0.072, 0.070),
]
for index, (dx, dy, dz, radius) in enumerate(foam_positions):
    T.add_sphere(
        "Bucket_Foam_%d" % index, radius, (bucket_xy.x + dx, bucket_xy.y + dy, BUCKET_TOP + dz),
        "foam", segments=18, rings=9, scale=(1.0, 1.0, 0.70),
    )

drop_center = spout_bottom - Z * 0.155
T.add_cylinder_between(
    "Beer_Stream", spout_bottom - Z * 0.010, drop_center + Z * 0.045, 0.014,
    "water_honey", segments=10,
)
T.add_sphere(
    "Beer_Drop", 0.052, drop_center, "glass", segments=18, rings=10, scale=(0.8, 0.8, 1.32),
)

# ---------------------------------------------------------------------------
# Знамя второго уровня
# ---------------------------------------------------------------------------

if UPGRADE:
    jx, jy, jz = JIB_END
    pennant_points = [
        (jx - 0.015, jz + 0.015), (jx - 0.405, jz + 0.060),
        (jx - 0.335, jz + 0.140), (jx - 0.430, jz + 0.225),
        (jx - 0.015, jz + 0.285),
    ]
    T.add_xz_prism(
        "Crane_Pennant", pennant_points, jy - 0.020, jy + 0.020, "blue", bevel=0.008,
    )
    T.add_sphere(
        "Crane_Pennant_Emblem", 0.050, (jx - 0.200, jy - 0.026, jz + 0.150),
        "gold", segments=18, rings=9, scale=(1.0, 0.38, 1.0),
    )


# ---------------------------------------------------------------------------
# Шаг 2: настил, заклёпки котла, рамы, ободов и ведра
# ---------------------------------------------------------------------------

def build_details():
    # --- Доски круглого настила ---
    plank_proto = T.finalize_proto(
        T.add_box("CraneDeckPlankProto", (0.0, 0.0, 0.0), (1.0, 0.050, 0.013), "oak", bevel=0.006),
        "PROTO_CraneDeckPlank",
    )
    for offset in (-0.53, -0.34, -0.17, 0.0, 0.17, 0.34, 0.53):
        half_width = math.sqrt(max(0.0, DECK_RADIUS ** 2 - offset ** 2)) - 0.045
        position = Vector((0.0, 0.0, DECK_TOP + 0.008)) + N * offset
        matrix = (
            Matrix.Translation(position)
            @ Matrix.Rotation(math.pi * 0.25, 4, "Z")
            @ Matrix.Diagonal((half_width * 2.0, 1.0, 1.0, 1.0))
        )
        T.spawn_instance(plank_proto, "CraneDeckPlank", matrix)

    # --- Заклёпки котла по двум поясам ---
    boiler_rivet_proto = T.finalize_proto(
        T.add_sphere(
            "CraneBoilerRivetProto", 0.5, (0.0, 0.0, 0.0),
            "gold" if UPGRADE else "copper", segments=12, rings=6,
        ),
        "PROTO_CraneBoilerRivet",
    )
    for z_factor in (0.52, 0.78):
        for index in range(12):
            angle = 2.0 * math.pi * index / 12.0 + 0.10
            radius = BOILER_R + 0.003
            position = Vector((
                BOILER_XY.x + math.cos(angle) * radius,
                BOILER_XY.y + math.sin(angle) * radius,
                BOILER_BASE + BOILER_H * z_factor,
            ))
            T.spawn_instance(
                boiler_rivet_proto, "CraneBoilerRivet",
                Matrix.Translation(position) @ Matrix.Diagonal((0.060, 0.060, 0.060, 1.0)),
            )

    # --- Круглые накладки на узлах А-рамы ---
    frame_bolt_proto = T.finalize_proto(
        T.add_sphere(
            "CraneFrameBoltProto", 0.5, (0.0, 0.0, 0.0),
            "gold" if UPGRADE else "iron", segments=12, rings=6,
        ),
        "PROTO_CraneFrameBolt",
    )
    for sign in (-1.0, 1.0):
        position = TOP_JOINT + N * sign * 0.134
        T.spawn_instance(
            frame_bolt_proto, "CraneFrameBolt",
            Matrix.Translation(position) @ Matrix.Diagonal((0.105, 0.105, 0.105, 1.0)),
        )
        position2 = JIB_START + N * sign * 0.138
        T.spawn_instance(
            frame_bolt_proto, "CraneFrameBolt",
            Matrix.Translation(position2) @ Matrix.Diagonal((0.115, 0.115, 0.115, 1.0)),
        )
    for index, t in enumerate((0.36, 0.69)):
        for foot, top, sign in ((FOOT_L, TOP_L, 1.0), (FOOT_R, TOP_R, -1.0)):
            point = foot.lerp(top, t) + N * sign * 0.072
            T.spawn_instance(
                frame_bolt_proto, "CraneFrameBolt",
                Matrix.Translation(point) @ Matrix.Diagonal((0.090, 0.090, 0.090, 1.0)),
            )

    # --- Заклёпки по ободу ведра ---
    bucket_rivet_proto = T.finalize_proto(
        T.add_sphere("CraneBucketRivetProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=12, rings=6),
        "PROTO_CraneBucketRivet",
    )
    for index in range(10):
        angle = 2.0 * math.pi * index / 10.0 + 0.20
        position = Vector((
            bucket_xy.x + math.cos(angle) * (BUCKET_R * 0.96 + 0.006),
            bucket_xy.y + math.sin(angle) * (BUCKET_R * 0.96 + 0.006),
            BUCKET_TOP + 0.020,
        ))
        T.spawn_instance(
            bucket_rivet_proto, "CraneBucketRivet",
            Matrix.Translation(position) @ Matrix.Diagonal((0.040, 0.040, 0.040, 1.0)),
        )

    # --- Золотые гвоздики-заклёпки по борту настила ---
    deck_rivet_proto = T.finalize_proto(
        T.add_sphere("CraneDeckRivetProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=12, rings=6),
        "PROTO_CraneDeckRivet",
    )
    for index in range(14):
        angle = 2.0 * math.pi * index / 14.0 + 0.15
        position = Vector((
            math.cos(angle) * 0.686,
            math.sin(angle) * 0.686,
            DECK_TOP - 0.032,
        ))
        T.spawn_instance(
            deck_rivet_proto, "CraneDeckRivet",
            Matrix.Translation(position) @ Matrix.Diagonal((0.052, 0.052, 0.052, 1.0)),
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
        target_z=1.22 if not UPGRADE else 1.34,
        interior_lights=[
            {
                "position": (0.42, -1.05, 1.35),
                "target": (0.05, 0.05, 1.00),
                "energy": 13.0,
                "color": "#FFD2A2",
                "size": 0.80,
            },
        ],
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
    raise RuntimeError("Кран вышел за игровой след 2 x 2: %s .. %s" % (bounds_min, bounds_max))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли: %.5f" % bounds_min.z)

OUT_DIR = HERE / "crane_upgrade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
stage_files = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
}
stem = "crane_l%d_%s" % (LEVEL, stage_files[STAGE])
blend_path = OUT_DIR / (stem + ".blend")
render_path = OUT_DIR / (stem + ".png")
scene.render.filepath = str(render_path)

root["stage"] = STAGE
root["level"] = LEVEL
root["footprint_cells"] = (2, 2)
root["base_m"] = (1.84, 1.84)
root["camera_signature"] = str(CAMERA_AFTER)
root["measured_bounds_min"] = tuple(round(float(v), 5) for v in bounds_min)
root["measured_bounds_max"] = tuple(round(float(v), 5) for v in bounds_max)
root["geometry_count"] = geometry_count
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
