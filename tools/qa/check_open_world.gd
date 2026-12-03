extends SceneTree

const PlayerIdentity := preload("res://protagonist_profile.gd")

const BattleDriver := preload("res://tools/qa/turn_battle_driver.gd")
const DistrictMapCanvas := preload("res://world/district_map_canvas.gd")
const Trade := preload("res://world/trade_manager.gd")
const StreetCatalog := preload("res://world/street_catalog.gd")
const Population := preload("res://world/street_population.gd")
const CastLoader := preload("res://world/cast_avatar_loader.gd")
const PmxMaterials := preload("res://art/render/pmx_character_materials.gd")
const Linter := preload("res://tools/qa/lint_story.gd")
const City := preload("res://world/city_props.gd")
const CitySurfaces := preload("res://world/city_surfaces.gd")
const Writer := preload("res://world/city_event_writer.gd")
const Encounters := preload("res://world/city_encounters.gd")
const Commissions := preload("res://world/street_commissions.gd")
var generated_commission: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run_all")

func tick(frames: int) -> void:
	for _i in range(frames):
		await physics_frame

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		Engine.time_scale = 1.0
		printerr("OPEN_WORLD_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func interact(scene: Node) -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	scene._unhandled_input(event)

func has_retired_poi(pins: Array) -> bool:
	return pins.any(func(pin: Dictionary) -> bool: return pin["kind"] in ["trial", "jump_pad", "collectible"])

func has_event_pin(pins: Array) -> bool:
	return pins.any(func(pin: Dictionary) -> bool: return pin["kind"] == "street_event")

func exercise_street_events(scene: Node, gs: Node, origin: Vector3) -> bool:
	var hub: Node = scene.hub
	var street: Node = hub.street_events
	hub.set_weather("clear", false)
	var points: int = gs.exploration_points
	var cash: int = gs.trade.credits
	if not await open_event(scene, origin, "survey_method"):
		return false
	hub.street_dialogue.select(1)
	if not expect(gs.exploration_points == points + 2 and gs.trade.credits == cash + 65 and not hub.street_dialogue.reply.is_empty(), "the selected survey reply grants the configured cash and points"):
		return false
	hub.street_dialogue.close()
	if not expect(street.current.is_empty() and hub.tracked_pin_id.is_empty() and not street.spawn_near(origin, "survey_method"), "settlement clears the pin and prevents immediate repeats"):
		return false
	if not await open_event(scene, origin, "directions"):
		return false
	hub.street_dialogue.select(0)
	hub.street_dialogue.close()
	if not expect(street.current.is_empty() and hub.toast_label.text.contains("国际展馆站"), "daily assistance uses the active district's station"):
		return false

	if not await open_event(scene, origin, "optics_info"):
		return false
	var funds: int = gs.trade.credits
	var optics: int = gs.trade.quantity("optical_film")
	gs.trade.credits = 0
	hub.street_dialogue.select(0)
	if not expect(not street.current.is_empty() and gs.trade.quantity("optical_film") == optics, "unaffordable flash sale leaves the offer and inventory intact"):
		return false
	gs.trade.credits = funds
	hub.street_dialogue.select(0)
	if not expect(street.current.is_empty() and gs.trade.credits == funds - 210 and gs.trade.quantity("optical_film") == optics + 1 and gs.trade.unit_cost("optical_film") == 210, "flash sale charges the configured price and preserves resale basis"):
		return false

	scene.puppet.health = 74
	points = gs.exploration_points
	if not await open_event(scene, origin, "spar"):
		return false
	hub.street_dialogue.select(0)
	var battle: Node = hub.turn_battle
	var start: Vector3 = scene.puppet.global_position
	if not expect(is_instance_valid(battle) and paused and not scene.combat_active and gs.exploration_points == points
			and battle.command_buttons.size() == 3, "street spar uses civilian turn commands without an early reward"):
		return false
	if not expect(gs.audio.requested_track == "battle" and gs.audio.base_track == "day", "street spar switches music"):
		return false
	if not expect(await BattleDriver.win(battle), "street spar resolves through real battle commands"):
		return false
	battle._leave()
	if not expect(not paused and hub.turn_battle == null and scene.puppet.health == 74 and scene.puppet.global_position == start
			and gs.exploration_points == points + 4 and gs.audio.requested_track == "day", "spar returns to the same position with the same health and grants the configured reward"):
		return false

	var cash_before_ambush: int = gs.trade.credits
	if not expect(hub.hostility.trigger_ambush("shirai_kuroko", "", scene.puppet), "hostile confrontation enters the turn-based overlay"):
		return false
	battle = hub.turn_battle
	if not expect(is_instance_valid(battle) and paused and battle.battle.enemies[0]["name"] == "白井黑子"
			and battle.command_buttons.size() == 3, "confrontation uses the configured character and civilian commands"):
		return false
	battle.return_button.pressed.emit()
	if not expect(not paused and hub.turn_battle == null and hub.hostility.active_attacker_id.is_empty()
			and gs.trade.credits == cash_before_ambush and scene.puppet.global_position == start, "withdrawing from a street confrontation clears the overlay without a defeat penalty"):
		return false

	street.weather = "clear"
	if not expect(not street.spawn_near(origin, "eaves_rain"), "rain encounter is excluded during clear weather"):
		return false
	hub.set_weather("rain", false)
	await tick(2)
	if not await open_event(scene, origin, "eaves_rain"):
		return false
	hub.street_dialogue.select(0)
	hub.street_dialogue.close()
	if not expect(street.current.is_empty() and hub.toast_label.text.contains("雨棚闲聊"), "rain-only encounter resolves when district weather changes"):
		return false
	hub.set_weather("clear", false)

	if not await open_event(scene, origin, "wind_beacon"):
		return false
	hub.street_dialogue.select(0)
	if not expect(street.challenge_active and street.remaining == 30.0 and street.current["targets"].size() == 3, "configured trial starts with three checkpoints and 30 seconds"):
		return false
	for index in 3:
		scene.puppet.recover_platform(street.challenge_marker.position + Vector3(0, -0.25, 0.22))
		interact(scene)
	if not expect(street.current.is_empty() and hub.toast_label.text.contains("校准点已同步"), "all three wind beacons can be completed"):
		return false

	if not await open_event(scene, origin, "cleaner"):
		return false
	hub.street_dialogue.select(0)
	# Run until the pooled cleaner enters the marked stop window.
	street.tick_roam(2.0, scene.puppet.global_position)
	scene.puppet.recover_platform(street.challenge_marker.position + Vector3(0.25, 0.04, 0.28))
	interact(scene)
	return expect(street.current.is_empty() and street.figures["robot"].visible, "stopped prewarmed cleaner remains briefly visible before rail cutover")

func open_event(scene: Node, origin: Vector3, id: String) -> bool:
	var hub: Node = scene.hub
	var street: Node = hub.street_events
	scene.puppet.recover_platform(origin)
	await tick(2)
	if not expect(street.spawn_near(origin, id), "event has a reachable placement: " + id):
		return false
	var pin: Dictionary = street.map_pin()
	hub.set_waypoint(pin["id"], pin["label"], pin["pos"])
	scene.puppet.recover_platform(street.actor.position + Vector3(0.4, 0.04, 0.3))
	interact(scene)
	return expect(is_instance_valid(hub.street_dialogue) and hub.street_dialogue.stage.portraits[1].texture != null
		and hub.street_dialogue.stage.portraits[0].texture == PlayerIdentity.portrait(),
		"street event shows its NPC and the installed current player portrait: " + id)

func exercise_campus(scene: Node, gs: Node) -> bool:
	var hub: Node = scene.hub
	if not expect(scene.district_id == 18 and scene.world_half_extent == 124.0 and scene.puppet.is_on_floor(), "rail arrives at the district 18 station on walkable ground"):
		return false
	if not expect(hub.anchors.size() == 3 and scene.combat_zones.is_empty() and not has_retired_poi(hub._build_map_pins()), "campus map retains waypoints without retired activities"):
		return false
	if not expect(hub.street_population.routes.size() == 10 and hub.street_events.district_events.size() >= 7, "campus warms local cast and events"):
		return false
	var batches := 0
	for item in scene.art.find_children("City_*", "MultiMeshInstance3D", false, false):
		batches += 1
		# 批次名末尾两个字段为瓦片坐标，资产名可包含下划线。
		var fields := String(item.name).rsplit("_", true, 2)
		var asset := fields[0].trim_prefix("City_")
		var expected_shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if asset in City.SHADOW_PROPS else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not expect(item.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF and item.visibility_range_end > 0.0 and item.cast_shadow == expected_shadow, "campus prop ranges and selected shadow casters: " + asset):
			return false
	if not expect(batches >= 15, "campus street modules use instanced render batches"):
		return false

	hub.set_time_of_day("day", false)
	var price := Trade.quote(18, "ceramic_lens", "day", hub.weather.current)
	var balance: int = gs.trade.credits
	var count: int = gs.trade.quantity("ceramic_lens")
	scene.puppet.recover_platform(hub.rpg.shop_position + Vector3.UP * 0.06)
	interact(scene)
	if not expect(hub.rpg.is_open() and hub.rpg.panel.district_id == 18, "campus workshop shop works via normal interaction"):
		return false
	hub.rpg.panel._exchange("ceramic_lens")
	if not expect(gs.trade.credits == balance - int(price["buy"]) and gs.trade.quantity("ceramic_lens") == count + 1, "campus specialty is added to the persistent trade inventory"):
		return false
	hub.rpg.close()

	scene.puppet.recover_platform(Vector3(13, 1.92, 41))
	await tick(18)
	if not expect(scene.puppet.is_on_floor() and scene.puppet.position.y > 1.3 and scene.puppet.position.y < 2.15, "accessible slope joins the station level to the raised clock court"):
		return false
	scene.puppet.recover_platform(Vector3(-8, 7.62, -41.5))
	await tick(18)
	if not expect(scene.puppet.is_on_floor() and absf(scene.puppet.position.y - 7.55) < 0.13 and gs.is_anchor_unlocked("d18_bridge"), "usable bridge supports the player and unlocks its anchor"):
		return false
	if not expect(hub.fast_travel_to("d18_station", scene.puppet), "campus anchor can fast travel to the transit forecourt"):
		return false

	scene.puppet.recover_platform(Vector3(63, 0.06, 17))
	await tick(8)
	if not expect(not scene.combat_active, "east court stays in free roam without mock sparring pad"):
		return false

	var origin := Vector3(0, 0.06, 70)
	hub.set_weather("clear", false)
	await tick(2)
	if not expect(not hub.street_events.spawn_near(origin, "campus_after_rain"), "campus encounter respects clear weather gate"):
		return false
	hub.set_weather("rain", false)
	if not await open_event(scene, origin, "campus_after_rain"):
		return false
	hub.street_dialogue.select(0)
	hub.street_dialogue.close()
	return expect(hub.street_events.current.is_empty() and gs.trade.quantity("clock_bookmark") > 0, "campus weather event resolves and grants its specialty reward")

func exercise_city_encounters(scene: Node, gs: Node) -> bool:
	var event: Node = scene.hub.street_events
	var crowd: Node = scene.hub.street_population
	var before_day: int = gs._story_day
	var before_clock: Dictionary = gs.city_calendar.snapshot()
	var before_points: int = gs.exploration_points
	var before_records: Dictionary = gs.street_records.duplicate(true)
	gs._story_day = 2
	gs.city_calendar.restore({"day": 2, "minute": 970})
	gs.street_records.clear()
	var origin := Vector3(5, 0, 4)
	var station := Vector3(6, 0, -18)
	var routines: Array = crowd.routes.filter(func(route: Dictionary) -> bool: return not route["routine"].is_empty())
	crowd.tick(0.31, station, 970, "clear", true)
	var day_count := routines.filter(func(route: Dictionary) -> bool: return route["figure"].visible).size()
	crowd.tick(0.31, station, 1350, "clear", true)
	var night_count := routines.filter(func(route: Dictionary) -> bool: return route["figure"].visible).size()
	crowd.tick(16.0, station, 970, "rain", true)
	var shelter: Vector3 = routines[0]["routine_pos"]
	if not expect(routines.size() == 12 and day_count >= 5 and night_count < day_count and shelter.is_equal_approx(Vector3(5.4, 0, -17.25)), "late classes, night shift and rain shelter change the same district crowd"):
		return false

	event.retire("")
	event.last_site = Vector3.INF
	gs.street_event_revisit.clear()
	if not expect(event.spawn_near(origin, "station_bag"), "station bag event can spawn on the real station-to-street sidewalk"):
		return false
	var actor: Node3D = event.city_partner
	var before_move := actor.position
	event.tick_roam(0.6, origin)
	if not expect(actor.position.distance_to(before_move) > 0.4, "runner continues moving without input"):
		return false
	scene.puppet.recover_platform(event.actor.position + Vector3(0.0, 0.05, 1.0))
	if not expect(event.interact(scene.puppet) and is_instance_valid(scene.hub.street_dialogue), "station witness opens the existing street dialogue"):
		return false
	scene.hub.street_dialogue.select(0)
	if not expect(event.city_phase == "follow" and event.map_pin()["pos"] == actor.position, "pursuit moves the pin to the second actor"):
		return false
	scene.puppet.recover_platform(actor.position + Vector3(0.5, 0.05, 0.0))
	if not expect(event.interact(scene.puppet) and event.current.is_empty() and gs.exploration_points == before_points + 3 and not actor.visible, "intercepting completes the street encounter and recycles its runner"):
		return false
	var saved: Dictionary = gs._city_life_snapshot()
	var restored := Encounters.sanitize_records(saved["street_records"], 3)
	gs.city_calendar.restore({"day": 3, "minute": 970})
	if not expect(restored.has("7:2") and gs.street_follow_up(7).contains("找回来了"), "the station outcome round-trips through save sanitization and becomes tomorrow's gossip"):
		return false
	gs.street_event_revisit.clear()
	if not expect(event.spawn_near(origin, "station_bag"), "station scenario can recur on another date"):
		return false
	scene.puppet.recover_platform(event.actor.position + Vector3(0.0, 0.05, 1.0))
	if not expect(event.interact(scene.puppet), "station witness opens the report branch"):
		return false
	scene.hub.street_dialogue.select(1)
	scene.hub.street_dialogue.close()
	gs.city_calendar.restore({"day": 4, "minute": 970})
	if not expect(gs.street_follow_up(7).contains("托大家向"), "reporting produces a separate next-day outcome"):
		return false
	gs.street_event_revisit.clear()
	if not expect(event.spawn_near(origin, "station_bag"), "station encounter arms independently on a new date"):
		return false
	event.tick_roam(event.remaining + 0.1, origin)
	gs.city_calendar.restore({"day": 5, "minute": 970})
	if not expect(event.current.is_empty() and gs.street_follow_up(7).contains("另外补了一张车票"), "an ignored event finishes independently with a different next-day outcome"):
		return false
	for target_id: String in ["city_station_02", "city_station_01"]:
		if not expect(event.spawn_near(origin, target_id), "local investigation or commission gets a playable site"):
			return false
		scene.puppet.recover_platform(event.actor.position + Vector3(0.0, 0.05, 1.0))
		if not expect(event.interact(scene.puppet), "local job can be accepted from its on-street dialogue"):
			return false
		scene.hub.street_dialogue.select(0)
		var steps := 2 if target_id.ends_with("02") else 1
		for _step in steps:
			scene.puppet.recover_platform(event._city_destination() + Vector3(0.25, 0.05, 0.0))
			if not expect(event.interact(scene.puppet), "marker accepts the current clue or handover"):
				return false
		if not expect(event.current.is_empty(), "investigation or handover retires the event after its last step"):
			return false
	gs._story_day = before_day
	gs.city_calendar.restore(before_clock)
	gs.street_records = before_records
	gs.exploration_points = before_points
	gs.street_event_revisit.clear()
	return await exercise_city_writer(event, origin)

func exercise_city_writer(event: Node, origin: Vector3) -> bool:
	var recipe := {"genre": "commission", "title": "临时观测日志", "line": "食品街观察员手上有两版云量记录。能先找他对一下，再把确认后的版本给港口吗？",
		"options": [{"label": "我接下了", "reply": "请先核对观测时间。"}, {"label": "稍后再来", "reply": "那么我就在这里等你。"}],
		"follow_up": "昨天的云量记录已经收到，港口今天按新的版本登记。",
		"plan": {"route": 1, "method": "verify", "steps": ["早班记录以站钟为准，午后的则用个人手表。", "我找到对应的时段了，现在可以归档。"], "quick_follow_up": "有人说两份记录正在等待补签。"}}
	var serialized := JSON.stringify({"choices":[{"message":{"content":JSON.stringify(recipe)}}]})
	var bad := serialized.replace("临时观测日志", "暗部")
	var invalid_route := serialized.replace("\\\"route\\\":1", "\\\"route\\\":42")
	if not expect(Writer.decode_response(bad).is_empty() and Writer.decode_response(invalid_route).is_empty(), "generated recipes reject guarded terms and unsupported route numbers"):
		return false
	var listener := TCPServer.new()
	if not expect(listener.listen(0, "127.0.0.1") == OK, "mock completion endpoint binds"):
		return false
	var env: String = event._context()
	var port := listener.get_local_port()
	var config := {"base_url": "http://127.0.0.1:%d/v1" % port, "api_key": "local-test", "model": "fixture"}
	var recent: Array[String] = ["昨日的风车"]
	var request: Error = event.writer.prepare(env, "第七学区", "09-18", "傍晚", "晴朗", event.city_definitions, config, "", Commissions.route_context(7), recent)
	if not expect(request == OK, "HTTP generation requests the configured endpoint"):
		return false
	var peer: StreamPeerTCP
	var sent := false
	var incoming := PackedByteArray()
	var received := ""
	var timeout := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < timeout and not Writer._cache.has(env):
		if peer == null and listener.is_connection_available():
			peer = listener.take_connection()
		if peer != null and not sent:
			peer.poll()
			var ready := peer.get_available_bytes()
			if ready > 0:
				incoming.append_array(peer.get_data(ready)[1])
				received = incoming.get_string_from_utf8()
				if received.contains("第七学区") and received.contains("昨日的风车") and received.contains("食品街站外服务点") and received.contains("POST /v1/chat/completions") and received.to_lower().contains("authorization: bearer local-test"):
					var body := serialized.to_utf8_buffer()
					var response := ("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % body.size()).to_utf8_buffer()
					response.append_array(body)
					peer.put_data(response)
					sent = true
		await process_frame
	if peer != null:
		peer.disconnect_from_host()
	listener.stop()
	if not expect(sent and Writer._cache.has(env), "background HTTP recipe is validated and cached"):
		return false
	var gs := root.get_node("GameSession")
	var day: int = gs._story_day
	gs._story_day = 2
	var spawned: bool = event.spawn_near(origin)
	gs._story_day = day
	if not expect(spawned and event.current["definition"].get("source") == "api" and event.current["definition"]["title"] == recipe["title"], "a valid HTTP recipe is selected by the real street spawn path"):
		return false
	generated_commission = event.current["definition"].duplicate(true)
	event.retire("")
	return true

func exercise_commission_journey(gs: Node) -> bool:
	gs.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2}}, "qa_street_commission", "跨区委托测试")
	gs.city_calendar.restore({"day": 2, "minute": 960})
	gs.street_commission.clear()
	gs.open_district(7)
	await scene_changed
	await tick(4)
	var origin_scene := current_scene
	origin_scene.override_control = true
	var street: Node = origin_scene.hub.street_events
	var recipe := generated_commission.duplicate(true)
	var origin := Vector3(5, 0, 4)
	gs.recent_city_events.assign(["临时观测日志"])
	Writer._cache[street._context()] = recipe
	if not expect(street.spawn_near(origin) and street.current["definition"].get("source") != "api", "online draft matching the saved recent title falls back to another event"):
		return false
	street.retire("")
	gs.recent_city_events.clear()
	Writer._cache[street._context()] = recipe
	if not expect(street.spawn_near(origin) and street.current["definition"].get("source") == "api", "unique online commission is offered on the street"):
		return false
	origin_scene.puppet.recover_platform(street.actor.position + Vector3(0.0, 0.05, 1.0))
	if not expect(street.interact(origin_scene.puppet), "commission opens with the street interaction"):
		return false
	origin_scene.hub.street_dialogue.select(0)
	origin_scene.hub.street_dialogue.close()
	var active: Dictionary = gs.active_street_commission()
	if not expect(active.get("stage") == 0 and active["plan"]["method"] == "verify" and Commissions.point(active)["district"] == 4, "accepting preserves the generated method and selected two-stop route"):
		return false
	origin_scene.hub.open_map(origin_scene.puppet)
	var has_route := false
	for button: Button in origin_scene.hub.map_layer.find_children("*", "Button", true, false):
		if button.text == "街头委托 · 1 / 2":
			has_route = true
			button.pressed.emit()
			break
	if not expect(has_route and is_instance_valid(origin_scene.hub.street_dialogue), "map opens route and rail navigation for accepted commission"):
		return false
	origin_scene.hub.street_dialogue.select(0)
	if not expect(origin_scene.hub.transit_in_progress, "the commission route button boards an interdistrict train"):
		return false
	await scene_changed
	await tick(5)
	var pickup := current_scene
	pickup.override_control = true
	var point := Commissions.point(gs.active_street_commission())
	pickup.puppet.recover_platform(point["pos"] + Vector3(0.0, 0.06, 0.4))
	if not expect(pickup.hub._build_map_pins().any(func(pin: Dictionary) -> bool: return pin["id"] == Commissions.PIN_ID) \
			and pickup.hub.interact_street(pickup.puppet) and pickup.hub.street_dialogue.text_label.text == active["plan"]["steps"][0], "pickup arrival creates the contact, generated dialogue, and district map pin"):
		return false
	pickup.hub.street_dialogue.select(0)
	pickup.hub.street_dialogue.close()
	var before_save: Dictionary = gs.active_street_commission().duplicate(true)
	if not expect(before_save.get("stage") == 1 and before_save.get("verified") == true and gs.save_to_slot(1, true, 4, pickup.puppet.global_position) == OK, "verified pickup advances the commission and can be written to disk"):
		return false
	gs.street_commission.clear()
	gs.recent_city_events.clear()
	if not expect(gs.load_from_slot(1) and gs.active_street_commission() == before_save and "临时观测日志" in gs.recent_city_events, "real save load restores the second stop, generated text and recent titles"):
		return false
	await scene_changed
	await tick(4)
	pickup = current_scene
	if not expect(pickup.hub.travel_to_district(11, true), "restored second leg can be travelled"):
		return false
	await scene_changed
	await tick(5)
	var delivery := current_scene
	delivery.override_control = true
	point = Commissions.point(gs.active_street_commission())
	var before_cash: int = gs.trade.credits
	delivery.puppet.recover_platform(point["pos"] + Vector3(0.0, 0.06, 0.4))
	if not expect(delivery.hub.interact_street(delivery.puppet) and delivery.hub.street_dialogue.text_label.text == active["plan"]["steps"][1], "second stop presents its distinct generated dialogue"):
		return false
	delivery.hub.street_dialogue.select(0)
	delivery.hub.street_dialogue.close()
	gs.delete_slot(1)
	if not expect(gs.active_street_commission().is_empty() and gs.trade.credits == before_cash + 165 and not gs.street_commission_available() \
			and not gs.advance_street_commission(before_save, point["pos"], true)["ok"], "final delivery pays once and the finished job cannot be replayed"):
		return false
	gs.city_calendar.wait_minutes(1440)
	return expect(gs.street_follow_up(11) == active["follow_up"], "generated commission creates a next-day rumor at its destination")

