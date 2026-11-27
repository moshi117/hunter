extends Panel

const UI := preload("res://interface.gd")
const Bonds := preload("res://world/bond_manager.gd")
const Trade := preload("res://world/trade_manager.gd")
const Registry := preload("res://world/world_registry.gd")
const Art := preload("res://art_library.gd")
const Stage := preload("res://dialogue_stage.gd")
const AiChatClient := preload("res://world/ai_chat_client.gd")

signal ambush_requested(character_id: String, opener: String)

var selected := ""
var contact := ""
var active_tab := "all"
var search_query := ""
var view_mode := "person"
var selected_faction := ""
var nav_history: Array[String] = []
var confirm_break_id := ""
var gift_reaction := false
var saved_roster_scroll := 0
var saved_faction_scroll := 0
var body: Control
var person_detail_box: Control
var faction_detail_box: Control
var roster_list_box: VBoxContainer
var roster_scroll: ScrollContainer
var faction_list_box: VBoxContainer
var faction_scroll: ScrollContainer
var search_edit: LineEdit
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
	active_tab = "all"
	view_mode = "person"
	selected_faction = str(Bonds.faction_of(selected).get("id", "tokiwadai"))
	UI.porcelain_label(self, "学园人物百科", Rect2(28, 16, 176, 40), 26)
	UI.glass_button(self, "关闭  Esc", Rect2(974, 20, 112, 34), close)
	_draw(true, false)

func _draw(focus_left: bool = false, preserve_scroll: bool = true) -> void:
	if is_instance_valid(roster_scroll):
		saved_roster_scroll = roster_scroll.scroll_vertical
	if is_instance_valid(faction_scroll):
		saved_faction_scroll = faction_scroll.scroll_vertical
	if is_instance_valid(body):
		remove_child(body)
		body.queue_free()
	body = Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	body.size = size
	roster_list_box = null
	roster_scroll = null
	faction_list_box = null
	faction_scroll = null
	person_detail_box = null
	faction_detail_box = null
	search_edit = null

	var all_count := Bonds.all_people().size()
	var fac_count := Bonds.factions().size()
	UI.glass_button(body, "人物档案 (%d)" % all_count, Rect2(212, 20, 148, 34), _switch_view_mode.bind("person"), view_mode == "person")
	UI.glass_button(body, "势力总览 (%d)" % fac_count, Rect2(370, 20, 148, 34), _switch_view_mode.bind("factions"), view_mode == "factions")
	if view_mode == "person" and not nav_history.is_empty():
		UI.glass_button(body, "← 返回", Rect2(528, 20, 92, 34), _go_back_history)

	if view_mode == "factions":
		_draw_factions_view(focus_left, preserve_scroll)
	else:
		_draw_person_view(focus_left, preserve_scroll)

func _draw_person_view(focus_left: bool, preserve_scroll: bool = true) -> void:
	search_edit = LineEdit.new()
	search_edit.position = Vector2(28, 74)
	search_edit.size = Vector2(212, 32)
	search_edit.text = search_query
	search_edit.placeholder_text = "搜索姓名 / 势力…"
	var s_norm := UI.style(Color("fffffffa"), Color("8fb8ba"), 9, 1, 0.0)
	s_norm.content_margin_left = 10
	s_norm.content_margin_right = 10
	var s_focus := UI.style(Color.WHITE, Color("4b9a87"), 9, 2, 0.0)
	s_focus.content_margin_left = 10
	s_focus.content_margin_right = 10
	search_edit.add_theme_stylebox_override("normal", s_norm)
	search_edit.add_theme_stylebox_override("focus", s_focus)
	search_edit.add_theme_font_size_override("font_size", 13)
	search_edit.add_theme_color_override("font_color", UI.INK)
	search_edit.add_theme_color_override("font_placeholder_color", Color("7b949d"))
	search_edit.add_theme_color_override("caret_color", UI.INK)
	search_edit.text_changed.connect(func(txt: String) -> void:
		search_query = txt
		saved_roster_scroll = 0
		_rebuild_roster(false, false)
	)
	body.add_child(search_edit)

	var filters := [
		["all", "全部"],
		["public", "校园"],
		["night", "夜间"],
		["active", "关注"],
	]
	for idx in range(filters.size()):
		var f: Array = filters[idx]
		var fb := UI.glass_button(body, str(f[1]), Rect2(28 + idx * 54, 112, 50, 28), _switch_tab.bind(str(f[0])), active_tab == str(f[0]))
		fb.add_theme_font_size_override("font_size", 12)

	roster_scroll = ScrollContainer.new()
	roster_scroll.position = Vector2(28, 148)
	roster_scroll.size = Vector2(212, 412)
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(roster_scroll)

	roster_list_box = VBoxContainer.new()
	roster_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_list_box.add_theme_constant_override("separation", 7)
	roster_scroll.add_child(roster_list_box)
	_rebuild_roster(focus_left, preserve_scroll)
	_draw_person_detail()

