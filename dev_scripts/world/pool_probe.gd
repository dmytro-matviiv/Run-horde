extends Node

## Перевірка пулу потоків Godot. На ПК (Vulkan/D3D12) завантаження світу зависало назавжди: фонові завантаження —
## «низькопріоритетні» завдання, їх одночасно може бути лише low_priority_thread_ratio від усіх потоків (30% → на 16
## потоках 4). Створення мешів у такому завданні чекає на ще одне низькопріоритетне (групове) завдання; коли всі
## слоти зайняті очікувальниками — завдання, що мало б їх розблокувати, не стартує ніколи.
## Тут 8 низькопріоритетних завдань водночас чекають на групові підзавдання. Налаштування проєкту
## (threading/worker_pool/low_priority_thread_ratio.pc = 1.0) має дати достатньо слотів — інакше буде «ЗАВИСЛО».
## Запуск: godot --headless res://dev_scripts/world/pool_probe.tscn

const OUTER := 8
const LIMIT_SEC := 8.0

var _tasks: Array[int] = []
var _t0 := 0
var _count := 0

func _ready() -> void:
	var threads := int(ProjectSettings.get_setting_with_override("threading/worker_pool/max_threads"))
	if threads < 0:
		threads = OS.get_processor_count()
	var ratio := float(ProjectSettings.get_setting_with_override("threading/worker_pool/low_priority_thread_ratio"))
	var slots := clampi(int(threads * ratio), 1, maxi(threads - 1, 1))
	print("PP: потоків %d, частка низькопріоритетних %.2f, слотів %d" % [threads, ratio, slots])
	if not OS.has_feature("pc"):
		print("PP: не ПК — пропущено")
		get_tree().quit(0)
		return
	# Потрібно хоча б OUTER+1 слотів (або скільки взагалі можливо на слабкому ПК: усі потоки, крім одного).
	var need := mini(OUTER + 1, maxi(threads - 1, 1))
	if slots < need:
		print("PP: НЕБЕЗПЕЧНО: слотів лише %d, а потрібно %d — завантаження світу на ПК може зависнути (threading/worker_pool/low_priority_thread_ratio.pc у project.godot)" % [slots, need])
		get_tree().quit(3)
		return
	_count = mini(OUTER, slots - 1)
	if _count < 1:
		print("PP: на цьому ПК замало потоків для перевірки")
		get_tree().quit(0)
		return
	_t0 = Time.get_ticks_msec()
	for i in _count:
		_tasks.append(WorkerThreadPool.add_task(_outer_job, false, "outer%d" % i))

func _outer_job() -> void:
	OS.delay_msec(300)  # усі зовнішні завдання встигають зайняти слоти до створення підзавдань
	var group := WorkerThreadPool.add_group_task(_element, 8, -1, false, "inner")
	WorkerThreadPool.wait_for_group_task_completion(group)

func _element(_index: int) -> void:
	OS.delay_msec(10)

func _process(_delta: float) -> void:
	if _tasks.is_empty():
		return
	var done := 0
	for id in _tasks:
		if WorkerThreadPool.is_task_completed(id):
			done += 1
	var seconds := (Time.get_ticks_msec() - _t0) / 1000.0
	if done == _tasks.size():
		print("PP: ОК, %d очікувальників пройшли за %.2f с" % [_tasks.size(), seconds])
		get_tree().quit(0)
	elif seconds > LIMIT_SEC:
		print("PP: ЗАВИСЛО, пройшли %d з %d (слотів замало — перевір threading/worker_pool/low_priority_thread_ratio.pc у project.godot)" % [done, _tasks.size()])
		get_tree().quit(2)
