"""Render the 3D terrain, plaza/avenues, cypress trees and flower planters.

The sprite objects use the same orthographic 2:1 camera and anchor as the
buildings.  Ground tiles and the plaza are rendered with the same azimuth and
elevation and a 45.254834 px/m ground scale, so their geometry lines up with
the Godot isometric grid when placed at integer world coordinates.
"""

from __future__ import annotations

import math
import os
import sys
import time

import bpy
from mathutils import Vector


HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import village_kit as K  # noqa: E402


WORKSPACE = os.path.dirname(HERE)
RENDERS = os.path.join(HERE, "renders", "map")
MASTER = os.path.join(HERE, "map_3d_assets.blend")
ELEVATION = math.radians(30.0)
AZIMUTH = math.radians(-45.0)


def look_at(obj, target):
    direction = Vector(target) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


def make_world(scene, strength=0.22):
    world = bpy.data.worlds.get("MapWorld")
    if world is None:
        world = bpy.data.worlds.new("MapWorld")
    world.use_nodes = True
    background = world.node_tree.nodes.get("Background")
    background.inputs["Color"].default_value = (0.20, 0.19, 0.18, 1.0)
    background.inputs["Strength"].default_value = strength
    scene.world = world


def create_camera(collection, name, target_z, ortho_scale, distance=12.0):
    target = Vector((0.0, 0.0, target_z))
    direction = Vector((
        math.cos(ELEVATION) * math.cos(AZIMUTH),
        math.cos(ELEVATION) * math.sin(AZIMUTH),
        math.sin(ELEVATION),
    ))
    data = bpy.data.cameras.new(name + "_data")
    data.type = "ORTHO"
    data.ortho_scale = ortho_scale
    data.clip_start = 0.05
    data.clip_end = 150.0
    camera = bpy.data.objects.new(name, data)
    collection.objects.link(camera)
    camera.location = target + direction * distance
    look_at(camera, target)
    return camera, target, direction


def add_area_light(collection, name, position, target, energy, color, size):
    data = bpy.data.lights.new(name + "_data", "AREA")
    data.energy = energy
    data.color = color
    data.shape = "DISK"
    data.size = size
    obj = bpy.data.objects.new(name, data)
    collection.objects.link(obj)
    obj.location = position
    look_at(obj, target)
    return obj


def add_sun(collection, name, direction, energy, color, angle_deg):
    data = bpy.data.lights.new(name + "_data", "SUN")
    data.energy = energy
    data.color = color
    data.angle = math.radians(angle_deg)
    obj = bpy.data.objects.new(name, data)
    collection.objects.link(obj)
    obj.location = Vector(direction).normalized() * 20.0
    look_at(obj, (0.0, 0.0, 0.0))
    return obj


def create_sprite_rig(scene):
    collection = bpy.data.collections.new("MapSpriteRig")
    scene.collection.children.link(collection)
    camera, target, direction = create_camera(collection, "MapSpriteCamera", 1.097167280621632, 5.656854249492381)
    right = Vector((math.cos(AZIMUTH + math.pi * 0.5), math.sin(AZIMUTH + math.pi * 0.5), 0.0))
    up = Vector((-math.sin(ELEVATION) * math.cos(AZIMUTH), -math.sin(ELEVATION) * math.sin(AZIMUTH), math.cos(ELEVATION)))
    towards = Vector((direction.x, direction.y, 0.0)).normalized()
    add_area_light(collection, "MapKey", target + towards * 6.0 - right * 5.0 + up * 4.5, target, 1600.0, (1.0, 0.90, 0.77), 4.5)
    add_area_light(collection, "MapFill", target + towards * 5.0 + right * 5.0 + up * 1.5, target, 480.0, (0.78, 0.86, 1.0), 6.0)
    add_area_light(collection, "MapRim", target - towards * 4.0 + right * 3.5 + up * 5.0, target, 650.0, (1.0, 0.84, 0.66), 3.5)
    return collection, camera