func _draw_person_detail() -> void:
	if not is_instance_valid(body):
		return
	if is_instance_valid(person_detail_box):
		body.remove_child(person_detail_box)
		person_detail_box.queue_free()
	person_detail_box = Control.new()
	person_detail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	person_detail_box.size = body.size
	body.add_child(person_detail_box)

	var day: int = GameSession.public_story_day()
	var person := Bonds.person(selected)
	var persona_info: Dictionary = AiChatClient.persona(selected)
	var rel_prof := Bonds.relation_profile(selected)
	var faction_info := Bonds.faction_of(selected)

	var pic := UI.glass(person_detail_box, Rect2(249, 74, 260, 486), false, 16)
	_add_portrait(pic, person, selected)
	if selected == contact:
		UI.glass_button(person_detail_box, "日常交谈", Rect2(274, 514, 210, 34), _open_story.bind(1, true), true)

	var tiers: Array = Bonds.catalog_for(selected)["levels"]
	var points: int = GameSession.bonds.points.get(selected, 0)
	var epithet := str(rel_prof.get("title", ""))
	var heading := "%s  ·  %s" % [person["name"], epithet] if not epithet.is_empty() else str(person["name"])
	UI.porcelain_label(person_detail_box, heading, Rect2(536, 70, 340, 34), 22)

	if not faction_info.is_empty():
		var fid := str(faction_info["id"])
		var fscore := GameSession.bonds.faction_score(fid)
		var fac_btn := UI.glass_button(person_detail_box, "%s (%+d)" % [str(faction_info["short"]), fscore], Rect2(886, 72, 200, 30), _open_faction.bind(fid), false)
		fac_btn.add_theme_font_size_override("font_size", 12)

	var traits_row := HBoxContainer.new()
	traits_row.position = Vector2(536, 108)
	traits_row.size = Vector2(552, 24)
	traits_row.add_theme_constant_override("separation", 6)
	traits_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	person_detail_box.add_child(traits_row)
	for t in Bonds.character_traits(selected):
		if t is Dictionary:
			var lvl := int(t.get("level", 1))
			var sign_str := "+" if lvl > 0 else ""
			var fill := Color("ddf5ec") if lvl > 0 else Color("fae3de")
			var edge := Color("84cbb2") if lvl > 0 else Color("dba098")
			var ink := Color("1c6954") if lvl > 0 else Color("993d3d")
			var badge := PanelContainer.new()
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			badge.add_theme_stylebox_override("panel", UI.style(fill, edge, 8, 1, 0.0))
			var m := MarginContainer.new()
			m.add_theme_constant_override("margin_left", 8)
			m.add_theme_constant_override("margin_right", 8)
			m.add_theme_constant_override("margin_top", 1)
			m.add_theme_constant_override("margin_bottom", 1)
			var tl := Label.new()
			tl.text = "%s %s%d" % [str(t.get("label", "")), sign_str, lvl]
			tl.add_theme_font_size_override("font_size", 12)
			tl.add_theme_color_override("font_color", ink)
			m.add_child(tl)
			badge.add_child(m)
			traits_row.add_child(badge)

	var tier_label := GameSession.bonds.relation_tier_name(selected)
	var rel_text := "%s  ·  %s  （关系 %+d）" % [GameSession.bonds.relation_label(selected), tier_label, points]
	UI.porcelain_label(person_detail_box, rel_text, Rect2(536, 134, 550, 22), 14, Bonds.relation_color(points))
	_build_bipolar_bar(person_detail_box, Vector2(536, 159), 548.0, points)

	var dossier_scroll := ScrollContainer.new()
	dossier_scroll.position = Vector2(534, 174)
	dossier_scroll.size = Vector2(558, 294 if selected == contact else 388)
	dossier_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	person_detail_box.add_child(dossier_scroll)

	var dossier_box := VBoxContainer.new()
	dossier_box.custom_minimum_size = Vector2(540, 0)
	dossier_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dossier_box.add_theme_constant_override("separation", 10)
	dossier_scroll.add_child(dossier_box)

	_add_relation_web_section(dossier_box, selected, faction_info)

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
	var like_lines := PackedStringArray()
	if not detail_likes.is_empty():
		like_lines.append("日常喜好：" + " · ".join(detail_likes))
	if not tags.is_empty():
		like_lines.append("赠礼加成：" + " · ".join(tags))
	var hint_line := str(person.get("hint", ""))
	if not hint_line.is_empty():
		like_lines.append(hint_line)
	if not like_lines.is_empty():
		_add_dossier_section(dossier_box, "喜好与偏好线索", "\n".join(like_lines), UI.INK)

	var triggers := PackedStringArray()
	for trig in persona_info.get("anger_triggers", []):
		triggers.append(str(trig))
	if not triggers.is_empty():
		_add_dossier_section(dossier_box, "忌讳 / 雷点", " · ".join(triggers), Color("a84444"))

	var district := Registry.get_district(int(person.get("district", 7)))
	var loc_hint := str(person.get("location_hint", ""))
	var avail_str := "第 %d 日解锁" % int(person.get("day", 1)) if not GameSession.bonds.contact_available(selected, day) else "当前可前往见面"
	var loc_body := ("%s（%s）" % [str(district.get("short", "第七学区")), avail_str])
	if not loc_hint.is_empty():
		loc_body += "\n" + loc_hint
	_add_dossier_section(dossier_box, "最近行踪", loc_body, Color("2b6e68"))

	var story_header := Label.new()
	story_header.text = "羁绊故事"
	story_header.add_theme_font_size_override("font_size", 15)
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
		var req := int(tiers[i].get("min", 0))
		var title := "Lv.%d  %s" % [i + 1, entry.get("title", tiers[i]["name"])]
		if entry.is_empty() and req > points:
			title += " (%d)" % req
		var story_btn := UI.glass_button(story_grid, title, Rect2(0, 0, 260, 36), _open_story.bind(i + 1, false))
		story_btn.custom_minimum_size = Vector2(260, 36)
		story_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		story_btn.disabled = entry.is_empty()

	_add_event_log_and_diplomacy(dossier_box, selected, points)

	if selected == contact:
		_gift_controls()

