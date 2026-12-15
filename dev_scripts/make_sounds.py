# -*- coding: utf-8 -*-
"""Збирає звуки гри з відібраних записів CC0 (opengameart.org). Запуск у Blender:
   blender -b --factory-startup --python dev_scripts/make_sounds.py -- <SOUNDS> <OUT>
SOUNDS — тека з розпакованими пакетами (dl/, x/), OUT — куди класти sfx/, amb/, music/.

Кожна подія гри — список варіантів. Варіант: "шлях" | ("шлях", {…}) | mix(…) | seq(…).
Параметри: cut=(с, по) відрізок, pitch (>1 вище), gain (дБ). Усе зводиться в моно 44.1 кГц,
тиша з країв прибирається, гучність вирівнюється.
"""
import glob
import json
import os
import sys
import wave

import aud
import numpy as np

SRC, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
RATE = 44100

R = "x/rpg/rpg_sound_pack/RPG Sound Pack/"
K = "x/kenney_rpg/RPGsounds_Kenney/OGG/"
U = "x/kenney_ui/kenney_interfaceSounds/Audio/"
A = "x/apparel/weapons-apparel/sfx/"
T = "x/tiny/tinysized/sfx-cc0/"
G = "x/rpg80/80-CC0-RPG-SFX_0/"
C1 = "x/creature/80-CC0-creature-SFX_0/"
C2 = "x/creature2/80-CC0-creature-sfx-2/"
S1 = "x/sfx100/100-CC0-SFX_0/"
S2 = "x/sfx100/sfx_100_v2/sfx100v2_"
MW = "x/metalwood/100-CC0-wood-metal-SFX/"
SW = "x/swishes/swishes/swishes/swish-"
SD = "x/sword/sword_-_starninjas_1/sword - StarNinjas/sword."
SC = "x/sword/sword_clash_-_starninjas_0/sword_clash."
HT = "x/hits/independent_nu_ljudbank-hits_and_punches/hits/hit"
IM = "x/impact/impact_-_starninjas/impact."
BG = "x/boom/25-CC0-bang-sfx/"
BM = "dl/boom/NenadSimic - Muffled Distant Explosion"
WT = "x/water/water-splash-slime-sfx/"
MD = "x/mud/25-CC0-mud-sfx/mud_"
SF = "x/steps_fantozzi/Fantozzi-footsteps/Fantozzi-footsteps/ogg/Fantozzi-"
SN = "x/steps_snow/corsica_s-walking_in_snow/Corsica_S-Walking_in_Snow/Corsica_S-Walking_on_snow_covered_gravel"
ST = "x/steps_tiny/[kdd]DifferentSteps_0/"
BT = "x/bottles/qubodup-bottle-and-drink-sounds/qubodup-bottle-and-drink-sounds/"
M1 = "x/monsters/monster_sfx_pack/monster_sfx_pack/monster-"
M2 = "x/monsters/monster_sfx_pack_2/monster_sfx_pack_2/monster-"
M3 = "x/monsters/monster-sounds-volume-2/Monster-Sounds-Volume-2/"
DOG = "x/beasts/dog/Dog/"
MAG = "dl/magic/"
EL = "dl/electric/"
JG = "dl/jingle/"
PR = "dl/props/"
BEAR = "x/beasts/bear/ogg/"
BONES = "x/skeleton/bones_rattle/"
# Живі голоси (CC0): крики болю/смерті, чоловічі й жіночі (див. assets/audio/CREDITS.md).
V2 = "dl_voices2/"
DP = V2 + "death pain grunts"                        # 50 с різних вигуків; розрізаємо cut=(с, по)
EXE = V2 + "x/v_exewin/exewinDeathSoundsPack/"       # 11 коротких «ох/ай»
D19 = V2 + "x/v_death19/"                            # 19 довших «поранення/смерть»
FH = V2 + "female_hurt_grunts_groans_1"              # жіночі вигуки болю, 7 штук підряд
FD = V2 + "x/v_femdie/DEATH -- "                     # жіночі вигуки смерті (лише без слів)


def n(i, width=2):
    return "%0*d" % (width, i)


def one(path, **kw):
    return {"parts": [(path, kw)], "mode": "one"}


def mix(*items):
    return {"parts": [(i, {}) if isinstance(i, str) else i for i in items], "mode": "mix"}


def seq(*items, gap=0.03):
    return {"parts": [(i, {}) if isinstance(i, str) else i for i in items], "mode": "seq", "gap": gap}


def v(prefix, numbers, width=2, **kw):
    return [one(prefix + n(i, width), **kw) for i in numbers]


def raw(prefix, numbers, **kw):
    return [one(prefix + str(i), **kw) for i in numbers]


