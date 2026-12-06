# -*- coding: utf-8 -*-
"""Текстури землі для відкритого світу (малюються кодом, без жодних чужих файлів).
Усі безшовні (періодичні): шум рахується через FFT, комірки Ворлея — з обгорткою.
Запуск:  python gen_ground_tex.py <вихідна тека>
Виходи: grass.png dirt.png rock.png cobble.png (512x512, sRGB)."""
import sys, os
import numpy as np
from PIL import Image

N = 512

def fnoise(n, beta, seed, aniso=(1.0, 1.0)):
    """Періодичний шум 1/f^beta, нормований до нульового середнього й одиничного розкиду."""
    rng = np.random.default_rng(seed)
    w = rng.standard_normal((n, n))
    F = np.fft.fft2(w)
    fx = np.fft.fftfreq(n)[:, None] * aniso[0]
    fy = np.fft.fftfreq(n)[None, :] * aniso[1]
    f = np.sqrt(fx ** 2 + fy ** 2)
    f[0, 0] = 1.0
    F = F / f ** beta
    F[0, 0] = 0
    a = np.fft.ifft2(F).real
    return (a - a.mean()) / a.std()

def worley(n, cells, seed):
    """Комірки Ворлея з обгорткою: (F1, F2, id найближчої) у частках комірки."""
    rng = np.random.default_rng(seed)
    pts = rng.random((cells, cells, 2))
    ids = rng.random((cells, cells))
    ys, xs = np.mgrid[0:n, 0:n]
    px = (xs + 0.5) / n * cells
    py = (ys + 0.5) / n * cells
    cx = np.floor(px).astype(int)
    cy = np.floor(py).astype(int)
    f1 = np.full((n, n), 9.0)
    f2 = np.full((n, n), 9.0)
    nid = np.zeros((n, n))
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            gx = cx + dx
            gy = cy + dy
            qx = gx % cells
            qy = gy % cells
            ox = gx + pts[qy, qx, 0]
            oy = gy + pts[qy, qx, 1]
            d = np.sqrt((px - ox) ** 2 + (py - oy) ** 2)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            nid = np.where(closer, ids[qy, qx], nid)
            f1 = np.where(closer, d, f1)
    return f1, f2, nid

def ramp(t, stops):
    """Кольоровий градієнт: t у [0,1], stops — [(позиція, (r,g,b))...]."""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,))
    for i in range(len(stops) - 1):
        p0, c0 = stops[i]
        p1, c1 = stops[i + 1]
        m = (t >= p0) & (t <= p1)
        u = ((t - p0) / max(p1 - p0, 1e-6))[..., None]
        out = np.where(m[..., None], np.array(c0) * (1 - u) + np.array(c1) * u, out)
    return out

def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def to_img(rgb):
    return Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")

def grass():
    base = fnoise(N, 1.3, 11)
    mid = fnoise(N, 0.8, 12)
    fine = fnoise(N, 0.2, 13)
    t = 0.5 + 0.13 * base + 0.08 * mid
    col = ramp(t, [(0.0, (0.20, 0.38, 0.12)), (0.45, (0.33, 0.55, 0.19)), (0.75, (0.45, 0.67, 0.25)), (1.0, (0.58, 0.78, 0.32))])
    # пучки трави: світліші краплі зі швидким затемненням у центрі
    f1, f2, nid = worley(N, 48, 14)
    tuft = sstep(0.0, 0.7, f1)
    col = col * (0.90 + 0.10 * tuft[..., None]) * (0.92 + 0.16 * nid[..., None])
    # тонкі штрихи-травинки (витягнутий вертикально шум)
    blades = fnoise(N, 0.1, 15, aniso=(0.25, 1.0))
    col = col * (1.0 + 0.06 * blades[..., None])
    col = col * (1.0 + 0.02 * fine[..., None])
    # рідкі жовтуваті плями (суха трава)
    dry = sstep(1.2, 2.2, fnoise(N, 1.6, 16))
    col = col * (1 - dry[..., None] * 0.25) + np.array([0.62, 0.58, 0.28]) * dry[..., None] * 0.25
    return to_img(col)

def dirt():
    base = fnoise(N, 1.2, 21)
    mid = fnoise(N, 0.6, 22)
    t = 0.5 + 0.16 * base + 0.08 * mid
    col = ramp(t, [(0.0, (0.31, 0.22, 0.14)), (0.5, (0.50, 0.38, 0.25)), (1.0, (0.66, 0.54, 0.38))])
    # дрібні камінці: світлі краплі, трохи темних тіней під ними
    f1, f2, nid = worley(N, 64, 23)
    peb = (nid > 0.80).astype(float) * (1 - sstep(0.10, 0.28, f1))
    shade = (nid > 0.80).astype(float) * sstep(0.28, 0.5, f1) * (1 - sstep(0.5, 0.7, f1))
    col = col * (1 - 0.22 * shade[..., None]) + np.array([0.62, 0.54, 0.43]) * peb[..., None] * 0.28
    # колії й нерівності
    ruts = fnoise(N, 1.0, 24, aniso=(1.0, 0.18))
    col = col * (1.0 + 0.05 * ruts[..., None])
    col = col * (1.0 + 0.035 * fnoise(N, 0.1, 25)[..., None])
    return to_img(col)

