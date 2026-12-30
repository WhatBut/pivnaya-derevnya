"""Оформление поля вокруг деревни по мудборду hmelnye_polya_moodboard.pdf.

Сцена строит закатную фермерскую округу вокруг играбельного поля 70 x 70:
хмельники, виноградники, зерновые и лавандовые полосы, выгоны, деревянные
изгороди, ветряную мельницу, сторожевую башню, фермерские дома, деревья,
стога и полевые дороги. За дальними полями течёт река с каменными берегами и
каменным мостом, который выводит на кольцевую дорогу. Кадр — ортографическая
изометрия 2:1, совпадающая с игровой.

Пайплайн проходит все четыре этапа:
    blender --background --factory-startup --python blender/build_field_backdrop.py -- --stage blocking --res 2048 --samples 16
    blender --background --factory-startup --python blender/build_field_backdrop.py -- --stage instances --res 2048 --samples 16
    blender --background --factory-startup --python blender/build_field_backdrop.py -- --stage pbr --res 2048 --samples 16
    blender --background --factory-startup --python blender/build_field_backdrop.py -- --stage lighting --res 6144 --samples 24 --game-copy

Готовый финальный кадр копируется в assets/field/field_backdrop.png при
флаге --game-copy. Это фон, который лежит под игровым полем и закрывает
чёрные пустоты при отдалении и круговом обзоре камеры.
"""

import math
import random
import shutil
import sys
import time
from pathlib import Path

import bpy
from mathutils import Vector


HERE = Path(__file__).resolve().parent
WORKSPACE = HERE.parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import tuscan_kit as T  # noqa: E402


STAGE = "lighting"
RES = 2048
SAMPLES = 16
GAME_COPY = False

FIELD_RADIUS = 200.0
DETAIL_RADIUS = 187.0
GROUND_HALF = 330.0
CENTRAL_KEEP_HALF = 45.0
FENCE_HALF = 36.7
LANE_CENTER = 40.2
LANE_WIDTH = 3.9
## Река за дальней стороной деревни: полоса x + y = RIVER_SUM в плоских
## координатах. Она проходит поперёк кадра за кольцевой дорогой и полями;
## каменный мост стоит на оси x = y и выводит к кольцевой дороге.
RIVER_SUM = -100.0
RIVER_WIDTH = 20.0
RIVER_HALF = RIVER_WIDTH * 0.5
RIVER_BANK_WIDTH = 3.4
RIVER_BRIDGE_CENTER = (-50.0, -50.0)
RIVER_BRIDGE_LENGTH = 30.0
RIVER_BRIDGE_WIDTH = 7.0
## Площадка северного подхода к мосту: расчищается от полей и деревьев.
RIVER_APPROACH_CLEAR = (-77.0, -77.0, -50.0, -50.0)

CROP_TYPES = [
    "hop", "hop", "hop", "hop",
    "vineyard", "vineyard", "vineyard",
    "wheat", "wheat", "wheat",
    "lavender", "lavender",
    "pasture", "pasture", "pasture",
    "orchard", "orchard",
]

LANDMARKS = [
    {"kind": "windmill", "x": -86.0, "y": 54.0, "rx": 18.0, "ry": 18.0},
    {"kind": "tower", "x": 80.0, "y": -70.0, "rx": 16.0, "ry": 16.0},
    {"kind": "house", "x": -112.0, "y": -28.0, "rx": 20.0, "ry": 22.0, "variant": 0},
    {"kind": "house", "x": 48.0, "y": 96.0, "rx": 20.0, "ry": 18.0, "variant": 1},
    {"kind": "house", "x": -50.0, "y": -98.0, "rx": 20.0, "ry": 18.0, "variant": 2},
]

# Тёплая палитра фермерских угодий. Для этапов blocking/instances это
# глиняные ключи, а для pbr/lighting — готовые процедурные PBR-материалы.
FIELD_MATERIALS = {
    "field_grass": {
        "name": "BLK_FieldGrass_Clay", "clay": "#78954A", "roughness": 0.88,
        "colors": [(0.10, "#587A38"), (0.38, "#789845"), (0.68, "#93AC55"), (0.94, "#B1B966")],
        "noise_scale": 0.55, "bump_strength": 0.14, "bump_distance": 0.018, "bump_scale": 18.0,
    },
    "field_grass_warm": {
        "name": "BLK_FieldGrassWarm_Clay", "clay": "#969F52", "roughness": 0.88,
        "colors": [(0.12, "#747D3E"), (0.42, "#969D52"), (0.72, "#B4AA63"), (0.95, "#CCBA78")],
        "noise_scale": 0.43, "bump_strength": 0.11, "bump_distance": 0.016, "bump_scale": 15.0,
    },
    "field_soil": {
        "name": "BLK_FieldSoil_Clay", "clay": "#8A6742", "roughness": 0.90,
        "colors": [(0.12, "#604329"), (0.38, "#805B36"), (0.66, "#9C7445"), (0.92, "#B89159")],
        "noise_scale": 0.65, "bump_strength": 0.18, "bump_distance": 0.022, "bump_scale": 22.0,
    },
    "field_leaf": {
        "name": "BLK_FieldLeaf_Clay", "clay": "#4F7A35", "roughness": 0.82,
        "colors": [(0.12, "#315424"), (0.36, "#4C7632"), (0.64, "#6B9441"), (0.90, "#8EAF59")],
        "noise_scale": 1.1, "bump_strength": 0.20, "bump_distance": 0.024, "bump_scale": 28.0,
    },
    "field_leaf_light": {
        "name": "BLK_FieldLeafLight_Clay", "clay": "#84A84F", "roughness": 0.80,
        "colors": [(0.15, "#5E873B"), (0.42, "#81A44A"), (0.72, "#A2BD5D"), (0.95, "#C0D179")],
        "noise_scale": 1.4, "bump_strength": 0.18, "bump_distance": 0.020, "bump_scale": 32.0,
    },
    "field_wheat": {
        "name": "BLK_FieldWheat_Clay", "clay": "#C99A4A", "roughness": 0.82,
        "colors": [(0.12, "#98702B"), (0.36, "#BE8D37"), (0.64, "#D9A949"), (0.90, "#ECC768")],
        "noise_scale": 1.3, "bump_strength": 0.18, "bump_distance": 0.022, "bump_scale": 30.0,
    },
    "field_wheat_light": {
        "name": "BLK_FieldWheatLight_Clay", "clay": "#E0B65A", "roughness": 0.80,
        "colors": [(0.15, "#B98B39"), (0.45, "#DCAD4B"), (0.75, "#EED071"), (0.95, "#F7DF90")],
        "noise_scale": 1.8, "bump_strength": 0.16, "bump_distance": 0.018, "bump_scale": 36.0,
    },
    "field_lavender": {
        "name": "BLK_FieldLavender_Clay", "clay": "#8573B5", "roughness": 0.82,
        "colors": [(0.12, "#5E4C9D"), (0.4, "#7E6BB9"), (0.7, "#A08ECD"), (0.94, "#B9A8DE")],
        "noise_scale": 1.2, "bump_strength": 0.16, "bump_distance": 0.018, "bump_scale": 28.0,
    },
    "field_olive": {
        "name": "BLK_FieldOlive_Clay", "clay": "#839B69", "roughness": 0.84,
        "colors": [(0.14, "#637B50"), (0.42, "#81986A"), (0.72, "#9FB383"), (0.94, "#B9C69E")],
        "noise_scale": 0.95, "bump_strength": 0.18, "bump_distance": 0.022, "bump_scale": 24.0,
    },
    "field_water": {
        "name": "BLK_FieldWater_Clay", "clay": "#3F7C86", "roughness": 0.25,
        "colors": [(0.08, "#204E59"), (0.34, "#32727C"), (0.60, "#4F979A"), (0.82, "#86BEB2"), (0.97, "#D6E4CF")],
        "noise_scale": 0.36, "bump_strength": 0.24, "bump_distance": 0.03, "bump_scale": 9.0,
        "roughness_range": (0.13, 0.30),
    },
    "field_water_light": {
        "name": "BLK_FieldWaterLight_Clay", "clay": "#A8D4CE", "roughness": 0.22,
        "colors": [(0.15, "#79B4B0"), (0.45, "#A6D2C8"), (0.75, "#CBE4D8"), (0.95, "#F2F0DF")],
        "noise_scale": 0.9, "bump_strength": 0.08, "bump_distance": 0.012, "bump_scale": 12.0,
        "roughness_range": (0.10, 0.24),
    },
    "field_bank": {
        "name": "BLK_FieldBank_Clay", "clay": "#B39467", "roughness": 0.86,
        "colors": [(0.12, "#88683F"), (0.40, "#AC8A56"), (0.70, "#C7AA72"), (0.95, "#DDC38D")],
        "noise_scale": 0.8, "bump_strength": 0.20, "bump_distance": 0.025, "bump_scale": 26.0,
    },
    "field_stone": {
        "name": "BLK_FieldStone_Clay", "clay": "#B6A283", "roughness": 0.80,
        "colors": [(0.12, "#8D7A61"), (0.38, "#B09A7B"), (0.66, "#CBB694"), (0.94, "#E1D0B2")],
        "noise_scale": 1.4, "bump_strength": 0.22, "bump_distance": 0.03, "bump_scale": 34.0,
        "roughness_range": (0.62, 0.84),
    },
}