EVENTS = {
    # ---------------- герой: замахи ----------------
    "swing_sword": raw(SW, [1, 3, 5, 9]) + [one(R + "battle/swing"), one(R + "battle/swing2")],
    "swing_heavy": [mix((SW + "9", {"pitch": 0.62}), (R + "battle/swing", {"pitch": 0.75})),
                    mix((SW + "13", {"pitch": 0.55}), (T + "tube-plastic-whoosh-01", {"pitch": 0.8})),
                    mix((SW + "7", {"pitch": 0.6}), (R + "battle/swing3", {"pitch": 0.7}))],
    "swing_dagger": raw(SW, [11, 12, 13], pitch=1.15) + raw(SW, [4], pitch=1.2),
    "swing_glaive": [one(T + "tin-whistle-whoosh-01", pitch=0.85), one(T + "tube-plastic-whoosh-01"),
                     one(T + "tube-plastic-whoosh-02"), one(SW + "8", pitch=0.7)],
    # ---------------- герой: влучання ----------------
    "hit_blade": [one(K + "knifeSlice"), one(K + "knifeSlice2"), one(SD + "4"), one(SD + "6"), one(SD + "7"),
                  mix(K + "chop", HT + "03")],
    "hit_blunt": [one(HT + n(i)) for i in [1, 2, 4, 6]] + [mix(K + "chop", (IM + "2", {"gain": -6}))],
    "hit_crit": [mix(SC + "5", HT + "08"), mix(SC + "9", HT + "12"), mix(IM + "4", HT + "15")],
    "hit_armor": v(MW + "metal_hit_", [1, 2, 3, 4, 5]),
    "hit_bone": [mix(BONES + "0", MW + "wood_cracking_01", HT + "05"), mix(BONES + "3", MW + "wood_cracking_02", HT + "07"),
                 mix(BONES + "6", MW + "wood_cracking_03", HT + "09")],
    "hit_stone": v(G + "stones_", [1, 2, 4]) + v(S2 + "stones_", [1, 2, 3]),
    "hit_slime": v(C2 + "slime_", [1, 2, 3, 4]) + v(WT + "slime_", [2, 5]),
    "hit_ghost": [one(R + "NPC/shade/shade1", pitch=1.35, cut=(0, 0.35)), one(R + "NPC/shade/shade2", pitch=1.35, cut=(0, 0.35))],
    "hit_wood": v(MW + "wood_hit_", [1, 2, 3, 4]),
    "hit_ice": v(S1 + "glass_", [1, 2, 3]) + [one("x/magic/icespells/ice")],
    # ---------------- герой: стрілецька зброя ----------------
    "bow_draw": [one(A + "quiver-leather-squeeze-03", cut=(0, 0.35)), one(A + "quiver-leather-squeeze-07"),
                 one(A + "quiver-leather-squeeze-13", cut=(0, 0.35))],
    "bow_shot": [mix(A + "arrow-feathers-01", (SW + "6", {"gain": -4})), mix(A + "arrow-feathers-02", (SW + "4", {"gain": -4})),
                 mix(A + "arrow-feathers-03", (SW + "10", {"gain": -4}))],
    "arrow_hit": [mix(MW + "wood_hit_07", HT + "10"), mix(MW + "wood_hit_09", HT + "11"), one(MW + "wood_hit_05")],
    "gun_shot": v(BG + "shot_", [1, 2, 3]),
    "gun_reload": [seq(K + "metalClick", K + "metalLatch", gap=0.18)],
    "bullet_hit": [one(MW + "metal_hit_01", pitch=1.3), one(MW + "wood_hit_02", pitch=1.3)],
    # ---------------- герой: чари ----------------
    "cast_arcane": [mix((S2 + "air_03", {"pitch": 0.55, "lp": 5000}), (SW + "9", {"pitch": 0.5, "gain": -3})),
                    mix((G + "spell_fire_06", {"cut": (0, 0.36), "pitch": 0.8, "lp": 4000, "fade": (0.01, 0.12)}), (SW + "7", {"pitch": 0.55, "gain": -2})),
                    mix((S2 + "air_02", {"cut": (0, 0.28), "pitch": 0.6, "lp": 3500, "fade": (0.03, 0.14)}), (T + "tube-plastic-whoosh-02", {"gain": -2}))],
    "cast_frost": [one(MAG + "freeze", cut=(0, 0.9)), one("x/magic/icespells/ice")],
    "cast_venom": [mix(WT + "slime_09", (S2 + "air_03", {"pitch": 0.5, "lp": 3000, "gain": -6})), mix(WT + "bubble_03", WT + "slime_10")],
    "cast_lightning": [one(EL + "groundhit"), one(T + "paralyzer-discharge-01", cut=(0, 0.6)), one(T + "paralyzer-discharge-02", cut=(0, 0.6), pitch=0.8)],
    "cast_rune": [mix((G + "stones_01", {"pitch": 0.75, "lp": 3500}), (SW + "8", {"pitch": 0.55, "gain": -3})),
                  mix((G + "item_stone_01", {"pitch": 0.7}), (S2 + "air_03", {"pitch": 0.5, "lp": 4000, "gain": -4}))],
    "cast_cards": [mix(K + "bookFlip2", SW + "6"), mix(K + "bookFlip3", SW + "4"), mix(K + "bookFlip1", SW + "11")],
    "magic_hit_arcane": [mix((HT + "16", {"gain": -5}), (S2 + "air_03", {"pitch": 0.8, "lp": 6000})),
                         mix((HT + "18", {"gain": -5}), (S2 + "air_03", {"pitch": 0.65, "lp": 5000})),
                         mix((G + "spell_01", {"cut": (0, 0.32), "lp": 5000, "fade": (0.0, 0.1)}), (HT + "20", {"gain": -8}))],
    "magic_hit_frost": v(S1 + "glass_", [1, 2, 3], gain=-3),
    "magic_hit_venom": v(WT + "slime_", [1, 3, 4]),
    "magic_hit_lightning": [one(EL + "hit", cut=(0, 0.5)), one(T + "paralyzer-discharge-02", cut=(0, 0.4))],
    "magic_hit_rune": [mix((G + "stones_04", {"pitch": 0.9}), (HT + "16", {"gain": -6})), mix(G + "item_stone_02", (HT + "18", {"gain": -6}))],
    "magic_hit_cards": [mix(SW + "7", K + "bookPlace1"), mix(SW + "11", K + "bookPlace2")],
    # ---------------- герой: рух і стани ----------------
    "roll": [mix(R + "inventory/cloth", (SW + "6", {"pitch": 0.55})), mix(R + "inventory/cloth-heavy", (SW + "8", {"pitch": 0.6})),
             mix(K + "cloth1", (SW + "2", {"pitch": 0.55}))],
    "perfect_dodge": [seq((S2 + "air_02", {"cut": (0, 0.22), "rev": True, "pitch": 1.2, "lp": 7000}), (T + "tube-plastic-whoosh-01", {"pitch": 1.25}), gap=0.0),
                      seq((S2 + "air_02", {"cut": (0, 0.2), "rev": True, "lp": 6000}), (SW + "9", {"pitch": 0.85}), gap=0.0)],
    "hurt_male": [one(EXE + "1"), one(EXE + "3"), one(EXE + "5"), one(EXE + "7"), one(EXE + "9"), one(EXE + "11"),
                  one(DP, cut=(8.3, 9.2)), one(DP, cut=(29.9, 30.4)), one(DP, cut=(40.4, 41.1))],
    "hurt_female": [one(FH, cut=a) for a in [(0.3, 1.2), (2.1, 2.7), (3.7, 4.1), (7.3, 8.1), (9.4, 10.3), (11.7, 12.6)]],
    "hurt_body": [one(IM + "3"), one(HT + "16"), one(HT + "18"), one(HT + "20")],
    "death_male": [mix((DP, {"cut": c}), (S1 + "slam_01", {"gain": -4, "delay": d}))
                   for c, d in [((36.0, 37.3), 0.55), ((47.4, 49.1), 0.7), ((20.3, 22.1), 0.7), ((23.9, 25.7), 0.7)]]
                  + [mix(EXE + "6", (S1 + "slam_01", {"gain": -4, "delay": 0.5})), mix(D19 + "12", (S1 + "slam_01", {"gain": -4, "delay": 0.6}))],
    "death_female": [mix(FD + "HIgh dying noise", (S1 + "slam_01", {"gain": -4, "delay": 0.8})),
                     mix(FD + "misc female british noise", (S1 + "slam_01", {"gain": -4, "delay": 0.8})),
                     mix((FH, {"cut": (4.9, 6.1)}), (S1 + "slam_01", {"gain": -4, "delay": 0.6})),
                     mix(FD + "High ugh ouch!", (S1 + "slam_01", {"gain": -4, "delay": 0.5}))],
    "body_fall": [one(S1 + "slam_01"), one(S1 + "slam_04"), one(K + "dropLeather")],
    "level_up": [one(JG + "winfretless_0")],
    "heal": [mix((S2 + "air_02", {"cut": (0, 0.9), "pitch": 0.45, "lp": 2500, "fade": (0.15, 0.4)}), (ST + "leaves01", {"pitch": 0.9, "gain": -6})),
             mix((S2 + "air_01", {"cut": (0, 1.0), "pitch": 0.5, "lp": 2500, "fade": (0.15, 0.4)}), (ST + "leaves02", {"pitch": 0.9, "gain": -6}))],
    "potion_open": [one(BT + "bottle-open-01"), one(BT + "bottle-open-02"), one(T + "bottle-glass-uncork-01")],
    "potion_drink": [seq(BT + "swallow-01", BT + "swallow-02"), seq(BT + "swallow-03", BT + "swallow-04"),
                     seq(BT + "swallow-05", BT + "swallow-02")],
    "potion_buff": [mix(WT + "bubble_01", (S2 + "air_02", {"cut": (0, 0.8), "pitch": 0.55, "lp": 3500, "fade": (0.1, 0.3), "gain": -3})),
                    mix(WT + "bubble_02", (S2 + "air_01", {"cut": (0, 0.8), "pitch": 0.6, "lp": 3500, "fade": (0.1, 0.3), "gain": -3}))],
    "form_bear": [mix(BEAR + "bear_01", (S2 + "air_02", {"cut": (0, 0.5), "rev": True, "pitch": 0.6, "lp": 3000, "gain": -6}))],
    "form_wolf": [mix("dl/beasts/wolf_monster_6", (C1 + "howl", {"gain": -4}))],
    "form_back": [seq((S2 + "air_02", {"cut": (0, 0.4), "rev": True, "lp": 4000}), (SW + "8", {"pitch": 0.6}), gap=0.0)],
    "bear_attack": [one(BEAR + "bear_02", pitch=1.1), mix(BEAR + "bear_01", SW + "9")],
    "wolf_attack": [one(DOG + "Dog Bark 1", pitch=0.78), one(DOG + "Dog Bark 2", pitch=0.75), one(DOG + "Dog Bark 3", pitch=0.8),
                    one(C2 + "attack_05", pitch=0.9)],
    "claw_hit": [mix(K + "knifeSlice2", HT + "13"), mix(T + "apple-cut-01", HT + "14"), mix(T + "apple-cut-02", HT + "17")],
    "ignite": [one(G + "spell_fire_07")],
    "frozen": [one("x/magic/icespells/ice", pitch=0.85)],
    "stunned": [mix((IM + "7", {"pitch": 0.7}), (SW + "3", {"pitch": 0.4, "gain": -4}))],
    # ---------------- здобич і нагороди ----------------
    "gold": [one(R + "inventory/coin"), one(R + "inventory/coin3"), one(K + "handleCoins2"), one(G + "item_coins_01"),
             one(G + "item_coins_03")],
    "xp": v(G + "item_gem_", [1, 2, 3]),
    "orb": [mix(S1 + "plop_01", (G + "item_gem_02", {"gain": -10}))],
    "loot_common": [one(K + "dropLeather"), one(G + "item_misc_01"), one(G + "item_misc_02")],
    "loot_rare": [mix(G + "item_gem_04", (K + "handleCoins", {"gain": -6}))],
    "loot_legendary": [mix((S1 + "gong_02", {"pitch": 1.1, "gain": -2}), (G + "item_gem_04", {"pitch": 0.9}), (K + "handleCoins2", {"gain": -4}))],
    "pickup": [one(R + "inventory/cloth"), one(K + "handleSmallLeather"), one(K + "handleSmallLeather2")],
    # ---------------- інвентар ----------------
    "equip_sword": [one(R + "battle/sword-unsheathe"), one(R + "battle/sword-unsheathe2"), one(R + "battle/sword-unsheathe4"),
                    one(K + "drawKnife2")],
    "equip_dagger": [one(A + "knife-unsheathe-02"), one(A + "knife-unsheathe-04"), one(A + "seax-unsheathe-01"),
                     one(A + "seax-unsheathe-03")],
    "equip_axe": [mix(A + "sheath-squeeze-01", R + "inventory/metal-small1"), mix(A + "seax-sheathe-03", R + "inventory/metal-small3")],
    "equip_bow": [seq(A + "arrow-return-to-quiver-02", A + "quiver-leather-squeeze-02", gap=0.0)],
    "equip_staff": [mix(G + "item_wood_01", (SW + "9", {"pitch": 0.5, "gain": -8})), mix(G + "item_wood_03", (SW + "7", {"pitch": 0.5, "gain": -8}))],
    "equip_gun": [seq(K + "metalLatch", K + "metalClick", gap=0.08)],
    "equip_plate": [mix(R + "inventory/chainmail1", A + "belt-buckle-01"), mix(R + "inventory/chainmail2", A + "belt-buckle-04"),
                    mix(R + "inventory/armor-light", MW + "metal_sheet_04")],
    "equip_leather": [mix(K + "clothBelt", A + "belt-buckle-03"), mix(K + "clothBelt2", A + "belt-buckle-05"), one(A + "sheath-unbuckle-02")],
    "equip_cloth": [one(R + "inventory/cloth"), one(R + "inventory/cloth-heavy"), one(K + "cloth2"), one(K + "cloth4")],
    "equip_jewel": [mix(R + "inventory/beads", G + "item_gem_01"), mix(R + "inventory/metal-small2", G + "item_gem_03")],
    "unequip": [one(K + "cloth3"), one(K + "beltHandle2")],
    "sell": [one(K + "handleCoins"), one(R + "inventory/coin2")],
    "buy": [mix(K + "handleCoins2", R + "inventory/coin3")],
    "forge": [one(PR + "forger_0")],
    "forge_done": [mix((MW + "metal_slam_01", {"gain": -3}), (S2 + "air_03", {"pitch": 0.9, "lp": 8000, "gain": -6}))],
    "talent_learn": [mix((S1 + "gong_02", {"pitch": 0.85, "cut": (0, 1.4)}), (K + "bookFlip2", {"gain": -2}))],
    "talent_reset": [seq(K + "bookFlip1", K + "bookFlip3", R + "inventory/cloth", gap=0.0)],
    "meta_upgrade": [mix((MW + "metal_hit_02", {"pitch": 0.9}), R + "inventory/coin")],
    "rage_ready": [mix((HT + "15", {"pitch": 0.7}), (S2 + "air_02", {"cut": (0, 0.5), "rev": True, "pitch": 0.5, "lp": 2000, "gain": -3}))],
    "upgrade_pick": [mix(K + "bookPlace1", (G + "item_gem_02", {"gain": -4}))],
    "quest_accept": [seq(K + "bookOpen", K + "bookFlip1", gap=0.02)],
    "quest_complete": [one(JG + "gmae")],
    "quest_step": [mix(K + "bookPlace2", (K + "metalClick", {"gain": -8}))],
    "dialog": [one(K + "bookFlip2"), one(K + "bookOpen"), one(K + "bookPlace3")],
    # ---------------- інтерфейс ----------------
    "ui_click": [one(MW + "wood_hit_04", pitch=1.5, cut=(0, 0.08), lp=6000), one(MW + "wood_hit_02", pitch=1.6, cut=(0, 0.08), lp=6000)],
    "ui_open": [one(U + "open_001"), one(U + "maximize_003")],
    "ui_close": [one(U + "close_001"), one(U + "minimize_003")],
    "ui_toggle": [one(K + "metalClick", cut=(0, 0.14))],
    "ui_error": [seq((MW + "wood_hit_03", {"pitch": 0.8, "cut": (0, 0.12), "fade": (0.0, 0.05)}), (MW + "wood_hit_03", {"pitch": 0.7, "cut": (0, 0.14), "fade": (0.0, 0.06)}), gap=0.03)],
    "ui_confirm": [mix((K + "metalClick", {"gain": -2}), (K + "bookPlace1", {"gain": -6}))],
    # ---------------- світ і данж ----------------
    "chest_open": [mix(PR + "open chest_0", (K + "handleCoins", {"gain": -6}))],
    "gate_close": [seq((PR + "iron_door_0", {}), ("x/props/winch/winch - Marker 2", {"cut": (0, 1.45), "gain": -5}), gap=0.0)],
    "gate_open": [mix(PR + "stone_door", ("x/props/winch/winch - Region #1", {"gain": -6}))],
    "portal": [mix((S2 + "air_01", {"pitch": 0.5, "lp": 3000, "fade": (0.2, 0.5)}), (BM, {"cut": (0, 1.0), "pitch": 1.5, "gain": -10})),
               seq((S2 + "air_02", {"cut": (0, 0.5), "rev": True, "pitch": 0.7, "lp": 4000}), (BM, {"cut": (0, 0.9), "pitch": 1.3, "gain": -8}), gap=0.0)],
    "teleport": [seq((S2 + "air_02", {"cut": (0, 0.45), "rev": True, "lp": 5000}), (IM + "2", {"pitch": 0.8}), gap=0.0)],
    "shrine": [mix((S1 + "gong_01", {"pitch": 0.9, "gain": -3}), (S2 + "air_01", {"cut": (0, 1.6), "pitch": 0.45, "lp": 2500, "fade": (0.3, 0.6)}))],
    "spikes": [mix(MW + "metal_slam_01", K + "knifeSlice")],
    "barrel": [mix(BG + "bang_06", MW + "wood_breaking_01"), mix(BG + "bang_02", MW + "wood_breaking_02")],
    "wood_break": v(MW + "wood_breaking_", [1, 2]),
    "explosion": [one(BG + "bang_01"), one(BG + "bang_03"), one(BG + "bang_05"), mix(BG + "cannon_01", (BM, {"cut": (0, 1.6), "gain": -4}))],
    "slam": [mix(S1 + "slam_07", G + "stones_01"), mix(S1 + "slam_02", G + "stones_03"), mix(HT + "21", G + "stones_02")],
    "stone_break": [one(G + "stones_03"), one(S2 + "stones_01"), mix(G + "stones_01", MW + "misc_03")],
    "ice_shatter": [mix(S1 + "glass_04", "x/magic/icespells/ice"), one(S1 + "glass_05")],
    "fire_burst": v(G + "spell_fire_", [1, 2, 3, 4]),
    "lightning_strike": [one(EL + "deathboom", cut=(0.25, 1.6)), mix(EL + "groundhit", (S2 + "thunder_01", {"cut": (0, 1.4), "gain": -3}))],
    "sizzle": [one(WT + "bubble_01"), one(WT + "bubble_02"), one(WT + "bubble_03")],
    "anvil": [one(PR + "forger_0"), one(MW + "metal_hit_02", pitch=0.8)],
    # ---------------- вороги: загальне ----------------
    "enemy_swing": raw(SW, [2, 9, 13], pitch=0.7),
    "enemy_hit": [one(HT + n(i)) for i in [22, 23, 25, 27, 29]],
    "shot_magic": [one(G + "spell_fire_02", cut=(0, 0.5), pitch=1.1, lp=5000), mix((S2 + "air_03", {"pitch": 0.8}), (SW + "10", {"pitch": 0.7}))],
    "shot_arrow": [one(A + "arrow-feathers-01", pitch=0.9), one(A + "arrow-feathers-02")],
    "shot_spit": v(C1 + "spit_", [1, 2, 3]),
    "shot_fire": [one(G + "spell_fire_06", cut=(0, 0.7)), one(G + "spell_fire_07")],
    "shot_hit": [one(G + "spell_01", pitch=0.85, cut=(0, 0.4)), one(HT + "30"), one(HT + "31")],
    # ---------------- вороги: чари за стихією ----------------
    "ab_fire": v(G + "spell_fire_", [2, 3, 5]),
    "ab_ice": [one(MAG + "freeze", pitch=0.85), one("x/magic/icespells/coldsnap", cut=(0, 1.6))],
    "ab_dark": [mix((R + "NPC/shade/shade5", {"pitch": 0.75}), (BM, {"cut": (0, 1.4), "pitch": 0.6, "gain": -8})),
                mix((R + "NPC/shade/shade9", {"pitch": 0.8}), (S2 + "air_01", {"cut": (0, 1.4), "pitch": 0.35, "lp": 1500, "gain": -6}))],
    "ab_arcane": [mix((G + "spell_fire_03", {"pitch": 0.7, "cut": (0, 1.1), "lp": 4000}), (BM, {"cut": (0, 0.9), "pitch": 1.2, "gain": -6})),
                  mix((S2 + "air_01", {"cut": (0, 1.1), "pitch": 0.55, "lp": 3000, "fade": (0.05, 0.4)}), (G + "spell_fire_04", {"pitch": 0.65, "lp": 4000, "gain": -3})),
                  mix((G + "stones_03", {"pitch": 0.7, "lp": 3000}), (S2 + "air_01", {"cut": (0, 1.0), "pitch": 0.5, "lp": 3000, "gain": -3}))],
    "ab_nature": [mix(C2 + "weird_06", (ST + "leaves01", {"pitch": 0.7, "gain": -4})), mix(C2 + "weird_07", WT + "slime_11")],
    "ab_water": v(WT + "splash_", [1, 2, 11]),
    "ab_earth": [mix(G + "stones_03", (BM, {"cut": (0, 1.2), "pitch": 0.8})), mix(S2 + "stones_02", (BM, {"cut": (0, 1.0), "pitch": 0.7}))],
    "ab_metal": [mix(SC + "2", MW + "metal_hit_03"), mix(SC + "7", MW + "metal_slam_01")],
    "ab_whoosh": [mix((T + "tube-plastic-whoosh-01", {"pitch": 0.65}), (SW + "9", {"pitch": 0.6})),
                  mix((T + "tin-whistle-whoosh-02", {"pitch": 0.6}), (SW + "13", {"pitch": 0.6}))],
    "ab_howl": [one("dl/beasts/wolf_monster_6", pitch=0.85), one(C1 + "howl", pitch=0.8)],
    "ab_horn": [one(S1 + "gong_01"), one(S1 + "gong_02")],
    "ab_coins": [one(T + "coins-shake-01"), mix(K + "handleCoins", G + "item_coins_04")],
    "ab_summon": [mix((BM, {"cut": (0, 1.2)}), (G + "stones_03", {"pitch": 0.7, "gain": -4}), (R + "NPC/shade/shade2", {"pitch": 0.6, "gain": -6}))],
    "ab_electric": [one(T + "paralyzer-discharge-02"), one(EL + "groundhit", pitch=0.85)],
    "ab_holy": [mix((S2 + "air_03", {"pitch": 0.55, "lp": 5000}), (SW + "3", {"pitch": 0.45, "gain": -2}), (IM + "1", {"gain": -9})),
                mix((S2 + "air_02", {"cut": (0, 0.6), "pitch": 0.7, "lp": 5000, "fade": (0.02, 0.25)}), (IM + "3", {"pitch": 0.8, "gain": -9}))],
    "ab_smoke": v(S2 + "air_", [1, 2, 3]),
    "ab_chain": [one(G + "chain_01"), one(G + "chain_03"), mix(G + "chain_02", ("x/props/winch/winch - Marker #6", {"cut": (0, 0.8), "gain": -6}))],
    "fuse": [one(G + "spell_fire_07", pitch=1.4)],
    # ---------------- боси ----------------
    "boss_roar": [one("dl/roar/monster_roar", cut=(0.1, 3.2)), one("dl/troll/troll-roars_0", cut=(1.85, 3.0), pitch=0.85),
                  one("dl/troll/troll-roars_0", cut=(7.05, 8.75), pitch=0.85)],
    "boss_phase": [mix(C2 + "roar_05", ("dl/troll/troll-roars_0", {"cut": (3.6, 4.7), "pitch": 0.8}))],
    "boss_death": [mix(("dl/roar/monster_roar", {"cut": (0.1, 3.5), "pitch": 0.72}), (BM, {"cut": (0, 2.5), "gain": -4}))],
    "boss_intro": [mix(S1 + "gong_01", ("dl/roar/monster_roar", {"cut": (0.1, 2.8), "gain": -3}))],
    "boss_step": [one(C2 + "stomp_01", pitch=0.7), one(S1 + "slam_05", pitch=0.7)],
    # ---------------- кроки ----------------
    "step_grass": [mix((ST + "leaves01", {"gain": -4}), SF + "SandL1"), mix((ST + "leaves02", {"gain": -4}), SF + "SandR1"),
                   mix((ST + "leaves01", {"gain": -6, "pitch": 1.1}), SF + "SandL2"), mix((ST + "leaves02", {"gain": -6, "pitch": 0.9}), SF + "SandR2")],
    "step_sand": [one(SF + s) for s in ["SandL1", "SandR1", "SandL2", "SandR2", "SandL3", "SandR3"]],
    "step_dirt": [one(K + "footstep00"), one(K + "footstep01"), one(K + "footstep02"), one(K + "footstep03"),
                  one(T + "soil-steps-01", cut=(0.14, 0.38)), one(T + "soil-steps-01", cut=(0.78, 1.0))],
    "step_stone": [one(SF + s) for s in ["StoneL1", "StoneR1", "StoneL2", "StoneR2", "StoneL3", "StoneR3"]],
    "step_cobble": [one(SF + "StoneL1", pitch=1.12), one(SF + "StoneR2", pitch=1.12), one(ST + "stone01"), one(K + "footstep05"),
                    one(K + "footstep06"), one(K + "footstep07")],
    "step_wood": v(S2 + "footstep_wood_", [1, 2, 3, 4]) + [one(ST + "wood01"), one(ST + "wood02")],
    "step_snow": [one(SN + "_" + n(i)) for i in [1, 3, 5, 7, 9, 11, 13, 15]],
    "step_wet": v(S2 + "footstep_wet_", [1, 2, 3]) + [one(MD + "06"), one(MD + "10"), one(MD + "11")],
    "step_gravel": [one(ST + "gravel", cut=(0, 0.35)), one(ST + "gravel", cut=(0.33, 0.7))],
    "step_armor": [one(A + "belt-buckle-01"), one(A + "belt-buckle-04"), one(R + "inventory/metal-small2", cut=(0, 0.2))],
    "step_bear": [one(C2 + "stomp_01", pitch=0.9), one(S1 + "slam_04", pitch=0.8)],
    "step_paw": [one(K + "footstep09"), one(K + "footstep08")],
}

