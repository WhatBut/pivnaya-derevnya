"""Обновлённые спрайты декораций:кипарисы и оливы для игрового слоя.

Геометрия повторяет финальную карту 70 x 70 (build_map_upgrade.py), но
рендерится по одной на спрайт 1024 x 1024 штатной sprite-камерой 2:1,
поэтому якорь (128, 171) и масштаб совпадают со спрайтами построек.

Запуск:
    blender --background --factory-startup --python blender/build_decor_upgrade.py -- --kind cypress --variant 1
    blender --background --factory-startup --python blender/build_decor_upgrade.py -- --kind olive --variant 2
"""

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector


HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import tuscan_kit as T  # noqa: E402


OUT_DIR = HERE / "decor_upgrade"
KIND = "cypress"
VARIANT = 1
RES = 1024
SAMPLES = 64

CYPRESS_PROFILE = [
    (0.30, 0.085), (0.50, 0.170), (0.78, 0.265), (1.08, 0.330),
    (1.45, 0.350), (1.85, 0.315), (2.20, 0.255), (2.50, 0.185),
    (2.75, 0.125), (2.93, 0.070), (3.04, 0.020), (3.07, 0.0),
]


def parse_args():
    global KIND, VARIANT, RES, SAMPLES
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    index = 0
    while index < len(argv):
        key, value = argv[index], argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--kind":
            KIND = value
        elif key == "--variant":
            VARIANT = int(value)
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        index += 2


def displaced_lathe(name, profile, material, noise_scale, strength, segments=18, bevel=0.008):
    obj = T.add_lathe_vertical(name, (0.0, 0.0), profile, material, segments=segments, bevel=bevel)
    texture = bpy.data.textures.new(name + "_Clouds", type="CLOUDS")
    texture.noise_scale = noise_scale
    texture.noise_depth = 2
    modifier = obj.modifiers.new("NeedleVariation", "DISPLACE")
    modifier.texture = texture
    modifier.strength = strength
    modifier.mid_level = 0.5
    modifier.texture_coords = "LOCAL"
    return obj


def build_cypress(variant):
    _, root = T.begin_asset("CypressDecor")
    index = variant - 1
    rng = random.Random(3100 + index * 37)
    height_scale = 0.93 + (index * 7 % 17) / 100.0
    width_scale = 0.96 + (index * 5 % 11) / 100.0
    tree_matrix = (
        Matrix.Rotation(rng.uniform(0.0, math.tau), 4, "Z")
        @ Matrix.Diagonal((height_scale * width_scale, height_scale * width_scale, height_scale, 1.0))
    )
    core = displaced_lathe("CypressCore", CYPRESS_PROFILE, "cypress", 0.46, 0.050, segments=24)
    core.matrix_world = tree_matrix
    trunk = T.add_lathe_vertical(
        "CypressTrunk", (0.0, 0.0),
        [(0.0, 0.160), (0.10, 0.105), (0.48, 0.080), (0.92, 0.050)],
        "oak_dark", segments=12, bevel=0.008,
    )
    trunk.matrix_world = tree_matrix
    lobe_profile = [(z * 0.86, radius * 0.70) for z, radius in CYPRESS_PROFILE]
    lobes = []
    for lobe_index in range(6):
        angle = lobe_index * math.tau / 6.0 + rng.uniform(-0.28, 0.28) + index * 0.37
        radial = Vector((math.cos(angle), math.sin(angle), 0.0))
        offset = Vector((
            radial.x * rng.uniform(0.16, 0.23),
            radial.y * rng.uniform(0.16, 0.23),
            rng.uniform(0.08, 0.22),
        ))
        lobe_matrix = (
            Matrix.Translation(offset)
            @ Matrix.Rotation(rng.uniform(-0.16, 0.16), 4, "Z")
            @ Matrix.Diagonal((
                rng.uniform(0.78, 0.96), rng.uniform(0.78, 0.96), rng.uniform(0.86, 1.04), 1.0,
            ))
        )
        material = "cypress_light" if (lobe_index + index) % 2 == 0 else "cypress"
        light = material == "cypress_light"
        lobe = displaced_lathe(
            "CypressLobe%d" % lobe_index, lobe_profile, material,
            0.30 if light else 0.34, 0.036 if light else 0.040, segments=16,
        )
        lobe.matrix_world = tree_matrix @ lobe_matrix
        lobes.append(lobe)
    for obj in [core, trunk] + lobes:
        obj.parent = root
    T.setup_golden_hour_lighting(target_z=1.65, scale=1.2)


