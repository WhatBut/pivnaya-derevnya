"""Модульные стены: узловая тумба, низкие секции и цельные прямые плиты.

Геометрия:
* `post` — узкая тумба с золотой оправой и кристаллом (только на узлах);
* `arm_xp/xn/yp/yn` — низкий брус от центра клетки до её границы к соседу;
* `straight_x/straight_y` — цельный низкий брус на всю клетку (от -0,5 до +0,5 м)
  с плоскими торцами. Он используется на прямом участке вместо двух полусекций,
  поэтому в середине стены нет шва; соседние клетки стыкуются плоскими торцами
  той же формы и с тем же освещением.

Все брусья собираются из коробок без фаски на торцах и рендерятся с далёким
мягким светом (scale=4), чтобы яркость вдоль бруса была одинаковой и стыки не
выделялись. Тумбы сохраняют крупный план и локальную подсветку кристалла.

Параметры:
    --type yellow|blue
    --part post|straight_x|straight_y|arm_xp|arm_xn|arm_yp|arm_yn
    --stage blocking|instances|pbr|lighting, --res, --samples

Файлы: blender/wall_upgrade/wall_{type}_{part}_{stage}.png/.blend.
Старые 40-процентные стены и первые варианты секций — только история.
"""

import math
import sys
from pathlib import Path


HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import bpy  # noqa: E402
import tuscan_kit as T  # noqa: E402


WALL_TYPE = "yellow"
PART = "post"
STAGE = "lighting"
RES = 1024
SAMPLES = 64
STAGES = {"blocking": "01_blocking", "instances": "02_instances", "pbr": "03_pbr", "lighting": "04_lighting"}
PARTS = {"post", "straight_x", "straight_y", "arm_xp", "arm_xn", "arm_yp", "arm_yn"}


def parse_args():
    global WALL_TYPE, PART, STAGE, RES, SAMPLES
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--type":
            WALL_TYPE = value
        elif key == "--part":
            PART = value
        elif key == "--stage":
            STAGE = value
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        index += 2
    if WALL_TYPE not in {"yellow", "blue"}:
        raise SystemExit("wall type must be yellow or blue")
    if PART not in PARTS:
        raise SystemExit("unknown wall part: %s" % PART)
    if STAGE not in STAGES:
        raise SystemExit("unknown stage")


def palette_for(type_name):
    blue = type_name == "blue"
    return {
        "blue": blue,
        "gem": "glass_blue" if blue else "glass",
        "body": "soot" if blue else "ochre",
        "plinth": "stone" if blue else "trim",
        "base_half": 0.240 if blue else 0.225,
        "body_half": 0.195 if blue else 0.180,
        "body_bottom": 0.120 if blue else 0.100,
        "body_height": 0.740 if blue else 0.600,
        "cap_extra": 0.020,
        "cap_thick": 0.085 if blue else 0.075,
        "belt_width": 0.042,
        "corner": 0.045,
        "gem_radius": 0.125 if blue else 0.108,
        "gem_crest": 0.140 if blue else 0.120,
        "gem_height": 1.22 if blue else 1.18,
        "ring_radius": 0.125 if blue else 0.108,
        "ring_minor": 0.030,
        # Низкий брус: одинаковое сечение у секций и цельных прямых плит.
        "beam_plinth_half": 0.170,
        "beam_body_half": 0.140,
        "beam_bottom": 0.070 if not blue else 0.080,
        "beam_height": 0.340 if not blue else 0.440,
        "beam_cap_thick": 0.055,
    }


