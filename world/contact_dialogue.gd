extends Control

const Protagonist := preload("res://protagonist_profile.gd")

const UI := preload("res://interface.gd")
const Stage := preload("res://dialogue_stage.gd")
const Art := preload("res://art_library.gd")
const Bonds := preload("res://world/bond_manager.gd")
const Appointments := preload("res://world/appointments.gd")
const CityLife := preload("res://world/city_life.gd")
const Trade := preload("res://world/trade_manager.gd")
const Registry := preload("res://world/world_registry.gd")
const AiConfig := preload("res://world/ai_config.gd")
const AiChatClient := preload("res://world/ai_chat_client.gd")
const Topics := preload("res://world/conversation_topics.gd")
const AiSettingsPanel := preload("res://world/ai_settings_panel.gd")
const TavernReactions := preload("res://world/tavern_reactions.gd")
const CityEncounters := preload("res://world/city_encounters.gd")
const MAX_DYNAMIC_REPLY := 1000
const PLAYER_ACTION_EMOTIONS := {"pause": "shy", "gaze": "think", "tease": "shy", "drink": "smile", "probe": "alert"}

signal closed
signal ambush_requested(character_id: String, opener: String)

var char_id := ""
var weather_id := "clear"
var mode := "hub"
var reaction_line := ""
var confirm_break := false
var close_cb: Callable

var stage: Stage
var card: Panel
var header_box: Control
var content_box: Control
var ai_modal: Control

var story_lines: Array = []
var story_index := 0
var story_daily := false
var story_speaker: Label
var story_text: Label
var story_next_btn: Button

var chat_client: Node
var chat_log: RichTextLabel
var chat_status: Label
var chat_input: LineEdit
var chat_send_btn: Button
var chat_emotion := "neutral"
var pending_chat_text := ""
var pending_action: Dictionary = {}
var action_buttons: Array[Button] = []
var action_strip: Control
var online_available: Callable = AiConfig.is_configured
var reply_choices: Array[String] = []
var reply_strip: Control
var topic_choices: Array[Dictionary] = []
var topic: Dictionary = {}
var topic_follow: Dictionary = {}
var topic_page := 0
var topic_list_page := 0
var topic_extra_index := -1
var topic_card: Label
var topic_reply: Label
var topic_suffix: Label
var topic_buttons: Control

func setup(parent: Node, p_char_id: String, p_close_cb: Callable = Callable(), inherited_theme: Theme = null) -> void:
	char_id = p_char_id
	close_cb = p_close_cb
	parent.add_child(self)
	if inherited_theme != null:
		theme = inherited_theme
	elif parent is Control and (parent as Control).theme != null:
		theme = (parent as Control).theme
	else:
		var body_font := SystemFont.new()
		body_font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
		var fallback := Theme.new()
		fallback.default_font = body_font
		theme = fallback
	z_index = 12
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	stage = Stage.new()
	var backdrop: Texture2D = null if GameSession.display_settings.live_dialogue else Art.get_scene_backdrop("city")
	stage.setup(self, backdrop)
	_show_idle_portraits()
	reaction_line = GameSession.tavern.contact_arrived(char_id)

	card = UI.glass(self, Rect2(148, 446, 984, 242), true, 18)
	card.z_index = 1
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.add_theme_stylebox_override("panel", UI.style(Color("eef7f5f4"), UI.GLASS_EDGE, 18, 1, 0.14))

	header_box = Control.new()
	header_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_box.size = Vector2(984, 50)
	card.add_child(header_box)

	content_box = Control.new()
	content_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_box.position = Vector2(0, 50)
	content_box.size = Vector2(984, 192)
	card.add_child(content_box)

	_rebuild_header()
	_set_mode("hub")


func _exit_tree() -> void:
	if is_instance_valid(chat_client):
		chat_client.cancel()

func _person() -> Dictionary:
	return Bonds.person(char_id)

func _default_emotion() -> String:
	var pts: int = int(GameSession.bonds.points.get(char_id, 0))
	if pts <= -20:
		return "angry"
	if pts >= 32:
		return "smile"
	return "neutral"

func _show_idle_portraits(npc_emotion: String = "", player_emotion: String = "") -> void:
	if not is_instance_valid(stage):
		return
	var person := _person()
	var cname := str(person.get("name", char_id))
	var emo := npc_emotion if not npc_emotion.is_empty() else _default_emotion()
	if player_emotion.is_empty():
		player_emotion = "alert" if emo in ["angry", "serious"] else ("smile" if emo in ["smile", "laugh"] else "neutral")
	var npc_tex := Art.get_portrait_for_line(cname, "", Bonds.is_night_contact(char_id), "", "", char_id, emo, str(person.get("portrait", "")))
	stage.show_speaker(cname, npc_tex, emo, char_id, 1)
	_show_player_portrait(player_emotion)

func _show_player_portrait(emotion: String) -> void:
	stage.present(0, Protagonist.portrait(emotion), 0.90, false, "neutral")

func _clear_children(container: Node) -> void:
	if not is_instance_valid(container):
		return
	for ch in container.get_children():
		container.remove_child(ch)
		ch.queue_free()

