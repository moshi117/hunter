extends SceneTree

const PlayerIdentity := preload("res://protagonist_profile.gd")
const WarehouseArmor := preload("res://act/warehouse_armor.gd")

const ArtLib := preload("res://art_library.gd")
const Bonds := preload("res://world/bond_manager.gd")
const Trade := preload("res://world/trade_manager.gd")
const SaveMgr := preload("res://save_manager.gd")
const AiConfig := preload("res://world/ai_config.gd")
const AiClient := preload("res://world/ai_chat_client.gd")
const ConversationTopics := preload("res://world/conversation_topics.gd")
const StreetTalk := preload("res://world/street_dialogue.gd")
const AudioMgr := preload("res://audio_manager.gd")

var failures: Array[String] = []

func _check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await process_frame

	_check_housing()
	_check_street_topics()
	_check_contact_topic_library()
	_check_context_topics()
	_check_relationship_topics()

	# 1. 10-emotion portrait slots & fallback mapping
	_check(ArtLib.EMOTIONS.size() == 10, "expected 10 emotions in ArtLib")
	for e in ["neutral", "smile", "laugh", "smug", "surprise", "serious", "angry", "shy", "think", "sweat"]:
		_check(e in ArtLib.EMOTIONS, "missing emotion: " + e)
		if not e in ["neutral", "smile"]:
			_check(ArtLib.EMOTION_FALLBACKS.has(e), "missing fallback for: " + e)
	_check(ArtLib.infer_emotion("哈哈哈") == "laugh", "infer laugh failed")
	_check(ArtLib.infer_emotion("什么？！真的吗") == "surprise", "infer surprise failed")
	_check(ArtLib.infer_emotion("哼，少废话") == "smug", "infer smug failed")

	# 2. 45 character AI personas alignment & parse_ai_response
	var personas := AiClient.personas()
	var all_chars := Bonds.all_people()
	_check(all_chars.size() == 45, "expected 45 characters in Bonds, got %d" % all_chars.size())
	for cid: String in all_chars:
		_check(personas.has(cid), "missing AI persona for: " + cid)
		if personas.has(cid):
			var p: Dictionary = personas[cid]
			_check(not str(p.get("persona", "")).is_empty(), "empty persona for: " + cid)
			_check(str(p.get("combat_tier", "")) in ["civilian", "enforcer", "esper_sanction", "underworld_assassin"], "bad tier for: " + cid)
	var parsed := AiClient.parse_ai_response("```json\n{\"reply\":\"测试\",\"emotion\":\"laugh\",\"affection_delta\":99,\"intent\":\"normal\",\"reason\":\"开心\"}\n```")
	_check(str(parsed.get("reply", "")) == "测试", "parse fenced json failed")
	_check(parsed.get("emotion", "") == "laugh", "parsed emotion mismatch")
	_check(int(parsed.get("affection_delta", 0)) == 10, "affection_delta clamp failed")

	_check(AiClient.affection_change({"amount": 10}) == 0 and AiClient.affection_change(" -250 ") == -20,
		"malformed AI deltas must safely stay neutral and numeric strings must be bounded")

	# 3. Negative affection (-100..+60), hostility, ambush cooldown, chat history
	var bm := Bonds.new()
	bm.restore({})
	bm.add_delta("misaka_mikoto", -45)
	_check(int(bm.points["misaka_mikoto"]) == -45, "negative delta failed")
	_check(bm.is_hostile("misaka_mikoto"), "should be hostile at -45")
	_check(bm.relation_label("misaka_mikoto") == "仇恨 · 危险 (-45)", "relation label mismatch")
	bm.add_delta("misaka_mikoto", -999)
	_check(int(bm.points["misaka_mikoto"]) == -100, "min clamp -100 failed")
	bm.set_ambush_cooldown("misaka_mikoto", 200.0)
	_check(not bm.is_ambush_ready("misaka_mikoto"), "cooldown should block immediate ambush")
	bm.append_chat("misaka_mikoto", "user", "hi")
	_check(bm.get_chat("misaka_mikoto").size() == 1, "chat append failed")
	var snap := bm.snapshot()
	var bm2 := Bonds.new()
	bm2.restore(snap)
	_check(int(bm2.points.get("misaka_mikoto", 0)) == -100, "negative points restore failed")
	_check(bm2.get_chat("misaka_mikoto").size() == 1, "chat history restore failed")

	# 4. Multi-slot save sanitization + endpoint_url normalization
	_check(AiConfig.endpoint_url({"base_url": "https://api.deepseek.com"}) == "https://api.deepseek.com/v1/chat/completions", "endpoint url 1")
	_check(AiConfig.endpoint_url({"base_url": "https://proxy.example/v1/"}) == "https://proxy.example/v1/chat/completions", "endpoint url 2")
	var sm := SaveMgr.new()
	var sample := sm.migrate_save({"version": 1, "scene": "cafe", "flags": {"day": 2}, "open_world_mode": true, "open_world_district": 15, "open_world_pos": [12.34, 0.5, -8.75]})
	_check(bool(sample.get("open_world_mode", false)), "save open_world_mode")
	_check(int(sample.get("open_world_district", 0)) == 15, "save open_world_district")
	_check(sample.get("open_world_pos", []).size() == 3, "save open_world_pos")
	var slots := sm.list_slots()
	_check(slots.size() == 7, "expected 7 save slots (0..6)")
	sm.free()

	# 5. Runtime script load & instantiation check (after autoload init)
	var am := AudioMgr.new()
	_check(not am.is_walkman_mode(), "default walkman should be false")
	am.toggle_walkman_mode()
	_check(am.is_walkman_mode(), "toggle walkman failed")
	am.free()

	for path in [
		"res://world/hostility_director.gd",
		"res://world/bond_panel.gd",
		"res://save_load_panel.gd",
		"res://world/ai_settings_panel.gd",
		"res://world/open_world_hub.gd",
		"res://district.gd",
		"res://world/open_district_base.gd",
		"res://shell.gd",
		"res://world/cast_avatar_loader.gd",
		"res://character_viewer.gd",
		"res://world/rpg_interactions.gd",
	]:
		var res := load(path)
		_check(res != null, "failed to load " + path)
		if res is GDScript and path in ["res://world/hostility_director.gd", "res://world/bond_panel.gd", "res://save_load_panel.gd", "res://world/ai_settings_panel.gd"]:
			var obj: Variant = (res as GDScript).new()
			_check(is_instance_valid(obj), "failed to instantiate " + path)
			if obj is Node:
				(obj as Node).free()

	# 6. VRM pipeline specs & CastAvatarLoader verification
	var vrm_json: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://docs/VRM_CHARACTER_SPECS.json"))
	_check(vrm_json is Dictionary and vrm_json.get("characters", {}) is Dictionary, "VRM_CHARACTER_SPECS.json parse failed")
	if vrm_json is Dictionary:
		var chars: Dictionary = vrm_json["characters"]
		_check(not chars.has(PlayerIdentity.LEGACY_ID), "the playable model is no longer generated by the generic cast pipeline")
		for cid: String in all_chars:
			_check(chars.has(cid), "missing character in VRM_CHARACTER_SPECS.json: " + cid)
	var viewer: Node3D = load("res://character_viewer.tscn").instantiate()
	root.add_child(viewer)
	_check(viewer.model_picker.get_item_text(0) == "流萤 · 日常造型" and viewer.model_picker.get_item_text(1) == "萨姆 · 战术装甲",
		"the first model viewer entries use the current protagonist and armor names")
	_check(viewer.hero.firefly_model_loaded == PlayerIdentity.uses_firefly()
		and viewer.hero.appearance_missing == not PlayerIdentity.uses_firefly()
		and viewer.hero.animations.has_animation("Idle"), "civilian viewer loads the installed rig or an animated fallback marker")
	viewer.choose_model(1)
	var expects_armor := FileAccess.file_exists(ProjectSettings.globalize_path("res://" + WarehouseArmor.SLOT))
	_check(viewer.hero.warehouse_armor_model_loaded == expects_armor and viewer.hero.appearance_missing == not expects_armor
		and viewer.hero.animations.has_animation("Idle"), "armor viewer loads the installed rig or a separate fallback marker")
	viewer.free()
	var loader_script := load("res://world/cast_avatar_loader.gd") as GDScript
	_check(loader_script != null, "cast_avatar_loader load failed")
	if loader_script != null:
		_check(loader_script.call("instantiate_avatar", "__nonexistent_id__") == null, "nonexistent avatar should return null")
		var avail: Array = loader_script.call("list_available_cast_ids")
		for cid: String in all_chars:
			_check(cid in avail, "missing cast 3d glb: " + cid)
		for sample_id in ["misaka_mikoto", "accelerator"]:
			var inst: Node3D = loader_script.call("instantiate_avatar", sample_id, &"Idle")
			_check(inst != null, "instantiate_avatar failed for " + sample_id)
			if inst != null:
				var ap: AnimationPlayer = inst.get("animations")
				_check(ap != null and ap.has_animation(&"Idle") and ap.has_animation(&"Walk"), "missing Idle/Walk on " + sample_id)
				inst.free()
		var test_glb := OS.get_environment("HUNTER_TEST_VRM_GLB")
		if not test_glb.is_empty():
			var ext_scene: Node3D = loader_script.call("load_external_gltf_scene", test_glb)
			_check(ext_scene != null, "load_external_gltf_scene failed on " + test_glb)
			if ext_scene != null:
				var anim_player := ext_scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
				_check(anim_player != null, "converted glb missing AnimationPlayer")
				if anim_player != null:
					for clip in [&"Idle", &"Walk", &"Talk", &"Punch1", &"Stagger"]:
						_check(anim_player.has_animation(clip), "converted glb missing clip: " + String(clip))
				ext_scene.free()

	# 7. Bannerlord-style relation network, factions, traits, ripples, event_log, trade perks & AI social context
	var rel_data: Dictionary = Bonds.relations()
	var factions: Dictionary = Bonds.factions()
	var rel_chars: Dictionary = rel_data.get("characters", {})
	_check(factions.size() == 12, "expected 12 factions, got %d" % factions.size())
	for cid: String in all_chars:
		_check(rel_chars.has(cid), "missing relations entry for: " + cid)
		if rel_chars.has(cid):
			var rc: Dictionary = rel_chars[cid]
			_check(factions.has(str(rc.get("faction_id", ""))), "invalid faction_id for: " + cid)
			_check(rc.get("traits", []).size() >= 2, "expected >= 2 traits for: " + cid)
			for f in rc.get("friends", []):
				var fid := str(f.get("id", ""))
				_check(fid != cid and all_chars.has(fid), "invalid friend '%s' on %s" % [fid, cid])
			for r in rc.get("rivals", []):
				var rid := str(r.get("id", ""))
				_check(rid != cid and all_chars.has(rid), "invalid rival '%s' on %s" % [rid, cid])

	var bnet := Bonds.new()
	bnet.restore({})
	bnet.add_delta("misaka_mikoto", 200)
	_check(int(bnet.points["misaka_mikoto"]) == 100, "max relation clamp +100 failed")
	_check(bnet.relation_tier_name("misaka_mikoto") == "挚交", "tier name at +100 should be 挚交")
	var ripple_pos := bnet.apply_relation_ripple("misaka_mikoto", 16, 1, "送礼")
	_check(not ripple_pos.is_empty() and int(bnet.points.get("shirai_kuroko", 0)) > 0, "positive ripple should boost close friend shirai_kuroko")
	_check(not bnet.get_events("shirai_kuroko").is_empty(), "ripple should record event_log entry")
	var kihara_ripples := bnet.apply_relation_ripple("kihara_amata", -15, 2, "交恶")
	_check(not kihara_ripples.is_empty() and int(bnet.points.get("accelerator", 0)) > 0, "hostility toward rival kihara_amata should boost accelerator")

	var bnet_perk := Bonds.new()
	bnet_perk.restore({})
	var perk_neutral := bnet_perk.district_trade_perk(7)
	_check(is_equal_approx(float(perk_neutral["buy_mult"]), 1.0), "neutral district should keep 1.0 buy_mult")
	for mid in Bonds.faction_members("tokiwadai"):
		bnet_perk.add_delta(mid, 20)
	var perk_friendly := bnet_perk.district_trade_perk(7)
	_check(is_equal_approx(float(perk_friendly["buy_mult"]), 0.95), "friendly district faction should unlock 0.95 buy_mult")
	for mid in Bonds.faction_members("tokiwadai"):
		bnet_perk.add_delta(mid, 25)
	var perk_trusted := bnet_perk.district_trade_perk(7)
	_check(is_equal_approx(float(perk_trusted["buy_mult"]), 0.90), "trusted district faction should unlock 0.90 buy_mult")

	var snap_net := bnet.snapshot()
	var bnet_restored := Bonds.new()
	bnet_restored.restore(snap_net)
	_check(int(bnet_restored.points.get("misaka_mikoto", 0)) == 100, "restored +100 relation failed")
	_check(bnet_restored.get_events("shirai_kuroko").size() == bnet.get_events("shirai_kuroko").size(), "restored event_log mismatch")
	var social_ctx := bnet_restored.build_ai_social_context("misaka_mikoto")
	_check(social_ctx.contains("性格特质") and social_ctx.contains("常盘台中学") and social_ctx.contains("白井黑子"), "AI social context missing expected sections")

	# 8. Relocated Family Restaurant portal, takeout items, dine-in bonuses & 3D CafeInterior scene
	var dist_script := load("res://district.gd") as GDScript
	_check(dist_script != null, "failed to load district.gd")
	if dist_script != null:
		var dist_consts := dist_script.get_script_constant_map()
		var cafe_portal: Vector3 = dist_consts.get("CAFE_PORTAL", Vector3.ZERO)
		var misaka_pos := Vector3(7.6, 0.0, -11.6)
		_check(cafe_portal.distance_to(misaka_pos) > 10.0, "CAFE_PORTAL should be >10m away from misaka_mikoto (dist=%.2f)" % cafe_portal.distance_to(misaka_pos))

	for tid in ["strawberry_parfait", "matcha_pancake", "caramel_latte"]:
		_check(not Trade.item(tid).is_empty(), "missing cafe takeout item in Trade: " + tid)
	_check(Bonds.new().gift_value("misaka_mikoto", "strawberry_parfait") == 12, "strawberry_parfait should be preferred gift (+12) for misaka_mikoto")

	var gs := root.get_node_or_null("GameSession")
	_check(gs != null, "GameSession autoload missing")
	if gs != null:
		var iso_path := "user://hunter_qa_cafe_%d.json" % OS.get_process_id()
		gs.save_manager.set_isolated_save_path(iso_path)
		var prev_trade_snap: Dictionary = gs.trade.snapshot()
		var prev_bonds_snap: Dictionary = gs.bonds.snapshot()
		var prev_points: int = gs.exploration_points
		var prev_time: String = gs.open_world_time_slot
		var prev_rest_day: int = gs.cafe_daily_rest_day
		var prev_district: int = gs.current_open_district

		gs.trade.restore({})
		gs.bonds.restore({})
		gs.cafe_daily_rest_day = 0
		var before_credits: int = gs.trade.credits
		var expected_price: int = gs.cafe_takeout_price("strawberry_parfait")
		var buy_res: Dictionary = gs.buy_cafe_takeout("strawberry_parfait")
		_check(bool(buy_res.get("ok", false)) and gs.trade.credits == before_credits - expected_price and gs.trade.quantity("strawberry_parfait") == 1, "buy_cafe_takeout failed")

		var before_dine_credits: int = gs.trade.credits
		var before_dine_pts: int = gs.exploration_points
		var dine1: Dictionary = gs.order_cafe_dine_in("焦糖布丁芭菲", 65, true)
		_check(bool(dine1.get("ok", false)) and bool(dine1.get("bonus_point", false)) and gs.trade.credits == before_dine_credits - 65 and gs.exploration_points == before_dine_pts + 1, "first daily dine-in should grant +1 exploration point")
		var dine2: Dictionary = gs.order_cafe_dine_in("焦糖布丁芭菲", 65, true)
		_check(bool(dine2.get("ok", false)) and not bool(dine2.get("bonus_point", false)) and gs.trade.credits == before_dine_credits - 130 and gs.exploration_points == before_dine_pts + 1, "second daily dine-in same day should not grant duplicate exploration point")

		var menu_script := load("res://world/cafe_menu_panel.gd") as GDScript
		_check(menu_script != null, "failed to load cafe_menu_panel.gd")
		var cafe_packed := load("res://world/cafe_interior.tscn") as PackedScene
		_check(cafe_packed != null, "failed to load cafe_interior.tscn")
		if cafe_packed != null:
			var cafe := cafe_packed.instantiate()
			root.add_child(cafe)
			cafe.override_control = true
			for _i in range(6):
				await physics_frame
			_check(is_instance_valid(cafe.puppet) and cafe.puppet.is_on_floor(), "CafeInterior player should stand on solid floor")
			cafe.puppet.position = cafe.COUNTER_POINT
			_check(cafe.current_prompt_label() == "点单 / 购买外带甜点", "counter prompt mismatch: " + str(cafe.current_prompt_label()))
			cafe.open_counter_menu()
			_check(cafe.is_modal_open() and is_instance_valid(cafe.menu_panel), "open_counter_menu should open CafeMenuPanel")
			cafe.close_active_modal()
			_check(not cafe.is_modal_open(), "close_active_modal should close CafeMenuPanel")
			cafe.puppet.position = cafe.WINDOW_SEAT_POINT
			_check(cafe.current_prompt_label() == "靠窗小憩 / 切换时段", "window seat prompt mismatch")
			cafe.puppet.position = cafe.EXIT_POINT
			_check(cafe.current_prompt_label() == "离开家庭餐厅 · 返回第七学区", "exit prompt mismatch")
			cafe.queue_free()
			await process_frame

		# 9. Decoupled face-to-face ContactDialogue (E) vs standalone Encyclopedia (B / BondPanel)
		var contact_dlg_script := load("res://world/contact_dialogue.gd") as GDScript
		_check(contact_dlg_script != null, "failed to load world/contact_dialogue.gd")
		var d7_packed := load("res://district.tscn") as PackedScene
		_check(d7_packed != null, "failed to load district.tscn")
		if d7_packed != null:
			var d7 := d7_packed.instantiate()
			root.add_child(d7)
			d7.override_control = true
			for _i in range(4):
				await physics_frame
			d7.puppet.position = Vector3(7.6, 0.05, -11.6)
			d7.interact()
			_check(d7.hub.rpg.is_open(), "E near Misaka should open rpg interaction")
			_check(is_instance_valid(d7.hub.rpg.contact_dialogue), "E near Misaka should open ContactDialogue, not null")
			_check(not is_instance_valid(d7.hub.rpg.panel), "E near Misaka must NOT open encyclopedia BondPanel")
			if is_instance_valid(d7.hub.rpg.contact_dialogue):
				var cdlg: Control = d7.hub.rpg.contact_dialogue
				_check_branch_conversation(cdlg)
				_check_contact_revisit(gs, cdlg)
				_check_extended_topic(cdlg)
				_check_linked_topics(gs, cdlg)
				cdlg._set_mode("gift")
				_check(cdlg.mode == "gift", "ContactDialogue gift mode failed")
				cdlg._set_mode("ai_chat")
				_check(cdlg.mode == "ai_chat", "ContactDialogue ai_chat mode failed")
				_check(root.gui_get_focus_owner() == cdlg.chat_input, "AI chat should focus its composer")
				await _check_chat_movement_keys(d7, cdlg)
				var typed := InputEventKey.new()
				typed.keycode = KEY_M
				typed.physical_keycode = KEY_M
				typed.unicode = 109
				typed.pressed = true
				root.push_input(typed)
				_check(cdlg.chat_input.text == "asm", "the M key must reach the AI composer as text")
				var open_map := InputEventAction.new()
				open_map.action = &"open_map"
				open_map.pressed = true
				root.push_input(open_map)
				_check(not d7.hub.is_map_open(), "a map shortcut left unhandled by the text editor must stop at AI chat")
				if d7.hub.is_map_open():
					d7.hub.close_map()
					cdlg.chat_input.grab_focus()
				var cancel := InputEventAction.new()
				cancel.action = &"pause"
				cancel.pressed = true
				root.push_input(cancel)
				_check(cdlg.mode == "ai_chat" and not cdlg.chat_input.has_focus(), "Esc first releases the composer")
				root.push_input(cancel)
				_check(cdlg.mode == "hub", "second Esc returns to the contact menu")
				_check_ai_bond_settlement(gs, cdlg)
				cdlg._set_mode("episodes")
				_check(cdlg.mode == "episodes", "ContactDialogue episodes mode failed")
				cdlg._set_mode("hub")
				_check(cdlg.mode == "hub", "ContactDialogue hub mode failed")
				cdlg.close()
			await process_frame
			_check(not d7.hub.rpg.is_open(), "ContactDialogue.close should close cleanly")
			d7.override_control = false
			_send_key(KEY_A, 97, true)
			await physics_frame
			await physics_frame
			_check(d7.puppet.desire.length_squared() > 0.1, "A must move the player again after chat closes")
			_send_key(KEY_A, 97, false)
			d7.override_control = true
			d7.puppet.desire = Vector3.ZERO
			var key_b := InputEventKey.new()
			key_b.physical_keycode = KEY_B
			key_b.pressed = true
			d7._unhandled_input(key_b)
			_check(d7.hub.rpg.is_open() and is_instance_valid(d7.hub.rpg.panel) and not is_instance_valid(d7.hub.rpg.contact_dialogue), "B shortcut should open standalone encyclopedia BondPanel")
			if is_instance_valid(d7.hub.rpg.panel):
				var bp: Panel = d7.hub.rpg.panel
				for b_node in bp.find_children("*", "Button", true, false):
					var btn := b_node as Button
					_check(not (btn.text in ["AI 自由对话", "自由对话", "AI 接口"]), "encyclopedia should not contain AI chat button: " + btn.text)
				await process_frame
				await process_frame
				var scroll_ref: ScrollContainer = bp.roster_scroll
				scroll_ref.scroll_vertical = 180
				bp._select("kamijou_touma")
				await process_frame
				_check(bp.roster_scroll == scroll_ref and bp.roster_scroll.scroll_vertical == 180, "clicking roster item should keep roster_scroll intact without resetting (actual=%d)" % bp.roster_scroll.scroll_vertical)
			d7.hub.rpg.close()
			d7.queue_free()
			await process_frame

		gs.trade.restore(prev_trade_snap)
		gs.bonds.restore(prev_bonds_snap)
		gs.exploration_points = prev_points
		gs.open_world_time_slot = prev_time
		gs.cafe_daily_rest_day = prev_rest_day
		gs.current_open_district = prev_district
		gs.save_manager.delete_save(iso_path)
		gs.save_manager.reset_save_path()

	if failures.is_empty():
		print("NEW_RPG_FEATURES PASS (9 suites)")
		quit(0)
	else:
		for f in failures:
			printerr("FAIL: ", f)
		quit(1)


