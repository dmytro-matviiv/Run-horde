# Легка земля для слабких телефонів: яскравість чотирьох текстур (трава, земля, скеля,
# бруківка) в одну картинку RGBA + їхні середні кольори (з тонуванням повного шейдера).
# Рахуємо в sRGB: саме так працює шейдер на телефоні (Compatibility — ALBEDO в sRGB, у лінійний
# його переводить сам рушій).
# Запуск: python make_ground_pack.py <корінь проєкту> [превʼю.png]
import sys, os
import numpy as np
from PIL import Image

root = sys.argv[1]
TEX = os.path.join(root, "assets", "textures", "world")
SIZE = 512

def raw(img):
    return np.asarray(img, dtype=np.float32)[..., :3] / 255.0

def grade(c, sat):
    l = c @ np.array([0.3, 0.59, 0.11], np.float32)
    return np.maximum(l[..., None] * (1 - sat) + c * sat, 0.0)

## Розмиття з замиканням країв (плитка лишається безшовною).
def blur(a, sigma):
    fy = np.fft.fftfreq(a.shape[0])[:, None]
    fx = np.fft.fftfreq(a.shape[1])[None, :]
    gauss = np.exp(-2.0 * (np.pi * sigma) ** 2 * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * gauss)).astype(np.float32)

def load(name):
    return raw(Image.open(os.path.join(TEX, name + ".png")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS))

grass, dirt, rock, cobble = load("grass"), load("dirt"), load("rock"), load("cobble")
looks = {
    "grass": grade(grass, 1.12) * np.array([1.0, 0.99, 0.8]),
    "dirt": grade(dirt, 1.3) * np.array([1.06, 0.97, 0.82]),
    "rock": grade(rock, 1.6) * np.array([1.14, 1.0, 0.82]),
    "cobble": grade(cobble, 1.7) * np.array([1.18, 1.02, 0.78]),
}
LUM = np.array([0.299, 0.587, 0.114], np.float32)
pack = np.zeros((SIZE, SIZE, 4), np.float32)
for channel, name in enumerate(["grass", "dirt", "rock", "cobble"]):
    look = looks[name]
    mean = look.reshape(-1, 3).mean(0)
    l = look @ LUM
    ratio = l / max(float(l.mean()), 1e-4)
    if name != "cobble":
        # великі плями повторювалися б сіткою: лишаємо тільки дрібні деталі (великий візерунок
        # дає шум у шейдері, він не повторюється)
        ratio = 1.0 + (ratio - blur(ratio, 24)) * 1.15
    if name == "cobble":
        # камені бруківки вдвічі дрібніші за решту — двічі в одну плитку
        small = np.asarray(Image.fromarray((np.clip(ratio * 0.5, 0, 1) * 255).astype(np.uint8)).resize((SIZE // 2, SIZE // 2), Image.LANCZOS), np.float32) / 255.0
        pack[..., channel] = np.tile(small, (2, 2))
    else:
        pack[..., channel] = np.clip(ratio * 0.5, 0, 1)
    print("%s_color : source_color = vec3(%.4f, %.4f, %.4f)" % (name, mean[0], mean[1], mean[2]))
Image.fromarray((pack * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(TEX, "ground_pack.png"))
print("ground_pack.png готово")
