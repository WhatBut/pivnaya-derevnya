"""3D-модели четырёх воинов «Пивной деревни» и кадры их анимации.

Пайплайн повторяет здания:
    blocking  -> 01_blocking  (глиняный блокинг, только крупные формы)
    instances -> 02_instances (добавлены мелкие детали: заклёпки, швы, пряжки)
    pbr       -> 03_pbr       (процедурные PBR-материалы: кожа, ткань, металл)
    lighting  -> 04_lighting  (золотой час кита + финальный рендер)

Камера, масштаб и якорь — общие со спрайтами построек: ортографическая
изометрия 2:1, основание персонажа в начале координат (0, 0, 0), в тексте
512 x 512 якорь (256, 342). Персонаж собран из жёстких частей на иерархии
пустышек-суставов: Actor -> Hips -> ArmL/ArmR/Head, отдельные LegL/LegR.
Это позволяет без арматуры ставить позы для кадров анимации.

Режимы запуска:
    blender --background --factory-startup --python blender/build_warriors.py -- --warrior kirill --stage lighting
    blender --background --factory-startup --python blender/build_warriors.py -- --warrior kirill --stage animation

В режиме animation финальная сцена сохраняется как 05_animation.blend, а в
blender/unit_upgrade/frames/<вид>/ рендерятся кадры:
    <вид>_d<0..3>_<idle|walk|attack|ability|death>_<номер>.png
Их затем собирает tools/pack_warrior_animations.py в спрайт-листы.

Направления (модель по умолчанию смотрит в 3D +X, камера в (+X, -Y)):
    0 — вниз-вправо (взгляд +X), 1 — вниз-влево (модель повёрнута к -Y),
    2 — вверх-влево (модель к -X), 3 — вверх-вправо (модель к +Y).
"""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector


HERE = Path(__file__).resolve().parent
if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))
import tuscan_kit as T  # noqa: E402


WARRIOR = "kirill"
STAGE = "blocking"
RES = 1024
SAMPLES = 48
FRAME_RES = 384
FRAME_SAMPLES = 16
ONLY_STATE = ""
ONLY_DIR = -1
ONLY_FRAME = -1

OUT_DIR = HERE / "unit_upgrade"
FRAME_DIR = OUT_DIR / "frames"

STAGE_FILES = {
    "blocking": "01_blocking",
    "instances": "02_instances",
    "pbr": "03_pbr",
    "lighting": "04_lighting",
    "animation": "05_animation",
}
STATES = ("idle", "walk", "attack", "ability", "death")
STATE_FRAMES = {"idle": 4, "walk": 6, "attack": 6, "ability": 6, "death": 6}
# dir index -> поворот Facing вокруг Z (модель смотрит в 3D +X)
DIR_ANGLES = {0: 0.0, 1: -math.pi * 0.5, 2: math.pi, 3: math.pi * 0.5}


# ---------------------------------------------------------------------------
# Материалы воинов
# ---------------------------------------------------------------------------

WARRIOR_MATERIALS = {
    # ключ: (цвет, roughness, metallic, набор PBR-цветов, масштаб шума)
    "skin": ("#D7A074", 0.62, 0.0, [(0.18, "#BE8558"), (0.48, "#D6A074"), (0.78, "#E7B68B")], 19.0),
    "skin_shade": ("#AD7952", 0.66, 0.0, [(0.20, "#8E5E3B"), (0.55, "#B17C55"), (0.85, "#C99369")], 21.0),
    "hair_brown": ("#5B3A23", 0.72, 0.0, [(0.15, "#3A2214"), (0.50, "#5D3B23"), (0.85, "#7B5131")], 24.0),
    "hair_red": ("#9D502B", 0.72, 0.0, [(0.15, "#6F3418"), (0.48, "#A3552C"), (0.85, "#C97243")], 24.0),
    "leather": ("#734B2D", 0.68, 0.0, [(0.15, "#4A2E19"), (0.50, "#75502F"), (0.85, "#94704A")], 18.0),
    "leather_dark": ("#3F2919", 0.74, 0.0, [(0.15, "#2B1B0F"), (0.55, "#48301D"), (0.85, "#61432A")], 20.0),
    "steel": ("#9DA5A9", 0.38, 0.72, [(0.15, "#6C777D"), (0.48, "#A5AEB2"), (0.82, "#D2D8DA")], 16.0),
    "steel_light": ("#C9D0D2", 0.32, 0.80, [(0.15, "#929DA2"), (0.50, "#C8D0D3"), (0.85, "#EEF2F3")], 14.0),
    "steel_dark": ("#4B545A", 0.48, 0.62, [(0.15, "#2E3438"), (0.55, "#515A60"), (0.88, "#737E84")], 18.0),
    "cork": ("#CFAD7C", 0.82, 0.0, [(0.15, "#A98252"), (0.48, "#D2B07D"), (0.82, "#E5C899")], 48.0),
    "cloth_red": ("#8F3C2D", 0.86, 0.0, [(0.15, "#67271D"), (0.50, "#934032"), (0.85, "#B65743")], 30.0),
    "cloth_white": ("#E1D3B9", 0.86, 0.0, [(0.18, "#C2B194"), (0.52, "#E1D3B9"), (0.84, "#F0E5CF")], 32.0),
    "cloth_green": ("#4D6640", 0.86, 0.0, [(0.15, "#32452B"), (0.52, "#4F6941"), (0.85, "#6D8658")], 28.0),
    "cloth_green_dark": ("#34462E", 0.88, 0.0, [(0.15, "#23301F"), (0.55, "#364930"), (0.88, "#4A5F40")], 30.0),
    "cloth_blue": ("#3F6C98", 0.84, 0.0, [(0.15, "#294A6C"), (0.50, "#42729F"), (0.85, "#5D8DB9")], 28.0),
    "cloth_blue_dark": ("#27425F", 0.86, 0.0, [(0.15, "#192B40"), (0.52, "#294665"), (0.86, "#3A5C80")], 30.0),
    "plume": ("#4B8FC4", 0.82, 0.0, [(0.15, "#2E618B"), (0.50, "#4A8EC4"), (0.85, "#73B2DE")], 34.0),
    "ink": ("#1C1612", 0.62, 0.0, [(0.20, "#0D0A08"), (0.60, "#221A14"), (0.90, "#34281E")], 26.0),
    "foam": ("#EFE2C6", 0.58, 0.0, [(0.15, "#D4C19E"), (0.50, "#EFE2C6"), (0.85, "#FFF7E6")], 38.0),
    "cloth_grey": ("#77736A", 0.86, 0.0, [(0.15, "#524E46"), (0.52, "#787369"), (0.86, "#969084")], 30.0),
}


def _mix_hex(color, other, amount):
    color = color.lstrip("#")
    other = other.lstrip("#")
    parts = []
    for index in range(3):
        a = int(color[index * 2:index * 2 + 2], 16)
        b = int(other[index * 2:index * 2 + 2], 16)
        parts.append("%02X" % int(round(a * (1.0 - amount) + b * amount)))
    return "#" + "".join(parts)


def install_warrior_palette(stage):
    """Кладёт материалы воина в палитру кита под теми же ключами.

    blocking/instances — глина; pbr/lighting — процедурные PBR. После сборки
    T.apply_pbr_materials() заменит общие ключи кита, а WAR_* останутся.
    """
    palette = T.STATE["palette"]
    if stage in {"blocking", "instances"}:
        for key, spec in WARRIOR_MATERIALS.items():
            color, roughness, metallic, _colors, _scale = spec
            clay_color = _mix_hex(color, "#CFC5B4", 0.34 if stage == "blocking" else 0.20)
            palette[key] = T._make_blocking_material(
                "WAR_%s_%s" % (key, stage), clay_color,
                0.88 if stage == "blocking" else 0.72,
                0.0 if stage == "blocking" else min(metallic, 0.45),
            )
        return
    for key, spec in WARRIOR_MATERIALS.items():
        _color, _roughness, metallic, colors, scale = spec
        is_metal = metallic > 0.3
        is_cloth = key.startswith("cloth_") or key in {"plume", "foam", "cork"}
        palette[key] = T.make_noise_pbr(
            "WAR_%s_PBR" % key, colors,
            noise_scale=scale,
            noise_detail=5.0 if is_metal else 4.0,
            distortion=0.18 if is_metal else 0.32,
            metallic_range=(max(0.35, metallic - 0.30), min(0.98, metallic + 0.22)) if is_metal else None,
            metallic=0.0 if is_metal else 0.0,
            roughness_range=(0.24, 0.42) if is_metal else ((0.80, 0.94) if is_cloth else (0.50, 0.68)),
            bump_strength=0.025 if is_metal else 0.075,
            bump_distance=0.002 if is_metal else 0.0035,
            bump_scale=110.0 if is_metal else 70.0,
            bump_detail=2.5,
            mapping_scale=(5.0, 5.0, 3.0) if key.startswith("hair") else None,
            coat=0.18 if is_metal else 0.0,
            coat_roughness=0.14,
        )


# ---------------------------------------------------------------------------
# Иерархия и примитивы
# ---------------------------------------------------------------------------

class Rig:
    def __init__(self, kind):
        self.kind = kind
        self.pivots = {}
        self.base = {}
        self.height = 1.5


def add_pivot(rig, name, parent, location, rotation=(0.0, 0.0, 0.0)):
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = "PLAIN_AXES"
    obj.empty_display_size = 0.04
    T.STATE["collection"].objects.link(obj)
    obj.parent = parent
    obj.location = location
    obj.rotation_euler = rotation
    rig.pivots[name] = obj
    return obj


def sphere(name, center, radii, material, parent, segments=20, rings=12):
    if isinstance(radii, (int, float)):
        radii = (radii, radii, radii)
    return T.add_sphere(name, 1.0, center, material, segments=segments, rings=rings, scale=radii, parent=parent)


