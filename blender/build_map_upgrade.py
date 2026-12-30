"""Полный 3D-макет «Пивной деревни» 70 x 70 м.

Параметры: --stage blocking|instances|pbr|lighting, --res 2400, --samples 64.
Камера сохраняет изометрию 2:1, азимут -45° и подъём 30°, но кадр
подбирается автоматически под платформу 70 x 70.

Дорожки строятся автоматически: от входа каждого здания/сооружения
прокладывается ортогональный маршрут к площади, авеню или ранее
построенной дорожке. Препятствия — следы зданий. Поэтому при изменении
позиции здания в ASSETS его дорожка пересчитывается.
"""

import heapq
import json
import math
import random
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
RES = 2400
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
collection, root = T.begin_asset("Map_Village_70x70")

PAD_Z = 0.025
PLATFORM_HALF = 35.0
GRID_CELLS = 70
GRID_SIZE = 70.0
PLAZA_HALF_X = 9.0
PLAZA_HALF_Y = 7.0
LAWN_HALF = 34.6

# ---------------------------------------------------------------------------
# Композиция. Каждый ассет хранит вход (door_x, front — южная сторона)
# и размеры следа, чтобы дорожки и препятствия строились из этих данных.
# ---------------------------------------------------------------------------

ASSETS = []


def add_asset(
    key, label, blend, collection_name, xy, half, *, rot=0.0, door_x=0.0,
    connect=True, door_step=False, mass="building", dims=None, roof=None,
    body_mat="stucco", roof_mat="roof", wall_h=0.0, mass_mat="trim",
):
    ASSETS.append({
        "key": key, "label": label, "blend": blend, "collection": collection_name,
        "xy": xy, "half": half, "rot": rot, "door_x": door_x, "connect": connect,
        "door_step": door_step, "mass": mass, "dims": dims, "roof": roof,
        "body_mat": body_mat, "roof_mat": roof_mat, "wall_h": wall_h,
        "mass_mat": mass_mat,
    })


add_asset(
    "brewery", "Brewery", "brewery_upgrade/04_lighting.blend", "Brewery_Upgrade",
    (0.0, 15.0), (2.0, 2.0), door_step=True, mass="building",
    dims=(3.65, 3.65, 2.35), roof=(2.35, 3.50), body_mat="stucco",
)
add_asset(
    "bar", "Bar_L2", "bar_upgrade/bar_l2_04_lighting.blend", "Bar_L2",
    (-14.5, 10.5), (1.49, 1.45), door_x=0.48, door_step=True, mass="building",
    dims=(2.70, 2.65, 2.55), roof=(2.55, 3.45), body_mat="stucco",
)
add_asset(
    "badlight_storage", "BadlightStorage_T3",
    "storage_upgrade/badlight_storage_t3_04_lighting.blend", "BadlightStorage_T3",
    (14.5, 10.5), (1.49, 1.46), door_x=-0.30, door_step=True, mass="building",
    dims=(2.65, 2.55, 2.25), roof=(2.25, 3.25), body_mat="stucco_cream",
)
add_asset(
    "melnik_storage", "MelnikStorage_T3",
    "storage_upgrade/melnik_storage_t3_04_lighting.blend", "MelnikStorage_T3",
    (-15.0, 4.0), (1.49, 1.46), door_x=-0.30, door_step=True, mass="building",
    dims=(2.65, 2.55, 2.25), roof=(2.25, 3.25), body_mat="stucco",
)
add_asset(
    "altar", "Altar_Artyom", "altar_upgrade/altar_04_lighting.blend", "Altar_Artyom",
    (15.0, 4.0), (1.47, 1.47), door_step=True, mass="building",
    dims=(2.25, 2.25, 2.65), roof=(2.65, 3.55), body_mat="marble",
)
add_asset(
    "melnik_well", "MelnikWell", "well_upgrade/melnik_well_t2_04_lighting.blend",
    "MelnikWell_T2", (-12.0, -5.5), (0.96, 0.96), mass="well", mass_mat="gold",
)
add_asset(
    "badlight_well", "BadlightWell", "well_upgrade/badlight_well_t2_04_lighting.blend",
    "BadlightWell_T2", (12.0, -5.5), (0.96, 0.96), mass="well", mass_mat="blue_glaze",
)
add_asset(
    "cannon", "Cannon", "cannon_upgrade/cannon_l2_04_lighting.blend", "Cannon_L2",
    (12.0, -12.0), (0.96, 0.96), mass="cannon",
)
add_asset(
    "crane", "Crane", "crane_upgrade/crane_l2_04_lighting.blend", "Crane_L2",
    (-12.0, -11.5), (0.96, 0.96), mass="crane",
)

# Ворота: жёлтые и синие стены попарно обрамляют южный и восточный въезды.
for label, xy in (
    ("SouthOuterL", (-3.0, -24.45)), ("SouthOuterR", (3.0, -24.45)),
    ("SouthInnerL", (-2.35, -24.45)), ("SouthInnerR", (2.35, -24.45)),
    ("EastOuterS", (25.55, -3.0)), ("EastOuterN", (25.55, 3.0)),
    ("EastInnerS", (25.55, -2.35)), ("EastInnerN", (25.55, 2.35)),
):
    blue = label.startswith("SouthInner") or label.startswith("EastInner")
    add_asset(
        "wall_blue" if blue else "wall_yellow", "Wall_%s" % label,
        "wall_upgrade/wall_blue_04_lighting.blend" if blue else "wall_upgrade/wall_yellow_04_lighting.blend",
        "Wall_Blue" if blue else "Wall_Yellow", xy, (0.20, 0.20), connect=False,
        door_step=False, mass="wall", wall_h=1.10 if blue else 0.62,
        mass_mat="blue_glaze" if blue else "ochre",
    )

# Главные проезды и площади. Прямоугольники выровнены по сетке 1 м.
NET_RECTS = [
    ("Piazza", -9.0, 9.0, -7.0, 7.0),
    ("SouthInner", -2.0, 2.0, -21.0, -7.0),
    ("SouthOuter", -2.0, 2.0, -34.55, -23.0),
    ("NorthLink", -2.0, 2.0, 7.0, 13.0),
    ("WestInner", -23.0, -9.0, -2.0, 2.0),
    ("EastInner", 9.0, 23.0, -2.0, 2.0),
    ("RingWest", -25.0, -23.0, -23.0, 23.0),
    ("RingEast", 23.0, 25.0, -23.0, 23.0),
    ("RingSouth", -23.0, 23.0, -23.0, -21.0),
    ("RingNorth", -23.0, 23.0, 21.0, 23.0),
]

