"""Звук епічного прологу з реальних записів (без синтезу).

Запуск (Blender у фоні, бо кодування OGG робить його модуль aud):
  blender -b --factory-startup --python dev_scripts/make_story_audio.py -- <DL> <PROJECT>
DL — тека із завантаженими файлами (D:/RuneHorde_work/sounds/dl_epic),
PROJECT — корінь проєкту (кладе в assets/audio/{music,sfx,amb} і scripts/systems/story_bank.gd).

Музика: 7 треків (петлі зшиті перетіканням хвоста в початок).
Звуки: грім і дощ — з «Rain + Long Thunder»; удари, підземний гул, серцебиття
й «наростання» — з уже наявних записів гри: уповільнені, приглушені чи розвернуті.
"""
import os
import sys
import wave

import aud
import numpy as np

DL, PROJECT = sys.argv[sys.argv.index("--") + 1:][:2]
RATE = 44100
MUSIC_OUT = os.path.join(PROJECT, "assets/audio/music")
SFX_OUT = os.path.join(PROJECT, "assets/audio/sfx")
AMB_OUT = os.path.join(PROJECT, "assets/audio/amb")
for folder in (MUSIC_OUT, SFX_OUT, AMB_OUT):
    os.makedirs(folder, exist_ok=True)


def load(path, channels):
    sound = aud.Sound.file(path).rechannel(channels).resample(RATE, 2)
    data = np.array(sound.data(), dtype=np.float64)
    return data[:, 0].copy() if channels == 1 else data


def save_ogg(path, data, bitrate):
    buf = aud.Sound.buffer(np.ascontiguousarray(data, dtype=np.float32), RATE)
    channels = aud.CHANNELS_MONO if data.shape[1] == 1 else aud.CHANNELS_STEREO
    buf.write(path, RATE, channels, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, bitrate, 4096)


def save_wav(path, x):
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())


def pitch(x, factor):
    """Повільніше й нижче (factor < 1) або швидше й вище."""
    return np.interp(np.arange(0, len(x) - 1, factor), np.arange(len(x)), x)


def lowpass(x, cutoff):
    """М'який зріз високих частот: приглушений «через стіну» гул."""
    spectrum = np.fft.rfft(x)
    freq = np.fft.rfftfreq(len(x), 1.0 / RATE)
    spectrum *= 1.0 / (1.0 + (freq / cutoff) ** 4)
    return np.fft.irfft(spectrum, len(x))


def level(x, target_db=-14.0, peak_db=-1.0):
    loud = np.sqrt(np.mean(x ** 2)) if len(x) else 1.0
    w = int(RATE * 0.05)
    if len(x) > w:
        n = len(x) // w
        loud = np.sqrt(np.max(np.mean(x[:n * w].reshape(n, w) ** 2, axis=1)))
    gain = 10 ** (target_db / 20) / max(loud, 1e-6)
    peak = np.max(np.abs(x)) * gain
    if peak > 10 ** (peak_db / 20):
        gain *= 10 ** (peak_db / 20) / peak
    return x * gain


def fades(x, fade_in=0.004, fade_out=0.05):
    x = x.copy()
    a = min(int(fade_in * RATE), len(x))
    b = min(int(fade_out * RATE), len(x))
    x[:a] *= np.linspace(0, 1, a)
    x[len(x) - b:] *= np.linspace(1, 0, b)
    return x


def mix(*parts):
    size = max(len(p) for p in parts)
    out = np.zeros(size)
    for p in parts:
        out[:len(p)] += p
    return out


def sfx(name):
    return load(os.path.join(SFX_OUT, name + ".wav"), 1)


# --- музика ---