def box(name, center, dims, material, parent, bevel=0.012):
    return T.add_box(name, center, dims, material, bevel=bevel, parent=parent)


def cyl(name, center, radius, depth, material, parent, axis="z", segments=20, bevel=0.0):
    rotation = (0.0, 0.0, 0.0)
    if axis == "x":
        rotation = (0.0, math.pi * 0.5, 0.0)
    elif axis == "y":
        rotation = (math.pi * 0.5, 0.0, 0.0)
    return T.add_cylinder(
        name, radius, depth, center, material, segments=segments, bevel=bevel,
        rotation=rotation, parent=parent,
    )


def beam(name, a, b, radius, material, parent, segments=8):
    return T.add_cylinder_between(name, a, b, radius, material, segments=segments, parent=parent)


def ring(name, center, radius, thickness, material, parent, normal="z", major=28):
    """Тор: normal='z' — горизонтальный; normal='x' — в плоскости YZ."""
    if normal == "z":
        return T.add_torus_horizontal(name, center, radius, thickness, material, major_segments=major, parent=parent)
    obj = T.add_torus_xz(name, (0.0, 0.0, 0.0), radius, thickness, material, major_segments=major, parent=parent)
    obj.location = center
    obj.rotation_euler = (0.0, 0.0, math.pi * 0.5)
    return obj


def lathe(name, rings, material, parent, scale=(1.0, 1.0, 1.0), segments=24, bevel=0.0):
    obj = T.add_lathe_vertical(name, (0.0, 0.0), rings, material, segments=segments, bevel=bevel, parent=parent)
    obj.scale = scale
    return obj


def rivets(prefix, centers, radius, material, parent, detail=True):
    if not detail:
        return
    for index, center in enumerate(centers):
        sphere("%s_%02d" % (prefix, index), center, radius, material, parent, segments=10, rings=6)


def buttons(prefix, centers, radius, material, parent, detail=True):
    rivets(prefix, centers, radius, material, parent, detail)


def build_rig(kind):
    T.begin_asset("Warrior_%s" % kind.capitalize())
    root = T.STATE["root"]
    rig = Rig(kind)
    rig.root = root
    facing = add_pivot(rig, "Facing", root, (0.0, 0.0, 0.0))
    actor = add_pivot(rig, "Actor", facing, (0.0, 0.0, 0.0))
    rig.pivots["Actor"] = actor
    return rig


def finish_rig(rig, hip_z, base_rotations, height):
    hips = add_pivot(rig, "Hips", rig.pivots["Actor"], (0.0, 0.0, hip_z))
    rig.pivots["Hips"] = hips
    rig.hip_z = hip_z
    rig.height = height
    for name, rotation in base_rotations.items():
        if name in rig.pivots:
            rig.pivots[name].rotation_euler = rotation
    for name, obj in rig.pivots.items():
        rig.base[name] = (obj.location.copy(), obj.rotation_euler.copy(), obj.scale.copy())
    return hips


def make_materials_common():
    # Удобные локальные ссылки; материалы создаются после open_template().
    return {key: key for key in T.STATE["palette"].keys()}


# ---------------------------------------------------------------------------
# Кирилл — коренастый щитоносец с крышкой-щитом от бочки
# ---------------------------------------------------------------------------

def build_kirill(rig, detail):
    actor = rig.pivots["Actor"]
    hip_z = 0.58
    hips = add_pivot(rig, "Hips", actor, (0.0, 0.0, hip_z))
    rig.pivots["Hips"] = hips

    # Ноги.
    for side, material, boot_mat in ((-1.0, "fabric_cream", "leather"), (1.0, "fabric_cream", "leather_dark")):
        leg = add_pivot(rig, "LegL" if side > 0 else "LegR", actor, (0.0, side * 0.125, hip_z))
        box("KirillBreeches", (0.0, 0.0, -0.23), (0.155, 0.175, 0.38), material, leg, bevel=0.035)
        sphere("KirillKnee", (0.045, 0.0, -0.35), (0.085, 0.085, 0.075), "steel", leg, segments=14, rings=8)
        box("KirillBootLeg", (0.0, 0.0, -0.50), (0.17, 0.185, 0.18), boot_mat, leg, bevel=0.025)
        box("KirillBootToe", (0.075, 0.0, -0.545), (0.235, 0.185, 0.11), boot_mat, leg, bevel=0.035)
        box("KirillBootSole", (0.07, 0.0, -0.595), (0.25, 0.195, 0.035), "leather_dark", leg, bevel=0.012)
        if detail:
            box("KirillBootCuff", (0.0, 0.0, -0.405), (0.185, 0.20, 0.055), "leather", leg, bevel=0.02)

    # Торс: стёганый камзол, кожаный пояс, табард.
    lathe("KirillGambeson", [(0.03, 0.19), (0.10, 0.235), (0.30, 0.235), (0.44, 0.20), (0.50, 0.14)],
          "fabric_cream", hips, scale=(0.82, 1.16, 1.0))
    lathe("KirillChestPlate", [(0.30, 0.20), (0.39, 0.22), (0.46, 0.19), (0.49, 0.15)],
          "steel", hips, scale=(0.83, 1.16, 1.0))
    box("KirillTabard", (0.205, 0.0, 0.24), (0.035, 0.27, 0.36), "cloth_red", hips, bevel=0.015)
    box("KirillTabardStripe", (0.228, 0.0, 0.24), (0.012, 0.075, 0.35), "gold", hips, bevel=0.006)
    ring("KirillBelt", (0.0, 0.0, 0.115), 0.235, 0.032, "leather", hips, major=24)
    box("KirillBeltBuckle", (0.245, 0.0, 0.115), (0.035, 0.095, 0.09), "gold", hips, bevel=0.018)
    if detail:
        for z_value in (0.18, 0.28, 0.38):
            box("KirillQuiltSeam", (0.198, 0.0, z_value), (0.010, 0.34, 0.012), "leather", hips, bevel=0.004)
        buttons("KirillChestRivet", [(0.235, -0.11, 0.42), (0.235, 0.11, 0.42),
                                     (0.225, -0.12, 0.34), (0.225, 0.12, 0.34)], 0.022, "gold", hips)
        box("KirillChestCrest", (0.245, 0.0, 0.42), (0.02, 0.085, 0.14), "gold", hips, bevel=0.012)
        # Набедренные кожаные пластины.
        for side in (-1.0, 1.0):
            box("KirillTasset", (0.11, side * 0.20, 0.02), (0.15, 0.08, 0.17), "leather", hips, bevel=0.025)

    # Шея и голова.
    cyl("KirillNeck", (0.0, 0.0, 0.535), 0.068, 0.13, "skin_shade", hips, segments=14)
    head = add_pivot(rig, "Head", hips, (0.0, 0.0, 0.56))
    rig.pivots["Head"] = head
    sphere("KirillHead", (0.005, 0.0, 0.17), (0.145, 0.155, 0.165), "skin", head, segments=24, rings=16)
    sphere("KirillNose", (0.152, 0.0, 0.155), (0.042, 0.038, 0.045), "skin_shade", head, segments=12, rings=8)
    for side in (-1.0, 1.0):
        sphere("KirillEar", (0.0, side * 0.155, 0.15), (0.035, 0.028, 0.05), "skin_shade", head, segments=10, rings=6)
        sphere("KirillEyeWhite", (0.135, side * 0.058, 0.205), (0.020, 0.026, 0.020), "ivory", head, segments=10, rings=6)
        sphere("KirillEye", (0.150, side * 0.058, 0.205), 0.012, "ink", head, segments=10, rings=6)
        box("KirillBrow", (0.146, side * 0.060, 0.235), (0.025, 0.075, 0.025), "hair_brown", head, bevel=0.008)
        sphere("KirillMoustache", (0.145, side * 0.060, 0.095), (0.035, 0.065, 0.028), "hair_brown", head, segments=12, rings=8)
    # Борода.
    sphere("KirillBeardChin", (0.105, 0.0, 0.015), (0.075, 0.12, 0.105), "hair_brown", head, segments=18, rings=12)
    if detail:
        for side in (-1.0, 1.0):
            sphere("KirillBeardSide", (0.035, side * 0.105, 0.045), (0.065, 0.055, 0.10), "hair_brown", head, segments=14, rings=8)
        sphere("KirillHairBack", (-0.085, 0.0, 0.145), (0.10, 0.155, 0.11), "hair_brown", head, segments=18, rings=10)

    # Шлем-котелок с золотым обручем и гребнем.
    cyl("KirillHelmBrim", (0.005, 0.0, 0.288), 0.275, 0.032, "steel", head, segments=28, bevel=0.012)
    lathe("KirillHelmDome", [(0.288, 0.225), (0.328, 0.212), (0.378, 0.17), (0.418, 0.09), (0.438, 0.0)],
          "steel", head, segments=28)
    ring("KirillHelmBand", (0.005, 0.0, 0.293), 0.272, 0.018, "gold", head, normal="z", major=28)
    ring("KirillHelmCrest", (0.005, 0.0, 0.368), 0.09, 0.022, "gold", head, normal="x", major=20)
    box("KirillHelmTop", (0.005, 0.0, 0.455), (0.055, 0.10, 0.055), "gold", head, bevel=0.02)
    if detail:
        rivets("KirillHelmRivet", [(0.21, -0.18, 0.303), (0.21, 0.18, 0.303),
                                   (-0.20, -0.18, 0.303), (-0.20, 0.18, 0.303)], 0.02, "gold", head)

    # Руки. Правая — с коротким клювастым молотом, левая — с крышкой-щитом.
    arm_r = add_pivot(rig, "ArmR", hips, (0.02, -0.275, 0.425))
    arm_l = add_pivot(rig, "ArmL", hips, (0.02, 0.275, 0.425))
    rig.pivots["ArmR"] = arm_r
    rig.pivots["ArmL"] = arm_l
    for side, arm in ((-1.0, arm_r), (1.0, arm_l)):
        sph = sphere("KirillPauldron", (0.0, 0.0, 0.0), (0.115, 0.135, 0.105), "steel", arm, segments=18, rings=10)
        box("KirillUpperArm", (0.0, 0.0, -0.16), (0.125, 0.145, 0.28), "fabric_cream", arm, bevel=0.038)
        box("KirillVambrace", (0.0, 0.0, -0.345), (0.105, 0.12, 0.20), "steel_dark", arm, bevel=0.025)
        sphere("KirillHand", (0.0, 0.0, -0.48), (0.065, 0.07, 0.075), "skin", arm, segments=14, rings=8)
        if detail:
            sphere("KirillPauldronTop", (0.0, 0.0, 0.055), (0.092, 0.11, 0.055), "steel_light", arm, segments=16, rings=8)
            rivets("KirillPauldronRivet", [(0.085, -0.09, 0.03), (0.085, 0.09, 0.03)], 0.016, "gold", arm)

    # Молот в правой руке (продолжает предплечье вниз).
    weapon_pivot = add_pivot(rig, "Weapon", arm_r, (0.0, 0.0, -0.48))
    rig.pivots["Weapon"] = weapon_pivot
    cyl("KirillMalletHandle", (0.0, 0.0, -0.19), 0.026, 0.42, "oak", weapon_pivot, segments=10)
    box("KirillMalletHead", (0.0, 0.0, -0.405), (0.26, 0.14, 0.15), "steel", weapon_pivot, bevel=0.03)
    box("KirillMalletFace", (0.125, 0.0, -0.405), (0.035, 0.165, 0.175), "gold", weapon_pivot, bevel=0.014)
    box("KirillMalletTop", (0.0, 0.0, -0.33), (0.17, 0.10, 0.03), "gold", weapon_pivot, bevel=0.012)

    # Крышка-щит от бочки на левой руке. Pivot компенсирует подъём руки,
    # поэтому плоскость щита остаётся вертикальной.
    shield = add_pivot(rig, "Shield", arm_l, (0.0, -0.17, -0.36))
    rig.pivots["Shield"] = shield
    cyl("KirillShieldBody", (0.008, 0.0, 0.0), 0.36, 0.06, "oak", shield, axis="x", segments=36, bevel=0.012)
    for index in range(-2, 3):
        y = float(index) * 0.115
        chord = 2.0 * math.sqrt(max(0.0, 0.33 * 0.33 - y * y))
        box("KirillShieldBoard", (0.041, y, 0.0), (0.012, 0.016, chord), "oak_dark", shield, bevel=0.004)
    box("KirillShieldStudBand", (0.045, 0.0, 0.0), (0.018, 0.68, 0.028), "steel_dark", shield, bevel=0.006)
    ring("KirillShieldRim", (0.055, 0.0, 0.0), 0.356, 0.026, "gold", shield, normal="x", major=40)
    ring("KirillShieldInnerBand", (0.060, 0.0, 0.0), 0.295, 0.012, "steel_dark", shield, normal="x", major=36)
    sphere("KirillShieldBoss", (0.070, 0.0, 0.0), (0.05, 0.10, 0.10), "steel", shield, segments=18, rings=10)
    # Золотая кружка на гербе.
    box("KirillShieldMug", (0.120, 0.0, 0.0), (0.024, 0.085, 0.10), "ivory", shield, bevel=0.012)
    ring("KirillShieldMugHandle", (0.120, 0.065, 0.005), 0.045, 0.011, "ivory", shield, normal="x", major=18)
    if detail:
        rivets("KirillShieldRivet", [(0.082, 0.30 * math.cos(a), 0.30 * math.sin(a))
                                     for a in [i * math.pi * 2 / 8 for i in range(8)]], 0.022, "gold", shield)
    # Разворот нижней части туловища: подсумок с кружкой.
    box("KirillPouch", (0.20, -0.16, 0.06), (0.06, 0.10, 0.11), "leather", hips, bevel=0.025)

    base = {
        "ArmR": (-0.16, 0.12, 0.0),
        "ArmL": (0.10, -1.25, 0.0),
        "Shield": (0.0, 1.25, 0.0),
        "Weapon": (0.0, 0.0, 0.0),
    }
    finish_rig(rig, hip_z, base, 1.65)