func _rebuild_roster(focus_selected: bool, preserve_scroll: bool = false) -> void:
	if not is_instance_valid(roster_list_box):
		return
	for ch in roster_list_box.get_children():
		roster_list_box.remove_child(ch)
		ch.queue_free()

	var q := search_query.strip_edges().to_lower()
	var roster := Bonds.all_people()
	var ids: Array[String] = []
	for id: String in roster:
		var is_night := Bonds.is_night_contact(id)
		var pts := int(GameSession.bonds.points.get(id, 0))
		if active_tab == "public" and is_night:
			continue
		if active_tab == "night" and not is_night:
			continue
		if active_tab == "active" and pts == 0 and GameSession.bonds.get_events(id).is_empty():
			continue
		var profile: Dictionary = roster[id]
		var fname := str(Bonds.faction_of(id).get("name", ""))
		if not q.is_empty():
			var hay := (str(profile.get("name", "")) + " " + fname + " " + str(profile.get("faction", ""))).to_lower()
			if not hay.contains(q):
				continue
		ids.append(id)

	var focused: Button
	for id in ids:
		var profile: Dictionary = roster[id]
		var pts := int(GameSession.bonds.points.get(id, 0))
		var suffix := ("%+d" % pts) if pts != 0 else ("Lv.%d" % GameSession.bonds.level(id))
		var label := "%s  ·  %s" % [profile["name"], suffix]
		var option := UI.glass_button(roster_list_box, label, Rect2(0, 0, 196, 40), _select.bind(id), selected == id)
		option.set_meta("person_id", id)
		option.custom_minimum_size = Vector2(196, 40)
		option.add_theme_font_size_override("font_size", 13)
		if pts <= -20:
			option.add_theme_color_override("font_color", Color("b53e3e"))
		elif pts >= 15:
			option.add_theme_color_override("font_color", Color("1c6954"))
		if selected == id:
			focused = option

	if ids.is_empty():
		var empty := Label.new()
		empty.text = "没有匹配的角色"
		empty.add_theme_font_size_override("font_size", 13)
		empty.add_theme_color_override("font_color", UI.SOFT_INK)
		roster_list_box.add_child(empty)

	if preserve_scroll and is_instance_valid(roster_scroll):
		var target_y := saved_roster_scroll
		roster_scroll.sort_children.connect(func() -> void:
			_restore_roster_scroll(target_y)
		, CONNECT_ONE_SHOT)
		_restore_roster_scroll(target_y)
		call_deferred("_restore_roster_scroll", target_y)
	elif focus_selected and is_instance_valid(focused) and is_instance_valid(roster_scroll):
		focused.grab_focus()
		roster_scroll.ensure_control_visible.call_deferred(focused)

