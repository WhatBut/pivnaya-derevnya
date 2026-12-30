"""Create the reusable Blender template for 2:1 building sprites.

Run:
    blender --background --factory-startup --python blender/build_sprite_template.py

The camera is orthographic, at 45 degrees around Z and 30 degrees above the
horizon (2:1 isometric), with 45.2548 px per metre at 256 x 256.  The world
origin is the centre of the 4 x 4 base on the ground.  That point projects to
texture pixel (128, 171).  All future building sprites should use this same
camera, light rig and scale.
"""

import bpy
import math
import os
from mathutils import Vector


WORKSPACE = r"C:\Users\levan\Downloads\COCNOMERDVA"
OUT_PATH = os.path.join(WORKSPACE, "blender", "sprite_template.blend")

TEXTURE_SIZE = 256
FOOTPRINT = 4.0
ORTHO_SCALE = FOOTPRINT * math.sqrt(2.0)
PIXELS_PER_METRE = TEXTURE_SIZE / ORTHO_SCALE
ANCHOR_PIXEL = (128, 171)
ELEVATION = math.radians(30.0)
AZIMUTH = math.radians(-45.0)
CAMERA_TARGET_Z = (ANCHOR_PIXEL[1] - TEXTURE_SIZE * 0.5) / (
    math.cos(ELEVATION) * PIXELS_PER_METRE
)


def look_at(obj, target):
    direction = Vector(target) - obj.location
    obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()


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


for obj in list(bpy.data.objects):
    bpy.data.objects.remove(obj, do_unlink=True)
for collection in list(bpy.data.collections):
    bpy.data.collections.remove(collection)

scene = bpy.context.scene
scene.name = "SpriteTemplate"
collection = bpy.data.collections.new("SpriteTemplate")
scene.collection.children.link(collection)

target = Vector((0.0, 0.0, CAMERA_TARGET_Z))
camera_position = target + Vector((
    math.cos(ELEVATION) * math.cos(AZIMUTH),
    math.cos(ELEVATION) * math.sin(AZIMUTH),
    math.sin(ELEVATION),
)) * 12.0
camera_data = bpy.data.cameras.new("Template_IsoCamera_data")
camera_data.type = "ORTHO"
camera_data.ortho_scale = ORTHO_SCALE
camera_data.clip_start = 0.05
camera_data.clip_end = 100.0
camera_data.dof.use_dof = False
camera = bpy.data.objects.new("Template_IsoCamera", camera_data)
collection.objects.link(camera)
camera.location = camera_position
look_at(camera, target)
scene.camera = camera

# Screen axes of this 2:1 isometric camera.
screen_right = Vector((math.cos(AZIMUTH + math.pi * 0.5), math.sin(AZIMUTH + math.pi * 0.5), 0.0))
screen_up = Vector((-math.sin(ELEVATION) * math.cos(AZIMUTH), -math.sin(ELEVATION) * math.sin(AZIMUTH), math.cos(ELEVATION)))
towards_camera = Vector((camera_position.x - target.x, camera_position.y - target.y, 0.0)).normalized()

# Soft warm key from the upper-left of the frame, a cool broad fill from the
# right and a restrained rim for the dome silhouette.  These are deliberately
# part of the reusable template, not per-model lights.
key = add_area_light(
    collection, "Template_KeyLight",
    target + towards_camera * 6.0 - screen_right * 5.0 + screen_up * 4.5,
    target, 1600.0, (1.0, 0.90, 0.77), 4.5,
)
fill = add_area_light(
    collection, "Template_FillLight",
    target + towards_camera * 5.0 + screen_right * 5.0 + screen_up * 1.5,
    target, 480.0, (0.78, 0.86, 1.0), 6.0,
)
rim = add_area_light(
    collection, "Template_RimLight",
    target - towards_camera * 4.0 + screen_right * 3.5 + screen_up * 5.0,
    target, 650.0, (1.0, 0.84, 0.66), 3.5,
)

world = bpy.data.worlds.new("SpriteTemplateWorld")
world.use_nodes = True
background = world.node_tree.nodes.get("Background")
background.inputs["Color"].default_value = (0.16, 0.17, 0.20, 1.0)
background.inputs["Strength"].default_value = 0.22
scene.world = world

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 64
scene.cycles.use_denoising = True
scene.render.resolution_x = TEXTURE_SIZE
scene.render.resolution_y = TEXTURE_SIZE
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.color_depth = "8"

# ---- Non-rendered guides -------------------------------------------------
guide_collection = bpy.data.collections.new("Template_Guides")
scene.collection.children.link(guide_collection)
guide_collection.hide_render = True
ground_origin = bpy.data.objects.new("Template_GroundCenter", None)
ground_origin.empty_display_type = "PLAIN_AXES"
ground_origin.empty_display_size = 0.25
guide_collection.objects.link(ground_origin)

# 4 x 4 m square outline in the guide collection.
curve_data = bpy.data.curves.new("Template_4x4Guide_data", "CURVE")
curve_data.dimensions = "3D"
curve_data.bevel_depth = 0.0
curve_data.resolution_u = 1
spline = curve_data.splines.new("POLY")
for x, y in ((-2, -2), (2, -2), (2, 2), (-2, 2)):
    spline.points.add(1)
    spline.points[-1].co = (x, y, 0.0, 1.0)
spline.use_cyclic_u = True
guide = bpy.data.objects.new("Template_4x4Guide", curve_data)
guide_collection.objects.link(guide)

scene["sprite_template"] = "2:1 isometric, orthographic, 45 deg azimuth, 30 deg elevation"
scene["sprite_texture_size"] = TEXTURE_SIZE
scene["sprite_ortho_scale_m"] = ORTHO_SCALE
scene["sprite_pixels_per_meter"] = PIXELS_PER_METRE
scene["sprite_base_anchor_px"] = ANCHOR_PIXEL
scene["sprite_anchor_from_center_px"] = (0.0, ANCHOR_PIXEL[1] - TEXTURE_SIZE * 0.5)
scene["sprite_camera_target_z"] = CAMERA_TARGET_Z

os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=OUT_PATH, check_existing=False)

from bpy_extras.object_utils import world_to_camera_view
projected = world_to_camera_view(scene, camera, Vector((0.0, 0.0, 0.0)))
print("SPRITE_TEMPLATE_SAVED", OUT_PATH)
print("SPRITE_TEMPLATE_CAMERA", tuple(round(v, 5) for v in camera.location), "ortho", ORTHO_SCALE)
print("SPRITE_TEMPLATE_LIGHTS", key.data.energy, fill.data.energy, rim.data.energy)
print("SPRITE_TEMPLATE_TARGET_Z", CAMERA_TARGET_Z)
print("SPRITE_TEMPLATE_PIXELS_PER_M", PIXELS_PER_METRE)
print("SPRITE_TEMPLATE_ANCHOR_PX", projected.x * TEXTURE_SIZE, (1.0 - projected.y) * TEXTURE_SIZE)