# ---------------------------------------------------------------------------
# Егор — стрелок пробками: синий камзол, берет с пером, арбалет
# ---------------------------------------------------------------------------

def build_egor(rig, detail):
    actor = rig.pivots["Actor"]
    hip_z = 0.70
    hips = add_pivot(rig, "Hips", actor, (0.0, 0.0, hip_z))
    rig.pivots["Hips"] = hips

    for side, material, boot_mat in ((-1.0, "leather_dark", "leather"), (1.0, "leather_dark", "leather_dark")):
        leg = add_pivot(rig, "LegL" if side > 0 else "LegR", actor, (0.0, side * 0.105, hip_z))
        box("EgorThigh", (0.0, 0.0, -0.2), (0.145, 0.155, 0.36), material, leg, bevel=0.035)
        box("EgorBootCalf", (0.0, 0.0, -0.49), (0.155, 0.17, 0.30), boot_mat, leg, bevel=0.025)
        box("EgorBootToe", (0.065, 0.0, -0.64), (0.225, 0.17, 0.09), boot_mat, leg, bevel=0.032)
        box("EgorBootSole", (0.06, 0.0, -0.69), (0.24, 0.18, 0.028), "leather_dark", leg, bevel=0.01)
        if detail:
            ring("EgorBootCuff", (0.0, 0.0, -0.345), 0.092, 0.022, "leather", leg, normal="z", major=18)

    # Синий камзол.
    lathe("EgorJerkin", [(0.02, 0.165), (0.13, 0.185), (0.33, 0.21), (0.46, 0.19), (0.51, 0.13)],
          "cloth_blue", hips, scale=(0.86, 1.04, 1.0))
    box("EgorShirtFront", (0.178, 0.0, 0.34), (0.022, 0.10, 0.32), "cloth_white", hips, bevel=0.01)
    if detail:
        buttons("EgorButton", [(0.198, 0.0, 0.22), (0.200, 0.0, 0.30), (0.200, 0.0, 0.38), (0.195, 0.0, 0.46)],
                0.022, "gold", hips)
    ring("EgorBelt", (0.0, 0.0, 0.125), 0.19, 0.026, "leather", hips, major=24)
    box("EgorBuckle", (0.195, 0.0, 0.125), (0.03, 0.075, 0.075), "gold", hips, bevel=0.016)
    box("EgorJerkinHem", (0.0, 0.0, 0.035), (0.32, 0.37, 0.035), "cloth_blue_dark", hips, bevel=0.02)

    # Шея, голова, лицо.
    cyl("EgorNeck", (0.0, 0.0, 0.53), 0.06, 0.12, "skin_shade", hips, segments=14)
    head = add_pivot(rig, "Head", hips, (0.0, 0.0, 0.55))
    rig.pivots["Head"] = head
    sphere("EgorHead", (0.005, 0.0, 0.17), (0.145, 0.14, 0.17), "skin", head, segments=24, rings=16)
    sphere("EgorNose", (0.148, 0.0, 0.155), (0.05, 0.032, 0.04), "skin_shade", head, segments=12, rings=8)
    for side in (-1.0, 1.0):
        sphere("EgorEar", (0.0, side * 0.14, 0.15), (0.03, 0.026, 0.048), "skin_shade", head, segments=10, rings=6)
        sphere("EgorEyeWhite", (0.132, side * 0.052, 0.205), (0.018, 0.022, 0.018), "ivory", head, segments=10, rings=6)
        sphere("EgorEye", (0.146, side * 0.052, 0.205), 0.011, "ink", head, segments=10, rings=6)
        box("EgorBrow", (0.143, side * 0.052, 0.23), (0.023, 0.062, 0.021), "hair_brown", head, bevel=0.007)
        sphere("EgorMoustache", (0.140, side * 0.047, 0.105), (0.03, 0.055, 0.022), "hair_brown", head, segments=12, rings=8)
    sphere("EgorGoatee", (0.105, 0.0, 0.03), (0.055, 0.055, 0.085), "hair_brown", head, segments=14, rings=8)
    if detail:
        sphere("EgorHairBack", (-0.07, 0.0, 0.14), (0.11, 0.145, 0.13), "hair_brown", head, segments=18, rings=10)
        for side in (-1.0, 1.0):
            sphere("EgorSideburn", (0.02, side * 0.128, 0.12), (0.055, 0.025, 0.09), "hair_brown", head, segments=12, rings=8)

    # Берет, сдвинутый набок, с пером.
    sphere("EgorBeret", (-0.015, 0.015, 0.325), (0.235, 0.225, 0.075), "cloth_blue", head, segments=28, rings=12)
    ring("EgorBeretBand", (0.0, 0.0, 0.295), 0.198, 0.028, "cloth_blue_dark", head, normal="z", major=26)
    sphere("EgorBeretButton", (0.06, -0.05, 0.39), 0.026, "gold", head, segments=12, rings=8)
    feather_quill = "ivory" if not detail else "cloth_white"
    for index in range(3):
        t = float(index)
        sphere("EgorFeather", (-0.03 - 0.04 * t, 0.06 + 0.03 * t, 0.48 + 0.07 * t),
               (0.145 - 0.03 * t, 0.035, 0.045), feather_quill, head, segments=14, rings=8)
    beam("EgorFeatherQuill", (-0.02, 0.05, 0.40), (-0.06, 0.09, 0.66), 0.008, "gold", head, segments=6)

    # Колчан с пробками за спиной.
    quiver = cyl("EgorQuiver", (-0.225, 0.03, 0.31), 0.092, 0.52, "leather", hips, segments=20)
    quiver.rotation_euler = (0.0, 0.28, 0.0)
    ring("EgorQuiverBandLow", (0.0, 0.0, -0.15), 0.095, 0.018, "steel", quiver, normal="z", major=20)
    ring("EgorQuiverBandHigh", (0.0, 0.0, 0.17), 0.095, 0.018, "gold", quiver, normal="z", major=20)
    for index in range(4):
        angle = index * math.tau / 4.0 + 0.4
        cx, cy = math.cos(angle) * 0.038, math.sin(angle) * 0.038
        cyl("EgorQuiverCork", (cx, cy, 0.33), 0.031, 0.15, "cork", quiver, segments=12)
        sphere("EgorQuiverCorkTop", (cx, cy, 0.405), (0.045, 0.045, 0.035), "cork", quiver, segments=12, rings=8)
    if detail:
        ring("EgorQuiverMouth", (0.0, 0.0, 0.26), 0.094, 0.017, "leather_dark", quiver, normal="z", major=20)

    # Руки.
    arm_r = add_pivot(rig, "ArmR", hips, (0.01, -0.225, 0.43))
    arm_l = add_pivot(rig, "ArmL", hips, (0.01, 0.225, 0.43))
    rig.pivots["ArmR"] = arm_r
    rig.pivots["ArmL"] = arm_l
    for side, arm in ((-1.0, arm_r), (1.0, arm_l)):
        sphere("EgorShoulder", (0.0, 0.0, 0.0), (0.085, 0.105, 0.095), "cloth_blue_dark", arm, segments=18, rings=10)
        box("EgorSleeve", (0.0, 0.0, -0.17), (0.10, 0.115, 0.29), "cloth_blue", arm, bevel=0.035)
        box("EgorGlove", (0.0, 0.0, -0.36), (0.09, 0.10, 0.18), "leather", arm, bevel=0.028)
        sphere("EgorHand", (0.0, 0.0, -0.47), (0.058, 0.06, 0.068), "skin", arm, segments=14, rings=8)
        if detail:
            ring("EgorSleeveCuff", (0.0, 0.0, -0.27), 0.066, 0.016, "cloth_white", arm, normal="z", major=18)

    # Арбалет в правой руке. WeaponPivot компенсирует подъём руки.
    weapon_pivot = add_pivot(rig, "Weapon", arm_r, (0.0, 0.0, -0.46))
    rig.pivots["Weapon"] = weapon_pivot
    box("EgorArbalestStock", (0.22, 0.0, 0.035), (0.72, 0.062, 0.085), "oak", weapon_pivot, bevel=0.025)
    box("EgorArbalestButt", (-0.15, 0.0, 0.0), (0.15, 0.09, 0.15), "oak_dark", weapon_pivot, bevel=0.03)
    box("EgorArbalestRail", (0.30, 0.0, 0.09), (0.55, 0.032, 0.03), "steel_dark", weapon_pivot, bevel=0.008)
    for side in (-1.0, 1.0):
        beam("EgorArbalestProd", (0.48, 0.0, 0.05), (0.37, side * 0.34, 0.06), 0.025, "steel", weapon_pivot, segments=8)
        beam("EgorArbalestProdTip", (0.37, side * 0.34, 0.06), (0.33, side * 0.38, 0.06), 0.018, "gold", weapon_pivot, segments=8)
        beam("EgorArbalestString", (0.33, side * 0.36, 0.06), (0.02, 0.0, 0.075), 0.006, "cloth_white", weapon_pivot, segments=5)
    box("EgorArbalestTrigger", (0.02, 0.0, -0.03), (0.028, 0.03, 0.10), "steel_dark", weapon_pivot, bevel=0.006)
    cyl("EgorLoadedCork", (0.31, 0.0, 0.105), 0.035, 0.13, "cork", weapon_pivot, axis="x", segments=12)
    sphere("EgorLoadedCorkNose", (0.38, 0.0, 0.105), 0.047, "cork", weapon_pivot, segments=14, rings=8)
    if detail:
        ring("EgorArbalestGrip", (0.10, 0.0, 0.02), 0.075, 0.018, "leather", weapon_pivot, normal="x", major=16)
        box("EgorArbalestStirrup", (0.565, 0.0, 0.035), (0.05, 0.16, 0.045), "gold", weapon_pivot, bevel=0.016)
    box("EgorCorkPouch", (0.16, 0.18, 0.08), (0.12, 0.09, 0.12), "leather", hips, bevel=0.028)

    base = {
        "ArmR": (-0.12, -1.30, 0.0),
        "ArmL": (0.30, -0.42, 0.0),
        "Weapon": (0.0, 1.30, 0.0),
    }
    finish_rig(rig, hip_z, base, 1.78)


