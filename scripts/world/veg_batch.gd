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
## Трава й квіти набору завеликі проти героя: зменшуємо під час збірки (дрібні не стають меншими за 0.45).
const SHRINK := {"grass_t": 0.6, "grass_w": 0.6, "flower3": 0.55, "flower4": 0.55, "plant1": 0.6, "fern": 0.7, "clover": 0.8}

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
	var species := mesh.resource_path.get_file().get_basename()
	species = species.substr(0, species.rfind("_l"))
	batch.buffer = _shrunk(float(SHRINK[species])) if SHRINK.has(species) else transforms
	# колоски — прозорі площини, на слабких телефонах їх теж трохи рідше (але поле не лисе)
	var wheat := mesh.resource_path.get_file().begins_with("crop_wheat")
	if scaled_by_quality or wheat:
		var density: float = PerfSettings.get_value("decor_density")
		if wheat:
			density = maxf(density, 0.6)
		batch.visible_instance_count = clampi(int(round(count * density)), 0, count)
	multimesh = batch

func _shrunk(k: float) -> PackedFloat32Array:
	var data := transforms.duplicate()
	for i in range(0, data.size(), 12):
		var size := Vector3(data[i], data[i + 4], data[i + 8]).length()
		var f := maxf(size * k, minf(size, 0.45)) / maxf(size, 0.001)
		for j: int in [0, 1, 2, 4, 5, 6, 8, 9, 10]:
			data[i + j] *= f
	return data