def create_ground_rig(scene):
    collection = bpy.data.collections.new("MapGroundRig")
    scene.collection.children.link(collection)
    camera, target, direction = create_camera(collection, "MapGroundCamera", 0.0, 1.4142135623730951)
    right = Vector((0.70710678, 0.70710678, 0.0))
    up = Vector((-0.35355339, 0.35355339, 0.8660254))
    towards = Vector((direction.x, direction.y, 0.0)).normalized()
    add_sun(collection, "MapSunKey", towards * 6.0 - right * 5.0 + up * 7.0, 3.2, (1.0, 0.91, 0.80), 8.0)
    add_sun(collection, "MapSunFill", towards * 4.0 + right * 6.0 + up * 4.0, 0.9, (0.80, 0.88, 1.0), 22.0)
    add_sun(collection, "MapSunRim", -towards * 5.0 + right * 3.0 + up * 7.0, 1.0, (1.0, 0.90, 0.76), 14.0)
    return collection, camera


def new_asset(scene, name):
    collection = bpy.data.collections.new(name)
    scene.collection.children.link(collection)
    root = bpy.data.objects.new(name + "_ROOT", None)
    root.empty_display_type = "PLAIN_AXES"
    root.empty_display_size = 0.25
    collection.objects.link(root)
    K.set_target(collection, root)
    return collection, root


def render_only(scene, target_collection, rig_collection, image_path, res, samples):
    for collection in scene.collection.children:
        if collection in (rig_collection,):
            collection.hide_render = False
        else:
            collection.hide_render = collection != target_collection
    scene.camera = next(obj for obj in rig_collection.objects if obj.type == "CAMERA")
    scene.render.resolution_x = res
    scene.render.resolution_y = res
    scene.render.resolution_percentage = 100
    scene.cycles.samples = samples
    scene.render.filepath = image_path
    started = time.time()
    bpy.ops.render.render(write_still=True)
    print(f"MAP_RENDERED {os.path.basename(image_path)} res={res} seconds={time.time() - started:.1f}", flush=True)


# ---------------------------------------------------------------------------
# Cypress trees and planters (building-style sprite camera)
# ---------------------------------------------------------------------------

def build_cypress(scene, name, height, width_factor, seed):
    collection, root = new_asset(scene, name)
    M = K.M
    cyp_dark = K.make_material("V3D_Cypress_Dark", "#183326", "#254A32", roughness=0.88, noise_scale=24.0, bump_strength=0.22)
    cyp_mid = K.make_material("V3D_Cypress_Mid", "#28523A", "#3A6645", roughness=0.88, noise_scale=24.0, bump_strength=0.2)
    cyp_light = K.make_material("V3D_Cypress_Light", "#4C7950", "#385F3F", roughness=0.86, noise_scale=26.0, bump_strength=0.18)
    crown_bottom = height * 0.17
    # Root flare and short trunk.
    K.lathe("Trunk", [(0.0, 0.0), (0.115, 0.0), (0.105, 0.09), (0.075, 0.24), (0.068, crown_bottom + 0.10), (0.0, crown_bottom + 0.10)], M.wood, sides=20)
    # A softly irregular column-shaped crown as the main volume.
    profile = [
        (0.0, crown_bottom), (0.055 * width_factor, crown_bottom), (0.145 * width_factor, crown_bottom + 0.10),
        (0.215 * width_factor, crown_bottom + 0.27), (0.275 * width_factor, height * 0.44),
        (0.285 * width_factor, height * 0.58), (0.25 * width_factor, height * 0.72),
        (0.195 * width_factor, height * 0.84), (0.125 * width_factor, height * 0.93),
        (0.045 * width_factor, height * 0.985), (0.0, height),
    ]
    K.lathe("CrownCore", profile, cyp_dark, sides=24)
    # Overlapping teardrop foliage pads break up the silhouette and catch light.
    pads = [
        (-0.13, 0.02, 0.28, 0.15, 0.13, 0.34, -18, 8, cyp_dark),
        (0.15, -0.05, 0.34, 0.15, 0.14, 0.32, 14, -12, cyp_mid),
        (0.04, 0.15, 0.43, 0.15, 0.13, 0.36, 8, 6, cyp_mid),
        (-0.11, -0.12, 0.52, 0.14, 0.14, 0.35, -10, 16, cyp_mid),
        (0.15, 0.10, 0.62, 0.14, 0.12, 0.33, 16, -6, cyp_dark),
        (-0.03, 0.15, 0.70, 0.13, 0.12, 0.29, 2, 10, cyp_light),
        (-0.09, -0.06, 0.78, 0.11, 0.11, 0.26, -16, 4, cyp_dark),
        (0.04, 0.02, 0.87, 0.09, 0.09, 0.24, 10, 0, cyp_mid),
    ]
    for index, (px, py, nz, sx, sy, sz, tilt_x, tilt_y, material) in enumerate(pads):
        # Small deterministic per-variant jitter.
        jitter = ((seed * 37 + index * 53) % 17) / 100.0 - 0.08
        obj = K.sphere(
            f"FoliagePad{index}",
            (px * width_factor + jitter, py * width_factor - jitter * 0.5, height * nz + jitter * 0.3),
            sz, material, scale=(sx / sz * width_factor, sy / sz * width_factor, 1.0), segments=16, rings=10,
        )
        obj.rotation_euler = (math.radians(tilt_x), math.radians(tilt_y), 0.0)
    # A few lighter tufts on the lit (left/top) side.
    for index, (px, py, nz, scale) in enumerate(((-0.08, -0.03, 0.46, 0.10), (-0.02, -0.08, 0.69, 0.085), (-0.04, 0.00, 0.90, 0.070))):
        obj = K.sphere(f"LitTuft{index}", (px * width_factor, py * width_factor, height * nz), scale, cyp_light, scale=(0.8, 0.7, 1.75), segments=14, rings=8)
        obj.rotation_euler = (math.radians(-8), math.radians(10), 0.0)
    K.sphere("TopTuft", (0.0, 0.0, height - 0.015), 0.055 * width_factor, cyp_mid, scale=(0.72, 0.72, 2.2), segments=14, rings=8)
    return collection, root