# ---------------------------------------------------------------------------
# Лев — широкий бочкобой: зелёная рубаха, фартук, рыжая борода, бочка и молот
# ---------------------------------------------------------------------------

def build_lev(rig, detail):
    actor = rig.pivots["Actor"]
    hip_z = 0.64
    hips = add_pivot(rig, "Hips", actor, (0.0, 0.0, hip_z))
    rig.pivots["Hips"] = hips

    for side, material, boot_mat in ((-1.0, "cloth_green_dark", "leather"), (1.0, "cloth_green_dark", "leather_dark")):
        leg = add_pivot(rig, "LegL" if side > 0 else "LegR", actor, (0.0, side * 0.17, hip_z))
        box("LevTrouser", (0.0, 0.0, -0.22), (0.185, 0.225, 0.40), material, leg, bevel=0.045)
        box("LevBoot", (0.0, 0.0, -0.49), (0.19, 0.23, 0.24), boot_mat, leg, bevel=0.03)
        box("LevBootToe", (0.085, 0.0, -0.575), (0.27, 0.235, 0.12), boot_mat, leg, bevel=0.04)
        box("LevBootSole", (0.08, 0.0, -0.625), (0.28, 0.245, 0.03), "leather_dark", leg, bevel=0.012)
        if detail:
            box("LevBootBand", (0.0, 0.0, -0.385), (0.21, 0.25, 0.06), "leather", leg, bevel=0.02)

    # Широкий торс с бочкообразным животом.
    sphere("LevBelly", (0.045, 0.0, 0.22), (0.275, 0.30, 0.30), "cloth_green", hips, segments=28, rings=16)
    lathe("LevShoulders", [(0.30, 0.255), (0.40, 0.27), (0.48, 0.23), (0.52, 0.15)],
          "cloth_green", hips, scale=(0.86, 1.14, 1.0))
    # Кожаный фартук спереди.
    box("LevApron", (0.275, 0.0, 0.20), (0.045, 0.34, 0.42), "leather_dark", hips, bevel=0.025)
    box("LevApronBib", (0.235, 0.0, 0.44), (0.045, 0.30, 0.20), "leather", hips, bevel=0.025)
    for side in (-1.0, 1.0):
        box("LevApronStrap", (0.12, side * 0.14, 0.48), (0.26, 0.055, 0.035), "leather", hips, bevel=0.012)
    ring("LevBelt", (0.0, 0.0, 0.11), 0.30, 0.045, "leather_dark", hips, major=28)
    box("LevBuckle", (0.305, 0.0, 0.11), (0.045, 0.13, 0.12), "gold", hips, bevel=0.022)
    if detail:
        box("LevApronPocket", (0.306, 0.08, 0.16), (0.022, 0.16, 0.13), "leather", hips, bevel=0.018)
        for index in range(3):
            box("LevApronSeam", (0.300, -0.10 + index * 0.10, 0.22), (0.012, 0.012, 0.33), "leather", hips, bevel=0.004)
        buttons("LevApronRivet", [(0.30, -0.13, 0.42), (0.30, 0.13, 0.42)], 0.023, "gold", hips)

    # Бочка за спиной справа: видна из-за плеча и сбоку.
    barrel = lathe("LevBackBarrel", [(0.0, 0.16), (0.12, 0.225), (0.30, 0.25), (0.48, 0.225), (0.60, 0.16)],
                   "oak", hips, segments=28)
    barrel.location = (-0.19, -0.23, 0.20)
    barrel.rotation_euler = (0.10, 0.0, 0.0)
    for level, z_value in enumerate((0.06, 0.30, 0.54)):
        band = ring("LevBarrelHoop", (0.0, 0.0, z_value), 0.235 + 0.022 * math.sin(z_value * 5.0), 0.022,
                    "steel" if level != 1 else "gold", barrel, normal="z", major=28)
    sphere("LevBarrelFoam", (0.0, 0.0, 0.61), (0.14, 0.14, 0.075), "foam", barrel, segments=20, rings=10)
    for index in range(3):
        angle = index * math.tau / 3.0 + 0.6
        sphere("LevBarrelFoamBlob", (math.cos(angle) * 0.10, math.sin(angle) * 0.10, 0.64),
               (0.075, 0.075, 0.055), "foam", barrel, segments=14, rings=8)
    ring("LevBarrelBung", (0.0, 0.0, 0.59), 0.045, 0.018, "oak_dark", barrel, normal="z", major=16)
    if detail:
        for index in range(10):
            angle = index * math.tau / 10.0
            beam("LevBarrelStave", (math.cos(angle) * 0.247, math.sin(angle) * 0.247, 0.10),
                 (math.cos(angle) * 0.20, math.sin(angle) * 0.20, 0.50), 0.011,
                 "oak_dark" if index % 3 else "oak", barrel, segments=6)

    # Шея и голова с большой рыжей бородой.
    cyl("LevNeck", (0.0, 0.0, 0.54), 0.085, 0.12, "skin_shade", hips, segments=16)
    head = add_pivot(rig, "Head", hips, (0.0, 0.0, 0.56))
    rig.pivots["Head"] = head
    sphere("LevHead", (0.005, 0.0, 0.17), (0.16, 0.165, 0.175), "skin", head, segments=26, rings=16)
    sphere("LevNose", (0.165, 0.0, 0.155), (0.052, 0.045, 0.05), "skin_shade", head, segments=14, rings=8)
    for side in (-1.0, 1.0):
        sphere("LevEar", (0.0, side * 0.165, 0.15), (0.035, 0.03, 0.055), "skin_shade", head, segments=10, rings=6)
        sphere("LevEyeWhite", (0.145, side * 0.060, 0.215), (0.020, 0.024, 0.020), "ivory", head, segments=10, rings=6)
        sphere("LevEye", (0.160, side * 0.060, 0.215), 0.012, "ink", head, segments=10, rings=6)
        box("LevBrow", (0.157, side * 0.065, 0.245), (0.03, 0.085, 0.035), "hair_red", head, bevel=0.012)
        sphere("LevMoustache", (0.160, side * 0.075, 0.085), (0.045, 0.085, 0.035), "hair_red", head, segments=14, rings=8)
    # Огромная борода несколькими объёмами.
    sphere("LevBeardMain", (0.105, 0.0, -0.02), (0.11, 0.185, 0.20), "hair_red", head, segments=22, rings=14)
    sphere("LevBeardTip", (0.145, 0.0, -0.20), (0.075, 0.12, 0.16), "hair_red", head, segments=18, rings=12)
    for side in (-1.0, 1.0):
        sphere("LevBeardSide", (0.02, side * 0.14, 0.015), (0.085, 0.075, 0.14), "hair_red", head, segments=16, rings=10)
    if detail:
        for side in (-1.0, 1.0):
            beam("LevBeardLock", (0.17, side * 0.07, -0.04), (0.16, side * 0.045, -0.25), 0.018, "hair_red", head, segments=6)
    # Лысина с ободком волос и кожаный колпак.
    sphere("LevCrown", (-0.03, 0.0, 0.31), (0.15, 0.16, 0.065), "skin", head, segments=20, rings=10)
    ring("LevHairRing", (-0.01, 0.0, 0.27), 0.16, 0.04, "hair_red", head, normal="z", major=24)
    sphere("LevCap", (-0.045, 0.0, 0.36), (0.185, 0.18, 0.085), "leather", head, segments=24, rings=12)
    ring("LevCapBand", (-0.02, 0.0, 0.30), 0.171, 0.025, "steel", head, normal="z", major=26)
    if detail:
        buttons("LevCapRivet", [(0.055, -0.11, 0.35), (0.055, 0.11, 0.35), (-0.15, 0.0, 0.35)], 0.022, "gold", head)

    # Руки.
    arm_r = add_pivot(rig, "ArmR", hips, (0.02, -0.33, 0.43))
    arm_l = add_pivot(rig, "ArmL", hips, (0.02, 0.33, 0.43))
    rig.pivots["ArmR"] = arm_r
    rig.pivots["ArmL"] = arm_l
    for side, arm in ((-1.0, arm_r), (1.0, arm_l)):
        sphere("LevShoulder", (0.0, 0.0, 0.0), (0.14, 0.15, 0.13), "cloth_green_dark", arm, segments=20, rings=10)
        box("LevSleeve", (0.0, 0.0, -0.19), (0.155, 0.17, 0.33), "cloth_green", arm, bevel=0.045)
        box("LevBracer", (0.0, 0.0, -0.41), (0.13, 0.15, 0.20), "leather", arm, bevel=0.035)
        sphere("LevHand", (0.0, 0.0, -0.55), (0.078, 0.08, 0.085), "skin", arm, segments=14, rings=8)
        if detail:
            ring("LevSleeveCuff", (0.0, 0.0, -0.33), 0.088, 0.022, "leather", arm, normal="z", major=18)

    # Молот-стенолом.
    weapon_pivot = add_pivot(rig, "Weapon", arm_r, (0.0, 0.0, -0.55))
    rig.pivots["Weapon"] = weapon_pivot
    cyl("LevHammerHandle", (0.0, 0.0, -0.11), 0.04, 0.24, "oak", weapon_pivot, segments=12)
    for z_value in (-0.05, -0.19):
        ring("LevHammerBand", (0.0, 0.0, z_value), 0.047, 0.015, "steel_dark", weapon_pivot, normal="z", major=16)
    box("LevHammerHead", (0.02, 0.0, -0.35), (0.47, 0.29, 0.29), "steel_dark", weapon_pivot, bevel=0.045)
    box("LevHammerFace", (0.265, 0.0, -0.35), (0.055, 0.33, 0.32), "steel", weapon_pivot, bevel=0.025)
    box("LevHammerBack", (-0.235, 0.0, -0.35), (0.045, 0.25, 0.25), "steel_dark", weapon_pivot, bevel=0.02)
    box("LevHammerInlay", (0.02, -0.152, -0.35), (0.34, 0.018, 0.095), "gold", weapon_pivot, bevel=0.012)
    box("LevHammerInlayB", (0.02, 0.152, -0.35), (0.34, 0.018, 0.095), "gold", weapon_pivot, bevel=0.012)
    if detail:
        rivets("LevHammerStud", [(0.18, -0.135, -0.475), (0.18, 0.135, -0.475),
                                 (-0.10, -0.135, -0.225), (-0.10, 0.135, -0.225)], 0.024, "gold", weapon_pivot)
        sphere("LevHammerFoam", (-0.04, 0.0, -0.195), (0.18, 0.15, 0.07), "foam", weapon_pivot, segments=18, rings=10)
    # Кружка на поясе.
    box("LevMug", (0.30, 0.24, 0.09), (0.11, 0.13, 0.16), "ivory", hips, bevel=0.035)
    cyl("LevMugBeer", (0.365, 0.24, 0.11), 0.052, 0.02, "water_honey", hips, axis="x", segments=16)
    ring("LevMugHandle", (0.30, 0.31, 0.10), 0.05, 0.013, "ivory", hips, normal="x", major=16)

    base = {
        "ArmR": (-0.18, 0.18, 0.0),
        "ArmL": (0.22, 0.05, 0.0),
        "Weapon": (0.0, 0.0, 0.0),
    }
    finish_rig(rig, hip_z, base, 1.85)