# Поля и сады вокруг деревни.
FIELD_WEST = (-34.2, -25.25, -20.8, 20.8)          # оливковая роща
FIELD_EAST = (26.3, 34.2, -20.8, 20.8)             # виноградник
FIELD_NORTH_L = (-23.2, -1.35, 25.2, 34.2)         # лаванда, запад
FIELD_NORTH_R = (1.35, 23.2, 25.2, 34.2)           # лаванда, восток
FIELD_SOUTH_L = (-23.2, -4.0, -34.2, -25.2)        # партер, запад
FIELD_SOUTH_R = (4.0, 23.2, -34.2, -25.2)          # партер, восток

CYPRESS_TREES = []
for x_pos in (-2.95, 2.95):
    for y_pos in (-26.2, -29.0, -31.8, -34.1):
        CYPRESS_TREES.append((x_pos, y_pos, 0.0))
CYPRESS_TREES += [
    (-5.3, 15.3, 0.0), (5.3, 15.3, 0.0),
    (-25.9, -24.4, 0.0), (25.9, -24.4, 0.0),
    (-25.9, 24.4, 0.0), (25.9, 24.4, 0.0),
    (-4.35, -24.4, 0.0), (4.35, -24.4, 0.0),
]

OLIVE_TREES = []
for x_pos in (-32.4, -29.6, -26.8):
    for y_pos in range(-18, 19, 4):
        OLIVE_TREES.append((x_pos, float(y_pos), 0.012))
OLIVE_TREES += [
    (-20.2, 8.0, 0.0), (20.2, 8.0, 0.0), (-20.2, -8.0, 0.0), (20.2, -8.0, 0.0),
]

PLANTERS = [
    (-7.4, -4.9), (7.4, -4.9), (-7.4, 4.9), (7.4, 4.9),
    (-2.9, -6.2), (2.9, -6.2),
]
LAMP_CANDIDATES = [
    (-8.2, -6.2), (8.2, -6.2), (-8.2, 6.2), (8.2, 6.2),
    (-2.9, -14.2), (2.9, -14.2), (-2.9, -19.0), (2.9, -19.0),
]

# ---------------------------------------------------------------------------
# Клеточная сетка, препятствия и автоматическая прокладка дорожек
# ---------------------------------------------------------------------------


def cell_center(ix, iy):
    return (-PLATFORM_HALF + 0.5 + ix, -PLATFORM_HALF + 0.5 + iy)


def cell_index(x_pos, y_pos):
    return (math.floor(x_pos + PLATFORM_HALF), math.floor(y_pos + PLATFORM_HALF))


def in_grid(ix, iy):
    return 0 <= ix < GRID_CELLS and 0 <= iy < GRID_CELLS


def cell_in_rect(ix, iy, rect):
    cx, cy = cell_center(ix, iy)
    return rect[1] <= cx <= rect[2] and rect[3] <= cy <= rect[4]


def footprint_hits_cell(asset, ix, iy):
    cx, cy = cell_center(ix, iy)
    ax, ay = asset["xy"]
    hx, hy = asset["half"]
    return cx + 0.5 > ax - hx and cx - 0.5 < ax + hx and cy + 0.5 > ay - hy and cy - 0.5 < ay + hy


BLOCKED_CELLS = set()
for _ix in range(GRID_CELLS):
    for _iy in range(GRID_CELLS):
        for _asset in ASSETS:
            if footprint_hits_cell(_asset, _ix, _iy):
                BLOCKED_CELLS.add((_ix, _iy))
                break

PRIMARY_NETWORK_CELLS = set()
for _ix in range(GRID_CELLS):
    for _iy in range(GRID_CELLS):
        for _rect in NET_RECTS:
            if cell_in_rect(_ix, _iy, _rect):
                PRIMARY_NETWORK_CELLS.add((_ix, _iy))
                break
NETWORK_TARGETS = set(PRIMARY_NETWORK_CELLS) - BLOCKED_CELLS
PATH_CELLS = set()
ROUTE_INFO = {}

DIRS = [(0, -1), (1, 0), (0, 1), (-1, 0)]  # юг, восток, север, запад
TURN_PENALTY = 1.8


def pick_front_cell(asset, blocked):
    """Свободная клетка перед южным входом, ближайшая к двери."""
    door_x_world = asset["xy"][0] + asset["door_x"]
    front_y = asset["xy"][1] - asset["half"][1]
    nominal_ix = math.floor(door_x_world + PLATFORM_HALF)
    nominal_iy = math.floor((front_y - 0.5) + PLATFORM_HALF)
    best = None
    best_score = None
    for radius in range(0, 5):
        for ix in range(nominal_ix - radius, nominal_ix + radius + 1):
            for iy in range(nominal_iy - radius, nominal_iy + radius + 1):
                if not in_grid(ix, iy) or (ix, iy) in blocked:
                    continue
                cx, cy = cell_center(ix, iy)
                if cy > front_y - 0.5 + 1e-5:
                    continue
                score = abs(cx - door_x_world) * 2.0 + abs(cy - (front_y - 0.5)) + 0.01 * radius
                if best_score is None or score < best_score:
                    best_score = score
                    best = (ix, iy)
        if best is not None:
            return best
    raise RuntimeError("Не найдена клетка перед входом %s" % asset["label"])


def route_orthogonal(start_cell, targets, blocked):
    """Дийкстра по (клетка, направление) с ценой за поворот."""
    if start_cell in targets:
        return []
    sx, sy = start_cell
    start_state = (sx, sy, 0)  # здание смотрит на юг
    dist = {start_state: 0.0}
    parent = {start_state: None}
    heap = [(0.0, sx, sy, 0)]
    goal_state = None
    while heap:
        cost, ix, iy, direction = heapq.heappop(heap)
        if cost > dist.get((ix, iy, direction), 1e18) + 1e-9:
            continue
        if (ix, iy) in targets:
            goal_state = (ix, iy, direction)
            break
        for ndir, (dx, dy) in enumerate(DIRS):
            nx, ny = ix + dx, iy + dy
            if not in_grid(nx, ny) or (nx, ny) in blocked:
                continue
            new_cost = cost + 1.0 + (TURN_PENALTY if ndir != direction else 0.0)
            state = (nx, ny, ndir)
            if new_cost + 1e-9 < dist.get(state, 1e18):
                dist[state] = new_cost
                parent[state] = (ix, iy, direction)
                heapq.heappush(heap, (new_cost, nx, ny, ndir))
    if goal_state is None:
        return None
    cells = []
    state = goal_state
    while state is not None:
        cells.append((state[0], state[1]))
        state = parent[state]
    cells.reverse()
    return cells[:-1]  # цель уже лежит в сети дорог


for _asset in ASSETS:
    if not _asset["connect"]:
        continue
    _start = pick_front_cell(_asset, BLOCKED_CELLS)
    if _start in NETWORK_TARGETS:
        _route = []
    else:
        _route = route_orthogonal(_start, NETWORK_TARGETS, BLOCKED_CELLS)
        if _route is None:
            raise RuntimeError("Не удалось проложить дорожку к %s" % _asset["label"])
    for _cell in _route:
        if _cell in BLOCKED_CELLS:
            raise RuntimeError("Дорожка %s прошла через препятствие" % _asset["label"])
        PATH_CELLS.add(_cell)
        NETWORK_TARGETS.add(_cell)
    ROUTE_INFO[_asset["label"]] = {
        "start_cell": list(_start),
        "start_world": list(cell_center(*_start)),
        "route_cells": [list(c) for c in _route],
    }

