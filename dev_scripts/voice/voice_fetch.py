"""Етап 1 озвучки: текст реплік -> MP3 нейроголосами Microsoft (потрібен інтернет).

Запуск:  python -I -X utf8 dev_scripts/voice/voice_fetch.py <префікси id через кому | all> [uk,en]
Приклад: python -I -X utf8 dev_scripts/voice/voice_fetch.py in_,b_,t_,f_,s_,a_
Українські тексти беруться зі scripts/story/story_lines.gd, англійські — з i18n/en.po
(той самий переклад, що й у субтитрах), тож озвучка завжди збігається з титрами.
Результат: D:/RuneHorde_work/voice_raw/<мова>/<id>.mp3 (поза проєктом).
"""
import asyncio
import os
import re
import sys

sys.path.insert(0, r"D:\RuneHorde_work\pylibs")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import edge_tts  # noqa: E402
from voice_cast import CAST, FEMALE_SPEAKER  # noqa: E402

from voice_common import RAW, read_english, read_lines  # noqa: E402
from voice_text import normalize_uk  # noqa: E402


async def synth(text, voice, rate, pitch, out):
    if os.path.exists(out) and os.path.getsize(out) > 800:
        return
    for attempt in range(4):
        try:
            await edge_tts.Communicate(text, voice, rate=rate, pitch=pitch).save(out)
            return
        except Exception as error:  # мережа іноді здригається
            print("  повтор", attempt + 1, error)
            await asyncio.sleep(1.5)
    raise RuntimeError("не вдалося синтезувати: " + text)


async def main():
    prefixes = sys.argv[1].split(",") if len(sys.argv) > 1 else ["in_"]
    langs = sys.argv[2].split(",") if len(sys.argv) > 2 else ["uk", "en"]
    lines = read_lines()
    english = read_english()
    jobs = []
    for line_id, (speaker, text, female_text) in lines.items():
        if prefixes != ["all"] and not any(line_id.startswith(p) for p in prefixes):
            continue
        if speaker not in CAST and speaker not in ("viy", "ostap"):
            continue
        variants = [(line_id, speaker, text)]
        if speaker in FEMALE_SPEAKER:
            variants.append((line_id + "_f", FEMALE_SPEAKER[speaker], female_text or text))
        for vid, role, source in variants:
            for lang in langs:
                spoken = normalize_uk(source) if lang == "uk" else english.get(source, "")
                if not spoken:
                    print("УВАГА: немає англійського тексту для", vid, "→", source)
                    continue
                voice, rate, pitch = CAST[role][lang]
                folder = os.path.join(RAW, lang)
                os.makedirs(folder, exist_ok=True)
                jobs.append((spoken, voice, rate, pitch, os.path.join(folder, vid + ".mp3")))
    print("реплік до озвучки:", len(jobs))
    sem = asyncio.Semaphore(4)

    async def run(job):
        async with sem:
            await synth(*job)

    await asyncio.gather(*(run(j) for j in jobs))
    print("ГОТОВО")


asyncio.run(main())
