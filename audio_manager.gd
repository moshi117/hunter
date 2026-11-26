extends Node3D

const MUSIC_FADE_SECONDS := 0.8
const DODGE_HOLD := 0.24
const DODGE_RELEASE := 0.40
const AUDIO_PATH := "res://art/audio/"
const MUSIC := {
	"menu": "menu_theme",
	"day": "district_day",
	"evening": "district_evening",
	"night": "district_night",
	"battle": "combat_drive",
}
const SCENE_MUSIC := {
	"res://shell.tscn": "menu",
	"res://character_viewer.tscn": "menu",
	"res://district.tscn": "day",
	"res://world/district_03.tscn": "day",
	"res://world/district_15.tscn": "evening",
	"res://world/district_11.tscn": "night",
	"res://act/arena.tscn": "battle",
	"res://act/warehouse_mission.tscn": "battle",
}
const SFX := {
	"light": [-5.0, 28.0], "heavy": [-3.0, 34.0], "hurt": [-6.0, 28.0],
	"shield_break": [-2.0, 36.0], "air": [-8.0, 24.0], "wind_field": [-3.0, 45.0],
	"anchor": [-3.0, 24.0],
}

var settings: Node
var base_track := "menu"
var requested_track := ""
var _combat_scene: Node
var _time_scene: Node
var _open_world_track := ""
var _enabled := false
var _music_players: Dictionary = {}
var _music_gains: Dictionary = {}
var _music_positions: Dictionary = {}
var _fade_start_gains: Dictionary = {}
var _fade_started := -1.0
var _dodge_started := -1.0
var _hover_time := -1.0
var _hearing_bus := -1
var _music_low_pass: AudioEffectLowPassFilter
var _world_low_pass: AudioEffectLowPassFilter
var _travel_fade: Tween
var _travel_ducked := false
var _travel_db := 0.0
var _one_shots: Dictionary = {}
var _world_voices: Array[AudioStreamPlayer3D] = []
var _world_cursor := 0
var _hover: AudioStreamPlayer
var _click: AudioStreamPlayer
var _accent: AudioStreamPlayer
var _cabin: AudioStreamPlayer
var _rail: AudioStreamPlayer3D
var _weather_scene: Node
var _weather_id := ""
var _weather_voices: Dictionary = {}
var _weather_gain := Vector2.ZERO
var _weather_fade: Tween
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().scene_changed.connect(_scene_changed)
	_scene_changed.call_deferred()
	_enabled = DisplayServer.get_name() != "headless"
	if not _enabled:
		set_process(false)
		return

	_add_bus("Hearing", "Master")
	_add_bus("Music", "Hearing")
	_add_bus("MusicTravel", "Music")
	_add_bus("SFX", "Master")
	_add_bus("WorldAudio", "SFX")
	_add_bus("UIAudio", "SFX")
	# Duck the world independently from UI and the dodge accent.
	_music_low_pass = AudioEffectLowPassFilter.new()
	_music_low_pass.resonance = 0.5
	_world_low_pass = AudioEffectLowPassFilter.new()
	_world_low_pass.resonance = 0.5
	_hearing_bus = AudioServer.get_bus_index("Hearing")
	AudioServer.add_bus_effect(_hearing_bus, _music_low_pass)
	AudioServer.set_bus_effect_enabled(_hearing_bus, 0, false)
	AudioServer.add_bus_effect(AudioServer.get_bus_index("WorldAudio"), _world_low_pass)
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("WorldAudio"), 0, false)
	settings.settings_changed.connect(_apply_volumes)
	_apply_volumes()

	_hover = _new_2d("UIAudio", -12.0)
	_click = _new_2d("UIAudio", -8.0)
	_accent = _new_2d("SFX", -7.0)
	_cabin = _new_2d("WorldAudio", -13.0)
	for i in range(12):
		_world_voices.append(_new_3d(4.0))
	_rail = _new_3d(12.0)
	_rail.max_distance = 48.0
	_rail.volume_db = -8.0
	_rng.randomize()
	get_tree().node_added.connect(_bind_button)

func _add_bus(bus_name: String, destination: String) -> void:
	AudioServer.add_bus()
	var index := AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, destination)

func _new_2d(bus_name: String, db: float) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus_name
	player.volume_db = db
	add_child(player)
	return player

func _new_3d(unit: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.bus = "WorldAudio"
	player.unit_size = unit
	add_child(player)
	return player

func _apply_volumes() -> void:
	for bus_name in ["Master", "Music", "SFX"]:
		var bus := AudioServer.get_bus_index(bus_name)
		var level: float = settings.audio_levels[bus_name]
		AudioServer.set_bus_mute(bus, is_zero_approx(level))
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.0001, level)))

