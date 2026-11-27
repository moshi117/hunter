extends Panel

const UI := preload("res://interface.gd")
const Bonds := preload("res://world/bond_manager.gd")
const Trade := preload("res://world/trade_manager.gd")
const Registry := preload("res://world/world_registry.gd")
const Art := preload("res://art_library.gd")
const Stage := preload("res://dialogue_stage.gd")
const AiConfig := preload("res://world/ai_config.gd")
const AiChatClient := preload("res://world/ai_chat_client.gd")
const AiSettingsPanel := preload("res://world/ai_settings_panel.gd")

signal ambush_requested(character_id: String, opener: String)

var selected := ""
var contact := ""
var active_tab := "public"
var gift_reaction := false
var body: Control
var reader: Panel
var ai_modal: Control
var chat_box: Panel
var chat_stage: Stage
var chat_log: RichTextLabel
var chat_input: LineEdit
var chat_send_btn: Button
var chat_status: Label
var chat_relation: Label
var chat_client: Node
var chat_emotion := "neutral"
var reader_line: Label
var speaker_label: Label
var reader_button: Button
var reader_art: TextureRect
var reader_stage: Stage
var reader_lines: Array = []
var reader_index := 0
var daily_conversation := false

func setup(person_id: String, nearby_id: String, close: Callable) -> void:
	contact = nearby_id
	selected = person_id if not person_id.is_empty() else Bonds.catalog()["people"].keys()[0]
	active_tab = "night" if Bonds.is_night_contact(selected) else "public"
	UI.porcelain_label(self, "学园羁绊档案", Rect2(28, 19, 250, 42), 27)
	UI.glass_button(self, "AI 接口", Rect2(834, 24, 126, 34), _open_ai_settings)
	UI.glass_button(self, "关闭  Esc", Rect2(974, 24, 112, 34), close)
	_draw(true)

