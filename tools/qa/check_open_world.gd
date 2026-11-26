extends SceneTree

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

func _run_all() -> void:
	var gs := root.get_node("GameSession")
	var Moves: GDScript = load("res://act/moves.gd")
	var ArtLib: GDScript = load("res://art_library.gd")
	var WorldRegistry: GDScript = load("res://world/world_registry.gd")
	var prev_anchors: Array[String] = gs.unlocked_anchors.duplicate()
	var prev_nodes: Array[String] = gs.collected_world_nodes.duplicate()
	var prev_trials: Dictionary = gs.completed_trials.duplicate(true)
	var prev_ow_time: String = gs.open_world_time_slot

	if not expect(WorldRegistry.get_playable_districts().size() == 3 and WorldRegistry.get_all_districts().size() >= 5 and WorldRegistry.get_time_slots().size() == 3, "WorldRegistry loads districts.json with 3 playable districts, expansion slots, and 3 time slots"):
		return

	# 0. Verify all 21 runtime 2D anime portraits, backdrops, and seamless tile textures resolve cleanly
	for p_name in [
		"kuse_ritsu_casual_neutral.png", "kuse_ritsu_casual_smile.png", "kuse_ritsu_casual_think.png",
		"kuse_ritsu_night_alert.png", "kuse_ritsu_night_combat.png",
		"shiramine_shiori_neutral.png", "test_technician_neutral.png", "kurosaki_captain_neutral.png",
	]:
		if not expect(ArtLib.get_portrait_by_name(p_name) != null, "Portrait loads cleanly: " + p_name):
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

	# 1. District 7 expanded 240m open world + skybridge + wind turbines + anchors + collectibles
	change_scene_to_file("res://district.tscn")
	await scene_changed
	await tick(4)
	var d7 := current_scene
	d7.override_control = true
	if not expect(is_instance_valid(d7.hub) and is_instance_valid(d7.hub.minimap) and is_instance_valid(d7.hub.compass), "District 7 initializes OpenWorldHub, MinimapWidget, and CompassBar"):
		return
	if not expect(d7.hub.anchors.size() == 4 and d7.hub.collectibles.size() == 6 and d7.hub.rotors.size() == 5 and d7.hub.jump_pads.size() >= 2 and d7.hub.trials.size() >= 1, "District 7 registers 4 anchors, 6 collectibles, 5 wind turbines, jump pads, and time trial"):
		return
	if not expect(is_instance_valid(d7.hub.ambient_life) and d7.hub.ambient_life.drones.size() >= 3 and d7.hub.ambient_life.bots.size() >= 3, "District 7 spawns ambient patrol drones and cleaning robots"):
		return

	# Verify Air-Current Jump Pad launches player cleanly upward
	d7.puppet.position = Vector3(14.0, 0.2, 32.0)
	d7.puppet.velocity = Vector3.ZERO
	await tick(4)
	if not expect(d7.puppet.velocity.y > 9.0 and d7.puppet.can_air_burst, "JumpPad launches player upward and refreshes Air Burst (vy=%.2f)" % d7.puppet.velocity.y):
		return

	# Verify Time-of-Day atmosphere switching & Waypoint tracking
	d7.hub.set_time_of_day("evening", false)
	if not expect(d7.hub.current_time_slot == "evening" and gs.open_world_time_slot == "evening", "Time-of-day switches cleanly to evening"):
		return
	d7.hub.set_time_of_day("day", false)
	d7.hub.set_waypoint("d7_garden_gate", "学舍之园外墙门岗", Vector3(-46.0, 0.0, 62.0))
	if not expect(d7.hub.tracked_pin_id == "d7_garden_gate", "Manual waypoint tracking sets active pin"):
		return
	d7.hub.clear_waypoint()

	# Verify Time-Trial Ring Run start & clear
	var trial: Node3D = d7.hub.trials[0]
	trial.start_trial()
	if not expect(trial.active and trial.current_ring == 0, "TimeTrial activates cleanly"):
		return
	for ring_pt: Vector3 in trial.ring_points:
		trial.tick_trial(0.1, ring_pt)
	if not expect(not trial.active and gs.is_trial_cleared("d7_skyrun"), "Clearing all rings finishes TimeTrial and records completion in GameSession"):
		return

	# Verify ROAM jump + Air Burst traversal
	d7.puppet.position = Vector3(4.0, 0.08, 35.0)
	d7.puppet.velocity = Vector3.ZERO
	await tick(12)
	var ground_y: float = d7.puppet.global_position.y
	d7.puppet.request_jump()
	await tick(6)
	if not expect(d7.puppet.global_position.y > ground_y + 0.35, "District 7 ROAM jump lifts player cleanly (ground=%.2f cur=%.2f)" % [ground_y, d7.puppet.global_position.y]):
		return
	var burst_ok: bool = d7.puppet.request_dash()
	if not expect(burst_ok and d7.puppet.is_air_burst, "District 7 ROAM airborne dash triggers Air Burst"):
		return
	await tick(20)

	# Verify elevated Skybridge deck at y >= 4.0 and proximity unlock of anchor + collectible
	d7.puppet.position = Vector3(0.0, 4.45, 24.5)
	d7.puppet.velocity = Vector3.ZERO
	await tick(18)
	await process_frame
	if not expect(d7.puppet.is_on_floor() and d7.puppet.global_position.y >= 4.05, "Skybridge StaticBody3D supports player at y>=4.05 (got %.2f)" % d7.puppet.global_position.y):
		return
	if not expect(gs.is_anchor_unlocked("d7_skybridge"), "Approaching Skybridge anchor unlocks d7_skybridge"):
		return

	d7.puppet.position = Vector3(12.0, 4.45, 24.5)
	await tick(4)
	await process_frame
	if not expect(gs.is_world_node_collected("d7_c1"), "Approaching collectible collects d7_c1"):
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

	# 2. Railcar cross-district switching: District 7 -> District 15 -> District 11 -> District 7
	if not expect(d7.hub.travel_to_district(15, true), "Railcar travel to District 15 starts"):
		return
	await scene_changed
	await tick(14)
	var d15 := current_scene
	if not expect(d15.district_id == 15 and d15.hub.anchors.size() == 3 and d15.hub.collectibles.size() == 4, "District 15 loads with 3 anchors and 4 collectibles"):
		return
	if not expect(d15.puppet.is_on_floor() and d15.puppet.global_position.y > -0.2, "District 15 player stands solidly on ground (floor=%s y=%.2f)" % [d15.puppet.is_on_floor(), d15.puppet.global_position.y]):
		return

	if not expect(d15.hub.travel_to_district(11, true), "Railcar travel to District 11 starts"):
		return
	await scene_changed
	await tick(14)
	var d11 := current_scene
	if not expect(d11.district_id == 11 and d11.hub.anchors.size() == 3 and d11.hub.collectibles.size() == 4 and d11.portals.size() >= 1, "District 11 loads with 3 anchors, 4 collectibles, and Warehouse portal"):
		return
	if not expect(d11.puppet.is_on_floor() and d11.puppet.global_position.y > -0.2, "District 11 player stands solidly on ground (floor=%s y=%.2f)" % [d11.puppet.is_on_floor(), d11.puppet.global_position.y]):
		return

	if not expect(d11.hub.travel_to_district(7, true), "Railcar return travel to District 7 starts"):
		return
	await scene_changed
	await tick(4)
	if not expect(current_scene.name == "District" or "NOTICE_POINT" in current_scene, "Railcar returns cleanly to District 7"):
		return

	# 3. Verify SaveManager preserves unlocked_anchors, collected_world_nodes, completed_trials & open_world_time_slot
	var payload: Dictionary = gs.save_manager.build_save_data({
		"scene": "city",
		"flags": {"day": 1},
		"unlocked_anchors": ["d7_futsuka", "d7_skybridge"],
		"collected_world_nodes": ["d7_c1"],
		"completed_trials": {"d7_skyrun": 18.4},
		"open_world_time_slot": "evening",
	})
	var migrated: Dictionary = gs.save_manager.migrate_save(payload)
	if not expect(migrated.get("unlocked_anchors", []).has("d7_skybridge") and migrated.get("collected_world_nodes", []).has("d7_c1") and migrated.get("completed_trials", {}).has("d7_skyrun") and str(migrated.get("open_world_time_slot", "")) == "evening", "SaveManager preserves anchors, collectibles, completed_trials, and open_world_time_slot"):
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
	arena.fighter.desire = Vector3.LEFT
	arena.fighter.request_dash()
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

	gs.unlocked_anchors = prev_anchors
	gs.collected_world_nodes = prev_nodes
	gs.completed_trials = prev_trials
	gs.open_world_time_slot = prev_ow_time
	print("OPEN_WORLD_CHECK_OK: WorldRegistry, JumpPads, CompassBar, SpatialMap, Time-of-Day clock, TimeTrials, AmbientLife, railcar switching 7->15->11->7, save persistence, and Perfect Dodge/DamageNumbers/Combo Rank verified")
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	quit()
