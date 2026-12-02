extends Node

const WorldRegistry := preload("res://world/world_registry.gd")
const SAVE_PATH := "user://display_settings.json"
const QUALITY_OPTIONS := [0, 1, 2]
const VSYNC_OPTIONS := [0, 1, 2]
const FPS_OPTIONS := [0, 60, 120, 144, 240]
const SCALE_OPTIONS := [0.75, 0.85, 1.0, 1.25]
const RESOLUTION_OPTIONS := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const AUDIO_DEFAULTS := {"Master": 0.90, "Music": 0.78, "SFX": 0.88}
const BENCH_FLAGS := [
	"--act-benchmark",
	"--benchmark",
	"--district-benchmark",
]
const BENCH_OR_QA_FLAGS := [
	"--act-benchmark",
	"--benchmark",
	"--district-benchmark",
	"--smoke",
	"--act-check",
]

signal settings_changed
signal quality_changed

var vsync_mode := 1
var fps_limit := 0
var render_scale := 1.0
var fullscreen := false
var resolution := Vector2i(1280, 720)
var live_dialogue := true
var quality_tier := WorldRegistry.DESKTOP_QUALITY
var audio_levels: Dictionary = AUDIO_DEFAULTS.duplicate()
var startup_override_skipped := false
var runtime_applied := false

func _ready() -> void:
	load_settings()
	startup_override_skipped = has_qa_or_bench_cli_args()
	WorldRegistry.set_quality_tier(0 if startup_override_skipped else quality_tier)
	if not startup_override_skipped:
		apply_settings()

static func has_qa_or_bench_cli_args() -> bool:
	return args_skip_display_override(OS.get_cmdline_args() + OS.get_cmdline_user_args())

static func has_benchmark_cli_args() -> bool:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if arg in BENCH_FLAGS:
			return true
	return false

static func args_skip_display_override(args: PackedStringArray) -> bool:
	for arg in args:
		if arg in BENCH_OR_QA_FLAGS:
			return true
		if arg == "--script" or arg.begins_with("--script="):
			return true
	return false

static func sanitize_vsync(value: Variant) -> int:
	var candidate := int(value)
	return candidate if candidate in VSYNC_OPTIONS else 1

static func sanitize_fps(value: Variant) -> int:
	var candidate := int(value)
	return candidate if candidate in FPS_OPTIONS else 0

static func sanitize_scale(value: Variant) -> float:
	var candidate := float(value)
	for option in SCALE_OPTIONS:
		if absf(candidate - float(option)) < 0.01:
			return float(option)
	return 1.0

static func sanitize_resolution(value: Variant) -> Vector2i:
	var candidate := Vector2i(1280, 720)
	if value is Vector2i:
		candidate = value
	elif value is Vector2:
		candidate = Vector2i(roundi(value.x), roundi(value.y))
	elif value is Array and value.size() >= 2:
		candidate = Vector2i(int(value[0]), int(value[1]))
	elif value is Dictionary:
		if value.has("x") and value.has("y"):
			candidate = Vector2i(int(value["x"]), int(value["y"]))
		elif value.has("width") and value.has("height"):
			candidate = Vector2i(int(value["width"]), int(value["height"]))
	elif value is String:
		var parts := str(value).to_lower().replace("×", "x").split("x")
		if parts.size() == 2:
			candidate = Vector2i(int(parts[0].strip_edges()), int(parts[1].strip_edges()))
	return candidate if candidate in RESOLUTION_OPTIONS else Vector2i(1280, 720)

func to_dict() -> Dictionary:
	return {
		"vsync_mode": vsync_mode,
		"fps_limit": fps_limit,
		"render_scale": render_scale,
		"fullscreen": fullscreen,
		"resolution": [resolution.x, resolution.y],
		"live_dialogue": live_dialogue,
		"quality_tier": quality_tier,
		"audio_levels": audio_levels.duplicate(),
	}

func apply_dict(data: Dictionary) -> void:
	vsync_mode = sanitize_vsync(data.get("vsync_mode", 1))
	fps_limit = sanitize_fps(data.get("fps_limit", 0))
	render_scale = sanitize_scale(data.get("render_scale", 1.0))
	fullscreen = bool(data.get("fullscreen", false))
	resolution = sanitize_resolution(data.get("resolution", Vector2i(1280, 720)))
	var dialogue_value: Variant = data.get("live_dialogue", true)
	live_dialogue = dialogue_value if dialogue_value is bool else true
	var saved_quality: Variant = data.get("quality_tier", WorldRegistry.DESKTOP_QUALITY)
	quality_tier = WorldRegistry.DESKTOP_QUALITY
	if saved_quality is int or (saved_quality is float and saved_quality == floorf(saved_quality)):
		var tier := int(saved_quality)
		if tier in QUALITY_OPTIONS:
			quality_tier = tier
	var saved_levels: Variant = data.get("audio_levels")
	audio_levels = AUDIO_DEFAULTS.duplicate()
	if saved_levels is Dictionary:
		for channel in AUDIO_DEFAULTS:
			var level: Variant = saved_levels.get(channel)
			if (level is float or level is int) and is_finite(float(level)):
				audio_levels[channel] = clampf(float(level), 0.0, 1.0)