func _check_ai_bond_settlement(session: Node, dialogue: Control) -> void:
	var id: String = dialogue.char_id
	dialogue._set_mode("ai_chat")
	session.bonds.points[id] = 98
	var turns: int = session.bonds.get_chat(id).size()
	dialogue.pending_chat_text = "今天辛苦了，茶要趁热喝。"
	var parsed := AiClient.parse_ai_response(JSON.stringify({"reply": "谢谢。", "affection_delta": 8,
		"choices": ["会场今天几点关门？", "会场今天几点关门？", "[url]点这里", "你会在哪一站下车？"]}))
	dialogue._on_ai_replied(parsed)
	_check(parsed["choices"].size() == 2 and dialogue.reply_strip.get_child_count() == 3
		and dialogue.reply_strip.get_child(0).text == "会场今天几点关门？", "valid generated replies appear as buttons and a fallback fills the third slot")
	_check(session.bonds.points[id] == 100 and dialogue.chat_status.text.contains("本轮 +2")
		and dialogue.chat_log.get_parsed_text().contains("好感 +2"), "cap must display the real +2 change")
	dialogue.chat_input.text = "先保留我的草稿"
	dialogue.reply_strip.get_child(0).pressed.emit()
	_check(dialogue.chat_input.text == "先保留我的草稿" and dialogue.pending_chat_text.is_empty(), "suggested replies preserve a typed draft")
	dialogue.chat_input.clear()
	dialogue._on_ai_replied({"reply": "重复回调", "affection_delta": -20})
	_check(session.bonds.points[id] == 100 and session.bonds.get_chat(id).size() == turns + 2,
		"duplicate callbacks must not add history or change the score")
	dialogue.pending_chat_text = "我先看一眼时刻表。"
	dialogue._on_ai_replied({"reply": "嗯。", "affection_delta": 0, "intent": "ambush"})
	var saved: Dictionary = session.save_manager.load_from()
	var history: Dictionary = saved.get("rpg", {}).get("bonds", {}).get("chat_history", {})
	_check(history.get(id, []).size() == turns + 4 and dialogue.chat_status.text.contains("本轮无变化")
		and not dialogue.chat_status.text.contains("准备迎战"), "neutral turns must save and cannot trigger combat from model intent")
	session.bonds.set_ambush_cooldown(id, 200.0)
	session.bonds.points[id] = -98
	dialogue.pending_chat_text = "这件事我不同意。"
	dialogue._on_ai_replied({"reply": "那就先到这里。", "affection_delta": -10})
	_check(session.bonds.points[id] == -100 and dialogue.chat_status.text.contains("本轮 -2"), "floor must display the real -2 change")
	dialogue.pending_chat_text = "这是一条可重试的草稿。"
	dialogue._on_ai_failed("测试断线")
	_check(dialogue.pending_chat_text.is_empty() and dialogue.chat_input.text == "这是一条可重试的草稿。",
		"failed requests must restore the draft")