func _draw(focus_left: bool = false) -> void:
	if is_instance_valid(body):
		remove_child(body)
		body.queue_free()
	body = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	body.size = size
	var day: int = GameSession.public_story_day()

	UI.glass_button(body, "校园羁绊 (%d)" % Bonds.catalog()["people"].size(), Rect2(290, 22, 152, 35), _switch_tab.bind("public"), active_tab == "public")
	UI.glass_button(body, "夜间势力与医院 (%d)" % Bonds.night_catalog()["people"].size(), Rect2(452, 22, 194, 35), _switch_tab.bind("night"), active_tab == "night")

	var roster: Dictionary = Bonds.night_catalog()["people"] if active_tab == "night" else Bonds.catalog()["people"]
	if not roster.has(selected) and not roster.is_empty():
		selected = roster.keys()[0]

	var scroll := ScrollContainer.new()
	scroll.position = Vector2(28, 87)
	scroll.size = Vector2(212, 467)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)

	var list_box := VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(list_box)

	var focused: Button
	for id: String in roster:
		var profile: Dictionary = roster[id]
		var label := "%s  ·  Lv.%d" % [profile["name"], GameSession.bonds.level(id)]
		var option := UI.glass_button(list_box, label, Rect2(0, 0, 196, 42), _select.bind(id), selected == id)
		option.custom_minimum_size = Vector2(196, 42)
		option.add_theme_font_size_override("font_size", 14)
		if selected == id:
			focused = option

	var person := Bonds.person(selected)
	var persona_info: Dictionary = AiChatClient.persona(selected)
	var pic := UI.glass(body, Rect2(249, 87, 260, 467), false, 16)
	_add_portrait(pic, person, selected)
	if selected == contact:
		UI.glass_button(body, "日常交谈", Rect2(262, 507, 110, 33), _open_story.bind(1, true), true)
		UI.glass_button(body, "自由对话", Rect2(380, 507, 116, 33), _open_ai_chat, true)
	else:
		UI.glass_button(body, "AI 自由对话", Rect2(274, 507, 210, 33), _open_ai_chat, true)

	var tiers: Array = Bonds.catalog_for(selected)["levels"]
	var points: int = GameSession.bonds.points.get(selected, 0)
	var faction := str(person.get("faction", persona_info.get("faction", "")))
	var heading := "%s   ·   %s" % [person["name"], faction] if not faction.is_empty() else str(person["name"])
	UI.porcelain_label(body, heading, Rect2(537, 78, 548, 38), 25)
	var tier_label := _combat_tier_label(str(persona_info.get("combat_tier", "")))
	var tier_suffix := ("  ·  " + tier_label) if not tier_label.is_empty() else ""
	var rel_text := "%s   /   好感 %d%s" % [GameSession.bonds.relation_label(selected), points, tier_suffix]
	var rel_color := Color("d45b5b") if points < 0 else UI.INK
	UI.porcelain_label(body, rel_text, Rect2(538, 118, 548, 26), 15, rel_color)
	var bar := ProgressBar.new()
	bar.position = Vector2(539, 148)
	bar.size = Vector2(546, 7)
	bar.max_value = float(tiers.back()["min"])
	bar.value = maxf(0.0, float(points))
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", UI.style(Color("c1d5d7"), Color.TRANSPARENT, 5, 0, 0))
	bar.add_theme_stylebox_override("fill", UI.style(Color("79c8aa"), Color.TRANSPARENT, 5, 0, 0))
	body.add_child(bar)

	var dossier_scroll := ScrollContainer.new()
	dossier_scroll.position = Vector2(534, 162)
	dossier_scroll.size = Vector2(558, 304 if selected == contact else 392)
	dossier_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(dossier_scroll)

	var dossier_box := VBoxContainer.new()
	dossier_box.custom_minimum_size = Vector2(540, 0)
	dossier_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier_box.add_theme_constant_override("separation", 10)
	dossier_scroll.add_child(dossier_box)

	var bio_text := str(persona_info.get("persona", person.get("hint", "")))
	if not bio_text.is_empty():
		_add_dossier_section(dossier_box, "角色简介 · 人设", bio_text, UI.INK)

	var speech_text := str(persona_info.get("speech_style", ""))
	if not speech_text.is_empty():
		_add_dossier_section(dossier_box, "性格与语风", speech_text, Color("2b6e68"))

	var tags: Array[String] = []
	for tag: String in person.get("likes", []):
		tags.append(Trade.catalog()["tags"][tag])
	var detail_likes: Array[String] = []
	for lk in persona_info.get("likes", []):
		detail_likes.append(str(lk))
	var like_lines: PackedStringArray = PackedStringArray()
	if not detail_likes.is_empty():
		like_lines.append("日常喜好：" + " · ".join(detail_likes))
	if not tags.is_empty():
		like_lines.append("赠礼加成：" + " · ".join(tags))
	var hint_line := str(person.get("hint", ""))
	if not hint_line.is_empty():
		like_lines.append(hint_line)
	if not like_lines.is_empty():
		_add_dossier_section(dossier_box, "喜好与偏好线索", "\n".join(like_lines), UI.INK)

	var triggers: Array[String] = []
	for trig in persona_info.get("anger_triggers", []):
		triggers.append(str(trig))
	if not triggers.is_empty():
		_add_dossier_section(dossier_box, "忌讳 / 雷点", " · ".join(triggers), Color("a84444"))

	if selected != contact:
		var district := Registry.get_district(int(person["district"]))
		var default_hint := "第 %d 日可在%s见面" % [person["day"], district["short"]] if not GameSession.bonds.contact_available(selected, day) else "前往%s见面，可以当面交谈与送礼。" % district["short"]
		var loc_hint := str(person.get("location_hint", ""))
		var full_loc := ("%s · %s" % [district["short"], loc_hint]) if not loc_hint.is_empty() else default_hint
		_add_dossier_section(dossier_box, "常驻地点", full_loc, Color("2b6e68"))

	var story_header := Label.new()
	story_header.text = "羁绊故事"
	story_header.add_theme_font_size_override("font_size", 16)
	story_header.add_theme_color_override("font_color", UI.INK)
	dossier_box.add_child(story_header)

	var story_grid := GridContainer.new()
	story_grid.columns = 2
	story_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_grid.add_theme_constant_override("h_separation", 12)
	story_grid.add_theme_constant_override("v_separation", 8)
	dossier_box.add_child(story_grid)
	for i in range(tiers.size()):
		var entry := GameSession.bonds.story_entry(selected, i + 1, day)
		var title := "Lv.%d  %s" % [i + 1, entry.get("title", tiers[i]["name"])]
		var story_btn := UI.glass_button(story_grid, title, Rect2(0, 0, 260, 36), _open_story.bind(i + 1, false))
		story_btn.custom_minimum_size = Vector2(260, 36)
		story_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		story_btn.disabled = entry.is_empty()

	if selected == contact:
		_gift_controls()
	if focus_left and is_instance_valid(focused):
		focused.grab_focus()
		scroll.ensure_control_visible.call_deferred(focused)