COL = None
ROOT = None
CAMERA = None
FIELD_RECTS = []
COUNTERS = {}


def parse_args():
    global STAGE, RES, SAMPLES, GAME_COPY
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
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
        elif key == "--game-copy":
            GAME_COPY = True
            index += 1
            continue
        index += 2
    if STAGE not in {"blocking", "instances", "pbr", "lighting"}:
        raise SystemExit("Неизвестный этап: %s" % STAGE)


def uid(prefix):
    COUNTERS[prefix] = int(COUNTERS.get(prefix, 0)) + 1
    return "%s_%04d" % (prefix, COUNTERS[prefix])


def install_field_materials():
    palette = T.STATE["palette"]
    for key, spec in FIELD_MATERIALS.items():
        if STAGE in {"pbr", "lighting"}:
            palette[key] = T.make_noise_pbr(
                spec["name"].replace("_Clay", "_PBR"),
                spec["colors"],
                noise_scale=spec["noise_scale"],
                noise_detail=6.0,
                distortion=0.32,
                roughness_range=spec.get("roughness_range", (0.74, 0.94)),
                bump_strength=spec["bump_strength"],
                bump_distance=spec["bump_distance"],
                bump_scale=spec["bump_scale"],
                bump_detail=3.0,
            )
        else:
            palette[key] = T._make_blocking_material(
                spec["name"], spec["clay"], spec["roughness"], 0.0,
            )


def root_empty(name, x, y, yaw=0.0, scale=1.0):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = "PLAIN_AXES"
    obj.empty_display_size = 0.4
    COL.objects.link(obj)
    obj.location = (x, y, 0.0)
    obj.rotation_euler = (0.0, 0.0, yaw)
    obj.scale = (scale, scale, scale)
    return obj


def local_boxes(name, parts, material, parent, bevel=0.0):
    obj = T.add_combined_boxes(name, parts, material, bevel=bevel)
    obj.parent = parent
    return obj


def configure_gpu(scene):
    scene.render.engine = "CYCLES"
    scene.cycles.samples = SAMPLES
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 5
    scene.cycles.diffuse_bounces = 3
    scene.cycles.glossy_bounces = 2
    scene.cycles.transmission_bounces = 2
    scene.cycles.transparent_max_bounces = 2
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        gpu_found = False
        for device in prefs.devices:
            device.use = device.type == "OPTIX"
            gpu_found = gpu_found or device.use
        scene.cycles.device = "GPU" if gpu_found else "CPU"
    except Exception as error:
        print("FIELD_GPU_FALLBACK", error)
        scene.cycles.device = "CPU"
    print("FIELD_RENDER_DEVICE", scene.cycles.device, "RES", RES, "SAMPLES", SAMPLES)


def configure_camera(scene):
    global CAMERA
    CAMERA = scene.camera
    azimuth = math.radians(45.0)
    elevation = math.radians(30.0)
    target = Vector((0.0, 0.0, 0.0))
    direction = Vector((
        math.cos(elevation) * math.cos(azimuth),
        math.cos(elevation) * math.sin(azimuth),
        math.sin(elevation),
    ))
    CAMERA.location = target + direction * 160.0
    T.look_at(CAMERA, target)
    CAMERA.data.type = "ORTHO"
    CAMERA.data.ortho_scale = FIELD_RADIUS * math.sqrt(2.0)
    CAMERA.data.clip_start = 0.1
    CAMERA.data.clip_end = 1000.0


def add_sun(name, energy, color, source, target, angle_deg=3.0):
    data = bpy.data.lights.new(name + "_data", "SUN")
    data.energy = energy
    data.color = color
    data.angle = math.radians(angle_deg)
    light = bpy.data.objects.new(name, data)
    COL.objects.link(light)
    light.location = source
    T.look_at(light, target)
    return light


def setup_lighting(scene):
    for light in [obj for obj in bpy.data.objects if obj.type == "LIGHT"]:
        bpy.data.objects.remove(light, do_unlink=True)
    scene.view_settings.view_transform = "AgX"
    try:
        scene.view_settings.look = "AgX - Medium High Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = 0.50 if STAGE == "lighting" else 0.28
    if STAGE == "lighting":
        world = bpy.data.worlds.new("Field_SunsetWorld")
        world.use_nodes = True
        background = next(node for node in world.node_tree.nodes if node.type == "BACKGROUND")
        background.inputs["Color"].default_value = (0.64, 0.42, 0.29, 1.0)
        background.inputs["Strength"].default_value = 0.78
        scene.world = world
        basis = CAMERA.matrix_world.to_quaternion()
        right = basis @ Vector((1.0, 0.0, 0.0))
        up = basis @ Vector((0.0, 1.0, 0.0))
        toward_camera = basis @ Vector((0.0, 0.0, 1.0))
        target = Vector((0.0, 0.0, 1.2))
        add_sun(
            "Field_SunsetKey", 5.0, (1.0, 0.64, 0.42),
            target + toward_camera * 140.0 - right * 105.0 + up * 95.0, target, 3.5,
        )
        add_sun(
            "Field_SkyFill", 0.62, (0.62, 0.76, 1.0),
            target + toward_camera * 70.0 + right * 130.0 + up * 35.0, target, 18.0,
        )
    else:
        world = bpy.data.worlds.new("Field_Studio_World")
        world.use_nodes = True
        background = next(node for node in world.node_tree.nodes if node.type == "BACKGROUND")
        background.inputs["Color"].default_value = (0.22, 0.24, 0.27, 1.0)
        background.inputs["Strength"].default_value = 0.65
        scene.world = world
        target = Vector((0.0, 0.0, 1.0))
        add_sun("Field_StudioKey", 3.2, (1.0, 0.93, 0.82), (-80.0, -35.0, 110.0), target, 10.0)
        add_sun("Field_StudioFill", 1.0, (0.72, 0.8, 1.0), (70.0, 60.0, 80.0), target, 20.0)