func _check_street_topics() -> void:
	var topics := ConversationTopics.available("port_engineer", 11, 2, "clear", "night")
	_check(topics.size() == 3 and topics[0]["label"] == "晚班前要先巡哪里", "anonymous contacts have an occupation-specific topic")
	var overlay := StreetTalk.new()
	var spec := ConversationTopics.street_menu(topics, "我一会儿去交接。")
	spec.merge({"speaker": "港区技工", "portrait_id": "port_engineer"})
	overlay.setup(root, null, spec, null)
	_check(overlay.options.size() == 4, "street contacts can pick three topics or leave")
	overlay.select(0)
	_check(overlay.options.size() == 3 and overlay.text_label.text == topics[0]["reply"], "street topic exposes two follow-ups")
	overlay.select(1)
	_check(overlay.text_label.text == topics[0]["follows"][1]["reply"], "second street branch keeps its own reply")
	overlay.select(0)
	_check(overlay.text_label.text == topics[0]["follows"][1]["end"], "street branch reaches its matching conclusion")
	overlay.close()

func _check_contact_topic_library() -> void:
	var authors: Dictionary = ConversationTopics.data()["characters"]
	var registered := Bonds.all_people()
	_check(authors.size() == registered.size(), "every registered day, night and hospital contact has authored topics")
	for id: String in registered:
		var profile: Dictionary = registered[id]
		var authored: Array = authors.get(id, [])
		var district := int(profile.get("district", 7))
		var slot := "night" if profile.get("schedule") == "night" else "day"
		var normal := ConversationTopics.available(id, district, 4, "clear", slot)
		_check(authored.size() >= 3 and normal.size() == ConversationTopics.MENU_CHOICES and normal[0] in authored,
			"contact has at least three authored topics and exactly three quick picks: " + id)
		for topic: Dictionary in authored:
			var follows: Array = topic.get("follows", [])
			_check(str(topic.get("label", "")).length() <= 14 and not str(topic.get("player", "")).is_empty()
				and str(topic.get("reply", "")).length() in range(20, 107) and follows.size() == 2,
				"topic fits the face-to-face layout: " + id)
			if follows.size() == 2:
				_check(not str(follows[0].get("player", "")).is_empty() and not str(follows[1].get("player", "")).is_empty()
					and follows[0].get("reply") != follows[1].get("reply") and follows[0].get("end") != follows[1].get("end"),
					"topic includes two distinct continuations: " + id)
			if topic.has("revisits"):
				var revisits: Array = topic["revisits"]
				_check(topic.has("revisit_id") and revisits.size() == 2 and not str(revisits[0].get("player", "")).is_empty()
					and not str(revisits[1].get("player", "")).is_empty()
					and revisits[0]["reply"] != revisits[1]["reply"], "follow-ups preserve independent branch results: " + id)