func _scene_changed() -> void:
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return
	if _combat_scene != scene:
		_combat_scene = null
	if _time_scene == scene:
		base_track = _open_world_track
	elif scene.scene_file_path in SCENE_MUSIC:
		base_track = SCENE_MUSIC[scene.scene_file_path]
	elif scene.scene_file_path != "res://main.tscn":
		base_track = "menu"
	_request_music("battle" if is_instance_valid(_combat_scene) else base_track)
	_crossfade_weather(_weather_id if _weather_scene == scene else "")
	end_rail_transit()
	if _enabled:
		_set_dodge_filter(false)
		_dodge_started = -1.0
		_rail.stop()
		_accent.stop()
		_cabin.stop()
		for voice in _world_voices:
			voice.stop()

func set_open_world_time(scene: Node, time_id: String) -> void:
	_time_scene = scene
	_open_world_track = time_id
	if get_tree().current_scene == scene:
		base_track = time_id
		_request_music("battle" if is_instance_valid(_combat_scene) else base_track)

func set_weather_ambience(scene: Node, weather_id: String) -> void:
	_weather_scene = scene
	_weather_id = weather_id
	if get_tree().current_scene == scene:
		_crossfade_weather(weather_id)

func _crossfade_weather(weather_id: String) -> void:
	if not _enabled:
		return
	var target := Vector2.ZERO
	match weather_id:
		"rain": target.y = 0.42
		"clear": target.x = 0.16
		"cloudy": target.x = 0.20
		"sakura_breeze": target.x = 0.34
	if is_instance_valid(_weather_fade):
		_weather_fade.kill()
	var names := ["wind", "rain"]
	for i in names.size():
		if target[i] <= 0.0:
			continue
		var key: String = names[i]
		if not _weather_voices.has(key):
			var voice := _new_2d("WorldAudio", -80.0)
			var stream := load(AUDIO_PATH + "weather_" + key + ".ogg") as AudioStreamOggVorbis
			stream.loop = true
			voice.stream = stream
			_weather_voices[key] = voice
		var voice: AudioStreamPlayer = _weather_voices[key]
		if not voice.playing:
			voice.play()
	if _weather_voices.is_empty():
		return
	_weather_fade = create_tween().set_ignore_time_scale(true)
	_weather_fade.tween_method(_apply_weather_gain, _weather_gain, target, MUSIC_FADE_SECONDS).set_trans(Tween.TRANS_SINE)
	_weather_fade.tween_callback(func() -> void:
		for i in names.size():
			if target[i] == 0.0 and _weather_voices.has(names[i]):
				_weather_voices[names[i]].stop()
	)

func _apply_weather_gain(gain: Vector2) -> void:
	_weather_gain = gain
	if _weather_voices.has("wind"):
		_weather_voices["wind"].volume_db = linear_to_db(maxf(gain.x, 0.0001))
	if _weather_voices.has("rain"):
		_weather_voices["rain"].volume_db = linear_to_db(maxf(gain.y, 0.0001))

func play_interaction_hint() -> void:
	if _enabled:
		_hover.stream = _sample("ui_hover")
		_hover.play()

func set_story_music(location: String) -> void:
	match location:
		"railcar":
			play_rail_cabin()
			return
		"market":
			base_track = "evening"
		"depot", "warehouse":
			base_track = "night"
		_:
			base_track = "day"
	_request_music(base_track)

func set_combat(scene: Node, active: bool) -> void:
	if active:
		_combat_scene = scene
	elif _combat_scene == scene:
		_combat_scene = null
	_request_music("battle" if is_instance_valid(_combat_scene) else base_track)

func _request_music(key: String) -> void:
	if requested_track == key:
		return
	requested_track = key
	if not _enabled:
		return
	if not _music_players.has(key):
		var stream := load(AUDIO_PATH + MUSIC[key] + ".ogg") as AudioStreamOggVorbis
		stream.loop = true
		var player := _new_2d("MusicTravel", -80.0)
		player.stream = stream
		_music_players[key] = player
		_music_gains[key] = 0.0
	var incoming: AudioStreamPlayer = _music_players[key]
	if not incoming.playing:
		incoming.play(_music_positions.get(key, 0.0))
	_fade_start_gains = _music_gains.duplicate()
	_fade_started = _now()