def add_ground():
    T.add_box(
        "Field_BackgroundGround",
        (0.0, 0.0, -0.26),
        (GROUND_HALF * 2.0, GROUND_HALF * 2.0, 0.52),
        "field_grass",
        bevel=0.0,
    )
    # Тёплые пятна выгона и пашни разбивают однотонный газон под полями.
    patches = [
        (-150.0, -155.0, 80.0, 60.0, "field_grass_warm"),
        (142.0, 130.0, 95.0, 70.0, "field_grass"),
        (155.0, -135.0, 70.0, 84.0, "field_grass_warm"),
        (-148.0, 142.0, 90.0, 62.0, "field_grass"),
    ]
    for index, (x, y, sx, sy, material) in enumerate(patches):
        T.add_box(
            "Field_GroundPatch_%02d" % index,
            (x, y, -0.04),
            (sx, sy, 0.08),
            material,
            bevel=0.0,
        )


def rect_inside_diamond(rect, radius):
    x0, y0, x1, y1 = rect
    return all(abs(x) + abs(y) <= radius for x in (x0, x1) for y in (y0, y1))


def rects_overlap(a, b):
    return not (a[2] <= b[0] or a[0] >= b[2] or a[3] <= b[1] or a[1] >= b[3])


def rect_hits_river(rect):
    """Прямоугольник задевает полосу реки вместе с берегами?"""
    low = rect[0] + rect[1]
    high = rect[2] + rect[3]
    margin = RIVER_HALF + RIVER_BANK_WIDTH
    return not (high < RIVER_SUM - margin or low > RIVER_SUM + margin)


def reserve_rects():
    reserved = [(-CENTRAL_KEEP_HALF, -CENTRAL_KEEP_HALF, CENTRAL_KEEP_HALF, CENTRAL_KEEP_HALF)]
    for item in LANDMARKS:
        reserved.append((
            item["x"] - item["rx"], item["y"] - item["ry"],
            item["x"] + item["rx"], item["y"] + item["ry"],
        ))
    reserved.append(RIVER_APPROACH_CLEAR)
    return reserved


def add_lane_ring():
    # Внутренняя кольцевая полевая дорога вокруг игрового поля.
    outer = LANE_CENTER + LANE_WIDTH * 0.5
    inner_x = LANE_CENTER - LANE_WIDTH * 0.5
    T.add_box(
        "Field_LaneNorth", (0.0, LANE_CENTER, 0.008),
        (outer * 2.0, LANE_WIDTH, 0.08), "field_soil", bevel=0.02,
    )
    T.add_box(
        "Field_LaneSouth", (0.0, -LANE_CENTER, 0.008),
        (outer * 2.0, LANE_WIDTH, 0.08), "field_soil", bevel=0.02,
    )
    T.add_box(
        "Field_LaneEast", (LANE_CENTER, 0.0, 0.010),
        (LANE_WIDTH, outer * 2.0, 0.08), "field_soil", bevel=0.02,
    )
    T.add_box(
        "Field_LaneWest", (-LANE_CENTER, 0.0, 0.010),
        (LANE_WIDTH, outer * 2.0, 0.08), "field_soil", bevel=0.02,
    )
    # Светлая каменная кромка делает дорогу читаемой в миниатюре.
    edge = 0.22
    for sign in (-1.0, 1.0):
        T.add_box(
            "Field_LaneEdgeN_%d" % int(sign),
            (0.0, sign * (outer - 0.05), 0.035),
            (outer * 2.0, edge, 0.07), "stone", bevel=0.02,
        )
        T.add_box(
            "Field_LaneEdgeE_%d" % int(sign),
            (sign * (outer - 0.05), 0.0, 0.037),
            (edge, outer * 2.0, 0.07), "stone", bevel=0.02,
        )
    return inner_x


def add_fence_ring():
    if STAGE == "blocking":
        return
    half = FENCE_HALF
    gate = 6.4
    spacing = 3.1
    height = 1.32
    parts = []
    # Северная и южная стороны.
    for y in (-half, half):
        for start, end in ((-half, -gate * 0.5), (gate * 0.5, half)):
            length = end - start
            if length < 2.0:
                continue
            center = (start + end) * 0.5
            parts.append(((center, y, 0.63), (length, 0.13, 0.13)))
            parts.append(((center, y, 1.06), (length, 0.12, 0.11)))
            count = max(2, int(length / spacing) + 1)
            for index in range(count):
                px = start + length * index / float(count - 1)
                parts.append(((px, y, height * 0.5), (0.16, 0.16, height)))
    # Восточная и западная стороны.
    for x in (-half, half):
        for start, end in ((-half, -gate * 0.5), (gate * 0.5, half)):
            length = end - start
            if length < 2.0:
                continue
            center = (start + end) * 0.5
            parts.append(((x, center, 0.63), (0.13, length, 0.13)))
            parts.append(((x, center, 1.06), (0.12, length, 0.11)))
            count = max(2, int(length / spacing) + 1)
            for index in range(count):
                py = start + length * index / float(count - 1)
                parts.append(((x, py, height * 0.5), (0.16, 0.16, height)))
    # Воротные столбы выше остальных.
    for x, y in (
        (-gate * 0.5, -half), (gate * 0.5, -half), (-gate * 0.5, half), (gate * 0.5, half),
        (-half, -gate * 0.5), (-half, gate * 0.5), (half, -gate * 0.5), (half, gate * 0.5),
    ):
        parts.append(((x, y, 0.88), (0.25, 0.25, 1.76)))
        parts.append(((x, y, 1.82), (0.40, 0.40, 0.16)))
    local_boxes("Field_FenceAroundVillage", parts, "oak", ROOT, bevel=0.04)