def build_planter(scene, name, style):
    collection, root = new_asset(scene, name)
    M = K.M
    if style == "amber":
        pot_material = M.plaster_peach
        accent = M.gold
        flowers = [M.flower_red, M.flower_yellow, M.gold, M.flower_pink, M.flower_yellow, M.foam]
    else:
        pot_material = M.cloth_dark
        accent = M.gold
        flowers = [M.flower_pink, M.blue_light, M.flower_pink, M.glass_blue, M.foam, M.flower_yellow]
    # Classical amphora-shaped terracotta planter.
    pot_profile = [
        (0.0, 0.0), (0.18, 0.0), (0.23, 0.025), (0.22, 0.09), (0.295, 0.24),
        (0.31, 0.36), (0.285, 0.42), (0.335, 0.475), (0.335, 0.525), (0.29, 0.53),
        (0.265, 0.47), (0.235, 0.43), (0.0, 0.43),
    ]
    K.lathe("PlanterBody", pot_profile, pot_material, sides=32)
    K.torus("PlanterRim", (0, 0, 0.51), 0.318, 0.028, accent, major_segments=36, minor_segments=8)
    K.torus("PlanterFoot", (0, 0, 0.045), 0.215, 0.022, accent, major_segments=32, minor_segments=7)
    K.cyl("PlanterSoil", (0, 0, 0.485), 0.267, 0.03, M.wood_dark, vertices=32)
    # Foliage mound.
    foliage = [
        (0.0, 0.0, 0.67, 0.22, M.green), (-0.18, 0.01, 0.62, 0.145, M.green), (0.18, 0.02, 0.62, 0.145, M.green),
        (0.02, -0.16, 0.63, 0.14, M.green_light), (0.06, 0.15, 0.64, 0.13, M.green), (-0.10, -0.12, 0.73, 0.115, M.green_light),
        (0.12, -0.08, 0.73, 0.10, M.green_light),
    ]
    for index, (x, y, z, r, material) in enumerate(foliage):
        K.sphere(f"PlanterLeaf{index}", (x, y, z), r, material, scale=(1.0, 1.0, 0.82), segments=16, rings=9)
    # Little blossoms sitting on the foliage mound.
    blossom_positions = [
        (-0.14, -0.17, 0.70), (0.02, -0.21, 0.71), (0.17, -0.13, 0.70), (-0.22, 0.02, 0.69),
        (-0.08, 0.11, 0.79), (0.11, 0.12, 0.78), (0.21, 0.04, 0.71), (0.0, -0.04, 0.87),
        (-0.14, -0.05, 0.82),
    ]
    if style == "sapphire":
        blossom_positions.append((0.06, 0.19, 0.83))
    for index, (x, y, z) in enumerate(blossom_positions):
        material = flowers[index % len(flowers)]
        K.sphere(f"Blossom{index}", (x, y, z), 0.047 if index % 2 == 0 else 0.038, material, scale=(1.0, 1.0, 0.8), segments=14, rings=8)
        if index % 2 == 0:
            K.sphere(f"BlossomHeart{index}", (x - 0.012, y - 0.012, z + 0.022), 0.018, M.foam, segments=10, rings=6)
    # trailing ivy on the side
    for index, (x, y, z, r) in enumerate(((0.29, -0.10, 0.48, 0.055), (0.34, -0.02, 0.38, 0.05), (0.32, 0.03, 0.28, 0.04))):
        K.sphere(f"Ivy{index}", (x, y, z), r, M.green_light, scale=(0.9, 1.0, 1.3), segments=12, rings=7)
    return collection, root