# ---------------- голоси ворогів: сім'я -> гук (aggro), удар (attack), біль (hurt), смерть (die) ----------------
def bones(*idx, gap=0.02, pitch=1.0):
    return seq(*[(BONES + str(i), {"pitch": pitch}) for i in idx], gap=gap)


SH = R + "NPC/shade/shade"
GI = R + "NPC/giant/giant"
OG = R + "NPC/ogre/ogre"
MN = R + "NPC/gutteral beast/mnstr"

VOICES = {
    "wolf": {"aggro": [one("dl/beasts/wolf_monster_6"), one(C1 + "howl"), one(DOG + "Dog Bark", pitch=0.75)],
             "attack": [one(DOG + "Dog Bark 1", pitch=0.8), one(DOG + "Dog Bark 2", pitch=0.78), one(DOG + "Dog Bark 3", pitch=0.82)],
             "hurt": [one(C1 + "hurt_02", pitch=1.1), one(C1 + "hurt_04", pitch=1.1)],
             "die": [one(DOG + "Sad Dog 1", cut=(0, 1.3), pitch=0.9)]},
    "fox": {"aggro": [one(DOG + "Dog Bark", pitch=1.45)], "attack": [one(DOG + "Dog Bark 1", pitch=1.5), one(DOG + "Dog Bark 3", pitch=1.45)],
            "hurt": [one(C1 + "hurt_04", pitch=1.5)], "die": [one(DOG + "Sad Dog 1", cut=(0, 0.9), pitch=1.4)]},
    "boar": {"aggro": [one("dl/beasts/boar_0")], "attack": [one("dl/beasts/boar_0", pitch=1.2), one(C1 + "grunt_01", pitch=0.8)],
             "hurt": [one(C1 + "grunt_02", pitch=0.85), one(C1 + "grunt_03", pitch=0.8)], "die": [one("dl/beasts/boar_0", pitch=0.65)]},
    "crow": {"aggro": [one("dl/beasts/crow_caw")], "attack": [one("dl/beasts/crow_caw", pitch=1.25)],
             "hurt": [one("dl/beasts/crow_caw", pitch=1.5, cut=(0, 0.3))], "die": [one("dl/beasts/crow_caw", pitch=0.75)]},
    "insect": {"aggro": v(C1 + "bug_", [1, 2]), "attack": v(C2 + "bug_", [6, 9]), "hurt": v(C2 + "bug_", [10, 11]), "die": v(C2 + "bug_", [5])},
    "slime": {"aggro": v(C2 + "slime_", [5, 8]), "attack": v(WT + "slime_", [6, 7]), "hurt": v(WT + "slime_", [8, 12]),
              "die": [mix(C2 + "slime_07", WT + "slime_13"), mix(C2 + "slime_06", WT + "slime_15")]},
    "mushroom": {"aggro": v(C2 + "weird_", [8, 9]), "attack": v(C1 + "weird_", [3, 4]), "hurt": v(C2 + "misc_", [12, 15]),
                 "die": [one(C1 + "weird_05", pitch=0.8)]},
    "frog": {"aggro": v(C1 + "burble_", [1, 2]), "attack": [one(C1 + "burp_01", pitch=1.25)], "hurt": [one(C1 + "burp_02", pitch=1.4)],
             "die": [one(C1 + "burble_02", pitch=0.7)]},
    "crab": {"aggro": v(C2 + "bug_", [7, 8], pitch=0.7), "attack": [one(MW + "wood_hit_01", pitch=1.4)], "hurt": v(C2 + "bug_", [12, 13], pitch=0.7),
             "die": [one(C2 + "bug_05", pitch=0.6)]},
    "plant": {"aggro": [mix(C2 + "weird_06", MW + "wood_squeak_01")], "attack": [one(MW + "wood_squeak_02", pitch=0.8)],
              "hurt": v(MW + "wood_cracking_", [1, 2], pitch=0.85), "die": [mix(MW + "wood_breaking_02", (C2 + "weird_07", {"pitch": 0.7}))]},
    "skeleton": {"aggro": [one("dl/skeleton/skeleton2sfx_0"), bones(0, 2, 5, 7, 1, gap=0.03)],
                 "attack": [bones(4, 8, 3), bones(1, 6, 9)], "hurt": [bones(2, 0), bones(5, 7), bones(9, 3)],
                 "die": [bones(0, 4, 2, 6, 8, 1, 3, 5, gap=0.035)]},
    "ghost": {"aggro": [one(SH + "3"), one(SH + "8")], "attack": [one(SH + "4"), one(SH + "5")], "hurt": [one(SH + "14", pitch=1.3)],
              "die": [one(SH + "12", pitch=0.85), one("x/ghost/qubodup-GhostMoans/qubodup-GhostMoans/wav/qubodup-GhostMoan05")]},
    "orc": {"aggro": [one(OG + "1"), one(OG + "2")], "attack": [one(C1 + "grunt_04", pitch=0.8), one(C1 + "grunt_05", pitch=0.8)],
            "hurt": [one(OG + "3"), one(OG + "5")], "die": [one(OG + "4", pitch=0.8), one(C2 + "die_01", pitch=0.75)]},
    "giant": {"aggro": [one(GI + "1", pitch=0.85), one("dl/troll/troll-roars_0", cut=(5.3, 6.4), pitch=0.9)],
              "attack": [one(GI + "3", pitch=0.85), one(GI + "4", pitch=0.85)], "hurt": [one(GI + "5", pitch=0.9)],
              "die": [one(GI + "2", pitch=0.65)]},
    "golem": {"aggro": [mix((C1 + "troll_01", {"pitch": 0.55}), G + "stones_01")], "attack": [mix((C1 + "troll_02", {"pitch": 0.6}), S2 + "stones_01")],
              "hurt": [one(S2 + "stones_02", pitch=0.8), one(S2 + "stones_03", pitch=0.8)],
              "die": [mix(G + "stones_03", (BM, {"cut": (0, 1.3), "pitch": 0.8}), (C1 + "troll_03", {"pitch": 0.5}))]},
    "demon": {"aggro": [one(MN + "6", pitch=0.85), one(MN + "14", pitch=0.85)], "attack": [one(MN + "1"), one(MN + "4"), one(MN + "8")],
              "hurt": [one(MN + "2"), one(MN + "15")], "die": [one(C2 + "die_04", pitch=0.7)]},
    "imp": {"aggro": v(C2 + "monster_", [9, 11], pitch=1.25), "attack": raw(M2, [3, 7], pitch=1.3), "hurt": raw(M2, [8, 10], pitch=1.35),
            "die": [one(C2 + "die_01", pitch=1.35)]},
    "human": {"aggro": [one(EXE + "8"), one(EXE + "10")], "attack": [one(EXE + "3", pitch=0.92), one(EXE + "7", pitch=0.9)],
              "hurt": [one(DP, cut=(6.9, 7.4)), one(DP, cut=(38.8, 39.5)), one(EXE + "4")],
              "die": [one(DP, cut=(23.9, 25.7)), one(DP, cut=(47.4, 49.1)), one(EXE + "6")]},
    "gnome": {"aggro": [one(EXE + "8", pitch=1.4), one(EXE + "10", pitch=1.4)], "attack": [one(EXE + "3", pitch=1.4), one(EXE + "7", pitch=1.4)],
              "hurt": [one(DP, cut=(6.9, 7.4), pitch=1.45), one(EXE + "4", pitch=1.45)], "die": [one(DP, cut=(23.9, 25.7), pitch=1.35)]},
    "witch": {"aggro": [one(FH, cut=(0.3, 1.2))], "attack": [one(FH, cut=(3.7, 4.1)), one(FH, cut=(2.1, 2.7))],
              "hurt": [one(FH, cut=(7.3, 8.1)), one(FH, cut=(11.7, 12.6))], "die": [one(FD + "HIgh dying noise")]},
    "dragon": {"aggro": [one(C2 + "roar_05", pitch=0.8), one(C2 + "roar_04", pitch=0.75)], "attack": raw(M3 + "Monster-", [1, 2], pitch=0.75),
               "hurt": raw(M3 + "Monster-", [3, 8], pitch=0.8), "die": [one("dl/roar/monster_roar", cut=(0.1, 3.0), pitch=0.8)]},
    "construct": {"aggro": [mix(S2 + "metal_01", (G + "stones_02", {"pitch": 0.6}))], "attack": [one(S2 + "metal_02", pitch=0.8)],
                  "hurt": v(S2 + "metal_", [3, 4], pitch=0.85), "die": [mix(G + "stones_01", S1 + "metal_04")]},
    "mimic": {"aggro": [mix(MW + "wood_squeak_01", (C1 + "monster_02", {}))], "attack": [one(MW + "wood_slam_01"), one(MW + "wood_slam_02")],
              "hurt": v(MW + "wood_hit_", [8]), "die": [mix(MW + "wood_breaking_01", (C1 + "monster_04", {"pitch": 0.8}))]},
    "worm": {"aggro": [one(C1 + "monster_05", pitch=0.7)], "attack": v(C2 + "slime_", [1, 2], pitch=0.75), "hurt": v(C2 + "slime_", [3, 4], pitch=0.8),
             "die": [one(C2 + "monster_19", pitch=0.75)]},
    "beast": {"aggro": raw(M1, [1, 6]), "attack": raw(M1, [2, 5, 9]), "hurt": raw(M1, [3, 4]), "die": raw(M1, [8], pitch=0.8)},
}
for family, kinds in VOICES.items():
    for kind, variants in kinds.items():
        EVENTS["voice_%s_%s" % (family, kind)] = variants