def add_river():
    """Река за деревней, каменные берега, мост и северный подход к нему."""
    # Корень реки: локальный +X идёт вдоль русла, локальный Y — поперёк.
    river_root = root_empty("Field_RiverRoot", 0.0, RIVER_SUM, math.radians(-45.0))
    T.add_box(
        "Field_RiverWater", (0.0, 0.0, 0.02),
        (700.0, RIVER_WIDTH, 0.08), "field_water", parent=river_root, bevel=0.0,
    )
    for label, sign in (("North", -1.0), ("South", 1.0)):
        bank_y = sign * (RIVER_HALF + RIVER_BANK_WIDTH * 0.5)
        T.add_box(
            "Field_RiverBank_" + label, (0.0, bank_y, 0.035),
            (700.0, RIVER_BANK_WIDTH, 0.13), "field_bank", parent=river_root, bevel=0.05,
        )

    # Каменный мост на оси x = y: локальный +X моста смотрит вдоль (1, 1).
    bridge_root = root_empty(
        "Field_RiverBridgeRoot", RIVER_BRIDGE_CENTER[0], RIVER_BRIDGE_CENTER[1],
        math.radians(45.0),
    )
    T.add_box(
        "Field_RiverBridgeDeck", (0.0, 0.0, 0.38),
        (RIVER_BRIDGE_LENGTH, RIVER_BRIDGE_WIDTH, 0.46), "field_stone",
        parent=bridge_root, bevel=0.10,
    )
    for index, side in enumerate((-1.0, 1.0)):
        rail_y = side * (RIVER_BRIDGE_WIDTH * 0.5 - 0.36)
        T.add_box(
            "Field_RiverBridgeRail_%d" % index, (0.0, rail_y, 0.92),
            (RIVER_BRIDGE_LENGTH - 0.8, 0.42, 0.62), "field_stone",
            parent=bridge_root, bevel=0.10,
        )
        for end in (-1.0, 1.0):
            local_x = end * (RIVER_BRIDGE_LENGTH * 0.5 - 0.7)
            T.add_box(
                "Field_RiverBridgePost_%d_%d" % (index, int(end)), (local_x, rail_y, 0.95),
                (0.78, 0.78, 1.15), "field_stone", parent=bridge_root, bevel=0.12,
            )
            if STAGE != "blocking":
                T.add_sphere(
                    "Field_RiverBridgeCap_%d_%d" % (index, int(end)), 0.48,
                    (local_x, rail_y, 1.55), "field_stone", segments=14, rings=8,
                    scale=(1.0, 1.0, 0.55), parent=bridge_root,
                )

    # Северный подход: локальный −X моста ведёт от реки в поля.
    T.add_box(
        "Field_RiverApproach", (-22.63, 0.0, 0.035),
        (16.0, 4.2, 0.08), "field_soil", parent=bridge_root, bevel=0.04,
    )

    if STAGE == "blocking":
        return
    # Блики течения и камни у берегов — только в инстансах и дальше.
    rng = random.Random(771)
    bridge_rel = Vector((
        RIVER_BRIDGE_CENTER[0], RIVER_BRIDGE_CENTER[1] - RIVER_SUM,
    ))
    bridge_local_x = bridge_rel.x * math.cos(math.radians(-45.0)) + bridge_rel.y * math.sin(math.radians(-45.0))
    glints = 0
    for index in range(34):
        local_x = rng.uniform(-150.0, 150.0)
        local_y = rng.uniform(-RIVER_HALF + 2.0, RIVER_HALF - 2.0)
        if abs(local_x - bridge_local_x) < 20.0:
            continue
        T.add_box(
            "Field_RiverGlint_%02d" % index, (local_x, local_y, 0.072),
            (rng.uniform(5.0, 15.0), rng.uniform(0.22, 0.48), 0.02),
            "field_water_light", parent=river_root, bevel=0.0,
        )
        glints += 1
    stone_index = 0
    for side in (-1.0, 1.0):
        bank_y = side * (RIVER_HALF + RIVER_BANK_WIDTH * 0.35)
        for local_x in range(-150, 151, 17):
            if abs(local_x) < 10 or abs(float(local_x) - bridge_local_x) < 9.0:
                continue
            T.add_sphere(
                "Field_RiverStone_%02d" % stone_index, rng.uniform(0.24, 0.52),
                (float(local_x) + rng.uniform(-1.0, 1.0), bank_y + rng.uniform(-0.6, 0.6), 0.14),
                "field_stone", segments=12, rings=7,
                scale=(1.0, rng.uniform(0.8, 1.25), rng.uniform(0.45, 0.7)),
                parent=river_root,
            )
            stone_index += 1
    print("FIELD_RIVER_GLINTS", glints, "STONES", stone_index)


def add_row_parts(rect, along_x, spacing, strips, material, object_name, bevel=0.035, inset=0.65):
    x0, y0, x1, y1 = rect
    if along_x:
        long_min, long_max = x0 + inset, x1 - inset
        span_min, span_max = y0 + inset, y1 - inset
    else:
        long_min, long_max = y0 + inset, y1 - inset
        span_min, span_max = x0 + inset, x1 - inset
    long_len = long_max - long_min
    span = span_max - span_min
    if long_len <= 0.5 or span <= 0.5:
        return
    parts = []
    count = max(1, int(span / spacing))
    along_center = (long_min + long_max) * 0.5
    for index in range(count):
        position = span_min + span * (index + 0.5) / float(count)
        for width, height, z_center in strips:
            if along_x:
                center = (along_center, position, z_center)
                dims = (long_len, width, height)
            else:
                center = (position, along_center, z_center)
                dims = (width, long_len, height)
            parts.append((center, dims))
    if parts:
        local_boxes(object_name, parts, material, ROOT, bevel=bevel)


def add_plot_fence(rect, along_x, trim_at_gaps=True):
    if STAGE == "blocking":
        return
    x0, y0, x1, y1 = rect
    parts = []
    for x in (x0, x1):
        length = y1 - y0
        for z in (0.48, 0.82):
            parts.append(((x, (y0 + y1) * 0.5, z), (0.10, length, 0.10)))
        count = max(2, int(length / 2.8) + 1)
        for index in range(count):
            y = y0 + length * index / float(count - 1)
            parts.append(((x, y, 0.58), (0.14, 0.14, 1.16)))
    for y in (y0, y1):
        length = x1 - x0
        for z in (0.48, 0.82):
            parts.append((((x0 + x1) * 0.5, y, z), (length, 0.10, 0.10)))
        count = max(2, int(length / 2.8) + 1)
        for index in range(count):
            x = x0 + length * index / float(count - 1)
            parts.append(((x, y, 0.58), (0.14, 0.14, 1.16)))
    local_boxes(uid("FieldPlotFence"), parts, "oak", ROOT, bevel=0.025)


def add_hop_rows(name, rect, along_x, index):
    if along_x:
        add_row_parts(
            rect, True, 2.15,
            [
                (1.00, 1.02, 0.62), (0.92, 0.90, 1.27), (0.76, 0.70, 1.94),
                (0.52, 0.42, 2.38),
            ],
            "field_leaf", name + "_Foliage", bevel=0.07,
        )
        add_row_parts(
            rect, True, 2.15,
            [(0.34, 0.30, 2.54)],
            "field_leaf_light", name + "_Tops", bevel=0.06,
        )
        _add_trellis(name, rect, True, 2.15, 2.85, 4.6)
    else:
        add_row_parts(
            rect, False, 2.15,
            [
                (1.00, 1.02, 0.62), (0.92, 0.90, 1.27), (0.76, 0.70, 1.94),
                (0.52, 0.42, 2.38),
            ],
            "field_leaf", name + "_Foliage", bevel=0.07,
        )
        add_row_parts(
            rect, False, 2.15,
            [(0.34, 0.30, 2.54)],
            "field_leaf_light", name + "_Tops", bevel=0.06,
        )
        _add_trellis(name, rect, False, 2.15, 2.85, 4.6)


def _add_trellis(name, rect, along_x, spacing, height, post_step):
    x0, y0, x1, y1 = rect
    inset = 0.65
    if along_x:
        long_min, long_max = x0 + inset, x1 - inset
        span_min, span_max = y0 + inset, y1 - inset
    else:
        long_min, long_max = y0 + inset, y1 - inset
        span_min, span_max = x0 + inset, x1 - inset
    long_len = long_max - long_min
    span = span_max - span_min
    if long_len <= 0.5 or span <= 0.5:
        return
    count = max(1, int(span / spacing))
    parts = []
    for index in range(count):
        position = span_min + span * (index + 0.5) / float(count)
        if along_x:
            parts.append((((long_min + long_max) * 0.5, position, height), (long_len, 0.15, 0.14)))
        else:
            parts.append(((position, (long_min + long_max) * 0.5, height), (0.15, long_len, 0.14)))
        posts = max(2, int(long_len / post_step) + 1)
        for post in range(posts):
            at = long_min + long_len * post / float(posts - 1)
            if along_x:
                parts.append(((at, position, height * 0.5), (0.14, 0.14, height)))
            else:
                parts.append(((position, at, height * 0.5), (0.14, 0.14, height)))
    local_boxes(name + "_Trellis", parts, "oak_dark", ROOT, bevel=0.02)