# ---------------------------------------------------------------------------
# Ground tiles (rendered as a flat 3D surface with real relief details)
# ---------------------------------------------------------------------------

def tile_plane(name, material):
    return K.mesh_object(name, [(-0.5, -0.5, 0.0), (0.5, -0.5, 0.0), (0.5, 0.5, 0.0), (-0.5, 0.5, 0.0)], [(0, 1, 2, 3)], material, bevel=0.0)


def grass_blade(name, x, y, height, radius=0.018, material=None, tilt=(0.0, 0.0), vertices=5):
    K.bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius, radius2=0.002, depth=height, location=(x, y, height * 0.5))
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(material or K.M.green_light)
    for owner in list(obj.users_collection):
        owner.objects.unlink(obj)
    K.COLLECTION.objects.link(obj)
    obj.parent = K.ROOT
    obj.rotation_euler = (tilt[0], tilt[1], 0.0)
    return obj


def build_tile(scene, row, variant, materials):
    prefix = "tile_sand" if row == 0 else "tile_grass"
    name = f"{prefix}_{variant}"
    collection, root = new_asset(scene, name)
    if row == 0:
        base_mat = materials["sand"][variant]
    else:
        base_mat = materials["grass"][variant]
    tile_plane("GroundPlate", base_mat)
    if row == 0 and variant == 2:
        for index, (x, y, r, mat) in enumerate(((-0.21, 0.15, 0.038, K.M.stone_light), (0.18, -0.16, 0.034, K.M.stone_warm), (0.03, 0.26, 0.027, K.M.stone_light), (-0.20, -0.17, 0.022, K.M.gold_dark))):
            K.sphere(f"Pebble{index}", (x, y, r * 0.35), r, mat, scale=(1.2, 0.9, 0.55), segments=14, rings=7)
        leaf = K.sphere("DryLeaf", (0.22, 0.16, 0.012), 0.065, K.M.plaster_peach, scale=(0.55, 1.35, 0.10), segments=12, rings=6)
        leaf.rotation_euler = (0.0, 0.0, math.radians(35))
    elif row == 0 and variant == 3:
        K.box("MosaicOuter", (0.0, 0.0, 0.008), (0.22, 0.22, 0.016), K.M.plaster_peach, bevel=0.008, rotation=(0.0, 0.0, math.pi * 0.25))
        K.box("MosaicInner", (0.0, 0.0, 0.015), (0.14, 0.14, 0.018), materials["mosaic_inner"], bevel=0.006, rotation=(0.0, 0.0, math.pi * 0.25))
        K.box("MosaicCore", (0.0, 0.0, 0.023), (0.055, 0.055, 0.018), K.M.gold, bevel=0.005, rotation=(0.0, 0.0, math.pi * 0.25))
    elif row == 1 and variant == 2:
        for index, (x, y, h, rad, tilt_x, tilt_y, mat) in enumerate(((-0.13, 0.06, 0.105, 0.022, 0.12, -0.15, K.M.green_light), (-0.02, -0.08, 0.085, 0.02, -0.18, 0.1, K.M.green), (0.10, 0.10, 0.09, 0.02, 0.08, 0.16, K.M.green_light), (0.15, -0.11, 0.07, 0.018, -0.12, -0.1, K.M.green))):
            grass_blade(f"Blade{index}", x, y, h, rad, mat, (tilt_x, tilt_y))
    elif row == 1 and variant == 3:
        for index, (x, y, h, rad, tilt_x, tilt_y, mat) in enumerate(((-0.19, 0.14, 0.10, 0.022, 0.1, -0.14, K.M.green), (0.18, -0.12, 0.085, 0.02, -0.12, 0.1, K.M.green_light))):
            grass_blade(f"Blade{index}", x, y, h, rad, mat, (tilt_x, tilt_y))
        for index, (x, y, h, color) in enumerate(((-0.07, 0.09, 0.115, K.M.flower_yellow), (0.08, 0.14, 0.10, K.M.foam), (0.12, -0.02, 0.11, K.M.flower_pink), (-0.10, -0.09, 0.095, K.M.flower_yellow))):
            K.cyl(f"Stem{index}", (x, y, h * 0.5), 0.008, h, K.M.green, vertices=6, rotation=(0.08 * (index - 1.5), 0.06 * index, 0))
            K.sphere(f"Petal{index}", (x + 0.015 * index, y, h + 0.018), 0.027, color, scale=(1.0, 1.0, 0.6), segments=14, rings=8)
            if index % 2 == 0:
                K.sphere(f"PetalHeart{index}", (x + 0.015 * index, y, h + 0.032), 0.013, K.M.gold, segments=10, rings=6)
    return collection, root