AMBIENT = {
    "amb_forest": ("dl/ambient/Forest_Ambience", {}),
    "amb_cave": ("dl/ambient/dark_cavern_ambient_001", {"cut": (0, 60)}),
    "amb_wind": ("dl/ambient/wind woosh loop", {}),
    "amb_water": (WT + "loop_water_02", {}),
    "amb_lava": (WT + "loop_bubbles_02", {"pitch": 0.7}),
}
BIRDS = [("x/ambient/forest_birds/Forest Birds/Forest Birds %d" % i, {}) for i in range(1, 11)]
EVENTS["birds"] = [one(p) for p, _ in BIRDS]

MUSIC = {
    "town_1": "dl/music/The_Old_Tower_Inn",
    "town_2": "dl/music/Loop_Market_Day_0",
    "forest": "dl/music/beautiful_forest_16bit_44.1khz_1",
    "dungeon": "dl/music/dungeon002_0",
    "boss_1": "dl/music/Juhani Junkala - Epic Boss Battle [Seamlessly Looping]",
    "boss_2": "dl/music/CleytonRX - Battle RPG Theme_1",
    "swamp": "dl_voices2/swamp_in_game",
    "ice": "dl_voices2/theme-loop",
    "battle_a": "dl_voices2/battleThemeA",
    "battle_b": "dl_voices2/battleThemeB",
}