# ---------------------------------------------------------------------------
# Камера: фиксированный изометрический ракурс, автоматическая подгонка кадра
# ---------------------------------------------------------------------------


def camera_basis():
    quat = camera.matrix_world.to_quaternion()
    return (
        quat @ Vector((1.0, 0.0, 0.0)),
        quat @ Vector((0.0, 1.0, 0.0)),
        quat @ Vector((0.0, 0.0, -1.0)),
    )


def fit_camera_points(points, res_x, res_y, margin_x=0.03, margin_y=0.035):
    right, up, forward = camera_basis()
    xs = [point.dot(right) for point in points]
    ys = [point.dot(up) for point in points]
    min_x, max_x = min(xs), max(xs)
    min_y, max_y = min(ys), max(ys)
    width = max_x - min_x
    height = max_y - min_y
    aspect = float(res_x) / float(res_y)
    ortho_scale = max(
        width / (1.0 - 2.0 * margin_x),
        height * aspect / (1.0 - 2.0 * margin_y),
    )
    center = right * ((min_x + max_x) * 0.5) + up * ((min_y + max_y) * 0.5)
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = ortho_scale
    camera.data.clip_end = 400.0
    camera.location = center - forward * 120.0


def scene_geometry_points():
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    points = []
    for instance in deps.object_instances:
        ob = instance.object
        if ob.type not in {"MESH", "CURVE", "FONT"} or ob.hide_render:
            continue
        if any(col.hide_render for col in ob.users_collection):
            continue
        matrix = instance.matrix_world
        for corner in ob.bound_box:
            points.append(matrix @ Vector(corner))
    return points


def fit_camera_region(xmin, xmax, ymin, ymax, zmin, zmax, res_x, res_y, mx=0.04, my=0.045):
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    points = [
        Vector((x, y, z))
        for x in (xmin, xmax)
        for y in (ymin, ymax)
        for z in (zmin, zmax)
    ]
    fit_camera_points(points, res_x, res_y, mx, my)


def setup_map_studio_lighting():
    """Нейтральный студийный свет для этапов 1–3 (не финальный закат)."""
    for light_obj in [obj for obj in scene.objects if obj.type == "LIGHT"]:
        bpy.data.objects.remove(light_obj, do_unlink=True)
    studio = bpy.data.collections.new("Map_StageLighting")
    scene.collection.children.link(studio)
    sun_data = bpy.data.lights.new("MapStudio_KeySun_data", "SUN")
    sun_data.energy = 2.35
    sun_data.color = T.color_from_hex("#FFF1DE")[:3]
    sun_data.angle = math.radians(7.0)
    sun = bpy.data.objects.new("MapStudio_KeySun", sun_data)
    studio.objects.link(sun)
    sun.location = (28.0, -32.0, 48.0)
    T.look_at(sun, (0.0, 0.0, 0.0))
    T.add_golden_area_light(
        studio, "MapStudio_Fill", (34.0, -32.0, 30.0), (0.0, 0.0, 0.0),
        16000.0, "#DDE9FF", 42.0,
    )
    T.add_golden_area_light(
        studio, "MapStudio_Rim", (22.0, 34.0, 30.0), (0.0, 0.0, 0.0),
        12000.0, "#FFE6CC", 34.0,
    )
    world = bpy.data.worlds.new("Map_StudioWorld")
    world.use_nodes = True
    background = next(node for node in world.node_tree.nodes if node.type == "BACKGROUND")
    background.inputs["Color"].default_value = T.color_from_hex("#929DAE")
    background.inputs["Strength"].default_value = 0.38
    scene.world = world
    try:
        scene.view_settings.look = "AgX - Base Contrast"
    except Exception:
        pass
    scene.view_settings.exposure = 0.20


def paved_rect(name, rect, material="plaza", thickness=0.05, bevel=0.015):
    xmin, xmax, ymin, ymax = rect
    T.add_box(
        name, ((xmin + xmax) * 0.5, (ymin + ymax) * 0.5, 0.0),
        (xmax - xmin, ymax - ymin, thickness), material, bevel=bevel,
    )


def add_path_line(name, point_a, point_b, width, material="plaza"):
    ax, ay = point_a
    bx, by = point_b
    length = math.hypot(bx - ax, by - ay)
    T.add_box(
        name, ((ax + bx) * 0.5, (ay + by) * 0.5, 0.0),
        (length, width, 0.05), material, yaw=math.atan2(by - ay, bx - ax), bevel=0.015,
    )


def add_flat_field(name, rect, material="earth"):
    xmin, xmax, ymin, ymax = rect
    T.add_box(
        name, ((xmin + xmax) * 0.5, (ymin + ymax) * 0.5, -0.002),
        (xmax - xmin, ymax - ymin, 0.028), material, bevel=0.10,
    )


# ---------------------------------------------------------------------------
# Основание, пьяцца, проезды и мозаика
# ---------------------------------------------------------------------------

T.add_box("Map_Plinth", (0.0, 0.0, -2.700), (70.0, 70.0, 0.400), "stone", bevel=0.35)
T.add_box("Map_Earth", (0.0, 0.0, -1.500), (70.0, 70.0, 2.000), "earth", bevel=0.50)
T.add_box("Map_Lawn", (0.0, 0.0, -0.250), (70.0, 70.0, 0.500), "grass", bevel=0.35)
for label, y_pos in (("North", 34.82), ("South", -34.82)):
    T.add_box("Map_Rim_%s" % label, (0.0, y_pos, 0.030), (69.64, 0.36, 0.060), "trim", bevel=0.025)
for label, x_pos in (("East", 34.82), ("West", -34.82)):
    T.add_box("Map_Rim_%s" % label, (x_pos, 0.0, 0.030), (0.36, 69.28, 0.060), "trim", bevel=0.025)

T.add_box(
    "Piazza", (0.0, 0.0, 0.0), (PLAZA_HALF_X * 2.0, PLAZA_HALF_Y * 2.0, 0.050),
    "plaza", bevel=0.10,
)
for rect in NET_RECTS:
    if rect[0] == "Piazza":
        continue
    paved_rect("Road_%s" % rect[0], rect[1:])
add_path_line("NorthGardenPath", (0.0, 23.0), (0.0, 34.55), 2.0, "plaza")