func _rebuild_header() -> void:
	_clear_children(header_box)
	var person := _person()
	var cname := str(person.get("name", char_id))
	var pts: int = int(GameSession.bonds.points.get(char_id, 0))
	var rel_prof := Bonds.relation_profile(char_id)

	var epithet := str(rel_prof.get("title", ""))
	var title_text := "%s  ·  %s" % [cname, epithet] if not epithet.is_empty() else cname
	UI.porcelain_label(header_box, title_text, Rect2(26, 12, 310, 32), 20)

	var badge_bg := Color("d6f5e8f0") if pts >= 32 else (Color("f8d9d9f0") if pts <= -20 else Color("dfecefEE"))
	var badge_ink := Color("1f7559") if pts >= 32 else (Color("a83232") if pts <= -20 else UI.INK)
	UI.pill(header_box, GameSession.bonds.relation_label(char_id), Rect2(344, 14, 184, 26), badge_bg, badge_ink)

	var f_lbl := UI.porcelain_label(header_box, GameSession.dual_identity_memory.ui_badge(char_id), Rect2(530, 14, 300, 26), 13, UI.SOFT_INK)
	f_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	UI.glass_button(header_box, "结束交谈  Esc", Rect2(844, 12, 114, 32), close)

func _greeting_text() -> String:
	if not reaction_line.is_empty():
		return reaction_line
	var person := _person()
	var cname := str(person.get("name", char_id))
	var pts: int = int(GameSession.bonds.points.get(char_id, 0))
	if pts <= -20:
		return "%s正冷眼打量着你。此刻双方气氛紧张，适合先递交赔礼缓和关系，或保持距离。" % cname
	var memory := Appointments.summary(GameSession.appointments, char_id)
	if not memory.is_empty():
		return "%s\n%s" % [Appointments.contact(char_id)["after"], memory]
	var job: Dictionary = CityLife.activity("research")
	if GameSession.city_life_unlocked() and char_id == str(job.get("contact", "")):
		var state: Dictionary = GameSession.city_activity_status("research")
		var feedback: Dictionary = job["feedback"]
		return "%s：%s  %s" % [cname, feedback[state["code"]], state["label"]]
	if pts >= 32:
		return "%s看到你走近，神情自然缓和下来。「正好有空，有什么想聊的，还是打算边走边说？」" % cname
	var hint := str(person.get("hint", "")).strip_edges()
	if not hint.is_empty():
		return "与%s面对面站定在街边。%s" % [cname, hint]
	return "与%s打了个照面，可以日常交谈、自由对话或送出一份合适的小礼物。" % cname

func _set_mode(next_mode: String) -> void:
	if mode == "ai_chat" and is_instance_valid(chat_client):
		chat_client.cancel()
	pending_chat_text = ""
	pending_action.clear()
	mode = next_mode
	_clear_children(content_box)
	action_buttons.clear()
	action_strip = null
	chat_log = null
	chat_status = null
	chat_input = null
	chat_send_btn = null
	reply_strip = null
	var expanded := mode in ["topics", "ai_chat"]
	card.size.y = 338.0 if expanded else (286.0 if mode == "hub" else 242.0)
	card.position.y = 688.0 - card.size.y
	content_box.size.y = card.size.y - 50.0
	story_speaker = null
	story_text = null
	story_next_btn = null

	match mode:
		"hub":
			_build_hub()
		"topics":
			_build_topics()
		"story":
			_render_story_ui()
		"ai_chat":
			_build_ai_chat()
		"gift":
			_build_gift()
		"episodes":
			_build_episodes()
		"appointment":
			_build_appointment()

func _build_hub() -> void:
	var msg := UI.porcelain_label(content_box, _greeting_text(), Rect2(26, 6, 932, 66), 17, UI.INK)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	var talk_btn := UI.glass_button(content_box, "找个话题", Rect2(26, 134, 146, 40), _open_topics, true)
	var entry_topics := _local_topics()
	var first_topic: Button
	for index in mini(3, entry_topics.size()):
		var entry: Dictionary = entry_topics[index]
		var title := Topics.label_prefix(entry) + str(entry["label"])
		var option := UI.glass_button(content_box, title, Rect2(26 + index * 254, 82, 242, 38), _open_direct_topic.bind(entry))
		if index == 0:
			first_topic = option
	UI.glass_button(content_box, "日常交谈", Rect2(788, 82, 170, 38), _start_story.bind(1, true))
	UI.glass_button(content_box, "AI 自由对话", Rect2(184, 134, 152, 40), func() -> void:
		confirm_break = false
		_set_mode("ai_chat")
	)
	UI.glass_button(content_box, "赠送礼物", Rect2(348, 134, 132, 40), func() -> void:
		confirm_break = false
		_set_mode("gift")
	)
	UI.glass_button(content_box, "羁绊剧情", Rect2(492, 134, 132, 40), func() -> void:
		confirm_break = false
		_set_mode("episodes")
	)

	var pts: int = int(GameSession.bonds.points.get(char_id, 0))
	if pts <= -20:
		var peace_btn := UI.glass_button(content_box, "递交赔礼和解 (¥200)", Rect2(636, 134, 200, 40), func() -> void:
			var res: Dictionary = GameSession.broker_peace(char_id, 200)
			reaction_line = str(res.get("message", ""))
			_rebuild_header()
			_show_idle_portraits()
			_set_mode("hub")
		)
		peace_btn.disabled = GameSession.trade.credits < 200
	elif confirm_break:
		UI.glass_button(content_box, "确认决裂", Rect2(636, 134, 114, 40), func() -> void:
			confirm_break = false
			var res: Dictionary = GameSession.declare_estrangement(char_id)
			reaction_line = str(res.get("message", ""))
			_rebuild_header()
			_show_idle_portraits("angry")
			_set_mode("hub")
		)
		UI.glass_button(content_box, "取消", Rect2(760, 134, 80, 40), func() -> void:
			confirm_break = false
			_set_mode("hub")
		)
	else:
		UI.glass_button(content_box, "决裂", Rect2(636, 134, 96, 40), func() -> void:
			confirm_break = true
			_set_mode("hub")
		)

	if not confirm_break and pts > -20 and GameSession.can_book_appointment(char_id):
		var booked := not Appointments.booking(GameSession.appointments, char_id).is_empty()
		UI.glass_button(content_box, "改期" if booked else "约个时间", Rect2(744, 134, 138, 40), _set_mode.bind("appointment"))
	_build_action_strip(186)
	if is_instance_valid(first_topic):
		first_topic.grab_focus()
	else:
		talk_btn.grab_focus()

