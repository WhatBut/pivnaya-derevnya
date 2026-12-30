"""Анимации зданий из финальных lighting-сцен.

Статичные спрайты зданий уже отрендерены из сцен `*_04_lighting.blend`.
Этот скрипт открывает ту же сцену (камера, золотой свет и PBR-материалы уже
настроены), добавляет движение существующим деталям и вспомогательные
частицы (пар, искры, капли, вспышки) и рендерит кадры анимаций.

Состав анимаций по функциям зданий:
* пивоварня — качается вывеска с кружкой, из труб и чанов поднимается пар;
* бар — качается вывеска, открывается дверь, из трубы идёт пар;
* склады — пульсирует медальон и фонари, над крышей кружатся искры ресурса;
* скважины — колышутся пузыри, капли, искры и вода, вращается кристалл;
* пушка — башня поворачивается по 16 направлениям, ствол откатывается и
  выбрасывает вспышку с паром при выстреле;
* кран — крутится вентиль, дрожит стрелка манометра, качается ведро, льются
  капли пива и поднимается пар из бойлера; в бою есть ускоренное состояние
  работы;
* алтарь — вращается и пульсирует солнечная роза, мерцает камень на груди
  статуи, вокруг поднимаются синие и золотые искры; в бою — усиленное
  состояние при «Ударе о землю».

Кадры: blender/building_anims/frames/<asset>/<state>_y<yaw>_<frame>.png.
Их собирает tools/pack_building_animations.py.

Запуск:
    blender --background --factory-startup --python blender/build_building_animations.py -- --asset cannon_lvl1
    ... --asset bar_lvl1 --state idle --yaw 0 --frame 0
"""

import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
CONFIG_PATH = HERE / "building_animations_config.json"
FRAME_DIR = HERE / "building_anims" / "frames"
TAU = math.tau

ASSET = "cannon_lvl1"
ONLY_STATE = ""
ONLY_YAW = -1
ONLY_YAW_START = 0
ONLY_YAW_END = -1
ONLY_FRAME = -1
SAMPLES = 16
RES = 512


def parse_args():
    global ASSET, ONLY_STATE, ONLY_YAW, ONLY_YAW_START, ONLY_YAW_END, ONLY_FRAME, SAMPLES, RES
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    index = 0
    while index < len(argv):
        key = argv[index]
        value = argv[index + 1] if index + 1 < len(argv) else ""
        if key == "--asset":
            ASSET = value
        elif key == "--state":
            ONLY_STATE = value
        elif key == "--yaw":
            ONLY_YAW = int(value)
        elif key == "--yaw-start":
            ONLY_YAW_START = int(value)
        elif key == "--yaw-end":
            ONLY_YAW_END = int(value)
        elif key == "--frame":
            ONLY_FRAME = int(value)
        elif key == "--samples":
            SAMPLES = int(value)
        elif key == "--res":
            RES = int(value)
        index += 2


# ---------------------------------------------------------------------------
# Математика и матрицы
# ---------------------------------------------------------------------------

def clamp01(value):
    return max(0.0, min(1.0, value))


