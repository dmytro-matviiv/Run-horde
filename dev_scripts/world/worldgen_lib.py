# -*- coding: utf-8 -*-
"""Допоміжне для генератора світу: шум, растеризація доріг і прямокутників, згладжування.
Сітка висот: 1 м, SIZE=512 м, початок у центрі (x — схід, z — південь)."""
import math
import numpy as np

SIZE = 512
HALF = SIZE // 2
NS = SIZE + 1                      # вузлів сітки висот на бік
xs = np.linspace(-HALF, HALF, NS).astype(np.float32)
X, Z = np.meshgrid(xs, xs)         # X[j, i] = x, Z[j, i] = z


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def _fade(t):
    return t * t * t * (t * (t * 6.0 - 15.0) + 10.0)


def vnoise(seed, cell, rot=0.0):
    """Гладкий шум значень на сітці світу; клітинка cell метрів; результат у [0,1]."""
    rng = np.random.default_rng(seed)
    g = int(SIZE * 1.5 / cell) + 6
    R = rng.random((g, g)).astype(np.float32)
    c, s = math.cos(rot), math.sin(rot)
    u = ((X * c - Z * s) + HALF * 1.2) / cell + 1.0
    v = ((X * s + Z * c) + HALF * 1.2) / cell + 1.0
    iu = np.floor(u).astype(np.int32)
    iv = np.floor(v).astype(np.int32)
    fu = _fade(u - iu)
    fv = _fade(v - iv)
    a = R[iv, iu]
    b = R[iv, iu + 1]
    cc = R[iv + 1, iu]
    d = R[iv + 1, iu + 1]
    return (a * (1 - fu) + b * fu) * (1 - fv) + (cc * (1 - fu) + d * fu) * fv


def fbm(seed, cell, octaves=4, gain=0.5):
    """Фрактальний шум у [-1, 1] приблизно; кожна октава повернута, щоб не було решітки."""
    total = np.zeros_like(X)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        total += (vnoise(seed * 131 + o * 17, cell / (2 ** o), rot=o * 0.9 + seed) - 0.5) * 2.0 * amp
        norm += amp
        amp *= gain
    return total / norm


def ridged(seed, cell, octaves=4):
    """Гребені гір: 1 - |шум|, піднесене до степеня; у [0,1]."""
    total = np.zeros_like(X)
    amp = 1.0
    norm = 0.0
    for o in range(octaves):
        n = (vnoise(seed * 97 + o * 31, cell / (2 ** o), rot=o * 1.3 + seed) - 0.5) * 2.0
        total += (1.0 - np.abs(n)) ** 2.0 * amp
        norm += amp
        amp *= 0.5
    return total / norm


def box_blur(a, r, passes=2):
    """Розмиття прямокутним вікном радіусом r вузлів (швидке, через накопичену суму)."""
    out = a.astype(np.float64)
    for _ in range(passes):
        for axis in (0, 1):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (r + 1, r)
            p = np.pad(out, pad, mode="edge")
            c = np.cumsum(p, axis=axis)
            if axis == 0:
                out = (c[2 * r + 1:, :] - c[:-(2 * r + 1), :]) / (2 * r + 1)
            else:
                out = (c[:, 2 * r + 1:] - c[:, :-(2 * r + 1)]) / (2 * r + 1)
    return out.astype(np.float32)


def sample(a, x, z):
    """Білінійна вибірка масиву сітки висот у світових координатах."""
    u = (np.asarray(x) + HALF)
    v = (np.asarray(z) + HALF)
    u = np.clip(u, 0, SIZE - 1e-4)
    v = np.clip(v, 0, SIZE - 1e-4)
    iu = np.floor(u).astype(int)
    iv = np.floor(v).astype(int)
    fu = u - iu
    fv = v - iv
    return (a[iv, iu] * (1 - fu) + a[iv, iu + 1] * fu) * (1 - fv) + (a[iv + 1, iu] * (1 - fu) + a[iv + 1, iu + 1] * fu) * fv


