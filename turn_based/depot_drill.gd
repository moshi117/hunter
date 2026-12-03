extends Node

const UI := preload("res://interface.gd")
const Rules := preload("res://turn_based/battle_rules.gd")
const Diorama := preload("res://turn_based/battle_stage.gd")
const Profile := preload("res://protagonist_profile.gd")
const CONFIG := preload("res://data/battles/depot_drill.json")
const STORY_BATTLES := preload("res://data/battles/story_battles.json")
const BACKDROP := preload("res://art/textures/depot_night_backdrop.png")
const ORANGE := Color("ffad78")
const PANEL_INK := Color("14232fee")
const COMMAND_SLOTS := ["strike", "break", "guard", "transform"]
const STAGE_FRAME := Rect2(36, 97, 1208, 368)
const STATUS_Y := 475.0
const HERO_PORTRAIT_FRAME := Rect2(42, 104, 232, 352)

signal finished(outcome: String)

var battle := Rules.new()
var command_buttons: Array[Button] = []
var target_buttons: Array[Button] = []
var result_layer: Control
var retry_button: Button
var return_button: Button

var _root: Control
var _stage := Diorama.new()
var _target := 0
var _busy := false
var _leaving := false
var _round: Label
var _order: Label
var _log: Label
var _hero_name: Label
var _hero_portrait: TextureRect
var _hero_health: Label
var _hero_meter: ProgressBar
var _pips: Array[Panel] = []
var _command_detail: Array[Label] = []
var _target_rows: Array[Dictionary] = []
var _config: Dictionary = {}
var _overlay := false
var _stage_time := ""
var _backdrop: Texture2D = BACKDROP

func configure_street(title: String, enemy: Dictionary, background: Texture2D, time_slot: String = "day") -> void:
	var opponent: Dictionary = CONFIG.data["enemies"][1].merged(enemy, true)
	# 街头交锋沿用常态指令，装甲只在剧情行动中启用。
	var commands: Dictionary = CONFIG.data["commands"].duplicate(true)
	commands.erase("transform")
	commands["strike"]["label"] = "轻击"
	commands["break"]["label"] = "重击"
	commands["guard"]["label"] = "防守"
	_config = CONFIG.data.merged({"title": title, "enemies": [opponent], "commands": commands}, true)
	_overlay = true
	_stage_time = time_slot
	if background != null:
		_backdrop = background

func _ready() -> void:
	if not _overlay:
		var story_id: String = GameSession.pending_story_battle
		_config = CONFIG.data.merged(STORY_BATTLES.data.get(story_id, {}), true)
		if not story_id.is_empty():
			finished.connect(GameSession.finish_story_battle.bind(story_id))
			GameSession.audio.set_combat(self, true)
	battle.setup(_config)
	_root = UI.create_layer(self)
	_root.name = "BattleUI"
	(_root.get_parent() as CanvasLayer).layer = 40
	_make_screen()
	_refresh()
	command_buttons[0].grab_focus()

func _make_screen() -> void:
	_flat(_root, Rect2(0, 0, 1280, 720), Color("101a24"))
	UI.label(_root, str(_config["title"]), Rect2(34, 44, 670, 45), 32)
	_round = UI.label(_root, "", Rect2(744, 25, 221, 28), 16, UI.MINT)
	_order = UI.label(_root, "", Rect2(744, 54, 390, 31), 15, UI.MUTED)
	return_button = UI.button(_root, "撤离", Rect2(1104, 35, 140, 45), _leave)

	_make_backdrop()
	add_child(_stage)
	_stage.setup(_root, STAGE_FRAME, battle.enemies, not battle.command("transform").is_empty(), _stage_time)
	_hero_portrait = TextureRect.new()
	_hero_portrait.name = "HeroPortrait"
	_hero_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hero_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_hero_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_hero_portrait)
	_hero_portrait.position = HERO_PORTRAIT_FRAME.position
	_hero_portrait.size = HERO_PORTRAIT_FRAME.size
	_make_hero_card()
	for index in battle.enemies.size():
		_make_target_card(index)
	_make_commands()

func _make_backdrop() -> void:
	UI.panel(_root, STAGE_FRAME, Color("101a20"), Color("50697f"), false)
	var crop := Control.new()
	crop.position = STAGE_FRAME.position + Vector2(1, 1)
	crop.size = STAGE_FRAME.size - Vector2(2, 2)
	crop.clip_contents = true
	crop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(crop)
	var backdrop := TextureRect.new()
	backdrop.texture = _backdrop
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crop.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.modulate = Color("6f8297")
	_flat(crop, Rect2(Vector2.ZERO, crop.size), Color("08141d67"))