func _run_all() -> void:
	var gs := root.get_node("GameSession")
	var Moves: GDScript = load("res://act/moves.gd")
	var ArtLib: GDScript = load("res://art_library.gd")
	var WorldRegistry: GDScript = load("res://world/world_registry.gd")
	var prev_anchors: Array[String] = gs.unlocked_anchors.duplicate()
	var prev_nodes: Array[String] = gs.collected_world_nodes.duplicate()
	var prev_trials: Dictionary = gs.completed_trials.duplicate(true)
	var prev_ow_time: String = gs.open_world_time_slot
	var prev_weather: Dictionary = gs.district_weather.duplicate()
	var prev_rpg: Dictionary = gs._rpg_snapshot()
	gs.trade.restore({})
	gs.bonds.restore({})
	gs.district_weather.clear()
	var prev_points: int = gs.exploration_points

	if not expect(WorldRegistry.get_playable_districts().size() == 7 and WorldRegistry.get_time_slots().size() == 3, "WorldRegistry loads seven playable districts and three time slots"):
		return
	for id: String in City.RANGES:
		var prop: Mesh = City.mesh_for(id)
		if not expect(prop != null and prop.get_surface_count() >= 1 and prop.get_surface_count() <= 2, "city GLB loads within material budget: " + id):
			return
	for surface in ["paver", "asphalt", "concrete", "wood", "curtain"]:
		var base_size := 2048 if surface == "paver" else 1024
		if not expect(CitySurfaces.texture(surface + "_base").get_size() == Vector2(base_size, base_size) and CitySurfaces.texture(surface + "_normal").get_size() == Vector2(1024, 1024) and CitySurfaces.texture(surface + "_rough").get_size() == Vector2(1024, 1024), "city PBR map sizes: " + surface):
			return

	# 主角外观为本机可选资源。旧文件名必须解析到现行主角或安全的空立绘。
	var player := PlayerIdentity.portrait()
	var expects_portrait := FileAccess.file_exists(PlayerIdentity.asset_path(PlayerIdentity.PORTRAIT_FILE)) \
		or FileAccess.file_exists(PlayerIdentity.asset_path(PlayerIdentity.PORTRAIT_FALLBACK))
	if not expect(PlayerIdentity.display_name() == "流萤" and (player != null) == expects_portrait,
			"Firefly identity is independent of a local portrait"):
		return
	for old_name: String in ["kuse_ritsu_casual_neutral.png", "kuse_ritsu_casual_smile.png", "kuse_ritsu_casual_think.png"]:
		if not expect(ArtLib.get_portrait_by_name(old_name) == PlayerIdentity.portrait(
				old_name.trim_prefix("kuse_ritsu_casual_").get_basename()), "old display slot resolves to the corresponding Firefly expression"):
			return
	for old_name: String in ["kuse_ritsu_night_alert.png", "kuse_ritsu_night_combat.png"]:
		if not expect(ArtLib.get_portrait_by_name(old_name) == PlayerIdentity.portrait(
				PlayerIdentity.armored_emotion(old_name.trim_prefix("kuse_ritsu_night_").get_basename())),
				"old action slot resolves to the corresponding SAM state"):
			return
	for p_name in ["shiramine_shiori_neutral.png", "test_technician_neutral.png", "kurosaki_captain_neutral.png"]:
		if not expect(ArtLib.get_portrait_by_name(p_name) != null, "Portrait loads cleanly: " + p_name):
			return
	if not expect(StreetCatalog.data()["events"].size() >= 24 and Linter.lint_project().is_empty(), "street catalog contains at least 24 public, linted events"):
		return
	Population.warm_cast()
	for role: String in StreetCatalog.data()["cast"]:
		var portrait: Texture2D = ArtLib.get_portrait_for_line("", "", false, "", role)
		var figure := Population.make_cast(role, &"Idle")
		root.add_child(figure)
		var animation := Population.player_of(figure)
		var bones := figure.find_children("*", "Skeleton3D", true, false)
		var visual: Node3D = figure.model_root
		var outlined := false
		for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var shade := mesh.get_surface_override_material(surface) as ShaderMaterial
				if shade != null and shade.shader == PmxMaterials.Toon and shade.next_pass != null and mesh.visibility_range_end > Population.CULL_METERS:
					outlined = true
		var ready := portrait != null and portrait.get_size() == Vector2(1024, 1536) and bones.size() == 1 \
			and visual.scene_file_path.begins_with(CastLoader.CAST_DIR) and outlined \
			and animation != null and animation.has_animation(&"Idle") and animation.has_animation(&"Walk")
		figure.queue_free()
		if not expect(ready, "VRoid pedestrian, toon outlines, range and Idle / Walk clips: " + role):
			return
	for sc_id in ["cafe", "school", "depot", "market", "railcar"]:
		if not expect(ArtLib.get_scene_backdrop(sc_id) != null, "Anime backdrop loads cleanly: " + sc_id):
			return
	for t_name in [
		"warehouse_floor_concrete.png", "warehouse_wall_corrugated.png", "warehouse_crate_teal.png",
		"warehouse_crate_amber.png", "warehouse_catwalk_metal.png", "warehouse_gate_shutter.png",
		"school_lab_surface.png", "street_pavement_clean.png",
		"anime_road_asphalt.png", "anime_park_grass.png", "anime_tower_curtainwall.png",
		"anime_plaster_facade.png", "anime_wood_deck.png", "anime_sakura_canopy.png",
		"anime_shopfront_day.png", "anime_vending_kiosk.png", "anime_sakura_petal_sprite.png",
		"anime_sky_day.png", "anime_sky_evening.png", "anime_sky_night.png",
	]:
		var m: StandardMaterial3D = ArtLib.make_tiled_material(t_name)
		if not expect(m != null and m.albedo_texture != null, "Seamless tile texture loads cleanly: " + t_name):
			return

	# 1. District 7 opens the 320 m district with its existing landmarks
	change_scene_to_file("res://district.tscn")
	await scene_changed
	await tick(4)
	var d7 := current_scene
	d7.override_control = true
	if not expect(is_instance_valid(d7.hub) and is_instance_valid(d7.hub.minimap) and is_instance_valid(d7.hub.compass), "District 7 initializes OpenWorldHub, MinimapWidget, and CompassBar"):
		return
	if not expect(d7.hub.half_extent == 160.0 and d7.hub.anchors.size() == 6 and d7.hub.rotors.size() == 5, "District 7 retains its landmarks and outer routes"):
		return
	if not expect(is_instance_valid(d7.hub.ambient_life) and d7.hub.ambient_life.drones.size() >= 3 and d7.hub.ambient_life.bots.size() >= 3, "District 7 spawns ambient patrol drones and cleaning robots"):
		return
	if not expect(d7.hub.street_population.routes.size() >= 4 and d7.hub.vending_points.size() >= 1, "District 7 registers walker routes and vending"):
		return
	for route: Dictionary in d7.hub.street_population.routes:
		if not expect(is_instance_valid(route["figure"]), "all walker routes have preconstructed actors"):
			return
	if not await exercise_city_encounters(d7, gs):
		return
	var roof_trace := PhysicsRayQueryParameters3D.create(Vector3(5.58, 5.0, -19.7), Vector3(5.58, 2.4, -19.7), 1)
	if not expect(not d7.get_world_3d().direct_space_state.intersect_ray(roof_trace).is_empty(), "Futsuka station canopy has camera collision"):
		return

	if not expect(not has_retired_poi(d7.hub._build_map_pins()) and d7.art.find_children("TimeTrial_*", "Node3D", true, false).is_empty(), "removed activities are absent from the map and world"):
		return

	# Verify Time-of-Day atmosphere switching & Waypoint tracking
	d7.hub.set_time_of_day("evening", false)
	if not expect(d7.hub.current_time_slot == "evening" and gs.open_world_time_slot == "evening" and gs.audio.requested_track == "evening", "Time-of-day switches atmosphere and BGM to evening"):
		return
	d7.hub.set_time_of_day("day", false)
	d7.hub.open_map(d7.puppet)
	var rain_button: Button
	for candidate: Button in d7.hub.map_layer.find_children("*", "Button", true, false):
		if candidate.text == "学园细雨":
			rain_button = candidate
			break
	if not expect(is_instance_valid(rain_button), "map has the four weather controls"):
		return
	rain_button.pressed.emit()
	if not expect(d7.hub.weather.current == "rain" and d7.hub.weather.manual and gs.district_weather.get("7") == "rain" and d7.hub.forecast_label.text.contains("已锁定"), "map selects and locks district rain"):
		return
	d7.hub.close_map()
	var rain_exposure: float = d7.hub.world_env_ref.environment.tonemap_exposure
	d7.hub.set_time_of_day("evening", false)
	if not expect(d7.hub.weather.current == "rain" and is_equal_approx(d7.hub.world_env_ref.environment.tonemap_exposure, rain_exposure), "time changes preserve weather without stacking exposure"):
		return
	d7.hub.set_time_of_day("day", false)
	d7.hub.set_weather("sakura_breeze", false)
	d7.hub.set_weather("", false)
	d7.hub.weather.tick(241.0, d7.puppet.global_position, d7.camera, true)
	if not expect(d7.hub.weather.current == "clear" and not d7.hub.weather.manual, "auto weather advances to the forecast state"):
		return
	d7.hub.set_waypoint("d7_garden_gate", "学舍之园外墙门岗", Vector3(-46.0, 0.0, 62.0))
	if not expect(d7.hub.tracked_pin_id == "d7_garden_gate", "Manual waypoint tracking sets active pin"):
		return
	d7.hub.clear_waypoint()

	# Ordinary jumps use gravity and reject an airborne dash.
	d7.puppet.position = Vector3(4.0, 0.08, 35.0)
	d7.puppet.velocity = Vector3.ZERO
	await tick(12)
	var ground_y: float = d7.puppet.global_position.y
	d7.puppet.request_jump()
	await tick(6)
	if not expect(d7.puppet.global_position.y > ground_y + 0.35, "District 7 ROAM jump lifts player cleanly (ground=%.2f cur=%.2f)" % [ground_y, d7.puppet.global_position.y]):
		return
	var burst_ok: bool = d7.puppet.request_dash()
	if not expect(not burst_ok and not d7.puppet.is_air_burst, "District 7 ordinary airborne dash is disabled"):
		return
	await tick(20)

	# Verify elevated Skybridge deck and proximity unlock of its anchor
	d7.puppet.position = Vector3(0.0, 4.45, 24.5)
	d7.puppet.velocity = Vector3.ZERO
	await tick(18)
	await process_frame
	if not expect(d7.puppet.is_on_floor() and d7.puppet.global_position.y >= 4.05, "Skybridge StaticBody3D supports player at y>=4.05 (got %.2f)" % d7.puppet.global_position.y):
		return
	if not expect(gs.is_anchor_unlocked("d7_skybridge"), "Approaching Skybridge anchor unlocks d7_skybridge"):
		return

	# Verify fast travel back to Futsuka Station anchor
	var ft_ok: bool = d7.hub.fast_travel_to("d7_futsuka", d7.puppet)
	await tick(2)
	if not expect(ft_ok and d7.puppet.global_position.distance_to(Vector3(4.6, 0.08, -13.65)) < 1.5, "Fast travel teleports player cleanly to unlocked anchor"):
		return

	# Verify Open-World Map & Railcar Modal open/close
	d7.hub.open_map(d7.puppet)
	if not expect(d7.hub.is_map_open(), "Open-world map opens cleanly"):
		return
	d7.hub.close_map()
	if not expect(not d7.hub.is_map_open(), "Open-world map closes cleanly"):
		return

	# Rail loop follows the five playable stations in order.
	if not expect(d7.hub.travel_to_district(15, true), "Railcar travel to District 15 starts"):
		return
	await scene_changed
	await tick(14)
	var d15 := current_scene
	if not expect(d15.hub.weather.current == "clear" and not d15.hub.weather.manual, "weather selection is scoped to its district"):
		return
	if not expect(d15.district_id == 15 and d15.world_half_extent == 120.0 and d15.hub.anchors.size() == 4, "District 15 loads the enlarged plaza and terrace"):
		return
	if not expect(d15.puppet.is_on_floor() and d15.puppet.global_position.y > -0.2, "District 15 player stands solidly on ground (floor=%s y=%.2f)" % [d15.puppet.is_on_floor(), d15.puppet.global_position.y]):
		return
	if not expect(d15.hub.street_population.routes.size() >= 4 and not d15.hub.vending_points.is_empty(), "District 15 registers walkers and vending"):
		return
	var walker: Dictionary = d15.hub.street_population.routes[0]
	if not expect(walker["figure"] != null and walker["animation"].current_animation == &"Walk", "nearby walker uses looping rigged walk"):
		return
	d15.hub.street_population.tick(0.31, Vector3(-82, 0, -80))
	if not expect(not walker["figure"].visible and not walker["animation"].active, "distant walker hides and suspends animation"):
		return
	gs.exploration_points = 3
	d15.puppet.position = d15.hub.vending_points[0]
	d15.puppet.health = 61
	interact(d15)
	if not expect(is_instance_valid(d15.hub.street_dialogue), "vending opens a drink menu"):
		return
	d15.hub.street_dialogue.select(3)
	if not expect(d15.puppet.health == 93 and gs.exploration_points == 2 and d15.hub.toast_label.text.contains("+32 HP"), "vending restores health once and spends one exploration point"):
		return
	d15.hub.street_dialogue.close()
	d15.puppet.health = d15.puppet.MAX_HEALTH
	interact(d15)
	d15.hub.street_dialogue.select(3)
	if not expect(gs.exploration_points == 2, "full-health vending does not charge"):
		return
	d15.hub.street_dialogue.close()

	if not expect(d15.hub.travel_to_district(11, true), "Railcar travel to District 11 starts"):
		return
	await scene_changed
	await tick(14)
	var d11 := current_scene
	if not expect(d11.district_id == 11 and d11.world_half_extent == 120.0 and d11.hub.anchors.size() == 4 and d11.portals.size() >= 1, "District 11 loads the outer berth and keeps the Warehouse portal"):
		return
	if not expect(d11.puppet.is_on_floor() and d11.puppet.global_position.y > -0.2, "District 11 player stands solidly on ground (floor=%s y=%.2f)" % [d11.puppet.is_on_floor(), d11.puppet.global_position.y]):
		return
	if not expect(d11.hub.street_population.routes.size() >= 4 and not d11.hub.vending_points.is_empty(), "District 11 registers walkers and vending"):
		return
	d11.hub.set_time_of_day("night", false)
	var night_quote := Trade.quote(11, "precision_parts", "night", "clear")
	var day_quote := Trade.quote(11, "precision_parts", "day", "clear")
	if not expect(night_quote["buy"] < day_quote["buy"] and night_quote["buy_change"] < 0, "night port inventory has a relative discount"):
		return
	for district in [7, 15]:
		for item in ["folding_umbrella", "ginger_tea"]:
			var wet := Trade.quote(district, item, "day", "rain")
			var dry := Trade.quote(district, item, "day", "clear")
			if not expect(wet["sell"] > dry["sell"] and wet["sell_change"] > 0, "rain raises the purchase offer for " + item):
				return
	var before_trade: int = gs.trade.credits
	d11.puppet.recover_platform(d11.hub.rpg.shop_position + Vector3.UP * 0.05)
	interact(d11)
	if not expect(d11.hub.rpg.is_open() and d11.hub.rpg.panel.time_id == "night", "night port shop opens through its actual world interaction"):
		return
	d11.hub.rpg.panel._exchange("precision_parts")
	if not expect(gs.trade.credits == before_trade - int(night_quote["buy"]) and gs.trade.quantity("precision_parts") == 1, "buying debits the quoted credits and adds inventory"):
		return
	d11.hub.rpg.close()

	d11.hub.open_map(d11.puppet)
	var third_button: Button
	for button: Button in d11.hub.map_layer.find_children("*", "Button", true, false):
		if button.text.begins_with("03区"):
			third_button = button
			break
	if not expect(is_instance_valid(third_button) and not third_button.disabled, "district 03 is an enabled destination on the rail map"):
		return
	third_button.pressed.emit()
	await scene_changed
	await tick(14)
	var d03 := current_scene
	d03.override_control = true
	if not expect(d03.district_id == 3 and gs.current_open_district == 3 and d03.world_half_extent == 124.0, "rail route loads district 03 with 248 m playable extent"):
		return
	if not expect(d03.hub.anchors.size() == 4 and d03.combat_zones.is_empty(), "district 03 registers the expanded waterfront route"):
		return
	if not expect(d03.puppet.is_on_floor(), "district 03 arrival stands on the station plaza"):
		return
	d03.hub.set_time_of_day("day", false)
	d03.puppet.recover_platform(d03.hub.rpg.shop_position + Vector3.UP * 0.05)
	interact(d03)
	if not expect(d03.hub.rpg.is_open(), "the expo trade terminal is reachable after train arrival"):
		return
	d03.hub.rpg.panel.tabs[1].pressed.emit()
	d03.hub.rpg.panel._exchange("precision_parts")
	var sale := Trade.quote(3, "precision_parts", "day", d03.hub.weather.current)
	if not expect(gs.trade.credits == before_trade + int(sale["sell"]) - int(night_quote["buy"]) and gs.trade.credits > before_trade and gs.trade.quantity("precision_parts") == 0 and d03.hub.rpg.panel.feedback.text.contains("净收益"), "cross-district resale settles the exact displayed profit"):
		return
	d03.hub.rpg.close()
	d03.puppet.recover_platform(Vector3(-31, 0.44, -16))
	await tick(16)
	if not expect(d03.puppet.is_on_floor() and d03.puppet.position.y > 0.12 and gs.is_anchor_unlocked("d03_boardwalk"), "waterfront deck is walkable and unlocks its anchor"):
		return
	d03.puppet.recover_platform(Vector3(-8, 4.34, -17))
	await tick(18)
	if not expect(d03.puppet.is_on_floor() and absf(d03.puppet.position.y - 4.0) < 0.15, "district 03 elevated bridge supports the player"):
		return
	d03.puppet.recover_platform(Vector3(12, -0.72, -20))
	await tick(8)
	if not expect(d03.puppet.is_on_floor() and d03.puppet.position.z < -30.0 and d03.hub.toast_label.text.contains("运河"), "canal fall recovers to the nearer bank and shows feedback"):
		return

	var origin := Vector3(0, 0.06, 54)
	d03.puppet.recover_platform(origin)
	var street: Node = d03.hub.street_events
	street.rng.seed = 303
	street.seconds_until_event = 0.0
	await tick(6)
	if not expect(not street.current.is_empty(), "roaming countdown spawns an event"):
		return
	var meters: float = d03.puppet.position.distance_to(street.current["pos"])
	if not expect(meters >= 35.0 and meters <= 75.0 and has_event_pin(d03.hub.compass.pois), "event spawns 35–75 m away and appears on compass"):
		return
	d03.hub.open_map(d03.puppet)
	var spatial_has_event := false
	for control: Control in d03.hub.map_layer.find_children("*", "Control", true, false):
		if control is DistrictMapCanvas:
			spatial_has_event = has_event_pin(control.pins)
	if not expect(spatial_has_event, "event also appears on the interactive spatial map"):
		return
	d03.hub.close_map()
	street.retire("")
	gs.street_event_revisit.clear()
	await tick(2)

	if not await exercise_street_events(d03, gs, origin):
		return
	d03.hub.open_map(d03.puppet)
	var campus_button: Button
	for button: Button in d03.hub.map_layer.find_children("*", "Button", true, false):
		if button.text.begins_with("18区"):
			campus_button = button
			break
	if not expect(is_instance_valid(campus_button) and not campus_button.disabled, "district 18 is selectable on the rail map"):
		return
	campus_button.pressed.emit()
	await scene_changed
	await tick(14)
	var campus := current_scene
	campus.override_control = true
	if not await exercise_campus(campus, gs):
		return
	if not expect(campus.hub.travel_to_district(7, true), "railcar finishes the loop from District 18 to District 7"):
		return
	await scene_changed
	await tick(4)
	if not expect(current_scene.name == "District" or "NOTICE_POINT" in current_scene, "Railcar returns cleanly to District 7"):
		return
	if not expect(current_scene.hub.weather.current == "rain" and current_scene.hub.weather.manual, "rail return restores the saved district selection"):
		return
	await create_timer(2.6).timeout
	var field := current_scene
	field.puppet.recover_platform(field.ASSISTANT_POINT + Vector3.UP * 0.05)
	var shortcut := InputEventKey.new()
	shortcut.physical_keycode = KEY_B
	shortcut.pressed = true
	field._unhandled_input(shortcut)
	if not expect(field.hub.rpg.is_open() and field.hub.rpg.panel.selected == "aihara", "B opens the profile of the nearby character"):
		return
	var archive: Panel = field.hub.rpg.panel
	archive._open_story(1, true)
	for line in archive.reader_lines:
		archive._next_line()
	if not expect(gs.bonds.points.get("aihara") == 4, "finishing a public conversation awards daily bond points"):
		return
	archive._open_story(1, true)
	for line in archive.reader_lines:
		archive._next_line()
	if not expect(gs.bonds.points.get("aihara") == 4, "repeating dialogue cannot farm the same day"):
		return
	gs.exchange_goods(7, "metric_kit", "day", "clear", true)
	archive._draw()
	var inventory_picker := archive.find_children("*", "OptionButton", true, false)[0] as OptionButton
	for index in inventory_picker.item_count:
		if inventory_picker.get_item_metadata(index) == "metric_kit":
			inventory_picker.select(index)
			break
	var gift_button: Button
	for candidate: Button in archive.find_children("*", "Button", true, false):
		if candidate.text == "送出":
			gift_button = candidate
			break
	if not expect(is_instance_valid(gift_button) and not gift_button.disabled, "nearby character can be given inventory gifts"):
		return
	gift_button.pressed.emit()
	if not expect(gs.trade.quantity("metric_kit") == 0 and gs.bonds.level("aihara") == 2 and field.hub.toast_label.text.contains("+12"), "preferred gift is consumed, awards bonus and unlocks Lv.2"):
		return
	if not expect(gs.bonds.story_entry("aihara", 2, 1).is_empty() and gs.bonds.story_entry("aihara", 2, 2, true).get("id") == "bond_aihara_2", "unlocked bond story honors its chapter day and resolves via StoryRuntime"):
		return
	field.hub.rpg.close()
	var reward_fixture := {"scene": "city", "flags": {"day": 2, "side_cargo_stage": 3}}
	gs.save_chapter_checkpoint(reward_fixture, "qa_bond_reward", "羁绊测试")
	var after_quest: int = gs.bonds.points.get("aihara")
	gs.save_chapter_checkpoint(reward_fixture, "qa_bond_reward", "羁绊测试")
	if not expect(after_quest == 30 and gs.bonds.points.get("aihara") == after_quest and gs.bonds.rewarded_quests.has("q_side_festival_cargo"), "quest bond reward is configured and granted once"):
		return
	gs.exchange_goods(7, "scale_notebook", "day", "clear", true)

	# 3. Verify SaveManager preserves unlocked_anchors, collected_world_nodes, completed_trials & open_world_time_slot
	var payload: Dictionary = gs.save_manager.build_save_data({
		"scene": "city",
		"flags": {"day": 1},
		"unlocked_anchors": ["d7_futsuka", "d7_skybridge"],
		"collected_world_nodes": ["d7_c1"],
		"completed_trials": {"d7_skyrun": 18.4},
		"exploration_points": 15,
		"open_world_time_slot": "evening",
		"district_weather": {"7": "rain", "15": "sakura_breeze", "11": "invalid"},
		"rpg": gs._rpg_snapshot(),
	})
	var migrated: Dictionary = gs.save_manager.migrate_save(payload)
	if not expect(migrated.get("unlocked_anchors", []).has("d7_skybridge") and migrated.get("collected_world_nodes", []).has("d7_c1") and migrated.get("completed_trials", {}).has("d7_skyrun") and str(migrated.get("open_world_time_slot", "")) == "evening" and migrated["exploration_points"] == 15, "SaveManager preserves exploration progress and point balance"):
		return
	var isolated := "user://hunter_qa_exploration_%d.json" % OS.get_process_id()
	gs.save_manager.set_isolated_save_path(isolated)
	migrated["checkpoint_id"] = "chapter_test_checkpoint"
	var wrote: Error = gs.save_manager.save_to(isolated, migrated)
	gs._apply_saved_exploration(migrated)
	gs.exploration_points = 17
	gs.award_exploration_points(2)
	var persisted: Dictionary = gs.save_manager.load_from(isolated)
	if not expect(persisted.get("district_weather", {}) == {"7": "rain", "15": "sakura_breeze"}, "disk save keeps valid district weather and drops invalid values"):
		return
	var saved_trade: Dictionary = persisted["rpg"]["trade"]
	var saved_bonds: Dictionary = persisted["rpg"]["bonds"]
	if not expect(saved_trade["inventory"]["scale_notebook"]["qty"] == 1 and saved_trade["inventory"]["scale_notebook"]["cost"] == 120 and saved_trade["credits"] == gs.trade.credits and saved_bonds["points"]["aihara"] == 30 and "q_side_festival_cargo" in saved_bonds["rewarded_quests"], "disk save round-trips credits, inventory cost, bond points and reward receipts"):
		return
	gs._apply_saved_exploration(persisted)
	gs.set_district_weather(7, "cloudy")
	if not expect(gs.save_manager.load_from(isolated).get("district_weather", {}) == {"7": "cloudy", "15": "sakura_breeze"}, "changing weather saves this district without replacing another"):
		return
	gs.save_manager.delete_save(isolated)
	gs.save_manager.reset_save_path()
	if not expect(wrote == OK and persisted.get("exploration_points", -1) == 19 and persisted.get("checkpoint_id", "") == "chapter_test_checkpoint", "event autosave updates balance without replacing chapter checkpoint"):
		return

	# 4. Verify Perfect Dodge slow-mo, DamageNumbers, and Combo Rank in combat (override_control=false)
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	await tick(4)
	var arena := current_scene
	arena.override_control = false
	for g in arena.opponents:
		g.set_physics_process(false)
	var heavy: CharacterBody3D = arena.opponents[1]
	arena.fighter.position = Vector3(-10.6, 0.04, -2.2)
	heavy.position = Vector3(-9.35, 0.04, -2.2)
	heavy.heading = Vector3.LEFT
	await tick(8)
	if not expect(arena.fighter.is_on_floor(), "perfect dodge starts on the ground"):
		return
	arena.fighter.desire = Vector3.LEFT
	if not expect(arena.fighter.request_dash(), "ground dash is available"):
		return
	arena.enemy_strike(heavy, 14)
	if not expect(arena.fighter.perfect_counter_ready and Engine.time_scale < 0.6 and arena.hud.flash_label.text == "闪避成功", "Perfect Dodge activates slow-mo, empowered counter, and preserves dodge message"):
		return
	# Wait out the 0.26s real-time slow-mo window and confirm clean restore to 1.0
	for _f in range(36):
		await process_frame
		if is_equal_approx(Engine.time_scale, 1.0):
			break
	if not expect(is_equal_approx(Engine.time_scale, 1.0), "Perfect Dodge cleanly restores Engine.time_scale to 1.0 (got %.2f)" % Engine.time_scale):
		return
	arena.fighter.position = Vector3(-10.6, 0.04, -2.2)
	heavy.position = Vector3(-9.5, 0.04, -2.2)
	arena.resolve_swing(Moves.MOVES[0][0], Vector3.RIGHT)
	await process_frame
	if not expect(not arena.fighter.perfect_counter_ready and arena.damage_numbers.items.size() > 0 and arena.hud.rank_panel.visible, "Empowered counter consumes buff, spawns DamageNumbers, and reveals Combo Rank badge"):
		return

	if not await exercise_commission_journey(gs):
		return
	gs.unlocked_anchors = prev_anchors
	gs.collected_world_nodes = prev_nodes
	gs.completed_trials = prev_trials
	gs.open_world_time_slot = prev_ow_time
	gs.district_weather = prev_weather
	gs.trade.restore(prev_rpg["trade"])
	gs.bonds.restore(prev_rpg["bonds"])
	gs.exploration_points = prev_points
	print("OPEN_WORLD_CHECK_OK: rail traversal, weather quotes, trade profit, gifts, bond stories, RPG saves, generated commissions and existing roam/combat verified")
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	quit()
