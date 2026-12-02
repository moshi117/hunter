extends Node

const Protagonist := preload("res://protagonist_profile.gd")

const UI = preload("res://interface.gd")
const ArtLib = preload("res://art_library.gd")
const DisplaySettingsPanel = preload("res://display_settings_panel.gd")
const StyleBook = preload("moves.gd")
const RebindPanel = preload("res://rebind_panel.gd")

signal restart
signal leave
signal resume

var ui: Control
var title: Label
var objective: Label
var health: ProgressBar
var health_trail: ProgressBar
var numbers: Label
var style_label: Label
var combo_label: Label
var rank_panel: Panel
var rank_letter: Label
var rank_sub: Label
var flash_label: Label
var follow_label: Label
var target_name: Label
var target_health: ProgressBar
var target_posture: ProgressBar
var target_portrait: TextureRect
var player_portrait: TextureRect
var player_name: Label
var armor_status: bool = false
var takedown_prompt: Label
var footer_label: Label
var modal: Control
var settings_panel: Control
var rebind_panel: Control
var modal_primary_btn: Button
var modal_rebind_btn: Button
var modal_settings_btn: Button
var last_player: CharacterBody3D
var last_takedown_target: CharacterBody3D
var shown_style := -1
var shown_count := -1
var shown_hp := -1
var shown_target_id := 0
var shown_target_broken := false

func _ready() -> void:
	ui = UI.create_layer(self)
	UI.panel(ui, Rect2(24, 24, 468, 91), Color("142431e8"))
	title = UI.label(ui, "", Rect2(42, 36, 420, 30), 17, UI.MINT)
	objective = UI.label(ui, "", Rect2(42, 73, 428, 29), 18)
	UI.panel(ui, Rect2(926, 25, 328, 114), Color("142431e8"))
	target_portrait = TextureRect.new()
	target_portrait.position = Vector2(850, 27)
	target_portrait.size = Vector2(72, 108)
	target_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	target_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	target_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	target_portrait.hide()
	ui.add_child(target_portrait)
	target_name = UI.label(ui, "", Rect2(944, 34, 292, 22), 15, UI.MUTED)
	target_health = make_bar(Rect2(944, 62, 292, 10), UI.AMBER)
	target_health.hide()
	target_posture = make_bar(Rect2(944, 78, 292, 7), Color("f6e3a1"))
	target_posture.hide()
	takedown_prompt = UI.label(ui, "", Rect2(944, 91, 292, 22), 14, UI.MINT)
	takedown_prompt.hide()
	UI.panel(ui, Rect2(24, 575, 330, 96), Color("101e2ae6"))
	var p_tex: Texture2D
	if not armor_status:
		p_tex = ArtLib.get_portrait_by_name("kuse_ritsu_night_combat.png" if GameSession.mission else "kuse_ritsu_casual_neutral.png")
	if p_tex != null:
		player_portrait = TextureRect.new()
		player_portrait.texture = p_tex
		player_portrait.position = Vector2(28, 502)
		player_portrait.size = Vector2(78, 118)
		player_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		player_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		player_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ui.add_child(player_portrait)
	var player_caption: String = "装甲已同步" if armor_status else Protagonist.display_name()
	player_name = UI.label(ui, player_caption, Rect2(106 if p_tex != null else 44, 587, 170, 26), 18)
	numbers = UI.label(ui, "", Rect2(230, 586, 109, 27), 14, UI.MUTED)
	health_trail = make_bar(Rect2(43, 624, 292, 16), Color("f5b971"))
	health = make_bar(Rect2(43, 624, 292, 16), UI.MINT)
	health.add_theme_stylebox_override("background", UI.style(Color.TRANSPARENT, Color.TRANSPARENT, 4, 0, 0.0))
	UI.panel(ui, Rect2(933, 574, 323, 97), Color("101e2ae6"))
	style_label = UI.label(ui, "", Rect2(953, 587, 273, 30), 19, UI.MINT)
	combo_label = UI.label(ui, "", Rect2(953, 627, 280, 24), 14, UI.MUTED)
	rank_panel = UI.panel(ui, Rect2(1142, 468, 114, 92), Color("112230e0"), Color("7ce8cc88"))
	rank_letter = UI.label(rank_panel, "D", Rect2(0, 6, 114, 54), 40, UI.MINT)
	rank_letter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_sub = UI.label(rank_panel, "连段评级", Rect2(0, 60, 114, 22), 12, UI.MUTED)
	rank_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_panel.hide()
	flash_label = UI.label(ui, "", Rect2(426, 588, 428, 40), 21, UI.AMBER)
	flash_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	follow_label = UI.label(ui, "", Rect2(426, 629, 428, 27), 16, UI.MINT)
	follow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.panel(ui, Rect2(24, 680, 1232, 31), Color("142431e8"))
	footer_label = UI.label(ui, "", Rect2(38, 681, 1204, 27), 13, UI.MUTED)
	GameSession.input.device_changed.connect(_on_input_updated)
	GameSession.input.bindings_changed.connect(refresh_hints)
	refresh_hints()

