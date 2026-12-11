extends Node

## Проба: треки перемикаються, зациклені, а вимкнена музика не вмикається сама.
func _ready() -> void:
	for id: StringName in [&"town", &"forest", &"boss", &"dungeon"]:
		AudioManager.play_music(id)
		var p: AudioStreamPlayer = AudioManager.get("_music_player")
		var s := p.stream as AudioStreamWAV
		print(id, " грає=", p.playing, " довжина=", snappedf(s.get_length(), 0.1), " петля_до=", snappedf(float(s.loop_end) / s.mix_rate, 0.1), " формат=", s.format)
	AudioManager.set_music_enabled(false)
	AudioManager.play_music(&"boss")
	print("вимкнено: грає=", AudioManager.get("_music_player").playing, " ", AudioManager.get("_music_next").playing)
	AudioManager.set_music_enabled(true)
	print("увімкнено: ", AudioManager.current_music(), " грає=", AudioManager.get("_music_player").playing)
	get_tree().quit()