func _topic_progress() -> Dictionary:
	return {"bond_level": GameSession.bonds.level(char_id), "records": GameSession.contact_revisits,
		"appointments": GameSession.appointments.get("memories", {})}

func _local_topics() -> Array[Dictionary]:
	var choices := Topics.available(char_id, GameSession.current_open_district, GameSession.city_calendar.day_offset,
		weather_id, GameSession.city_calendar.time_slot(), _topic_progress())
	var revisits: Array[Dictionary] = GameSession.pending_contact_revisits(char_id)
	if not revisits.is_empty():
		choices.insert(mini(2, choices.size()), revisits[0])
		choices.resize(mini(choices.size(), Topics.MENU_CHOICES))
	var private_topic: Dictionary = GameSession.terminal_threads.contact_topic(char_id)
	if not private_topic.is_empty():
		choices.push_front(private_topic)
		choices.resize(mini(choices.size(), Topics.MENU_CHOICES))
	return choices

func _open_topics() -> void:
	confirm_break = false
	topic_choices = _local_topics()
	var library := Topics.library(char_id, GameSession.current_open_district, GameSession.city_calendar.day_offset,
		weather_id, GameSession.city_calendar.time_slot(), _topic_progress())
	library.append_array(GameSession.pending_contact_revisits(char_id))
	for entry in library:
		if entry not in topic_choices:
			topic_choices.append(entry)
	topic_list_page = 0
	topic = {}
	topic_follow = {}
	topic_page = 0
	_set_mode("topics")

func _open_direct_topic(entry: Dictionary) -> void:
	confirm_break = false
	topic = entry
	topic_follow = {}
	topic_page = 1
	_set_mode("topics")

func _build_topics() -> void:
	topic_suffix = UI.porcelain_label(content_box, "", Rect2(26, 2, 926, 24), 13, UI.SOFT_INK)
	topic_card = UI.porcelain_label(content_box, "", Rect2(26, 27, 932, 25), 15, UI.SOFT_INK)
	topic_reply = UI.porcelain_label(content_box, "", Rect2(26, 56, 932, 65), 18, UI.INK)
	topic_reply.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	topic_reply.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	topic_buttons = Control.new()
	topic_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_box.add_child(topic_buttons)
	_draw_topic_turn()

