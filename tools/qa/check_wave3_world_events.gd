extends SceneTree

const Bonds := preload("res://world/bond_manager.gd")
const Threads := preload("res://world/terminal_threads.gd")
const BattleDriver := preload("res://tools/qa/turn_battle_driver.gd")
const WINDOW_SIZE := Vector2i(1600, 900)
const TEST_DAY := 6
const NIGHT_MINUTE := 21 * 60
const SOUP := "hot_corn_soup"
const RITA := "iizumi_rita"
const SEIKE := "seike_taroumaru"
const MUGINO := "mugino_shizuri"
const KAKINE := "kakine_teitoku"
const KUROKO := "shirai_kuroko"
const MISAKI := "shokuhou_misaki"

var session: Node
var save_path := "user://__qa_wave3_%d.json" % OS.get_process_id()
var shots := ""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wave3-shots="):
			shots = arg.trim_prefix("--wave3-shots=")
	call_deferred("_run")

func _run() -> void:
	session = root.get_node("GameSession")
	session.display_settings.live_dialogue = true
	session.start_new_chapter(false)
	session.save_manager.set_isolated_save_path(save_path)
	if not shots.is_empty():
		root.mode = Window.MODE_WINDOWED
		root.size = WINDOW_SIZE
		if not _expect(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots)) == OK, "capture folder is writable"):
			return
	if not _expect(session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}},
			"wave3_qa", "北泊位交接") == OK, "isolated Save v1 checkpoint"):
		return
	var legacy: Dictionary = session.save_manager.load_from(save_path)
	legacy["terminal_threads"].erase("resolved_field_events")
	if not _expect(Threads.sanitize(legacy["terminal_threads"])["resolved_field_events"].is_empty(),
			"legacy v1 terminal payload defaults to no completed field events"):
		return
	session.city_calendar.restore({"day": TEST_DAY, "minute": NIGHT_MINUTE})
	session.open_world_time_slot = "night"
	await _district(15)
	if not await _arcade():
		return
	await _district(18)
	if not await _lab():
		return
	await _district(11)
	if not await _harbor():
		return
	await _district(7)
	if not await _hospital():
		return
	if not await _iwase():
		return
	if not await _round_trip():
		return
	session.save_manager.delete_save(save_path)
	print("WAVE3_WORLD_OK")
	quit(0)

func _arcade() -> bool:
	var hub: Node = current_scene.hub
	if not _expect(is_instance_valid(hub.field_events) and _has_display(&"DessertStorefront") and _has_display(&"GalleryStorefront")
			and _test_fixture(&"AlleyNeon"), "D15 builds both 3D shopfronts and cycles alley light through day, dusk and night"):
		return false
	if not _expect(not hub.field_events.marker.visible and hub._vending_broadcasts.is_empty(), "D15 has no confrontation or screens before dispatch"):
		return false
	if not _dispatch(["restore_clearance", "screen_taunt", "blindspot_archive"]):
		return false
	if not _expect(_screens(hub), "dispatch lights every D15 vending screen"):
		return false
	if not _expect(hub.field_events.marker.visible and hub._build_map_pins().any(
			func(pin: Dictionary) -> bool: return pin.get("id") == "field_event_screen_taunt"),
			"dispatch places the D15 nighttime marker and a trackable map pin"):
		return false
	if not await _capture("d15-night-arcade", Vector3(-35.35, 2.54, -18.4), Vector3(-42.35, 1.66, -7.3), 49):
		return false
	var old_suspicion: int = _memory(MUGINO)["suspicion"]
	var dialogue := await _field(MUGINO, 2)
	if dialogue == null:
		return false
	dialogue.select(1)
	if not _expect("field_screen_casual" in _memory(MUGINO)["tags"] and _memory(MUGINO)["suspicion"] > old_suspicion
			and _receipt(MUGINO, TEST_DAY) and not hub.field_events.marker.visible,
			"D15's casual route records suspicion, queues its own receipt and clears the marker"):
		return false
	dialogue.close()
	return await _check_contact(MUGINO, false)