def rock():
    strata = fnoise(N, 1.1, 31, aniso=(0.35, 1.0))
    big = fnoise(N, 1.4, 32)
    t = 0.5 + 0.20 * strata + 0.08 * big
    col = ramp(t, [(0.0, (0.27, 0.25, 0.24)), (0.5, (0.47, 0.44, 0.41)), (1.0, (0.66, 0.62, 0.57))])
    # тріщини: краї комірок Ворлея
    f1, f2, nid = worley(N, 5, 33)
    crack = 1 - sstep(0.0, 0.05, f2 - f1)
    col = col * (1 - 0.30 * crack[..., None])
    f1b, f2b, nidb = worley(N, 26, 34)
    crack2 = 1 - sstep(0.0, 0.05, f2b - f1b)
    col = col * (1 - 0.07 * crack2[..., None]) * (0.90 + 0.20 * nid[..., None])
    # теплі вохристі розводи
    warm = sstep(0.2, 1.4, fnoise(N, 1.5, 35))
    col = col * (1 - 0.10 * warm[..., None]) + np.array([0.60, 0.46, 0.30]) * warm[..., None] * 0.10
    col = col * (1.0 + 0.04 * fnoise(N, 0.1, 36)[..., None])
    return to_img(col)

def cobble():
    f1, f2, nid = worley(N, 8, 41)
    edge = f2 - f1
    body = sstep(0.05, 0.20, edge)                  # 0 — шов, 1 — верх каменя
    bevel = sstep(0.05, 0.30, edge)                 # плавне округлення краю
    base = 0.62 + 0.09 * (nid - 0.5) * 2.0          # свій тон кожного каменя
    warm = np.stack([1.0 + 0.04 * (nid - 0.5), 0.95 + 0.02 * (nid - 0.5), 0.86 - 0.04 * (nid - 0.5)], -1)
    stone = base[..., None] * warm
    stone = stone * (0.86 + 0.14 * bevel[..., None])
    stone = stone * (1.0 + 0.07 * fnoise(N, 1.0, 42)[..., None] + 0.03 * fnoise(N, 0.1, 43)[..., None])
    grout = np.array([0.21, 0.18, 0.15]) * (1.0 + 0.08 * fnoise(N, 0.8, 44)[..., None])
    col = stone * body[..., None] + grout * (1 - body[..., None])
    col = col * (0.97 + 0.06 * fnoise(N, 0.9, 46)[..., None])
    # мох у швах
    moss = sstep(0.5, 1.7, fnoise(N, 1.6, 45)) * (1 - body)
    col = col * (1 - 0.35 * moss[..., None]) + np.array([0.28, 0.40, 0.16]) * moss[..., None] * 0.35
    return to_img(col)


def wall():
    """Кладка з тесаного каменю (періодична): 8 рядів по 64 px, у кожному ряду свої розбиття блоків."""
    rng = np.random.default_rng(51)
    rows = 8
    rh = N // rows
    col = np.zeros((N, N, 3))
    mortar = np.array([0.20, 0.18, 0.16])
    base_noise = fnoise(N, 1.0, 52)
    fine = fnoise(N, 0.15, 53)
    for r in range(rows):
        nb = int(rng.integers(2, 5))
        cuts = 0.7 + 0.6 * rng.random(nb)
        cuts = (cuts / cuts.sum() * N)
        edges = np.cumsum(cuts)
        edges = np.round(edges).astype(int)
        edges[-1] = N
        start = 0
        shift = int(rng.integers(0, N))
        for e in edges:
            w = e - start
            if w <= 0:
                continue
            tone = 0.58 + 0.12 * (rng.random() - 0.5) * 2
            warm = np.array([1.0 + 0.04 * (rng.random() - 0.5), 0.96, 0.88 - 0.05 * (rng.random() - 0.5)])
            for y in range(r * rh, (r + 1) * rh):
                ly = (y - r * rh)
                # відстань від краю блоку по вертикалі й горизонталі для фаски
                ev = min(ly, rh - 1 - ly)
                for x in range(start, e):
                    ex = min(x - start, e - 1 - x)
                    d = min(ev, ex)
                    xx = (x + shift) % N
                    if d < 3:
                        col[y, xx] = mortar
                    else:
                        bev = 0.80 + 0.20 * min((d - 3) / 9.0, 1.0)
                        col[y, xx] = tone * warm * bev
            start = e
    col = col * (1.0 + 0.10 * base_noise[..., None] * 0.5 + 0.04 * fine[..., None])
    return to_img(col)

def detail():
    """Сіра безшовна карта плям для ламання повторів (1 канал в R=G=B)."""
    a = fnoise(N // 2, 1.2, 61) * 0.6 + fnoise(N // 2, 0.5, 62) * 0.4
    a = (a - a.min()) / (a.max() - a.min())
    img = np.stack([a, a, a], -1)
    return to_img(img)

if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in (("grass", grass), ("dirt", dirt), ("rock", rock), ("cobble", cobble), ("wall", wall), ("detail", detail)):
        fn().save(os.path.join(out, name + ".png"), optimize=True)
        print("OK", name)