func _on_input_updated(_mode: String) -> void:
	refresh_hints()

func refresh_hints() -> void:
	var ic: Node = GameSession.input
	if is_instance_valid(footer_label):
		footer_label.text = "%s 移动　%s 镜头　%s 轻击　%s 重击　%s 锁定　%s 换锁　%s %s　%s 跳跃　%s 压制/交互　%s 流派　%s 暂停" % [
			ic.get_move_hint(),
			ic.get_camera_hint(),
			ic.get_action_hint("attack_light"),
			ic.get_action_hint("attack_heavy", "", true),
			ic.get_action_hint("lock_on", "", true),
			ic.get_action_hint("cycle_lock", "", true),
			ic.get_action_hint("dash", "", true),
			"装甲推进" if armor_status else "闪避",
			ic.get_action_hint("jump", "", true),
			ic.get_action_hint("interact", "", true),
			ic.get_style_hint(),
			ic.get_action_hint("pause", "", true),
		]
	if shown_target_id == 0 and is_instance_valid(target_name):
		target_name.text = "%s  锁定镜头内的目标" % ic.get_action_hint("lock_on", "", true)
	if is_instance_valid(last_player) and is_instance_valid(follow_label):
		var follow_text: String = last_player.follow_up_hint()
		if follow_text.is_empty() and is_instance_valid(last_takedown_target):
			follow_text = "%s  压制处决" % ic.get_action_hint("interact", "", true)
		follow_label.text = follow_text

func make_bar(area: Rect2, color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.position = area.position
	bar.size = area.size
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UI.style(Color("2e3e4a"), Color("2e3e4a"), 4))
	bar.add_theme_stylebox_override("fill", UI.style(color, color, 4))
	ui.add_child(bar)
	return bar

func _process(delta: float) -> void:
	if is_instance_valid(health_trail) and is_instance_valid(health):
		if health_trail.value > health.value:
			health_trail.value = move_toward(health_trail.value, health.value, delta * 95.0)
		else:
			health_trail.value = health.value

func _update_rank_badge(count: int) -> void:
	if not is_instance_valid(rank_panel):
		return
	if count <= 0:
		rank_panel.hide()
		return
	rank_panel.show()
	var grade := "D"
	var tone := UI.MUTED
	if count >= 14:
		grade = "SS"
		tone = Color("ffcf5c")
	elif count >= 10:
		grade = "S"
		tone = Color("ffaf57")
	elif count >= 7:
		grade = "A"
		tone = Color("7cf2cb")
	elif count >= 4:
		grade = "B"
		tone = Color("79d6f2")
	elif count >= 2:
		grade = "C"
		tone = UI.MINT
	rank_letter.text = grade
	rank_letter.add_theme_color_override("font_color", tone)
	rank_sub.text = "%d HIT" % count