func load_settings(path: String = SAVE_PATH) -> bool:
	apply_dict({})
	if not FileAccess.file_exists(path):
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		apply_dict(parsed)
		return true
	return false

func save_settings(path: String = SAVE_PATH) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(to_dict(), "\t"))
	return OK

func apply_to_viewport(viewport: Viewport) -> void:
	if is_instance_valid(viewport):
		viewport.scaling_3d_scale = render_scale

func apply_to_viewport_if_active(viewport: Viewport) -> void:
	if not startup_override_skipped or runtime_applied:
		apply_to_viewport(viewport)

func apply_settings() -> void:
	runtime_applied = true
	if WorldRegistry.quality_tier != quality_tier:
		WorldRegistry.set_quality_tier(quality_tier)
		quality_changed.emit()
	Engine.max_fps = fps_limit
	var tree := get_tree()
	if tree != null:
		if is_instance_valid(tree.root):
			apply_to_viewport(tree.root)
		var scene := tree.current_scene
		if is_instance_valid(scene) and "scene_view" in scene:
			var sub: Variant = scene.get("scene_view")
			if sub is Viewport:
				apply_to_viewport(sub)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(vsync_mode)
		var want_mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want_mode:
			DisplayServer.window_set_mode(want_mode)
		if not fullscreen and not has_benchmark_cli_args():
			if DisplayServer.window_get_size() != resolution:
				DisplayServer.window_set_size(resolution)
			var screen_idx := DisplayServer.window_get_current_screen()
			var usable := DisplayServer.screen_get_usable_rect(screen_idx)
			if usable.size.x > 0 and usable.size.y > 0:
				var pos := usable.position + (usable.size - resolution) / 2
				pos.x = maxi(usable.position.x, pos.x)
				pos.y = maxi(usable.position.y, pos.y)
				DisplayServer.window_set_position(pos)
	settings_changed.emit()

func set_vsync_mode(mode: int, persist: bool = true, path: String = SAVE_PATH) -> void:
	vsync_mode = sanitize_vsync(mode)
	apply_settings()
	if persist:
		save_settings(path)

func set_fps_limit(limit: int, persist: bool = true, path: String = SAVE_PATH) -> void:
	fps_limit = sanitize_fps(limit)
	apply_settings()
	if persist:
		save_settings(path)

func set_render_scale(scale_value: float, persist: bool = true, path: String = SAVE_PATH) -> void:
	render_scale = sanitize_scale(scale_value)
	apply_settings()
	if persist:
		save_settings(path)

func set_fullscreen(enabled: bool, persist: bool = true, path: String = SAVE_PATH) -> void:
	fullscreen = enabled
	apply_settings()
	if persist:
		save_settings(path)

func set_resolution(res: Vector2i, persist: bool = true, path: String = SAVE_PATH) -> void:
	resolution = sanitize_resolution(res)
	apply_settings()
	if persist:
		save_settings(path)

func set_live_dialogue(enabled: bool, persist: bool = true, path: String = SAVE_PATH) -> void:
	live_dialogue = enabled
	if persist:
		save_settings(path)
	settings_changed.emit()

func toggle_dialogue_presentation() -> void:
	set_live_dialogue(not live_dialogue)

func set_audio_level(channel: String, value: float) -> void:
	if audio_levels.has(channel) and is_finite(value):
		audio_levels[channel] = clampf(value, 0.0, 1.0)
		settings_changed.emit()

func set_quality_tier(value: int, persist: bool = true) -> void:
	if value not in QUALITY_OPTIONS or value == quality_tier:
		return
	quality_tier = value
	WorldRegistry.set_quality_tier(value)
	quality_changed.emit()
	if persist:
		save_settings()
	settings_changed.emit()

func dialogue_mode_label() -> String:
	return "3D 实景对话" if live_dialogue else "2D 动画背景"

func reset_defaults(persist: bool = true, path: String = SAVE_PATH) -> void:
	apply_dict({})
	apply_settings()
	if persist:
		save_settings(path)