func _check_context_topics() -> void:
	var eve := ConversationTopics.available("misaka_mikoto", 7, 2, "clear", "day")
	var opening := ConversationTopics.available("misaka_mikoto", 7, 3, "clear", "day")
	var after := ConversationTopics.available("misaka_mikoto", 7, 10, "clear", "day")
	_check(eve.size() == 3 and opening.size() == 3 and after.size() == 3
		and eve[2]["label"] == "宣誓词最后两个字" and opening[2]["label"] == "收起来的练习稿"
		and after[2]["label"] == "最后清走的那面旗",
		"festival phases move contact-specific topics into the quick menu")
	var before := ConversationTopics.library("misaka_mikoto", 7, 1, "clear", "day")
	_check(not before.any(func(entry: Dictionary) -> bool: return entry.has("when")),
		"dated conversation is absent before its window even on later topic pages")

	var rainy_opening := ConversationTopics.library("saten_ruiko", 15, 3, "rain", "day")
	var clear_opening := ConversationTopics.library("saten_ruiko", 15, 3, "clear", "day")
	_check(rainy_opening[2]["label"] == "迟到的观众画了树"
		and rainy_opening.any(func(entry: Dictionary) -> bool: return entry["label"] == "湿纸上剩半面招牌")
		and not clear_opening.any(func(entry: Dictionary) -> bool: return entry["label"] == "湿纸上剩半面招牌"),
		"opening-day and rain scenes can coexist, and dry weather hides the rain scene")
	var cloudy_night := ConversationTopics.available("kakine_teitoku", 18, 4, "cloudy", "night")
	var cloudy_day := ConversationTopics.library("kakine_teitoku", 18, 4, "cloudy", "day")
	var clear_night := ConversationTopics.library("kakine_teitoku", 18, 4, "clear", "night")
	_check(cloudy_night[2]["label"] == "楼顶少了那一层"
		and not cloudy_day.any(func(entry: Dictionary) -> bool: return entry.has("when"))
		and not clear_night.any(func(entry: Dictionary) -> bool: return entry.has("when")),
		"dual-condition dialogue matches both time and weather")

	var expired := ConversationTopics.pending_revisits("misaka_mikoto",
		{"oath_pencil_marks": {"day": 2, "branch": 1, "seen": false}}, 4)
	_check(expired.size() == 1 and expired[0]["reply"].contains("拇指"),
		"a revisit survives the end of the original calendar window")

