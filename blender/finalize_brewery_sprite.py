"""Downsample the 1024 px render to the in-game 256 px sprite.

The PNG is RGBA with a transparent background.  A light global contrast and
saturation lift makes the sprite read on the bright sand/green game map while
keeping the warm Florentine palette.  No small geometry is removed yet; the
game-size preview is generated for an explicit readability check.
"""

import os
from PIL import Image, ImageEnhance


WORKSPACE = r"C:\Users\levan\Downloads\COCNOMERDVA"
SOURCE = os.path.join(WORKSPACE, "blender", "brewery_lvl1_source_1024.png")
FINAL = os.path.join(WORKSPACE, "assets", "buildings", "brewery_lvl1.png")
PREVIEW = os.path.join(WORKSPACE, "blender", "brewery_lvl1_contact_sheet.png")

os.makedirs(os.path.dirname(FINAL), exist_ok=True)
source = Image.open(SOURCE).convert("RGBA")
raw = source.resize((256, 256), Image.Resampling.LANCZOS)
raw.save(os.path.join(WORKSPACE, "blender", "brewery_lvl1_raw_256.png"))

rgb = raw.convert("RGB")
rgb = ImageEnhance.Contrast(rgb).enhance(1.12)
rgb = ImageEnhance.Color(rgb).enhance(1.10)
enhanced = Image.merge("RGBA", (*rgb.split(), raw.getchannel("A")))
enhanced.save(FINAL, optimize=True)
enhanced.save(os.path.join(WORKSPACE, "blender", "brewery_lvl1_final_256.png"))


def on_background(image, color, scale=1):
    if scale != 1:
        image = image.resize((image.width * scale, image.height * scale), Image.Resampling.NEAREST)
    canvas = Image.new("RGBA", (image.width + 32, image.height + 32), color)
    canvas.alpha_composite(image, (16, 16))
    return canvas


sand = (204, 180, 131, 255)
green = (92, 104, 75, 255)
dark = (31, 41, 36, 255)
panels = [
    on_background(raw, sand),
    on_background(enhanced, sand),
    on_background(enhanced, green),
    on_background(enhanced, dark),
    on_background(enhanced, sand, 2),
]
width = 16 + sum(panel.width for panel in panels) + 16 * (len(panels) - 1)
height = max(panel.height for panel in panels) + 32
sheet = Image.new("RGBA", (width, height), (88, 96, 99, 255))
x = 16
for panel in panels:
    sheet.alpha_composite(panel, (x, 16))
    x += panel.width + 16
sheet.convert("RGB").save(PREVIEW)

alpha = enhanced.getchannel("A")
print("FINAL_SPRITE", FINAL, enhanced.size, enhanced.mode)
print("ALPHA_BBOX", alpha.getbbox())
print("CONTRAST_SATURATION", "1.12", "1.10")
print("CONTACT_SHEET", PREVIEW)
