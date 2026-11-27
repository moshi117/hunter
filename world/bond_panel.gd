extends Panel

const UI := preload("res://interface.gd")
const Bonds := preload("res://world/bond_manager.gd")
const Trade := preload("res://world/trade_manager.gd")
const Registry := preload("res://world/world_registry.gd")
const Art := preload("res://art_library.gd")
const Stage := preload("res://dialogue_stage.gd")

var selected := ""
var contact := ""
var active_tab := "public"
var gift_reaction := false
var body: Control
var reader: Panel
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
	var pic := UI.glass(body, Rect2(249, 87, 260, 467), false, 16)
	_add_portrait(pic, person, selected)
	if selected == contact:
		UI.glass_button(body, "日常交谈", Rect2(274, 507, 210, 33), _open_story.bind(1, true), true)

	var level := GameSession.bonds.level(selected)
	var tiers: Array = Bonds.catalog_for(selected)["levels"]
	var points: int = GameSession.bonds.points.get(selected, 0)
	var faction := str(person.get("faction", ""))
	var heading := "%s   ·   %s" % [person["name"], faction] if not faction.is_empty() else str(person["name"])
	UI.porcelain_label(body, heading, Rect2(537, 81, 520, 39), 26)
	UI.porcelain_label(body, "Lv.%d %s   /   好感 %d" % [level, tiers[level - 1]["name"], points], Rect2(538, 124, 495, 28), 16)
	var bar := ProgressBar.new()
	bar.position = Vector2(539, 158)
	bar.size = Vector2(546, 7)
	bar.max_value = float(tiers.back()["min"])
	bar.value = points
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", UI.style(Color("c1d5d7"), Color.TRANSPARENT, 5, 0, 0))
	bar.add_theme_stylebox_override("fill", UI.style(Color("79c8aa"), Color.TRANSPARENT, 5, 0, 0))
	body.add_child(bar)
	var tags: Array[String] = []
	for tag: String in person["likes"]:
		tags.append(Trade.catalog()["tags"][tag])
	UI.porcelain_label(body, "偏好线索   " + " · ".join(tags), Rect2(537, 188, 548, 22), 15)
	var clue := UI.porcelain_label(body, person["hint"], Rect2(538, 215, 547, 42), 14, UI.SOFT_INK)
	clue.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI.porcelain_label(body, "羁绊故事", Rect2(537, 267, 520, 22), 16)
	for i in range(tiers.size()):
		var entry := GameSession.bonds.story_entry(selected, i + 1, day)
		var title := "Lv.%d  %s" % [i + 1, entry.get("title", tiers[i]["name"])]
		var story := UI.glass_button(body, title, Rect2(538 + (i % 2) * 280, 295 + floorf(i / 2.0) * 43, 267, 35), _open_story.bind(i + 1, false))
		story.disabled = entry.is_empty()
	if selected == contact:
		_gift_controls()
	else:
		var district := Registry.get_district(int(person["district"]))
		var default_hint := "第 %d 日可在%s见面" % [person["day"], district["short"]] if not GameSession.bonds.contact_available(selected, day) else "前往%s见面，可以当面交谈与送礼。" % district["short"]
		var hint := str(person.get("location_hint", ""))
		if not hint.is_empty():
			hint = "%s · %s" % [district["short"], hint]
		else:
			hint = default_hint
		UI.porcelain_label(body, hint, Rect2(537, 419, 548, 28), 14, UI.SOFT_INK)
	if focus_left and is_instance_valid(focused):
		focused.grab_focus()
		scroll.ensure_control_visible.call_deferred(focused)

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
	UI.porcelain_label(body, "当面赠礼", Rect2(538, 399, 540, 26), 16)
	var picker := OptionButton.new()
	picker.position = Vector2(538, 432)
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
	var gift := UI.glass_button(body, "送出", Rect2(960, 433, 125, 40), func() -> void:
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
