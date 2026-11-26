extends Node

const SAVE_PATH := "user://display_settings.json"
const VSYNC_OPTIONS := [0, 1, 2]
const FPS_OPTIONS := [0, 60, 120, 144, 240]
const SCALE_OPTIONS := [0.75, 0.85, 1.0, 1.25]
const BENCH_OR_QA_FLAGS := [
	"--act-benchmark",
	"--benchmark",
	"--district-benchmark",
	"--smoke",
	"--act-check",
]

signal settings_changed

var vsync_mode := 1
var fps_limit := 0
var render_scale := 1.0
var fullscreen := false
var startup_override_skipped := false
var runtime_applied := false

func _ready() -> void:
	load_settings()
	startup_override_skipped = has_qa_or_bench_cli_args()
	if not startup_override_skipped:
		apply_settings()

static func has_qa_or_bench_cli_args() -> bool:
	return args_skip_display_override(OS.get_cmdline_args() + OS.get_cmdline_user_args())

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

func to_dict() -> Dictionary:
	return {
		"vsync_mode": vsync_mode,
		"fps_limit": fps_limit,
		"render_scale": render_scale,
		"fullscreen": fullscreen,
	}

func apply_dict(data: Dictionary) -> void:
	vsync_mode = sanitize_vsync(data.get("vsync_mode", 1))
	fps_limit = sanitize_fps(data.get("fps_limit", 0))
	render_scale = sanitize_scale(data.get("render_scale", 1.0))
	fullscreen = bool(data.get("fullscreen", false))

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

func reset_defaults(persist: bool = true, path: String = SAVE_PATH) -> void:
	apply_dict({})
	apply_settings()
	if persist:
		save_settings(path)
