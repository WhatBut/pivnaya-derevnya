"""Prepare the brewery as a Godot sprite source and save a separate .blend.

Opens from the artistic scene loaded in Blender, keeps the source on disk
untouched, removes the studio-only environment, appends the shared
``sprite_template.blend`` camera/lights and bakes rotation & scale on every
mesh.  The model stays centred at the origin with its base on Z = 0.
"""

import bpy
import math
import os
from mathutils import Vector


WORKSPACE = r"C:\Users\levan\Downloads\COCNOMERDVA"
TEMPLATE_PATH = os.path.join(WORKSPACE, "blender", "sprite_template.blend")
EXPORT_PATH = os.path.join(WORKSPACE, "blender", "brewery_lvl1_export.blend")
SOURCE_PATH = os.path.join(WORKSPACE, "blender", "florentine_brewery.blend")
os.makedirs(os.path.dirname(EXPORT_PATH), exist_ok=True)

scene = bpy.context.scene
brewery = bpy.data.collections.get("Brewery")
if brewery is None:
    raise RuntimeError("В текущей сцене нет коллекции Brewery.")
if os.path.normcase(os.path.abspath(bpy.data.filepath)) == os.path.normcase(os.path.abspath(EXPORT_PATH)):
    pass

# Remove the studio environment, old cameras/lights and a previously appended
# template so the preparation is idempotent.
for obj in list(bpy.data.objects):
    name = obj.name
    old_environment = obj.name in {"Environment_Root", "Piazza_Ground"}
    old_template = name.startswith("Template_") or name.startswith("SPRITE_")
    if old_environment or old_template or obj.type in {"CAMERA", "LIGHT"}:
        bpy.data.objects.remove(obj, do_unlink=True)
for collection_name in ("Environment", "TemplateRig", "Template_Guides", "SpriteTemplate"):
    old = bpy.data.collections.get(collection_name)
    if old is not None:
        bpy.data.collections.remove(old)

# Text is converted to meshes so that Apply Rotation & Scale can bake the
# lettering completely.  All other model parts are already regular meshes.
font_objects = [obj for obj in brewery.all_objects if obj.type == "FONT"]
if font_objects:
    for selected in list(bpy.context.selected_objects):
        selected.select_set(False)
    for obj in font_objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = font_objects[0]
    bpy.ops.object.convert(target="MESH")

root = bpy.data.objects.get("Brewery_Root")
if root is not None:
    # The asset is authored in its final world orientation already; the root
    # helper stays an identity parent at the world origin.
    root.location = (0.0, 0.0, 0.0)
    root.rotation_euler = (0.0, 0.0, 0.0)
    root.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()

# Ctrl+A: apply rotation and scale to all mesh parts of the brewery.
mesh_objects = [obj for obj in brewery.all_objects if obj.type == "MESH" and obj != root]
for selected in list(bpy.context.selected_objects):
    selected.select_set(False)
for obj in mesh_objects:
    obj.select_set(True)
bpy.context.view_layer.objects.active = mesh_objects[0]
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
for selected in list(bpy.context.selected_objects):
    selected.select_set(False)
bpy.context.view_layer.update()

# Check that every mesh has identity rotation and unit scale after Ctrl+A.
rotation_errors = []
scale_errors = []
for obj in mesh_objects:
    rot = obj.rotation_quaternion if obj.rotation_mode == "QUATERNION" else obj.rotation_euler
    if obj.rotation_mode == "QUATERNION":
        angle = 2.0 * math.acos(max(-1.0, min(1.0, abs(float(rot.w)))))
        if angle > 1e-5:
            rotation_errors.append((obj.name, angle))
    elif max(abs(float(rot.x)), abs(float(rot.y)), abs(float(rot.z))) > 1e-5:
        rotation_errors.append((obj.name, tuple(rot)))
    if max(abs(obj.scale.x - 1.0), abs(obj.scale.y - 1.0), abs(obj.scale.z - 1.0)) > 1e-5:
        scale_errors.append((obj.name, tuple(obj.scale)))
if rotation_errors:
    raise RuntimeError("Не применён поворот: %s" % rotation_errors[:3])
if scale_errors:
    raise RuntimeError("Не применён масштаб: %s" % scale_errors[:3])

# Append the shared sprite template (camera, lights, world).
with bpy.data.libraries.load(TEMPLATE_PATH, link=False) as (data_from, data_to):
    data_to.objects = [name for name in data_from.objects if name.startswith("Template_")]
    data_to.worlds = ["SpriteTemplateWorld"]