def build_olive(variant):
    _, root = T.begin_asset("OliveDecor")
    index = variant - 1
    rng = random.Random(7200 + index * 29)
    s = 0.93 + (index * 11 % 16) / 100.0
    ws = 0.94 + (index * 7 % 12) / 100.0
    trunk = T.add_lathe_vertical(
        "OliveTrunk", (0.0, 0.0),
        [
            (0.0, 0.0), (0.035 * s, 0.255 * s * ws), (0.18 * s, 0.145 * s * ws),
            (0.52 * s, 0.165 * s * ws), (0.84 * s, 0.110 * s * ws), (1.02 * s, 0.040 * s * ws),
        ],
        "oak", segments=12, bevel=0.018,
    )
    trunk.parent = root
    trunk_top = Vector((0.0, 0.0, 0.88 * s))
    branch_ends = [
        Vector((0.56 * s, -0.24 * s, 1.42 * s)),
        Vector((-0.48 * s, 0.33 * s, 1.47 * s)),
        Vector((0.04 * s, 0.57 * s, 1.58 * s)),
        Vector((-0.62 * s, -0.28 * s, 1.34 * s)),
    ]
    branch_objs = []
    for branch_index, endpoint in enumerate(branch_ends):
        branch = T.add_cylinder_between(
            "OliveBranch%d" % branch_index, trunk_top, endpoint, 0.060 * s, "oak_dark", segments=8,
        )
        branch.parent = root
        branch_objs.append(branch)
    tree_matrix = (
        Matrix.Rotation(rng.uniform(0.0, math.tau), 4, "Z")
        @ Matrix.Diagonal((s * ws, s * ws, s, 1.0))
    )
    cluster_specs = [
        (0.00, 0.04, 1.74, 0.72), (0.58, -0.28, 1.62, 0.60), (-0.56, -0.18, 1.63, 0.62),
        (0.18, 0.57, 1.68, 0.63), (-0.28, -0.57, 1.58, 0.57), (0.39, -0.50, 1.92, 0.55),
        (-0.38, 0.50, 1.86, 0.57), (0.04, 0.06, 2.08, 0.58), (0.62, 0.26, 1.88, 0.49),
        (-0.62, 0.24, 1.80, 0.50),
    ]
    clusters = []
    for cluster_index, (cx, cy, cz, radius) in enumerate(cluster_specs):
        jitter = Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), rng.uniform(-0.04, 0.04)))
        matrix = (
            tree_matrix
            @ Matrix.Translation(Vector((cx, cy, cz)) + jitter)
            @ Matrix.Rotation(rng.uniform(0.0, math.tau), 4, "Z")
            @ Matrix.Diagonal((radius * 2.0 * ws, radius * 2.0 * ws, radius * 2.0 * 0.80, 1.0))
        )
        material = "olive_light" if cluster_index % 3 == 0 else "olive"
        cluster = T.add_sphere(
            "OliveCluster%d" % cluster_index, 0.5, (0.0, 0.0, 0.0), material, segments=14, rings=8,
        )
        cluster.matrix_world = matrix
        cluster.parent = root
        clusters.append(cluster)
    T.setup_golden_hour_lighting(target_z=1.55, scale=1.5)


def main():
    parse_args()
    if KIND not in {"cypress", "olive"} or VARIANT not in {1, 2, 3}:
        raise RuntimeError("kind=cypress|olive, variant=1..3")
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    scene, camera = T.open_template()
    if KIND == "cypress":
        build_cypress(VARIANT)
    else:
        build_olive(VARIANT)
    T.apply_pbr_materials()
    T.configure_render(scene, RES, SAMPLES, transparent=True)
    blend_path = OUT_DIR / ("%s_%d.blend" % (KIND, VARIANT))
    render_path = OUT_DIR / ("%s_%d.png" % (KIND, VARIANT))
    scene.render.filepath = str(render_path)
    root = bpy.data.objects.get("CypressDecor_Root") or bpy.data.objects.get("OliveDecor_Root")
    if root is not None:
        root["kind"] = KIND
        root["variant"] = VARIANT
        root["purpose"] = "decor sprite, same camera as buildings"
    bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    bpy.ops.render.render(write_still=True)
    print("DECOR_RENDER", render_path)
    print("DECOR_BLEND", blend_path)


main()
