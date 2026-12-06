# -*- coding: utf-8 -*-
"""Кольорові варіанти черепиці для будинків (Quaternius MegaKit): червона, помаранчева, коричнева, синя, зелена, сланець.
  python -I gen_kit_variants.py
Вихід: assets/textures/world/kit/roof_<ім'я>.png (512x512). Пастельність прибрано: насичені, але не кислотні кольори."""
import os
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "assets", "models", "haven", "village", "T_RoundTiles_BaseColor.png")
OUT = os.path.join(ROOT, "assets", "textures", "world", "kit")
os.makedirs(OUT, exist_ok=True)

img = Image.open(SRC).convert("RGB").resize((512, 512), Image.LANCZOS)
hsv = np.array(img.convert("HSV")).astype(np.float32)
H0, S0, V0 = hsv[..., 0], hsv[..., 1], hsv[..., 2]
BASE_HUE = 14.0 / 360.0 * 255.0

# ім'я: (відтінок °, множник насиченості, множник яскравості, додаток яскравості)
VARIANTS = {
    "terracotta": None,
    "red":    (3.0, 1.10, 0.86),
    "orange": (27.0, 0.95, 1.08),
    "brown":  (24.0, 0.50, 0.66),
    "blue":   (212.0, 0.62, 0.78),
    "green":  (152.0, 0.50, 0.74),
    "slate":  (228.0, 0.16, 0.60),
    "purple": (285.0, 0.40, 0.72),
}

for name, par in VARIANTS.items():
    if par is None:
        out = img
    else:
        hue, sm, vm = par
        th = hue / 360.0 * 255.0
        # відтінок: усі пікселі стискаємо до цільового (моховий зелений лишає легку різницю)
        h = th + np.clip(H0 - BASE_HUE, -60, 60) * 0.2
        h = np.mod(h, 255.0)
        s = np.clip(S0 * sm, 0, 255)
        v = np.clip(V0 * vm, 0, 255)
        out = Image.fromarray(np.stack([h, s, v], -1).astype(np.uint8), "HSV").convert("RGB")
    out.save(os.path.join(OUT, "roof_%s.png" % name), optimize=True)
    a = np.asarray(out).astype(np.float32) / 255
    print("%-11s mean rgb (%.2f %.2f %.2f)" % (name, a[..., 0].mean(), a[..., 1].mean(), a[..., 2].mean()))