# Прямые бордюрные вставки внутри пьяццы.
for label, x_pos, y_pos, dims in (
    ("N", 0.0, 6.72, (17.30, 0.16, 0.018)),
    ("S", 0.0, -6.72, (17.30, 0.16, 0.018)),
    ("E", 8.72, 0.0, (0.16, 13.20, 0.018)),
    ("W", -8.72, 0.0, (0.16, 13.20, 0.018)),
):
    T.add_box("Piazza_Inlay_%s" % label, (x_pos, y_pos, 0.032), dims, "trim", bevel=0.006)

T.add_cylinder("Piazza_Medallion", 3.50, 0.030, (0.0, 0.0, 0.040), "stone", segments=64, bevel=0.030)
T.add_cylinder("Piazza_MarbleField", 3.15, 0.018, (0.0, 0.0, 0.064), "marble", segments=64)
T.add_torus_horizontal(
    "Piazza_GoldRing", (0.0, 0.0, 0.076), 3.10, 0.032, "gold", major_segments=64, minor_segments=9,
)
for index in range(16):
    angle = index * math.tau / 16.0
    inner_radius, outer_radius = 0.82, 2.90
    center_radius = (inner_radius + outer_radius) * 0.5
    T.add_box(
        "Piazza_Ray_%02d" % index,
        (math.cos(angle) * center_radius, math.sin(angle) * center_radius, 0.079),
        (outer_radius - inner_radius, 0.115, 0.014), "gold", yaw=angle, bevel=0.010,
    )
T.add_cylinder("Piazza_CenterBlue", 0.72, 0.028, (0.0, 0.0, 0.090), "blue_glaze", segments=40, bevel=0.014)
T.add_torus_horizontal(
    "Piazza_CenterRing", (0.0, 0.0, 0.094), 0.78, 0.022, "gold", major_segments=44, minor_segments=8,
)
T.add_sphere(
    "Piazza_CenterBoss", 0.185, (0.0, 0.0, 0.112), "gold", segments=24, rings=12, scale=(1.0, 1.0, 0.55),
)

# ---------------------------------------------------------------------------
# Поля, партеры, виноградник и лаванда
# ---------------------------------------------------------------------------

for name, rect in (
    ("Field_OliveSoil", FIELD_WEST), ("Field_VineSoil", FIELD_EAST),
    ("Field_LavenderSoilL", FIELD_NORTH_L), ("Field_LavenderSoilR", FIELD_NORTH_R),
    ("Field_ParterreSoilL", FIELD_SOUTH_L), ("Field_ParterreSoilR", FIELD_SOUTH_R),
):
    add_flat_field(name, rect)

# Виноградник: шпалерные ряды вдоль оси Y.
VINE_ROWS = (27.15, 28.65, 30.15, 31.65, 33.15)
VINE_SEGMENT_LENGTH = 0.93
vines_instances = STAGE != "blocking"
if vines_instances:
    vine_proto = T.finalize_proto(
        T.add_box("VineSegmentProto", (0.0, 0.0, 0.0), (0.58, VINE_SEGMENT_LENGTH, 0.56), "leaves", bevel=0.18),
        "PROTO_MapVineSegment",
    )
for row_index, x_pos in enumerate(VINE_ROWS):
    for post_index, y_pos in enumerate(range(-20, 21, 4)):
        T.add_cylinder(
            "VinePost_%d_%d" % (row_index, post_index), 0.034, 0.88,
            (x_pos, float(y_pos), 0.012 + 0.44), "oak", segments=8, bevel=0.006,
        )
    for post_index in range(10):
        y0, y1 = -20.0 + post_index * 4.0, -16.0 + post_index * 4.0
        T.add_cylinder_between(
            "VineWire_%d_%d" % (row_index, post_index), (x_pos, y0, 0.012 + 0.58),
            (x_pos, y1, 0.012 + 0.58), 0.010, "rope", segments=6,
        )
    if vines_instances:
        for segment_index, y_pos in enumerate(range(-40, 41)):
            segment_y = -19.8 + segment_index * VINE_SEGMENT_LENGTH
            if segment_y > 19.85:
                break
            T.spawn_instance(
                vine_proto, "MapVineSegment",
                Matrix.Translation((x_pos, segment_y, 0.012 + 0.285)),
            )
    else:
        T.add_box(
            "VineRowMass_%d" % row_index, (x_pos, 0.0, 0.012 + 0.275),
            (0.58, 40.0, 0.55), "leaves", bevel=0.14,
        )

# Лаванда: длинные стриженые ряды по обе стороны садовой дорожки.
for row_index, y_pos in enumerate((26.2, 27.6, 29.0, 30.4, 31.8, 33.2)):
    for side, (xmin, xmax) in (("L", (-22.6, -1.35)), ("R", (1.35, 22.6))):
        T.add_box(
            "Lavender_%s_%d" % (side, row_index),
            ((xmin + xmax) * 0.5, y_pos, 0.012 + 0.25),
            (xmax - xmin, 0.68, 0.50), "lavender", bevel=0.22,
        )

# Южные партеры: самшитовая рамка, лаванда и цветочные ряды.
for side, rect in (("L", FIELD_SOUTH_L), ("R", FIELD_SOUTH_R)):
    xmin, xmax, ymin, ymax = rect
    cx, cy = (xmin + xmax) * 0.5, (ymin + ymax) * 0.5
    w, d = xmax - xmin, ymax - ymin
    for label, offset_y, dims in (
        ("N", d * 0.5 - 0.15, (w - 0.3, 0.28, 0.36)),
        ("S", -d * 0.5 + 0.15, (w - 0.3, 0.28, 0.36)),
    ):
        T.add_box(
            "Parterre_Box_%s_%s" % (side, label), (cx, cy + offset_y, 0.20), dims, "leaves", bevel=0.10,
        )
    for label, offset_x in (("W", -w * 0.5 + 0.15), ("E", w * 0.5 - 0.15)):
        T.add_box(
            "Parterre_Box_%s_%s" % (side, label), (cx + offset_x, cy, 0.20),
            (0.28, d - 0.3, 0.36), "leaves", bevel=0.10,
        )
    for row_index, (offset_y, material) in enumerate(((-2.55, "lavender"), (0.0, "flowers"), (2.55, "lavender"))):
        T.add_box(
            "Parterre_Row_%s_%d" % (side, row_index), (cx, cy + offset_y, 0.20),
            (w - 1.15, 0.82, 0.34), material, bevel=0.16,
        )

# ---------------------------------------------------------------------------
# Деревья и зелень
# ---------------------------------------------------------------------------

CYPRESS_PROFILE = [
    (0.30, 0.085), (0.50, 0.170), (0.78, 0.265), (1.08, 0.330),
    (1.45, 0.350), (1.85, 0.315), (2.20, 0.255), (2.50, 0.185),
    (2.75, 0.125), (2.93, 0.070), (3.04, 0.020), (3.07, 0.0),
]