# ---------------------------------------------------------------------------
# Артём — герой в золочёных латах, синий плащ и плюмаж, молот-кружка
# ---------------------------------------------------------------------------

def build_artem(rig, detail):
    actor = rig.pivots["Actor"]
    hip_z = 0.86
    hips = add_pivot(rig, "Hips", actor, (0.0, 0.0, hip_z))
    rig.pivots["Hips"] = hips

    for side, material, boot_mat in ((-1.0, "cloth_blue_dark", "leather_dark"), (1.0, "cloth_blue_dark", "leather_dark")):
        leg = add_pivot(rig, "LegL" if side > 0 else "LegR", actor, (0.0, side * 0.14, hip_z))
        box("ArtemThigh", (0.0, 0.0, -0.25), (0.185, 0.20, 0.45), material, leg, bevel=0.04)
        box("ArtemCuisses", (0.01, 0.0, -0.27), (0.155, 0.235, 0.42), "steel_dark", leg, bevel=0.045)
        box("ArtemGreave", (0.0, 0.0, -0.60), (0.175, 0.215, 0.29), "steel", leg, bevel=0.035)
        box("ArtemGreaveTrim", (0.04, 0.0, -0.70), (0.29, 0.235, 0.06), "gold", leg, bevel=0.02)
        box("ArtemBoot", (0.075, 0.0, -0.80), (0.28, 0.23, 0.13), boot_mat, leg, bevel=0.04)
        box("ArtemBootTip", (0.205, 0.0, -0.825), (0.09, 0.185, 0.07), "gold", leg, bevel=0.025)
        if detail:
            sphere("ArtemKnee", (0.105, 0.0, -0.42), (0.09, 0.115, 0.095), "gold", leg, segments=16, rings=10)
            box("ArtemGreaveRidge", (0.098, 0.0, -0.60), (0.025, 0.055, 0.27), "gold", leg, bevel=0.012)

    # Синяя табарда и кираса.
    lathe("ArtemTunic", [(0.02, 0.22), (0.15, 0.26), (0.38, 0.285), (0.55, 0.245), (0.62, 0.16)],
          "cloth_blue", hips, scale=(0.84, 1.12, 1.0))
    lathe("ArtemCuirass", [(0.28, 0.275), (0.38, 0.30), (0.50, 0.285), (0.585, 0.225), (0.62, 0.16)],
          "steel", hips, scale=(0.86, 1.14, 1.0))
    lathe("ArtemCuirassGold", [(0.30, 0.277), (0.35, 0.287), (0.40, 0.29)],
          "gold", hips, scale=(0.875, 1.155, 1.0))
    box("ArtemTabard", (0.245, 0.0, 0.135), (0.04, 0.31, 0.40), "cloth_blue", hips, bevel=0.02)
    box("ArtemTabardTrim", (0.272, 0.0, 0.135), (0.014, 0.085, 0.38), "gold", hips, bevel=0.007)
    box("ArtemTabardHem", (0.268, 0.0, -0.035), (0.02, 0.30, 0.035), "gold", hips, bevel=0.01)
    ring("ArtemBelt", (0.0, 0.0, 0.125), 0.285, 0.038, "leather_dark", hips, major=30)
    box("ArtemBuckle", (0.292, 0.0, 0.125), (0.05, 0.13, 0.13), "gold", hips, bevel=0.03)
    # Герб-кружка на кирасе.
    sphere("ArtemMedallion", (0.246, 0.0, 0.43), (0.035, 0.105, 0.105), "gold", hips, segments=18, rings=10)
    box("ArtemMedallionMug", (0.282, 0.0, 0.43), (0.02, 0.075, 0.085), "ivory", hips, bevel=0.012)
    if detail:
        ring("ArtemCuirassCollar", (0.0, 0.0, 0.585), 0.176, 0.028, "gold", hips, normal="z", major=28)
        box("ArtemBreastRidge", (0.262, 0.0, 0.52), (0.02, 0.05, 0.15), "steel_light", hips, bevel=0.01)
        for side in (-1.0, 1.0):
            box("ArtemCuirassFluting", (0.238, side * 0.115, 0.42), (0.025, 0.028, 0.26), "steel_light", hips, bevel=0.009)
        rivets("ArtemCuirassRivet", [(0.26, -0.085, 0.57), (0.26, 0.085, 0.57),
                                     (0.265, -0.12, 0.33), (0.265, 0.12, 0.33)], 0.023, "gold", hips)

    # Плащ: несколько плоскостей за спиной, с золотой каймой.
    box("ArtemCapeUpper", (-0.27, 0.0, 0.40), (0.055, 0.46, 0.52), "cloth_blue_dark", hips, bevel=0.05)
    box("ArtemCapeLower", (-0.34, 0.0, -0.02), (0.07, 0.52, 0.42), "cloth_blue_dark", hips, bevel=0.06)
    box("ArtemCapeHem", (-0.35, 0.0, -0.225), (0.075, 0.52, 0.05), "gold", hips, bevel=0.018)
    if detail:
        for side in (-1.0, 1.0):
            box("ArtemCapeFold", (-0.31, side * 0.18, 0.15), (0.035, 0.035, 0.62), "cloth_blue", hips, bevel=0.014)

    # Шея и голова.
    cyl("ArtemNeck", (0.0, 0.0, 0.645), 0.08, 0.12, "steel_dark", hips, segments=16)
    head = add_pivot(rig, "Head", hips, (0.0, 0.0, 0.66))
    rig.pivots["Head"] = head
    sphere("ArtemHead", (0.01, 0.0, 0.20), (0.16, 0.155, 0.175), "skin", head, segments=26, rings=16)
    sphere("ArtemNose", (0.165, 0.0, 0.18), (0.052, 0.036, 0.052), "skin_shade", head, segments=14, rings=8)
    for side in (-1.0, 1.0):
        sphere("ArtemEyeWhite", (0.148, side * 0.055, 0.23), (0.020, 0.024, 0.020), "ivory", head, segments=10, rings=6)
        sphere("ArtemEye", (0.163, side * 0.055, 0.23), 0.012, "ink", head, segments=10, rings=6)
        box("ArtemBrow", (0.158, side * 0.058, 0.262), (0.028, 0.075, 0.026), "hair_brown", head, bevel=0.009)
        sphere("ArtemMoustache", (0.150, side * 0.06, 0.115), (0.035, 0.072, 0.028), "hair_brown", head, segments=14, rings=8)
        sphere("ArtemCheekGuard", (0.01, side * 0.136, 0.16), (0.10, 0.035, 0.15), "steel", head, segments=18, rings=12)
        sphere("ArtemCheekTrim", (0.025, side * 0.158, 0.145), (0.05, 0.018, 0.075), "gold", head, segments=14, rings=8)
    sphere("ArtemChinBeard", (0.09, 0.0, 0.055), (0.06, 0.09, 0.07), "hair_brown", head, segments=16, rings=10)
    # Шлем-барбют с гребнем и синим плюмажем.
    lathe("ArtemHelm", [(0.255, 0.185), (0.30, 0.18), (0.36, 0.155), (0.425, 0.105), (0.47, 0.045), (0.485, 0.0)],
          "steel", head, segments=28)
    lathe("ArtemHelmGoldBand", [(0.255, 0.188), (0.285, 0.187)], "gold", head, segments=28)
    box("ArtemHelmBrow", (0.165, 0.0, 0.275), (0.045, 0.24, 0.045), "gold", head, bevel=0.02)
    ring("ArtemHelmCrest", (0.0, 0.0, 0.39), 0.09, 0.022, "gold", head, normal="x", major=22)
    box("ArtemHelmRidge", (-0.01, 0.0, 0.405), (0.31, 0.055, 0.06), "gold", head, bevel=0.025)
    # Плюмаж: синие объёмы, уходящие назад.
    for index, (cx, cz, rx, rz) in enumerate(((-0.01, 0.50, 0.07, 0.055), (-0.08, 0.56, 0.10, 0.055),
                                              (-0.17, 0.555, 0.12, 0.05), (-0.25, 0.50, 0.13, 0.045),
                                              (-0.30, 0.42, 0.11, 0.04))):
        sphere("ArtemPlume%d" % index, (cx, 0.0, cz - 0.37), (rx, 0.055, rz), "plume", head, segments=18, rings=10)
    sphere("ArtemPlumeBase", (-0.005, 0.0, 0.49), (0.065, 0.065, 0.065), "gold", head, segments=14, rings=8)
    if detail:
        for side in (-1.0, 1.0):
            rivets("ArtemHelmRivet", [(0.17, side * 0.17, 0.29), (-0.15, side * 0.17, 0.29)], 0.022, "gold", head)

    # Руки в латах.
    arm_r = add_pivot(rig, "ArmR", hips, (0.02, -0.31, 0.485))
    arm_l = add_pivot(rig, "ArmL", hips, (0.02, 0.31, 0.485))
    rig.pivots["ArmR"] = arm_r
    rig.pivots["ArmL"] = arm_l
    for side, arm in ((-1.0, arm_r), (1.0, arm_l)):
        sphere("ArtemPauldron", (0.0, 0.0, 0.015), (0.155, 0.175, 0.135), "steel", arm, segments=22, rings=12)
        sphere("ArtemPauldronGold", (0.0, 0.0, 0.085), (0.135, 0.16, 0.075), "gold", arm, segments=20, rings=10)
        sphere("ArtemPauldronCap", (0.0, 0.0, 0.135), (0.095, 0.115, 0.055), "steel_light", arm, segments=18, rings=8)
        box("ArtemUpperArm", (0.0, 0.0, -0.16), (0.13, 0.15, 0.28), "steel_dark", arm, bevel=0.04)
        box("ArtemRerebrace", (0.0, 0.0, -0.34), (0.12, 0.14, 0.20), "steel", arm, bevel=0.035)
        ring("ArtemElbowCop", (0.0, 0.0, -0.24), 0.08, 0.03, "gold", arm, normal="z", major=20)
        box("ArtemGauntlet", (0.0, 0.0, -0.49), (0.115, 0.13, 0.16), "steel", arm, bevel=0.032)
        sphere("ArtemHand", (0.0, 0.0, -0.59), (0.066, 0.07, 0.075), "steel_dark", arm, segments=14, rings=8)
        if detail:
            sphere("ArtemPauldronSpike", (0.0, side * 0.03, 0.175), (0.045, 0.055, 0.07), "gold", arm, segments=14, rings=8)
            buttons("ArtemPauldronRivet", [(0.075, -0.10, 0.06), (0.075, 0.10, 0.06)], 0.026, "gold", arm)
            box("ArtemGauntletPlate", (0.058, 0.0, -0.49), (0.025, 0.09, 0.11), "gold", arm, bevel=0.012)

    # Молот-кружка: ручка, тяжёлая головка-бочонок и пенная шапка.
    weapon_pivot = add_pivot(rig, "Weapon", arm_r, (0.0, 0.0, -0.59))
    rig.pivots["Weapon"] = weapon_pivot
    cyl("ArtemHammerHandle", (0.0, 0.0, -0.26), 0.045, 0.58, "oak", weapon_pivot, segments=14)
    for z_value in (-0.08, -0.46):
        ring("ArtemHammerBand", (0.0, 0.0, z_value), 0.055, 0.018, "gold", weapon_pivot, normal="z", major=18)
    box("ArtemHammerHead", (0.015, 0.0, -0.575), (0.56, 0.33, 0.34), "gold", weapon_pivot, bevel=0.055)
    box("ArtemHammerFace", (0.305, 0.0, -0.575), (0.06, 0.36, 0.36), "steel_light", weapon_pivot, bevel=0.03)
    box("ArtemHammerFaceInset", (0.338, 0.0, -0.575), (0.012, 0.22, 0.22), "gold", weapon_pivot, bevel=0.018)
    box("ArtemHammerTopBand", (0.015, 0.0, -0.405), (0.48, 0.34, 0.035), "steel", weapon_pivot, bevel=0.018)
    box("ArtemHammerBottomBand", (0.015, 0.0, -0.745), (0.48, 0.34, 0.035), "steel", weapon_pivot, bevel=0.018)
    box("ArtemHammerMug", (0.06, -0.172, -0.575), (0.16, 0.018, 0.17), "ivory", weapon_pivot, bevel=0.025)
    ring("ArtemHammerMugHandle", (0.06, -0.195, -0.565), 0.06, 0.016, "ivory", weapon_pivot, normal="x", major=18)
    sphere("ArtemHammerFoam", (0.02, 0.0, -0.365), (0.24, 0.17, 0.075), "foam", weapon_pivot, segments=20, rings=10)
    for index in range(3):
        angle = index * math.tau / 3.0 + 0.5
        sphere("ArtemHammerFoamBlob", (0.02 + math.cos(angle) * 0.15, math.sin(angle) * 0.11, -0.335),
               (0.085, 0.075, 0.055), "foam", weapon_pivot, segments=14, rings=8)
    if detail:
        rivets("ArtemHammerRivet", [(0.22, -0.17, -0.50), (0.22, 0.17, -0.50),
                                    (-0.18, -0.17, -0.65), (-0.18, 0.17, -0.65)], 0.028, "steel_light", weapon_pivot)

    base = {
        "ArmR": (-0.20, 0.12, 0.0),
        "ArmL": (0.26, 0.08, 0.0),
        "Weapon": (0.0, 0.0, 0.0),
    }
    finish_rig(rig, hip_z, base, 2.05)