static func _combat_tier_label(tier: String) -> String:
	match tier:
		"civilian":
			return "学园日常"
		"enforcer":
			return "秩序协勤"
		"esper_sanction":
			return "高危能力者"
		"underworld_assassin":
			return "夜间高危"
	return ""

func _add_dossier_section(parent: VBoxContainer, title: String, content: String, title_color: Color) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", UI.style(Color("f7fbfceb"), Color("cde2e0"), 11, 1, 0.0))
	parent.add_child(card)

	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)

	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 4)
	margin.add_child(col)

	var cap := Label.new()
	cap.text = title
	cap.add_theme_font_size_override("font_size", 14)
	cap.add_theme_color_override("font_color", title_color)
	col.add_child(cap)

	var txt := Label.new()
	txt.text = content
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.clip_text = false
	txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	txt.add_theme_font_size_override("font_size", 13)
	txt.add_theme_color_override("font_color", UI.SOFT_INK)
	col.add_child(txt)

func _switch_tab(tab_name: String) -> void:
	if active_tab == tab_name:
		return
	active_tab = tab_name
	gift_reaction = false
	var roster: Dictionary = Bonds.night_catalog()["people"] if active_tab == "night" else Bonds.catalog()["people"]
	if not roster.is_empty():
		selected = roster.keys()[0]
	_draw(true)

func _select(id: String) -> void:
	selected = id
	gift_reaction = false
	_draw(true)

func _add_portrait(parent: Control, person: Dictionary, person_id: String = "") -> void:
	var level := GameSession.bonds.level(person_id) if not person_id.is_empty() else 1
	var emotion := "smile" if (gift_reaction or level >= 3) else ("think" if level == 2 else "neutral")
	var texture := Art.get_portrait_for_line(
		str(person.get("name", "")), "", Bonds.is_night_contact(person_id), "", "",
		person_id, emotion, str(person.get("portrait", ""))
	)
	if texture != null:
		var pic := _portrait_rect(parent, Rect2(0, 4, 260, 446))
		pic.texture = texture
		if gift_reaction:
			UI.pop_in(pic)
			gift_reaction = false
	else:
		var badge := UI.label(parent, person["name"].substr(0, 2), Rect2(12, 130, 236, 64), 44, UI.PORCELAIN)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var subtitle := str(person.get("faction", "角色档案"))
		var text := UI.label(parent, subtitle, Rect2(12, 204, 236, 26), 15, UI.MINT)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var status := UI.label(parent, "档案已接入 · 立绘待绘", Rect2(12, 236, 236, 26), 12, UI.SOFT_INK)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func _portrait_rect(parent: Control, area: Rect2) -> TextureRect:
	var pic := TextureRect.new()
	pic.position = area.position
	pic.size = area.size
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(pic)
	return pic

func _gift_controls() -> void:
	UI.porcelain_label(body, "当面赠礼", Rect2(538, 474, 540, 24), 16)
	var picker := OptionButton.new()
	picker.position = Vector2(538, 504)
	picker.size = Vector2(410, 41)
	picker.add_theme_stylebox_override("normal", UI.style(UI.PORCELAIN, UI.GLASS_EDGE))
	picker.add_theme_color_override("font_color", UI.INK)
	for id: String in GameSession.trade.inventory:
		var gain := GameSession.bonds.gift_value(selected, id)
		picker.add_item("%s  ×%d  ·  好感 +%d" % [Trade.item(id)["name"], GameSession.trade.quantity(id), gain])
		picker.set_item_metadata(picker.item_count - 1, id)
	body.add_child(picker)
	if picker.item_count == 0:
		picker.add_item("背包里还没有礼物")
		picker.disabled = true
	picker.select(0)
	var gift := UI.glass_button(body, "送出", Rect2(960, 504, 125, 41), func() -> void:
		var id: String = picker.get_selected_metadata()
		if GameSession.give_bond_gift(selected, id):
			gift_reaction = true
			_draw(true)
	, true)
	gift.disabled = picker.disabled or int(GameSession.bonds.points.get(selected, 0)) >= int(Bonds.catalog()["levels"].back()["min"])