def cypress_radius(z_value):
    for (z0, r0), (z1, r1) in zip(CYPRESS_PROFILE, CYPRESS_PROFILE[1:]):
        if z0 <= z_value <= z1:
            t = (z_value - z0) / max(1e-6, z1 - z0)
            return r0 + (r1 - r0) * t
    return 0.04


def tree_position_free(x_pos, y_pos):
    ix, iy = cell_index(x_pos, y_pos)
    if not in_grid(ix, iy):
        return False
    return (ix, iy) not in PATH_CELLS and (ix, iy) not in PRIMARY_NETWORK_CELLS and (ix, iy) not in BLOCKED_CELLS


def build_cypress_and_olive_instanced():
    def displaced_lathe_proto(name, profile, material, noise_scale, strength, proto_name, segments=18, bevel=0.008):
        obj = T.add_lathe_vertical(name, (0.0, 0.0), profile, material, segments=segments, bevel=bevel)
        texture = bpy.data.textures.new(name + "_Clouds", type="CLOUDS")
        texture.noise_scale = noise_scale
        texture.noise_depth = 2
        modifier = obj.modifiers.new("NeedleVariation", "DISPLACE")
        modifier.texture = texture
        modifier.strength = strength
        modifier.mid_level = 0.5
        modifier.texture_coords = "LOCAL"
        return T.finalize_proto(obj, proto_name)

    cypress_core_proto = displaced_lathe_proto(
        "CypressCoreProto", CYPRESS_PROFILE, "cypress", 0.46, 0.050,
        "PROTO_MapCypressCore", segments=24,
    )
    cypress_trunk_proto = T.finalize_proto(
        T.add_lathe_vertical(
            "CypressTrunkProto", (0.0, 0.0),
            [(0.0, 0.160), (0.10, 0.105), (0.48, 0.080), (0.92, 0.050)],
            "oak_dark", segments=12, bevel=0.008,
        ),
        "PROTO_MapCypressTrunk",
    )
    # Боковые «языки» хвои — мягкие вытянутые лопасти, придающие кроне
    # живую слоистую форму без мелких шипов и «шариков».
    lobe_profile = [(z * 0.86, radius * 0.70) for z, radius in CYPRESS_PROFILE]
    cypress_lobe_dark = displaced_lathe_proto(
        "CypressLobeDarkProto", lobe_profile, "cypress", 0.34, 0.040,
        "PROTO_MapCypressLobeDark", segments=16,
    )
    cypress_lobe_light = displaced_lathe_proto(
        "CypressLobeLightProto", lobe_profile, "cypress_light", 0.30, 0.036,
        "PROTO_MapCypressLobeLight", segments=16,
    )
    olive_cluster_dark = T.finalize_proto(
        T.add_sphere("OliveClusterDarkProto", 0.5, (0.0, 0.0, 0.0), "olive", segments=14, rings=8),
        "PROTO_MapOliveClusterDark",
    )
    olive_cluster_light = T.finalize_proto(
        T.add_sphere("OliveClusterLightProto", 0.5, (0.0, 0.0, 0.0), "olive_light", segments=14, rings=8),
        "PROTO_MapOliveClusterLight",
    )
    for tree_index, (x_pos, y_pos, base_z) in enumerate(CYPRESS_TREES):
        if not tree_position_free(x_pos, y_pos):
            print("SKIP_CYPRESS_PATH_CONFLICT", x_pos, y_pos)
            continue
        rng = random.Random(3100 + tree_index * 37)
        height_scale = 0.93 + (tree_index * 7 % 17) / 100.0
        width_scale = 0.96 + (tree_index * 5 % 11) / 100.0
        tree_matrix = (
            Matrix.Translation((x_pos, y_pos, base_z))
            @ Matrix.Rotation(rng.uniform(0.0, math.tau), 4, "Z")
            @ Matrix.Diagonal((height_scale * width_scale, height_scale * width_scale, height_scale, 1.0))
        )
        T.spawn_instance(cypress_core_proto, "MapCypressCore", tree_matrix)
        T.spawn_instance(cypress_trunk_proto, "MapCypressTrunk", tree_matrix)
        for lobe_index in range(6):
            angle = lobe_index * math.tau / 6.0 + rng.uniform(-0.28, 0.28) + tree_index * 0.37
            radial = Vector((math.cos(angle), math.sin(angle), 0.0))
            offset = Vector((
                radial.x * rng.uniform(0.16, 0.23),
                radial.y * rng.uniform(0.16, 0.23),
                rng.uniform(0.08, 0.22),
            ))
            lobe_matrix = (
                Matrix.Translation(offset)
                @ Matrix.Rotation(rng.uniform(-0.16, 0.16), 4, "Z")
                @ Matrix.Diagonal((rng.uniform(0.78, 0.96), rng.uniform(0.78, 0.96), rng.uniform(0.86, 1.04), 1.0))
            )
            proto = cypress_lobe_light if (lobe_index + tree_index) % 2 == 0 else cypress_lobe_dark
            T.spawn_instance(proto, "MapCypressLobe", tree_matrix @ lobe_matrix)

    # Оливы: гнутый ствол, три ветви и облачные кластеры листвы.
    for tree_index, (x_pos, y_pos, base_z) in enumerate(OLIVE_TREES):
        if not tree_position_free(x_pos, y_pos):
            print("SKIP_OLIVE_PATH_CONFLICT", x_pos, y_pos)
            continue
        rng = random.Random(7200 + tree_index * 29)
        s = 0.93 + (tree_index * 11 % 16) / 100.0
        ws = 0.94 + (tree_index * 7 % 12) / 100.0
        T.add_lathe_vertical(
            "OliveTrunk_%03d" % tree_index, (x_pos, y_pos),
            [
                (base_z, 0.0), (base_z + 0.035 * s, 0.255 * s * ws),
                (base_z + 0.18 * s, 0.145 * s * ws), (base_z + 0.52 * s, 0.165 * s * ws),
                (base_z + 0.84 * s, 0.110 * s * ws), (base_z + 1.02 * s, 0.040 * s * ws),
            ],
            "oak", segments=12, bevel=0.018,
        )
        trunk_top = Vector((x_pos, y_pos, base_z + 0.88 * s))
        branch_ends = [
            Vector((x_pos + 0.56 * s, y_pos - 0.24 * s, base_z + 1.42 * s)),
            Vector((x_pos - 0.48 * s, y_pos + 0.33 * s, base_z + 1.47 * s)),
            Vector((x_pos + 0.04 * s, y_pos + 0.57 * s, base_z + 1.58 * s)),
            Vector((x_pos - 0.62 * s, y_pos - 0.28 * s, base_z + 1.34 * s)),
        ]
        for branch_index, endpoint in enumerate(branch_ends):
            T.add_cylinder_between(
                "OliveBranch_%03d_%d" % (tree_index, branch_index), trunk_top, endpoint,
                0.060 * s, "oak_dark", segments=8,
            )
        tree_matrix = Matrix.Translation((x_pos, y_pos, base_z)) @ Matrix.Rotation(rng.uniform(0.0, math.tau), 4, "Z") @ Matrix.Diagonal((s * ws, s * ws, s, 1.0))
        cluster_specs = [
            (0.00, 0.04, 1.74, 0.72), (0.58, -0.28, 1.62, 0.60), (-0.56, -0.18, 1.63, 0.62),
            (0.18, 0.57, 1.68, 0.63), (-0.28, -0.57, 1.58, 0.57), (0.39, -0.50, 1.92, 0.55),
            (-0.38, 0.50, 1.86, 0.57), (0.04, 0.06, 2.08, 0.58), (0.62, 0.26, 1.88, 0.49),
            (-0.62, 0.24, 1.80, 0.50),
        ]
        for cluster_index, (cx, cy, cz, radius) in enumerate(cluster_specs):
            jitter = Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), rng.uniform(-0.04, 0.04)))
            matrix = (
                tree_matrix
                @ Matrix.Translation(Vector((cx, cy, cz)) + jitter)
                @ Matrix.Rotation(rng.uniform(0.0, math.tau), 4, "Z")
                @ Matrix.Diagonal((radius * 2.0 * ws, radius * 2.0 * ws, radius * 2.0 * 0.80, 1.0))
            )
            proto = olive_cluster_light if cluster_index % 3 == 0 else olive_cluster_dark
            T.spawn_instance(proto, "MapOliveCluster", matrix)