rig_collection = bpy.data.collections.new("TemplateRig")
scene.collection.children.link(rig_collection)
for obj in data_to.objects:
    if obj is None:
        continue
    if obj.name in {"Template_4x4Guide", "Template_GroundCenter"}:
        bpy.data.objects.remove(obj, do_unlink=True)
    elif obj.type in {"CAMERA", "LIGHT"}:
        rig_collection.objects.link(obj)
if data_to.worlds:
    scene.world = data_to.worlds[0]

template_camera = None
for obj in rig_collection.objects:
    if obj.type == "CAMERA":
        template_camera = obj
if template_camera is None:
    raise RuntimeError("В шаблоне нет камеры.")
scene.camera = template_camera
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 128
scene.cycles.use_denoising = True
scene.render.resolution_x = 256
scene.render.resolution_y = 256
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.color_depth = "8"
scene.render.filepath = os.path.join(WORKSPACE, "assets", "buildings", "brewery_lvl1.png")

# Geometry verification: 4 x 4 footprint, centred, base on Z=0.
bpy.context.view_layer.update()
bounds_min = Vector((1e9, 1e9, 1e9))
bounds_max = Vector((-1e9, -1e9, -1e9))
for obj in mesh_objects:
    for corner in obj.bound_box:
        point = obj.matrix_world @ Vector(corner)
        bounds_min.x = min(bounds_min.x, point.x)
        bounds_min.y = min(bounds_min.y, point.y)
        bounds_min.z = min(bounds_min.z, point.z)
        bounds_max.x = max(bounds_max.x, point.x)
        bounds_max.y = max(bounds_max.y, point.y)
        bounds_max.z = max(bounds_max.z, point.z)
size = bounds_max - bounds_min
if abs(size.x - 4.0) > 1e-4 or abs(size.y - 4.0) > 1e-4:
    raise RuntimeError("Модель не помещается ровно в 4 x 4: %s" % str(size))
if abs(bounds_min.z) > 1e-4:
    raise RuntimeError("Основание не на уровне земли Z=0: %.6f" % bounds_min.z)
if abs(bounds_min.x + bounds_max.x) > 1e-4 or abs(bounds_min.y + bounds_max.y) > 1e-4:
    raise RuntimeError("Основание не отцентрировано: %s .. %s" % (bounds_min, bounds_max))

if root is not None:
    for key in ("camera_and_light_untouched", "camera_signature", "light_signature",
                "measured_bounds_min", "measured_bounds_max"):
        if key in root:
            del root[key]
    root["prepared_for"] = "Godot 2D sprite"
    root["sprite_template"] = "blender/sprite_template.blend"
    root["sprite_camera"] = "Template_IsoCamera"
    root["sprite_lights"] = "Template_KeyLight, Template_FillLight, Template_RimLight"
    root["base_center_at_origin"] = True
    root["base_on_ground_z0"] = True
    root["rotation_and_scale_applied"] = True
    root["measured_bounds_min"] = tuple(round(v, 5) for v in bounds_min)
    root["measured_bounds_max"] = tuple(round(v, 5) for v in bounds_max)
    root["footprint_m"] = (4.0, 4.0)
    root["texture_size_px"] = (256, 256)
    root["base_anchor_px"] = (128, 171)
    root["art_top_px"] = 12
    root["reference_pixels_per_m"] = 45.254834

# Make the template world/rig visible in the UI but leave the model editable.
bpy.context.view_layer.objects.active = mesh_objects[0]
bpy.ops.wm.save_as_mainfile(filepath=EXPORT_PATH, check_existing=False)

print("SPRITE_SCENE_SAVED", EXPORT_PATH)
print("SPRITE_SCENE_SOURCE", SOURCE_PATH)
print("SPRITE_SCENE_CAMERA", template_camera.name, template_camera.data.type, template_camera.data.ortho_scale)
print("SPRITE_SCENE_RIG", [(obj.name, obj.type) for obj in rig_collection.objects])
print("SPRITE_SCENE_MESHES", len(mesh_objects), "ROTATION_ERRORS", len(rotation_errors), "SCALE_ERRORS", len(scale_errors))
print("SPRITE_SCENE_BOUNDS", tuple(round(v, 5) for v in bounds_min), tuple(round(v, 5) for v in bounds_max), "SIZE", tuple(round(v, 5) for v in size))
print("SPRITE_SCENE_TEXTURE", scene.render.resolution_x, scene.render.resolution_y, "TRANSPARENT", scene.render.film_transparent)