def smoothstep(edge0, edge1, value):
    if edge0 == edge1:
        return 1.0 if value >= edge1 else 0.0
    t = clamp01((value - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def curve(t, points):
    if t <= points[0][0]:
        return points[0][1]
    if t >= points[-1][0]:
        return points[-1][1]
    for index in range(len(points) - 1):
        t0, v0 = points[index]
        t1, v1 = points[index + 1]
        if t0 <= t <= t1:
            return v0 + (v1 - v0) * smoothstep(t0, t1, t)
    return points[-1][1]


def translation(offset):
    return Matrix.Translation(Vector(offset))


def rotation_about(pivot, axis, angle):
    pivot = Vector(pivot)
    axis = Vector(axis).normalized()
    return (
        Matrix.Translation(pivot)
        @ Matrix.Rotation(angle, 4, axis)
        @ Matrix.Translation(-pivot)
    )


def scale_about(pivot, factor):
    if isinstance(factor, (int, float)):
        factor = (factor, factor, factor)
    pivot = Vector(pivot)
    return (
        Matrix.Translation(pivot)
        @ Matrix.Diagonal((factor[0], factor[1], factor[2], 1.0))
        @ Matrix.Translation(-pivot)
    )


# ---------------------------------------------------------------------------
# Материалы вспомогательных частиц
# ---------------------------------------------------------------------------

def make_material(name, color, alpha=1.0, emission=None, emission_strength=0.0, roughness=0.9):
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name)
    material.use_nodes = True
    bsdf = next(node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = alpha
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (emission[0], emission[1], emission[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    material.diffuse_color = (color[0], color[1], color[2], alpha)
    return material


def existing_material(names, fallback_color):
    for name in names:
        material = bpy.data.materials.get(name)
        if material is not None:
            return material
    return make_material("ANIM_Fallback_" + names[0], fallback_color)


def steam_material():
    return make_material(
        "ANIM_Steam", (0.82, 0.78, 0.69), alpha=0.24,
        emission=(0.82, 0.7, 0.52), emission_strength=0.08, roughness=0.95,
    )


def flash_material():
    return make_material(
        "ANIM_Flash", (1.0, 0.30, 0.035), alpha=1.0,
        emission=(1.0, 0.24, 0.03), emission_strength=0.35, roughness=0.55,
    )


def mote_material(resource):
    if resource == "badlight":
        return make_material(
            "ANIM_Mote_Badlight", (0.32, 0.68, 1.0), alpha=1.0,
            emission=(0.32, 0.68, 1.0), emission_strength=5.0, roughness=0.4,
        )
    return make_material(
        "ANIM_Mote_Melnik", (1.0, 0.72, 0.28), alpha=1.0,
        emission=(1.0, 0.70, 0.26), emission_strength=5.0, roughness=0.4,
    )


# ---------------------------------------------------------------------------
# Сцена и объекты
# ---------------------------------------------------------------------------

class Rig:
    def __init__(self, scene, key, spec):
        self.scene = scene
        self.key = key
        self.spec = spec
        self.originals = {}
        self.groups = {}
        self.helpers = {}
        self.meta = {}
        self.asset_root = None

    def orig(self, obj):
        if obj not in self.originals:
            self.originals[obj] = obj.matrix_world.copy()
        return self.originals[obj]

    def group(self, name, objs):
        cleaned = []
        seen = set()
        for obj in objs:
            if obj is None or obj in seen:
                continue
            seen.add(obj)
            cleaned.append(obj)
            self.orig(obj)
        self.groups[name] = cleaned
        return cleaned

    def helper_group(self, name, count, material, segments=14, rings=8):
        scene = self.scene
        result = []
        for index in range(count):
            mesh = bpy.data.meshes.new("ANIM_%s_%02d_mesh" % (name, index))
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
            bm.to_mesh(mesh)
            bm.free()
            mesh.materials.append(material)
            for polygon in mesh.polygons:
                polygon.use_smooth = True
            obj = bpy.data.objects.new("ANIM_%s_%02d" % (name, index), mesh)
            scene.collection.objects.link(obj)
            obj.rotation_mode = "XYZ"
            obj.location = (0.0, 0.0, -20.0)
            obj.scale = (0.001, 0.001, 0.001)
            obj.hide_render = True
            result.append(obj)
        self.helpers[name] = result
        return result

    def reset(self):
        for obj, matrix in self.originals.items():
            obj.matrix_world = matrix.copy()
        for objects in self.helpers.values():
            for obj in objects:
                obj.hide_render = True
                obj.location = (0.0, 0.0, -20.0)
                obj.scale = (0.001, 0.001, 0.001)

    def world_center(self, objects):
        mn = Vector((1e9, 1e9, 1e9))
        mx = Vector((-1e9, -1e9, -1e9))
        for obj in objects:
            matrix = self.orig(obj)
            for corner in obj.bound_box:
                point = matrix @ Vector(corner)
                mn.x = min(mn.x, point.x)
                mn.y = min(mn.y, point.y)
                mn.z = min(mn.z, point.z)
                mx.x = max(mx.x, point.x)
                mx.y = max(mx.y, point.y)
                mx.z = max(mx.z, point.z)
        return (mn + mx) * 0.5

    def world_bounds(self, objects):
        mn = Vector((1e9, 1e9, 1e9))
        mx = Vector((-1e9, -1e9, -1e9))
        for obj in objects:
            matrix = self.orig(obj)
            for corner in obj.bound_box:
                point = matrix @ Vector(corner)
                mn.x = min(mn.x, point.x)
                mn.y = min(mn.y, point.y)
                mn.z = min(mn.z, point.z)
                mx.x = max(mx.x, point.x)
                mx.y = max(mx.y, point.y)
                mx.z = max(mx.z, point.z)
        return mn, mx


def render_meshes(scene):
    names = []
    for obj in scene.objects:
        if obj.type != "MESH":
            continue
        if obj.name.startswith("PROTO_"):
            continue
        if any("Prototype" in collection.name for collection in obj.users_collection):
            continue
        if obj.hide_render:
            continue
        names.append(obj)
    return names


def named(meshes, *prefixes):
    return [obj for obj in meshes if any(obj.name.startswith(prefix) for prefix in prefixes)]


def has_any(obj, *fragments):
    return any(fragment in obj.name for fragment in fragments)


def place_puff(obj, position, scale, rotation=(0.0, 0.0, 0.0)):
    if scale <= 0.002:
        obj.hide_render = True
        return
    obj.hide_render = False
    obj.location = Vector(position)
    obj.scale = (scale, scale, scale)
    obj.rotation_euler = rotation


def place_ellipsoid(obj, position, scale, rotation=(0.0, 0.0, 0.0)):
    if min(scale) <= 0.002:
        obj.hide_render = True
        return
    obj.hide_render = False
    obj.location = Vector(position)
    obj.scale = Vector(scale)
    obj.rotation_euler = rotation


def steam_cloud(rig, name, emitters, t, cycles=1.0, strength=1.0):
    """Поднимает полупрозрачные клубы пара из набора точек-эмиттеров.

    emitters: [(Vector, base_size), ...]. Каждому эмиттеру — три клуба,
    сдвинутых по фазе; размер плавно нарастает и сходит на нет к концу цикла.
    """
    objects = rig.helpers[name]
    cursor = 0
    for emitter_index, (emitter, base_size) in enumerate(emitters):
        for puff_index in range(3):
            phase = (t * cycles + float(puff_index) / 3.0 + emitter_index * 0.173) % 1.0
            fade_in = smoothstep(0.0, 0.18, phase)
            fade_out = 1.0 - smoothstep(0.62, 1.0, phase)
            scale = (base_size * strength) * (0.70 + 1.30 * phase) * fade_in * fade_out
            drift = Vector((
                0.075 * math.sin(TAU * (phase * 0.9 + emitter_index * 0.31)),
                0.040 * math.sin(TAU * (phase * 1.1 + emitter_index * 0.57)),
                0.0,
            ))
            position = emitter + drift + Vector((0.0, 0.0, 0.82 * strength * phase))
            place_puff(objects[cursor], position, scale, (phase * 2.1, phase * 1.3, 0.0))
            cursor += 1


# ---------------------------------------------------------------------------
# Пивоварня
# ---------------------------------------------------------------------------

def setup_brewery(rig, meshes):
    sign_objects = [
        obj for obj in named(meshes, "Sign_")
        if not obj.name.startswith("Sign_Iron_")
    ]
    rig.group("sign", sign_objects)
    crossbar = next((obj for obj in meshes if obj.name == "Sign_Iron_Crossbar"), None)
    pivot = rig.world_center([crossbar]) if crossbar is not None else rig.world_center(sign_objects)
    pivot.y = min(pivot.y, -1.70)
    rig.meta["sign_pivot"] = pivot

    emitters = []
    for name_fragment, base_size in (
        ("Brewhouse_Flue_Pot", 0.115),
        ("Kettle_East_Stack_Mouth", 0.062),
        ("Kettle_South_Left_Stack_Mouth", 0.062),
        ("Kettle_South_Right_Stack_Mouth", 0.062),
    ):
        obj = next((item for item in meshes if item.name == name_fragment), None)
        if obj is None:
            continue
        mn, mx = rig.world_bounds([obj])
        emitters.append((Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mx.z - 0.005)), base_size))
    rig.meta["emitters"] = emitters
    rig.helper_group("steam", len(emitters) * 3, steam_material())


def animate_brewery(rig, state, yaw, frame, frames, t):
    rig.pivots = rig.meta.get("sign_pivot", Vector((1.55, -1.915, 2.05)))
    swing = 0.075 * math.sin(TAU * t)
    for obj in rig.groups.get("sign", []):
        obj.matrix_world = rotation_about(rig.meta["sign_pivot"], (1.0, 0.0, 0.0), swing) @ rig.orig(obj)
    steam_cloud(rig, "steam", rig.meta.get("emitters", []), t, cycles=1.0, strength=1.0)


# ---------------------------------------------------------------------------
# Бар
# ---------------------------------------------------------------------------

def setup_bar(rig, meshes):
    sign_objects = [
        obj for obj in named(meshes, "BarSign_")
        if obj.name not in {"BarSign_Iron_Arm", "BarSign_Iron_Brace"}
    ]
    rig.group("sign", sign_objects)
    sign_bounds_min, sign_bounds_max = rig.world_bounds(sign_objects)
    pivot = Vector((
        (sign_bounds_min.x + sign_bounds_max.x) * 0.5,
        -1.402,
        sign_bounds_max.z - 0.004,
    ))
    rig.meta["sign_pivot"] = pivot

    door = named(meshes, "Door_Leaf", "Door_Ring")
    rig.group("door", door)
    door_min, door_max = rig.world_bounds(door) if door else (Vector(), Vector())
    hinge = Vector((door_min.x + 0.012, (door_min.y + door_max.y) * 0.5, 0.75)) if door else Vector()
    rig.meta["door_pivot"] = hinge

    emitters = []
    mouth = next((item for item in meshes if item.name == "Chimney_Mouth"), None)
    if mouth is not None:
        mn, mx = rig.world_bounds([mouth])
        emitters.append((Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mx.z - 0.005)), 0.105))
    rig.meta["emitters"] = emitters
    rig.helper_group("steam", len(emitters) * 3, steam_material())