def build_post(type_name):
    p = palette_for(type_name)
    body_bottom = p["body_bottom"]
    body_height = p["body_height"]
    body_top = body_bottom + body_height
    body_half = p["body_half"]
    base_half = p["base_half"]
    cap_half = base_half + p["cap_extra"]
    cap_thick = p["cap_thick"]
    cap_z = body_top + cap_thick * 0.5
    cap_top = cap_z + cap_thick * 0.5
    mid_z = body_bottom + body_height * 0.57

    T.add_box("Post_Plinth", (0.0, 0.0, 0.050),
              (base_half * 2.0, base_half * 2.0, 0.100), p["plinth"], bevel=0.022)
    T.add_box("Post_PlinthStep", (0.0, 0.0, 0.115),
              ((base_half - 0.025) * 2.0, (base_half - 0.025) * 2.0, 0.040), "trim", bevel=0.014)
    T.add_box("Post_Body", (0.0, 0.0, body_bottom + body_height * 0.5),
              (body_half * 2.0, body_half * 2.0, body_height), p["body"], bevel=0.026)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            T.add_box("Post_Corner_%s_%s" % ("P" if sx > 0 else "N", "P" if sy > 0 else "N"),
                      (sx * (body_half - 0.010), sy * (body_half - 0.010), body_bottom + body_height * 0.5),
                      (p["corner"], p["corner"], body_height + 0.012), "gold", bevel=0.011)
    for belt_index, z_value in enumerate((body_bottom + 0.050, body_top - 0.050)):
        T.add_box("Post_GoldBelt_%d" % belt_index, (0.0, 0.0, z_value),
                  ((body_half + 0.016) * 2.0, (body_half + 0.016) * 2.0, p["belt_width"]), "gold", bevel=0.012)
    T.add_box("Post_Cap", (0.0, 0.0, cap_z),
              (cap_half * 2.0, cap_half * 2.0, cap_thick), "trim", bevel=0.020)
    T.add_box("Post_CapGoldPlate", (0.0, 0.0, cap_top + 0.012),
              (cap_half * 1.24, cap_half * 1.24, 0.024), "gold", bevel=0.010)
    for sx in (-1.0, 1.0):
        for sy in (-1.0, 1.0):
            T.add_sphere("Post_CapStud_%s_%s" % ("P" if sx > 0 else "N", "P" if sy > 0 else "N"),
                         0.030, (sx * (cap_half - 0.050), sy * (cap_half - 0.050), cap_top + 0.018),
                         "gold", segments=14, rings=7)
    ring_z = cap_top + 0.050
    T.add_torus_horizontal("Post_CrestRing", (0.0, 0.0, ring_z), p["ring_radius"], p["ring_minor"],
                           "gold", major_segments=28, minor_segments=8)
    T.add_sphere("Post_CrestBase", p["ring_radius"] * 0.88, (0.0, 0.0, cap_top + 0.040),
                 "gold", segments=20, rings=10, scale=(1.05, 1.05, 0.34))
    crest_z = cap_top + p["gem_crest"]
    T.add_sphere("Post_Crystal", p["gem_radius"], (0.0, 0.0, crest_z), p["gem"],
                 segments=26, rings=14, scale=(0.82, 0.82, p["gem_height"]))
    T.add_sphere("Post_CrystalTip", 0.040, (0.0, 0.0, crest_z + p["ring_radius"] * 1.45), "gold",
                 segments=18, rings=9)
    T.add_cylinder("Post_CrystalSpire", 0.010, 0.065,
                   (0.0, 0.0, crest_z + p["ring_radius"] * 1.45 + 0.055), "gold", segments=10)
    for label, center, rotation in (
        ("Front", (0.0, -body_half - 0.008, mid_z), (math.pi * 0.5, 0.0, 0.0)),
        ("Right", (body_half + 0.008, 0.0, mid_z), (0.0, math.pi * 0.5, 0.0)),
    ):
        T.add_cylinder("Post_DiamondGold_" + label, 0.095, 0.026, center, "gold",
                       segments=4, smooth=False, bevel=0.010, rotation=rotation)
        inner = (center[0], center[1] - 0.018, center[2]) if label == "Front" else (center[0] + 0.018, center[1], center[2])
        T.add_cylinder("Post_DiamondGem_" + label, 0.058, 0.026, inner, p["gem"],
                       segments=4, smooth=False, bevel=0.008, rotation=rotation)
    return cap_top + p["gem_crest"] + p["ring_radius"] * 1.45 + 0.06