BUILDERS = {"kirill": build_kirill, "egor": build_egor, "lev": build_lev, "artem": build_artem}
# Базовые суставы задаются в finish_rig каждого персонажа.
BASE_ROTATIONS = {}


# ---------------------------------------------------------------------------
# Анимация
# ---------------------------------------------------------------------------

def curve(t, points):
    if t <= points[0][0]:
        return points[0][1]
    if t >= points[-1][0]:
        return points[-1][1]
    for index in range(len(points) - 1):
        t0, v0 = points[index]
        t1, v1 = points[index + 1]
        if t0 <= t <= t1:
            u = (t - t0) / max(t1 - t0, 1e-9)
            u = u * u * (3.0 - 2.0 * u)
            return v0 + (v1 - v0) * u
    return points[-1][1]


def reset_pose(rig):
    for name, base in rig.base.items():
        obj = rig.pivots[name]
        obj.location = base[0].copy()
        obj.rotation_euler = base[1].copy()
        obj.scale = base[2].copy()


def set_rot(rig, name, axis, value):
    rig.pivots[name].rotation_euler[axis] = value


def add_rot(rig, name, axis, value):
    rig.pivots[name].rotation_euler[axis] += value


def add_loc(rig, name, axis, value):
    rig.pivots[name].location[axis] += value