# ---------------------------------------------------------------------------

_cache = {}


def resolve(rel):
    full = os.path.join(SRC, rel)
    if os.path.isfile(full):
        return full
    folder, name = os.path.split(full)
    hits = sorted(glob.glob(os.path.join(glob.escape(folder), glob.escape(name) + ".*")))
    hits = [h for h in hits if not os.path.basename(h).startswith("._")]
    if not hits:
        raise FileNotFoundError(rel)
    return hits[0]


def load(rel, channels=1):
    key = (rel, channels)
    if key not in _cache:
        snd = aud.Sound.file(resolve(rel)).rechannel(channels).resample(RATE, 2)
        _cache[key] = np.array(snd.data(), dtype=np.float64)
    data = _cache[key]
    return data[:, 0].copy() if channels == 1 else data.copy()


def part(rel, kw):
    x = load(rel)
    if "cut" in kw:
        a, b = kw["cut"]
        x = x[int(a * RATE):int(b * RATE)]
    p = kw.get("pitch", 1.0)
    if p != 1.0:
        x = np.interp(np.arange(0, len(x) - 1, p), np.arange(len(x)), x)
    x = trim(x)
    if kw.get("rev"):
        x = x[::-1].copy()
    if "lp" in kw:
        # м'який зріз високих, щоб шипіння не різало вухо
        spec = np.fft.rfft(x)
        spec *= 1.0 / (1.0 + (np.fft.rfftfreq(len(x), 1.0 / RATE) / kw["lp"]) ** 4)
        x = np.fft.irfft(spec, len(x))
    if "fade" in kw:
        a, b = (min(int(t * RATE), len(x)) for t in kw["fade"])
        x[:a] *= np.linspace(0, 1, a)
        x[len(x) - b:] *= np.linspace(1, 0, b)
    x = x / (np.max(np.abs(x)) or 1.0)
    x = x * 10 ** (kw.get("gain", 0.0) / 20)
    if kw.get("delay"):
        x = np.concatenate([np.zeros(int(kw["delay"] * RATE)), x])
    return x


