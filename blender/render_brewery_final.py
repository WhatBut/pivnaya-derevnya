import bpy

scene = bpy.context.scene
scene.render.resolution_x = 1600
scene.render.resolution_y = 1600
scene.render.resolution_percentage = 100
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 128
scene.cycles.use_denoising = True
scene.render.filepath = r"C:\Users\levan\Downloads\COCNOMERDVA\blender\florentine_brewery.png"
bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath=r"C:\Users\levan\Downloads\COCNOMERDVA\blender\florentine_brewery.blend", check_existing=False)
print("FINAL_RENDERED", scene.render.filepath)
