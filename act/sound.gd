extends Node3D

var sounds := {}
var voices: Array[AudioStreamPlayer3D] = []
var next_voice := 0
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	rng.seed = 705171
	sounds["light"] = make(.079, 91.0, 118.0, 0.37, 8.0)
	sounds["heavy"] = make(.124, 53.0, 61.0, 0.49, 8.0)
	sounds["air"] = make(.151, 150.0, -70.0, 0.72, 15.0)
	sounds["hurt"] = make(.12, 143.0, -80.0, 0.35, 12.0)
	for i in range(5):
		var voice := AudioStreamPlayer3D.new()
		voice.volume_db = -5.0
		voice.unit_size = 8.0
		voice.max_distance = 31.0
		add_child(voice)
		voices.append(voice)

func make(duration: float, pitch: float, slide: float, grit: float, falloff: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	var size := roundi(duration * 22050)
	data.resize(size * 2)
	for i in range(size):
		var t := float(i) / 22050.0
		var p := t / duration
		var window := minf(t * 540.0, 1.0) * exp(-p * falloff)
		var base := sin(TAU * (pitch + slide * p) * t)
		var air := rng.randf_range(-1.0, 1.0) * grit
		var sample := clampf((base * 0.76 + air) * window * 0.8, -1.0, 1.0)
		data.encode_s16(i * 2, roundi(sample * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	stream.data = data
	return stream

func play_effect(id: String, at: Vector3) -> void:
	if voices.is_empty():
		return
	var voice := voices[next_voice]
	next_voice = (next_voice + 1) % voices.size()
	voice.stop()
	voice.stream = sounds[id]
	voice.global_position = at
	voice.play()