func update_fighter(player: CharacterBody3D, target: CharacterBody3D, count: int, takedown_target: CharacterBody3D = null) -> void:
	last_player = player
	last_takedown_target = takedown_target
	if shown_hp != player.health:
		shown_hp = player.health
		health.max_value = player.maximum_health()
		health.value = shown_hp
		if is_instance_valid(health_trail):
			health_trail.max_value = player.maximum_health()
			if health_trail.value < shown_hp:
				health_trail.value = shown_hp
		numbers.text = "%d / %d" % [shown_hp, player.maximum_health()]
	if shown_style != player.style or shown_count != count:
		shown_style = player.style
		shown_count = count
		style_label.text = "流派   " + StyleBook.STYLES[shown_style]
		var style_hint: String = "大范围打断"
		if shown_style == 0:
			style_hint = "连续重击 · 三段" if armor_status else "短距离快连击"
		combo_label.text = ("命中 %d 连" % count) if count > 0 else style_hint
		_update_rank_badge(count)
	var action: String = player.follow_up_hint()
	var interact_key: String = GameSession.input.get_action_hint("interact", "", true)
	if is_instance_valid(takedown_target) and action.is_empty():
		action = "%s  压制处决" % interact_key
	if follow_label.text != action:
		follow_label.text = action
	var target_id := target.get_instance_id() if is_instance_valid(target) else 0
	var target_broken := is_instance_valid(target) and bool(target.get("posture_broken"))
	if target_id != shown_target_id or target_broken != shown_target_broken:
		shown_target_id = target_id
		shown_target_broken = target_broken
		target_health.visible = target_id != 0
		target_posture.visible = target_id != 0
		if target_id != 0:
			var label_str: String = target.get_display_name()
			if target_broken:
				label_str += "  [破绽]"
			target_name.text = "锁定  /  " + label_str
			if is_instance_valid(target_portrait):
				var boss_tex := ArtLib.get_portrait_for_line(label_str)
				if boss_tex != null:
					target_portrait.texture = boss_tex
					target_portrait.show()
				else:
					target_portrait.hide()
		else:
			target_name.text = "%s  锁定镜头内的目标" % GameSession.input.get_action_hint("lock_on", "", true)
			if is_instance_valid(target_portrait):
				target_portrait.hide()
	if target_id != 0:
		target_health.max_value = target.maximum
		target_health.value = target.health
		target_posture.max_value = target.max_posture
		target_posture.value = target.posture
	if is_instance_valid(takedown_target):
		takedown_prompt.text = "%s  压制处决" % interact_key
		takedown_prompt.show()
	elif target_id != 0 and target_broken:
		takedown_prompt.text = "架势崩溃  ·  靠近按 %s 压制" % interact_key
		takedown_prompt.show()
	else:
		takedown_prompt.hide()