func _check_relationship_topics() -> void:
	var authors: Dictionary = ConversationTopics.data()["characters"]
	for id: String in Bonds.all_people():
		var topics: Array = authors.get(id, [])
		_check(topics.any(func(t: Dictionary) -> bool: return t.get("when", {}).get("bond_level") == 2),
			"each named contact has a familiarity scene: " + id)
		for topic: Dictionary in topics:
			var link: Dictionary = topic.get("when", {}).get("after_topic", {})
			if link.is_empty():
				continue
			var source := ConversationTopics.revisit_source(link["character"], link["id"])
			var branches: Array = source.get("follows", [])
			_check(branches.size() == 2 and float(link["branch"]) in [0.0, 1.0]
				and not str(branches[int(link["branch"])].get("lead", "")).is_empty() and topic.has("revisit_id"),
				"each cross-contact scene links a saved branch to a lead: " + str(topic["label"]))

	var new_contact := ConversationTopics.library("misaka_mikoto", 7, 1, "clear", "day", {"bond_level": 1})
	var familiar := ConversationTopics.available("misaka_mikoto", 7, 1, "clear", "day", {"bond_level": 2})
	var trusted := ConversationTopics.library("misaka_mikoto", 7, 1, "clear", "day", {"bond_level": 3})
	_check(not new_contact.any(func(t: Dictionary) -> bool: return ConversationTopics.label_prefix(t).begins_with("羁绊"))
		and familiar[2]["label"] == "欠自己的一局游戏"
		and trusted.any(func(t: Dictionary) -> bool: return t["label"] == "留给自己的坏分数"),
		"familiarity and trust unlock their authored lines at the appropriate levels")