def animate_bar(rig, state, yaw, frame, frames, t):
    sway = 0.085 * math.sin(TAU * t)
    for obj in rig.groups.get("sign", []):
        obj.matrix_world = rotation_about(rig.meta["sign_pivot"], (1.0, 0.0, 0.0), sway) @ rig.orig(obj)
    # Дверь приоткрывается и закрывается: приглашение войти в бар.
    door_open = 0.22 * (0.5 - 0.5 * math.cos(TAU * t))
    for obj in rig.groups.get("door", []):
        obj.matrix_world = rotation_about(rig.meta["door_pivot"], (0.0, 0.0, 1.0), door_open) @ rig.orig(obj)
    steam_cloud(rig, "steam", rig.meta.get("emitters", []), t, cycles=2.0, strength=1.0)


# ---------------------------------------------------------------------------
# Склады
# ---------------------------------------------------------------------------

def setup_storage(rig, meshes, resource):
    medallion = named(meshes, "Resource_Medallion_")
    rig.group("medallion", medallion)
    glass = next((obj for obj in meshes if obj.name == "Resource_Medallion_Glass"), None)
    rig.meta["medallion_center"] = rig.world_center([glass] if glass else medallion)

    lanterns = named(meshes, "WallLantern_Glass", "RoofLantern_Glass")
    rig.meta["lanterns"] = [(obj, rig.world_center([obj])) for obj in lanterns]
    for obj in lanterns:
        rig.orig(obj)

    finials = [
        obj for obj in meshes
        if obj.name.startswith("Roof_Finial_Ball") or obj.name.startswith("Roof_Finial_Spire")
        or obj.name.startswith("RoofLantern_Finial") or obj.name.startswith("RoofLantern_Spire")
    ]
    rig.group("finials", finials)

    all_meshes = meshes
    mn, mx = rig.world_bounds(all_meshes)
    rig.meta["top_z"] = mx.z
    rig.meta["center_xy"] = Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, 0.0))
    rig.helper_group("motes", 7, mote_material(resource))