def add_vineyard_rows(name, rect, along_x):
    add_row_parts(
        rect, along_x, 1.82,
        [(0.78, 0.72, 0.56), (0.66, 0.46, 1.02)],
        "field_leaf", name + "_Vines", bevel=0.06,
    )
    add_row_parts(
        rect, along_x, 1.82,
        [(0.34, 0.20, 1.28)],
        "field_leaf_light", name + "_VineTops", bevel=0.045,
    )
    x0, y0, x1, y1 = rect
    if along_x:
        long_min, long_max = x0 + 0.65, x1 - 0.65
        span_min, span_max = y0 + 0.65, y1 - 0.65
    else:
        long_min, long_max = y0 + 0.65, y1 - 0.65
        span_min, span_max = x0 + 0.65, x1 - 0.65
    long_len = long_max - long_min
    span = span_max - span_min
    parts = []
    count = max(1, int(span / 1.82))
    for index in range(count):
        position = span_min + span * (index + 0.5) / float(count)
        posts = max(2, int(long_len / 3.0) + 1)
        for post in range(posts):
            at = long_min + long_len * post / float(posts - 1)
            if along_x:
                parts.append(((at, position, 0.75), (0.08, 0.08, 1.5)))
            else:
                parts.append(((position, at, 0.75), (0.08, 0.08, 1.5)))
    if parts:
        local_boxes(name + "_Stakes", parts, "oak", ROOT, bevel=0.015)


def add_wheat_rows(name, rect, along_x):
    add_row_parts(
        rect, along_x, 1.05,
        [(0.58, 0.48, 0.43), (0.40, 0.23, 0.78)],
        "field_wheat", name + "_Grain", bevel=0.035,
    )
    add_row_parts(
        rect, along_x, 4.2,
        [(0.72, 0.12, 0.88)],
        "field_wheat_light", name + "_GrainTips", bevel=0.025,
    )


def add_lavender_rows(name, rect, along_x):
    add_row_parts(
        rect, along_x, 1.04,
        [(0.32, 0.42, 0.40), (0.24, 0.22, 0.70)],
        "field_lavender", name + "_Lavender", bevel=0.035,
    )


def add_broadleaf(x, y, scale=1.0, seed=0):
    rng = random.Random(seed)
    trunk_h = 2.25 * scale
    T.add_cylinder(
        uid("BroadleafTrunk"), 0.28 * scale, trunk_h, (x, y, trunk_h * 0.5),
        "oak_dark", segments=10, bevel=0.04,
    )
    crown_z = trunk_h + 1.1 * scale
    count = 6
    for index in range(count):
        angle = index * math.tau / count + rng.uniform(-0.3, 0.3)
        radius = (0.95 if index == 0 else 0.68) * scale
        offset = Vector((math.cos(angle) * 0.66 * scale, math.sin(angle) * 0.66 * scale, 0.0))
        material = "field_leaf" if index % 3 else "field_leaf_light"
        if index == 0:
            material = "field_leaf"
            position = Vector((x, y, crown_z + 0.6 * scale))
        else:
            position = Vector((x, y, crown_z + rng.uniform(-0.28, 0.45) * scale)) + offset
        T.add_sphere(
            uid("BroadleafCrown"), radius, position, material, segments=12, rings=7,
            scale=(1.0, 1.0, 0.82),
        )
    # Пара светлых ветвей-шапок.
    for dx, dz in ((-0.55, 0.65), (0.5, 0.35)):
        T.add_sphere(
            uid("BroadleafTop"), 0.46 * scale,
            (x + dx * scale, y + rng.uniform(-0.35, 0.35) * scale, crown_z + dz * scale),
            "field_leaf_light", segments=10, rings=6, scale=(1.0, 1.0, 0.82),
        )


def add_cypress(x, y, height=3.0):
    profile = [
        (0.0, 0.0), (0.16, 0.07), (0.35, 0.16), (0.58, 0.23),
        (0.82, 0.25), (1.05, 0.21), (1.25, 0.15), (1.42, 0.08), (1.52, 0.0),
    ]
    profile = [(z * height / 1.52, radius * 1.25) for z, radius in profile]
    T.add_lathe_vertical(uid("FieldCypress"), (x, y), profile, "cypress", segments=14)
    T.add_cylinder(
        uid("FieldCypressTrunk"), 0.09, height * 0.28, (x, y, height * 0.14),
        "oak_dark", segments=8,
    )