func _update_roster_selection() -> void:
	if not is_instance_valid(roster_list_box):
		return
	var normal_box := UI.style(UI.PORCELAIN, UI.GLASS_EDGE, 17, 1, 0.07)
	var selected_box := UI.style(Color("bcf0dbed"), UI.GLASS_EDGE, 17, 1, 0.07)
	for child in roster_list_box.get_children():
		if child is Button and child.has_meta("person_id"):
			var is_sel := str(child.get_meta("person_id")) == selected
			(child as Button).add_theme_stylebox_override("normal", selected_box if is_sel else normal_box)

func _update_faction_selection() -> void:
	if not is_instance_valid(faction_list_box):
		return
	var normal_box := UI.style(UI.PORCELAIN, UI.GLASS_EDGE, 17, 1, 0.07)
	var selected_box := UI.style(Color("bcf0dbed"), UI.GLASS_EDGE, 17, 1, 0.07)
	for child in faction_list_box.get_children():
		if child is Button and child.has_meta("faction_id"):
			var is_sel := str(child.get_meta("faction_id")) == selected_faction
			(child as Button).add_theme_stylebox_override("normal", selected_box if is_sel else normal_box)

func _restore_roster_scroll(y: int) -> void:
	if is_instance_valid(roster_scroll):
		roster_scroll.scroll_vertical = y

func _restore_faction_scroll(y: int) -> void:
	if is_instance_valid(faction_scroll):
		faction_scroll.scroll_vertical = y

func _build_bipolar_bar(parent: Control, pos: Vector2, width: float, score: int) -> void:
	var track := Panel.new()
	track.position = pos
	track.size = Vector2(width, 8)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_theme_stylebox_override("panel", UI.style(Color("c9dcde"), Color.TRANSPARENT, 4, 0, 0.0))
	parent.add_child(track)

	var half := width * 0.5
	var clamped := clampi(score, -100, 100)
	if clamped > 0:
		var fw := maxf(4.0, half * float(clamped) / 100.0)
		var fill := ColorRect.new()
		fill.position = Vector2(half, 0)
		fill.size = Vector2(fw, 8)
		fill.color = Color("5ec49e")
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_child(fill)
	elif clamped < 0:
		var fw := maxf(4.0, half * float(-clamped) / 100.0)
		var fill := ColorRect.new()
		fill.position = Vector2(half - fw, 0)
		fill.size = Vector2(fw, 8)
		fill.color = Color("d45b5b")
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.add_child(fill)

	var zero_tick := ColorRect.new()
	zero_tick.position = Vector2(half - 1.0, -2)
	zero_tick.size = Vector2(2, 12)
	zero_tick.color = UI.SOFT_INK
	zero_tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(zero_tick)

func _add_relation_web_section(parent: VBoxContainer, char_id: String, faction_info: Dictionary) -> void:
	var friends := Bonds.character_friends(char_id)
	var rivals := Bonds.character_rivals(char_id)
	var mates: Array[String] = []
	if not faction_info.is_empty():
		for mid in Bonds.faction_members(str(faction_info["id"])):
			if mid != char_id:
				mates.append(mid)
	if friends.is_empty() and rivals.is_empty() and mates.is_empty():
		return

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UI.style(Color("f7fbfceb"), Color("cde2e0"), 11, 1, 0.0))
	parent.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	var head := Label.new()
	head.text = "人际关系网（点击角色跳转百科）"
	head.add_theme_font_size_override("font_size", 14)
	head.add_theme_color_override("font_color", UI.INK)
	col.add_child(head)

	if not friends.is_empty():
		_add_chip_group(col, "亲友 / 盟友", friends, Color("dff6ee"), Color("86ccb5"), Color("1c6954"))
	if not rivals.is_empty():
		_add_chip_group(col, "敌对 / 竞争", rivals, Color("fbe6e3"), Color("dfa39c"), Color("9c3838"))
	if not mates.is_empty():
		var mate_rows: Array = []
		for mid in mates:
			mate_rows.append({"id": mid, "tag": "同势力"})
		_add_chip_group(col, "同属势力成员", mate_rows, Color("edf5f7"), Color("bdd5d9"), UI.SOFT_INK)

