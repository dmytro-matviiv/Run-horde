"""Перевірка словника наголосів: чи позначка не розтягує слово й не додає паузу.

  python -I -X utf8 dev_scripts/voice/stress_audit.py [<id реплік через кому>]

Для кожної репліки синтезує текст без позначок і з позначками (голос і темп ролі — з voice_cast),
порівнює тривалість кожного слова та проміжок до наступного. Слово «підозріле», якщо позначка
додала понад 0.12 с (нормально ±0.05 с). Підозрілі слова друкуються — їх треба прибрати зі
stress.py (або знайти інший запис). Звіт: D:/RuneHorde_work/tmp/stress_audit.json.
"""
import asyncio
import json
import os
import re
import sys

sys.path.insert(0, r"D:\RuneHorde_work\pylibs")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import edge_tts  # noqa: E402
import stress  # noqa: E402
from voice_text import normalize_uk  # noqa: E402
from voice_cast import CAST, FEMALE_SPEAKER  # noqa: E402
from voice_common import read_lines  # noqa: E402

LIMIT = 0.12


async def words_of(text, voice, rate, pitch):
    for attempt in range(4):
        try:
            com = edge_tts.Communicate(text, voice, rate=rate, pitch=pitch, boundary="WordBoundary")
            out = []
            async for ch in com.stream():
                if ch["type"] == "WordBoundary":
                    out.append((ch["text"], ch["offset"] / 1e7, ch["duration"] / 1e7))
            return out
        except Exception as error:
            print("  повтор", attempt + 1, error)
            await asyncio.sleep(1.5)
    return []


def plain(word):
    return word.replace("\u0301", "")


async def main():
    ids = sys.argv[1].split(",") if len(sys.argv) > 1 else None
    lines = read_lines()
    jobs = []
    for line_id, (speaker, text, female_text) in lines.items():
        if ids is not None and line_id not in ids:
            continue
        if not os.path.exists(os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets/voice/uk", line_id + ".ogg")):
            continue
        voice, rate, pitch = CAST[speaker]["uk"]
        jobs.append((line_id, text, voice, rate, pitch))
    sem = asyncio.Semaphore(4)
    suspects = {}
    total = 0

    async def run(job):
        nonlocal total
        line_id, text, voice, rate, pitch = job
        async with sem:
            base_text = normalize_uk(text, with_stress=False)
            a = await words_of(base_text, voice, rate, pitch)
            b = await words_of(stress.apply(base_text), voice, rate, pitch)
        if len(a) != len(b):
            print("  кількість слів різна:", line_id, len(a), len(b))
            return
        for i, (x, y) in enumerate(zip(a, b)):
            if "\u0301" not in y[0]:
                continue
            total += 1
            own = y[2] - x[2]
            gap = 0.0
            if i + 1 < len(a):
                gap = (b[i + 1][1] - y[1]) - (a[i + 1][1] - x[1])  # зсув наступного слова
            if own > LIMIT or gap > LIMIT + 0.05:
                suspects.setdefault(plain(y[0]).lower(), []).append((line_id, round(own, 2), round(gap, 2)))

    await asyncio.gather(*(run(j) for j in jobs))
    print("перевірено слів із позначкою:", total)
    print("ПІДОЗРІЛІ слова:", len(suspects))
    for word, info in sorted(suspects.items()):
        print("  ", word, info)
    json.dump(suspects, open(r"D:\RuneHorde_work\tmp\stress_audit.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)


asyncio.run(main())