func _open_story(tier: int, conversation: bool) -> void:
	var entry := GameSession.bonds.story_entry(selected, tier, GameSession.public_story_day(), true)
	if entry.is_empty():
		return
	remove_child(body)
	body.queue_free()
	body = null
	reader = UI.glass(self, Rect2(26, 82, 1062, 483), true, 15)
	reader.z_index = 1
	reader.add_theme_stylebox_override("panel", UI.style(Color("edf6f4"), UI.GLASS_EDGE, 15, 1, 0.09))
	reader_stage = Stage.new()
	var reader_area := Rect2(16, 12, 265, 456)
	reader_stage.setup(reader, null, [reader_area, reader_area], false)
	reader_art = reader_stage.portraits[1]
	UI.porcelain_label(reader, entry["title"], Rect2(301, 49, 700, 36), 23)
	speaker_label = UI.porcelain_label(reader, "", Rect2(301, 128, 708, 30), 16, UI.SOFT_INK)
	reader_line = UI.porcelain_label(reader, "", Rect2(301, 177, 704, 114), 22)
	reader_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reader_button = UI.glass_button(reader, "", Rect2(857, 400, 161, 40), _next_line, true)
	reader_lines = entry["lines"]
	reader_index = 0
	daily_conversation = conversation
	_render_line()
	reader_button.grab_focus()

func _render_line() -> void:
	var line: Dictionary = reader_lines[reader_index]
	speaker_label.text = line["speaker"]
	reader_line.text = line["text"]
	var cast := Bonds.person(line["character_id"])
	var texture := Art.portrait_for_entry(line, "", str(cast.get("portrait", "")))
	reader_stage.show_speaker(line["speaker"], texture, Art.line_emotion(line), line["character_id"], 1)
	reader_button.text = "返回档案" if reader_index + 1 == reader_lines.size() else "继续"

func _next_line() -> void:
	reader_index += 1
	if reader_index < reader_lines.size():
		_render_line()
		return
	if daily_conversation:
		if Bonds.is_night_contact(selected):
			GameSession.record_classified_conversation(reader_lines, GameSession.public_story_day())
		else:
			GameSession.record_public_conversation(reader_lines, GameSession.public_story_day())
	remove_child(reader)
	reader.queue_free()
	_draw(true)

func _exit_tree() -> void:
	if is_instance_valid(chat_client):
		chat_client.cancel()

func _open_ai_settings() -> void:
	if is_instance_valid(ai_modal):
		return
	var host: Control = get_parent() as Control
	if not is_instance_valid(host):
		host = self
	ai_modal = AiSettingsPanel.open_in(host, func() -> void:
		ai_modal = null
		if is_instance_valid(chat_status):
			chat_status.text = "接口配置已更新（%s）" % str(AiConfig.load_config().get("model", "")) if AiConfig.is_configured() else "请先点击右上角「接口设置」填入 API Key。"
	)

func has_sub_modal() -> bool:
	return is_instance_valid(ai_modal) or is_instance_valid(chat_box) or is_instance_valid(reader)

func handle_cancel() -> bool:
	if is_instance_valid(ai_modal):
		ai_modal.close()
		ai_modal = null
		return true
	if is_instance_valid(chat_box):
		_close_ai_chat()
		return true
	if is_instance_valid(reader):
		remove_child(reader)
		reader.queue_free()
		reader = null
		_draw(true)
		return true
	return false