def add_house(variant, x, y, yaw):
    root = root_empty("FieldHouse_%d" % variant, x, y, yaw, 1.14)
    if variant == 0:
        w, d, wall_h, roof_h = 6.2, 4.9, 3.0, 2.1
    elif variant == 1:
        w, d, wall_h, roof_h = 5.3, 4.4, 2.75, 1.85
    else:
        w, d, wall_h, roof_h = 6.8, 5.2, 3.15, 2.2
    base_h = 0.55
    # Каменный цоколь и оштукатуренный объём.
    T.add_box(
        "House_Base_%d" % variant, (0.0, 0.0, base_h * 0.5),
        (w + 0.22, d + 0.22, base_h), "stone", bevel=0.12, parent=root,
    )
    T.add_box(
        "House_Body_%d" % variant, (0.0, 0.0, base_h + wall_h * 0.5),
        (w, d, wall_h), "stucco", bevel=0.13, parent=root,
    )
    roof_base = base_h + wall_h
    # Крыша-двускатная призма, конёк вдоль локальной оси Y.
    points = [
        (-w * 0.5 - 0.42, roof_base), (-w * 0.5 - 0.24, roof_base + roof_h * 0.42),
        (0.0, roof_base + roof_h), (w * 0.5 + 0.24, roof_base + roof_h * 0.42),
        (w * 0.5 + 0.42, roof_base),
    ]
    T.add_xz_prism(
        "House_Roof_%d" % variant, points, -d * 0.5 - 0.40, d * 0.5 + 0.40,
        "roof", bevel=0.11, parent=root,
    )
    if STAGE != "blocking":
        # Фронтонные оштукатуренные треугольники и тёмные торцевые балки.
        gable = [
            (-w * 0.5 + 0.08, roof_base), (0.0, roof_base + roof_h * 0.78),
            (w * 0.5 - 0.08, roof_base),
        ]
        for side in (-1.0, 1.0):
            y_face = side * (d * 0.5 + 0.415)
            T.add_xz_prism(
                "House_Gable_%d_%d" % (variant, int(side)), gable,
                y_face, y_face + side * 0.035, "stucco", parent=root,
            )
        # Окна, дверь, ставни, фахверк и труба.
        window_z = base_h + wall_h * 0.58
        small = [
            # +Y фасад: окна и дверь.
            ((0.0, d * 0.5 + 0.075, window_z), (0.82, 0.10, 1.0)),
            ((1.75, d * 0.5 + 0.075, window_z), (0.80, 0.10, 1.0)),
            ((-1.60, d * 0.5 + 0.08, base_h + 0.98), (0.88, 0.11, 1.72)),
            # +X фасад: два окна.
            ((w * 0.5 + 0.075, 0.85, window_z), (0.10, 0.82, 1.0)),
            ((w * 0.5 + 0.075, -0.95, window_z), (0.10, 0.78, 1.0)),
            # Труба.
            ((w * 0.24, -d * 0.18, roof_base + roof_h * 0.68), (0.56, 0.56, 1.55)),
        ]
        # Разделяем окна/дверь (glass) и трубу (stone) по материалам.
        glass_parts = small[:5]
        local_boxes("House_Openings_%d" % variant, glass_parts, "glass", root, bevel=0.025)
        local_boxes("House_Chimney_%d" % variant, [small[5]], "stone", root, bevel=0.07)
        # Трубная шапка.
        T.add_box(
            "House_ChimneyCap_%d" % variant,
            (w * 0.24, -d * 0.18, roof_base + roof_h * 0.68 + 0.86),
            (0.72, 0.72, 0.16), "trim", bevel=0.04, parent=root,
        )
        # Переплёт на окнах и дощатые ставни.
        trim_parts = []
        for cx in (-0.42, 0.42):
            trim_parts.append(((cx, d * 0.5 + 0.14, window_z), (0.07, 0.07, 1.02)))
            trim_parts.append(((cx + 1.75 - 0.42, d * 0.5 + 0.14, window_z), (0.07, 0.07, 1.02)))
        trim_parts.extend([
            ((0.0, d * 0.5 + 0.14, window_z), (1.75, 0.07, 0.07)),
            ((1.75, d * 0.5 + 0.14, window_z), (1.72, 0.07, 0.07)),
            ((-2.22, d * 0.5 + 0.12, window_z), (0.32, 0.16, 1.16)),
            ((2.32, d * 0.5 + 0.12, window_z), (0.32, 0.16, 1.16)),
            ((w * 0.5 + 0.14, 0.85, window_z), (0.07, 1.70, 0.07)),
            ((w * 0.5 + 0.14, -0.95, window_z), (0.07, 1.64, 0.07)),
            ((w * 0.5 + 0.14, 0.85, window_z), (0.07, 0.07, 1.02)),
            ((w * 0.5 + 0.14, -0.95, window_z), (0.07, 0.07, 1.02)),
        ])
        local_boxes("House_WindowTrim_%d" % variant, trim_parts, "trim", root, bevel=0.015)
        # Тёмный дубовый фахверк по обоим видимым фасадам.
        timbers = []
        for px in (-w * 0.5 + 0.14, 0.0, w * 0.5 - 0.14):
            timbers.append(((px, d * 0.5 + 0.07, base_h + wall_h * 0.5), (0.16, 0.12, wall_h)))
        timbers.extend([
            ((0.0, d * 0.5 + 0.07, base_h + wall_h * 0.86), (w, 0.12, 0.16)),
            ((0.0, d * 0.5 + 0.07, base_h + 0.10), (w, 0.12, 0.16)),
            ((0.0, d * 0.5 + 0.075, roof_base + roof_h * 0.25), (0.17, 0.11, roof_h * 0.5)),
        ])
        for py in (-d * 0.5 + 0.14, 0.0, d * 0.5 - 0.14):
            timbers.append(((w * 0.5 + 0.07, py, base_h + wall_h * 0.5), (0.12, 0.16, wall_h)))
        timbers.extend([
            ((w * 0.5 + 0.07, 0.0, base_h + wall_h * 0.86), (0.12, d, 0.16)),
            ((w * 0.5 + 0.07, 0.0, base_h + 0.10), (0.12, d, 0.16)),
        ])
        local_boxes("House_Timber_%d" % variant, timbers, "oak_dark", root, bevel=0.018)
        # Цветочные ящики под окнами.
        for cx in (0.0, 1.75):
            T.add_box(
                "House_FlowerBox_%d_%s" % (variant, str(cx)),
                (cx, d * 0.5 + 0.25, window_z - 0.62), (0.92, 0.28, 0.25),
                "oak", bevel=0.06, parent=root,
            )
            for flower in (-0.28, 0.0, 0.28):
                T.add_sphere(
                    "House_Flowers_%d_%s_%s" % (variant, str(cx), str(flower)),
                    0.13, (cx + flower, d * 0.5 + 0.27, window_z - 0.47),
                    "flowers" if flower == 0 else "olive_light", segments=8, rings=5, parent=root,
                )
    # Несколько ступеней перед входом.
    T.add_box(
        "House_Step_%d" % variant, (-1.60, d * 0.5 + 0.55, 0.19),
        (1.22, 0.85, 0.38), "stone", bevel=0.06, parent=root,
    )
    return root


def add_windmill(x, y):
    root = root_empty("FieldWindmill", x, y, math.radians(-45.0), 1.30)
    # Массивное основание, сужающаяся башня и тёплая кровля.
    T.add_cylinder(
        "Windmill_Base", 3.45, 1.4, (0.0, 0.0, 0.7), "stone",
        segments=14, bevel=0.20, parent=root,
    )
    T.add_cylinder(
        "Windmill_Tower", 2.62, 5.0, (0.0, 0.0, 3.9), "stucco_cream",
        segments=16, bevel=0.15, parent=root,
    )
    T.add_cylinder(
        "Windmill_Gallery", 3.15, 0.25, (0.0, 0.0, 3.25), "oak",
        segments=16, bevel=0.06, parent=root,
    )
    T.radial_pyramid(
        "Windmill_Roof", 14, 2.95, 0.25, 6.35, 8.05, math.radians(12.0),
        "roof", center=(0.0, 0.0), parent=root,
    )
    if STAGE != "blocking":
        # Дверь, окна и фахверные пояса.
        T.add_box(
            "Windmill_Door", (0.0, 2.66, 1.65), (0.95, 0.16, 1.75),
            "oak_dark", bevel=0.06, parent=root,
        )
        for angle in (-0.65, 0.0, 0.65):
            px = math.sin(angle) * 2.62
            py = math.cos(angle) * 2.62
            T.add_box(
                "Windmill_Window_%d" % int(angle * 100), (px, py, 4.0),
                (0.62, 0.16, 0.82), "glass", bevel=0.04, parent=root,
            )
        for z in (2.1, 4.9, 6.25):
            T.add_torus_horizontal(
                "Windmill_Ring_%d" % int(z * 10), (0.0, 0.0, z), 2.62, 0.12,
                "oak_dark", major_segments=20, minor_segments=6, parent=root,
            )
        # Четыре паруса: решётчатая рама и светлое полотно.
        hub_z = 6.25
        # Паруса вынесены на локальный +Y — к камере, чтобы не прятаться
        # за объёмом башни и кровли.
        hub = Vector((0.0, 2.95, hub_z))
        T.add_cylinder(
            "Windmill_Hub", 0.48, 0.72, hub, "oak_dark", segments=14,
            rotation=(math.radians(90.0), 0.0, 0.0), parent=root,
        )
        for blade in range(4):
            angle = blade * math.tau / 4.0 + math.radians(22.5)
            frame_parts = []
            cloth_parts = []
            # Локальная плоскость XZ; ось вращения — локальный Y.
            for sx in (-0.62, 0.62):
                frame_parts.append(((sx, 0.0, 2.25), (0.11, 0.11, 4.2)))
            for rung in (0.32, 0.85, 1.38, 1.91, 2.44, 2.97, 3.50, 4.03):
                frame_parts.append(((0.0, 0.0, rung), (1.36, 0.10, 0.10)))
            frame_parts.append(((0.0, 0.0, 2.25), (0.16, 0.14, 4.25)))
            cloth_parts.append(((0.0, 0.045, 2.35), (0.92, 0.035, 3.15)))
            frame = local_boxes(
                "Windmill_BladeFrame_%d" % blade, frame_parts, "oak", root, bevel=0.015,
            )
            frame.location = hub
            frame.rotation_euler = (0.0, angle, 0.0)
            cloth = local_boxes(
                "Windmill_BladeCloth_%d" % blade, cloth_parts, "fabric_cream", root, bevel=0.01,
            )
            cloth.location = hub
            cloth.rotation_euler = (0.0, angle, 0.0)
        # Небольшой навес у входа.
        T.add_box(
            "Windmill_Canopy", (0.0, 3.35, 2.7), (2.3, 0.75, 0.16),
            "roof", bevel=0.05, parent=root,
        )
    return root


