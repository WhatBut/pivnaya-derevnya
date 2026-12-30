"""3D-спрайты обломков разрушенных построек с остатками пива.

Для каждого размера следа (1x1 стена, 2x2, 3x3, 4x4) и двух вариантов
собирается куча обломков: тёмная земляная проплешина, янтарная пивная лужа с
пеной, битый камень, черепица, доски, балки, бочка (у больших) и низкий
обломок стены. Камера — общая спрайтовая 2:1, якорь — центр основания (0,0,0).
Вид выбирается по размеру и id постройки, поэтому один и тот же дом всегда
оставляет одинаковые руины.

Запуск:
    blender --background --factory-startup --python blender/build_rubble_sprites.py -- --size 3 --variant 1
"""

import math
import random
import sys
from pathlib import Path


HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

import bpy  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import tuscan_kit as T  # noqa: E402


SIZE = 3
VARIANT = 1
RES = 1024
SAMPLES = 64


def parse_args():
    global SIZE, VARIANT, RES, SAMPLES
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--size":
            SIZE = int(value)
        elif key == "--variant":
            VARIANT = int(value)
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        index += 2
    if SIZE not in {1, 2, 3, 4} or VARIANT not in {1, 2}:
        raise SystemExit("size 1..4, variant 1..2")


def flat_blob(name, center, radii, material, tilt=0.0):
    """Плоский эллипсоид (радиус 1.0, масштаб по осям)."""
    return T.add_sphere(
        name, 1.0, center, material, segments=28, rings=12,
        scale=(radii[0], radii[1], radii[2]),
    )