def animate_storage(rig, state, yaw, frame, frames, t):
    pulse = 1.0 + 0.055 * math.sin(TAU * t)
    for obj in rig.groups.get("medallion", []):
        obj.matrix_world = scale_about(rig.meta["medallion_center"], pulse) @ rig.orig(obj)
    lantern_factor = 1.0 + 0.075 * math.sin(TAU * t + 0.7)
    for obj, center in rig.meta.get("lanterns", []):
        obj.matrix_world = scale_about(center, lantern_factor) @ rig.orig(obj)
    bob = 0.022 * math.sin(TAU * 2.0 * t)
    for obj in rig.groups.get("finials", []):
        obj.matrix_world = translation((0.0, 0.0, bob)) @ rig.orig(obj)
    # Искры ресурса кружат и поднимаются над крышей.
    objects = rig.helpers["motes"]
    center = rig.meta["center_xy"]
    top = float(rig.meta["top_z"])
    for index, obj in enumerate(objects):
        phase = (t + float(index) / float(len(objects))) % 1.0
        angle = TAU * float(index) / float(len(objects)) + TAU * t * 0.42
        radius = 0.62 + 0.13 * float(index % 2)
        position = Vector((
            center.x + math.cos(angle) * radius,
            center.y + math.sin(angle) * radius * 0.86,
            top - 0.62 + 0.58 * phase + 0.035 * math.sin(angle * 2.0),
        ))
        fade = smoothstep(0.0, 0.18, phase) * (1.0 - smoothstep(0.68, 1.0, phase))
        scale = 0.032 * (0.55 + 0.75 * math.sin(math.pi * phase)) * fade
        place_puff(obj, position, scale)


# ---------------------------------------------------------------------------
# Скважины
# ---------------------------------------------------------------------------

def setup_well(rig, meshes):
    rig.group("bubbles", named(meshes, "INST_WellFoamBubble"))
    rig.group("drops", named(meshes, "INST_WellDrop"))
    rig.group("sparks", named(meshes, "INST_WellSpark"))
    rig.group("gems", named(meshes, "INST_WellGem"))
    rig.group("ripples", named(meshes, "Water_Ripple_A", "Water_Ripple_B"))
    rig.group("waters", named(meshes, "Basin_Water", "UpperBowl_Water", "TopCup_Water"))
    crystal = named(meshes, "TopCrystal")
    rig.group("crystal", crystal)
    rig.meta["crystal_center"] = rig.world_center(crystal) if crystal else Vector()
    finials = named(meshes, "Finial_Ball", "Finial_Spire", "Finial_Tip")
    rig.group("finials", finials)


