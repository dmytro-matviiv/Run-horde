extends MultiMeshInstance3D

## Рослинність одного виду й рівня спрощення в одному шматку світу. Будівник шматків працює без відеодрайвера,
## де MultiMesh не зберігає перетворень, тому в сцені лежить «сирий» буфер, а сам MultiMesh збирається тут,
## коли шматок входить у дерево. Видимість за відстанню налаштована на самому вузлі (visibility_range_*).

@export var mesh: Mesh
## 12 чисел на екземпляр, як MultiMesh.buffer (рядки матриці 3×4).
@export var transforms := PackedFloat32Array()
## На слабких пристроях показується лише частина екземплярів (їх перемішано при збірці).
@export var scaled_by_quality := false

## Наскільки скорочувати відстані видимості на слабких пристроях (низька, середня, висока якість).
const RANGE_SCALE := [0.7, 0.85, 1.0]

func _ready() -> void:
	if not has_meta(&"range_scaled"):
		set_meta(&"range_scaled", true)
		var k: float = RANGE_SCALE[PerfSettings.quality]
		visibility_range_begin *= k
		visibility_range_end *= k
	var count := transforms.size() / 12
	if mesh == null or count == 0:
		return
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = count
	batch.buffer = transforms
	# колоски — прозорі площини, на слабких телефонах їх теж трохи рідше (але поле не лисе)
	var wheat := mesh.resource_path.get_file().begins_with("crop_wheat")
	if scaled_by_quality or wheat:
		var density: float = PerfSettings.get_value("decor_density")
		if wheat:
			density = maxf(density, 0.6)
		batch.visible_instance_count = clampi(int(round(count * density)), 0, count)
	multimesh = batch
