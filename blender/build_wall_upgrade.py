"""Жёлтая и синяя стены в стиле новой «Пивной деревни».

Параметры: --type yellow|blue, --stage blocking|instances|pbr|lighting.
Игровой след 1 x 1 и камера спрайтов сохраняются; основание 0,985 x 0,985 м.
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
WALL_TYPE = "yellow"
RES = 1024
SAMPLES = 64


def parse_args():
    global STAGE, WALL_TYPE, RES, SAMPLES
    argv = sys.argv
    argv = argv[argv.index("--") + 1:] if "--" in argv else []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--stage":
            STAGE = value
        elif key == "--type":
            WALL_TYPE = value
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        index += 2
    if STAGE not in {"blocking", "instances", "pbr", "lighting"}:
        raise SystemExit("Неизвестный этап: %s" % STAGE)
    if WALL_TYPE not in {"yellow", "blue"}:
        raise SystemExit("Тип стены: yellow или blue")


parse_args()

scene, camera = T.open_template()
CAMERA_BEFORE = T.camera_signature(camera)
TITLE = "Wall_Yellow" if WALL_TYPE == "yellow" else "Wall_Blue"
collection, root = T.begin_asset(TITLE)

UPGRADE = WALL_TYPE == "blue"
FOOTPRINT_HALF = 0.50
COPING_Z = 0.885 if UPGRADE else 0.705
COPING_TOP = COPING_Z + 0.055
# Визуальный след стены — 40% клетки (0,40 x 0,40 м), а не вся клетка.
# Логическая клетка размещения при этом остаётся 1 x 1.
VISUAL_FOOTPRINT_M = 0.40
VISUAL_X_SCALE = VISUAL_FOOTPRINT_M / 0.99
VISUAL_Z_SCALE = 0.80

T.add_box(
    "Wall_Plinth_Lower", (0.0, 0.0, 0.080 if UPGRADE else 0.060),
    (0.985, 0.985, 0.160 if UPGRADE else 0.120), "stone" if UPGRADE else "trim", bevel=0.026,
)
T.add_box(
    "Wall_Plinth_Upper", (0.0, 0.0, 0.160 if UPGRADE else 0.1475),
    (0.930, 0.930, 0.050), "trim", bevel=0.018,
)

if UPGRADE:
    T.add_box("Wall_BodyStone", (0.0, 0.0, 0.330), (0.900, 0.900, 0.340), "stone", bevel=0.030)
    T.add_box("Wall_BodyBlue", (0.0, 0.0, 0.650), (0.880, 0.880, 0.340), "blue_glaze", bevel=0.030)
    T.add_box("Wall_GoldBeltLow", (0.0, 0.0, 0.500), (0.925, 0.925, 0.045), "gold", bevel=0.016)
    T.add_box("Wall_GoldBeltHigh", (0.0, 0.0, 0.822), (0.925, 0.925, 0.045), "gold", bevel=0.016)
    T.add_box("Wall_Coping", (0.0, 0.0, COPING_Z), (0.990, 0.990, 0.110), "trim", bevel=0.030)
    T.add_box("Wall_CopingInset", (0.0, 0.0, COPING_TOP + 0.015), (0.655, 0.655, 0.035), "blue_glaze", bevel=0.014)
    # Золотая оправа и голубой ромб на южном фасаде.
    T.add_cylinder(
        "Wall_DiamondGold", 0.165, 0.030, (0.0, -0.462, 0.650), "gold", segments=4,
        smooth=False, bevel=0.012, rotation=(math.pi * 0.5, 0.0, 0.0),
    )
    T.add_cylinder(
        "Wall_DiamondBlue", 0.105, 0.026, (0.0, -0.480, 0.650), "glass_blue", segments=4,
        smooth=False, bevel=0.010, rotation=(math.pi * 0.5, 0.0, 0.0),
    )
    # Навершие-кристалл на верхней площадке.
    T.add_cylinder("Wall_CrestBase", 0.155, 0.060, (0.0, 0.0, COPING_TOP + 0.036), "gold", segments=24, bevel=0.014)
    T.add_torus_horizontal(
        "Wall_CrestRing", (0.0, 0.0, COPING_TOP + 0.075), 0.130, 0.025, "gold",
        major_segments=28, minor_segments=8,
    )
    T.add_sphere(
        "Wall_CrestCrystal", 0.115, (0.0, 0.0, COPING_TOP + 0.190), "glass_blue",
        segments=22, rings=12, scale=(0.82, 0.82, 1.35),
    )
    T.add_sphere(
        "Wall_CrestTip", 0.045, (0.0, 0.0, COPING_TOP + 0.360), "gold", segments=18, rings=9,
    )
    T.add_cylinder(
        "Wall_CrestSpire", 0.010, 0.085, (0.0, 0.0, COPING_TOP + 0.425), "gold", segments=10,
    )
else:
    T.add_box("Wall_Body", (0.0, 0.0, 0.400), (0.880, 0.880, 0.480), "ochre", bevel=0.036)
    T.add_box("Wall_GoldBelt", (0.0, 0.0, 0.365), (0.892, 0.892, 0.040), "gold", bevel=0.014)
    T.add_box("Wall_Coping", (0.0, 0.0, COPING_Z), (0.990, 0.990, 0.110), "trim", bevel=0.030)
    T.add_box("Wall_CopingInset", (0.0, 0.0, COPING_TOP + 0.014), (0.635, 0.635, 0.032), "gold", bevel=0.014)
    T.add_cylinder(
        "Wall_DiamondRelief", 0.145, 0.030, (0.0, -0.452, 0.555), "trim", segments=4,
        smooth=False, bevel=0.012, rotation=(math.pi * 0.5, 0.0, 0.0),
    )
    T.add_cylinder(
        "Wall_DiamondCore", 0.068, 0.028, (0.0, -0.470, 0.555), "gold", segments=4,
        smooth=False, bevel=0.010, rotation=(math.pi * 0.5, 0.0, 0.0),
    )
    for label, sx in (("L", -1.0), ("R", 1.0)):
        T.add_sphere(
            "Wall_Stud_%s" % label, 0.052, (sx * 0.300, -0.448, 0.560), "gold",
            segments=18, rings=9, scale=(0.78, 0.45, 1.0),
        )


def build_details():
    # --- Мелкие золотые/каменные зубцы под карнизом по всем сторонам ---
    dentil_proto = T.finalize_proto(
        T.add_box(
            "WallDentilProto", (0.0, 0.0, 0.0), (0.052, 0.062, 0.060),
            "gold" if UPGRADE else "trim", bevel=0.010,
        ),
        "PROTO_WallDentil",
    )
    z_dentil = COPING_Z - 0.060
    cursor = -0.360
    while cursor <= 0.360 + 1e-5:
        for y_sign in (-1.0, 1.0):
            T.spawn_instance(
                dentil_proto, "WallDentil",
                Matrix.Translation((cursor, y_sign * 0.458, z_dentil)),
            )
        cursor += 0.120
    cursor = -0.360
    while cursor <= 0.360 + 1e-5:
        for x_sign in (-1.0, 1.0):
            T.spawn_instance(
                dentil_proto, "WallDentil",
                Matrix.Translation((x_sign * 0.458, cursor, z_dentil)) @ Matrix.Rotation(math.pi * 0.5, 4, "Z"),
            )
        cursor += 0.120

    # --- Золотые гвоздики/розетки на фасадах и углах ---
    stud_proto = T.finalize_proto(
        T.add_sphere("WallStudProto", 0.5, (0.0, 0.0, 0.0), "gold", segments=12, rings=6),
        "PROTO_WallStud",
    )
    panel_z = 0.680 if UPGRADE else 0.585
    for side, sign in (("Front", -1.0), ("Back", 1.0)):
        for x_pos in (-0.285, 0.285):
            y_pos = sign * 0.448
            T.spawn_instance(
                stud_proto, "WallPanelStud",
                Matrix.Translation((x_pos, y_pos, panel_z)) @ Matrix.Diagonal((0.085, 0.055, 0.085, 1.0)),
            )
    for side, sign in (("Right", 1.0), ("Left", -1.0)):
        for y_pos in (-0.285, 0.285):
            x_pos = sign * 0.448
            T.spawn_instance(
                stud_proto, "WallPanelStud",
                Matrix.Translation((x_pos, y_pos, panel_z)) @ Matrix.Diagonal((0.055, 0.085, 0.085, 1.0)),
            )
    if UPGRADE:
        for index in range(8):
            angle = 2.0 * math.pi * index / 8.0 + 0.2
            position = Vector((
                math.cos(angle) * 0.125, math.sin(angle) * 0.125, COPING_TOP + 0.072,
            ))
            T.spawn_instance(
                stud_proto, "WallCrestStud",
                Matrix.Translation(position) @ Matrix.Diagonal((0.040, 0.040, 0.050, 1.0)),
            )
        for z_level in (0.505, 0.818):
            for side in (-1.0, 1.0):
                for tangent in (-0.31, 0.0, 0.31):
                    T.spawn_instance(
                        stud_proto, "WallBeltStud",
                        Matrix.Translation((tangent, side * 0.462, z_level))
                        @ Matrix.Diagonal((0.038, 0.038, 0.038, 1.0)),
                    )


if STAGE != "blocking":
    build_details()
T.finish_prototypes()
if STAGE in {"pbr", "lighting"}:
    T.apply_pbr_materials()
if STAGE == "lighting":
    T.setup_golden_hour_lighting(
        target_z=0.50 if not UPGRADE else 0.72,
        interior_lights=[
            {
                "position": (0.16, -0.50, 1.10 if UPGRADE else 0.62),
                "target": (0.0, 0.0, 0.72 if UPGRADE else 0.44),
                "energy": 5.0 if UPGRADE else 3.5,
                "color": "#8BC8FF" if UPGRADE else "#FFC07A",
                "size": 0.40,
            },
        ],
    )

for obj in collection.objects:
    if obj is not root and obj.parent is None:
        obj.parent = root

# Масштабируем только визуальную модель: x/y до 40% клетки, высоту мягко
# поджимаем, чтобы стена не превращалась в тонкий обелиск.
root.scale = (VISUAL_X_SCALE, VISUAL_X_SCALE, VISUAL_Z_SCALE)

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
    raise RuntimeError("Стена вышла за игровой след 1 x 1: %s .. %s" % (bounds_min, bounds_max))
if (
    bounds_max.x - bounds_min.x > VISUAL_FOOTPRINT_M + 1e-4
    or bounds_max.y - bounds_min.y > VISUAL_FOOTPRINT_M + 1e-4
):
    raise RuntimeError("Визуальный след стены больше 40%% клетки: %s" % (bounds_max - bounds_min))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли: %.5f" % bounds_min.z)

OUT_DIR = HERE / "wall_upgrade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
stage_files = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
}
stem = "wall_%s_%s" % (WALL_TYPE, stage_files[STAGE])
blend_path = OUT_DIR / (stem + ".blend")
render_path = OUT_DIR / (stem + ".png")
scene.render.filepath = str(render_path)

root["stage"] = STAGE
root["wall_type"] = WALL_TYPE
root["footprint_cells"] = (1, 1)
root["base_m"] = (0.985, 0.985)
root["visual_footprint_m"] = (VISUAL_FOOTPRINT_M, VISUAL_FOOTPRINT_M)
root["visual_footprint_ratio"] = 0.40
root["visual_z_scale"] = VISUAL_Z_SCALE
root["camera_signature"] = str(CAMERA_AFTER)
root["measured_bounds_min"] = tuple(round(float(v), 5) for v in bounds_min)
root["measured_bounds_max"] = tuple(round(float(v), 5) for v in bounds_max)
root["geometry_count"] = geometry_count
root["instance_objects"] = len(T.STATE.get("spawned_instances", []))
root["prototype_objects"] = len(T.STATE["prototypes"].objects)

bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), check_existing=False)

print("STAGE", STAGE, "TYPE", WALL_TYPE)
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
