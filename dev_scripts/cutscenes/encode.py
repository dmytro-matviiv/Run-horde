"""Кадри Godot (PNG) -> відео Theora (.ogv, без звуку) + окремий звук (.ogg).

  blender -b --factory-startup --python dev_scripts/cutscenes/encode.py -- <тека_кадрів> <назва> <fps> <тека_виходу> [бітрейт кбіт/с, напр. 2000]
Тека кадрів: f*.png і f.wav (записує Godot --write-movie). Звук лежить окремо від відео, щоб
одне відео мало дві озвучки (uk/en); відео й звук стартують у грі разом.
"""
import os
import sys

import aud
import bpy
import numpy as np

frames_dir, name, fps, out_dir = sys.argv[sys.argv.index("--") + 1:][:4]
quality = int(sys.argv[sys.argv.index("--") + 5]) if len(sys.argv) > sys.argv.index("--") + 5 else 2000
fps = int(fps)
os.makedirs(out_dir, exist_ok=True)
files = sorted(f for f in os.listdir(frames_dir) if f.startswith("f") and f.endswith(".png"))
print("кадрів:", len(files))

scene = bpy.context.scene
first = bpy.data.images.load(os.path.join(frames_dir, files[0]))
scene.render.resolution_x, scene.render.resolution_y = first.size
scene.render.resolution_percentage = 100
scene.render.fps = fps
scene.frame_start = 1
scene.frame_end = len(files)
if scene.sequence_editor is None:
    scene.sequence_editor_create()
strips = scene.sequence_editor.strips
strip = strips.new_image("film", os.path.join(frames_dir, files[0]), channel=1, frame_start=1)
for f in files[1:]:
    strip.elements.append(f)

render = scene.render
render.image_settings.media_type = "VIDEO"
render.image_settings.file_format = "FFMPEG"
render.ffmpeg.format = "OGG"
render.ffmpeg.codec = "THEORA"
# Theora керується бітрейтом (кбіт/с), а не якістю: аргумент quality — це і є бітрейт.
render.ffmpeg.constant_rate_factor = "NONE"
render.ffmpeg.video_bitrate = quality
render.ffmpeg.maxrate = int(quality * 1.5)
render.ffmpeg.minrate = 0
render.ffmpeg.buffersize = 224 * 8
render.ffmpeg.ffmpeg_preset = "GOOD"
render.ffmpeg.audio_codec = "NONE"
render.filepath = os.path.join(out_dir, name + ".ogv")
bpy.ops.render.render(animation=True)
print("ВІДЕО:", render.filepath, os.path.getsize(render.filepath) // 1024, "КБ")

# звук: «постіль» (музика й ефекти, записані грою) + голос кожної мови за timeline.json -> name_uk.ogg, name_en.ogg
import json
import shutil

RATE = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))


def load_stereo(path):
    sound = aud.Sound.file(path).rechannel(2).resample(RATE, 2)
    return np.array(sound.data(), dtype=np.float32)


wav = os.path.join(frames_dir, "f.wav")
timeline_path = os.path.join(frames_dir, "timeline.json")
if os.path.exists(wav):
    bed = load_stereo(wav)
    timeline = json.load(open(timeline_path, encoding="utf-8")) if os.path.exists(timeline_path) else {"lines": []}
    langs = ("en",)  # українську озвучку прибрано 20.12.2026
    for lang in langs:
        mix = bed.copy()
        for line in timeline["lines"]:
            voice_file = os.path.join(ROOT, "assets/voice", lang, line["id"] + ".ogg")
            if not os.path.exists(voice_file):
                print("УВАГА: немає голосу", voice_file)
                continue
            voice = load_stereo(voice_file) * (10 ** (line.get("db", 0.0) / 20.0))
            start = int(line["t"] * RATE)
            end = min(start + len(voice), len(mix))
            mix[start:end] += voice[:end - start]
        peak = float(np.max(np.abs(mix))) or 1.0
        if peak > 0.97:
            mix *= 0.97 / peak
        target = os.path.join(out_dir, "%s_%s.ogg" % (name, lang))
        buf = aud.Sound.buffer(np.ascontiguousarray(mix), RATE)
        buf.write(target, RATE, aud.CHANNELS_STEREO, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, 112, 4096)
        print("ЗВУК:", target, os.path.getsize(target) // 1024, "КБ", "тривалість", round(len(mix) / RATE, 2), "с")
    if os.path.exists(timeline_path):
        shutil.copy(timeline_path, os.path.join(out_dir, name + ".json"))