def animate_well(rig, state, yaw, frame, frames, t):
    for index, obj in enumerate(rig.groups.get("bubbles", [])):
        phase = (index * 0.618 + 0.13) % 1.0
        offset = Vector((0.0, 0.0, 0.022 * math.sin(TAU * (t + phase))))
        center = rig.world_center([obj])
        factor = 1.0 + 0.14 * math.sin(TAU * (t + phase * 1.7))
        obj.matrix_world = translation(offset) @ scale_about(center, factor) @ rig.orig(obj)
    for index, obj in enumerate(rig.groups.get("drops", [])):
        phase = (index * 0.487 + 0.21) % 1.0
        offset = Vector((0.0, 0.0, 0.024 * math.sin(TAU * (t + phase))))
        factor = 1.0 + 0.18 * math.sin(TAU * (t + phase * 1.3))
        center = rig.world_center([obj])
        obj.matrix_world = translation(offset) @ scale_about(center, factor) @ rig.orig(obj)
    for index, obj in enumerate(rig.groups.get("sparks", [])):
        phase = (index * 0.31 + 0.11) % 1.0
        factor = 0.55 + 0.65 * abs(math.sin(TAU * (t + phase)))
        center = rig.world_center([obj])
        obj.matrix_world = scale_about(center, factor) @ rig.orig(obj)
    for index, obj in enumerate(rig.groups.get("gems", [])):
        phase = index * 0.125
        center = rig.world_center([obj])
        angle = TAU * (t + phase)
        obj.matrix_world = rotation_about(center, (0.0, 0.0, 1.0), angle) @ rig.orig(obj)
    for index, obj in enumerate(rig.groups.get("ripples", [])):
        phase = 0.17 * index
        center = rig.world_center([obj])
        factor = 1.0 + 0.075 * math.sin(TAU * (t + phase))
        obj.matrix_world = scale_about(center, (factor, factor, 1.0)) @ rig.orig(obj)
    for index, obj in enumerate(rig.groups.get("waters", [])):
        phase = 0.21 * index
        center = rig.world_center([obj])
        factor = 1.0 + 0.025 * math.sin(TAU * (t + phase))
        obj.matrix_world = scale_about(center, (factor, factor, 1.0)) @ rig.orig(obj)
    if rig.groups.get("crystal"):
        center = rig.meta.get("crystal_center", Vector())
        spin = rotation_about(center, (0.0, 0.0, 1.0), TAU * t)
        bob = translation((0.0, 0.0, 0.028 * math.sin(TAU * 2.0 * t)))
        for obj in rig.groups["crystal"]:
            obj.matrix_world = bob @ spin @ rig.orig(obj)
    if rig.groups.get("finials"):
        factor = 1.0 + 0.035 * math.sin(TAU * t + 0.6)
        for obj in rig.groups["finials"]:
            center = rig.world_center([obj])
            obj.matrix_world = scale_about(center, factor) @ rig.orig(obj)


# ---------------------------------------------------------------------------
# Алтарь
# ---------------------------------------------------------------------------

def setup_altar(rig, meshes):
    rays = named(meshes, "Altar_SunRay")
    rig.group("rays", rays)
    rig.meta["rays_center"] = rig.world_center(rays) if rays else Vector()
    gem = next((obj for obj in meshes if obj.name == "Statue_ChestGem"), None)
    rig.meta["gem"] = gem
    rig.meta["gem_center"] = rig.world_center([gem]) if gem else Vector()
    foams = named(meshes, "Statue_HammerFoam_")
    rig.group("hammer_foam", foams)
    rig.meta["foam_centers"] = {obj: rig.world_center([obj]) for obj in foams}
    mn, mx = rig.world_bounds(meshes)
    rig.meta["top_z"] = mx.z
    rig.helper_group("motes_gold", 3, mote_material("melnik"))
    rig.helper_group("motes_blue", 3, mote_material("badlight"))