func _draw_topic_turn() -> void:
	_clear_children(topic_buttons)
	topic_suffix.text = "话题" if topic_page == 0 else str(topic["label"])
	topic_card.text = ""
	var options: Array[Dictionary] = []
	if topic_page > 0 and Topics.is_extended(topic):
		var rounds: int = 3 + (topic_follow.get("extra", []) as Array).size()
		var turn_index := clampi(topic_extra_index + 3, 1, rounds) if topic_page == 2 else (1 if topic_page == 1 else rounds)
		if topic_page == 1:
			topic_suffix.text = "长谈 · " + topic_suffix.text
		else:
			topic_suffix.text += "  ·  %d / %d" % [turn_index, rounds]
	match topic_page:
		0:
			topic_reply.text = "想从哪件事聊起？"
			stage.show_speaker(Protagonist.display_name(), Protagonist.portrait(), "neutral", Protagonist.FIREFLY_ID, 0)
			var first_index := topic_list_page * Topics.MENU_CHOICES
			for entry in topic_choices.slice(first_index, first_index + Topics.MENU_CHOICES):
				var prefix := Topics.label_prefix(entry)
				if prefix.is_empty() and Topics.is_extended(entry):
					prefix = "长谈 · "
				options.append({"label": prefix + str(entry["player"]), "action": _begin_topic.bind(entry)})
		1:
			topic_card.text = (Protagonist.display_name() + "  ·  ") + str(topic["player"])
			topic_reply.text = topic["reply"]
			if topic["follows"].is_empty():
				options.append({"label": "聊完这件事", "action": _finish_revisit})
			else:
				for next: Dictionary in topic["follows"]:
					options.append({"label": next["player"], "action": _follow_topic.bind(next)})
		2:
			var extra: Array = topic_follow.get("extra", [])
			var turn: Dictionary = topic_follow if topic_extra_index < 0 else extra[topic_extra_index]
			topic_card.text = (Protagonist.display_name() + "  ·  ") + str(turn["player"])
			topic_reply.text = turn["reply"]
			var next_index := topic_extra_index + 1
			if next_index < extra.size():
				options.append({"label": extra[next_index]["player"], "action": _step_topic_extra.bind(next_index)})
			else:
				options.append({"label": "继续听", "action": _finish_topic})
		_:
			topic_reply.text = topic_follow["end"]
			if topic.has("revisit_id"):
				var saved: Dictionary = GameSession.contact_revisits.get(char_id, {}).get(topic["revisit_id"], {})
				if not saved.is_empty():
					topic_card.text = str(topic["follows"][saved["branch"]].get("lead", ""))
					if not topic_card.text.is_empty() and topic["follows"][saved["branch"]] != topic_follow:
						topic_card.text += "（沿用首次决定）"
	if topic_page > 0:
		var player_emotion := Art.infer_emotion(topic_card.text)
		_show_idle_portraits(Art.infer_emotion(topic_reply.text), player_emotion)
	var first: Button
	for index in options.size():
		var option := UI.glass_button(topic_buttons, "%d  %s" % [index + 1, options[index]["label"]],
			Rect2(26, 125 + index * 41, 932, 35), options[index]["action"], index == 0)
		if index == 0:
			first = option
	var change := UI.glass_button(topic_buttons, "换个话题", Rect2(26, 251, 132, 34), _open_topics)
	change.disabled = topic_page == 0
	if topic_page == 0 and topic_choices.size() > Topics.MENU_CHOICES:
		var pages := ceili(float(topic_choices.size()) / Topics.MENU_CHOICES)
		var previous := UI.glass_button(topic_buttons, "上一页", Rect2(170, 251, 104, 34), _step_topic_list.bind(-1))
		previous.disabled = topic_list_page == 0
		var page := UI.porcelain_label(topic_buttons, "%d / %d" % [topic_list_page + 1, pages], Rect2(278, 251, 74, 34), 14)
		page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var next := UI.glass_button(topic_buttons, "下一页", Rect2(356, 251, 104, 34), _step_topic_list.bind(1))
		next.disabled = topic_list_page == pages - 1
	var back := UI.glass_button(topic_buttons, "返回人物交谈", Rect2(676, 251, 132, 34), func() -> void:
		_show_idle_portraits()
		_set_mode("hub")
	)
	UI.glass_button(topic_buttons, "告别", Rect2(820, 251, 138, 34), close)
	if is_instance_valid(first):
		first.grab_focus()
	elif topic_page > 0:
		change.grab_focus()
	else:
		back.grab_focus()

func _step_topic_list(direction: int) -> void:
	topic_list_page += direction
	_draw_topic_turn()

func _begin_topic(entry: Dictionary) -> void:
	topic = entry
	topic_page = 1
	_draw_topic_turn()

func _follow_topic(entry: Dictionary) -> void:
	topic_follow = entry
	topic_extra_index = -1
	topic_page = 2
	_draw_topic_turn()

func _step_topic_extra(index: int) -> void:
	topic_extra_index = index
	_draw_topic_turn()

func _finish_topic() -> void:
	if topic.has("revisit_id"):
		var follows: Array = topic["follows"]
		GameSession.queue_contact_revisit(char_id, topic["revisit_id"], follows.find(topic_follow))
	topic_page = 3
	_draw_topic_turn()

func _finish_revisit() -> void:
	if GameSession.finish_contact_revisit(char_id, topic["revisit_id"]):
		_open_topics()
	else:
		topic_suffix.text = "交谈进度暂未保存，可以再试一次。"

func _build_appointment() -> void:
	var options: Array[Dictionary] = GameSession.appointment_options(char_id)
	var spec := Appointments.contact(char_id)
	var current := Appointments.booking(GameSession.appointments, char_id)
	var line: String = spec["invite"]
	if not current.is_empty():
		line = "原约在 %s · %s" % [Appointments.label(spec, current), spec["location"]]
	if options.is_empty():
		line += "\n暂时没有合适的空档。"
	var desc := UI.porcelain_label(content_box, line, Rect2(26, 6, 932, 76), 18, UI.INK)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var back := UI.glass_button(content_box, "返回", Rect2(807, 134, 151, 40), _set_mode.bind("hub"))
	var first := back
	for index in options.size():
		var slot := options[index]
		var x := 26 + (index % 2) * 383
		var y := 90 + floori(float(index) / 2.0) * 44
		var button := UI.glass_button(content_box, slot["label"], Rect2(x, y, 366, 40), func() -> void:
			var result: Dictionary = GameSession.schedule_appointment(char_id, slot["day"], slot["minute"])
			reaction_line = str(result.get("reply", result.get("message", "")))
			_set_mode("hub")
		, index == 0)
		if index == 0:
			first = button
	first.grab_focus()

func _start_story(tier: int, is_daily: bool) -> void:
	var entry := GameSession.bonds.story_entry(char_id, tier, GameSession.public_story_day(), true)
	if entry.is_empty():
		reaction_line = "这一段交谈目前尚未解锁。"
		_set_mode("hub")
		return
	story_lines = entry.get("lines", [])
	if story_lines.is_empty():
		_set_mode("hub")
		return
	story_index = 0
	story_daily = is_daily
	_set_mode("story")