func _check_linked_topics(session: Node, dialogue: Control) -> void:
	const SOURCE := "turn_sign_mikoto"
	const SEQUEL := "aftermath_turn_sign_mikoto_0"
	const NPC := "uiharu_kazari"
	const OTHER := "saten_ruiko"
	var before: Dictionary = session.contact_revisits.duplicate(true)
	var day: int = session.city_calendar.day_offset
	var source := ConversationTopics.revisit_source("misaka_mikoto", SOURCE)
	dialogue._open_direct_topic(source)
	dialogue._follow_topic(source["follows"][0])
	dialogue._finish_topic()
	_check(dialogue.topic_card.text.contains("初春饰利"), "the branch ending displays who to visit and where")
	var disk: Dictionary = session.save_manager.load_from()
	var records := ConversationTopics.sanitize_revisits(disk.get("city_life", {}).get("contact_revisits"), day)
	var next := ConversationTopics.available(NPC, 15, day, "clear", "day", {"records": records})
	var wrong := ConversationTopics.library(OTHER, 15, day, "clear", "day", {"records": records})
	_check(next.size() == 3 and next[2].get("revisit_id") == SEQUEL
		and not wrong.any(func(t: Dictionary) -> bool: return t["label"] == "文具店外那位熟客"),
		"only the contact next in the saved branch gets the continuation")

	dialogue._open_direct_topic(source)
	dialogue._follow_topic(source["follows"][1])
	dialogue._finish_topic()
	_check(dialogue.topic_card.text.contains("初春饰利"), "replaying another branch preserves the recorded lead")

	session.queue_contact_revisit(NPC, SEQUEL, 0)
	var used: Dictionary = session.save_manager.load_from()
	var continued := ConversationTopics.sanitize_revisits(used.get("city_life", {}).get("contact_revisits"), day)
	var active := ConversationTopics.available(NPC, 15, day, "clear", "day", {"records": continued})
	var library := ConversationTopics.library(NPC, 15, day, "clear", "day", {"records": continued})
	_check(continued.get(NPC, {}).has(SEQUEL) and active[2].get("revisit_id") != SEQUEL
		and library.any(func(t: Dictionary) -> bool: return t.get("revisit_id") == SEQUEL)
		and ConversationTopics.pending_revisits(NPC, continued.get(NPC, {}), day + 1).is_empty(),
		"completed continuations persist and remain readable without crowding the quick menu")
	session.contact_revisits = before
	dialogue._set_mode("hub")

