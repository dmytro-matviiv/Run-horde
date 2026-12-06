# -*- coding: utf-8 -*-
"""Зелена версія червоної текстури листя кущів (Leaves_TwistedTree_C.png): зсув відтінку + трохи світліше, 512 px.
python gen_bush_tex.py   → assets/textures/world/leaves_bush_green.png (+ .import для VRAM-стиснення з мипмапами)"""
import os
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "assets", "models", "haven", "nature", "Leaves_TwistedTree_C.png")
DST = os.path.join(ROOT, "assets", "textures", "world", "leaves_bush_green.png")

im = Image.open(SRC).convert("RGBA")
alpha = im.getchannel("A")
h, s, v = im.convert("RGB").convert("HSV").split()
h = h.point(lambda x: (x + 74) % 256)
s = s.point(lambda x: int(x * 0.9))
v = v.point(lambda x: min(255, int(x * 1.12)))
out = Image.merge("HSV", (h, s, v)).convert("RGB")
out.putalpha(alpha)
out = out.resize((512, 512), Image.LANCZOS)
out.save(DST)
print("збережено", DST)

# налаштування імпорту — як у решти текстур світу (VRAM, мипмапи); uid Godot допише сам
template = os.path.join(ROOT, "assets", "textures", "world", "grass.png.import")
text = open(template, encoding="utf-8").read()
import re
text = re.sub(r"uid=\"[^\"]*\"\n", "", text)
text = re.sub(r"grass\.png-[0-9a-f]+", "leaves_bush_green.png-0", text)
text = text.replace("textures/world/grass.png", "textures/world/leaves_bush_green.png").replace("grass.png", "leaves_bush_green.png")
open(DST + ".import", "w", encoding="utf-8", newline="\n").write(text)
