extends "res://tools/qa/check_city_life.gd"

const Housing := preload("res://world/housing_manager.gd")
const HOME := "d18_workshop_flat"
const COST := 4200000
const PREFAB := "res://world/housing/workshop_flat.tscn"
var checkpoint := "user://__qa_workshop_flat_%d.json" % OS.get_process_id()

func _run() -> void:
	session = root.get_node("GameSession")
	session.save_manager.set_isolated_save_path(checkpoint)
	session.start_new_chapter(false)
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}}, "workshop_test", "Workshop flat QA")
	session.open_district(7)
	await scene_changed
	await frames(6)
	var hub: Node = current_scene.hub
	if not expect(open_homes(hub) and has_text(hub.map_layer, "老街教职员住宅") and has_text(hub.map_layer, "坡道工作间公寓"),
			"the existing map lists all live residences"):
		return
	var destination := button_at(hub.map_layer, "去 18 区")
	if not expect(destination != null, "the housing list directs the player to district 18"):
		return
	destination.pressed.emit()
	await scene_changed
	await frames(6)
	var district := current_scene
	hub = district.hub
	if not expect(hub.district_id == 18 and open_homes(hub), "the player arrives in district 18"):
		return
	var track := button_at(hub.map_layer, "追踪入口")
	if not expect(track != null, "the new property has a trackable local entrance"):
		return
	track.pressed.emit()
	var doorstep: Vector3 = CityLife.position(Housing.property(HOME))
	if not expect(hub.tracked_pin_pos.is_equal_approx(doorstep) and await place(doorstep),
			"the tracked entrance is grounded and reachable"):
		return
	press_interact()
	if not expect(await until(func() -> bool: return current_scene.scene_file_path == PREFAB, 160), "E opens the workshop residence interior"):
		return
	await frames(6)
	var home := current_scene
	var bank: int = session.housing.bank
	var cash: int = session.trade.credits
	if not await at_home(&"desk"):
		return
	if not expect(not session.housing.owns(HOME) and not is_instance_valid(home.parcel_dialogue)
			and not session.complete_city_activity("home_optics", 0)["ok"], "a viewer cannot use the private bench"):
		return
	if not await at_home(&"concierge"):
		return
	if not expect(is_instance_valid(home.parcel_dialogue) and home.parcel_dialogue.speaker_label.text == "宫田",
			"the neighbor has a live conversation"):
		return
	home.parcel_dialogue.close()
	if not await at_home(&"listing"):
		return
	if not expect(is_instance_valid(home.purchase_button) and not home.purchase_button.disabled, "the listing offers the real purchase"):
		return
	await capture("workshop-listing")
	home.purchase_button.pressed.emit()
	if not expect(session.housing.owns(HOME) and session.housing.bank == bank - COST and session.trade.credits == cash,
			"the sale debits bank funds and grants the deed"):
		return
	if not await at_home(&"desk"):
		return
	var inventory_before: int = session.trade.quantity("ceramic_lens")
	if not expect(home.parcel_dialogue.options[0]["disabled"] and home.parcel_dialogue.options[1]["disabled"],
			"the bench requires one of the listed materials"):
		return
	home.parcel_dialogue.close()
	session.trade.gift_item("metric_kit")
	if not await at_home(&"desk"):
		return
	await capture("workshop-bench")
	home.parcel_dialogue.select(0)
	if not expect(home.parcel_dialogue.reply.contains("装盒") and session.trade.quantity("ceramic_lens") == inventory_before + 1
			and session.trade.quantity("metric_kit") == 0 and session.city_activity_status("home_optics")["code"] == "done",
			"the bench consumes the kit, delivers the lens and records the daily action"):
		return
	home.parcel_dialogue.close()
	if not await at_home(&"storage"):
		return
	if not expect(is_instance_valid(home.storage_list), "the new home has usable storage"):
		return
	home.storage_list.select(0)
	home.storage_list.item_selected.emit(0)
	home.stow_button.pressed.emit()
	if not expect(session.housing.stored_items(HOME)["ceramic_lens"]["qty"] == 1
			and session.housing.stored_items(session.STATION_HOME).is_empty(), "the workshop cabinet is independent from the starting home"):
		return
	home.take_button.pressed.emit()
	home._close_storage()
	if not await at_home(&"rest"):
		return
	if not expect(session.city_calendar.minute == 420, "the new bed wakes the player the next morning"):
		return
	if not await at_home(&"entry"):
		return
	if not expect(await until(func() -> bool: return current_scene.scene_file_path == "res://world/district_18.tscn", 160), "exiting returns to district 18"):
		return
	await frames(6)
	if not expect(current_scene.puppet.global_position.distance_to(doorstep) < 2.2, "exit returns next to the original door"):
		return
	if not await ride(3, true):
		return
	var wait: int = session.city_activity_status("observatory").get("wait", 0)
	session.advance_city_time(wait)
	var observatory: Control = await at_activity("observatory")
	if observatory == null:
		return
	observatory.select(1)
	if not expect(session.city_receipts.has("lens_delivery") and session.trade.quantity("ceramic_lens") == inventory_before,
			"the residential product settles at the live exhibition stand"):
		return
	observatory.close()
	if not expect(session.continue_from_save(checkpoint), "reload the result from disk"):
		return
	await scene_changed
	await frames(6)
	if not expect(session.housing.owns(HOME) and session.housing.bank == bank - COST
			and session.city_completed.has("home_optics") and session.city_receipts.has("lens_delivery"),
			"the deed, spending and work receipts survive loading"):
		return
	session.save_manager.delete_save(checkpoint)
	print("WORKSHOP_FLAT_CHECK_OK")
	quit()

func open_homes(hub: Node) -> bool:
	hub.open_map(current_scene.puppet)
	var button: Button
	for node: Button in hub.map_layer.find_children("*", "Button", true, false):
		if node.text == "住宅":
			button = node
			break
	if button == null:
		return false
	button.pressed.emit()
	return true

func at_home(id: StringName) -> bool:
	var position: Vector3 = current_scene.get_marker(id).global_position
	if not expect(await place(position), "the house marker is walkable: " + str(id)):
		return false
	press_interact()
	await frames(4)
	return true

func has_text(parent: Node, value: String) -> bool:
	return parent.find_children("*", "Label", true, false).any(func(label: Label) -> bool: return label.text.contains(value))

func capture(name: String) -> void:
	if shots.is_empty() or DisplayServer.get_name() == "headless":
		return
	for _frame in 120:
		await RenderingServer.frame_post_draw
	await shot(name)