def animate_altar(rig, state, yaw, frame, frames, t):
    work = state == "work"
    rays_center = rig.meta.get("rays_center", Vector())
    ray_angle = (0.62 if work else 0.055) * math.sin(TAU * t)
    pulse = 1.0 + (0.075 if work else 0.035) * math.sin(TAU * 2.0 * t if work else TAU * t)
    for obj in rig.groups.get("rays", []):
        matrix = rotation_about(rays_center, (0.0, 1.0, 0.0), ray_angle) @ rig.orig(obj)
        obj.matrix_world = scale_about(rays_center, pulse) @ matrix
    gem = rig.meta.get("gem")
    if gem is not None:
        factor = 1.0 + (0.24 if work else 0.09) * math.sin(TAU * (2.0 * t if work else t))
        gem.matrix_world = scale_about(rig.meta["gem_center"], factor) @ rig.orig(gem)
    for index, obj in enumerate(rig.groups.get("hammer_foam", [])):
        phase = index * 0.19
        factor = 1.0 + (0.20 if work else 0.06) * math.sin(TAU * (t + phase))
        obj.matrix_world = scale_about(rig.meta["foam_centers"][obj], factor) @ rig.orig(obj)
    # Синие и золотые искры поднимаются над солнечной розой.
    gold = rig.helpers["motes_gold"]
    blue = rig.helpers["motes_blue"]
    top = float(rig.meta.get("top_z", 4.0))
    center = Vector((0.0, -0.1, top - 0.9))
    for group_name, objects in (("gold", gold), ("blue", blue)):
        for index, obj in enumerate(objects):
            phase = (t + float(index) / float(len(objects)) + (0.0 if group_name == "gold" else 0.33)) % 1.0
            angle = TAU * float(index) / float(len(objects)) + TAU * t * (0.85 if work else 0.35) + (0.0 if group_name == "gold" else math.pi)
            radius = (0.62 if work else 0.48) + 0.10 * float(index % 2)
            position = center + Vector((math.cos(angle) * radius, math.sin(angle) * radius, 0.42 + 0.7 * phase))
            fade = smoothstep(0.0, 0.2, phase) * (1.0 - smoothstep(0.68, 1.0, phase))
            scale = (0.052 if work else 0.038) * (0.6 + 0.6 * math.sin(math.pi * phase)) * fade
            place_puff(obj, position, scale)


# ---------------------------------------------------------------------------
# Кран
# ---------------------------------------------------------------------------

def setup_crane(rig, meshes):
    valve = named(meshes, "Valve_Wheel", "Valve_Spoke_", "Valve_Hub")
    rig.group("valve", valve)
    wheel = next((obj for obj in meshes if obj.name == "Valve_Wheel"), None)
    rig.meta["valve_center"] = rig.world_center([wheel] if wheel else valve)
    rig.meta["valve_axis"] = Vector((math.sqrt(0.5), -math.sqrt(0.5), 0.0))

    needles = named(meshes, "Gauge_Main_Needle", "Gauge_Secondary_Needle")
    rig.group("needles", needles)
    rig.meta["needle_pivots"] = {}
    for needle in needles:
        hub_name = needle.name.replace("_Needle", "_Hub")
        hub = next((obj for obj in meshes if obj.name == hub_name), None)
        rig.meta["needle_pivots"][needle] = rig.world_center([hub] if hub else [needle])

    bucket = [
        obj for obj in named(meshes, "Bucket", "INST_CraneBucketRivet")
        if obj.name not in {"Bucket_Rope", "Bucket_Hook"}
    ]
    rig.group("bucket", bucket)
    rig.group("stream", named(meshes, "Beer_Stream", "Beer_Drop"))

    lid_knob = next((obj for obj in meshes if obj.name == "Boiler_LidKnob"), None)
    emitters = []
    if lid_knob is not None:
        mn, mx = rig.world_bounds([lid_knob])
        emitters.append((Vector(((mn.x + mx.x) * 0.5, (mn.y + mx.y) * 0.5, mx.z - 0.005)), 0.055))
    rig.meta["emitters"] = emitters
    rig.helper_group("steam", len(emitters) * 3, steam_material())

    spout = next((obj for obj in meshes if obj.name == "Pipe_SpoutLip"), None)
    spout_center = rig.world_center([spout]) if spout else Vector((0.2, 0.37, 1.58))
    rig.meta["spout"] = spout_center
    rig.helper_group("beer_drops", 4, existing_material([ "PBR_Water_Honey", "PBR_Amber_Glass"], (0.78, 0.42, 0.08)))