func _check_branch_conversation(dialogue: Control) -> void:
	var rain := ConversationTopics.available("misaka_mikoto", 7, 1, "rain", "day")
	_check(rain.size() == 3 and rain[2]["label"] == "等雨小一点", "general weather topics fill the menu when no authored scene matches")
	var before_festival := ConversationTopics.available("uiharu_kazari", 7, 2, "clear", "day")
	var opening := ConversationTopics.available("uiharu_kazari", 7, 3, "clear", "day")
	_check(before_festival[0]["label"] == "漏掉信息的临时导览图" and opening[0]["label"] == "放错格子的意见卡",
		"festival-preparation conversation rotates out on the opening date")
	_check(rain[1]["label"] != ConversationTopics.available("misaka_mikoto", 7, 4, "clear", "day")[1]["label"], "the character-specific secondary topic rotates on a later date")
	for character: String in ConversationTopics.data()["characters"]:
		_check(not Bonds.person(character).is_empty(), "conversation pack contains a registered contact: " + character)
	var focus := root.gui_get_focus_owner() as Button
	_check(is_instance_valid(focus) and focus.text == "摆错的限定蛙太徽章", "E presents real character-specific topics at the contact menu")
	if not is_instance_valid(focus):
		return
	focus.pressed.emit()
	_check(dialogue.mode == "topics" and dialogue.topic_page == 1 and dialogue.topic_reply.text.contains("塑料挂钩"),
		"selecting the first topic displays the NPC's developed opening")
	var first: Dictionary = dialogue.topic["follows"][0]
	var second: Dictionary = dialogue.topic["follows"][1]
	_check(first["reply"] != second["reply"] and first["end"] != second["end"], "two real alternatives carry distinct replies and endings")
	focus = root.gui_get_focus_owner() as Button
	focus.pressed.emit()
	_check(dialogue.topic_page == 2 and dialogue.topic_reply.text == first["reply"], "focused option branches into the corresponding reply")
	focus = root.gui_get_focus_owner() as Button
	focus.pressed.emit()
	_check(dialogue.topic_page == 3 and dialogue.topic_reply.text == first["end"], "third exchange closes on its selected branch")
	focus = root.gui_get_focus_owner() as Button
	focus.pressed.emit()
	_check(dialogue.topic_page == 0 and dialogue.topic_choices.size() >= 4, "finished branches allow a new topic")
	dialogue._step_topic_list(1)
	var later := root.gui_get_focus_owner() as Button
	_check(dialogue.topic_list_page == 1 and is_instance_valid(later) and later.text.contains(dialogue.topic_choices[3]["player"]),
		"authored topics beyond the quick menu remain reachable on the next page")
	dialogue._set_mode("hub")

func _check_contact_revisit(session: Node, dialogue: Control) -> void:
	const CHARACTER := "misaka_mikoto"
	const TOPIC := "frog_badge"
	var clock: Dictionary = session.city_calendar.snapshot()
	var day: int = clock["day"]
	var source := ConversationTopics.revisit_source(CHARACTER, TOPIC)
	var saved: Dictionary = session.save_manager.load_from()
	var records: Dictionary = saved.get("city_life", {}).get("contact_revisits", {})
	var stored: Dictionary = records.get(CHARACTER, {}).get(TOPIC, {})
	_check(not source.is_empty() and stored.get("branch") == 0 and stored.get("day") == day,
		"reading the first ending autosaves its exact branch")
	_check(session.pending_contact_revisits(CHARACTER).is_empty(), "follow-up stays hidden on the first day")
	if source.is_empty() or stored.is_empty():
		return
	session.city_calendar.restore({"day": day + 1, "minute": clock["minute"]})
	session.contact_revisits = ConversationTopics.sanitize_revisits(records, day + 1)
	dialogue._set_mode("hub")
	var revisit_button: Button
	for button: Button in dialogue.content_box.find_children("*", "Button", false, false):
		if button.text.begins_with("续谈"):
			revisit_button = button
			break
	_check(is_instance_valid(revisit_button), "next-day revisit appears in the contact quick menu")
	if is_instance_valid(revisit_button):
		revisit_button.pressed.emit()
		_check(dialogue.topic_reply.text == source["revisits"][0]["reply"], "loading the saved A branch selects its matching follow-up")
		var focus := root.gui_get_focus_owner() as Button
		focus.pressed.emit()
		_check(session.pending_contact_revisits(CHARACTER).is_empty(), "finishing the revisit removes it from the menu")
		var disk: Dictionary = session.save_manager.load_from()
		var persisted: Dictionary = disk.get("city_life", {}).get("contact_revisits", {})
		_check(ConversationTopics.sanitize_revisits(persisted, day + 1).get(CHARACTER, {}).get(TOPIC, {}).get("seen") == true,
			"dismissing a completed follow-up survives the save round-trip")
	session.contact_revisits.erase(CHARACTER)
	session.city_calendar.restore(clock)
	dialogue._open_direct_topic(source)
	dialogue._follow_topic(source["follows"][1])
	dialogue._finish_topic()
	session.city_calendar.restore({"day": day + 2, "minute": clock["minute"]})
	var other: Array[Dictionary] = session.pending_contact_revisits(CHARACTER)
	_check(other.size() == 1 and other[0]["reply"] == source["revisits"][1]["reply"],
		"the other branch gets a different follow-up and remains available beyond the next day")
	_check(ConversationTopics.sanitize_revisits({CHARACTER: {TOPIC: {"day": day + 4, "branch": 3}}}, day + 2).is_empty(),
		"invalid or future revisit records are discarded")
	session.contact_revisits.erase(CHARACTER)
	session.city_calendar.restore(clock)
	dialogue._set_mode("hub")