# ---------------------------------------------------------------------------
# Large plaza + four avenues; tops at z = 0 so they align with the tile grid
# ---------------------------------------------------------------------------

def flat_to_world(x, y):
    # Godot flat x -> Blender X, Godot flat y -> Blender -Y.
    return (x, -y)


def sector_ring_slab(name, r_in, r_out, a0, a1, top_z, thickness, material, bevel, arc_segments=5):
    perimeter = []
    for index in range(arc_segments + 1):
        angle = a0 + (a1 - a0) * index / arc_segments
        perimeter.append((r_in, angle))
    for index in range(arc_segments, -1, -1):
        angle = a0 + (a1 - a0) * index / arc_segments
        perimeter.append((r_out, angle))
    count = len(perimeter)
    top = []
    bottom = []
    for radius, angle in perimeter:
        x, y = flat_to_world(radius * math.cos(angle), radius * math.sin(angle))
        top.append((x, y, top_z))
        bottom.append((x, y, top_z - thickness))
    faces = [tuple(range(count)), tuple(range(count * 2 - 1, count - 1, -1))]
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))
    return K.mesh_object(name, top + bottom, faces, material, bevel=bevel)


def flat_polygon_slab(name, points, top_z, thickness, material, bevel=0.0):
    count = len(points)
    top = [(x, -y, top_z) for x, y in points]
    bottom = [(x, -y, top_z - thickness) for x, y in points]
    faces = [tuple(range(count)), tuple(range(count * 2 - 1, count - 1, -1))]
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))
    return K.mesh_object(name, top + bottom, faces, material, bevel=bevel)


def ground_materials():
    def gm(name, a, b, rough=0.9, noise=14.0, bump=0.15, metallic=0.0):
        return K.make_material("Map_" + name, a, b, roughness=rough, metallic=metallic, noise_scale=noise, bump_strength=bump)
    return {
        "sand": [
            gm("TileSandA", "#CDB183", "#BD9E6D", noise=17.0, bump=0.22),
            gm("TileSandB", "#C7AA7A", "#B69664", noise=17.0, bump=0.22),
            gm("TileSandC", "#D0B587", "#BF9F6C", noise=18.0, bump=0.24),
            gm("TileSandD", "#CCB083", "#BB9C6C", noise=18.0, bump=0.22),
        ],
        "grass": [
            gm("TileGrassA", "#768650", "#627341", noise=18.0, bump=0.22),
            gm("TileGrassB", "#6F804B", "#5B6C3D", noise=18.0, bump=0.22),
            gm("TileGrassC", "#7C8B55", "#677746", noise=18.0, bump=0.24),
            gm("TileGrassD", "#788750", "#637341", noise=18.0, bump=0.22),
        ],
        "plaza_dark": gm("PlazaDark", "#B18A5D", "#9B744B", rough=0.88, noise=14.0, bump=0.18),
        "mortar": gm("Mortar", "#8B7152", "#755D42", rough=0.96, noise=18.0, bump=0.10),
        "wedge_cream": gm("WedgeCream", "#DCC49A", "#CDB083", rough=0.86, noise=16.0, bump=0.17),
        "wedge_sand": gm("WedgeSand", "#C8AA7B", "#B69666", rough=0.88, noise=16.0, bump=0.17),
        "inner_light": gm("InnerLight", "#E5D1A8", "#D6BE92", rough=0.86, noise=16.0, bump=0.15),
        "inner_warm": gm("InnerWarm", "#D8C094", "#C8AA7E", rough=0.87, noise=16.0, bump=0.15),
        "avenue_light": gm("AvenueLight", "#DCC397", "#CEB184", rough=0.86, noise=16.0, bump=0.16),
        "avenue_mid": gm("AvenueMid", "#D0B487", "#C1A274", rough=0.87, noise=16.0, bump=0.16),
        "avenue_dark": gm("AvenueDark", "#C5A676", "#B69667", rough=0.88, noise=16.0, bump=0.16),
        "curb": gm("Curb", "#E6D2AB", "#D3BA90", rough=0.82, noise=14.0, bump=0.14),
        "goldstone": gm("GoldStone", "#C99F58", "#B38845", rough=0.55, noise=10.0, bump=0.08, metallic=0.25),
        "star": gm("StarCream", "#F0DDB4", "#E0C89B", rough=0.78, noise=12.0, bump=0.10),
        "mosaic_inner": gm("MosaicInner", "#E9D5AC", "#D7BD92", noise=14.0, bump=0.12),
    }