func show_modal(heading: String, body: String, can_resume: bool, passed: bool = false) -> void:
	if is_instance_valid(modal):
		return
	modal = UI.curtain(ui)
	var card_rect := Rect2(387, 178, 506, 358) if can_resume else Rect2(387, 203, 506, 311)
	var card := UI.panel(modal, card_rect)
	UI.label(card, heading, Rect2(29, 25, 432, 55), 32)
	UI.label(card, body, Rect2(29, 93, 438, 36), 17, UI.MUTED)
	var main := UI.button(card, "继续战斗" if can_resume else ("继续" if passed else "重试"), Rect2(29, 152 if can_resume else 167, 446, 50 if can_resume else 53), resume.emit if can_resume else (leave.emit if passed else restart.emit), true)
	modal_primary_btn = main
	modal_rebind_btn = null
	modal_settings_btn = null
	if can_resume:
		modal_rebind_btn = UI.button(card, "按键设置", Rect2(29, 214, 214, 44), open_rebind)
		modal_settings_btn = UI.button(card, "画面设置", Rect2(259, 214, 216, 44), open_display_settings)
		var retry_btn := UI.button(card, "重试", Rect2(29, 272, 214, 44), restart.emit)
		var leave_btn := UI.button(card, "离开", Rect2(259, 272, 216, 44), leave.emit)
		main.focus_neighbor_top = main.get_path_to(retry_btn)
		main.focus_neighbor_bottom = main.get_path_to(modal_rebind_btn)
		modal_rebind_btn.focus_neighbor_top = modal_rebind_btn.get_path_to(main)
		modal_rebind_btn.focus_neighbor_bottom = modal_rebind_btn.get_path_to(retry_btn)
		modal_rebind_btn.focus_neighbor_left = modal_rebind_btn.get_path_to(modal_settings_btn)
		modal_rebind_btn.focus_neighbor_right = modal_rebind_btn.get_path_to(modal_settings_btn)
		modal_settings_btn.focus_neighbor_top = modal_settings_btn.get_path_to(main)
		modal_settings_btn.focus_neighbor_bottom = modal_settings_btn.get_path_to(leave_btn)
		modal_settings_btn.focus_neighbor_left = modal_settings_btn.get_path_to(modal_rebind_btn)
		modal_settings_btn.focus_neighbor_right = modal_settings_btn.get_path_to(modal_rebind_btn)
		retry_btn.focus_neighbor_top = retry_btn.get_path_to(modal_rebind_btn)
		retry_btn.focus_neighbor_bottom = retry_btn.get_path_to(main)
		retry_btn.focus_neighbor_right = retry_btn.get_path_to(leave_btn)
		retry_btn.focus_neighbor_left = retry_btn.get_path_to(leave_btn)
		leave_btn.focus_neighbor_top = leave_btn.get_path_to(modal_settings_btn)
		leave_btn.focus_neighbor_bottom = leave_btn.get_path_to(main)
		leave_btn.focus_neighbor_left = leave_btn.get_path_to(retry_btn)
		leave_btn.focus_neighbor_right = leave_btn.get_path_to(retry_btn)
	else:
		var second_btn: Button
		if passed:
			second_btn = UI.button(card, "再打一场", Rect2(29, 234, 446, 43), restart.emit)
		else:
			second_btn = UI.button(card, "离开", Rect2(29, 234, 446, 43), leave.emit)
		main.focus_neighbor_top = main.get_path_to(second_btn)
		main.focus_neighbor_bottom = main.get_path_to(second_btn)
		second_btn.focus_neighbor_top = second_btn.get_path_to(main)
		second_btn.focus_neighbor_bottom = second_btn.get_path_to(main)
	main.grab_focus()

func open_display_settings() -> void:
	if is_instance_valid(settings_panel) or is_instance_valid(rebind_panel) or not is_instance_valid(ui):
		return
	settings_panel = DisplaySettingsPanel.new()
	settings_panel.closed.connect(func() -> void:
		settings_panel = null
		if is_instance_valid(modal_settings_btn):
			modal_settings_btn.grab_focus()
		elif is_instance_valid(modal_primary_btn):
			modal_primary_btn.grab_focus()
	)
	ui.add_child(settings_panel)

func close_settings() -> void:
	if is_instance_valid(settings_panel):
		settings_panel.close()

func open_rebind() -> void:
	if is_instance_valid(rebind_panel) or is_instance_valid(settings_panel) or not is_instance_valid(ui):
		return
	rebind_panel = RebindPanel.open_in(ui, _on_rebind_closed)

func _on_rebind_closed() -> void:
	rebind_panel = null
	if is_instance_valid(modal_rebind_btn):
		modal_rebind_btn.grab_focus()
	elif is_instance_valid(modal_primary_btn):
		modal_primary_btn.grab_focus()

func is_rebind_open() -> bool:
	return is_instance_valid(rebind_panel)

func hide_modal() -> void:
	close_settings()
	if is_instance_valid(rebind_panel):
		rebind_panel.queue_free()
		rebind_panel = null
	if is_instance_valid(modal):
		modal.queue_free()
		modal = null
	modal_primary_btn = null
	modal_rebind_btn = null
	modal_settings_btn = null