def build_trees_simple():
    for x_pos, y_pos, base_z in CYPRESS_TREES:
        if not tree_position_free(x_pos, y_pos):
            continue
        T.add_lathe_vertical(
            "MASS_Cypress_%d_%d" % (int(x_pos * 100), int(y_pos * 100)), (x_pos, y_pos),
            [(base_z + z, radius) for z, radius in CYPRESS_PROFILE], "cypress", segments=12, bevel=0.006,
        )
        T.add_cylinder(
            "MASS_CypressTrunk_%d_%d" % (int(x_pos * 100), int(y_pos * 100)),
            0.110, 0.70, (x_pos, y_pos, base_z + 0.35), "oak_dark", segments=10,
        )
    for x_pos, y_pos, base_z in OLIVE_TREES:
        if not tree_position_free(x_pos, y_pos):
            continue
        T.add_cylinder(
            "MASS_OliveTrunk_%d_%d" % (int(x_pos * 100), int(y_pos * 100)),
            0.16, 1.10, (x_pos, y_pos, base_z + 0.55), "oak", segments=10,
        )
        T.add_sphere(
            "MASS_OliveCrown_%d_%d" % (int(x_pos * 100), int(y_pos * 100)),
            0.78, (x_pos, y_pos, base_z + 1.68), "olive", segments=16, rings=9,
            scale=(1.25, 1.18, 0.82),
        )

# ---------------------------------------------------------------------------
# Плантеры и фонари
# ---------------------------------------------------------------------------

def planters_and_lamps_instanced():
    pot_proto = T.finalize_proto(
        T.add_lathe_vertical(
            "PlanterPotProto", (0.0, 0.0),
            [
                (0.0, 0.145), (0.03, 0.185), (0.09, 0.195), (0.29, 0.265),
                (0.36, 0.285), (0.38, 0.245), (0.33, 0.215), (0.055, 0.155), (0.04, 0.0),
            ],
            "roof", segments=20, bevel=0.006,
        ),
        "PROTO_MapPlanterPot",
    )
    soil_proto = T.finalize_proto(
        T.add_cylinder("PlanterSoilProto", 0.230, 0.030, (0.0, 0.0, 0.335), "earth", segments=20),
        "PROTO_MapPlanterSoil",
    )
    bush_proto = T.finalize_proto(
        T.add_sphere("PlanterBushProto", 0.245, (0.0, 0.0, 0.510), "leaves", segments=18, rings=10),
        "PROTO_MapPlanterBush",
    )
    blossom_proto = T.finalize_proto(
        T.add_sphere("PlanterBlossomProto", 0.5, (0.0, 0.0, 0.0), "flowers", segments=10, rings=6),
        "PROTO_MapPlanterBlossom",
    )
    for index, (x_pos, y_pos) in enumerate(PLANTERS):
        base = Matrix.Translation((x_pos, y_pos, PAD_Z))
        T.spawn_instance(pot_proto, "MapPlanterPot", base)
        T.spawn_instance(soil_proto, "MapPlanterSoil", base)
        T.spawn_instance(bush_proto, "MapPlanterBush", base)
        for flower_index in range(5):
            angle = math.tau * flower_index / 5.0 + index * 0.55
            radius = 0.125 if flower_index % 2 == 0 else 0.185
            position = (math.cos(angle) * radius, math.sin(angle) * radius, 0.705 + 0.035 * (flower_index % 2))
            T.spawn_instance(
                blossom_proto, "MapPlanterBlossom",
                base @ Matrix.Translation(position) @ Matrix.Diagonal((0.075, 0.075, 0.055, 1.0)),
            )
    lamp_parts = [
        ((0.0, 0.0, 0.070), (0.220, 0.220, 0.140)),
        ((0.0, 0.0, 0.180), (0.130, 0.130, 0.080)),
        ((0.0, 0.0, 0.850), (0.052, 0.052, 1.280)),
        ((0.0, 0.0, 1.515), (0.120, 0.120, 0.070)),
        ((0.0, 0.0, 1.535), (0.185, 0.185, 0.035)),
        ((0.0, 0.0, 1.705), (0.205, 0.205, 0.045)),
    ]
    for side_x in (-1.0, 1.0):
        for side_y in (-1.0, 1.0):
            lamp_parts.append(((side_x * 0.060, side_y * 0.060, 1.615), (0.022, 0.022, 0.160)))
    frame_proto = T.finalize_proto(
        T.add_combined_boxes("LampFrameProto", lamp_parts, "iron", bevel=0.008),
        "PROTO_MapLampFrame",
    )
    glass_proto = T.finalize_proto(
        T.add_box("LampGlassProto", (0.0, 0.0, 1.615), (0.112, 0.112, 0.155), "glass", bevel=0.012),
        "PROTO_MapLampGlass",
    )
    for x_pos, y_pos, base_z in LAMP_POSITIONS:
        matrix = Matrix.Translation((x_pos, y_pos, base_z))
        T.spawn_instance(frame_proto, "MapLampFrame", matrix)
        T.spawn_instance(glass_proto, "MapLampGlass", matrix)


