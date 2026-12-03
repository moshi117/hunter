extends Control

const Protagonist := preload("res://protagonist_profile.gd")

const UI := preload("res://interface.gd")
const Stage := preload("res://dialogue_stage.gd")
const Art := preload("res://art_library.gd")

signal closed

var stage: Stage
var text_label: Label
var speaker_label: Label
var tray: Control
var button: Button
var options: Array = []
var reply := ""
var choose: Callable
var after_close: Callable
var _choice_y := 137.0

func setup(parent: Node, inherited_theme: Theme, spec: Dictionary, backdrop: Texture2D,
		portrait_areas: Array[Rect2] = []) -> void:
	parent.add_child(self)
	theme = inherited_theme
	z_index = 12
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var speaker := str(spec["speaker"])
	var line := str(spec["line"])
	if not spec.get("ambient", false):
		stage = Stage.new()
		stage.setup(self, backdrop, portrait_areas)
		var player_tex := Protagonist.portrait(str(spec.get("player_emotion", "neutral")))
		if Protagonist.is_player(speaker):
			stage.show_speaker(speaker, Protagonist.portrait("sam_alert") if speaker == Protagonist.SAM_NAME else player_tex)
		else:
			stage.present(0, player_tex, 0.84)
			stage.show_speaker(speaker, Art.get_portrait_for_line(speaker, line, false, "", str(spec.get("portrait_id", ""))))
	var extra_height := 38.0 if spec.get("roomy", false) else 0.0
	_choice_y += extra_height
	var card := UI.glass(self, Rect2(148, 489 - extra_height, 984, 196 + extra_height), true, 18)
	card.z_index = 1
	card.add_theme_stylebox_override("panel", UI.style(Color("eef7f5f8"), UI.GLASS_EDGE, 18, 1, 0.14))
	speaker_label = UI.porcelain_label(card, speaker, Rect2(26, 11, 480, 29), 18)
	var topic := UI.porcelain_label(card, spec.get("title", ""), Rect2(540, 11, 410, 26), 14, UI.SOFT_INK)
	topic.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	text_label = UI.porcelain_label(card, line, Rect2(26, 47, 932, 61 + extra_height), 19)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tray = Control.new()
	tray.z_index = 1
	card.add_child(tray)
	_show_choices(spec)

func _show_choices(spec: Dictionary) -> void:
	choose = spec.get("choose", Callable())
	options = spec.get("options", [])
	if options.is_empty():
		_continue_button("继续", close)
		return
	var spacing := 10.0
	var width := (932.0 - spacing * (options.size() - 1)) / options.size()
	var first_available: Button
	for index in options.size():
		var disabled := bool(options[index].get("disabled", false))
		var selected := not disabled and first_available == null
		var option := UI.glass_button(tray, options[index]["label"], Rect2(26 + index * (width + spacing), _choice_y, width, 37), select.bind(index), selected)
		option.disabled = disabled
		if selected:
			first_available = option
	if first_available != null:
		first_available.grab_focus()
	else:
		UI.glass_button(tray, "返回", Rect2(803, 66, 155, 32), close).grab_focus()

func _continue_button(title: String, action: Callable) -> void:
	button = UI.glass_button(tray, title, Rect2(803, _choice_y, 155, 37), action, true)
	button.grab_focus()

func select(index: int) -> void:
	if options.is_empty() or index < 0 or index >= options.size() or bool(options[index].get("disabled", false)):
		return
	var result: Dictionary = choose.call(index)
	if not result.get("ok", true):
		text_label.text = result.get("message", "")
		return
	if result.has("turn"):
		var turn: Dictionary = result["turn"]
		_clear_tray()
		text_label.text = turn["line"]
		_set_speaker(turn, turn["line"])
		_show_choices(turn)
		return
	reply = str(result.get("reply", ""))
	_set_speaker(result, reply)
	after_close = result.get("after_close", Callable())
	options = []
	if reply.is_empty():
		close()
		return
	_clear_tray()
	text_label.text = reply
	_continue_button("完成", close)

func _set_speaker(data: Dictionary, line: String) -> void:
	if data.has("speaker"):
		var speaker: String = data["speaker"]
		speaker_label.text = speaker
		if is_instance_valid(stage):
			var id: String = data.get("character_id", "")
			if data.has("player_emotion"):
				stage.present(0, Protagonist.portrait(str(data["player_emotion"])), 0.84)
			var emotion: String = data.get("emotion", "smile")
			var portrait := Art.get_portrait_for_line(speaker, line, false, "", "", id, emotion, data.get("portrait", ""))
			var side := 0 if Protagonist.is_player(speaker, id) else 1
			stage.show_speaker(speaker, portrait, "neutral" if side == 0 else emotion, id, side)

func _clear_tray() -> void:
	for node in tray.get_children():
		tray.remove_child(node)
		node.queue_free()

func handle_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		close()
	elif event.is_action_pressed("interact"):
		if options.is_empty():
			close()
		else:
			var focus := get_viewport().gui_get_focus_owner() as Button
			if is_instance_valid(focus) and focus.get_parent() == tray and not focus.disabled:
				focus.pressed.emit()

func close() -> void:
	if is_queued_for_deletion():
		return
	hide()
	queue_free()
	closed.emit()
	if after_close.is_valid():
		after_close.call_deferred()