def build_plaza(scene, materials):
    collection, root = new_asset(scene, "PlazaAvenues")
    # A low mortar bed fills the joints of the radial slabs.
    K.cyl("MortarBed", (0, 0, -0.039), 7.36, 0.046, materials["mortar"], vertices=96)
    # Outer ring: 28 alternating wedge slabs, lowered tops all at z=0.
    wedges = 28
    for index in range(wedges):
        a0 = math.tau * index / wedges + 0.010
        a1 = math.tau * (index + 1) / wedges - 0.010
        material = materials["wedge_cream"] if index % 2 == 0 else materials["wedge_sand"]
        sector_ring_slab(f"OuterWedge{index:02d}", 5.51, 7.31, a0, a1, 0.0, 0.045, material, 0.012, arc_segments=5)
    # Inner field: 24 radial slabs in two warm cream tones.
    inner = 24
    for index in range(inner):
        a0 = math.tau * index / inner + 0.008
        a1 = math.tau * (index + 1) / inner - 0.008
        material = materials["inner_light"] if index % 2 == 0 else materials["inner_warm"]
        sector_ring_slab(f"InnerWedge{index:02d}", 2.15, 5.42, a0, a1, 0.0, 0.045, material, 0.012, arc_segments=6)
    # Narrow gilded separator rings between the zones.
    for label, r_in, r_out, top, material in (("OuterGold", 5.45, 5.49, 0.012, materials["goldstone"]), ("InnerGold", 2.10, 2.15, 0.012, materials["goldstone"])):
        segments = 84
        for index in range(segments):
            a0 = math.tau * index / segments
            a1 = math.tau * (index + 1) / segments - 0.003
            sector_ring_slab(f"{label}{index:02d}", r_in, r_out, a0, a1, top, 0.04, material, 0.004, arc_segments=2)
    # Central mosaic: dark stone disc with a sixteen-point gilded-cream star.
    K.cyl("Medallion", (0, 0, -0.030), 2.09, 0.06, materials["plaza_dark"], vertices=72)
    star_points = []
    for index in range(32):
        angle = math.tau * index / 32.0 + math.pi * 0.5
        radius = 1.86 if index % 2 == 0 else 0.78
        star_points.append((radius * math.cos(angle), radius * math.sin(angle)))
    flat_polygon_slab("CompassStar", star_points, 0.010, 0.014, materials["star"], 0.005)
    K.cyl("StarCore", (0, 0, 0.012), 0.31, 0.018, materials["goldstone"], vertices=32)
    # Outer curb built from 72 beveled curb stones.
    curb_segments = 72
    for index in range(curb_segments):
        a0 = math.tau * index / curb_segments + 0.004
        a1 = math.tau * (index + 1) / curb_segments - 0.004
        sector_ring_slab(f"Curb{index:02d}", 7.34, 7.58, a0, a1, 0.018, 0.065, materials["curb"], 0.012, arc_segments=2)
    # Four avenue strips, two lanes each, with slightly staggered warm stone slabs.
    slabs = 0
    start = 7.96
    step = 0.93
    slab_width = 0.85
    slab_length = 0.835
    lane_centers = (-0.47, 0.47)
    for along_x in (True, False):
        for sign in (-1, 1):
            position = 0
            while start + position < 15.0 - 0.05:
                # The last slab may be shorter so that the avenue reaches the
                # 30 x 30 village boundary exactly instead of stopping early.
                length_here = min(slab_length, 15.0 - (start + position))
                if length_here < 0.25:
                    break
                center_along = sign * (start + position + length_here * 0.5)
                for lane_index, lane in enumerate(lane_centers):
                    lane_offset = lane * (1 if sign > 0 else 1)
                    if along_x:
                        fx, fy = center_along, lane_offset
                        size = (length_here, slab_width)
                    else:
                        fx, fy = lane_offset, center_along
                        size = (slab_width, length_here)
                    material = (materials["avenue_light"], materials["avenue_mid"], materials["avenue_dark"])[(int(round(position / step)) + lane_index + (0 if along_x else 1)) % 3]
                    wx, wy = flat_to_world(fx, fy)
                    K.box(f"Avenue{'X' if along_x else 'Y'}_{'P' if sign > 0 else 'N'}_{position}_{lane_index}", (wx, wy, -0.0225), (size[0], size[1], 0.045), material, bevel=0.018)
                    slabs += 1
                position += step
    root["avenue_slabs"] = slabs
    root["plaza_radius_cells"] = 7.6
    print("MAP_PLAZA_GEOMETRY", "slabs", slabs, flush=True)
    return collection, root