func _render_story_ui() -> void:
	story_speaker = UI.porcelain_label(content_box, "", Rect2(26, 2, 520, 26), 16, UI.SOFT_INK)
	story_text = UI.porcelain_label(content_box, "", Rect2(26, 32, 932, 88), 19, UI.INK)
	story_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	UI.glass_button(content_box, "返回", Rect2(692, 134, 114, 40), func() -> void:
		_show_idle_portraits()
		_set_mode("hub")
	)
	story_next_btn = UI.glass_button(content_box, "", Rect2(818, 134, 140, 40), _next_story_line, true)
	_render_story_line()
	story_next_btn.grab_focus()

func _render_story_line() -> void:
	var line: Dictionary = story_lines[story_index]
	var speaker := str(line.get("speaker", ""))
	var text := str(line.get("text", ""))
	var cid := str(line.get("character_id", ""))
	var emo := Art.line_emotion(line)
	story_speaker.text = speaker
	story_text.text = text

	var fallback_file := str(_person().get("portrait", "")) if cid == char_id else ""
	var texture := Art.portrait_for_entry(line, "", fallback_file)
	var side := 0 if Protagonist.is_player(speaker, cid) else 1
	stage.show_speaker(speaker, texture, "neutral" if side == 0 else emo, cid, side)
	story_next_btn.text = "完成" if story_index + 1 >= story_lines.size() else "继续  E"

func _next_story_line() -> void:
	story_index += 1
	if story_index < story_lines.size():
		_render_story_line()
		return
	if story_daily:
		if Bonds.is_night_contact(char_id):
			GameSession.record_classified_conversation(story_lines, GameSession.public_story_day())
		else:
			GameSession.record_public_conversation(story_lines, GameSession.public_story_day())
	reaction_line = "和%s聊完刚才的话题。" % str(_person().get("name", char_id))
	_rebuild_header()
	_show_idle_portraits()
	_set_mode("hub")

func _build_gift() -> void:
	var person := _person()
	var cname := str(person.get("name", char_id))
	var hint := str(person.get("hint", "挑选一件随身物品送给对方。"))
	var hint_lbl := UI.porcelain_label(content_box, "偏好线索：%s" % hint, Rect2(26, 4, 932, 56), 16, UI.INK)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	var status_lbl := UI.porcelain_label(content_box, "", Rect2(26, 70, 932, 28), 14, Color("2d8f6f"))

	var picker := OptionButton.new()
	picker.position = Vector2(26, 132)
	picker.size = Vector2(560, 42)
	picker.add_theme_font_size_override("font_size", 14)
	for item_id: String in GameSession.trade.inventory:
		var gain := GameSession.bonds.gift_value(char_id, item_id)
		picker.add_item("%s  ×%d  ·  好感 +%d" % [Trade.item(item_id)["name"], GameSession.trade.quantity(item_id), gain])
		picker.set_item_metadata(picker.item_count - 1, item_id)
	content_box.add_child(picker)
	if picker.item_count == 0:
		picker.add_item("背包里还没有可赠送的商品")
		picker.disabled = true
	picker.select(0)

	var send_btn := UI.glass_button(content_box, "送出礼物", Rect2(602, 132, 136, 42), func() -> void:
		var item_id := str(picker.get_selected_metadata())
		if GameSession.give_bond_gift(char_id, item_id):
			var liked := GameSession.bonds.gift_value(char_id, item_id) >= int(Bonds.catalog_for(char_id)["gains"]["favorite"])
			reaction_line = "%s收下了%s，神情明显愉快了许多。" % [cname, Trade.item(item_id)["name"]]
			_rebuild_header()
			_show_idle_portraits("laugh" if liked else "smile")
			_set_mode("gift")
		else:
			status_lbl.text = "当前无法送出这件礼物。"
	, true)
	send_btn.disabled = picker.disabled or int(GameSession.bonds.points.get(char_id, 0)) >= Bonds.MAX_POINTS
	UI.glass_button(content_box, "返回", Rect2(848, 132, 110, 42), func() -> void:
		_show_idle_portraits()
		_set_mode("hub")
	)

func _build_episodes() -> void:
	var person := _person()
	var tiers: Array = Bonds.catalog_for(char_id)["levels"]
	var pts: int = int(GameSession.bonds.points.get(char_id, 0))
	var day: int = GameSession.public_story_day()

	UI.porcelain_label(content_box, "选择要查看的羁绊剧情（当前好感 %+d）：" % pts, Rect2(26, 6, 700, 28), 15, UI.SOFT_INK)
	var first_enabled: Button = null
	for i in range(tiers.size()):
		var tier_min := int(tiers[i]["min"])
		var tier_name := str(tiers[i]["name"])
		var entry := GameSession.bonds.story_entry(char_id, i + 1, day, true)
		var label_txt := "Lv.%d %s" % [i + 1, tier_name]
		if not entry.is_empty():
			label_txt += "\n" + str(entry.get("title", ""))
		elif pts < tier_min:
			label_txt += "\n(好感 ≥ %d 解锁)" % tier_min
		else:
			label_txt += "\n(后续日程解锁)"
		var btn := UI.glass_button(content_box, label_txt, Rect2(26 + i * 234, 44, 222, 66), _start_story.bind(i + 1, i == 0), i == 0)
		btn.disabled = entry.is_empty()
		if not btn.disabled and first_enabled == null:
			first_enabled = btn

	var back_btn := UI.glass_button(content_box, "返回", Rect2(848, 134, 110, 40), func() -> void:
		_set_mode("hub")
	)
	if is_instance_valid(first_enabled):
		first_enabled.grab_focus()
	else:
		back_btn.grab_focus()