func _lab() -> bool:
	var hub: Node = current_scene.hub
	if not _expect(_has_display(&"LabStorefrontWest") and _has_display(&"LabStorefrontEast")
			and _test_fixture(&"WestLabCanopy") and _screens(hub) and not hub.field_events.marker.visible,
			"D18 builds recessed lab windows and night lighting, with broadcasts still on after the shared confrontation is settled"):
		return false
	# 保持同一测试日，分别用白天和夜间时钟生成实际光照。
	session.city_calendar.restore({"day": TEST_DAY, "minute": 12 * 60})
	session.open_world_time_slot = "day"
	hub.set_time_of_day("day", false, false)
	if not await _capture("d18-lab-boulevard", Vector3(-30.6, 2.80, -41.3), Vector3(-41.4, 1.55, -55.5), 52):
		return false
	session.city_calendar.restore({"day": TEST_DAY, "minute": NIGHT_MINUTE})
	session.advance_city_time(24 * 60)
	await _frames(3)
	if not _expect(hub._vending_broadcasts.all(func(screen: Node3D) -> bool: return not screen.visible),
			"broadcasts expire on the next day"):
		return false
	if not _dispatch(["screen_taunt"]):
		return false
	var dialogue := await _field(KAKINE, 2)
	if dialogue == null:
		return false
	dialogue.select(2)
	await _frames(3)
	if not _expect(is_instance_valid(hub.turn_battle) and hub.turn_battle.battle.enemies[0]["cast_id"] == KAKINE
			and session.terminal_threads.field_event_pending("screen_taunt", TEST_DAY + 1),
			"the choice opens the real turn battle with the district's opponent"):
		return false
	hub.turn_battle.return_button.pressed.emit()
	await _frames(3)
	if not _expect(hub.field_events.marker.visible and not _receipt(KAKINE, TEST_DAY + 1),
			"retreat leaves the confrontation available and sends no victory receipt"):
		return false
	dialogue = await _field(KAKINE, 2)
	if dialogue == null:
		return false
	dialogue.select(2)
	await _frames(3)
	if not _expect(await BattleDriver.win(hub.turn_battle), "win the D18 confrontation through battle commands"):
		return false
	hub.turn_battle.return_button.pressed.emit()
	await _frames(3)
	return _expect(hub.turn_battle == null and not paused and "field_screen_victory" in _memory(KAKINE)["tags"]
		and _receipt(KAKINE, TEST_DAY + 1) and not hub.field_events.marker.visible,
		"victory settles the field event, records its tag and sends the dedicated post-battle receipt")