func _add_chip_group(parent: VBoxContainer, caption: String, entries: Array, bg: Color, edge: Color, ink: Color) -> void:
	var sub := Label.new()
	sub.text = caption
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", ink)
	parent.add_child(sub)

	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	parent.add_child(flow)
	for entry in entries:
		if not (entry is Dictionary):
			continue
		var tid := str(entry.get("id", ""))
		var tp := Bonds.person(tid)
		if tp.is_empty():
			continue
		var pts := int(GameSession.bonds.points.get(tid, 0))
		var tag := str(entry.get("tag", ""))
		var chip := Button.new()
		chip.text = "%s · %s (%+d)" % [str(tp["name"]), tag, pts] if not tag.is_empty() else "%s (%+d)" % [str(tp["name"]), pts]
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chip.add_theme_font_size_override("font_size", 12)
		chip.add_theme_stylebox_override("normal", UI.style(bg, edge, 9, 1, 0.0))
		chip.add_theme_stylebox_override("hover", UI.style(Color.WHITE, edge, 9, 1, 0.04))
		chip.add_theme_stylebox_override("pressed", UI.style(bg, ink, 9, 1, 0.0))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			chip.add_theme_color_override(k, ink)
		chip.pressed.connect(_jump_to_person.bind(tid))
		flow.add_child(chip)

func _add_event_log_and_diplomacy(parent: VBoxContainer, char_id: String, points: int) -> void:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UI.style(Color("f7fbfceb"), Color("cde2e0"), 11, 1, 0.0))
	parent.add_child(card)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	card.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	margin.add_child(col)

	var cap := Label.new()
	cap.text = "互动大事记与外交处置"
	cap.add_theme_font_size_override("font_size", 14)
	cap.add_theme_color_override("font_color", UI.INK)
	col.add_child(cap)

	var events := GameSession.bonds.get_events(char_id)
	if events.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "暂无特别互动记录。交谈、赠礼、任务协作或关系涟漪均会记入此表。"
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", UI.SOFT_INK)
		col.add_child(empty_lbl)
	else:
		for i in range(events.size() - 1, -1, -1):
			var ev: Dictionary = events[i]
			var d := int(ev.get("delta", 0))
			var d_txt := ("  %+d" % d) if d != 0 else ""
			var line := Label.new()
			line.text = "• 第 %d 日：%s%s" % [int(ev.get("day", 1)), str(ev.get("text", "")), d_txt]
			line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			line.add_theme_font_size_override("font_size", 12)
			line.add_theme_color_override("font_color", Color("257a60") if d > 0 else (Color("b53e3e") if d < 0 else UI.SOFT_INK))
			col.add_child(line)

	var dip_row := HBoxContainer.new()
	dip_row.add_theme_constant_override("separation", 8)
	col.add_child(dip_row)
	if points <= -20:
		var peace_btn := UI.glass_button(dip_row, "托人送礼停战和解 (¥200)", Rect2(0, 0, 220, 32), func() -> void:
			var res: Dictionary = GameSession.broker_peace(char_id, 200)
			if not bool(res.get("ok", false)):
				GameSession.bond_feedback.emit(str(res.get("message", "和解未成")))
			_draw(true)
		)
		peace_btn.custom_minimum_size = Vector2(220, 32)
		peace_btn.add_theme_font_size_override("font_size", 12)
		peace_btn.disabled = GameSession.trade.credits < 200
	var break_text := "确认与对方公开决裂？(-30)" if confirm_break_id == char_id else "公开决裂 (-30)"
	var break_btn := UI.glass_button(dip_row, break_text, Rect2(0, 0, 200, 32), func() -> void:
		if confirm_break_id != char_id:
			confirm_break_id = char_id
			_draw(false)
			return
		confirm_break_id = ""
		GameSession.declare_estrangement(char_id)
		_draw(true)
	)
	break_btn.custom_minimum_size = Vector2(200, 32)
	break_btn.add_theme_font_size_override("font_size", 12)
	break_btn.add_theme_color_override("font_color", Color("a84444"))