def base_rot(rig, name, axis):
    return rig.base[name][1][axis]


def pose_idle(rig, t, kind):
    breath = math.sin(t * math.tau)
    add_loc(rig, "Hips", 2, 0.008 * breath)
    add_rot(rig, "Hips", 1, 0.012 * breath)
    add_rot(rig, "Head", 1, -0.018 * breath)
    add_rot(rig, "ArmR", 1, 0.022 * breath)
    add_rot(rig, "ArmL", 1, -0.018 * breath)
    if kind == "egor":
        # Арбалет чуть покачивается в руках.
        add_rot(rig, "Weapon", 1, -0.022 * breath)


def pose_walk(rig, t, kind):
    phase = t * math.tau
    stride = 0.58 if kind != "lev" else 0.50
    swing = math.sin(phase)
    if kind == "egor":
        stride = 0.52
    add_rot(rig, "LegL", 1, stride * swing)
    add_rot(rig, "LegR", 1, -stride * swing)
    add_loc(rig, "Hips", 2, 0.032 * abs(swing))
    add_loc(rig, "Hips", 0, 0.014 * swing)
    add_rot(rig, "Hips", 1, 0.035 * swing)
    if kind == "kirill":
        add_rot(rig, "ArmR", 1, -0.30 * swing)
        add_rot(rig, "ArmL", 1, 0.12 * swing)
        add_rot(rig, "Shield", 1, -0.12 * swing)
    elif kind == "egor":
        add_rot(rig, "ArmR", 1, 0.035 * swing)
        add_rot(rig, "ArmL", 1, -0.030 * swing)
        add_rot(rig, "Weapon", 1, -0.035 * swing)
        add_rot(rig, "Hips", 0, 0.02 * swing)
    elif kind == "artem":
        add_rot(rig, "ArmR", 1, -0.19 * swing)
        add_rot(rig, "ArmL", 1, 0.26 * swing)
    else:
        add_rot(rig, "ArmR", 1, -0.22 * swing)
        add_rot(rig, "ArmL", 1, 0.24 * swing)
    add_rot(rig, "Head", 1, -0.035 * swing)


def pose_hammer_attack(rig, t, kind, ability=False):
    if ability:
        arm_r = [(0.0, 0.0), (0.34, 2.35), (0.52, -1.10), (0.74, -1.00), (1.0, 0.0)]
        arm_l = [(0.0, 0.0), (0.34, 1.65), (0.52, -0.25), (0.74, -0.15), (1.0, 0.0)]
        hips_y = [(0.0, 0.0), (0.34, -0.14), (0.52, 0.34), (0.74, 0.24), (1.0, 0.0)]
        hips_z = [(0.0, 0.0), (0.34, 0.055), (0.52, -0.075), (0.74, -0.05), (1.0, 0.0)]
        hips_x = [(0.0, 0.0), (0.34, -0.05), (0.52, 0.07), (0.74, 0.05), (1.0, 0.0)]
    else:
        arm_r = [(0.0, 0.0), (0.32, 2.20), (0.52, -1.05), (0.72, -0.85), (1.0, 0.0)]
        arm_l = [(0.0, 0.0), (0.32, 1.25), (0.52, -0.35), (0.72, -0.20), (1.0, 0.0)]
        hips_y = [(0.0, 0.0), (0.32, -0.11), (0.52, 0.30), (0.72, 0.20), (1.0, 0.0)]
        hips_z = [(0.0, 0.0), (0.32, 0.035), (0.52, -0.055), (0.72, -0.03), (1.0, 0.0)]
        hips_x = [(0.0, 0.0), (0.32, -0.05), (0.52, 0.12), (0.72, 0.08), (1.0, 0.0)]
    add_rot(rig, "ArmR", 1, curve(t, arm_r))
    add_rot(rig, "ArmL", 1, curve(t, arm_l))
    add_rot(rig, "Hips", 1, curve(t, hips_y))
    add_loc(rig, "Hips", 2, curve(t, hips_z))
    add_loc(rig, "Hips", 0, curve(t, hips_x))
    # Передняя нога в выпаде.
    add_rot(rig, "LegL", 1, curve(t, [(0.0, 0.0), (0.32, -0.10), (0.52, -0.28), (0.72, -0.20), (1.0, 0.0)]))
    add_rot(rig, "LegR", 1, curve(t, [(0.0, 0.0), (0.32, 0.12), (0.52, 0.24), (0.72, 0.18), (1.0, 0.0)]))
    add_rot(rig, "Head", 1, curve(t, [(0.0, 0.0), (0.32, -0.10), (0.52, 0.10), (0.72, 0.06), (1.0, 0.0)]))


def pose_kirill_attack(rig, t):
    arm_l = [(0.0, 0.0), (0.34, -0.42), (0.52, 0.34), (0.74, 0.24), (1.0, 0.0)]
    arm_r = [(0.0, 0.0), (0.34, 0.42), (0.52, -0.30), (0.74, -0.20), (1.0, 0.0)]
    add_rot(rig, "ArmL", 1, curve(t, arm_l))
    add_rot(rig, "ArmR", 1, curve(t, arm_r))
    # Щит остаётся почти вертикальным, чуть наклоняясь вперёд в момент удара.
    add_rot(rig, "Shield", 1, -curve(t, arm_l) + curve(t, [(0.0, 0.0), (0.34, -0.10), (0.52, 0.16), (0.74, 0.08), (1.0, 0.0)]))
    add_loc(rig, "Hips", 0, curve(t, [(0.0, 0.0), (0.34, -0.045), (0.52, 0.11), (0.74, 0.075), (1.0, 0.0)]))
    add_loc(rig, "Hips", 2, curve(t, [(0.0, 0.0), (0.34, -0.015), (0.52, 0.025), (0.74, 0.015), (1.0, 0.0)]))
    add_rot(rig, "Hips", 1, curve(t, [(0.0, 0.0), (0.34, -0.08), (0.52, 0.16), (0.74, 0.10), (1.0, 0.0)]))
    add_rot(rig, "LegL", 1, curve(t, [(0.0, 0.0), (0.34, -0.08), (0.52, -0.20), (1.0, 0.0)]))
    add_rot(rig, "LegR", 1, curve(t, [(0.0, 0.0), (0.34, 0.10), (0.52, 0.18), (1.0, 0.0)]))


def pose_egor_attack(rig, t, ability=False):
    if ability:
        arm_r = [(0.0, 0.0), (0.36, -0.72), (0.64, -0.72), (1.0, 0.0)]
        arm_l = [(0.0, 0.0), (0.36, -0.80), (0.64, -0.80), (1.0, 0.0)]
        weapon = [(0.0, 0.0), (0.36, 0.14), (0.64, 0.14), (1.0, 0.0)]
        hips_z = [(0.0, 0.0), (0.36, 0.05), (0.64, 0.035), (1.0, 0.0)]
        hips_y = [(0.0, 0.0), (0.36, -0.08), (0.64, -0.06), (1.0, 0.0)]
        hips_x = [(0.0, 0.0)] * 2 + [(1.0, 0.0)]
    else:
        arm_r = [(0.0, 0.0), (0.30, -0.16), (0.50, 0.06), (0.70, 0.02), (1.0, 0.0)]
        arm_l = [(0.0, 0.0), (0.30, -0.08), (0.50, 0.04), (0.70, 0.02), (1.0, 0.0)]
        weapon = [(0.0, 0.0), (0.30, 0.02), (0.50, -0.12), (0.70, -0.05), (1.0, 0.0)]
        hips_z = [(0.0, 0.0), (0.30, 0.012), (0.50, 0.0), (1.0, 0.0)]
        hips_y = [(0.0, 0.0), (0.30, -0.04), (0.50, 0.045), (0.70, 0.02), (1.0, 0.0)]
        hips_x = [(0.0, 0.0), (0.30, -0.015), (0.50, -0.045), (0.70, -0.02), (1.0, 0.0)]
    add_rot(rig, "ArmR", 1, curve(t, arm_r))
    add_rot(rig, "ArmL", 1, curve(t, arm_l))
    add_rot(rig, "Weapon", 1, -curve(t, arm_r) + curve(t, weapon))
    add_rot(rig, "Hips", 1, curve(t, hips_y))
    add_loc(rig, "Hips", 2, curve(t, hips_z))
    add_loc(rig, "Hips", 0, curve(t, hips_x))
    add_rot(rig, "Head", 1, curve(t, [(0.0, 0.0), (0.30, -0.04), (0.50, 0.035), (1.0, 0.0)]))
    add_rot(rig, "LegL", 1, curve(t, [(0.0, 0.0), (0.50, -0.07), (0.70, -0.04), (1.0, 0.0)]))
    add_rot(rig, "LegR", 1, curve(t, [(0.0, 0.0), (0.50, 0.09), (0.70, 0.05), (1.0, 0.0)]))