def add_watchtower(x, y):
    root = root_empty("FieldWatchtower", x, y, math.radians(-45.0), 1.20)
    posts = [
        (-1.65, -1.65), (1.65, -1.65), (-1.65, 1.65), (1.65, 1.65),
    ]
    if STAGE != "blocking":
        parts = []
        for px, py in posts:
            parts.append(((px, py, 3.25), (0.32, 0.32, 6.5)))
        # Крестовые раскосы с двух видимых сторон.
        for z0, z1 in ((0.5, 3.1), (3.1, 5.9)):
            parts.extend([
                ((0.0, 1.67, (z0 + z1) * 0.5), (3.55, 0.14, 0.16)),
                ((1.67, 0.0, (z0 + z1) * 0.5), (0.14, 3.55, 0.16)),
            ])
        local_boxes("Watchtower_Frame", parts, "oak", root, bevel=0.03)
        for y_face in (1.68, -1.68):
            T.add_beam_between(
                "Watchtower_BraceX_%d" % int(y_face * 10), (-1.55, y_face, 0.55),
                (1.55, y_face, 3.0), 0.11, 0.11, "oak_dark", parent=root,
            )
            T.add_beam_between(
                "Watchtower_BraceX2_%d" % int(y_face * 10), (1.55, y_face, 0.55),
                (-1.55, y_face, 3.0), 0.11, 0.11, "oak_dark", parent=root,
            )
        for x_face in (1.68, -1.68):
            T.add_beam_between(
                "Watchtower_BraceY_%d" % int(x_face * 10), (x_face, -1.55, 0.55),
                (x_face, 1.55, 3.0), 0.11, 0.11, "oak_dark", parent=root,
            )
            T.add_beam_between(
                "Watchtower_BraceY2_%d" % int(x_face * 10), (x_face, 1.55, 0.55),
                (x_face, -1.55, 3.0), 0.11, 0.11, "oak_dark", parent=root,
            )
    # Платформа, ограждение и домик.
    T.add_box("Watchtower_Platform", (0.0, 0.0, 6.33), (4.35, 4.35, 0.30), "oak", bevel=0.08, parent=root)
    T.add_box("Watchtower_Cabin", (0.0, 0.0, 7.35), (2.85, 2.85, 2.05), "stucco", bevel=0.08, parent=root)
    T.radial_pyramid(
        "Watchtower_Roof", 4, 2.75, 0.20, 8.35, 10.05, math.radians(45.0),
        "roof", center=(0.0, 0.0), parent=root,
    )
    T.add_box("Watchtower_Gallery", (0.0, 0.0, 6.55), (4.65, 4.65, 0.13), "oak_dark", bevel=0.04, parent=root)
    if STAGE != "blocking":
        rail_parts = []
        for side in (-1.0, 1.0):
            rail_parts.extend([
                ((0.0, side * 2.18, 7.10), (4.40, 0.11, 0.11)),
                ((side * 2.18, 0.0, 7.10), (0.11, 4.40, 0.11)),
            ])
            for position in (-1.75, -0.58, 0.58, 1.75):
                rail_parts.append(((position, side * 2.18, 6.95), (0.12, 0.12, 0.88)))
                rail_parts.append(((side * 2.18, position, 6.95), (0.12, 0.12, 0.88)))
        local_boxes("Watchtower_Rail", rail_parts, "oak", root, bevel=0.025)
        T.add_box(
            "Watchtower_Door", (0.0, 1.50, 7.0), (0.8, 0.12, 1.35),
            "oak_dark", bevel=0.04, parent=root,
        )
        T.add_box(
            "Watchtower_Window", (0.0, 1.47, 7.72), (0.70, 0.10, 0.56),
            "glass", bevel=0.03, parent=root,
        )
        # Зелёный штандарт с золотым знаком хмеля.
        T.add_box(
            "Watchtower_Banner", (2.28, 0.0, 7.72), (0.08, 0.82, 1.82),
            "green", bevel=0.03, parent=root,
        )
        T.add_box(
            "Watchtower_BannerBorder", (2.23, 0.0, 7.72), (0.03, 0.94, 1.98),
            "ochre", bevel=0.02, parent=root,
        )
        T.add_cylinder(
            "Watchtower_BannerEmblem", 0.22, 0.04, (2.37, 0.0, 7.75),
            "gold", segments=12, rotation=(0.0, math.radians(90.0), 0.0), parent=root,
        )
        # Лестница.
        ladder_parts = []
        for sx in (-0.26, 0.26):
            ladder_parts.append(((sx, 1.95, 3.2), (0.08, 0.10, 6.1)))
        for step in range(12):
            ladder_parts.append(((0.0, 2.03, 0.35 + step * 0.50), (0.58, 0.07, 0.06)))
        local_boxes("Watchtower_Ladder", ladder_parts, "oak_dark", root, bevel=0.015)
    return root


def add_orchard_tree(x, y, index):
    T.add_cylinder(
        uid("OrchardTrunk"), 0.18, 1.7, (x, y, 0.85), "oak_dark", segments=8, bevel=0.03,
    )
    rng = random.Random(7000 + index)
    for cluster in range(4):
        angle = cluster * math.tau / 4.0 + rng.uniform(-0.3, 0.3)
        radius = rng.uniform(0.45, 0.72)
        pos = Vector((
            x + (0.32 if cluster else 0.0) + math.cos(angle) * 0.55,
            y + math.sin(angle) * 0.55,
            2.15 + rng.uniform(-0.1, 0.38),
        ))
        material = "field_olive" if cluster % 2 else "field_leaf_light"
        T.add_sphere(
            uid("OrchardCrown"), radius, pos, material, segments=10, rings=6,
            scale=(1.0, 1.0, 0.78),
        )


def add_hay_bale(x, y, yaw=0.0):
    T.add_cylinder(
        uid("HayBale"), 0.66, 0.92, (x, y, 0.46), "field_wheat",
        segments=16, bevel=0.04, rotation=(math.radians(90.0), 0.0, yaw),
    )
    T.add_torus_horizontal(
        uid("HayRope"), (x, y, 0.46), 0.68, 0.035, "rope",
        major_segments=18, minor_segments=5,
    )


def add_pasture_props(rect, rng):
    x0, y0, x1, y1 = rect
    for index in range(3):
        x = rng.uniform(x0 + 2.2, x1 - 2.0)
        y = rng.uniform(y0 + 2.0, y1 - 2.0)
        add_hay_bale(x, y, rng.uniform(0.0, math.tau))


def add_orchard_plot(rect, along_x, index):
    x0, y0, x1, y1 = rect
    # Ряды фруктовых деревьев с шагом 3.8 x 3.2 м.
    rng = random.Random(9000 + index)
    y = y0 + 2.2
    row_index = 0
    while y < y1 - 1.5:
        x = x0 + 2.2
        while x < x1 - 1.5:
            if rng.random() > 0.10:
                add_orchard_tree(x, y, index * 100 + row_index * 10 + int(x))
            x += 3.8
        y += 3.2
        row_index += 1


