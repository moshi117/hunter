extends Node

const InputConfigScript = preload("res://input_config.gd")
const DISTRICT := "res://district.tscn"
const CHAPTER := "res://main.tscn"
const SHELL := "res://shell.tscn"
const ACT := "res://act/arena.tscn"
const MODEL := "res://character_viewer.tscn"

var input: Node
var mission := false
var mission_complete := false
var chapter_state := {}

func _enter_tree() -> void:
	if input == null:
		input = InputConfigScript.new()
		input.name = "InputConfig"
		add_child(input)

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
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if leaving else DisplayServer.WINDOW_MODE_FULLSCREEN)

func get_action_hint(action_name: String, mode: String = "", primary_only: bool = false) -> String:
	return input.get_action_hint(action_name, mode, primary_only)

func get_device_mode() -> String:
	return input.get_device_mode()
