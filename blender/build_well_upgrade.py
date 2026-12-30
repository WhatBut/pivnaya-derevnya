"""Скважины-фонтаны Мельника и Бадлайта в стиле новой «Пивной деревни».

Параметры: --resource melnik|badlight, --tier 1|2,
--stage blocking|instances|pbr|lighting.
Камера спрайтового пайплайна и след 2 x 2 сохраняются; основание — круг
радиусом 0,955 м на отметке z = 0.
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
    if TIER not in {1, 2}:
        raise SystemExit("Поддерживаются ступени 1 и 2")


parse_args()

scene, camera = T.open_template()
CAMERA_BEFORE = T.camera_signature(camera)
TITLE = "Melnik" if RESOURCE == "melnik" else "Badlight"
collection, root = T.begin_asset("%sWell_T%d" % (TITLE, TIER))

HONEY = RESOURCE == "melnik"
BIG = TIER == 2
ACCENT = "gold" if HONEY else "blue_glaze"
ACCENT_DARK = "gold" if HONEY else "blue_paint"
WATER = "water_honey" if HONEY else "water_blue"
FOAM = "foam" if HONEY else "foam_blue"
CRYSTAL = "glass" if HONEY else "glass_blue"

FOOTPRINT_HALF = 1.0
BASE_TOP = 0.225
BASIN_TOP = 0.720 if BIG else 0.640
WATER_Z = BASIN_TOP - 0.072
R_OUT = 0.815 if BIG else 0.750
R_RIM = 0.875 if BIG else 0.810
R_IN = 0.725 if BIG else 0.665
UPPER_R = 0.400 if BIG else 0.335
COL_BOTTOM = WATER_Z - 0.155
COL_TOP = 1.280 if BIG else 1.080
BOWL_Z = COL_TOP - 0.068
BOWL_H = 0.240 if BIG else 0.215
BOWL_TOP = BOWL_Z + BOWL_H

# ---------------------------------------------------------------------------
# Ступенчатое круглое основание
# ---------------------------------------------------------------------------

T.add_cylinder(
    "Base_Lower", 0.955, 0.100, (0.0, 0.0, 0.050), "trim", segments=48, bevel=0.024,
)
T.add_cylinder(
    "Base_Middle", 0.890, 0.070, (0.0, 0.0, 0.135), "stone", segments=48, bevel=0.018,
)
T.add_cylinder(
    "Base_Upper", 0.815, 0.055, (0.0, 0.0, 0.1975), "trim", segments=48, bevel=0.016,
)
T.add_torus_horizontal(
    "Base_Inlay", (0.0, 0.0, 0.102), 0.865, 0.014, "gold" if HONEY else "blue_glaze",
    major_segments=48, minor_segments=8,
)
T.add_torus_horizontal(
    "Base_UpperBead", (0.0, 0.0, BASE_TOP - 0.006), 0.810, 0.015, "gold",
    major_segments=48, minor_segments=8,
)

# ---------------------------------------------------------------------------
# Чаша бассейна: цельная оболочка с толстым бортиком
# ---------------------------------------------------------------------------

basin_rings = [
    (BASE_TOP - 0.012, 0.0),
    (BASE_TOP - 0.010, R_OUT - 0.150),
    (BASE_TOP + 0.045, R_OUT),
    (BASIN_TOP - 0.165, R_OUT),
    (BASIN_TOP - 0.060, R_OUT + 0.010),
    (BASIN_TOP - 0.010, R_RIM),
    (BASIN_TOP + 0.012, R_RIM - 0.025),
    (BASIN_TOP + 0.008, R_IN + 0.060),
    (BASIN_TOP - 0.040, R_IN),
    (WATER_Z - 0.135, R_IN),
    (WATER_Z - 0.170, 0.0),
]
T.add_lathe_vertical("Basin", (0.0, 0.0), basin_rings, "trim", segments=48, bevel=0.006)
T.add_torus_horizontal(
    "Basin_RimBead", (0.0, 0.0, BASIN_TOP + 0.021), R_RIM - 0.060, 0.028,
    ACCENT, major_segments=48, minor_segments=10,
)
T.add_torus_horizontal(
    "Basin_OuterBand", (0.0, 0.0, BASE_TOP + 0.200), R_OUT + 0.014, 0.024,
    ACCENT_DARK, major_segments=48, minor_segments=8,
)
T.add_torus_horizontal(
    "Basin_LowerBand", (0.0, 0.0, BASE_TOP + 0.070), R_OUT - 0.075, 0.018,
    "gold", major_segments=48, minor_segments=8,
)
T.add_cylinder(
    "Basin_Water", R_IN - 0.004, 0.026, (0.0, 0.0, WATER_Z), WATER,
    segments=48, bevel=0.003, smooth=True,
)
T.add_torus_horizontal(
    "Water_Ripple_A", (0.08, -0.06, WATER_Z + 0.018), R_IN * 0.52, 0.009,
    FOAM, major_segments=40, minor_segments=6,
)
T.add_torus_horizontal(
    "Water_Ripple_B", (-0.10, 0.07, WATER_Z + 0.018), R_IN * 0.28, 0.007,
    FOAM, major_segments=32, minor_segments=6,
)

# ---------------------------------------------------------------------------
# Колонна, верхняя чаша и навершие
# ---------------------------------------------------------------------------

column_rings = [
    (COL_BOTTOM, 0.0),
    (COL_BOTTOM, 0.230),
    (COL_BOTTOM + 0.045, 0.220),
    (COL_BOTTOM + 0.105, 0.155),
    (COL_BOTTOM + 0.190, 0.130),
    (COL_TOP - 0.240, 0.112),
    (COL_TOP - 0.170, 0.170),
    (COL_TOP - 0.110, 0.186),
    (COL_TOP - 0.055, 0.132),
    (COL_TOP, 0.0),
]
T.add_lathe_vertical("Column", (0.0, 0.0), column_rings, "trim", segments=36, bevel=0.004)
T.add_torus_horizontal(
    "Column_BandLow", (0.0, 0.0, COL_BOTTOM + 0.245), 0.140, 0.024, ACCENT,
    major_segments=36, minor_segments=8,
)
T.add_torus_horizontal(
    "Column_BandHigh", (0.0, 0.0, COL_TOP - 0.310), 0.126, 0.022, ACCENT_DARK,
    major_segments=36, minor_segments=8,
)

bowl_rings = [
    (BOWL_Z, 0.0),
    (BOWL_Z, 0.095),
    (BOWL_Z + 0.035, 0.155),
    (BOWL_Z + BOWL_H * 0.50, UPPER_R - 0.075),
    (BOWL_Z + BOWL_H * 0.82, UPPER_R - 0.010),
    (BOWL_Z + BOWL_H * 0.97, UPPER_R),
    (BOWL_TOP + 0.010, UPPER_R - 0.032),
    (BOWL_TOP - 0.012, UPPER_R - 0.086),
    (BOWL_Z + 0.085, 0.120),
    (BOWL_Z + 0.065, 0.0),
]
T.add_lathe_vertical("UpperBowl", (0.0, 0.0), bowl_rings, "trim", segments=36, bevel=0.005)
T.add_cylinder(
    "UpperBowl_Water", UPPER_R - 0.092, 0.024, (0.0, 0.0, BOWL_TOP - 0.010), WATER,
    segments=36, bevel=0.003,
)
T.add_torus_horizontal(
    "UpperBowl_Rim", (0.0, 0.0, BOWL_TOP + 0.013), UPPER_R - 0.050, 0.022, ACCENT,
    major_segments=36, minor_segments=8,
)

# Навершие первой ступени — золотая сфера со шпилем; второй — малая чаша и кристалл.
T.add_cylinder(
    "Finial_Stem", 0.038, 0.150, (0.0, 0.0, BOWL_TOP + 0.065), "gold", segments=16,
)
T.add_torus_horizontal(
    "Finial_Collar", (0.0, 0.0, BOWL_TOP + 0.025), 0.085, 0.024, "gold",
    major_segments=28, minor_segments=8,
)
T.add_sphere(
    "Finial_Ball", 0.108, (0.0, 0.0, BOWL_TOP + 0.195), "gold",
    segments=24, rings=12, scale=(1.0, 1.0, 1.08),
)
T.add_torus_horizontal(
    "Finial_Band", (0.0, 0.0, BOWL_TOP + 0.195), 0.112, 0.016, "gold",
    major_segments=28, minor_segments=8,
)
if BIG:
    CUP_Z = BOWL_TOP + 0.300
    CUP_TOP = CUP_Z + 0.115
    T.add_lathe_vertical(
        "TopCup", (0.0, 0.0),
        [
            (CUP_Z, 0.0), (CUP_Z, 0.090), (CUP_Z + 0.035, 0.135),
            (CUP_TOP - 0.010, 0.155), (CUP_TOP + 0.008, 0.148),
            (CUP_TOP - 0.015, 0.115), (CUP_Z + 0.050, 0.065), (CUP_Z + 0.040, 0.0),
        ],
        "trim", segments=28, bevel=0.004,
    )
    T.add_cylinder(
        "TopCup_Water", 0.125, 0.020, (0.0, 0.0, CUP_TOP - 0.004), WATER,
        segments=28, bevel=0.002,
    )
    T.add_torus_horizontal(
        "TopCup_Rim", (0.0, 0.0, CUP_TOP + 0.010), 0.130, 0.018, "gold",
        major_segments=28, minor_segments=8,
    )
    T.add_cylinder(
        "TopCrystal_Neck", 0.026, 0.085, (0.0, 0.0, CUP_TOP + 0.075), "gold",
        segments=14,
    )
    T.add_sphere(
        "TopCrystal", 0.082, (0.0, 0.0, CUP_TOP + 0.230), CRYSTAL,
        segments=20, rings=12, scale=(0.84, 0.84, 1.30),
    )
    T.add_cylinder(
        "TopCrystal_Cap", 0.022, 0.045, (0.0, 0.0, CUP_TOP + 0.328), "gold",
        segments=12, bevel=0.005,
    )
    T.add_sphere(
        "TopCrystal_Tip", 0.028, (0.0, 0.0, CUP_TOP + 0.365), "gold", segments=14, rings=8,
    )
    # Четыре столбика с золотыми шарами по бортику нижней чаши.
    for index, angle in enumerate((0.68, 2.15, 3.63, 5.08)):
        px = math.cos(angle) * (R_RIM - 0.105)
        py = math.sin(angle) * (R_RIM - 0.105)
        T.add_cylinder(
            "RimPost_%d" % index, 0.036, 0.165, (px, py, BASIN_TOP + 0.085), ACCENT_DARK,
            segments=12, bevel=0.008,
        )
        T.add_cylinder(
            "RimPost_Collar_%d" % index, 0.046, 0.022, (px, py, BASIN_TOP + 0.171), "gold",
            segments=12, bevel=0.005,
        )
        T.add_sphere(
            "RimPost_Ball_%d" % index, 0.060, (px, py, BASIN_TOP + 0.218), "gold",
            segments=18, rings=9,
        )
else:
    T.add_cylinder(
        "Finial_Spire", 0.016, 0.135, (0.0, 0.0, BOWL_TOP + 0.355), "gold", segments=12,
    )
    T.add_sphere(
        "Finial_Tip", 0.030, (0.0, 0.0, BOWL_TOP + 0.425), "gold", segments=16, rings=8,
    )


# ---------------------------------------------------------------------------
# Шаг 2: инстансы — рельефы чаши, пузырьки пены, каннелюры и капли
# ---------------------------------------------------------------------------

def build_details():
    # --- Медальоны/каменья на внешней стенке чаши ---
    boss_material = "gold" if HONEY else "blue_glaze"
    boss_proto = T.finalize_proto(
        T.add_sphere("WellBossProto", 0.5, (0.0, 0.0, 0.0), boss_material, segments=14, rings=8),
        "PROTO_WellBoss",
    )
    for index in range(12):
        angle = 2.0 * math.pi * index / 12.0 + 0.12
        radius = R_OUT + 0.012
        center = Vector((math.cos(angle) * radius, math.sin(angle) * radius, BASE_TOP + 0.285))
        T.spawn_instance(
            boss_proto, "WellBoss",
            Matrix.Translation(center)
            @ Matrix.Rotation(angle, 4, "Z")
            @ Matrix.Diagonal((0.090, 0.062, 0.100, 1.0)),
        )
    if BIG:
        gem_proto = T.finalize_proto(
            T.add_sphere(
                "WellGemProto", 0.5, (0.0, 0.0, 0.0),
                CRYSTAL if not HONEY else "gold", segments=14, rings=8,
            ),
            "PROTO_WellGem",
        )
        for index in range(8):
            angle = 2.0 * math.pi * index / 8.0 + 0.32
            radius = R_OUT + 0.020
            z = BASIN_TOP - 0.075
            center = Vector((math.cos(angle) * radius, math.sin(angle) * radius, z))
            T.spawn_instance(
                gem_proto, "WellGem",
                Matrix.Translation(center)
                @ Matrix.Rotation(angle, 4, "Z")
                @ Matrix.Diagonal((0.080, 0.070, 0.060, 1.0)),
            )

    # --- Каннелюры центральной колонны ---
    flute_top = COL_TOP - 0.325
    flute_bottom = COL_BOTTOM + 0.205
    flute_height = flute_top - flute_bottom
    flute_proto = T.finalize_proto(
        T.add_cylinder(
            "WellFluteProto", 0.014, flute_height, (0.0, 0.0, 0.0), "trim",
            segments=8, bevel=0.003,
        ),
        "PROTO_WellFlute",
    )
    flute_radius = 0.136
    for index in range(14):
        angle = 2.0 * math.pi * index / 14.0 + 0.1
        matrix = (
            Matrix.Translation((math.cos(angle) * flute_radius, math.sin(angle) * flute_radius, (flute_top + flute_bottom) * 0.5))
            @ Matrix.Rotation(angle, 4, "Z")
        )
        T.spawn_instance(flute_proto, "WellFlute", matrix)

    # --- Пена и пузырьки на нижней и верхней воде ---
    foam_proto = T.finalize_proto(
        T.add_sphere("WellFoamProto", 0.5, (0.0, 0.0, 0.0), FOAM, segments=14, rings=8),
        "PROTO_WellFoam",
    )
    foam_positions = [
        (0.38, -0.18, 0.062), (-0.20, 0.34, 0.052), (0.12, -0.45, 0.048),
        (-0.40, -0.14, 0.045), (0.44, 0.15, 0.050), (-0.08, 0.48, 0.042),
        (0.25, 0.37, 0.040), (-0.32, -0.33, 0.052), (0.06, 0.25, 0.036),
        (-0.48, 0.08, 0.040),
    ]
    for index, (dx, dy, diameter) in enumerate(foam_positions):
        if math.hypot(dx, dy) < R_IN - 0.08:
            T.spawn_instance(
                foam_proto, "WellFoamBubble",
                Matrix.Translation((dx, dy, WATER_Z + 0.020 + diameter * 0.20))
                @ Matrix.Diagonal((diameter, diameter * 0.92, diameter * 0.58, 1.0)),
            )
    upper_spots = [(-0.18, -0.10, 0.070), (0.13, -0.16, 0.060), (0.20, 0.10, 0.055), (-0.04, 0.20, 0.052)]
    for (dx, dy, diameter) in upper_spots:
        T.spawn_instance(
            foam_proto, "WellFoamBubble",
            Matrix.Translation((dx, dy, BOWL_TOP - 0.002 + diameter * 0.18))
            @ Matrix.Diagonal((diameter, diameter * 0.92, diameter * 0.72, 1.0)),
        )

    # --- Брызги и капли над нижней чашей ---
    drop_proto = T.finalize_proto(
        T.add_sphere(
            "WellDropProto", 0.5, (0.0, 0.0, 0.0),
            "glass" if HONEY else "glass_blue", segments=12, rings=7,
        ),
        "PROTO_WellDrop",
    )
    drop_positions = [
        (0.30, -0.27, WATER_Z + 0.14, 0.026),
        (-0.36, 0.12, WATER_Z + 0.10, 0.022),
        (0.16, 0.33, WATER_Z + 0.17, 0.020),
        (-0.12, -0.38, WATER_Z + 0.11, 0.024),
        (0.42, 0.05, WATER_Z + 0.09, 0.018),
    ]
    for (dx, dy, dz, diameter) in drop_positions:
        T.spawn_instance(
            drop_proto, "WellDrop",
            Matrix.Translation((dx, dy, dz))
            @ Matrix.Diagonal((diameter, diameter, diameter * 1.55, 1.0)),
        )

    # --- Лёгкие золотые искры-блики на воде Мельника или кристаллики Бадлайта ---
    sparkle_proto = T.finalize_proto(
        T.add_sphere(
            "WellSparkProto", 0.5, (0.0, 0.0, 0.0), "gold" if HONEY else "foam_blue",
            segments=10, rings=6,
        ),
        "PROTO_WellSpark",
    )
    sparkle_spots = [
        (R_IN * 0.70, -0.12, WATER_Z + 0.030, 0.032),
        (-R_IN * 0.40, R_IN * 0.55, WATER_Z + 0.028, 0.026),
        (R_IN * 0.25, R_IN * 0.70, WATER_Z + 0.026, 0.022),
        (-R_IN * 0.68, -R_IN * 0.35, WATER_Z + 0.028, 0.024),
    ]
    for (dx, dy, dz, size) in sparkle_spots:
        T.spawn_instance(
            sparkle_proto, "WellSpark",
            Matrix.Translation((dx, dy, dz)) @ Matrix.Diagonal((size, size, size * 0.45, 1.0)),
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
        target_z=0.95 if not BIG else 1.15,
        interior_lights=[
            {
                "position": (0.10, -0.28, 1.18 if not BIG else 1.45),
                "target": (0.0, 0.0, BOWL_TOP),
                "energy": 7.0,
                "color": "#FFC07A" if HONEY else "#8BC8FF",
                "size": 0.70,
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
if bounds_min.z < -1e-4:
    print("LOWEST_Z_DEBUG", bounds_min.z)
if (
    bounds_min.x < -FOOTPRINT_HALF - 1e-4 or bounds_min.y < -FOOTPRINT_HALF - 1e-4
    or bounds_max.x > FOOTPRINT_HALF + 1e-4 or bounds_max.y > FOOTPRINT_HALF + 1e-4
):
    raise RuntimeError("Скважина вышла за игровой след 2 x 2: %s .. %s" % (bounds_min, bounds_max))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли: %.5f" % bounds_min.z)

OUT_DIR = HERE / "well_upgrade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
stage_files = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
}
stem = "%s_well_t%d_%s" % (RESOURCE, TIER, stage_files[STAGE])
blend_path = OUT_DIR / (stem + ".blend")
render_path = OUT_DIR / (stem + ".png")
scene.render.filepath = str(render_path)

root["stage"] = STAGE
root["tier"] = TIER
root["resource"] = RESOURCE
root["footprint_cells"] = (2, 2)
root["base_m"] = (1.91, 1.91)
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