func _build_ai_chat() -> void:
	if not is_instance_valid(chat_client):
		chat_client = AiChatClient.new()
		chat_client.replied.connect(_on_ai_replied)
		chat_client.failed.connect(_on_ai_failed)
		add_child(chat_client)

	var starters: Array[String] = []
	for entry in _local_topics():
		starters.append(entry["player"])
	if reply_choices.is_empty():
		reply_choices = Topics.suggested_replies(starters)
	var cname := str(_person().get("name", char_id))
	var log_frame := UI.glass(content_box, Rect2(26, 2, 932, 99), true, 12)
	log_frame.add_theme_stylebox_override("panel", UI.style(Color("f7fbfafa"), Color("b9ccce"), 12, 1, 0.0))
	chat_log = RichTextLabel.new()
	chat_log.bbcode_enabled = true
	chat_log.scroll_following = true
	chat_log.selection_enabled = true
	chat_log.position = Vector2(12, 6)
	chat_log.size = Vector2(908, 87)
	chat_log.add_theme_color_override("default_color", UI.INK)
	chat_log.add_theme_font_size_override("normal_font_size", 14)
	log_frame.add_child(chat_log)

	chat_status = UI.porcelain_label(content_box, "", Rect2(26, 136, 932, 22), 12, UI.SOFT_INK)
	if not online_available.call():
		chat_status.text = "本地演出 · 可以选个小动作，也可以自己开口"
	else:
		chat_status.text = "当前模型：%s · 对话将结合人设与关系网实时影响好感度" % str(AiConfig.load_config().get("model", ""))

	chat_input = LineEdit.new()
	chat_input.position = Vector2(26, 236)
	chat_input.size = Vector2(580, 40)
	chat_input.max_length = 600
	chat_input.placeholder_text = "输入想对%s说的话（回车发送）…" % cname
	var s_norm := UI.style(Color("fffffffa"), Color("8fb8ba"), 9, 1, 0.0)
	s_norm.content_margin_left = 10
	s_norm.content_margin_right = 10
	var s_focus := UI.style(Color.WHITE, Color("4b9a87"), 9, 2, 0.0)
	s_focus.content_margin_left = 10
	s_focus.content_margin_right = 10
	chat_input.add_theme_stylebox_override("normal", s_norm)
	chat_input.add_theme_stylebox_override("focus", s_focus)
	chat_input.add_theme_color_override("font_color", UI.INK)
	chat_input.add_theme_color_override("font_placeholder_color", Color("7b949d"))
	chat_input.add_theme_color_override("caret_color", UI.INK)
	chat_input.add_theme_font_size_override("font_size", 14)
	chat_input.text_submitted.connect(func(_t: String) -> void: _send_ai_chat())
	content_box.add_child(chat_input)

	chat_send_btn = UI.glass_button(content_box, "发送", Rect2(616, 236, 98, 40), _send_ai_chat, true)
	UI.glass_button(content_box, "接口设置", Rect2(724, 236, 114, 40), _open_ai_settings)
	UI.glass_button(content_box, "返回", Rect2(848, 236, 110, 40), _close_ai_chat)

	reply_strip = Control.new()
	reply_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_box.add_child(reply_strip)
	_build_action_strip(104)
	_refresh_reply_choices()
	_populate_chat_log(cname)
	chat_input.grab_focus()

func _build_action_strip(y: float, drinks: Array = []) -> void:
	if not is_instance_valid(action_strip):
		action_strip = Control.new()
		action_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content_box.add_child(action_strip)
	_clear_children(action_strip)
	action_buttons.clear()
	var ids: Array = TavernReactions.action_ids(char_id) if drinks.is_empty() else drinks
	var width := (932.0 - 8.0 * (ids.size() - 1)) / ids.size()
	for i in ids.size():
		var id: String = ids[i]
		var label: String = TavernReactions.label(id) if drinks.is_empty() else Trade.item(id)["name"]
		var action := _select_micro_action.bind(id) if drinks.is_empty() else _select_micro_action.bind("drink", id)
		action_buttons.append(UI.glass_button(action_strip, label, Rect2(26 + i * (width + 8), y, width, 29), action))

func _select_micro_action(id: String, drink: String = "") -> void:
	if not pending_chat_text.is_empty() or is_instance_valid(ai_modal):
		return
	if mode == "hub":
		_set_mode("ai_chat")
	if mode != "ai_chat":
		return
	if not chat_input.text.strip_edges().is_empty():
		chat_status.text = "先发出或清空草稿，再选一个动作。"
		chat_input.grab_focus()
		return
	var action: Dictionary = GameSession.tavern.prepare_action(char_id, id, "", drink)
	if action.has("drinks"):
		chat_status.text = "想递哪一罐？也可以从输入框继续聊天。"
		_build_action_strip(104, action["drinks"])
	elif action.get("ok", true):
		_build_action_strip(104)
		_send_ai_chat(action)
	else:
		_build_action_strip(104)
		chat_status.text = action["message"]

