# -*- coding: utf-8 -*-
"""Види рослинності відкритого світу: яка модель, які рівні спрощення (LOD), на якій відстані видно,
який колайдер. Читає gen_veg.py (розстановка) і world_builder (veg_phase.gd) — через veg.json.

lods: список рівнів {leaf, other, end}: leaf — похибка спрощення листя (м), other — решти (кора, камінь),
      end — до якої відстані від камери видно рівень (початок = кінець попереднього). 0.0001 = без спрощення.
collide: none | cyl (стовбур: радіус береться з моделі × k) | hull (опукла оболонка каменя)
shadow: чи кидає тінь (на ПК); scale: випадковий масштаб від..до; sink: заглиблення в землю, м;
tilt: максимальний нахил, градуси; density_scaled: на слабких телефонах показується частина екземплярів."""

N = "haven/nature/"
NEAR_OAK = 34.0
END = 95.0
GREEN_LEAVES = "res://assets/textures/world/leaves_bush_green.png"
FAR_GROUND = 32.0


def oak(model):
    return dict(kind="tree", model=N + model, shadow=True, scale=[0.85, 1.25], sink=0.0, tilt=2.0,
                lods=[dict(leaf=0.0001, other=0.35, end=NEAR_OAK), dict(leaf=0.9, other=3.5, end=END)],
                collide=dict(type="cyl", k=0.62))


def pine(model, near_other=0.5, far_leaf=1.95, far_other=6.6, near_leaf=1.2):
    return dict(kind="tree", model=N + model, shadow=True, scale=[0.8, 1.3], sink=0.0, tilt=2.5, trim_top=0.78,
                lods=[dict(leaf=near_leaf, other=near_other, end=30.0), dict(leaf=far_leaf, other=far_other, end=END)],
                collide=dict(type="cyl", k=0.7))


def dead(model):
    return dict(kind="tree", model=N + model, shadow=True, scale=[0.7, 1.05], sink=0.0, tilt=4.0,
                lods=[dict(leaf=0.0001, other=0.75, end=45.0), dict(leaf=3.0, other=2.8, end=END)],
                collide=dict(type="cyl", k=0.6))


def rock(model, scale=(0.7, 2.0)):
    return dict(kind="rock", model=N + model, shadow=True, scale=list(scale), sink=0.25, tilt=6.0,
                lods=[dict(leaf=0.0001, other=0.0001, end=45.0), dict(leaf=1.3, other=1.3, end=END)],
                collide=dict(type="hull"))


def ground(model, scale=(0.8, 1.35), end=FAR_GROUND, err=0.0001, shadow=False):
    return dict(kind="ground", model=N + model, shadow=shadow, scale=list(scale), sink=0.03, tilt=8.0,
                lods=[dict(leaf=err, other=err, end=end)], collide=dict(type="none"), density_scaled=True)


SPECIES = {
    # дерева
    "oak4": oak("CommonTree_4"),
    "oak5": oak("CommonTree_5"),
    "oak3": oak("CommonTree_3"),
    "oak2": oak("CommonTree_2"),
    "pine5": pine("Pine_5"),
    "pine4": pine("Pine_4", near_other=1.0, far_leaf=2.3, far_other=9.4),
    "pine2": pine("Pine_2", near_leaf=1.3, near_other=0.55, far_leaf=1.9, far_other=6.6),
    "pine1": pine("Pine_1", near_other=0.5, far_leaf=1.9, far_other=3.9),
    "dead1": dead("DeadTree_1"),
    "dead3": dead("DeadTree_3"),
    "dead2": dead("DeadTree_2"),
    "twist2": dict(kind="tree", model=N + "TwistedTree_2", shadow=True, scale=[0.5, 0.8], sink=0.0, tilt=3.0,
                   lods=[dict(leaf=0.9, other=0.4, end=42.0), dict(leaf=1.5, other=3.0, end=END)],
                   collide=dict(type="cyl", k=0.5)),
    "twist3": dict(kind="tree", model=N + "TwistedTree_3", shadow=True, scale=[0.5, 0.8], sink=0.0, tilt=3.0,
                   lods=[dict(leaf=0.9, other=0.4, end=42.0), dict(leaf=1.5, other=3.0, end=END)],
                   collide=dict(type="cyl", k=0.5)),
    # каміння
    "rock1": rock("Rock_Medium_1"),
    "rock2": rock("Rock_Medium_2"),
    "rock3": rock("Rock_Medium_3"),
    # кущі (важкі — тільки близько)
    "bush": dict(kind="bush", model=N + "Bush_Common", shadow=False, scale=[0.8, 1.4], sink=0.05, tilt=3.0,
                 retexture=GREEN_LEAVES, lods=[dict(leaf=0.32, other=0.32, end=36.0)], collide=dict(type="none"), density_scaled=True),
    "bushf": dict(kind="bush", model=N + "Bush_Common_Flowers", shadow=False, scale=[0.8, 1.3], sink=0.05, tilt=3.0,
                  retexture=GREEN_LEAVES, lods=[dict(leaf=0.32, other=0.32, end=36.0)], collide=dict(type="none"), density_scaled=True),
    "bushr": dict(kind="bush", model=N + "Bush_Common", shadow=False, scale=[0.8, 1.2], sink=0.05, tilt=3.0,
                  lods=[dict(leaf=0.32, other=0.32, end=36.0)], collide=dict(type="none"), density_scaled=True),
    # земне покриття
    "grass_t": ground("Grass_Common_Tall", err=0.04),
    "grass_w": ground("Grass_Wispy_Tall", err=0.46),
    "flower3": ground("Flower_3_Group", scale=(0.8, 1.2), err=0.42),
    "flower4": ground("Flower_4_Group", scale=(0.8, 1.2), err=0.55),
    "fern": ground("Fern_1", scale=(0.9, 1.5), err=0.66),
    "plant1": ground("Plant_1", scale=(1.0, 1.6)),
    "clover": ground("Clover_1", scale=(0.9, 1.4)),
    "mush": ground("Mushroom_Common", scale=(1.0, 1.8), err=0.12),
}


def crop(model, end, far_model="", near=24.0, scale=(0.9, 1.15), tilt=2.0, sink=0.02, look="poi"):
    """Культури на полях: рядками (gen_veg.crops), без колайдерів; look="poi" — атлас власних моделей."""
    lods = [dict(leaf=0.0001, other=0.0001, end=near if far_model else end)]
    if far_model:
        lods.append(dict(leaf=0.0001, other=0.0001, end=end, model=far_model))
    return dict(kind="crop", model=model, shadow=False, scale=list(scale), sink=sink, tilt=tilt, look=look,
                lods=lods, collide=dict(type="none"))


SPECIES.update({
    "crop_wheat": crop("wheat", 48.0, scale=(0.85, 1.12), tilt=5.0, look=""),
    "crop_cabbage": crop("haven/poi/cabbage.glb", 55.0, far_model="haven/poi/cabbage_far.glb", scale=(0.9, 1.2)),
    "crop_pumpkin": crop("haven/poi/pumpkin.glb", 55.0, far_model="haven/poi/pumpkin_far.glb", scale=(0.8, 1.15)),
    "crop_furrow": crop("haven/poi/furrow.glb", 55.0, scale=(1.0, 1.0), tilt=0.0, sink=0.0),
})
