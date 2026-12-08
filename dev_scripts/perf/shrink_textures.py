# Текстури 3D-моделей для телефона: стиснення відеокарти (ETC2) + мип-рівні, не більше 1024.
# Нестиснені 2048 без мип-рівнів на персонажі розміром 100 пікселів забивають пам'ять і шину.
# python shrink_textures.py <корінь проєкту> [--dry]
import os, re, struct, sys

root = sys.argv[1]
dry = "--dry" in sys.argv
LIMIT = 1024

def size_of(p):
    with open(p, "rb") as f:
        head = f.read(32)
    if head[:8] == b"\x89PNG\r\n\x1a\n":
        return struct.unpack(">II", head[16:24])
    with open(p, "rb") as f:
        f.read(2)
        while True:
            b = f.read(1)
            while b and b != b"\xff":
                b = f.read(1)
            m = f.read(1)
            while m == b"\xff":
                m = f.read(1)
            if not m:
                return (0, 0)
            if m[0] in (0xC0, 0xC1, 0xC2):
                f.read(3)
                h, w = struct.unpack(">HH", f.read(4))
                return (w, h)
            n = struct.unpack(">H", f.read(2))[0]
            f.read(n - 2)

def put(text, key, value):
    line = "%s=%s" % (key, value)
    if re.search(r"^%s=" % re.escape(key), text, re.M):
        return re.sub(r"^%s=.*$" % re.escape(key), lambda _m: line, text, flags=re.M)
    return text.rstrip("\n") + "\n" + line + "\n"

changed = []
for dp, _dn, files in os.walk(os.path.join(root, "assets", "models")):
    for n in files:
        if not n.lower().endswith((".png", ".jpg", ".jpeg")):
            continue
        src = os.path.join(dp, n)
        imp = src + ".import"
        if not os.path.exists(imp):
            continue
        with open(imp, encoding="utf-8", newline="") as f:
            text = f.read()
        if 'importer="texture"' not in text:
            continue
        w, h = size_of(src)
        if max(w, h) <= 256:
            continue
        new = text
        mode = re.search(r"^compress/mode=(\d)", text, re.M)
        if mode and mode.group(1) != "2":
            new = put(new, "compress/mode", "2")
        mip = re.search(r"^mipmaps/generate=(\w+)", text, re.M)
        if mip and mip.group(1) != "true":
            new = put(new, "mipmaps/generate", "true")
        if max(w, h) > LIMIT:
            new = put(new, "process/size_limit", str(LIMIT))
        if new != text:
            new = put(new, "detect_3d/compress_to", "0")
            if re.search(r"(_normal|_Normal)(_png)?\.(png|jpg)$", n) or n.lower() == "normal.jpg":
                new = put(new, "compress/normal_map", "1")
            changed.append(os.path.relpath(imp, root).replace(os.sep, "/"))
            if not dry:
                with open(imp, "w", encoding="utf-8", newline="") as f:
                    f.write(new)
for c in changed:
    print(c)
print("змінено:", len(changed), file=sys.stderr)