def animate_crane(rig, state, yaw, frame, frames, t):
    work = state == "work"
    valve_center = rig.meta["valve_center"]
    axis = rig.meta["valve_axis"]
    turns = 2.0 if work else 1.0
    for obj in rig.groups.get("valve", []):
        obj.matrix_world = rotation_about(valve_center, axis, TAU * turns * t) @ rig.orig(obj)
    for index, needle in enumerate(rig.groups.get("needles", [])):
        pivot = rig.meta["needle_pivots"].get(needle, needle.location)
        if work:
            angle = (0.78 if index == 0 else 0.55) + 0.11 * math.sin(TAU * 2.0 * t + index)
        else:
            angle = (0.26 if index == 0 else 0.18) * math.sin(TAU * t + index * 0.6)
        needle.matrix_world = rotation_about(pivot, axis, angle) @ rig.orig(needle)
    bucket_offset = Vector((0.0, 0.0, (0.045 if work else 0.018) * math.sin(TAU * (2.0 if work else 1.0) * t)))
    for obj in rig.groups.get("bucket", []):
        obj.matrix_world = translation(bucket_offset) @ rig.orig(obj)
    for index, obj in enumerate(rig.groups.get("stream", [])):
        center = rig.world_center([obj])
        factor = (1.0 + 0.24 * math.sin(TAU * 2.0 * t)) if work else (1.0 + 0.16 * math.sin(TAU * t + 0.5 * index))
        stretch = (1.0, 1.0, (1.35 if work else 1.0) * factor)
        obj.matrix_world = translation((0.0, 0.0, -0.025 if work else 0.0)) @ scale_about(center, stretch) @ rig.orig(obj)
    steam_cloud(rig, "steam", rig.meta.get("emitters", []), t, cycles=1.0, strength=(1.25 if work else 0.9))
    # Капли пива падают из носика в ведро; при работе — чаще и крупнее.
    spout = rig.meta["spout"]
    drops = rig.helpers["beer_drops"]
    count = len(drops)
    for index, obj in enumerate(drops):
        phase = (t * (2.0 if work else 1.0) + float(index) / float(count)) % 1.0
        position = spout + Vector((0.0, 0.0, -0.04 - 0.38 * phase))
        fade = smoothstep(0.0, 0.12, phase) * (1.0 - smoothstep(0.78, 1.0, phase))
        scale = (0.026 if work else 0.020) * (0.7 + 0.35 * phase) * fade
        place_ellipsoid(obj, position, (scale, scale, scale * 1.8))


# ---------------------------------------------------------------------------
# Пушка
# ---------------------------------------------------------------------------

CANNON_STATIC = (
    "Plinth_", "PowderKeg_", "Cannonball_", "INST_CannonDeckPlank", "INST_CannonKegStud",
)


def setup_cannon(rig, meshes):
    turret = [obj for obj in meshes if not obj.name.startswith(CANNON_STATIC)]
    rig.group("turret", turret)
    barrel = [
        obj for obj in turret
        if obj.name.startswith((
            "Cannon_Band", "Cannon_Barrel", "Cannon_BreechKnob", "Cannon_Vent",
            "Trunnion", "INST_CannonBandBolt", "INST_CannonRimBolt",
        ))
    ]
    rig.group("barrel", barrel)
    rig.helper_group("vent", 3, steam_material())
    rig.helper_group("fire_smoke", 5, steam_material())
    rig.helper_group("fire_glow", 3, flash_material())


def animate_cannon(rig, state, yaw, frame, frames, t, yaw_count):
    angle = TAU * float(yaw) / float(yaw_count)
    recoil = 0.0
    if state == "fire":
        recoil = 0.15 * curve(t, [(0.0, 0.0), (0.16, 1.0), (0.42, 0.64), (0.82, 0.12), (1.0, 0.0)])
    for obj in rig.groups["turret"]:
        matrix = rotation_about((0.0, 0.0, 0.0), (0.0, 0.0, 1.0), angle) @ rig.orig(obj)
        if obj in rig.groups["barrel"] and recoil > 0.0:
            offset = Matrix.Rotation(angle, 4, "Z") @ Vector((-recoil, 0.0, 0.0))
            matrix = translation(offset) @ matrix
        obj.matrix_world = matrix

    # Пар из затравочного отверстия: два клуба, фазы сдвинуты.
    vent = rig.helpers["vent"]
    for index, obj in enumerate(vent):
        phase = (t + float(index) / float(len(vent))) % 1.0
        local = Vector((
            0.035 * math.sin(TAU * (phase + index * 0.2)),
            0.035 * math.cos(TAU * (phase + index * 0.15)),
            1.18 + 0.34 * phase,
        ))
        world = Matrix.Rotation(angle, 4, "Z") @ local
        fade = smoothstep(0.0, 0.2, phase) * (1.0 - smoothstep(0.62, 1.0, phase))
        scale = 0.062 * (0.6 + 0.7 * phase) * fade
        place_puff(obj, world, scale)
    if state != "fire":
        return

    # Выстрел: клубы пара и светящиеся языки пламени из жерла.
    smoke = rig.helpers["fire_smoke"]
    glow = rig.helpers["fire_glow"]
    for index, obj in enumerate(smoke):
        local_t = clamp01((t - index * 0.045) / 0.62)
        if local_t <= 0.0 or local_t >= 1.0:
            continue
        progress = local_t
        fade = (1.0 - smoothstep(0.62, 1.0, progress)) * smoothstep(0.0, 0.12, progress)
        scale = (0.105 + 0.17 * progress) * fade
        local = Vector((
            0.92 - recoil + 0.75 * progress,
            math.sin(index * 2.4 + 0.3) * 0.10 * progress,
            1.08 + 0.22 * progress + math.cos(index * 1.9) * 0.06 * progress,
        ))
        world = Matrix.Rotation(angle, 4, "Z") @ local
        place_puff(obj, world, scale)
    for index, obj in enumerate(glow):
        local_t = clamp01((t - 0.04 - index * 0.07) / 0.36)
        if local_t <= 0.0 or local_t >= 1.0:
            continue
        fade = (1.0 - smoothstep(0.35, 1.0, local_t)) * smoothstep(0.0, 0.08, local_t)
        local = Vector((
            0.95 - recoil + 0.12 * local_t,
            math.sin(index * 1.7 + 0.4) * 0.045 * local_t,
            1.08 + 0.03 * local_t,
        ))
        world = Matrix.Rotation(angle, 4, "Z") @ local
        scale = (0.185 + 0.075 * local_t) * fade
        place_puff(obj, world, scale)


