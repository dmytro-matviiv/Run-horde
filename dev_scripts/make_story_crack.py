"""М'які звуки тріщини й обвалу каменю для прологу (story_crack_1..3).
Беремо справжні записи stone_break / hit_stone із гри й лише згладжуємо різкі верхи
(фільтр низьких частот у частотній області) та вирівнюємо гучність — нічого не синтезуємо.
Запуск:  python -I -X utf8 dev_scripts/make_story_crack.py [вихідна тека]
"""
import os
import sys
import wave

sys.path.insert(0, r"D:\RuneHorde_work\pylibs")
import numpy as np  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "audio", "sfx")
OUT = sys.argv[1] if len(sys.argv) > 1 else SRC
# (джерело, зріз частот, піковий рівень)
RECIPES = [("stone_break_3", 3000.0, 0.62), ("stone_break_1", 2300.0, 0.62), ("hit_stone_1", 1900.0, 0.6)]


def read(name):
    w = wave.open(os.path.join(SRC, name + ".wav"))
    data = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float32) / 32768.0
    return data.reshape(-1, w.getnchannels()), w.getframerate()


def lowpass(x, rate, cutoff):
    size = len(x)
    spec = np.fft.rfft(x, axis=0)
    freq = np.fft.rfftfreq(size, 1.0 / rate)
    gain = 1.0 / (1.0 + (freq / cutoff) ** 4)  # м'який спад
    return np.fft.irfft(spec * gain[:, None], n=size, axis=0)


for index, (name, cutoff, peak) in enumerate(RECIPES, start=1):
    data, rate = read(name)
    soft = lowpass(data, rate, cutoff)
    fade = int(rate * 0.08)
    soft[-fade:] *= np.linspace(1.0, 0.0, fade)[:, None]
    soft *= peak / max(float(np.abs(soft).max()), 1e-6)
    out = os.path.join(OUT, "story_crack_%d.wav" % index)
    with wave.open(out, "wb") as w:
        w.setnchannels(soft.shape[1])
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes((np.clip(soft, -1, 1) * 32767).astype(np.int16).tobytes())
    spec = np.abs(np.fft.rfft(soft.mean(axis=1)))
    freq = np.fft.rfftfreq(soft.shape[0], 1.0 / rate)
    print(out, "центроїд %.0f Гц" % ((spec * freq).sum() / spec.sum()))
