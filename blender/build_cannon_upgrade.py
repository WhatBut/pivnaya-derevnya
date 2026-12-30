"""Пивная пушка L1/L2 в стиле новой «Пивной деревни».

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
collection, root = T.begin_asset("Cannon_L%d" % LEVEL)

UPGRADE = LEVEL >= 2
FOOTPRINT_HALF = 1.0
PLINTH_TOP = 0.25
TURNTABLE_Z = 0.345
TURNTABLE_TOP = TURNTABLE_Z + 0.055
WHEEL_RADIUS = 0.300 if not UPGRADE else 0.315
WHEEL_Z = TURNTABLE_TOP + WHEEL_RADIUS + 0.022
PIVOT_Z = 0.865 if not UPGRADE else 0.910

G = Vector((0.70710678, 0.70710678, 0.0))
N = Vector((0.70710678, -0.70710678, 0.0))
GUN_XY = Vector((-0.135, -0.135, 0.0))


def orient_z_axis(obj, center, axis):
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = Vector((0.0, 0.0, 1.0)).rotation_difference(Vector(axis).normalized())
    obj.location = center
    return obj


def add_barrel(prefix, x, y, base_z, radius, height, hoop_material):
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
            (x, y, base_z + height * z_offset), hoop_material, segments=24, bevel=0.003,
        )
    T.add_cylinder(
        prefix + "_Head", radius * 0.78, 0.012, (x, y, base_z + height + 0.004),
        "oak", segments=24,
    )
    T.add_cylinder(
        prefix + "_Bung", radius * 0.15, 0.016, (x, y, base_z + height + 0.017),
        "soot", segments=14,
    )


# ---------------------------------------------------------------------------
# Каменный бастион и поворотный круг
# ---------------------------------------------------------------------------

T.add_box(
    "Plinth_Lower", (0.0, 0.0, 0.085), (1.84, 1.84, 0.17),
    "stone" if UPGRADE else "trim", bevel=0.045,
)
T.add_box(
    "Plinth_Upper", (0.0, 0.0, 0.210), (1.65, 1.65, 0.08), "trim", bevel=0.032,
)
T.add_box(
    "Plinth_LowerBead", (0.0, 0.0, 0.018), (1.86, 1.86, 0.036), "stone", bevel=0.015,
)
if UPGRADE:
    T.add_box(
        "Plinth_BlueBand", (0.0, 0.0, 0.170), (1.855, 1.855, 0.040), "blue_glaze", bevel=0.012,
    )
    for label, sx, sy in (("FL", -1, -1), ("FR", 1, -1), ("BR", 1, 1), ("BL", -1, 1)):
        T.add_box(
            "Plinth_GoldCorner_%s" % label, (sx * 0.82, sy * 0.82, 0.125),
            (0.15, 0.15, 0.115), "gold", bevel=0.026,
        )
        T.add_sphere(
            "Plinth_CornerStud_%s" % label, 0.030, (sx * 0.82, sy * 0.82, 0.198),
            "gold", segments=14, rings=8,
        )
else:
    T.add_box(
        "Plinth_GoldLine", (0.0, 0.0, 0.152), (1.82, 1.82, 0.020), "gold", bevel=0.008,
    )

T.add_cylinder(
    "Turntable_Pedestal", 0.48, 0.12, (0.0, 0.0, 0.270), "stone", segments=36, bevel=0.020,
)
T.add_cylinder(
    "Turntable", 0.610 if UPGRADE else 0.575, 0.110,
    (0.0, 0.0, TURNTABLE_Z), "oak_dark", segments=40, bevel=0.018,
)
T.add_torus_horizontal(
    "Turntable_Rim", (0.0, 0.0, TURNTABLE_TOP - 0.005),
    0.600 if UPGRADE else 0.565, 0.027, "gold", major_segments=44, minor_segments=8,
)
T.add_cylinder(
    "Turntable_CenterCap", 0.095, 0.032, (0.0, 0.0, TURNTABLE_TOP + 0.012),
    "gold" if UPGRADE else "copper", segments=24, bevel=0.010,
)

# ---------------------------------------------------------------------------
# Лафет, колёса и ствол
# ---------------------------------------------------------------------------

cheek_material = "blue_paint" if UPGRADE else "oak"
cheek_trim = "gold" if UPGRADE else "oak_dark"
wheel_tire = "gold" if UPGRADE else "iron"
wheel_hub = "blue_glaze" if UPGRADE else "copper"

for label, sign in (("Near", 1.0), ("Far", -1.0)):
    center = Vector((GUN_XY.x, GUN_XY.y, 0.0)) - G * 0.095 + N * sign * 0.185
    cheek = T.add_box(
        "Carriage_Cheek_%s" % label, (center.x, center.y, TURNTABLE_TOP + 0.145),
        (0.74, 0.105, 0.31), cheek_material, yaw=math.pi * 0.25, bevel=0.036,
    )
    T.add_box(
        "Carriage_CheekTrim_%s" % label, (center.x, center.y, TURNTABLE_TOP + 0.300),
        (0.77, 0.085, 0.045), cheek_trim, yaw=math.pi * 0.25, bevel=0.014,
    )
    if UPGRADE:
        T.add_cylinder(
            "Carriage_CheekMedallion_%s" % label, 0.075, 0.022,
            (
                center.x + N.x * sign * 0.060,
                center.y + N.y * sign * 0.060,
                TURNTABLE_TOP + 0.170,
            ),
            "gold", segments=24, rotation=(math.pi * 0.5, 0.0, math.pi * 0.25), bevel=0.008,
        )
T.add_box(
    "Carriage_CrossBeam", (GUN_XY.x, GUN_XY.y, TURNTABLE_TOP + 0.085),
    (0.24, 0.58, 0.14), "oak_dark", yaw=math.pi * 0.25, bevel=0.030,
)

# Ось и два колеса.
axle_near = Vector((GUN_XY.x, GUN_XY.y, 0.0)) - G * 0.095 + N * 0.445
axle_far = Vector((GUN_XY.x, GUN_XY.y, 0.0)) - G * 0.095 - N * 0.445
axle_near.z = WHEEL_Z
axle_far.z = WHEEL_Z
T.add_cylinder_between(
    "Carriage_Axle", axle_far - N * 0.05, axle_near + N * 0.05, 0.050, "iron", segments=16,
)

for label, sign in (("Near", 1.0), ("Far", -1.0)):
    center = Vector((GUN_XY.x, GUN_XY.y, 0.0)) - G * 0.095 + N * sign * 0.405
    center.z = WHEEL_Z
    tire = T.add_torus_horizontal(
        "Wheel_%s_Tire" % label, (0.0, 0.0, 0.0), WHEEL_RADIUS, 0.038, wheel_tire,
        major_segments=32, minor_segments=8,
    )
    orient_z_axis(tire, center, N)
    T.add_cylinder_between(
        "Wheel_%s_Hub" % label, center - N * 0.085, center + N * 0.085, 0.100, wheel_hub,
        segments=20,
    )
    for cap_label, cap_center in (("Near", center + N * 0.095), ("Far", center - N * 0.095)):
        cap = T.add_sphere(
            "Wheel_%s_HubCap_%s" % (label, cap_label), 0.065, cap_center, "gold",
            segments=18, rings=9, scale=(1.0, 1.0, 0.55),
        )
    for spoke_index in range(8):
        angle = 2.0 * math.pi * spoke_index / 8.0 + 0.245
        direction = G * math.cos(angle) + Vector((0.0, 0.0, 1.0)) * math.sin(angle)
        T.add_cylinder_between(
            "Wheel_%s_Spoke_%d" % (label, spoke_index),
            center + direction * 0.095, center + direction * (WHEEL_RADIUS - 0.025),
            0.022 if not UPGRADE else 0.024, "oak", segments=10,
        )

pivot = Vector((GUN_XY.x, GUN_XY.y, PIVOT_Z))
barrel_length = 1.24 if UPGRADE else 1.18
barrel_axis = Vector((0.690, 0.690, 0.300 if UPGRADE else 0.275)).normalized()
radius_scale = 1.055 if UPGRADE else 1.0

T.add_cylinder_between(
    "Trunnion", pivot - N * 0.310, pivot + N * 0.310, 0.060,
    "iron", segments=18,
)
T.add_cylinder_between(
    "Trunnion_CapNear", pivot + N * 0.305, pivot + N * 0.375, 0.105, "gold", segments=20,
)
T.add_cylinder_between(
    "Trunnion_CapFar", pivot - N * 0.375, pivot - N * 0.305, 0.105,
    "gold" if UPGRADE else "copper", segments=20,
)

profile = [
    (0.000, 0.000),
    (0.012, 0.085),
    (0.060, 0.150),
    (0.180, 0.185),
    (0.420, 0.178),
    (0.660, 0.160),
    (0.820, 0.152),
    (0.900, 0.160),
    (0.950, 0.184),
    (0.980, 0.202),
    (1.000, 0.212),
    (1.000, 0.170),
    (0.975, 0.154),
    (0.700, 0.124),
    (0.700, 0.000),
]
barrel = T.add_lathe_vertical(
    "Cannon_Barrel", (0.0, 0.0),
    [(t * barrel_length, radius * radius_scale) for t, radius in profile],
    "copper", segments=40, bevel=0.004,
)
orient_z_axis(barrel, pivot, barrel_axis)
T.add_sphere(
    "Cannon_BreechKnob", 0.120 * radius_scale, pivot - barrel_axis * 0.055, "copper",
    segments=20, rings=10, scale=(1.0, 1.0, 0.95),
)

band_specs = []
if UPGRADE:
    band_specs = [
        (0.090, 0.196, 0.021, "gold"),
        (0.300, 0.203, 0.017, "blue_glaze"),
        (0.540, 0.193, 0.017, "gold"),
        (0.790, 0.186, 0.016, "gold"),
        (0.985, 0.214, 0.024, "gold"),
    ]
else:
    band_specs = [
        (0.110, 0.192, 0.018, "copper"),
        (0.470, 0.188, 0.015, "copper"),
        (0.730, 0.176, 0.015, "copper"),
        (0.975, 0.226, 0.023, "gold"),
    ]
for band_index, (t, major_radius, minor_radius, material) in enumerate(band_specs):
    band = T.add_torus_horizontal(
        "Cannon_Band_%d" % band_index, (0.0, 0.0, 0.0),
        major_radius * radius_scale, minor_radius, material,
        major_segments=36, minor_segments=9,
    )
    orient_z_axis(band, pivot + barrel_axis * (t * barrel_length), barrel_axis)

vent_base = pivot + barrel_axis * (0.165 * barrel_length) + Vector((0.0, 0.0, 0.185 * radius_scale))
T.add_cylinder(
    "Cannon_Vent", 0.035, 0.065, vent_base, "gold", segments=14, bevel=0.006,
)
T.add_sphere(
    "Cannon_VentBead", 0.045, vent_base + Vector((0.0, 0.0, 0.050)), "gold",
    segments=16, rings=8,
)

# ---------------------------------------------------------------------------
# Ядра, пороховая бочка и знамя второго уровня
# ---------------------------------------------------------------------------

BALL_R = 0.076 if not UPGRADE else 0.080
ball_positions = [
    (-0.430, -0.600, PLINTH_TOP + BALL_R),
    (-0.270, -0.600, PLINTH_TOP + BALL_R),
    (-0.350, -0.585, PLINTH_TOP + BALL_R * 2.72),
]
if UPGRADE:
    ball_positions.append((-0.520, -0.460, PLINTH_TOP + BALL_R))
for index, position in enumerate(ball_positions):
    T.add_sphere(
        "Cannonball_%d" % index, BALL_R, position, "copper" if not UPGRADE else "gold",
        segments=20, rings=10,
    )

add_barrel(
    "PowderKeg", 0.565, -0.510, PLINTH_TOP, 0.125, 0.290,
    "gold" if UPGRADE else "iron",
)

if UPGRADE:
    POLE_X, POLE_Y = -0.690, 0.565
    POLE_BASE = 0.170
    POLE_HEIGHT = 1.660
    T.add_cylinder(
        "UpgradePole", 0.032, POLE_HEIGHT,
        (POLE_X, POLE_Y, POLE_BASE + POLE_HEIGHT * 0.5), "oak_dark",
        segments=14, bevel=0.006,
    )
    T.add_cylinder(
        "UpgradePole_Base", 0.085, 0.060, (POLE_X, POLE_Y, POLE_BASE + 0.030),
        "stone", segments=16, bevel=0.015,
    )
    T.add_sphere(
        "UpgradePole_Finial", 0.070, (POLE_X, POLE_Y, POLE_BASE + POLE_HEIGHT + 0.055),
        "gold", segments=20, rings=10,
    )
    FLAG_Z = POLE_BASE + POLE_HEIGHT - 0.255
    T.add_box(
        "UpgradeFlag", (POLE_X + 0.225, POLE_Y - 0.015, FLAG_Z),
        (0.43, 0.036, 0.305), "blue", yaw=0.13, bevel=0.036,
    )
    T.add_box(
        "UpgradeFlag_Trim", (POLE_X + 0.235, POLE_Y - 0.035, FLAG_Z - 0.132),
        (0.45, 0.040, 0.036), "gold", yaw=0.13, bevel=0.013,
    )
    T.add_box(
        "UpgradeFlag_TopTrim", (POLE_X + 0.230, POLE_Y - 0.033, FLAG_Z + 0.148),
        (0.45, 0.040, 0.032), "gold", yaw=0.13, bevel=0.011,
    )
    T.add_sphere(
        "UpgradeFlag_Emblem", 0.075, (POLE_X + 0.235, POLE_Y - 0.047, FLAG_Z + 0.020),
        "gold", segments=20, rings=10, scale=(1.0, 0.38, 1.0),
    )
    T.add_sphere(
        "UpgradeFlag_EmblemInset", 0.044, (POLE_X + 0.238, POLE_Y - 0.062, FLAG_Z + 0.020),
        "blue_glaze", segments=16, rings=8, scale=(1.0, 0.32, 1.0),
    )


# ---------------------------------------------------------------------------
# Шаг 2: настил, заклёпки колёс, лафета, ствола и бочки
# ---------------------------------------------------------------------------

def build_details():
    # --- Доски поворотного настила ---
    plank_proto = T.finalize_proto(
        T.add_box("CannonDeckPlankProto", (0.0, 0.0, 0.0), (0.94, 0.047, 0.013), "oak", bevel=0.006),
        "PROTO_CannonDeckPlank",
    )
    for index, offset in enumerate((-0.34, -0.17, 0.0, 0.17, 0.34)):
        position = Vector((GUN_XY.x, GUN_XY.y, TURNTABLE_TOP + 0.008)) + N * offset
        T.spawn_instance(
            plank_proto, "CannonDeckPlank",
            Matrix.Translation(position) @ Matrix.Rotation(math.pi * 0.25, 4, "Z"),
        )

    # --- Заклёпки по ободу колёс ---
    rim_bolt_proto = T.finalize_proto(
        T.add_sphere(
            "CannonRimBoltProto", 0.5, (0.0, 0.0, 0.0),
            "gold" if UPGRADE else "copper", segments=12, rings=6,
        ),
        "PROTO_CannonRimBolt",
    )
    for label, sign in (("Near", 1.0), ("Far", -1.0)):
        center = Vector((GUN_XY.x, GUN_XY.y, 0.0)) - G * 0.095 + N * sign * 0.405
        center.z = WHEEL_Z
        for index in range(12):
            angle = 2.0 * math.pi * index / 12.0
            direction = G * math.cos(angle) + Vector((0.0, 0.0, 1.0)) * math.sin(angle)
            position = center + direction * (WHEEL_RADIUS - 0.002) + N * sign * 0.044
            T.spawn_instance(
                rim_bolt_proto, "CannonRimBolt",
                Matrix.Translation(position) @ Matrix.Diagonal((0.052, 0.052, 0.052, 1.0)),
            )

    # --- Золотые заклёпки на лафете ---
    cheek_stud_proto = T.finalize_proto(
        T.add_sphere("CannonCheekStudProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=12, rings=6),
        "PROTO_CannonCheekStud",
    )
    for sign in (1.0, -1.0):
        center = Vector((GUN_XY.x, GUN_XY.y, 0.0)) - G * 0.095 + N * sign * 0.185
        for offset in (-0.25, 0.0, 0.25):
            position = center + G * offset + Vector((0.0, 0.0, TURNTABLE_TOP + 0.328))
            T.spawn_instance(
                cheek_stud_proto, "CannonCheekStud",
                Matrix.Translation(position) @ Matrix.Diagonal((0.045, 0.045, 0.035, 1.0)),
            )

    # --- Заклёпки на двух основных поясах ствола ---
    band_bolt_proto = T.finalize_proto(
        T.add_sphere("CannonBandBoltProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=10, rings=6),
        "PROTO_CannonBandBolt",
    )
    for band_index in ((0, len(band_specs) - 2) if UPGRADE else (0, len(band_specs) - 2)):
        t, major_radius, minor_radius, material = band_specs[band_index]
        center = pivot + barrel_axis * (t * barrel_length)
        u_axis = N.normalized()
        v_axis = barrel_axis.cross(u_axis).normalized()
        bolt_radius = major_radius * radius_scale + minor_radius * 0.72
        for index in range(10):
            angle = 2.0 * math.pi * index / 10.0 + 0.15
            direction = u_axis * math.cos(angle) + v_axis * math.sin(angle)
            position = center + direction * bolt_radius
            T.spawn_instance(
                band_bolt_proto, "CannonBandBolt",
                Matrix.Translation(position) @ Matrix.Diagonal((0.040, 0.040, 0.040, 1.0)),
            )

    # --- Обручи и заклёпки пороховой бочки ---
    keg_stud_proto = T.finalize_proto(
        T.add_sphere("CannonKegStudProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=10, rings=6),
        "PROTO_CannonKegStud",
    )
    keg_center = Vector((0.565, -0.510, 0.0))
    for z_level in (PLINTH_TOP + 0.052, PLINTH_TOP + 0.238):
        for index in range(10):
            angle = 2.0 * math.pi * index / 10.0
            radius = 0.126
            position = Vector((keg_center.x + math.cos(angle) * radius, keg_center.y + math.sin(angle) * radius, z_level))
            T.spawn_instance(
                keg_stud_proto, "CannonKegStud",
                Matrix.Translation(position) @ Matrix.Diagonal((0.032, 0.032, 0.032, 1.0)),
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
        target_z=0.80 if not UPGRADE else 0.90,
        interior_lights=[
            {
                "position": (0.30, -0.95, 1.30),
                "target": (0.08, 0.08, 0.82),
                "energy": 10.0,
                "color": "#FFD0A0",
                "size": 0.65,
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
if bounds_max.x > FOOTPRINT_HALF + 1e-4 or bounds_max.y > FOOTPRINT_HALF + 1e-4:
    extremes = []
    for candidate in collection.all_objects:
        if candidate.type not in {"MESH", "CURVE", "FONT"}:
            continue
        points = [candidate.matrix_world @ Vector(corner) for corner in candidate.bound_box]
        extremes.append((max(max(p.x, p.y) for p in points), candidate.name))
    print("EXTREMES", sorted(extremes, reverse=True)[:8])
if (
    bounds_min.x < -FOOTPRINT_HALF - 1e-4 or bounds_min.y < -FOOTPRINT_HALF - 1e-4
    or bounds_max.x > FOOTPRINT_HALF + 1e-4 or bounds_max.y > FOOTPRINT_HALF + 1e-4
):
    raise RuntimeError("Пушка вышла за игровой след 2 x 2: %s .. %s" % (bounds_min, bounds_max))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли: %.5f" % bounds_min.z)

OUT_DIR = HERE / "cannon_upgrade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
stage_files = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
}
stem = "cannon_l%d_%s" % (LEVEL, stage_files[STAGE])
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