func _draw_factions_view(focus_left: bool, preserve_scroll: bool = false) -> void:
	var all_factions := Bonds.factions()
	if selected_faction.is_empty() or not all_factions.has(selected_faction):
		selected_faction = all_factions.keys()[0] if not all_factions.is_empty() else ""

	var fscroll := ScrollContainer.new()
	fscroll.position = Vector2(28, 76)
	fscroll.size = Vector2(236, 492)
	fscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(fscroll)
	faction_scroll = fscroll

	var flist := VBoxContainer.new()
	flist.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flist.add_theme_constant_override("separation", 8)
	fscroll.add_child(flist)
	faction_list_box = flist

	var focused_f: Button
	for fid: String in all_factions:
		var finfo: Dictionary = all_factions[fid]
		var fscore := GameSession.bonds.faction_score(fid)
		var fbtn := UI.glass_button(flist, "%s  (%+d)" % [str(finfo["short"]), fscore], Rect2(0, 0, 220, 40), _open_faction.bind(fid), selected_faction == fid)
		fbtn.set_meta("faction_id", fid)
		fbtn.custom_minimum_size = Vector2(220, 40)
		fbtn.add_theme_font_size_override("font_size", 13)
		if selected_faction == fid:
			focused_f = fbtn

	_draw_faction_detail()

	if preserve_scroll and is_instance_valid(faction_scroll):
		var target_fy := saved_faction_scroll
		faction_scroll.sort_children.connect(func() -> void:
			_restore_faction_scroll(target_fy)
		, CONNECT_ONE_SHOT)
		_restore_faction_scroll(target_fy)
		call_deferred("_restore_faction_scroll", target_fy)
	elif focus_left and is_instance_valid(focused_f) and is_instance_valid(fscroll):
		focused_f.grab_focus()
		fscroll.ensure_control_visible.call_deferred(focused_f)