func _update_music(now: float) -> void:
	if _fade_started < 0.0:
		return
	var progress := clampf((now - _fade_started) / MUSIC_FADE_SECONDS, 0.0, 1.0)
	var blend := sin(progress * PI * 0.5) ** 2
	for key in _music_players:
		var player: AudioStreamPlayer = _music_players[key]
		var previous: float = _fade_start_gains[key]
		var gain := sqrt(lerpf(previous * previous, 1.0 if key == requested_track else 0.0, blend))
		_music_gains[key] = gain
		player.volume_db = linear_to_db(maxf(0.0001, gain))
		if progress >= 1.0 and key != requested_track and player.playing:
			_music_positions[key] = fposmod(player.get_playback_position(), player.stream.get_length())
			player.stop()
	if progress >= 1.0:
		_fade_started = -1.0

func _sample(id: String) -> AudioStream:
	if not _one_shots.has(id):
		_one_shots[id] = load(AUDIO_PATH + id + ".wav")
	return _one_shots[id]

func play_effect(id: String, at: Vector3) -> void:
	if not _enabled or not SFX.has(id):
		return
	var profile: Array = SFX[id]
	_play_spatial(id, at, profile[0], profile[1], _rng.randf_range(0.94, 1.06))

func _play_spatial(id: String, at: Vector3, db: float, distance: float, pitch: float) -> void:
	var index := _world_cursor
	for i in range(_world_voices.size()):
		var candidate := (_world_cursor + i) % _world_voices.size()
		if not _world_voices[candidate].playing:
			index = candidate
			break
	_world_cursor = (index + 1) % _world_voices.size()
	var voice := _world_voices[index]
	voice.stop()
	voice.stream = _sample(id)
	voice.volume_db = db
	voice.max_distance = distance
	voice.pitch_scale = pitch
	voice.global_position = at
	voice.play()

func play_step(surface: String, at: Vector3, variant: int, fast: bool) -> void:
	if _enabled:
		_play_spatial("step_%s_%d" % [surface, variant], at, -6.0 if fast else -9.0, 18.0, _rng.randf_range(0.94, 1.07))

func is_audio_active() -> bool:
	return _enabled

func play_perfect_dodge() -> void:
	if not _enabled:
		return
	_accent.stream = _sample("dodge")
	_accent.play()
	_dodge_started = _now()
	_music_low_pass.cutoff_hz = 660.0
	_world_low_pass.cutoff_hz = 660.0
	_set_dodge_filter(true)

func _set_dodge_filter(enabled: bool) -> void:
	AudioServer.set_bus_effect_enabled(_hearing_bus, 0, enabled)
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index("WorldAudio"), 0, enabled)

func play_rail_cabin() -> void:
	if _enabled:
		_cabin.stream = _sample("rail_cabin")
		_cabin.play()

func begin_rail_transit() -> void:
	if _enabled:
		_travel_ducked = true
		_fade_travel_bus(-18.0, 0.42)
		play_rail_cabin()

func end_rail_transit() -> void:
	if _travel_ducked:
		_travel_ducked = false
		_fade_travel_bus(0.0, MUSIC_FADE_SECONDS)

func _fade_travel_bus(target_db: float, duration: float) -> void:
	if is_instance_valid(_travel_fade):
		_travel_fade.kill()
	_travel_fade = create_tween().set_ignore_time_scale(true)
	_travel_fade.tween_method(_apply_travel_gain, _travel_db, target_db, duration).set_trans(Tween.TRANS_SINE)

func _apply_travel_gain(db: float) -> void:
	_travel_db = db
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("MusicTravel"), db)

func update_rail_pass(at: Vector3, in_range: bool, begin: bool) -> void:
	if not _enabled:
		return
	if _rail.playing and not in_range:
		_rail.stop()
	_rail.global_position = at
	if begin:
		_rail.stream = _sample("rail_pass")
		_rail.play()

func _bind_button(node: Node) -> void:
	if node is BaseButton:
		node.mouse_entered.connect(_hover_button.bind(node))
		node.focus_entered.connect(_hover_button.bind(node))
		node.pressed.connect(_click_button)

func _hover_button(button: BaseButton) -> void:
	if button.disabled or not button.is_visible_in_tree() or _now() - _hover_time < 0.09:
		return
	_hover_time = _now()
	_hover.stream = _sample("ui_hover")
	_hover.play()

func _click_button() -> void:
	_click.stream = _sample("ui_click")
	_click.play()

func _process(_delta: float) -> void:
	var now := _now()
	_update_music(now)
	if _dodge_started >= 0.0:
		var progress := clampf((now - _dodge_started - DODGE_HOLD) / DODGE_RELEASE, 0.0, 1.0)
		var cutoff := 660.0 * pow(21000.0 / 660.0, progress)
		_music_low_pass.cutoff_hz = cutoff
		_world_low_pass.cutoff_hz = cutoff
		if progress >= 1.0:
			_dodge_started = -1.0
			_set_dodge_filter(false)

func _now() -> float:
	return Time.get_ticks_usec() * 0.000001