func _harbor() -> bool:
	var hub: Node = current_scene.hub
	var booth: Node3D = current_scene.art.get_node_or_null(^"HarborDispatchBooth")
	if not _expect(booth != null and booth.get_node_or_null(^"DispatchWindowGlass") is MeshInstance3D
			and _test_fixture(&"PlatformWestLamp") and _test_fixture(&"DispatchLaneLamp")
			and _test_fixture(&"OuterBerthLamp") and _test_fixture(&"DepotEastLamp"),
			"D11 builds the glazed dispatch booth and night lighting at depot, platform, cargo lane and berth"):
		return false
	hub.set_time_of_day("evening", false, false)
	if not _expect(not hub.field_events.marker.visible, "harbor event waits for night"):
		return false
	hub.set_time_of_day("night", false, false)
	if not _expect(session.tavern.buy_drink(SOUP)["ok"], "buy a soup for the harbor conversation"):
		return false
	var before_rita := _memory(RITA)
	var before_seike := _memory(SEIKE)
	var dialogue := await _field(RITA, 1, Vector3(0, 0, 1.65))
	if dialogue == null:
		return false
	dialogue.select(0)
	if not _expect(dialogue.speaker_label.text == Bonds.person(SEIKE)["name"]
			and is_instance_valid(hub.rpg.contact_figure(SEIKE)) and is_instance_valid(hub.field_events.clearance_docket),
			"Seike takes the second speaking turn while Rita holds the 3D clearance docket"):
		return false
	dialogue.select(0)
	if not _expect(dialogue.options.size() == 3 and dialogue.speaker_label.text == Bonds.person(RITA)["name"],
			"Rita returns for the three closing choices"):
		return false
	if not await _capture("d11-harbor-rita-event", Vector3(23.5, 1.91, -50.9), Vector3(23.32, 0.96, -56.25), 54):
		return false
	dialogue.select(1)
	if not _expect(dialogue.reply.contains("纸杯") and session.trade.quantity(SOUP) == 0
			and _memory(RITA)["teacher_trust"] == before_rita["teacher_trust"] + 14
			and _memory(SEIKE)["teacher_trust"] == before_seike["teacher_trust"] + 14
			and "field_clearance_warmth" in _memory(RITA)["tags"] and "field_clearance_warmth" in _memory(SEIKE)["tags"],
			"sharing one soup delivers the warm reply and doubled trust for both harbor contacts"):
		return false
	dialogue.close()
	return _expect(not hub.field_events.marker.visible, "the completed harbor event no longer offers an interaction")

func _hospital() -> bool:
	current_scene.hub.set_time_of_day("day")
	if not _expect(not session.terminal_threads.message("%s:blindspot_archive:%d" % [MISAKI, TEST_DAY]).is_empty(),
			"the archive sends its logistics note to an actual inbox contact"):
		return false
	var old_trust: int = _memory(KUROKO)["teacher_trust"]
	var old_suspicion: int = _memory(KUROKO)["suspicion"]
	var dialogue := await _field(KUROKO, 2)
	if dialogue == null:
		return false
	dialogue.select(1)
	if not _expect(dialogue.reply.contains("全反射") and _memory(KUROKO)["teacher_trust"] == old_trust + 14
			and _memory(KUROKO)["suspicion"] == old_suspicion - 3 and "field_gap_optics" in _memory(KUROKO)["tags"],
			"Kuroko's optical lesson choice updates both memory values in the hospital courtyard"):
		return false
	dialogue.close()
	return await _check_contact(MISAKI, true)

func _iwase() -> bool:
	current_scene.hub.set_time_of_day("evening")
	session.enter_station_residence()
	await scene_changed
	await _frames(8)
	var home := current_scene
	var resident := home.get_node_or_null(^"ResidentSpots/Concierge/Street_iwase")
	if not _expect(resident != null and resident.model_root.scene_file_path == "res://art/characters/cast/yobou_banka.glb"
			and _has_cel_outline(resident.model_root), "Iwase uses the male cast mesh and the PMX cel/outline material pipeline"):
		return false
	var at: Vector3 = home.get_marker(&"concierge").global_position
	await _place(at)
	_press(&"interact")
	await _frames(2)
	var dialogue: Control = home.parcel_dialogue
	if not _expect(is_instance_valid(dialogue) and dialogue.speaker_label.text.ends_with("岩濑")
			and dialogue.stage.portraits[1].texture != null
			and dialogue.stage.portraits[1].texture.resource_path.get_file() == "npc_shopkeeper.png",
			"the lobby interaction shows Iwase's matching portrait"):
		return false
	var captured := await _capture("apartment-iwase-fixed", Vector3(3.89, 1.67, 1.66), Vector3(4.24, 1.34, -1.61), 47)
	dialogue.close()
	return captured