func _make_hero_card() -> void:
	var card := UI.panel(_root, Rect2(36, STATUS_Y, 315, 95), PANEL_INK, Color("669f9b"), false)
	_hero_name = UI.label(card, "", Rect2(15, 7, 278, 28), 20)
	_hero_health = UI.label(card, "", Rect2(15, 39, 286, 22), 15, UI.MINT)
	_hero_meter = _meter(card, Rect2(16, 66, 198, 8), UI.MINT)
	for index in battle.energy_limit():
		var pip := UI.panel(card, Rect2(233 + index * 18, 63, 12, 12), Color("1c333d"), UI.BORDER, false)
		_pips.append(pip)

func _make_target_card(index: int) -> void:
	# 卡片各占舞台下方一行的位置，选中环与脚部始终留在完整的取景区。
	var x := 666.0 if battle.enemies.size() == 1 else 679.0 + index * 290.0
	var button := UI.button(_root, "", Rect2(x, STATUS_Y, 275, 95), _select.bind(index))
	button.name = "Target%d" % index
	target_buttons.append(button)
	UI.label(button, str(battle.enemies[index]["name"]), Rect2(15, 6, 239, 27), 18)
	var warning := UI.label(button, "", Rect2(15, 35, 244, 22), 15, ORANGE)
	var health := UI.label(button, "", Rect2(15, 56, 245, 20), 13, UI.MUTED)
	var meter := _meter(button, Rect2(15, 80, 245, 5), ORANGE)
	_target_rows.append({"warning": warning, "health": health, "meter": meter})

func _make_commands() -> void:
	var tray := UI.panel(_root, Rect2(36, 581, 1208, 122), PANEL_INK, Color("698592"), false)
	_log = UI.label(tray, str(_config.get("briefing", "敌方的下一招显示在目标卡上。")), Rect2(20, 7, 1168, 30), 17)
	var count := COMMAND_SLOTS.size() if not battle.command("transform").is_empty() else COMMAND_SLOTS.size() - 1
	var spacing := 16.0
	var width := (1160.0 - (count - 1) * spacing) / count
	for index in count:
		var col := index
		var button := UI.button(tray, "", Rect2(20 + index * (width + spacing), 42, width, 70), _choose_slot.bind(col))
		button.name = "Command%d" % (index + 1)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		# 两层文字同属一个按钮，整张指令卡都能点击。
		button.add_theme_color_override("font_color", Color.TRANSPARENT)
		button.add_theme_color_override("font_hover_color", Color.TRANSPARENT)
		button.add_theme_color_override("font_disabled_color", Color.TRANSPARENT)
		button.add_theme_color_override("font_pressed_color", Color.TRANSPARENT)
		button.add_theme_color_override("font_focus_color", Color.TRANSPARENT)
		UI.label(button, "", Rect2(14, 7, 248, 29), 19).name = "Title"
		_command_detail.append(UI.label(button, "", Rect2(14, 37, 248, 24), 14, UI.MUTED))
		command_buttons.append(button)

func _meter(parent: Control, box: Rect2, color: Color) -> ProgressBar:
	var meter := ProgressBar.new()
	meter.show_percentage = false
	meter.add_theme_font_size_override("font_size", 1)
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meter.add_theme_stylebox_override("background", UI.style(Color("22333f"), Color.TRANSPARENT, 4, 0, 0))
	meter.add_theme_stylebox_override("fill", UI.style(color, Color.TRANSPARENT, 4, 0, 0))
	parent.add_child(meter)
	meter.position = box.position
	meter.size = box.size
	return meter

func _flat(parent: Control, rect: Rect2, color: Color) -> void:
	var layer := ColorRect.new()
	layer.position = rect.position
	layer.size = rect.size
	layer.color = color
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(layer)

func _select(index: int) -> void:
	if _busy or battle.phase != Rules.Phase.PLAYER or not battle.is_alive(index):
		return
	_target = index
	_refresh()

func _command_at(index: int) -> String:
	if battle.armored:
		if index == 0:
			return "overload"
		if index == 1:
			return "ram"
	return COMMAND_SLOTS[index]