func _draw_faction_detail() -> void:
	if not is_instance_valid(body) or selected_faction.is_empty():
		return
	if is_instance_valid(faction_detail_box):
		body.remove_child(faction_detail_box)
		faction_detail_box.queue_free()
	faction_detail_box = Control.new()
	faction_detail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	faction_detail_box.size = body.size
	body.add_child(faction_detail_box)

	var all_factions := Bonds.factions()
	if not all_factions.has(selected_faction):
		return
	var cur_fac: Dictionary = all_factions[selected_faction]
	var cur_score := GameSession.bonds.faction_score(selected_faction)
	var cur_tier := GameSession.bonds.faction_tier_name(selected_faction)
	var dist_info := Registry.get_district(int(cur_fac.get("district", 7)))
	var cat_label := "校园与公域" if str(cur_fac.get("category", "public")) == "public" else "夜间与特别线"

	UI.porcelain_label(faction_detail_box, str(cur_fac["name"]), Rect2(286, 72, 460, 38), 26)
	UI.porcelain_label(faction_detail_box, "%s  ·  主场：%s  ·  势力印象：%s (%+d)" % [cat_label, str(dist_info.get("short", "第七学区")), cur_tier, cur_score], Rect2(288, 114, 780, 24), 14, Bonds.relation_color(cur_score))
	_build_bipolar_bar(faction_detail_box, Vector2(288, 144), 798.0, cur_score)

	var fbody_scroll := ScrollContainer.new()
	fbody_scroll.position = Vector2(284, 162)
	fbody_scroll.size = Vector2(806, 404)
	fbody_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	faction_detail_box.add_child(fbody_scroll)

	var fcol := VBoxContainer.new()
	fcol.custom_minimum_size = Vector2(786, 0)
	fcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fcol.add_theme_constant_override("separation", 10)
	fbody_scroll.add_child(fcol)

	var perk := GameSession.bonds.district_trade_perk(int(cur_fac.get("district", 7)))
	var perk_str := str(perk.get("label", ""))
	var summary_text := str(cur_fac.get("summary", ""))
	if not perk_str.is_empty():
		summary_text += "\n当前主场商站效应：" + perk_str
	else:
		summary_text += "\n势力平均关系达到 +15 可解锁主场商站 95 折，达到 +40 解锁 9 折。"
	_add_dossier_section(fcol, "势力概况与声望效应", summary_text, UI.INK)

	var leader_id := str(cur_fac.get("leader", ""))
	if not leader_id.is_empty() and not Bonds.person(leader_id).is_empty():
		var l_rows := [{"id": leader_id, "tag": "核心代表"}]
		var l_card := PanelContainer.new()
		l_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l_card.add_theme_stylebox_override("panel", UI.style(Color("f7fbfceb"), Color("cde2e0"), 11, 1, 0.0))
		fcol.add_child(l_card)
		var lm := MarginContainer.new()
		lm.add_theme_constant_override("margin_left", 12)
		lm.add_theme_constant_override("margin_right", 12)
		lm.add_theme_constant_override("margin_top", 8)
		lm.add_theme_constant_override("margin_bottom", 8)
		l_card.add_child(lm)
		var lbox := VBoxContainer.new()
		lm.add_child(lbox)
		_add_chip_group(lbox, "代表人物", l_rows, Color("dff6ee"), Color("86ccb5"), Color("1c6954"))

	var f_allies: Array = cur_fac.get("allies", [])
	var f_rivals: Array = cur_fac.get("rivals", [])
	if not f_allies.is_empty() or not f_rivals.is_empty():
		var rel_card := PanelContainer.new()
		rel_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rel_card.add_theme_stylebox_override("panel", UI.style(Color("f7fbfceb"), Color("cde2e0"), 11, 1, 0.0))
		fcol.add_child(rel_card)
		var rm := MarginContainer.new()
		rm.add_theme_constant_override("margin_left", 12)
		rm.add_theme_constant_override("margin_right", 12)
		rm.add_theme_constant_override("margin_top", 8)
		rm.add_theme_constant_override("margin_bottom", 8)
		rel_card.add_child(rm)
		var rbox := VBoxContainer.new()
		rbox.add_theme_constant_override("separation", 6)
		rm.add_child(rbox)
		if not f_allies.is_empty():
			_add_faction_chips(rbox, "友好势力（点击切换）", f_allies, Color("dff6ee"), Color("86ccb5"), Color("1c6954"))
		if not f_rivals.is_empty():
			_add_faction_chips(rbox, "敌对势力（点击切换）", f_rivals, Color("fbe6e3"), Color("dfa39c"), Color("9c3838"))

	var mem_card := PanelContainer.new()
	mem_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mem_card.add_theme_stylebox_override("panel", UI.style(Color("f7fbfceb"), Color("cde2e0"), 11, 1, 0.0))
	fcol.add_child(mem_card)
	var mm := MarginContainer.new()
	mm.add_theme_constant_override("margin_left", 12)
	mm.add_theme_constant_override("margin_right", 12)
	mm.add_theme_constant_override("margin_top", 8)
	mm.add_theme_constant_override("margin_bottom", 8)
	mem_card.add_child(mm)
	var mbox := VBoxContainer.new()
	mm.add_child(mbox)
	var mem_rows: Array = []
	for mid in Bonds.faction_members(selected_faction):
		var title := str(Bonds.relation_profile(mid).get("title", ""))
		mem_rows.append({"id": mid, "tag": title})
	_add_chip_group(mbox, "全部所属成员（点击打开人物档案）", mem_rows, Color("edf5f7"), Color("bdd5d9"), UI.INK)

func _add_faction_chips(parent: VBoxContainer, caption: String, fids: Array, bg: Color, edge: Color, ink: Color) -> void:
	var sub := Label.new()
	sub.text = caption
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", ink)
	parent.add_child(sub)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	parent.add_child(flow)
	for fid_raw in fids:
		var fid := str(fid_raw)
		var fdata := Bonds.faction(fid)
		if fdata.is_empty():
			continue
		var chip := Button.new()
		chip.text = "%s (%+d)" % [str(fdata["name"]), GameSession.bonds.faction_score(fid)]
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chip.add_theme_font_size_override("font_size", 12)
		chip.add_theme_stylebox_override("normal", UI.style(bg, edge, 9, 1, 0.0))
		chip.add_theme_stylebox_override("hover", UI.style(Color.WHITE, edge, 9, 1, 0.04))
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			chip.add_theme_color_override(k, ink)
		chip.pressed.connect(_open_faction.bind(fid))
		flow.add_child(chip)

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