func _round_trip() -> bool:
	var memory: Dictionary = session.dual_identity_memory.snapshot()
	var terminal: Dictionary = session.terminal_threads.snapshot()
	var completion := {"restore_clearance": TEST_DAY, "screen_taunt": TEST_DAY + 1, "blindspot_archive": TEST_DAY}
	var disk: Dictionary = session.save_manager.load_from(save_path)
	if not _expect(disk["version"] == 1 and disk["terminal_threads"] == terminal and disk["dual_identity_memory"] == memory
			and terminal["resolved_field_events"] == completion, "Save v1 on disk fully preserves all three completions, mail and dual-identity memory"):
		return false
	session.start_new_chapter(false)
	if not _expect(session.continue_from_save(save_path), "reload the completed v1 exploration save"):
		return false
	await scene_changed
	await _frames(4)
	if not _expect(session.terminal_threads.snapshot() == terminal and session.dual_identity_memory.snapshot() == memory,
			"the complete pre-save impression, tags and terminal state round-trip"):
		return false
	for entry: Array in [[7, "day"], [11, "night"], [15, "night"], [18, "night"]]:
		session.open_world_time_slot = entry[1]
		await _district(entry[0])
		if not _expect(not current_scene.hub.field_events.marker.visible, "resolved field event stays hidden after reload in D%d" % entry[0]):
			return false
	return true

func _dispatch(ids: Array[String]) -> bool:
	var hub: Node = current_scene.hub
	_press(&"open_terminal")
	var terminal: Control = hub.terminal
	if not _expect(is_instance_valid(terminal), "the interaction opens the live terminal"):
		return false
	_button(terminal, "后台人情调度").pressed.emit()
	# 调度按目录顺序排列，先前已完成的操作不会再出现执行按钮。
	for id in ids:
		var button := _button(terminal, "执行")
		if not _expect(is_instance_valid(button), "operation %s is available in the UI" % id):
			return false
		button.pressed.emit()
		if not _expect(session.terminal_threads.operation_used(id, session.city_calendar.day_offset), "the terminal executes " + id):
			return false
	terminal.close()
	return true

func _field(actor_id: String, turn_count: int, offset: Vector3 = Vector3(0, 0, 1.24)) -> Control:
	var hub: Node = current_scene.hub
	await _place(_contact_position(actor_id) + offset)
	if not _expect(hub.street_prompt(current_scene.puppet.global_position).begins_with("终端联动"),
			"the nearby field interaction takes priority for " + actor_id):
		return null
	_press(&"interact")
	await _frames(2)
	var dialogue: Control = hub.street_dialogue
	if not _expect(is_instance_valid(dialogue) and dialogue.speaker_label.text == Bonds.person(actor_id)["name"]
			and not hub.ui_parent.is_visible_in_tree(), "interact opens the live field dialogue for " + actor_id):
		return null
	for _turn in turn_count - 1:
		dialogue.select(0)
	return dialogue

func _check_contact(actor_id: String, take_shot: bool) -> bool:
	var hub: Node = current_scene.hub
	var footer: Control = current_scene.footer_plate
	await _place(_contact_position(actor_id) + Vector3(0, 0, 1.24))
	var footer_was_visible := footer.is_visible_in_tree()
	_press(&"interact")
	await _frames(2)
	var dialogue: Control = hub.rpg.contact_dialogue
	if not _expect(is_instance_valid(dialogue) and dialogue.char_id == actor_id
			and dialogue.get_parent() == hub.ui_parent.get_parent()
			and (hub.ui_parent.theme == null or dialogue.theme == hub.ui_parent.theme)
			and dialogue.is_visible_in_tree() and not hub.minimap.is_visible_in_tree()
			and not footer.is_visible_in_tree() and not hub.compass.is_visible_in_tree()
			and not hub.terminal_button.is_visible_in_tree(), "contact dialogue hides minimap, compass, footer and top controls in D%d" % hub.district_id):
		return false
	if take_shot and not await _capture("contact-clean-hud"):
		return false
	_press(&"pause")
	await _frames(2)
	return _expect(not is_instance_valid(hub.rpg.contact_dialogue) and hub.ui_parent.is_visible_in_tree()
			and hub.minimap.is_visible_in_tree() and footer.is_visible_in_tree() == footer_was_visible
			and hub.compass.is_visible_in_tree() and hub.terminal_button.is_visible_in_tree(),
			"closing contact dialogue restores the roam HUD in D%d" % hub.district_id)

