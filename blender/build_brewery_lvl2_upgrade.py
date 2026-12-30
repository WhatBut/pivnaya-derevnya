"""Пивоварня 2-го уровня на основе обновлённой модели: синяя глазурованная кровля.

Берёт финальную сцену `brewery_upgrade/04_lighting.blend` (этап света),
перекрашивает глазурь купола, скатов и черепичных валиков из терракотовой
в синюю и рендерит отдельный спрайт той же камерой и в том же масштабе.
Геометрия, основание 4 x 4, якорь (128, 171) и освещение не меняются.

Запуск:
    blender --background --factory-startup --python blender/build_brewery_lvl2_upgrade.py
"""

import sys
from pathlib import Path

import bpy


HERE = Path(__file__).resolve().parent
OUT_DIR = HERE / "brewery_upgrade"
SOURCE_BLEND = OUT_DIR / "04_lighting.blend"
TARGET_BLEND = OUT_DIR / "brewery_lvl2_04_lighting.blend"
TARGET_PNG = OUT_DIR / "brewery_lvl2_04_lighting.png"

RES = 1024
SAMPLES = 96

# Тот же приём, что в перекраске материалов: линейные значения из sRGB-палитры.
BLUE_RAMPS = {
    "PBR_Terracotta_Dome": (
        "PBR_BlueGlaze_Dome",
        ["#1B3566", "#24457F", "#2D5595", "#3866AB", "#4478BE"],
    ),
    "PBR_Terracotta_Roof": (
        "PBR_BlueGlaze_Roof",
        ["#1E3A6E", "#274A87", "#315A9C", "#3C6AB0", "#4A7BC2"],
    ),
    "PBR_Terracotta_TileRolls": (
        "PBR_BlueGlaze_TileRolls",
        ["#224780", "#2C5594", "#3867A8", "#4578BA"],
    ),
}


def hex_to_linear(value):
    value = value.lstrip("#")
    channels = []
    for index in (0, 2, 4):
        channel = int(value[index:index + 2], 16) / 255.0
        if channel <= 0.04045:
            channels.append(channel / 12.92)
        else:
            channels.append(((channel + 0.055) / 1.055) ** 2.4)
    return channels


def recolor(material_name, new_name, colors):
    material = bpy.data.materials[material_name]
    ramp = next(node for node in material.node_tree.nodes if node.type == "VALTORGB")
    elements = ramp.color_ramp.elements
    if len(elements) != len(colors):
        raise RuntimeError(
            "%s: expected %d ramp stops, found %d" % (material_name, len(colors), len(elements))
        )
    for element, color in zip(elements, colors):
        r, g, b = hex_to_linear(color)
        element.color = (r, g, b, 1.0)
    material.name = new_name
    return new_name


def main():
    bpy.ops.wm.open_mainfile(filepath=str(SOURCE_BLEND))
    scene = bpy.context.scene
    renamed = [recolor(old, new, colors) for old, (new, colors) in BLUE_RAMPS.items()]

    # Черепичные валики крыши и купола тоже стали синими, но золотые рёбра
    # купола остаются светлой известью — контраст сохраняется на 256 px.
    scene.render.resolution_x = RES
    scene.render.resolution_y = RES
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.cycles.samples = SAMPLES
    scene.render.filepath = str(TARGET_PNG)

    root = bpy.data.objects.get("BreweryUpgrade_ROOT")
    if root is not None:
        root["variant"] = "level2_blue_glaze"
        root["recolored_materials"] = renamed
    bpy.ops.wm.save_as_mainfile(filepath=str(TARGET_BLEND))
    bpy.ops.render.render(write_still=True)
    print("VARIANT", TARGET_PNG)
    print("VARIANT_BLEND", TARGET_BLEND)
    print("VARIANTS_RECOLORED", renamed)


main()