func _refresh_reply_choices() -> void:
	if not is_instance_valid(reply_strip):
		return
	_clear_children(reply_strip)
	for index in reply_choices.size():
		var choice: String = reply_choices[index]
		var button := UI.glass_button(reply_strip, choice, Rect2(26, 159 + index * 25, 932, 23),
			_send_suggested_reply.bind(choice))
		button.add_theme_font_size_override("font_size", 14)
		button.disabled = not pending_chat_text.is_empty()

func _send_suggested_reply(line: String) -> void:
	if not is_instance_valid(chat_input) or not pending_chat_text.is_empty():
		return
	if not chat_input.text.strip_edges().is_empty():
		chat_input.grab_focus()
		chat_status.text = "输入框已有草稿。发出或清空后，就能选一句接着聊。"
		return
	chat_input.text = line
	_send_ai_chat()

func _append_chat_turn(speaker: String, line: String, color: Color) -> void:
	chat_log.push_color(color)
	chat_log.push_bold()
	chat_log.add_text(speaker + (" " if speaker == "好感" else "："))
	chat_log.pop()
	chat_log.add_text(line + "\n")
	chat_log.pop()

func _close_ai_chat() -> void:
	_show_idle_portraits()
	_set_mode("hub")

func _populate_chat_log(cname: String) -> void:
	if not is_instance_valid(chat_log):
		return
	chat_log.clear()
	var history := GameSession.bonds.get_chat(char_id)
	if history.is_empty():
		_append_chat_turn(cname, "选一句开场，或者用你自己的话聊。", UI.SOFT_INK)
		return
	for turn in history:
		if not (turn is Dictionary):
			continue
		var role := str(turn.get("role", "user"))
		var txt := str(turn.get("content", ""))
		if role == "user":
			_append_chat_turn(Protagonist.display_name(), txt, Color("1d6b66"))
		else:
			_append_chat_turn(cname, txt, UI.INK)

func _open_ai_settings() -> void:
	if is_instance_valid(ai_modal):
		return
	ai_modal = AiSettingsPanel.open_in(self, func() -> void:
		ai_modal = null
		if is_instance_valid(chat_input) and chat_input.editable:
			chat_input.grab_focus()
		if is_instance_valid(chat_status):
			chat_status.text = "接口配置已更新（%s）" % str(AiConfig.load_config().get("model", "")) if online_available.call() else "本地演出 · 可以选个小动作，也可以自己开口"
	)

func _send_ai_chat(action: Dictionary = {}) -> void:
	if not is_instance_valid(chat_input) or not is_instance_valid(chat_send_btn) or not pending_chat_text.is_empty():
		return
	var text := str(action.get("text", chat_input.text)).strip_edges()
	if text.is_empty():
		return
	var online: bool = online_available.call()
	if not online and action.is_empty():
		action = GameSession.tavern.prepare_action(char_id, "talk", text)
		if not action.get("ok", true):
			chat_status.text = action["message"]
			return
	var cname := str(_person().get("name", char_id))
	var history := GameSession.bonds.get_chat(char_id)
	var social: String = GameSession.bonds.build_ai_social_context(char_id)
	social += "\n" + GameSession.dual_identity_memory.summary_for_ai(char_id)
	var summary: String = GameSession.sample_public_summary(char_id)
	if not summary.is_empty():
		social += "\n你亲历或核对过的街区记录：" + summary
	var memory := Appointments.summary(GameSession.appointments, char_id)
	if not memory.is_empty():
		social += "\n你与流萤上次见面的回忆：" + memory
	var ctx := {
		"district_name": Registry.get_district(GameSession.current_open_district).get("name", "第七学区"),
		"time_label": GameSession.city_calendar.label(),
		"city_notice": CityLife.bulletin(GameSession.city_calendar),
		"weather_label": Registry.weather_name(weather_id),
		"relation": GameSession.bonds.relation_label(char_id),
		"points": GameSession.bonds.points.get(char_id, 0),
		"social_context": social,
	}
	pending_chat_text = text
	pending_action = action
	_show_player_portrait(PLAYER_ACTION_EMOTIONS.get(action.get("id", ""), Art.infer_emotion(text)))
	chat_input.text = ""
	chat_input.editable = false
	chat_send_btn.disabled = true
	chat_status.text = "正在等待 %s 回应…" % cname
	_append_chat_turn(Protagonist.display_name(), text, Color("1d6b66"))
	_refresh_reply_choices()
	for button in action_buttons:
		button.disabled = true
	if not online:
		_on_ai_replied(action)
		return
	var err: Error = chat_client.send_message(char_id, text, ctx, history)
	if err != OK:
		_on_ai_failed("请求发送失败 (%s)" % error_string(err))