func _has_display(display_name: StringName) -> bool:
	var display: Node3D = current_scene.art.get_node_or_null(NodePath(display_name))
	if display == null:
		return false
	for mesh: MeshInstance3D in display.find_children("*", "MeshInstance3D", true, false):
		if mesh.material_override is ShaderMaterial and mesh.material_override.shader.resource_path == "res://world/d7_bookstore_glass.gdshader":
			return display.find_children("*", "OmniLight3D", true, false).size() >= 2
	return false

func _test_fixture(fixture: StringName) -> bool:
	var hub: Node = current_scene.hub
	var light := current_scene.get_node_or_null(NodePath(fixture)) as OmniLight3D
	if light == null or not light.distance_fade_enabled or light.omni_attenuation <= 0.0:
		return false
	hub.set_time_of_day("day", false, false)
	var day_off := not light.visible
	hub.set_time_of_day("evening", false, false)
	var dusk := light.light_energy if light.visible else 0.0
	hub.set_time_of_day("night", false, false)
	return day_off and dusk > 0.0 and light.visible and light.light_energy > dusk

func _screens(hub: Node) -> bool:
	if hub._vending_broadcasts.is_empty() or hub._vending_broadcasts.size() != hub.vending_points.size():
		return false
	for screen: Node3D in hub._vending_broadcasts:
		var label := screen.get_child(2) as Label3D
		var panel := screen.get_child(1) as MeshInstance3D
		if not screen.visible or label.text != "下次记得往上看" or not panel.material_override.emission_enabled:
			return false
	return true

func _has_cel_outline(body: Node3D) -> bool:
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.get_surface_override_material_count():
			var shade := mesh.get_surface_override_material(i) as ShaderMaterial
			if shade != null and shade.shader.resource_path.ends_with("pmx_character_toon.gdshader") and shade.next_pass is ShaderMaterial:
				return true
	return false

func _contact_position(id: String) -> Vector3:
	var coords: Array = Bonds.person(id)["position"]
	return Vector3(coords[0], coords[1], coords[2])

func _memory(id: String) -> Dictionary:
	return session.dual_identity_memory.impression(id)

func _receipt(id: String, day: int) -> bool:
	var note: Dictionary = session.terminal_threads.message("%s:field:screen_taunt:%d" % [id, day])
	return note.get("receipt", false)

func _district(id: int) -> void:
	session.open_district(id)
	await scene_changed
	await _frames(8)
	current_scene.hub.set_weather("clear", false)

func _place(at: Vector3) -> void:
	current_scene.puppet.recover_platform(at + Vector3.UP * 0.075)
	await _frames(8)

func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame

func _press(action: StringName) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)

func _button(parent: Node, caption: String) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == caption:
			return button
	return null

func _capture(name: String, eye: Vector3 = Vector3.INF, target: Vector3 = Vector3.ZERO, fov: float = 50.0) -> bool:
	if shots.is_empty():
		return true
	var original := root.get_camera_3d()
	var camera: Camera3D
	if eye.is_finite():
		camera = Camera3D.new()
		current_scene.add_child(camera)
		camera.position = eye
		camera.look_at(target)
		camera.fov = fov
		camera.make_current()
	await create_timer(0.35).timeout
	for _frame in 8:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if camera != null:
		original.make_current()
		camera.queue_free()
	return _expect(image.get_size() == WINDOW_SIZE and image.save_png(shots.path_join(name + ".png")) == OK,
		"captured 1600×900 " + name)

func _expect(condition: bool, detail: String) -> bool:
	if condition:
		print("WAVE3_PASS: " + detail)
	else:
		printerr("WAVE3_WORLD_FAILED: " + detail)
		session.save_manager.delete_save(save_path)
		quit(1)
	return condition