def trim(x, floor_db=-46):
    if not len(x):
        return x
    level = np.abs(x)
    limit = level.max() * 10 ** (floor_db / 20)
    loud = np.nonzero(level > limit)[0]
    if not len(loud):
        return x
    return x[max(loud[0] - 64, 0):loud[-1] + 256]


def render(variant):
    parts = [part(p, kw) for p, kw in variant["parts"]]
    if variant["mode"] == "mix":
        size = max(len(p) for p in parts)
        out = np.zeros(size)
        for p in parts:
            out[:len(p)] += p
    elif variant["mode"] == "seq":
        gap = np.zeros(int(variant["gap"] * RATE))
        chain = []
        for i, p in enumerate(parts):
            chain += ([gap] if i else []) + [p]
        out = np.concatenate(chain)
    else:
        out = parts[0]
    return out


def level(x, target_db=-17.0, peak_db=-1.0):
    """Вирівнює гучність за найгучнішими 50 мс, не даючи піку обрізатись."""
    w = int(RATE * 0.05)
    if len(x) > w:
        n_w = len(x) // w
        loud = np.sqrt(np.max(np.mean(x[:n_w * w].reshape(n_w, w) ** 2, axis=1)))
    else:
        loud = np.sqrt(np.mean(x ** 2))
    gain = 10 ** (target_db / 20) / max(loud, 1e-6)
    peak = np.max(np.abs(x)) * gain
    limit = 10 ** (peak_db / 20)
    if peak > limit:
        gain *= limit / peak
    return x * gain


