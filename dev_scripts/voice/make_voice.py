"""Етап 2 озвучки: MP3 -> обробка -> OGG для гри (Blender у фоні, бо кодує OGG його модуль aud).

  blender -b --factory-startup --python dev_scripts/voice/make_voice.py -- <префікси через кому | all>
Читає D:/RuneHorde_work/voice_raw/<мова>/<id>.mp3, пише assets/voice/<мова>/<id>.ogg
і оновлює dev_scripts/voice/durations.json (тривалості для режисури відеосцен).
Обробка за роллю: оповідач (трохи кімнати), Вій (нижче, подвоєний, довга луна), решта (тепліше/яскравіше).
"""
import json
import os
import sys

import aud
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else r"D:\RuneHorde_work\test_env\dev_scripts\voice"
sys.path.insert(0, HERE)
from voice_cast import CAST, FEMALE_SPEAKER  # noqa: E402
from voice_common import RAW, ROOT, read_lines  # noqa: E402

RATE = 44100
OUT = os.path.join(ROOT, "assets/voice")
DURATIONS = os.path.join(HERE, "durations.json")
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
prefixes = args[0].split(",") if args else ["in_"]
LANGS = os.environ.get("VOICE_LANGS", "uk,en").split(",")


def load(path):
    sound = aud.Sound.file(path).rechannel(1).resample(RATE, 2)
    return np.array(sound.data(), dtype=np.float64)[:, 0].copy()


def save_ogg(path, x):
    buf = aud.Sound.buffer(np.ascontiguousarray(x.reshape(-1, 1), dtype=np.float32), RATE)
    buf.write(path, RATE, aud.CHANNELS_MONO, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 72, 4096)


def trim(x, threshold=0.012):
    loud = np.where(np.abs(x) > threshold)[0]
    if len(loud) == 0:
        return x
    a = max(loud[0] - int(0.04 * RATE), 0)
    b = min(loud[-1] + int(0.12 * RATE), len(x))
    return x[a:b]


def spectrum_filter(x, shape):
    n = len(x)
    spec = np.fft.rfft(x)
    freq = np.fft.rfftfreq(n, 1.0 / RATE)
    spec *= shape(freq)
    return np.fft.irfft(spec, n)


def highpass(x, cutoff):
    return spectrum_filter(x, lambda f: 1.0 - 1.0 / (1.0 + (f / cutoff) ** 4))


def lowpass(x, cutoff):
    return spectrum_filter(x, lambda f: 1.0 / (1.0 + (f / cutoff) ** 4))


def shelf(x, center, gain_db, width):
    """Піднімає (gain_db > 0) або опускає околицю частоти center."""
    g = 10 ** (gain_db / 20.0)
    return spectrum_filter(x, lambda f: 1.0 + (g - 1.0) * np.exp(-0.5 * ((np.log2(np.maximum(f, 1.0) / center)) / width) ** 2))


def speed(x, factor):
    """factor < 1 — нижче й повільніше."""
    return np.interp(np.arange(0, len(x) - 1, factor), np.arange(len(x)), x)


def reverb(x, seconds, wet, damp=2400.0, seed=3):
    rng = np.random.default_rng(seed)
    n = int(seconds * RATE)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / (seconds * RATE / 4.6))
    ir = lowpass(ir, damp)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    size = 1 << int(np.ceil(np.log2(len(x) + n)))
    tail = np.fft.irfft(np.fft.rfft(x, size) * np.fft.rfft(ir, size), size)[:len(x) + n]
    dry = np.concatenate([x, np.zeros(n)])
    return dry * (1.0 - wet * 0.5) + tail * wet


def level(x, target_rms_db=-20.0, peak_db=-1.5):
    rms = np.sqrt(np.mean(x ** 2)) + 1e-9
    x = x * (10 ** (target_rms_db / 20.0) / rms)
    peak = np.max(np.abs(x))
    if peak > 10 ** (peak_db / 20.0):
        x *= 10 ** (peak_db / 20.0) / peak
    return x


def fades(x, fade_in=0.012, fade_out=0.09):
    x = x.copy()
    a, b = int(fade_in * RATE), int(fade_out * RATE)
    x[:a] *= np.linspace(0, 1, a)
    x[len(x) - b:] *= np.linspace(1, 0, b)
    return x


def process(x, fx, lang="en"):
    x = highpass(trim(x), 75.0)
    if fx == "viy" and lang == "uk":
        # Українська мелодика чутлива: нижче й повільніше лише на третину кроку, без пересичення.
        low = speed(x, 0.93)
        deeper = speed(x, 0.80)
        size = max(len(low), len(deeper))
        mix = np.zeros(size)
        mix[:len(low)] += low
        mix[:len(deeper)] += deeper * 0.34
        mix = shelf(mix, 150.0, 4.0, 1.2)
        mix = lowpass(mix, 5200.0)
        mix = np.tanh(mix * 1.3) / 1.15
        x = reverb(mix, 1.8, 0.34, damp=2400.0)
    elif fx == "viy":
        low = speed(x, 0.86)
        deeper = speed(x, 0.68)
        size = max(len(low), len(deeper))
        mix = np.zeros(size)
        mix[:len(low)] += low
        mix[:len(deeper)] += deeper * 0.55
        mix = shelf(mix, 140.0, 5.0, 1.2)
        mix = lowpass(mix, 4200.0)
        mix = np.tanh(mix * 2.2) / 1.4
        x = reverb(mix, 2.2, 0.46, damp=2000.0)
    elif fx == "narrator":
        x = shelf(x, 180.0, 2.5, 1.1)
        x = reverb(x, 0.45, 0.14)
    elif fx == "bright":
        x = shelf(x, 3200.0, 2.0, 1.0)
        x = reverb(x, 0.35, 0.1)
    else:  # warm
        x = shelf(x, 220.0, 2.0, 1.1)
        x = reverb(x, 0.35, 0.1)
    return fades(level(x))


def main():
    lines = read_lines()
    durations = json.load(open(DURATIONS, encoding="utf-8")) if os.path.exists(DURATIONS) else {}
    count = 0
    for lang in LANGS:
        folder = os.path.join(RAW, lang)
        if not os.path.isdir(folder):
            continue
        os.makedirs(os.path.join(OUT, lang), exist_ok=True)
        for name in sorted(os.listdir(folder)):
            if not name.endswith(".mp3"):
                continue
            vid = name[:-4]
            base = vid[:-2] if vid.endswith("_f") else vid
            if base not in lines or (prefixes != ["all"] and not any(vid.startswith(p) for p in prefixes)):
                continue
            role = lines[base][0]
            if vid.endswith("_f"):
                role = FEMALE_SPEAKER.get(role, role)
            fx = CAST.get(role, CAST["ostap"])["fx"]
            data = process(load(os.path.join(folder, name)), fx, lang)
            save_ogg(os.path.join(OUT, lang, vid + ".ogg"), data)
            durations.setdefault(lang, {})[vid] = round(len(data) / RATE, 2)
            count += 1
    json.dump(durations, open(DURATIONS, "w", encoding="utf-8"), ensure_ascii=False, indent=1, sort_keys=True)
    print("ГОТОВО: озвучено реплік", count)


main()