func _switch_view_mode(mode_name: String) -> void:
	if view_mode == mode_name:
		return
	view_mode = mode_name
	confirm_break_id = ""
	_draw(true, false)

func _open_faction(fid: String) -> void:
	selected_faction = fid
	confirm_break_id = ""
	if view_mode == "factions" and is_instance_valid(faction_detail_box):
		_update_faction_selection()
		_draw_faction_detail()
		return
	view_mode = "factions"
	_draw(true, false)

func _jump_to_person(target_id: String) -> void:
	if Bonds.person(target_id).is_empty():
		return
	if view_mode == "person" and selected != target_id and not selected.is_empty():
		nav_history.append(selected)
		if nav_history.size() > 16:
			nav_history.remove_at(0)
	view_mode = "person"
	active_tab = "all"
	selected = target_id
	confirm_break_id = ""
	gift_reaction = false
	saved_roster_scroll = 0
	_draw(true, false)

func _go_back_history() -> void:
	if nav_history.is_empty():
		return
	var prev: String = nav_history.pop_back()
	view_mode = "person"
	selected = prev
	confirm_break_id = ""
	gift_reaction = false
	saved_roster_scroll = 0
	_draw(true, false)

func _switch_tab(tab_name: String) -> void:
	if active_tab == tab_name:
		return
	active_tab = tab_name
	gift_reaction = false
	confirm_break_id = ""
	saved_roster_scroll = 0
	if active_tab == "public" and Bonds.is_night_contact(selected):
		selected = Bonds.catalog()["people"].keys()[0]
	elif active_tab == "night" and not Bonds.is_night_contact(selected):
		selected = Bonds.night_catalog()["people"].keys()[0]
	_draw(true, false)

func _select(id: String) -> void:
	selected = id
	gift_reaction = false
	confirm_break_id = ""
	if view_mode == "person" and is_instance_valid(person_detail_box) and is_instance_valid(roster_list_box):
		_update_roster_selection()
		_draw_person_detail()
		return
	_draw(false, true)

func _add_portrait(parent: Control, person: Dictionary, person_id: String = "") -> void:
	var level := GameSession.bonds.level(person_id) if not person_id.is_empty() else 1
	var emotion := "smile" if (gift_reaction or level >= 3) else ("think" if level == 2 else "neutral")
	var texture := Art.get_portrait_for_line(
		str(person.get("name", "")), "", Bonds.is_night_contact(person_id), "", "",
		person_id, emotion, str(person.get("portrait", ""))
	)
	if texture != null:
		var frame := Rect2(0, 4, 260, 434) if person_id == contact else Rect2(0, 8, 260, 470)
		var pic := _portrait_rect(parent, frame)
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
	var target: Control = person_detail_box if is_instance_valid(person_detail_box) else body
	UI.porcelain_label(target, "当面赠礼", Rect2(538, 474, 540, 24), 16)
	var picker := OptionButton.new()
	picker.position = Vector2(538, 504)
	picker.size = Vector2(410, 41)
	picker.add_theme_stylebox_override("normal", UI.style(UI.PORCELAIN, UI.GLASS_EDGE))
	picker.add_theme_color_override("font_color", UI.INK)
	for id: String in GameSession.trade.inventory:
		var gain := GameSession.bonds.gift_value(selected, id)
		picker.add_item("%s  ×%d  ·  好感 +%d" % [Trade.item(id)["name"], GameSession.trade.quantity(id), gain])
		picker.set_item_metadata(picker.item_count - 1, id)
	target.add_child(picker)
	if picker.item_count == 0:
		picker.add_item("背包里还没有礼物")
		picker.disabled = true
	picker.select(0)
	var gift := UI.glass_button(target, "送出", Rect2(960, 504, 125, 41), func() -> void:
		var id: String = picker.get_selected_metadata()
		if GameSession.give_bond_gift(selected, id):
			gift_reaction = true
			_draw(false, true)
	, true)
	gift.disabled = picker.disabled or int(GameSession.bonds.points.get(selected, 0)) >= Bonds.MAX_POINTS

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

func has_sub_modal() -> bool:
	return is_instance_valid(reader)

func handle_cancel() -> bool:
	if is_instance_valid(reader):
		remove_child(reader)
		reader.queue_free()
		reader = null
		_draw(true)
		return true
	return false