def planters_and_lamps_simple():
    for x_pos, y_pos in PLANTERS:
        T.add_cylinder("MASSPlanterPot", 0.240, 0.320, (x_pos, y_pos, PAD_Z + 0.160), "roof", segments=18, bevel=0.02)
        T.add_sphere("MASSPlanterBush", 0.220, (x_pos, y_pos, PAD_Z + 0.500), "leaves", segments=14, rings=8)
    for x_pos, y_pos, base_z in LAMP_POSITIONS:
        T.add_cylinder("MASSLampBase", 0.13, 0.12, (x_pos, y_pos, base_z + 0.06), "iron", segments=12)
        T.add_cylinder("MASSLampPost", 0.040, 1.42, (x_pos, y_pos, base_z + 0.78), "iron", segments=10)
        T.add_box("MASSLampHead", (x_pos, y_pos, base_z + 1.60), (0.17, 0.17, 0.22), "glass", bevel=0.02)


def compute_lamp_positions():
    result = []
    for x_pos, y_pos in LAMP_CANDIDATES:
        ix, iy = cell_index(x_pos, y_pos)
        if (ix, iy) in PATH_CELLS or (ix, iy) in BLOCKED_CELLS or (ix, iy) in PRIMARY_NETWORK_CELLS:
            continue
        result.append((x_pos, y_pos, 0.0))
    # Фонари на углах пьяццы стоят на мостовой.
    for x_pos, y_pos in ((-8.2, -6.2), (8.2, -6.2), (-8.2, 6.2), (8.2, 6.2)):
        result.append((x_pos, y_pos, PAD_Z))
    return result


LAMP_POSITIONS = compute_lamp_positions()

# ---------------------------------------------------------------------------
# Дорожные плиты и пороги
# ---------------------------------------------------------------------------


def build_paths():
    if STAGE == "blocking":
        for ix, iy in sorted(PATH_CELLS):
            cx, cy = cell_center(ix, iy)
            T.add_box("PathCell_%02d_%02d" % (ix, iy), (cx, cy, 0.0), (0.96, 0.96, 0.050), "plaza", bevel=0.026)
    else:
        slab_proto = T.finalize_proto(
            T.add_box("PathSlabProto", (0.0, 0.0, 0.0), (0.96, 0.96, 0.050), "plaza", bevel=0.026),
            "PROTO_MapPathSlab",
        )
        for ix, iy in sorted(PATH_CELLS):
            cx, cy = cell_center(ix, iy)
            T.spawn_instance(slab_proto, "MapPathSlab", Matrix.Translation((cx, cy, 0.0)))
    for asset in ASSETS:
        if not asset["door_step"] or asset["label"] not in ROUTE_INFO:
            continue
        start = ROUTE_INFO[asset["label"]]["start_cell"]
        start_cx, start_cy = cell_center(*start)
        front_y = asset["xy"][1] - asset["half"][1]
        door_x = asset["xy"][0] + asset["door_x"]
        length = max(0.30, front_y - start_cy)
        T.add_box(
            "DoorStep_%s" % asset["label"],
            (door_x, (front_y + start_cy) * 0.5, 0.030),
            (1.15, length + 0.20, 0.030), "trim", bevel=0.014,
        )


# ---------------------------------------------------------------------------
# Блокинг зданий (этап 1) и импорт готовых моделей (этапы 2+)
# ---------------------------------------------------------------------------

def add_massing(asset):
    cx, cy = asset["xy"]
    prefix = "MASS_" + asset["label"]
    kind = asset["mass"]
    if kind == "building":
        w, d, h = asset["dims"]
        T.add_box(prefix + "_Body", (cx, cy, PAD_Z + h * 0.5), (w, d, h), asset["body_mat"], bevel=0.06)
        eave, apex = asset["roof"]
        T.radial_pyramid(
            prefix + "_Roof", 4, max(w, d) * 0.56, 0.05, PAD_Z + eave, PAD_Z + apex,
            math.pi * 0.25, asset["roof_mat"], center=(cx, cy),
        )
        T.add_box(prefix + "_Cornice", (cx, cy, PAD_Z + eave), (w + 0.14, d + 0.14, 0.10), "trim", bevel=0.04)
    elif kind == "well":
        T.add_cylinder(prefix + "_Step", 0.84, 0.22, (cx, cy, PAD_Z + 0.11), "trim", segments=36, bevel=0.03)
        T.add_cylinder(prefix + "_Basin", 0.66, 0.38, (cx, cy, PAD_Z + 0.32), "stone", segments=36, bevel=0.03)
        T.add_cylinder(prefix + "_Column", 0.20, 0.80, (cx, cy, PAD_Z + 0.75), "trim", segments=24, bevel=0.03)
        T.add_cylinder(prefix + "_Bowl", 0.40, 0.18, (cx, cy, PAD_Z + 1.17), asset["mass_mat"], segments=32, bevel=0.03)
    elif kind == "cannon":
        T.add_box(prefix + "_Plinth", (cx, cy, PAD_Z + 0.14), (1.80, 1.80, 0.26), "stone", bevel=0.06)
        T.add_cylinder(prefix + "_Deck", 0.60, 0.11, (cx, cy, PAD_Z + 0.34), "oak_dark", segments=32, bevel=0.03)
        T.add_cylinder_between(
            prefix + "_Barrel", (cx - 0.38, cy - 0.38, PAD_Z + 0.78),
            (cx + 0.52, cy + 0.52, PAD_Z + 1.10), 0.15, "copper", segments=18,
        )
        for label, sign in (("A", -1.0), ("B", 1.0)):
            T.add_cylinder(
                prefix + "_Wheel" + label, 0.30, 0.10,
                (cx + 0.42 * sign, cy + 0.42 * sign, PAD_Z + 0.67), "oak_dark",
                segments=24, rotation=(math.pi * 0.5, 0.0, 0.0), bevel=0.03,
            )
    elif kind == "crane":
        T.add_box(prefix + "_Base", (cx, cy, PAD_Z + 0.14), (1.78, 1.78, 0.24), "trim", bevel=0.06)
        T.add_cylinder(prefix + "_Deck", 0.67, 0.11, (cx, cy, PAD_Z + 0.35), "oak_dark", segments=36, bevel=0.03)
        T.add_box(prefix + "_Mast", (cx, cy, PAD_Z + 1.16), (0.34, 0.34, 1.68), "oak", bevel=0.06)
        T.add_cylinder_between(
            prefix + "_Jib", (cx - 0.18, cy - 0.18, PAD_Z + 1.96),
            (cx + 0.74, cy + 0.74, PAD_Z + 2.02), 0.085, "oak_dark", segments=12,
        )
        T.add_sphere(
            prefix + "_Bucket", 0.26, (cx + 0.62, cy + 0.62, PAD_Z + 1.53), "copper",
            segments=20, rings=10, scale=(1.0, 1.0, 0.85),
        )
    elif kind == "wall":
        h = asset["wall_h"]
        T.add_box(prefix + "_Body", (cx, cy, PAD_Z + h * 0.5), (0.40, 0.40, h), asset["mass_mat"], bevel=0.025)
        T.add_box(prefix + "_Top", (cx, cy, PAD_Z + h + 0.03), (0.42, 0.42, 0.05), "trim", bevel=0.018)


