extends Node

const DisplaySettings = preload("res://display_settings.gd")
const DISTRICT := "res://district.tscn"
const CHAPTER := "res://main.tscn"
const SHELL := "res://shell.tscn"
const ACT := "res://act/arena.tscn"
const MODEL := "res://character_viewer.tscn"

var mission := false
var mission_complete := false
var chapter_state := {}
var display_settings: Node

func _ready() -> void:
	display_settings = DisplaySettings.new()
	add_child(display_settings)

func apply_viewport_settings(viewport: Viewport) -> void:
	if is_instance_valid(display_settings):
		display_settings.apply_to_viewport_if_active(viewport)

func open_training() -> void:
	mission = false
	change(ACT)

func open_mission(state: Dictionary) -> void:
	chapter_state = state
	mission = true
	mission_complete = false
	change(ACT)

func return_from_act(completed: bool) -> void:
	if mission:
		mission_complete = completed
		mission = false
		change(CHAPTER)
	else:
		change(SHELL)

func change(path: String) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred(path)

func toggle_fullscreen() -> void:
	var leaving := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	if DisplayServer.get_name() == "headless" and is_instance_valid(display_settings):
		leaving = display_settings.fullscreen
	if is_instance_valid(display_settings):
		display_settings.set_fullscreen(not leaving)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if leaving else DisplayServer.WINDOW_MODE_FULLSCREEN)