def main():
    only_plaza = "--only-plaza" in sys.argv
    os.makedirs(RENDERS, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.use_denoising = True
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "8"
    scene.render.resolution_percentage = 100
    make_world(scene, 0.22)
    K.init_palette()
    sprite_rig, sprite_camera = create_sprite_rig(scene)
    sprite_assets = []
    if not only_plaza:
        for index, (height, width, seed) in enumerate(((2.62, 0.90, 1), (2.82, 1.00, 2), (2.96, 1.10, 3))):
            collection, root = build_cypress(scene, f"Cypress_{index + 1}", height, width, seed)
            sprite_assets.append((collection, root))
            render_only(scene, collection, sprite_rig, os.path.join(RENDERS, f"cypress_{index + 1}.png"), 768, 64)
        for index, style in enumerate(("amber", "sapphire")):
            collection, root = build_planter(scene, f"Planter_{index + 1}", style)
            sprite_assets.append((collection, root))
            render_only(scene, collection, sprite_rig, os.path.join(RENDERS, f"planter_{index + 1}.png"), 768, 64)
    # Ground rig shares the exact azimuth/elevation but looks at the ground origin.
    sprite_rig.hide_render = True
    rig = bpy.data.collections.new("MapGroundRig")
    scene.collection.children.link(rig)
    camera, _, _ = create_camera(rig, "MapGroundCamera", 0.0, 1.4142135623730951)
    right = Vector((0.70710678, 0.70710678, 0.0))
    up = Vector((-0.35355339, 0.35355339, 0.8660254))
    towards = Vector((math.cos(AZIMUTH) * math.cos(ELEVATION), math.sin(AZIMUTH) * math.cos(ELEVATION), 0.0)).normalized()
    add_sun(rig, "MapSunKey", towards * 6.0 - right * 5.0 + up * 7.0, 3.0, (1.0, 0.91, 0.80), 8.0)
    add_sun(rig, "MapSunFill", towards * 4.0 + right * 6.0 + up * 4.0, 0.85, (0.80, 0.88, 1.0), 22.0)
    add_sun(rig, "MapSunRim", -towards * 5.0 + right * 3.0 + up * 7.0, 0.95, (1.0, 0.90, 0.76), 14.0)
    make_world(scene, 0.38)
    scene.camera = camera
    # Build and render the eight terrain tiles.
    materials = ground_materials()
    tile_assets = []
    if not only_plaza:
        for row in range(2):
            for variant in range(4):
                collection, root = build_tile(scene, row, variant, materials)
                tile_assets.append((row, variant, collection, root))
                render_only(scene, collection, rig, os.path.join(RENDERS, f"tile_{'sand' if row == 0 else 'grass'}_{variant}.png"), 512, 48)
    # Large plaza overlay.
    for _, _, collection, _ in tile_assets:
        collection.hide_render = True
    plaza_collection, plaza_root = build_plaza(scene, materials)
    camera.data.ortho_scale = 45.25483399593904
    render_only(scene, plaza_collection, rig, os.path.join(RENDERS, "plaza_avenues_square.png"), 4096, 36)
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 960
    if not only_plaza:
        bpy.ops.wm.save_as_mainfile(filepath=MASTER, check_existing=False)
        print("MAP_MASTER_SAVED", MASTER, flush=True)


if __name__ == "__main__":
    main()