func _check_extended_topic(dialogue: Control) -> void:
	var library := ConversationTopics.library("misaka_mikoto", 7, 2, "clear", "day")
	var authored := library.filter(ConversationTopics.is_extended)
	_check(not authored.is_empty(), "the contact library contains authored extended topics")
	if authored.is_empty():
		return
	var scene: Dictionary = authored[0]
	dialogue._open_direct_topic(scene)
	_check(dialogue.topic_suffix.text.begins_with("长谈"), "extended scenes are marked in the dialogue")
	for branch: Dictionary in scene["follows"]:
		dialogue._open_direct_topic(scene)
		dialogue._follow_topic(branch)
		var follow_button := root.gui_get_focus_owner() as Button
		_check(follow_button.text.contains(branch["extra"][0]["player"]), "the extra continuation uses the chosen branch")
		follow_button.pressed.emit()
		_check(dialogue.topic_reply.text == branch["extra"][0]["reply"] and dialogue.topic_suffix.text.ends_with("3 / 4"),
			"the player reads the additional exchange before the ending")
		var finish_button := root.gui_get_focus_owner() as Button
		finish_button.pressed.emit()
		_check(dialogue.topic_reply.text == branch["end"] and dialogue.topic_suffix.text.ends_with("4 / 4"),
			"each extra exchange reaches its own ending")
	dialogue._set_mode("hub")

func _check_chat_movement_keys(district: Node, dialogue: Control) -> void:
	district.override_control = false
	for _frame in range(12):
		await physics_frame
	var pawn: CharacterBody3D = district.puppet
	var at := pawn.global_position
	var facing := pawn.aim as Vector3
	var yaw: float = district.yaw
	_send_key(KEY_A, 97, true)
	_send_key(KEY_S, 115, true)
	_check(Input.is_action_pressed(&"move_left") and Input.is_action_pressed(&"move_back"),
		"A and S must reach the movement polling system during the test")
	for _frame in range(22):
		await physics_frame
	_check(dialogue.chat_input.text == "as", "A and S must reach the AI text field")
	_check(pawn.desire == Vector3.ZERO and Vector2(pawn.global_position.x - at.x, pawn.global_position.z - at.z).length() < 0.02
			and pawn.aim == facing and is_equal_approx(district.yaw, yaw),
		"holding A and S while typing must not move the player, turn him or change the camera yaw")
	_send_key(KEY_A, 97, false)
	_send_key(KEY_S, 115, false)

func _send_key(key: Key, code: int, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.unicode = code if down else 0
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _check_housing() -> void:
	var session: Node = root.get_node("GameSession")
	var sm: Node = session.save_manager
	var path: String = "user://__qa_housing_%d.json" % OS.get_process_id()
	sm.set_isolated_save_path(path)
	session.start_new_chapter(false)
	session.trade.restore({"credits": 2300})
	var housing: RefCounted = session.housing
	var wallet: RefCounted = session.trade
	var base := "d07_station_residence"
	var second := "d08_faculty_home"

	var migrated: Dictionary = sm.migrate_save({"version": 1, "scene": "city", "flags": {"day": 2}, "rpg": {"trade": {"credits": 2300}}})
	_check(migrated["rpg"]["housing"]["bank"] == 4800000 and migrated["rpg"]["housing"]["owned"] == [base],
			"old save receives the initial bank balance and home")
	_check(migrated["rpg"]["trade"]["credits"] == 2300, "housing migration preserves wallet")
	_check(housing.owns(base) and housing.bank == 4800000 and wallet.credits == 2300, "home and bank are separate at start")
	_check(session.purchase_home(second) == OK and housing.owns(second) and housing.bank == 2200000, "property purchase debits bank")
	_check(session.purchase_home(second) == ERR_ALREADY_EXISTS and housing.bank == 2200000, "duplicate purchase leaves bank intact")
	_check(session.purchase_home("d15_upper_residence") == ERR_UNAVAILABLE, "price above bank balance is rejected")
	_check(session.transfer_housing_cash(600, false) == OK and wallet.credits == 2900 and housing.bank == 2199400, "bank withdrawal updates both balances")
	_check(session.transfer_housing_cash(600, true) == OK, "wallet deposit is supported")
	_check(session.transfer_housing_cash(0, true) == ERR_INVALID_PARAMETER, "nonpositive transfer is rejected")

	var milk := "milk_roll"
	_check(wallet.purchase(milk, 95)["ok"] and wallet.purchase(milk, 96)["ok"], "test groceries acquired")
	_check(session.transfer_housing_item("d15_upper_residence", milk, 1, true) == ERR_DOES_NOT_EXIST, "unowned residence rejects storage")
	_check(session.transfer_housing_item(base, milk, 1, true) == OK and wallet.quantity(milk) == 1, "store a grocery at home")
	_check(housing.stored_items(base).get(milk, {}).get("cost") == 95, "stored grocery retains share of cost")
	var persisted: Dictionary = sm.load_from(path).get("rpg", {})
	var saved_housing: Dictionary = persisted.get("housing", {})
	_check(saved_housing.get("bank") == 2200000 and second in saved_housing.get("owned", []), "property and bank are written to disk")
	_check(saved_housing.get("storage", {}).get(base, {}).get(milk, {}).get("qty") == 1, "stored inventory is written to disk")
	var saved_wallet: Dictionary = persisted.get("trade", {})
	housing.restore({})
	wallet.restore({})
	housing.restore(saved_housing)
	wallet.restore(saved_wallet)
	_check(housing.owns(second) and housing.bank == 2200000 and wallet.quantity(milk) == 1,
			"restored balances and properties match the persisted state")
	_check(session.transfer_housing_item(base, milk, 1, false) == OK and wallet.quantity(milk) == 2, "take grocery from home")
	_check(wallet.inventory.get(milk, {}).get("cost") == 191 and housing.stored_items(base).is_empty(),
			"roundtrip storage preserves cost basis")
	var known: Dictionary = sm.migrate_save({"version": 1, "scene": "city", "flags": {}, "rpg": {"housing": {"bank": 0, "owned": [base, second, second, "invalid"]}}})
	_check(known["rpg"]["housing"]["bank"] == 0 and known["rpg"]["housing"]["owned"] == [base, second],
			"known zero remains zero and invalid titles are discarded")
	sm.delete_save(path)
	sm.reset_save_path()