func _choose_slot(index: int) -> void:
	if _busy or _leaving or index < 0 or index >= command_buttons.size():
		return
	var id := _command_at(index)
	var report := battle.commit(id, _target)
	if report.is_empty():
		return
	_busy = true
	_log.text = _describe_player(report)
	# 击倒的敌人等表现结束后才退场，模型与血条在命中后刷新。
	_lock_controls()
	if id == "transform":
		if not GameSession.pending_story_battle.is_empty() and not _overlay:
			GameSession.tavern.record_combat_event("", "transformed", true)
		_refresh()
	# 变身和装甲出击共享原有演出节奏，结算后回到警戒差分。
	var attack := id not in ["guard"]
	_show_hero_portrait(attack)
	await _stage.show_player(report)
	if _leaving:
		return
	_refresh()
	while battle.phase == Rules.Phase.ENEMY:
		var reaction := battle.step_enemy()
		if reaction.is_empty():
			break
		_log.text = _describe_enemy(reaction)
		await _stage.show_enemy(reaction)
		if _leaving:
			return
		_refresh()
	_busy = false
	_refresh()
	if battle.phase == Rules.Phase.WON or battle.phase == Rules.Phase.LOST:
		_show_result()
	elif battle.phase == Rules.Phase.PLAYER:
		if id == "transform":
			_log.text = "萨姆已就位。装甲吸收值 %d · 现在可以发动过载冲击。" % battle.barrier
		else:
			_log.text += "   /   轮到你行动"
		command_buttons[0].grab_focus()

func _describe_player(report: Dictionary) -> String:
	var parts: PackedStringArray = []
	for hit: Dictionary in report["hits"]:
		var name := str(battle.enemies[int(hit["index"])]["name"])
		if hit["broke"]:
			parts.append("%s：破盾，下一次行动中断" % name)
		elif int(hit["shield"]) > 0:
			parts.append("%s：护盾 −%d" % [name, int(hit["shield"])])
		else:
			parts.append("%s：生命 −%d" % [name, int(hit["damage"])])
	var text := str(report["name"])
	if report["command"] == "guard":
		return text + ("　/　补充装甲并减少本轮伤害" if battle.armored else "　/　蓄能并减少本轮伤害")
	return text if parts.is_empty() else text + "　/　" + "；".join(parts)

func _describe_enemy(report: Dictionary) -> String:
	var name := str(battle.enemies[int(report["index"])]["name"])
	if report["stagger"]:
		return "%s受到破盾影响，取消「%s」" % [name, report["name"]]
	var text := "%s · %s　生命 −%d" % [name, report["name"], int(report["damage"])]
	if int(report["absorbed"]) > 0:
		text += "　装甲吸收 %d" % int(report["absorbed"])
	return text

func _detail(id: String, data: Dictionary) -> String:
	match id:
		"strike": return "%d 伤害  /  %d 护盾伤害  /  蓄能 +%d" % [data["hp"], data["shield"], data["energy"]]
		"break": return "%d 护盾伤害  /  消耗 %d 能量" % [data["shield"], -int(data["energy"])]
		"guard":
			var reduction := roundi(float(_config["rules"]["guard_reduction"]) * 100)
			if battle.armored:
				return "减伤 %d%%  /  补充 %d 装甲" % [reduction, _config["rules"]["armor_guard_recharge"]]
			return "减伤 %d%%  /  蓄能 +%d" % [reduction, data["energy"]]
		"transform": return "消耗 %d 能量  /  立即继续行动" % -int(data["energy"])
		"overload": return "主目标 %d 伤害  /  扩散 %d" % [data["hp"], data["splash_hp"]]
		"ram": return "%d 伤害  /  %d 护盾伤害" % [data["hp"], data["shield"]]
	return ""

func _lock_controls() -> void:
	for button: Button in command_buttons:
		button.disabled = true
	for button: Button in target_buttons:
		button.disabled = true

