# Перегенеровує scripts/autoload/load_lists.gd (що SceneLoader вантажить у фоні, а що в головному потоці).
# Запускати, коли в місті, данжі чи пролозі з'явилось багато нових скриптів або моделей. Godot-редактор закрий.
#
#   python dev_scripts/world/make_load_lists.py <godot.exe> [тека для проміжних файлів]
import os, subprocess, sys, tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..")).replace("\\", "/")
GODOT = sys.argv[1]
WORK = (sys.argv[2] if len(sys.argv) > 2 else tempfile.mkdtemp()).replace("\\", "/")
SCENES = ["res://scenes/world/open/open_world.tscn", "res://scenes/dungeon/dungeon.tscn",
          "res://scenes/story/prologue.tscn", "res://scenes/story/finale.tscn"]

head = ["extends RefCounted", "",
        "## Згенеровано dev_scripts/world/make_load_lists.py — руками не правити.",
        "## Що тягне за собою велика сцена. PURE — без жодного скрипту, вантажиться у фонових потоках.",
        "## STEPS — скрипти й сцени зі скриптами: головний потік, по черзі (спершу залежності).",
        "## Неповний список нічого не ламає — решта довантажиться разом зі сценою.", ""]
pure = ["const PURE := {"]
steps = ["const STEPS := {"]
for scene in SCENES:
    listing = WORK + "/list_" + scene.rsplit("/", 1)[1] + ".txt"
    done = subprocess.run([GODOT, "--headless", "--path", ROOT, "res://dev_scripts/world/make_load_lists.tscn",
                           "--", "scene=" + scene, "out=" + listing], capture_output=True, timeout=600)
    print("\n".join(l for l in done.stdout.decode("utf-8", "replace").splitlines() if l.startswith("LISTS")))
    paths = [p for p in open(listing, encoding="utf-8").read().split("\n") if p]
    for bucket, mark in ((pure, "P "), (steps, "S ")):
        bucket.append('\t"%s": [' % scene)
        bucket.extend('\t\t"%s",' % p[2:] for p in paths if p.startswith(mark))
        bucket.append("\t],")
text = "\n".join(head + pure + ["}", ""] + steps + ["}"]) + "\n"
open(ROOT + "/scripts/autoload/load_lists.gd", "w", encoding="utf-8", newline="\n").write(text)
print("записано scripts/autoload/load_lists.gd")
