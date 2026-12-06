class_name WorldData
extends Resource

## Висоти відкритого світу «Долина Прихистку» (запікає dev_scripts/world/world_builder.gd).
## Сітка 513×513 вузлів із кроком 1 м; початок координат у центрі світу.
## Висоту рахуємо тією самою розбивкою на трикутники, що й меш землі, тому
## речі, поставлені за цими числами, стоять на землі, а не в ній чи над нею.

const PATH := "res://assets/world/world_data.res"
const SIZE := 512.0
const HALF := 256.0
const GRID := 513

@export var heights := PackedFloat32Array()

static var _shared: WorldData

static func shared() -> WorldData:
	if _shared == null:
		_shared = load(PATH) as WorldData
	return _shared

## Висота землі в точці (x, z).
func height_at(x: float, z: float) -> float:
	var u := clampf(x + HALF, 0.0, SIZE - 0.001)
	var v := clampf(z + HALF, 0.0, SIZE - 0.001)
	var iu := int(u)
	var iv := int(v)
	var fu := u - iu
	var fv := v - iv
	var i := iv * GRID + iu
	var a := heights[i]
	var b := heights[i + 1]
	var c := heights[i + GRID]
	var d := heights[i + GRID + 1]
	# діагональ b–c: два трикутники (a, b, c) і (b, d, c), як у мешів землі
	if fu + fv <= 1.0:
		return a + (b - a) * fu + (c - a) * fv
	return d + (c - d) * (1.0 - fu) + (b - d) * (1.0 - fv)

## Кут нахилу (тангенс) у точці — для розстановки й перевірок.
func slope_at(x: float, z: float) -> float:
	var dx := height_at(x + 1.0, z) - height_at(x - 1.0, z)
	var dz := height_at(x, z + 1.0) - height_at(x, z - 1.0)
	return sqrt(dx * dx + dz * dz) * 0.5