func _on_ai_replied(result: Dictionary) -> void:
	if mode != "ai_chat" or not is_instance_valid(chat_log) or pending_chat_text.is_empty():
		return
	var cname := str(_person().get("name", char_id))
	var user_text := pending_chat_text
	pending_chat_text = ""
	var action := pending_action
	pending_action = {}
	var reply := str(result.get("reply", "……"))
	var emo := str(result.get("emotion", "neutral"))
	var suggested := AiChatClient.affection_change(result.get("affection_delta"))
	var reason := str(result.get("reason", ""))
	if not action.is_empty() and CityEncounters.safe_text(reply, MAX_DYNAMIC_REPLY).is_empty():
		# 接口台词未通过公开对白检查时，原动作仍由本地内容结算。
		result = action
		reply = action["reply"]
		emo = action["emotion"]
		suggested = 0
		reason = action["reason"]
	var delta: int
	if action.is_empty():
		delta = GameSession.record_ai_bond_turn(char_id, user_text, reply, suggested, reason)
	else:
		var settlement: Dictionary = GameSession.tavern.settle_action(char_id, action, reply, suggested)
		if not settlement["ok"]:
			chat_status.text = settlement["message"]
			_populate_chat_log(cname)
			_unlock_chat()
			return
		delta = settlement["delta"]
		if reason.is_empty():
			reason = action["reason"]

	chat_emotion = emo
	_rebuild_header()
	var player_emotion: String = PLAYER_ACTION_EMOTIONS.get(action.get("id", ""), Art.infer_emotion(user_text))
	if player_emotion == "neutral":
		player_emotion = "alert" if emo in ["angry", "serious"] else ("smile" if emo in ["smile", "laugh"] else "neutral")
	_show_idle_portraits(emo, player_emotion)

	_append_chat_turn(cname, reply, UI.INK)
	if delta > 0:
		_append_chat_turn("好感", "+%d（%s）" % [delta, reason if not reason.is_empty() else "交谈顺利"], Color("2d8f6f"))
	elif delta < 0:
		_append_chat_turn("好感", "%d（%s）" % [delta, reason if not reason.is_empty() else "触及忌讳"], Color("c94a4a"))

	# 战斗由本地敌对状态与冷却判定，AI 的叙事情绪不会越过门槛。
	var combat_tier := str(AiChatClient.persona(char_id).get("combat_tier", "civilian"))
	var hostile_ambush: bool = delta < 0 and combat_tier != "civilian" \
		and GameSession.bonds.is_hostile(char_id) and GameSession.bonds.is_ambush_ready(char_id)
	if hostile_ambush:
		_show_player_portrait("combat")
		chat_status.text = "⚠ 对方杀意已起，准备迎战！"
		var target_id := char_id
		var composer := chat_input
		await get_tree().create_timer(0.85).timeout
		if is_inside_tree() and visible and is_instance_valid(composer) and chat_input == composer:
			ambush_requested.emit(target_id, reply)
		return

	var total := int(GameSession.bonds.points.get(char_id, 0))
	var movement := "本轮无变化" if delta == 0 else "本轮 %+d" % delta
	chat_status.text = "好感 %+d / %+d · %s" % [total, Bonds.MAX_POINTS, movement]
	if not action.is_empty() and result.has("id"):
		chat_status.text = "本地演出 · " + chat_status.text
	reply_choices = Topics.suggested_replies(result.get("choices"))
	_refresh_reply_choices()
	_unlock_chat()

func _unlock_chat() -> void:
	for button in action_buttons:
		button.disabled = false
	if is_instance_valid(chat_input):
		chat_input.editable = true
		chat_input.grab_focus()
	if is_instance_valid(chat_send_btn):
		chat_send_btn.disabled = false

func _on_ai_failed(message: String) -> void:
	if mode != "ai_chat" or not is_instance_valid(chat_log):
		return
	if not pending_action.is_empty():
		_on_ai_replied(pending_action)
		return
	var draft := pending_chat_text
	pending_chat_text = ""
	chat_status.text = "连接异常：" + message
	_append_chat_turn("通讯中断", message, Color("c94a4a"))
	_refresh_reply_choices()
	if is_instance_valid(chat_input):
		chat_input.editable = true
		chat_input.text = draft
		chat_input.caret_column = draft.length()
		chat_input.grab_focus()
	if is_instance_valid(chat_send_btn):
		chat_send_btn.disabled = false

func handle_input(event: InputEvent) -> bool:
	if is_instance_valid(ai_modal):
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			ai_modal.close()
			ai_modal = null
			return true
		return true

	var focused_edit := get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if focused_edit is LineEdit:
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			focused_edit.release_focus()
		# 走到这里时 GUI 已收到按键，余下事件不能再落到街区快捷键。
		return true

	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if mode == "ai_chat":
			_close_ai_chat()
		elif mode != "hub":
			_show_idle_portraits()
			_set_mode("hub")
		else:
			close()
		return true

	if event.is_action_pressed("interact"):
		if mode == "story" and is_instance_valid(story_next_btn):
			_next_story_line()
			return true
		elif mode in ["hub", "appointment", "topics", "ai_chat"]:
			var focus_btn := get_viewport().gui_get_focus_owner() as Button if get_viewport() != null else null
			if is_instance_valid(focus_btn) and focus_btn.is_inside_tree() and not focus_btn.disabled:
				focus_btn.pressed.emit()
				return true
	return true

func close() -> void:
	if not is_inside_tree() and not visible:
		return
	pending_chat_text = ""
	hide()
	queue_free()
	closed.emit()