def import_asset_collections():
    cache = {}
    for asset in ASSETS:
        if asset["key"] in cache:
            continue
        blend_path = HERE / asset["blend"]
        if not blend_path.exists():
            raise RuntimeError("Не найден готовый ассет: %s" % blend_path)
        with bpy.data.libraries.load(str(blend_path), link=False) as (data_from, data_to):
            available = [name for name in data_from.collections if name == asset["collection"]]
            if not available:
                raise RuntimeError("В %s нет коллекции %s" % (blend_path.name, asset["collection"]))
            data_to.collections = available
        imported = bpy.data.collections.get(asset["collection"])
        if imported is None:
            raise RuntimeError("Не удалось добавить коллекцию %s" % asset["collection"])
        cache[asset["key"]] = imported
        print("MAP_IMPORTED", asset["collection"], "objects", len(imported.all_objects))
    return cache


def place_asset_instances(cache):
    parent = bpy.data.objects.new("Map_Asset_Instances", None)
    parent.empty_display_type = "PLAIN_AXES"
    parent.empty_display_size = 0.8
    scene.collection.objects.link(parent)
    for index, asset in enumerate(ASSETS):
        col = cache[asset["key"]]
        inst = bpy.data.objects.new("MAP_%03d_%s" % (index, asset["label"]), None)
        inst.empty_display_type = "PLAIN_AXES"
        inst.empty_display_size = 0.5
        inst.instance_type = "COLLECTION"
        inst.instance_collection = col
        inst.location = (asset["xy"][0], asset["xy"][1], PAD_Z)
        inst.rotation_euler = (0.0, 0.0, asset["rot"])
        scene.collection.objects.link(inst)
        inst.parent = parent
    return parent


# ---------------------------------------------------------------------------
# Сборка
# ---------------------------------------------------------------------------

build_paths()
if STAGE == "blocking":
    for asset in ASSETS:
        add_massing(asset)
    build_trees_simple()
    planters_and_lamps_simple()
else:
    cache = import_asset_collections()
    place_asset_instances(cache)
    build_cypress_and_olive_instanced()
    planters_and_lamps_instanced()

T.finish_prototypes()

if STAGE in {"pbr", "lighting"}:
    T.apply_pbr_materials()

if STAGE == "lighting":
    T.setup_golden_hour_lighting(target_z=1.20, scale=8.0)
    # Для большой платформы чуть поднимаем заполнение и экспозицию: тени
    # остаются тёплыми и читаемыми, но дальние поля не проваливаются.
    for light_obj in scene.objects:
        if light_obj.type != "LIGHT":
            continue
        if "KeySun" in light_obj.name:
            light_obj.data.energy = 2.6
        elif "SkyFill" in light_obj.name:
            light_obj.data.energy *= 1.25
        elif "BackRim" in light_obj.name:
            light_obj.data.energy *= 1.06
    scene.view_settings.exposure = 0.22
else:
    setup_map_studio_lighting()

for obj in collection.objects:
    if obj is not root and obj.parent is None:
        obj.parent = root

# ---------------------------------------------------------------------------
# Кадр и сохранение
# ---------------------------------------------------------------------------

RES_Y = int(round(RES * 0.5625))
scene.render.resolution_x = RES
scene.render.resolution_y = RES_Y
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

fit_camera_points(scene_geometry_points(), RES, RES_Y, 0.03, 0.035)

OUT_DIR = HERE / "map_upgrade"
OUT_DIR.mkdir(parents=True, exist_ok=True)
stage_files = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
}
stem = "map_%s" % stage_files[STAGE]
blend_path = OUT_DIR / (stem + ".blend")
render_path = OUT_DIR / (stem + ".png")
scene.render.filepath = str(render_path)

root["stage"] = STAGE
root["map_type"] = "full_3d_diorama"
root["platform_cells"] = (GRID_CELLS, GRID_CELLS)
root["platform_m"] = (70.0, 70.0)
root["asset_instance_count"] = len(ASSETS)
root["path_cells"] = len(PATH_CELLS)
root["connected_assets"] = len(ROUTE_INFO)
root["cypress_count"] = len(CYPRESS_TREES)
root["olive_count"] = len(OLIVE_TREES)
root["planter_count"] = len(PLANTERS)
root["lamp_count"] = len(LAMP_POSITIONS)
root["camera_azimuth_deg"] = -45.0
root["camera_elevation_deg"] = 30.0
root["camera_ortho_scale"] = camera.data.ortho_scale
root["instance_objects"] = len(T.STATE.get("spawned_instances", []))
root["prototype_objects"] = len(T.STATE["prototypes"].objects)

bpy.ops.wm.save_as_mainfile(filepath=str(blend_path), check_existing=False)

print("STAGE", STAGE, "RES", RES, RES_Y)
print("PLATFORM", root["platform_m"], "CELLS", root["platform_cells"])
print("MAP_ASSETS", len(ASSETS), "CYPRESS", len(CYPRESS_TREES), "OLIVES", len(OLIVE_TREES),
      "PLANTERS", len(PLANTERS), "LAMPS", len(LAMP_POSITIONS))
print("PATH_CELLS", len(PATH_CELLS), "CONNECTED", len(ROUTE_INFO))
print("ROUTES", {name: len(info["route_cells"]) for name, info in ROUTE_INFO.items()})
print("INSTANCE_OBJECTS", root["instance_objects"], "PROTOTYPE_OBJECTS", root["prototype_objects"])
print("PBR_APPLIED", STAGE in {"pbr", "lighting"})
print("LIGHTING_APPLIED", STAGE == "lighting")
print("BLEND", blend_path)
print("RENDER", render_path)
bpy.context.view_layer.update()
bpy.ops.render.render(write_still=True)
print("STAGE_RENDERED", render_path)

if STAGE == "lighting":
    # Дополнительные крупные планы: ядро деревни и южные ворота с садом.
    for file_name, region in (
        ("map_core_detail.png", (-23.5, 23.5, -16.5, 21.0, -1.0, 5.2)),
        ("map_south_detail.png", (-27.0, 27.0, -35.0, -17.8, -1.0, 4.8)),
    ):
        fit_camera_region(*region, 1600, 900, mx=0.04, my=0.045)
        extra_path = OUT_DIR / file_name
        scene.render.filepath = str(extra_path)
        bpy.ops.render.render(write_still=True)
        print("DETAIL_RENDERED", extra_path)

    path_report = {
        "platform_cells": [GRID_CELLS, GRID_CELLS],
        "platform_m": [70.0, 70.0],
        "path_cells": [list(cell) for cell in sorted(PATH_CELLS)],
        "connections": ROUTE_INFO,
    }
    with open(OUT_DIR / "map_paths.json", "w", encoding="utf-8") as handle:
        json.dump(path_report, handle, ensure_ascii=False, indent=2)
