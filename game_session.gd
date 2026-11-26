extends Node

const DisplaySettings = preload("res://display_settings.gd")
const InputConfigScript = preload("res://input_config.gd")
const DISTRICT := "res://district.tscn"
const CHAPTER := "res://main.tscn"
const SHELL := "res://shell.tscn"
const ACT := "res://act/arena.tscn"
const MODEL := "res://character_viewer.tscn"
const TRAINING_ENCOUNTER := "res://act/data/encounters/dock_training.tres"
const MISSION_ENCOUNTER := "res://act/data/encounters/dock_mission.tres"

var input: Node
var mission := false
var mission_complete := false
var chapter_state := {}
var encounter_path := ""
var display_settings: Node

func _ready() -> void:
	display_settings = DisplaySettings.new()
	add_child(display_settings)

func apply_viewport_settings(viewport: Viewport) -> void:
	if is_instance_valid(display_settings):
		display_settings.apply_to_viewport_if_active(viewport)

func _enter_tree() -> void:
	if input == null:
		input = InputConfigScript.new()
		input.name = "InputConfig"
		add_child(input)

func open_training() -> void:
	mission = false
	encounter_path = TRAINING_ENCOUNTER
	change(ACT)

func open_mission(state: Dictionary) -> void:
	chapter_state = state
	mission = true
	mission_complete = false
	encounter_path = MISSION_ENCOUNTER
	change(ACT)

func open_encounter(path: String) -> void:
	encounter_path = path
	var def := load(path)
	if def != null and "is_mission" in def:
		mission = bool(def.get("is_mission"))
		if mission:
			mission_complete = false
	else:
		mission = false
	change(ACT)

func get_encounter_path() -> String:
	if not encounter_path.is_empty():
		return encounter_path
	return MISSION_ENCOUNTER if mission else TRAINING_ENCOUNTER

func return_from_act(completed: bool) -> void:
	encounter_path = ""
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

func get_action_hint(action_name: String, mode: String = "", primary_only: bool = false) -> String:
	return input.get_action_hint(action_name, mode, primary_only)

func get_device_mode() -> String:
	return input.get_device_mode()