def finish(x, max_len, fade_in=0.002, fade_out=0.02):
    x = x[:int(max_len * RATE)]
    a, b = min(int(fade_in * RATE), len(x)), min(int(max(fade_out, len(x) / RATE * 0.08) * RATE), len(x))
    x[:a] *= np.linspace(0, 1, a)
    x[len(x) - b:] *= np.linspace(1, 0, b)
    return x


def save_wav(path, x):
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())


def save_ogg(path, data, bitrate):
    buf = aud.Sound.buffer(np.ascontiguousarray(data, dtype=np.float32), RATE)
    channels = aud.CHANNELS_MONO if data.shape[1] == 1 else aud.CHANNELS_STEREO
    buf.write(path, RATE, channels, aud.FORMAT_S16, aud.CONTAINER_OGG, aud.CODEC_VORBIS, bitrate, 4096)


for sub in ("sfx", "amb", "music"):
    os.makedirs(os.path.join(OUT, sub), exist_ok=True)

LONG = {"level_up": 4.0, "quest_complete": 3.0, "boss_roar": 3.2, "boss_death": 3.6, "boss_intro": 3.2, "forge": 2.5,
        "chest_open": 2.6, "explosion": 2.2, "slam": 1.6, "shrine": 2.2, "gate_close": 2.4, "gate_open": 2.2,
        "lightning_strike": 1.6, "fire_burst": 1.8, "death_male": 2.0, "death_female": 2.0}