func _open_ai_chat() -> void:
	if is_instance_valid(chat_box):
		return
	if not is_instance_valid(chat_client):
		chat_client = AiChatClient.new()
		chat_client.replied.connect(_on_ai_replied)
		chat_client.failed.connect(_on_ai_failed)
		add_child(chat_client)
	if is_instance_valid(body):
		remove_child(body)
		body.queue_free()
		body = null

	var person := Bonds.person(selected)
	var cname := str(person.get("name", selected))
	chat_emotion = "neutral"

	chat_box = UI.glass(self, Rect2(26, 82, 1062, 483), true, 15)
	chat_box.z_index = 1
	chat_box.add_theme_stylebox_override("panel", UI.style(Color("edf6f4"), UI.GLASS_EDGE, 15, 1, 0.09))

	chat_stage = Stage.new()
	var area := Rect2(16, 12, 265, 456)
	chat_stage.setup(chat_box, null, [area, area], false)
	_refresh_chat_portrait()

	UI.porcelain_label(chat_box, "%s  ·  自由对话" % cname, Rect2(301, 18, 360, 34), 22)
	chat_relation = UI.porcelain_label(chat_box, "", Rect2(301, 52, 420, 24), 14, UI.SOFT_INK)
	_refresh_chat_relation()
	UI.glass_button(chat_box, "接口设置", Rect2(746, 20, 134, 34), _open_ai_settings)
	UI.glass_button(chat_box, "返回档案", Rect2(890, 20, 140, 34), _close_ai_chat)

	var log_frame := UI.glass(chat_box, Rect2(301, 84, 729, 294), false, 12)
	chat_log = RichTextLabel.new()
	chat_log.bbcode_enabled = true
	chat_log.scroll_following = true
	chat_log.selection_enabled = true
	chat_log.position = Vector2(14, 10)
	chat_log.size = Vector2(701, 274)
	chat_log.add_theme_color_override("default_color", UI.INK)
	chat_log.add_theme_font_size_override("normal_font_size", 15)
	log_frame.add_child(chat_log)

	chat_status = UI.porcelain_label(chat_box, "", Rect2(301, 384, 729, 22), 13, UI.SOFT_INK)
	if not AiConfig.is_configured():
		chat_status.text = "尚未配置 API Key，请先点击右上角「接口设置」填入密钥与接口地址。"
	else:
		chat_status.text = "当前模型：%s · 对话将依据角色人设实时影响好感度" % str(AiConfig.load_config().get("model", ""))

	chat_input = LineEdit.new()
	chat_input.position = Vector2(301, 412)
	chat_input.size = Vector2(582, 42)
	chat_input.placeholder_text = "输入你想对%s说的话（回车发送）…" % cname
	chat_input.add_theme_stylebox_override("normal", UI.style(UI.PORCELAIN, UI.GLASS_EDGE, 10))
	chat_input.add_theme_stylebox_override("focus", UI.style(UI.PORCELAIN, UI.MINT, 10, 2))
	chat_input.add_theme_color_override("font_color", UI.INK)
	chat_input.add_theme_color_override("font_placeholder_color", UI.SOFT_INK)
	chat_input.add_theme_font_size_override("font_size", 15)
	chat_input.text_submitted.connect(func(_t: String) -> void: _send_ai_chat())
	chat_box.add_child(chat_input)

	chat_send_btn = UI.glass_button(chat_box, "发送", Rect2(896, 412, 134, 42), _send_ai_chat, true)
	_populate_chat_log(cname)
	chat_input.grab_focus()

func _close_ai_chat() -> void:
	if is_instance_valid(chat_client):
		chat_client.cancel()
	if is_instance_valid(chat_box):
		remove_child(chat_box)
		chat_box.queue_free()
		chat_box = null
	_draw(true)

func _refresh_chat_portrait() -> void:
	if not is_instance_valid(chat_stage):
		return
	var cast := Bonds.person(selected)
	var cname := str(cast.get("name", ""))
	var texture := Art.get_portrait_for_line(
		cname, "", Bonds.is_night_contact(selected), "", "",
		selected, chat_emotion, str(cast.get("portrait", ""))
	)
	chat_stage.show_speaker(cname, texture, chat_emotion, selected, 1)

func _refresh_chat_relation() -> void:
	if not is_instance_valid(chat_relation):
		return
	var pts: int = GameSession.bonds.points.get(selected, 0)
	chat_relation.text = "%s   /   当前好感 %d" % [GameSession.bonds.relation_label(selected), pts]
	chat_relation.add_theme_color_override("font_color", Color("c94a4a") if pts < 0 else UI.SOFT_INK)

func _populate_chat_log(cname: String) -> void:
	if not is_instance_valid(chat_log):
		return
	chat_log.clear()
	var history := GameSession.bonds.get_chat(selected)
	if history.is_empty():
		var persona_info := AiChatClient.persona(selected)
		var hint := str(persona_info.get("speech_style", ""))
		chat_log.append_text("[color=#55707a]（自由对话已连接 · %s：%s）[/color]\n" % [cname, hint if not hint.is_empty() else "可自由输入台词。"])
		return
	for turn in history:
		if not (turn is Dictionary):
			continue
		var role := str(turn.get("role", "user"))
		var text := str(turn.get("content", ""))
		if role == "user":
			chat_log.append_text("[color=#1d6b66][b]久世律：[/b][/color]%s\n" % text)
		else:
			chat_log.append_text("[color=#1f303c][b]%s：[/b][/color]%s\n" % [cname, text])