func _refresh() -> void:
	var alive: Array[bool] = []
	var order: PackedStringArray = []
	var can_act := not _busy and battle.phase == Rules.Phase.PLAYER
	for index in battle.enemies.size():
		alive.append(battle.is_alive(index))
	if not battle.is_alive(_target):
		_target = alive.find(true)
	for index in battle.enemies.size():
		var enemy := battle.enemies[index]
		var row := _target_rows[index]
		var forecast := battle.forecast(index)
		var selected := _target == index
		var frame := Color("ffc17d") if selected else Color("6e8593")
		var fill := Color("273744f4") if selected else PANEL_INK
		target_buttons[index].add_theme_stylebox_override("normal", UI.style(fill, frame, 10, 2 if selected else 1, 0.12))
		target_buttons[index].button_pressed = selected
		target_buttons[index].disabled = not alive[index] or not can_act
		row["warning"].text = "离场" if not alive[index] else "%s · %d 伤害" % [forecast["name"], forecast["damage"]]
		var shield := int(enemy["shield"])
		row["health"].text = "生命 %d/%d%s" % [enemy["hp"], enemy["max_hp"], "   护盾 %d" % shield if shield > 0 else ""]
		row["meter"].max_value = int(enemy["max_hp"])
		row["meter"].value = int(enemy["hp"])
		if alive[index]:
			order.append(str(enemy["name"]))
	_round.text = "第 %02d 回合   /   %s" % [battle.round_number, "敌方行动" if battle.phase == Rules.Phase.ENEMY else "你的行动"]
	if battle.phase in [Rules.Phase.WON, Rules.Phase.LOST]:
		_round.text = "交锋结束"
	_order.text = "你  ›  " + "  ›  ".join(order) if not order.is_empty() else ""
	_hero_name.text = "萨姆  /  装甲形态" if battle.armored else Profile.display_name()
	_hero_health.text = "生命 %d/%d    %s" % [battle.hp, battle.max_hp,
		"装甲 %d" % battle.barrier if battle.armored else "能量 %d/%d" % [battle.energy, battle.energy_limit()]]
	_hero_meter.max_value = battle.max_hp
	_hero_meter.value = battle.hp
	for index in _pips.size():
		_pips[index].visible = not battle.armored
		_pips[index].add_theme_stylebox_override("panel", UI.style(UI.MINT if index < battle.energy else Color("223443"), UI.BORDER, 3, 1, 0))
	for index in command_buttons.size():
		var id := _command_at(index)
		var data := battle.command(id)
		var button := command_buttons[index]
		var armor_online := battle.armored and id == "transform"
		var title := "萨姆在线" if armor_online else "%d   %s" % [index + 1, data["label"]]
		button.text = title
		button.tooltip_text = "本场持续生效" if armor_online else _detail(id, data)
		button.disabled = not can_act or not battle.can_use(id, _target)
		button.get_node("Title").text = title
		button.get_node("Title").modulate.a = 0.54 if button.disabled else 1.0
		_command_detail[index].text = button.tooltip_text
	_stage.sync(battle.armored, _target, alive)
	_show_hero_portrait()

func _show_hero_portrait(attacking: bool = false) -> void:
	var emotion := "combat" if attacking else "alert"
	_hero_portrait.texture = Profile.portrait(Profile.armored_emotion(emotion) if battle.armored else emotion)

func _show_result() -> void:
	result_layer = UI.curtain(_root)
	var panel := UI.panel(result_layer, Rect2(395, 227, 490, 236), PANEL_INK, UI.MINT, true)
	var won := battle.phase == Rules.Phase.WON
	UI.label(panel, "胜利" if won else "失去行动能力", Rect2(28, 25, 440, 60), 39, UI.MINT if won else ORANGE)
	UI.label(panel, "第 %d 回合  ·  剩余生命 %d/%d" % [battle.round_number, battle.hp, battle.max_hp], Rect2(30, 99, 439, 37), 18, UI.MUTED)
	var aftermath := str(_config.get("aftermath", ""))
	if won and not aftermath.is_empty():
		UI.label(panel, aftermath, Rect2(30, 130, 439, 27), 14, UI.MINT)
	var done := UI.button(panel, "继续", Rect2(250, 163, 211, 47), _leave, true)
	if not won and not _overlay:
		retry_button = UI.button(panel, "重试", Rect2(28, 163, 208, 47), _retry)
	return_button.disabled = true
	done.grab_focus()

func _retry() -> void:
	if not is_instance_valid(result_layer):
		return
	result_layer.queue_free()
	result_layer = null
	retry_button = null
	return_button.disabled = false
	battle.setup(_config)
	_target = 0
	_log.text = "选择目标后下达指令。"
	_refresh()
	command_buttons[0].grab_focus()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_leave()
		return
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode >= KEY_1 and key.keycode <= KEY_4 and not is_instance_valid(result_layer):
		get_viewport().set_input_as_handled()
		_choose_slot(key.keycode - KEY_1)

func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	var outcome := "victory" if battle.phase == Rules.Phase.WON else ("defeat" if battle.phase == Rules.Phase.LOST else "withdraw")
	if not _overlay:
		GameSession.audio.set_combat(self, false)
		if GameSession.pending_story_battle.is_empty():
			GameSession.change(GameSession.SHELL)
	finished.emit(outcome)
