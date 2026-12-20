"""Спільне для етапів озвучки: шляхи, читання реплік і англійських перекладів."""
import os
import re

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
RAW = r"D:\RuneHorde_work\voice_raw"


def read_lines():
    """{id: (спікер, текст, текст_героїні | None)} зі story_lines.gd."""
    src = open(os.path.join(ROOT, "scripts/story/story_lines.gd"), encoding="utf-8").read()
    body = src[src.index("const LINES"):]
    result = {}
    pattern = re.compile(r'"(\w+)":\s*\[\s*"(\w+)",\s*"((?:[^"\\]|\\.)*)"(?:,\s*"((?:[^"\\]|\\.)*)")?\s*\]', re.S)
    for m in pattern.finditer(body):
        result[m.group(1)] = (m.group(2), m.group(3), m.group(4))
    return result


def read_english():
    """{укр. текст: англ. переклад} з en.po."""
    src = open(os.path.join(ROOT, "i18n/en.po"), encoding="utf-8").read()
    table = {}
    for block in re.split(r"\n\n+", src):
        ids = re.findall(r'^msgid ((?:"(?:[^"\\]|\\.)*"\s*)+)', block, re.M)
        strs = re.findall(r'^msgstr ((?:"(?:[^"\\]|\\.)*"\s*)+)', block, re.M)
        if not ids or not strs:
            continue
        def join(parts):
            return "".join(re.findall(r'"((?:[^"\\]|\\.)*)"', parts)).replace('\\"', '"').replace("\\n", "\n")
        key, value = join(ids[0]), join(strs[0])
        if key and value:
            table[key] = value
    return table
