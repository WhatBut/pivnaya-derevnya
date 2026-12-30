"""Render the prepared brewery source at 4x the game texture for clean scaling."""

import bpy
import os

WORKSPACE = r"C:\Users\levan\Downloads\COCNOMERDVA"
SOURCE_PNG = os.path.join(WORKSPACE, "blender", "brewery_lvl1_source_1024.png")
scene = bpy.context.scene
scene.render.resolution_x = 1024
scene.render.resolution_y = 1024
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.render.image_settings.file_format = "PNG"
scene.render.image_settings.color_mode = "RGBA"
scene.render.filepath = SOURCE_PNG
bpy.ops.render.render(write_still=True)
print("SPRITE_SOURCE_RENDERED", SOURCE_PNG)