# ---------------------------------------------------------------------------
# Запуск
# ---------------------------------------------------------------------------

def main():
    parse_args()
    config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    if ASSET not in config["assets"]:
        raise SystemExit("Неизвестный asset: %s" % ASSET)
    spec = config["assets"][ASSET]
    scene = bpy.context.scene
    bpy.ops.wm.open_mainfile(filepath=str(HERE / spec["blend"]))
    scene = bpy.context.scene
    camera = scene.camera
    if camera is None:
        raise RuntimeError("В сцене %s нет камеры" % ASSET)
    camera_before = (
        camera.data.type, round(float(camera.data.ortho_scale), 6),
        tuple(round(v, 6) for v in camera.location),
    )
    if camera.data.type != "ORTHO" or abs(float(camera.data.ortho_scale) - 5.6568542495) > 0.01:
        raise RuntimeError("Камера %s не совпадает со спрайтовой: %s" % (ASSET, camera_before))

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
    scene.render.use_persistent_data = True
    scene.render.filepath = ""

    meshes = render_meshes(scene)
    rig = Rig(scene, ASSET, spec)
    animator = spec["animator"]
    if animator == "brewery":
        setup_brewery(rig, meshes)
    elif animator == "bar":
        setup_bar(rig, meshes)
    elif animator == "storage":
        setup_storage(rig, meshes, spec.get("resource", "melnik"))
    elif animator == "well":
        setup_well(rig, meshes)
    elif animator == "altar":
        setup_altar(rig, meshes)
    elif animator == "crane":
        setup_crane(rig, meshes)
    elif animator == "cannon":
        setup_cannon(rig, meshes)
    else:
        raise RuntimeError("Неизвестный аниматор: %s" % animator)

    target_dir = FRAME_DIR / ASSET
    target_dir.mkdir(parents=True, exist_ok=True)
    states = spec["states"]
    for state, state_spec in states.items():
        if ONLY_STATE and state != ONLY_STATE:
            continue
        frames = int(state_spec["frames"])
        yaws = int(state_spec["yaws"])
        for yaw in range(yaws):
            if ONLY_YAW >= 0 and yaw != ONLY_YAW:
                continue
            if yaw < ONLY_YAW_START or (ONLY_YAW_END >= 0 and yaw > ONLY_YAW_END):
                continue
            for frame in range(frames):
                if ONLY_FRAME >= 0 and frame != ONLY_FRAME:
                    continue
                if state == "fire":
                    t = 0.0 if frames <= 1 else float(frame) / float(frames - 1)
                else:
                    t = float(frame) / float(frames)
                rig.reset()
                if animator == "brewery":
                    animate_brewery(rig, state, yaw, frame, frames, t)
                elif animator == "bar":
                    animate_bar(rig, state, yaw, frame, frames, t)
                elif animator == "storage":
                    animate_storage(rig, state, yaw, frame, frames, t)
                elif animator == "well":
                    animate_well(rig, state, yaw, frame, frames, t)
                elif animator == "altar":
                    animate_altar(rig, state, yaw, frame, frames, t)
                elif animator == "crane":
                    animate_crane(rig, state, yaw, frame, frames, t)
                elif animator == "cannon":
                    animate_cannon(rig, state, yaw, frame, frames, t, yaws)
                bpy.context.view_layer.update()
                output = target_dir / ("%s_y%02d_%02d.png" % (state, yaw, frame))
                scene.render.filepath = str(output)
                bpy.ops.render.render(write_still=True)
                print("BUILDING_ANIM", ASSET, state, "yaw", yaw, "frame", frame)
    camera_after = (
        camera.data.type, round(float(camera.data.ortho_scale), 6),
        tuple(round(v, 6) for v in camera.location),
    )
    if camera_after != camera_before:
        raise RuntimeError("Камера изменилась во время анимации")
    print("BUILDING_ANIM_DONE", ASSET)


main()