def music(name, source, start=0.0, end=None, loop=False):
    data = load(os.path.join(DL, source), 2)
    data = data[int(start * RATE):int(end * RATE) if end else None]
    if loop:
        # Хвіст перетікає в початок: без стику й клацання.
        n = min(int(RATE * 3.0), len(data) // 4)
        ramp = np.linspace(0, 1, n)[:, None]
        head = data[:n] * ramp + data[-n:] * (1 - ramp)
        data = np.concatenate([head, data[n:-n]])
    peak = np.max(np.abs(data)) or 1.0
    rms = np.sqrt(np.mean(data ** 2))
    gain = min(10 ** (-18 / 20) / max(rms, 1e-6), 0.97 / peak)
    save_ogg(os.path.join(MUSIC_OUT, name + ".ogg"), data * gain, 112000)
    print("музика", name, round(len(data) / RATE, 1), "с")


music("story_title", "Adventure Theme Intro.wav")
music("story_gate", "Production_Intro_Theme.wav")
music("story_reveal", "Heavy Concept A Bass Master.wav")
music("story_battle1", "the_storm_chasers.wav", 0.0, 79.0, loop=True)
music("story_battle2", "bloody_tribute.wav", 0.0, 58.0, loop=True)
music("story_choir", "ChoirChordsBassMaster.wav", 0.0, 82.0, loop=True)
music("story_drums", "horde_war_drums_by_william_hector.wav")

# --- грім і дощ ---

storm = load(os.path.join(DL, "rain-thunder.ogg"), 1)
print("дощ+грім", round(len(storm) / RATE, 1), "с")
thunder = storm[int(21.0 * RATE):]
thunder = thunder[:int(7.0 * RATE)]
variants = {
    "story_thunder_1": fades(level(thunder, -10.0), 0.05, 0.6),
    "story_thunder_2": fades(level(pitch(thunder, 0.8), -10.0), 0.05, 0.8),
    "story_thunder_3": fades(level(lowpass(pitch(thunder, 0.65), 900), -9.0), 0.05, 1.0),
}

# --- удари, гул, серцебиття, наростання (з наявних звуків гри) ---

step = sfx("boss_step_1")
slam = sfx("slam_1")
slam2 = sfx("slam_2")
boom = sfx("explosion_1")
boom2 = sfx("explosion_2")
rock = sfx("stone_break_1")
dark = sfx("ab_dark_1")
arcane = sfx("ab_arcane_1")

# Серцебиття: два глухі удари, другий тихіший.
beat = lowpass(pitch(step, 0.62), 170)
beat = beat[:int(0.5 * RATE)]
for i, gap in enumerate((0.34, 0.27)):
    out = np.zeros(int((gap + 0.55) * RATE))
    out[:len(beat)] += beat
    start = int(gap * RATE)
    out[start:start + len(beat)] += beat * 0.55
    variants["story_heart_%d" % (i + 1)] = fades(level(out, -10.0), 0.003, 0.2)

# Важкі удари: ляпас + вибух, уповільнені, із глибоким хвостом.
for i, (a, b) in enumerate(((slam, boom), (slam2, boom2), (slam, boom2))):
    low = lowpass(pitch(b, 0.55 - 0.05 * i), 260)
    hit = mix(pitch(a, 0.75 - 0.05 * i) * 0.8, low * 1.1, rock * 0.45)
    variants["story_impact_%d" % (i + 1)] = fades(level(hit, -8.0), 0.002, 0.5)

# Підземний гул: дуже низький, довгий — тріщить печать, обвалюється склепіння.
for i, b in enumerate((boom, boom2)):
    variants["story_rumble_%d" % (i + 1)] = fades(level(lowpass(pitch(b, 0.42 - 0.04 * i), 150), -9.0), 0.02, 0.9)

# Наростання: розвернутий звук, що тихо тягнеться до удару.
for i, source in enumerate((pitch(boom, 0.6), pitch(arcane, 0.8), pitch(dark, 0.7))):
    rev = source[::-1].copy()
    ramp = np.linspace(0, 1, len(rev)) ** 2.2
    variants["story_riser_%d" % (i + 1)] = fades(level(rev * ramp, -12.0), 0.02, 0.01)

counts = {}
for name, x in variants.items():
    save_wav(os.path.join(SFX_OUT, name + ".wav"), x[:int(8.0 * RATE)])
    event = name.rsplit("_", 1)[0]
    counts[event] = counts.get(event, 0) + 1
print("звуки", {k: v for k, v in sorted(counts.items())})

# --- дощова петля ---

rain = storm[int(2.0 * RATE):int(17.0 * RATE)]
n = int(RATE * 1.2)
ramp = np.linspace(0, 1, n)
head = rain[:n] * ramp + rain[-n:] * (1 - ramp)
rain = level(np.concatenate([head, rain[n:-n]]), -22.0)
save_ogg(os.path.join(AMB_OUT, "amb_storm.ogg"), rain[:, None], 80000)
print("дощ", round(len(rain) / RATE, 1), "с")

counts["story_crack"] = 3  # м'які версії справжніх записів каменю: dev_scripts/make_story_crack.py
with open(os.path.join(PROJECT, "scripts/systems/story_bank.gd"), "w", encoding="utf-8", newline="\n") as f:
    f.write("extends RefCounted\n\n## Звуки прологу: assets/audio/sfx/<подія>_<n>.wav, n = 1..кількість.\n"
            "## Файл створено dev_scripts/make_story_audio.py — руками не редагувати.\n\nconst COUNTS := {\n")
    for event in sorted(counts):
        f.write('\t&"%s": %d,\n' % (event, counts[event]))
    f.write("}\n")
print("ГОТОВО")