def add_field_plot(index, rect, crop, along_x, rng):
    x0, y0, x1, y1 = rect
    w, d = x1 - x0, y1 - y0
    base_material = "field_grass" if crop in ("pasture", "orchard") else "field_soil"
    T.add_box(
        "FieldPlot_%03d_Base" % index,
        ((x0 + x1) * 0.5, (y0 + y1) * 0.5, 0.035),
        (w - 0.45, d - 0.45, 0.09),
        base_material,
        bevel=0.12,
    )
    FIELD_RECTS.append(rect)
    if STAGE == "blocking":
        return
    name = "FieldPlot_%03d" % index
    if crop == "hop":
        add_hop_rows(name, rect, along_x, index)
    elif crop == "vineyard":
        add_vineyard_rows(name, rect, along_x)
    elif crop == "wheat":
        add_wheat_rows(name, rect, along_x)
    elif crop == "lavender":
        add_lavender_rows(name, rect, along_x)
    elif crop == "pasture":
        add_pasture_props(rect, rng)
    elif crop == "orchard":
        add_orchard_plot(rect, along_x, index)
    if crop in ("hop", "vineyard") and index % 3 == 0:
        add_plot_fence(rect, along_x)


def build_fields():
    rng = random.Random(20261230)
    step_x, step_y = 24.4, 15.8
    plot_w, plot_h = 21.2, 12.3
    reserved = reserve_rects()
    index = 0
    y0 = -196.0
    row = 0
    while y0 <= 196.0:
        x0 = -196.0
        col = 0
        while x0 <= 196.0:
            rect = (x0 + 1.85, y0 + 1.85, x0 + 1.85 + plot_w, y0 + 1.85 + plot_h)
            center_inside = abs(rect[0] + rect[2]) * 0.5 + abs(rect[1] + rect[3]) * 0.5 <= DETAIL_RADIUS
            if center_inside and not rect_hits_river(rect) and not any(
                rects_overlap(rect, keep) for keep in reserved
            ):
                crop = CROP_TYPES[(col * 7 + row * 11 + col * row * 3 + 2) % len(CROP_TYPES)]
                # Хмельники чаще располагаем длинными рядами вдоль X; часть
                # полей сознательно повёрнута, чтобы patchwork не выглядел сеткой.
                along_x = crop in ("hop", "wheat") or ((col + row) % 2 == 0)
                add_field_plot(index, rect, crop, along_x, rng)
                index += 1
            x0 += step_x
            col += 1
        y0 += step_y
        row += 1
    print("FIELD_PLOTS", index)


def add_farmstead_yards():
    for item in LANDMARKS:
        if item["kind"] == "windmill":
            w, d = 12.0, 10.0
            material = "field_soil"
        elif item["kind"] == "tower":
            w, d = 9.0, 9.0
            material = "field_soil"
        else:
            w, d = 15.0, 11.0
            material = "field_grass"
        T.add_box(
            "Farmstead_Yard_%s_%s" % (item["kind"], str(item["x"])),
            (item["x"], item["y"], 0.025), (w, d, 0.07), material, bevel=0.08,
        )


def add_trees_and_landmarks():
    # Деревья у фермерских домов.
    for item in LANDMARKS:
        if item["kind"] == "house":
            add_broadleaf(item["x"] - item["rx"] + 2.5, item["y"] + item["ry"] - 3.0, 1.05, int(item["x"]) + 11)
            add_broadleaf(item["x"] + item["rx"] - 2.6, item["y"] - item["ry"] + 2.8, 0.95, int(item["x"]) + 23)
            add_cypress(item["x"] + 2.5, item["y"] - item["ry"] + 1.4, 3.4)
            add_hay_bale(item["x"] - item["rx"] + 4.0, item["y"] - item["ry"] + 2.2, 0.3)
        elif item["kind"] == "windmill":
            add_broadleaf(item["x"] - 10.0, item["y"] - 11.5, 1.0, 41)
            add_cypress(item["x"] + 10.5, item["y"] - 10.0, 3.6)
            add_cypress(item["x"] + 12.5, item["y"] - 8.2, 3.2)
        elif item["kind"] == "tower":
            add_broadleaf(item["x"] + 9.3, item["y"] + 9.0, 0.95, 51)
            add_broadleaf(item["x"] - 9.0, item["y"] + 8.0, 0.85, 52)
    # Свободные рощи в промежутках между полями: берём только точки вне
    # обработанных прямоугольников, центральной зоны и усадеб.
    reserved = reserve_rects()
    rng = random.Random(404)
    planted = 0
    attempts = 0
    while planted < 44 and attempts < 900:
        attempts += 1
        x = rng.uniform(-182.0, 182.0)
        y = rng.uniform(-182.0, 182.0)
        if abs(x) + abs(y) > 184.0:
            continue
        point_rect = (x - 2.4, y - 2.4, x + 2.4, y + 2.4)
        if rect_hits_river(point_rect):
            continue
        if any(rects_overlap(point_rect, field) for field in FIELD_RECTS):
            continue
        if any(rects_overlap(point_rect, keep) for keep in reserved):
            continue
        if rng.random() < 0.72:
            add_broadleaf(x, y, rng.uniform(0.95, 1.48), 500 + planted)
            planted += 1
        else:
            add_cypress(x, y, rng.uniform(2.2, 3.8))
            planted += 1
    print("FIELD_TREES", planted, "ATTEMPTS", attempts)


def build_scene():
    global COL, ROOT
    scene, camera = T.open_template()
    configure_camera(scene)
    COL, ROOT = T.begin_asset("FieldDiorama")
    install_field_materials()
    add_ground()
    add_river()
    add_lane_ring()
    add_fence_ring()
    build_fields()
    add_farmstead_yards()
    for item in LANDMARKS:
        if item["kind"] == "house":
            yaw = math.radians(-45.0 + (item["variant"] - 1) * 14.0)
            add_house(item["variant"], item["x"], item["y"], yaw)
        elif item["kind"] == "windmill":
            add_windmill(item["x"], item["y"])
        elif item["kind"] == "tower":
            add_watchtower(item["x"], item["y"])
    if STAGE != "blocking":
        add_trees_and_landmarks()
    if STAGE in {"pbr", "lighting"}:
        T.apply_pbr_materials()
    setup_lighting(scene)
    configure_gpu(scene)
    scene.render.resolution_x = RES
    scene.render.resolution_y = int(RES / 2)
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.render.image_settings.compression = 40
    scene.render.use_file_extension = True
    return scene


def main():
    parse_args()
    started = time.time()
    out_dir = HERE / "field_upgrade"
    out_dir.mkdir(parents=True, exist_ok=True)
    scene = build_scene()
    stage_number = {"blocking": "01", "instances": "02", "pbr": "03", "lighting": "04"}[STAGE]
    stem = "field_%s_%s" % (stage_number, STAGE)
    render_path = out_dir / (stem + ".png")
    blend_path = out_dir / (stem + ".blend")
    scene.render.filepath = str(render_path)
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), check_existing=False)
    bpy.ops.render.render(write_still=True)
    print("FIELD_STAGE", STAGE, "RENDER", render_path, "BLEND", blend_path)
    print("FIELD_SECONDS", round(time.time() - started, 2))
    if GAME_COPY and STAGE == "lighting":
        target = WORKSPACE / "assets" / "field" / "field_backdrop.png"
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(render_path, target)
        print("FIELD_GAME_COPY", target)


if __name__ == "__main__":
    main()