def build_beam(type_name, part):
    """Низкий брус с плоскими торцами.

    Игровые оси: +x вправо-вниз, +y влево-вниз; камера смотрит из (+x,-y),
    поэтому 3D-направления: xp=+x, xn=-x, yp=-y, yn=+y.
    Части `straight_x/straight_y` занимают клетку от -0,5 до +0,5 м — это одна
    цельная плита без центрального шва. `arm_*` идут от 0 до 0,5 м.
    """
    specs = {
        "arm_xp": ("x", 1.0, 0.0, 0.5),
        "arm_xn": ("x", -1.0, 0.0, 0.5),
        "arm_yp": ("y", -1.0, 0.0, 0.5),
        "arm_yn": ("y", 1.0, 0.0, 0.5),
        "straight_x": ("x", 1.0, -0.5, 0.5),
        "straight_y": ("y", -1.0, -0.5, 0.5),
    }
    axis, sign, along_start, along_end = specs[part]
    p = palette_for(type_name)
    body_bottom = p["beam_bottom"]
    body_height = p["beam_height"]
    body_top = body_bottom + body_height
    body_half = p["beam_body_half"]
    plinth_half = p["beam_plinth_half"]
    cap_thick = p["beam_cap_thick"]
    cap_z = body_top + cap_thick * 0.5
    cap_top = cap_z + cap_thick * 0.5

    def point(along, side, z_value):
        a = sign * along
        return (a, side, z_value) if axis == "x" else (side, a, z_value)

    def dims(length_value, width_value, height_value):
        return (length_value, width_value, height_value) if axis == "x" else (width_value, length_value, height_value)

    def box(name, along_a, along_b, side, z_value, width, height, material):
        # Без фаски: торцы должны быть плоскими и совпадать у соседних плит.
        T.add_box("%s_%s" % (name, part), point((along_a + along_b) * 0.5, side, z_value),
                  dims(along_b - along_a, width, height), material, bevel=0.0)

    length = along_end - along_start
    middle = (along_start + along_end) * 0.5
    # Основание и тело.
    box("Beam_Plinth", along_start, along_end, 0.0, 0.035, plinth_half * 2.0, 0.070, p["plinth"])
    box("Beam_PlinthStep", along_start, along_end, 0.0, 0.075, plinth_half * 2.0 - 0.040, 0.020, "trim")
    box("Beam_Body", along_start, along_end, 0.0, body_bottom + body_height * 0.5,
        body_half * 2.0, body_height, p["body"])
    for belt_index, z_value in enumerate((body_bottom + 0.030, body_top - 0.030)):
        box("Beam_GoldBelt_%d" % belt_index, along_start, along_end, 0.0, z_value,
            (body_half + 0.022) * 2.0, 0.036, "gold")
    box("Beam_Cap", along_start, along_end, 0.0, cap_z,
        (body_half + 0.024) * 2.0, cap_thick, "trim")
    box("Beam_TopRail", along_start, along_end, 0.0, cap_top + 0.010, 0.140, 0.020, "gold")

    # Боковые гвоздики. Для прямой плиты — два симметричных ряда с шагом 0,5 м,
    # чтобы при укладке соседних плит они продолжались с тем же шагом.
    if part.startswith("straight"):
        stud_positions = (along_start + 0.25, along_end - 0.25)
    else:
        stud_positions = (middle,)
    for side_sign in (-1.0, 1.0):
        for stud_index, along in enumerate(stud_positions):
            T.add_sphere("Beam_Stud_%s_%d_%s" % ("P" if side_sign > 0 else "N", stud_index, part),
                         0.036, point(along, side_sign * (body_half + 0.006), body_bottom + body_height * 0.55),
                         "gold", segments=14, rings=7)
            if p["blue"]:
                T.add_sphere("Beam_StudGem_%s_%d_%s" % ("P" if side_sign > 0 else "N", stud_index, part),
                             0.023, point(along, side_sign * (body_half + 0.022), body_bottom + body_height * 0.55),
                             p["gem"], segments=12, rings=6)
    return cap_top + 0.02


def main():
    parse_args()
    scene, camera = T.open_template()
    camera_before = T.camera_signature(camera)
    title = "Wall_%s_%s" % (WALL_TYPE.capitalize(), PART)
    collection, root = T.begin_asset(title)
    if PART == "post":
        top_z = build_post(WALL_TYPE)
    else:
        top_z = build_beam(WALL_TYPE, PART)
    if STAGE in {"pbr", "lighting"}:
        T.apply_pbr_materials()
    if STAGE == "lighting":
        if PART == "post":
            target_z = top_z * 0.56
            T.setup_golden_hour_lighting(
                target_z=target_z,
                interior_lights=[{
                    "position": (0.10, -0.28, target_z + 0.48),
                    "target": (0.0, 0.0, target_z),
                    "energy": 6.5 if WALL_TYPE == "blue" else 4.5,
                    "color": "#8BC8FF" if WALL_TYPE == "blue" else "#FFC07A",
                    "size": 0.36,
                }],
            )
        else:
            # Далёкий мягкий свет: вдоль бруса нет заметного перепада яркости,
            # поэтому плоские торцы соседних плит сливаются в одну линию.
            T.setup_golden_hour_lighting(target_z=top_z * 0.60, scale=4.0)
    for obj in collection.objects:
        if obj is not root and obj.parent is None:
            obj.parent = root
    T.configure_render(scene, RES, SAMPLES, transparent=True)
    out_dir = HERE / "wall_upgrade"
    out_dir.mkdir(parents=True, exist_ok=True)
    stem = "wall_%s_%s_%s" % (WALL_TYPE, PART, STAGES[STAGE])
    scene.render.filepath = str(out_dir / (stem + ".png"))
    bpy.context.view_layer.update()
    camera_after = T.camera_signature(camera)
    if camera_after != camera_before:
        raise RuntimeError("camera changed: %s -> %s" % (camera_before, camera_after))
    bounds_min, bounds_max, count = T.mesh_bounds(collection)
    if abs(float(bounds_min.z)) > 1e-4:
        raise RuntimeError("wall stands below ground: %s" % str(bounds_min))
    root["stage"] = STAGE
    root["wall_type"] = WALL_TYPE
    root["part"] = PART
    root["footprint_cells"] = (1, 1)
    root["measured_bounds_min"] = tuple(round(float(value), 5) for value in bounds_min)
    root["measured_bounds_max"] = tuple(round(float(value), 5) for value in bounds_max)
    root["geometry_count"] = count
    root["camera_signature"] = str(camera_after)
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / (stem + ".blend")), check_existing=False)
    bpy.ops.render.render(write_still=True)
    print("WALL_MODULE", WALL_TYPE, PART, STAGE)
    print("WALL_BOUNDS", tuple(round(float(value), 4) for value in bounds_min),
          tuple(round(float(value), 4) for value in bounds_max))
    print("WALL_RENDER", out_dir / (stem + ".png"))


main()