func _send_ai_chat() -> void:
	if not is_instance_valid(chat_input) or not is_instance_valid(chat_send_btn):
		return
	var text := chat_input.text.strip_edges()
	if text.is_empty():
		return
	if not AiConfig.is_configured():
		chat_status.text = "尚未填写 API Key，请先点击「接口设置」。"
		_open_ai_settings()
		return
	var cname := str(Bonds.person(selected).get("name", selected))
	var history := GameSession.bonds.get_chat(selected)
	var ctx := {
		"district_name": Registry.get_district(GameSession.current_open_district).get("name", "第七学区"),
		"time_label": "深夜" if Bonds.is_night_contact(selected) else "学园时段",
		"weather_label": "清朗",
		"relation": GameSession.bonds.relation_label(selected),
		"points": GameSession.bonds.points.get(selected, 0),
	}
	chat_input.set_meta("pending_user_text", text)
	chat_input.text = ""
	chat_input.editable = false
	chat_send_btn.disabled = true
	chat_status.text = "正在等待 %s 回应…" % cname
	chat_log.append_text("[color=#1d6b66][b]久世律：[/b][/color]%s\n" % text)
	var err: Error = chat_client.send_message(selected, text, ctx, history)
	if err != OK:
		_on_ai_failed("请求发送失败 (%s)" % error_string(err))

func _on_ai_replied(result: Dictionary) -> void:
	if not is_instance_valid(chat_box):
		return
	var cname := str(Bonds.person(selected).get("name", selected))
	var user_text := str(chat_input.get_meta("pending_user_text", "")) if is_instance_valid(chat_input) else ""
	var reply := str(result.get("reply", "……"))
	var emo := str(result.get("emotion", "neutral"))
	var delta := int(result.get("affection_delta", 0))
	var intent := str(result.get("intent", "normal"))
	var reason := str(result.get("reason", ""))

	if not user_text.is_empty():
		GameSession.bonds.append_chat(selected, "user", user_text)
	GameSession.bonds.append_chat(selected, "assistant", reply)
	if delta != 0:
		GameSession.adjust_bond_points(selected, delta, reason)

	chat_emotion = emo
	_refresh_chat_portrait()
	_refresh_chat_relation()

	chat_log.append_text("[color=#1f303c][b]%s：[/b][/color]%s\n" % [cname, reply])
	if delta > 0:
		chat_log.append_text("[color=#2d8f6f]  ▲ 好感 +%d（%s）[/color]\n" % [delta, reason if not reason.is_empty() else "交谈顺利"])
	elif delta < 0:
		chat_log.append_text("[color=#c94a4a]  ▼ 好感 %d（%s）[/color]\n" % [delta, reason if not reason.is_empty() else "触及忌讳"])

	var hostile_ambush: bool = (intent == "ambush") or (delta < 0 and GameSession.bonds.is_hostile(selected) and GameSession.bonds.is_ambush_ready(selected))
	if hostile_ambush:
		chat_status.text = "⚠ 对方杀意已起，准备迎战！"
		var target_id := selected
		await get_tree().create_timer(0.85).timeout
		if is_instance_valid(self) and is_inside_tree():
			ambush_requested.emit(target_id, reply)
		return

	chat_status.text = "情绪：%s · 好感 %d" % [emo, GameSession.bonds.points.get(selected, 0)]
	if is_instance_valid(chat_input):
		chat_input.editable = true
		chat_input.grab_focus()
	if is_instance_valid(chat_send_btn):
		chat_send_btn.disabled = false

func _on_ai_failed(message: String) -> void:
	if not is_instance_valid(chat_box):
		return
	chat_status.text = "连接异常：" + message
	chat_log.append_text("[color=#c94a4a]（通讯中断：%s）[/color]\n" % message)
	if is_instance_valid(chat_input):
		chat_input.editable = true
	if is_instance_valid(chat_send_btn):
		chat_send_btn.disabled = false