def pose_kirill_ability(rig, t):
    arm_l = [(0.0, 0.0), (0.38, -1.35), (0.66, -1.35), (1.0, 0.0)]
    arm_r = [(0.0, 0.0), (0.34, 0.55), (0.66, 0.50), (1.0, 0.0)]
    add_rot(rig, "ArmL", 1, curve(t, arm_l))
    add_rot(rig, "ArmR", 1, curve(t, arm_r))
    add_rot(rig, "Shield", 1, -curve(t, arm_l) + curve(t, [(0.0, 0.0), (0.38, -0.22), (0.66, -0.22), (1.0, 0.0)]))
    add_loc(rig, "Hips", 2, curve(t, [(0.0, 0.0), (0.34, 0.045), (0.66, 0.055), (1.0, 0.0)]))
    add_rot(rig, "Hips", 1, curve(t, [(0.0, 0.0), (0.34, -0.075), (0.66, -0.06), (1.0, 0.0)]))
    add_rot(rig, "Head", 1, curve(t, [(0.0, 0.0), (0.34, -0.07), (0.66, -0.06), (1.0, 0.0)]))


def pose_lev_ability(rig, t):
    # Лев приседает, поднимает молот и бочку, готовясь к разгону.
    add_rot(rig, "ArmR", 1, curve(t, [(0.0, 0.0), (0.38, 2.25), (0.62, 1.75), (1.0, 0.0)]))
    add_rot(rig, "ArmL", 1, curve(t, [(0.0, 0.0), (0.38, 1.15), (0.62, 0.85), (1.0, 0.0)]))
    add_loc(rig, "Hips", 2, curve(t, [(0.0, 0.0), (0.25, -0.06), (0.45, 0.055), (0.7, 0.03), (1.0, 0.0)]))
    add_rot(rig, "Hips", 1, curve(t, [(0.0, 0.0), (0.25, 0.10), (0.45, -0.14), (0.7, -0.08), (1.0, 0.0)]))
    add_loc(rig, "Hips", 0, curve(t, [(0.0, 0.0), (0.25, -0.03), (0.45, 0.035), (0.7, 0.02), (1.0, 0.0)]))
    add_rot(rig, "LegL", 1, curve(t, [(0.0, 0.0), (0.25, -0.12), (0.45, -0.06), (1.0, 0.0)]))
    add_rot(rig, "LegR", 1, curve(t, [(0.0, 0.0), (0.25, 0.13), (0.45, 0.08), (1.0, 0.0)]))


def pose_artem_ability(rig, t):
    pose_hammer_attack(rig, t, "artem", ability=True)


def pose_death(rig, t, kind):
    fall = curve(t, [(0.0, 0.0), (0.18, 0.14), (0.45, 0.52), (0.75, 0.96), (1.0, 1.0)])
    angle = -1.42 * fall
    rig.pivots["Actor"].rotation_euler[1] += angle
    add_loc(rig, "Actor", 2, 0.055 * fall)
    add_rot(rig, "Hips", 1, -0.12 * fall)
    add_rot(rig, "Head", 1, -0.28 * fall)
    add_rot(rig, "Head", 0, 0.10 * fall)
    add_rot(rig, "ArmL", 0, 0.65 * fall)
    add_rot(rig, "ArmR", 0, -0.55 * fall)
    add_rot(rig, "ArmL", 1, -0.30 * fall)
    add_rot(rig, "ArmR", 1, 0.25 * fall)
    add_rot(rig, "LegL", 1, 0.32 * fall)
    add_rot(rig, "LegR", 1, -0.20 * fall)
    add_rot(rig, "LegL", 0, -0.12 * fall)
    add_rot(rig, "LegR", 0, 0.14 * fall)


def apply_pose(rig, kind, state, frame, total):
    reset_pose(rig)
    if state in {"idle", "walk"}:
        t = float(frame) / float(total)
    else:
        t = 0.0 if total <= 1 else float(frame) / float(total - 1)
    rig.pivots["Facing"].rotation_euler = (0.0, 0.0, 0.0)
    if state == "idle":
        pose_idle(rig, t, kind)
    elif state == "walk":
        pose_walk(rig, t, kind)
    elif state == "attack":
        if kind == "kirill":
            pose_kirill_attack(rig, t)
        elif kind == "egor":
            pose_egor_attack(rig, t, ability=False)
        else:
            pose_hammer_attack(rig, t, kind, ability=False)
    elif state == "ability":
        if kind == "kirill":
            pose_kirill_ability(rig, t)
        elif kind == "egor":
            pose_egor_attack(rig, t, ability=True)
        elif kind == "lev":
            pose_lev_ability(rig, t)
        else:
            pose_artem_ability(rig, t)
    elif state == "death":
        pose_death(rig, t, kind)


# ---------------------------------------------------------------------------
# Запуск
# ---------------------------------------------------------------------------

def parse_args():
    global WARRIOR, STAGE, RES, SAMPLES, FRAME_RES, FRAME_SAMPLES, ONLY_STATE, ONLY_DIR, ONLY_FRAME
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--warrior":
            WARRIOR = value
        elif key == "--stage":
            STAGE = value
        elif key == "--res":
            RES = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        elif key == "--frame-res":
            FRAME_RES = int(value)
        elif key == "--frame-samples":
            FRAME_SAMPLES = int(value)
        elif key == "--state":
            ONLY_STATE = value
        elif key == "--direction":
            ONLY_DIR = int(value)
        elif key == "--frame":
            ONLY_FRAME = int(value)
        index += 2
    if WARRIOR not in BUILDERS:
        raise SystemExit("warrior должен быть kirill|egor|lev|artem")
    if STAGE not in {"blocking", "instances", "pbr", "lighting", "animation"}:
        raise SystemExit("stage: blocking|instances|pbr|lighting|animation")
    if ONLY_STATE and ONLY_STATE not in STATES:
        raise SystemExit("state: idle|walk|attack|ability|death")


def build():
    scene, camera = T.open_template()
    install_warrior_palette("pbr" if STAGE in {"pbr", "lighting", "animation"} else STAGE)
    rig = build_rig(WARRIOR)
    detail = STAGE != "blocking"
    BUILDERS[WARRIOR](rig, detail)
    # Коллекция и корень созданы begin_asset; все части уже имеют родителя.
    T.finish_prototypes()
    if STAGE in {"pbr", "lighting", "animation"}:
        T.apply_pbr_materials()
    height = rig.height
    if STAGE in {"lighting", "animation"}:
        T.setup_golden_hour_lighting(target_z=height * 0.52, scale=1.8)
    return scene, camera, rig


def save_and_render_stage(scene, camera, rig, camera_before):
    OUTPUT_BLEND = OUT_DIR / ("warrior_%s_%s.blend" % (WARRIOR, STAGE_FILES[STAGE]))
    OUTPUT_PNG = OUT_DIR / ("warrior_%s_%s.png" % (WARRIOR, STAGE_FILES[STAGE]))
    scene.render.resolution_x = RES
    scene.render.resolution_y = RES
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.filepath = str(OUTPUT_PNG)
    bpy.context.view_layer.update()
    camera_after = T.camera_signature(camera)
    if camera_after != camera_before:
        raise RuntimeError("Камера спрайтов изменилась")
    T.configure_render(scene, RES, SAMPLES, transparent=True)
    root = rig.root
    root["warrior"] = WARRIOR
    root["stage"] = STAGE
    root["height_m"] = rig.height
    root["anchor_px"] = (0.5 * RES, RES * 171.0 / 256.0)
    root["rig_joints"] = ",".join(sorted(rig.pivots.keys()))
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(OUTPUT_BLEND), check_existing=False)
    bpy.ops.render.render(write_still=True)
    print("WARRIOR_STAGE", WARRIOR, STAGE)
    print("WARRIOR_BLEND", OUTPUT_BLEND)
    print("WARRIOR_RENDER", OUTPUT_PNG)
    print("WARRIOR_HEIGHT", rig.height)


def render_animation(scene, rig):
    scene.render.resolution_x = FRAME_RES
    scene.render.resolution_y = FRAME_RES
    scene.render.resolution_percentage = 100
    T.configure_render(scene, FRAME_RES, FRAME_SAMPLES, transparent=True)
    scene.render.use_persistent_data = True
    scene.render.image_settings.compression = 55
    scene.render.filepath = ""
    for state in STATES:
        if ONLY_STATE and state != ONLY_STATE:
            continue
        for direction in range(4):
            if ONLY_DIR >= 0 and direction != ONLY_DIR:
                continue
            dir_angle = DIR_ANGLES[direction]
            target_dir = FRAME_DIR / WARRIOR
            target_dir.mkdir(parents=True, exist_ok=True)
            for frame in range(STATE_FRAMES[state]):
                if ONLY_FRAME >= 0 and frame != ONLY_FRAME:
                    continue
                apply_pose(rig, WARRIOR, state, frame, STATE_FRAMES[state])
                rig.pivots["Facing"].rotation_euler = (0.0, 0.0, dir_angle)
                bpy.context.view_layer.update()
                scene.render.filepath = str(
                    target_dir / ("%s_d%d_%s_%02d.png" % (WARRIOR, direction, state, frame))
                )
                bpy.ops.render.render(write_still=True)
            print("WARRIOR_ANIM", WARRIOR, state, direction)
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT_DIR / ("warrior_%s_05_animation.blend" % WARRIOR)), check_existing=False)


def main():
    parse_args()
    scene, camera, rig = build()
    camera_before = T.STATE["camera_before"]
    if STAGE == "animation":
        render_animation(scene, rig)
    else:
        save_and_render_stage(scene, camera, rig, camera_before)


main()