def build_rubble():
    fp = float(SIZE)
    rng = random.Random(4100 + SIZE * 131 + VARIANT * 977)
    piece_scale = 0.58 + 0.15 * SIZE
    piece_scale *= 0.92 + 0.16 * (VARIANT - 1)
    _, root = T.begin_asset("Rubble_%dx%d_v%d" % (SIZE, SIZE, VARIANT))

    # Земляная проплешина: несколько перекрывающихся клякс земли и копоти,
    # чтобы край не выглядел ровным диском.
    for index in range(7):
        angle = rng.uniform(0.0, math.tau)
        distance = fp * rng.uniform(0.02, 0.16)
        center = (math.cos(angle) * distance, 0.02 + math.sin(angle) * distance * 0.85, 0.024 + index * 0.0008)
        flat_blob(
            "RubbleDirt_%02d" % index, center,
            (fp * rng.uniform(0.23, 0.33), fp * rng.uniform(0.19, 0.27), 0.026),
            "soot" if index in (1, 4) else "earth",
        )
    # Тёмный влажный ореол под пивом.
    for index in range(4):
        angle = index * math.tau / 4.0 + 0.4
        center = (math.cos(angle) * fp * 0.12, -fp * 0.02 + math.sin(angle) * fp * 0.09, 0.036)
        flat_blob("RubbleDirtWet_%d" % index, center, (fp * rng.uniform(0.17, 0.25), fp * rng.uniform(0.14, 0.19), 0.020), "soot")
    # Янтарная пивная лужа: основная чаша и несколько языков, растёкшихся
    # между камнями; тёмные участки — глубина и мокрый край.
    main_puddle = (fp * 0.05, -fp * 0.03, 0.058)
    flat_blob("RubbleBeer", main_puddle, (fp * 0.27, fp * 0.20, 0.017), "water_honey")
    for index in range(6):
        angle = index * math.tau / 6.0 + rng.uniform(-0.35, 0.35)
        distance = fp * rng.uniform(0.12, 0.22)
        center = (
            main_puddle[0] + math.cos(angle) * distance,
            main_puddle[1] + math.sin(angle) * distance * 0.72,
            0.060 + index * 0.0004,
        )
        flat_blob(
            "RubbleBeerLobe_%d" % index, center,
            (fp * rng.uniform(0.10, 0.16), fp * rng.uniform(0.07, 0.12), 0.016),
            "copper" if index % 3 == 0 else "water_honey",
        )
    flat_blob("RubbleBeerSecond", (-fp * 0.22, fp * 0.15, 0.052), (fp * 0.10, fp * 0.08, 0.014), "water_honey")
    # Пена: сливочные островки у краёв лужи и цепочка пузырьков.
    for index in range(4 + SIZE * 2):
        angle = rng.uniform(0.0, math.tau)
        radius_x = fp * rng.uniform(0.24, 0.335)
        radius_y = fp * rng.uniform(0.20, 0.255)
        center = (
            main_puddle[0] + math.cos(angle) * radius_x * rng.uniform(0.82, 1.02),
            main_puddle[1] + math.sin(angle) * radius_y * rng.uniform(0.82, 1.02),
            0.074,
        )
        blob = rng.uniform(0.045, 0.085) * (0.75 + 0.1 * SIZE)
        flat_blob("RubbleFoam_%02d" % index, center, (blob * 1.6, blob * 1.05, 0.018), "foam")
    for index in range(3):
        angle = rng.uniform(0.0, math.tau)
        center = (
            main_puddle[0] + math.cos(angle) * fp * 0.15,
            main_puddle[1] + math.sin(angle) * fp * 0.11,
            0.078,
        )
        flat_blob("RubbleFoamIsland_%d" % index, center, (fp * 0.07, fp * 0.045, 0.013), "foam")

    # Каменные блоки: часть на земле, часть в низком завале у края.
    block_mats = ["trim", "stone", "stucco", "stucco_cream", "roof", "trim"]
    block_count = 6 + SIZE * 4
    for index in range(block_count):
        angle = rng.uniform(0.0, math.tau)
        radius = rng.uniform(0.20, 0.41) * fp
        base_x = math.cos(angle) * radius * 0.95
        base_y = math.sin(angle) * radius * 0.80
        base_x = max(-fp * 0.42, min(fp * 0.42, base_x))
        base_y = max(-fp * 0.39, min(fp * 0.39, base_y))
        length = rng.uniform(0.18, 0.36) * piece_scale
        width = rng.uniform(0.13, 0.27) * piece_scale
        height = rng.uniform(0.09, 0.21) * piece_scale
        pile = index % 4 == 0
        if pile and SIZE >= 2:
            base_z = 0.13 + rng.uniform(0.0, 0.10) * piece_scale
            base_x *= 0.78
            base_y *= 0.78
        else:
            base_z = 0.01
        T.add_box(
            "RubbleBlock_%02d" % index,
            (base_x, base_y, base_z + height * 0.5),
            (length, width, height), rng.choice(block_mats), yaw=rng.uniform(0.0, math.tau), bevel=0.018,
        )
        # Расколотая черепица/маленькие осколки рядом.
        if index % 3 == 0:
            T.add_box(
                "RubbleShard_%02d" % index,
                (base_x + rng.uniform(-0.12, 0.12), base_y + rng.uniform(-0.1, 0.1), 0.035),
                (rng.uniform(0.12, 0.22) * piece_scale, rng.uniform(0.08, 0.14) * piece_scale, 0.035),
                "roof" if index % 2 == 0 else "tile",
                yaw=rng.uniform(0.0, math.tau), bevel=0.012,
            )

    # Черепичные жёлоба-«бочонки» (terracotta tile rolls), лежащие на боку.
    for index in range(2 + SIZE):
        angle = rng.uniform(0.0, math.tau)
        radius = rng.uniform(0.22, 0.40) * fp
        x = math.cos(angle) * radius
        y = math.sin(angle) * radius * 0.8
        tile_radius = rng.uniform(0.055, 0.080) * (0.80 + 0.12 * SIZE)
        length = rng.uniform(0.22, 0.36) * (0.8 + 0.08 * SIZE)
        T.add_cylinder(
            "RubbleTile_%02d" % index, tile_radius, length, (x, y, tile_radius + 0.035),
            "tile", segments=12, bevel=0.0, rotation=(math.pi * 0.5, 0.0, rng.uniform(0.0, math.tau)),
        )

    # Доски и балки.
    for index in range(1 + SIZE // 2 + (1 if SIZE >= 3 else 0)):
        angle = rng.uniform(0.0, math.tau)
        radius = rng.uniform(0.12, 0.30) * fp
        center = Vector((math.cos(angle) * radius, math.sin(angle) * radius * 0.8, rng.uniform(0.06, 0.14)))
        direction = Vector((math.cos(angle + rng.uniform(0.8, 1.8)), math.sin(angle + rng.uniform(0.8, 1.8)), rng.uniform(-0.05, 0.08)))
        direction.normalize()
        half = rng.uniform(0.24, 0.42) * (0.8 + 0.1 * SIZE)
        T.add_beam_between(
            "RubbleBeam_%02d" % index, center - direction * half, center + direction * half,
            rng.uniform(0.075, 0.12), rng.uniform(0.045, 0.075), "oak_dark" if index % 2 else "oak", bevel=0.012,
        )

    # Бочка на боку с золотыми обручами (для средних и больших построек).
    if SIZE >= 2:
        angle = rng.uniform(0.0, math.tau)
        barrel_radius = rng.uniform(0.13, 0.17) * (0.80 + 0.1 * SIZE)
        barrel_length = rng.uniform(0.38, 0.48) * (0.78 + 0.1 * SIZE)
        radius = fp * 0.26
        center = Vector((math.cos(angle) * radius, math.sin(angle) * radius * 0.85, barrel_radius + 0.03))
        axis = Vector((math.sin(angle + 0.5), -math.cos(angle + 0.5), 0.0))
        rotation = (math.pi * 0.5, 0.0, angle + 0.5)
        T.add_cylinder("RubbleBarrel", barrel_radius, barrel_length, tuple(center), "oak",
                       segments=20, bevel=0.015, rotation=rotation)
        for hoop_index, shift in enumerate((-0.31, 0.31)):
            T.add_cylinder("RubbleBarrelHoop_%d" % hoop_index, barrel_radius + 0.016, barrel_length * 0.09,
                           tuple(center + axis * barrel_length * shift), "gold", segments=20,
                           bevel=0.006, rotation=rotation)
        # Сломанная крышка-кругляш рядом.
        lid_center = center + Vector((-axis.y, axis.x, 0.0)) * barrel_radius * 2.3
        lid_center.z = 0.075
        T.add_cylinder("RubbleBarrelLid", barrel_radius * 0.92, 0.055, tuple(lid_center), "oak_dark",
                       segments=18, bevel=0.012, rotation=(0.16, 0.10, rng.uniform(0.0, math.tau)))

    # Низкий обломок стены у дальней грани (у 3x3 и 4x4).
    if SIZE >= 3:
        side = -1.0 if VARIANT == 1 else 1.0
        stubs = 3 + (1 if SIZE == 4 else 0)
        base_y = side * fp * 0.335
        for index in range(stubs):
            x = (-0.5 * (stubs - 1) * 0.38) + index * 0.38
            height = rng.uniform(0.28, 0.48) * (0.9 if index % 2 else 1.05)
            T.add_box("RubbleWallStub_%d" % index, (x, base_y + rng.uniform(-0.04, 0.04), height * 0.5),
                      (0.36, 0.28, height), "stone" if index % 2 else "trim", yaw=rng.uniform(-0.10, 0.10), bevel=0.022)
            T.add_box("RubbleWallStubCap_%d" % index, (x, base_y, height + 0.035),
                      (0.40, 0.32, 0.07), "trim", yaw=rng.uniform(-0.12, 0.12), bevel=0.016)

    # Обломки стен: золотые фрагменты, самоцветы и кусочки синей глазури.
    if SIZE == 1:
        for index in range(3):
            angle = rng.uniform(0.0, math.tau)
            position = (math.cos(angle) * fp * 0.32, math.sin(angle) * fp * 0.25, 0.10)
            T.add_sphere("RubbleGoldBit_%d" % index, 0.045, position, "gold", segments=14, rings=7)
            T.add_sphere("RubbleGemBit_%d" % index, 0.038,
                         (position[0] + 0.04, position[1] - 0.02, 0.085), "glass_blue", segments=14, rings=7)

    # Все объекты — под общий корень, чтобы сцена сохранялась одним ассетом.
    for obj in list(bpy.data.objects):
        if obj is root or obj.parent is not None:
            continue
        if obj.type in {"MESH", "CURVE"}:
            for collection in list(obj.users_collection):
                if collection != root.users_collection[0]:
                    collection.objects.unlink(obj)
                    root.users_collection[0].objects.link(obj)
            obj.parent = root
    return root


def main():
    parse_args()
    scene, camera = T.open_template()
    camera_before = T.camera_signature(camera)
    root = build_rubble()
    T.apply_pbr_materials()
    scale = 1.0 + 0.35 * SIZE
    T.setup_golden_hour_lighting(target_z=0.22, scale=scale)
    T.configure_render(scene, RES, SAMPLES, transparent=True)
    out_dir = HERE / "rubble_upgrade"
    out_dir.mkdir(parents=True, exist_ok=True)
    stem = "rubble_%d_%d" % (SIZE, VARIANT)
    scene.render.filepath = str(out_dir / (stem + ".png"))
    bpy.context.view_layer.update()
    camera_after = T.camera_signature(camera)
    if camera_after != camera_before:
        raise RuntimeError("camera changed: %s -> %s" % (camera_before, camera_after))
    root["size_cells"] = (SIZE, SIZE)
    root["variant"] = VARIANT
    root["camera_signature"] = str(camera_after)
    bpy.ops.wm.save_as_mainfile(filepath=str(out_dir / (stem + ".blend")), check_existing=False)
    bpy.ops.render.render(write_still=True)
    print("RUBBLE_SPRITE", SIZE, VARIANT, out_dir / (stem + ".png"))


main()
