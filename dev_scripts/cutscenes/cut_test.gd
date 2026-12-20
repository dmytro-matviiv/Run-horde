extends CutBase

## Огляд колайдерів поля (запуск із --debug-collisions).
func run() -> void:
	use_zone("field")
	set_fade(Color(0, 0, 0, 0))
	var f := PrologueWorld.FIELD
	still(f + Vector3(0, 30.0, 34), f + Vector3(0, 0.0, 14), 55.0, 0.0, 0.0)
	await snap("col_start")
	still(f + Vector3(0, 30.0, 6), f + Vector3(0, 0.0, -14), 55.0, 0.0, 0.0)
	await snap("col_mid")
	still(f + Vector3(0, 26.0, -14), f + Vector3(0, 0.0, -32), 50.0, 0.0, 0.0)
	await snap("col_gate")