def sd_rect(px, pz, x0, z0, x1, z1):
    """Знакова відстань до прямокутника (від'ємна всередині)."""
    cx, cz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
    hx, hz = (x1 - x0) * 0.5, (z1 - z0) * 0.5
    dx = np.abs(px - cx) - hx
    dz = np.abs(pz - cz) - hz
    outside = np.sqrt(np.maximum(dx, 0) ** 2 + np.maximum(dz, 0) ** 2)
    inside = np.minimum(np.maximum(dx, dz), 0)
    return outside + inside


def catmull(points, per_seg=8):
    """Гладка крива Катмулла-Рома через точки [(x, z)...]; повертає щільну ламану."""
    pts = [np.array(p, dtype=np.float64) for p in points]
    if len(pts) < 3:
        return [tuple(p) for p in pts]
    ext = [pts[0] * 2 - pts[1]] + pts + [pts[-1] * 2 - pts[-2]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for k in range(per_seg):
            t = k / per_seg
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(pts[-1])
    return [(float(p[0]), float(p[1])) for p in out]


def resample(poly, step=2.0):
    """Ламана з рівним кроком вздовж довжини."""
    out = [poly[0]]
    carry = 0.0
    for i in range(len(poly) - 1):
        a = np.array(poly[i])
        b = np.array(poly[i + 1])
        seg = float(np.linalg.norm(b - a))
        if seg < 1e-9:
            continue
        d = step - carry
        while d <= seg:
            p = a + (b - a) * (d / seg)
            out.append((float(p[0]), float(p[1])))
            d += step
        carry = seg - (d - step)
    if np.linalg.norm(np.array(out[-1]) - np.array(poly[-1])) > 0.1:
        out.append(tuple(poly[-1]))
    return out


def raster_polyline(poly, width, feather, shape=None, coords=None):
    """Відстань до ламаної для всієї сітки: повертає (маска 1 у смузі шириною width,
    плавно до 0 за feather; індекс найближчого вузла; відстань). coords=(PX,PZ) —
    власна сітка растеризації (для карти ґрунту 0.5 м)."""
    PX, PZ = coords if coords is not None else (X, Z)
    best = np.full(PX.shape, 1e9, dtype=np.float32)
    idx = np.zeros(PX.shape, dtype=np.float32)
    reach = width * 0.5 + feather + 1.0
    res = (PX[0, 1] - PX[0, 0])
    x0 = PX[0, 0]
    z0 = PZ[0, 0]
    for k in range(len(poly) - 1):
        ax, az = poly[k]
        bx, bz = poly[k + 1]
        minx, maxx = min(ax, bx) - reach, max(ax, bx) + reach
        minz, maxz = min(az, bz) - reach, max(az, bz) + reach
        i0 = max(int((minx - x0) / res), 0)
        i1 = min(int((maxx - x0) / res) + 1, PX.shape[1])
        j0 = max(int((minz - z0) / res), 0)
        j1 = min(int((maxz - z0) / res) + 1, PX.shape[0])
        if i1 <= i0 or j1 <= j0:
            continue
        sx = PX[j0:j1, i0:i1]
        sz = PZ[j0:j1, i0:i1]
        dx, dz = bx - ax, bz - az
        l2 = dx * dx + dz * dz
        t = np.clip(((sx - ax) * dx + (sz - az) * dz) / max(l2, 1e-9), 0, 1)
        d = np.sqrt((sx - (ax + dx * t)) ** 2 + (sz - (az + dz * t)) ** 2)
        sub = best[j0:j1, i0:i1]
        m = d < sub
        sub[m] = d[m]
        idx[j0:j1, i0:i1][m] = (k + t)[m]
    mask = 1.0 - smoothstep(width * 0.5, width * 0.5 + feather, best)
    return mask.astype(np.float32), idx, best


def poisson_grid(rng, x0, z0, x1, z1, spacing, jitter=0.85):
    """Рівномірно розкидані точки: сітка з випадковим зсувом (дешевше за повний Пуассон)."""
    pts = []
    nx = max(int((x1 - x0) / spacing), 1)
    nz = max(int((z1 - z0) / spacing), 1)
    for j in range(nz + 1):
        for i in range(nx + 1):
            px = x0 + (i + 0.5 + (rng.random() - 0.5) * jitter) * spacing
            pz = z0 + (j + 0.5 + (rng.random() - 0.5) * jitter) * spacing
            if x0 <= px <= x1 and z0 <= pz <= z1:
                pts.append((px, pz))
    return pts
