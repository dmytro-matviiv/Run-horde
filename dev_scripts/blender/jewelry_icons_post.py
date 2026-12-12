"""Контур, облямівка кольору рідкості й блискітки для іконок прикрас:
python jewelry_icons_post.py <тека renders> <assets/ui/kit/icons>
"""
import json
import os
import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

RAW, OUT = sys.argv[1], sys.argv[2]
BIG = 512
GLOW = {"common": (255, 196, 150), "uncommon": (150, 240, 120), "rare": (110, 185, 255),
        "epic": (206, 135, 255), "legendary": (255, 184, 60)}


def dilate(alpha, radius):
    out = alpha
    for _ in range(radius // 3):
        out = out.filter(ImageFilter.MaxFilter(7))
    if radius % 3:
        out = out.filter(ImageFilter.MaxFilter(radius % 3 * 2 + 1))
    return out.filter(ImageFilter.GaussianBlur(0.8))


def fill(alpha, color, opacity=255):
    layer = Image.new("RGBA", alpha.size, color + (0,))
    layer.putalpha(alpha.point(lambda v: v * opacity // 255))
    return layer


def star(layer, x, y, r):
    halo = Image.new("RGBA", layer.size)
    ImageDraw.Draw(halo).ellipse((x - r * 0.45, y - r * 0.45, x + r * 0.45, y + r * 0.45), fill=(255, 255, 255, 190))
    layer.alpha_composite(halo.filter(ImageFilter.GaussianBlur(r * 0.22)))
    k = 0.13
    ImageDraw.Draw(layer).polygon([(x, y - r), (x + r * k, y - r * k), (x + r, y), (x + r * k, y + r * k),
                                   (x, y + r), (x - r * k, y + r * k), (x - r, y), (x - r * k, y - r * k)], fill=(255, 255, 255, 245))


count = 0
for file in sorted(os.listdir(RAW)):
    if not file.endswith(".png"):
        continue
    name = file[:-4]
    with open(os.path.join(RAW, name + ".json"), encoding="utf-8") as fh:
        meta = json.load(fh)
    render = Image.open(os.path.join(RAW, file)).convert("RGBA")
    box = render.getchannel("A").point(lambda v: 255 if v > 14 else 0).getbbox()
    crop = render.crop(box)
    scale = 440.0 / max(crop.size)
    crop = crop.resize((round(crop.width * scale), round(crop.height * scale)), Image.LANCZOS)
    offset = ((BIG - crop.width) // 2, (BIG - crop.height) // 2)
    art = Image.new("RGBA", (BIG, BIG))
    art.alpha_composite(crop, offset)
    alpha = art.getchannel("A")
    rgb = ImageEnhance.Contrast(ImageEnhance.Color(art.convert("RGB")).enhance(1.15)).enhance(1.08)
    rgb = rgb.filter(ImageFilter.UnsharpMask(radius=2, percent=60))
    art = rgb.convert("RGBA")
    art.putalpha(alpha)

    solid = alpha.point(lambda v: 255 if v > 60 else 0)
    color = GLOW[meta["rarity"]]
    icon = Image.new("RGBA", (BIG, BIG))
    if meta["rarity"] in ("epic", "legendary"):
        icon.alpha_composite(fill(dilate(solid, 18).filter(ImageFilter.GaussianBlur(14)), color, 170))
    icon.alpha_composite(fill(dilate(solid, 14), color, 225))
    icon.alpha_composite(fill(dilate(solid, 8), (44, 19, 14)))
    icon.alpha_composite(art)
    for i, (u, v) in enumerate(meta["sparkles"]):
        x = (u * render.width - box[0]) * scale + offset[0]
        y = (v * render.height - box[1]) * scale + offset[1]
        star(icon, x, y, 34 if i == 0 else 22)
    icon.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "item_%s.png" % name))
    count += 1
print("готово іконок:", count)