manifest = {}
errors = []
total = 0
for event, variants in sorted(EVENTS.items()):
    files = []
    for i, variant in enumerate(variants):
        try:
            x = render(variant)
            long_voice = event.startswith("voice_") and event.endswith(("_die", "_aggro"))
            x = finish(level(x), LONG.get(event, 2.0 if long_voice else 1.5))
            name = "%s_%d.wav" % (event, i + 1)
            save_wav(os.path.join(OUT, "sfx", name), x)
            files.append(name)
            total += len(x) * 2
        except Exception as e:
            errors.append("%s[%d]: %r" % (event, i, e))
    manifest[event] = files

for name, (rel, kw) in AMBIENT.items():
    try:
        x = load(rel)
        if "cut" in kw:
            a, b = kw["cut"]
            x = x[int(a * RATE):int(b * RATE)]
        if kw.get("pitch", 1.0) != 1.0:
            x = np.interp(np.arange(0, len(x) - 1, kw["pitch"]), np.arange(len(x)), x)
        # Безшовна петля: хвіст перетікає в початок.
        n_x = min(int(RATE * 0.8), len(x) // 4)
        ramp = np.linspace(0, 1, n_x)
        head = x[:n_x] * ramp + x[-n_x:] * (1 - ramp)
        x = np.concatenate([head, x[n_x:-n_x]])
        x = level(x, -22.0)
        save_ogg(os.path.join(OUT, "amb", name + ".ogg"), x[:, None], 80000)
    except Exception as e:
        errors.append("%s: %r" % (name, e))

for name, rel in MUSIC.items():
    try:
        data = load(rel, 2)
        peak = np.max(np.abs(data)) or 1.0
        rms = np.sqrt(np.mean(data ** 2))
        gain = min(10 ** (-18 / 20) / max(rms, 1e-6), 0.97 / peak)
        save_ogg(os.path.join(OUT, "music", name + ".ogg"), data * gain, 112000)
        _cache.pop((rel, 2), None)
    except Exception as e:
        errors.append("%s: %r" % (name, e))

with open(os.path.join(OUT, "manifest.json"), "w", encoding="utf-8") as f:
    json.dump(manifest, f, ensure_ascii=False, indent=1)
with open(os.path.join(OUT, "sound_bank.gd"), "w", encoding="utf-8", newline="\n") as f:
    f.write("extends RefCounted\n\n## Скільки варіантів у кожної події: assets/audio/sfx/<подія>_<n>.wav, n = 1..кількість.\n"
            "## Файл створено скриптом збирання звуків — руками не редагувати.\n\nconst COUNTS := {\n")
    for event in sorted(manifest):
        f.write('\t&"%s": %d,\n' % (event, len(manifest[event])))
    f.write("}\n")
print("ПОДІЙ:", len(manifest), "файлів:", sum(len(v) for v in manifest.values()), "wav МБ:", round(total / 1e6, 1))
print("ПОМИЛКИ:", len(errors))
for e in errors[:40]:
    print("  ", e)
