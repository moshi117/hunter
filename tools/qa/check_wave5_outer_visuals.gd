extends SceneTree

const Look := preload("res://world/d7_render_look.gd")
const WINDOW_GLASS := "res://world/d7_bookstore_glass.gdshader"
const TEST_SAVE := "user://__qa_wave5_outer_visuals.json"
const DISTRICTS := {
	3: {
		"shops": ["WaterfrontGallery", "WaterfrontCafe"],
		"windows": [Vector3(-54.5, 1.55, 1), Vector3(-43, 1.55, 1)],
		"walk": Vector3(-47, 0, 2.5),
		"lamps": ["GalleryArcade", "BoardwalkMid", "BridgeWest", "StationWest"],
		"day": [Vector3(-34, 4.8, -14), Vector3(-49.5, 1.45, 3.4)],
		"night": [Vector3(-34, 4.8, -14), Vector3(-49.5, 1.45, 3.4)],
	},
	4: {
		"shops": ["MarketStorefront0", "MarketStorefront1", "MarketStorefront2"],
		"windows": [Vector3(14, 1.55, -11), Vector3(14, 1.55, 0), Vector3(14, 1.55, 11)],
		"walk": Vector3(12.7, 0, 3.4),
		"lamps": ["MarketCenter", "CanalBridge", "CanalWalk"],
		"day": [Vector3(5.9, 4.65, 19.7), Vector3(15.5, 1.5, 2)],
		"night": [Vector3(37.4, 3.4, 34.7), Vector3(29.2, 0.85, 12)],
	},
	8: {
		"shops": ["CommunityShop", "CommunityRoom"],
		"windows": [Vector3(11, 1.55, 22), Vector3(11, 1.55, 31.2)],
		"walk": Vector3(12, 0.025, 27.2),
		"lamps": ["CommunityShopLamp", "ResidentialEntrance", "StationHomeLamp"],
		"day": [Vector3(-0.8, 4.2, 35.6), Vector3(12.7, 1.45, 25.5)],
		"night": [Vector3(-0.8, 4.2, 35.6), Vector3(12.7, 1.45, 25.5)],
	},
}

var _capture_dir := ""

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("WAVE5_OUTER_FAILED: " + detail)
		quit(1)
	return ok

func _run() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-wave5="):
			_capture_dir = argument.trim_prefix("--capture-wave5=")
	if not _capture_dir.is_empty():
		if not _expect(DisplayServer.get_name() != "headless", "capture requires the window renderer"):
			return
		if not _expect(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_capture_dir)) == OK, "create capture directory"):
			return
	var session: Node = root.get_node("GameSession")
	session.save_manager.set_isolated_save_path(TEST_SAVE)
	for id: int in DISTRICTS:
		if not await _check_district(id, DISTRICTS[id]):
			return
	print("WAVE5_OUTER_OK")
	quit()

func _check_district(id: int, spec: Dictionary) -> bool:
	var path := "res://world/district_%02d.tscn" % id
	if not _expect(change_scene_to_file(path) == OK, "load " + path):
		return false
	await scene_changed
	await physics_frame
	await process_frame
	var district: Node3D = current_scene
	var space := district.get_world_3d().direct_space_state
	for index in spec["shops"].size():
		var shop := district.find_child(spec["shops"][index], true, false) as Node3D
		if not _expect(shop != null and _check_shop(shop), "D%d three-dimensional glazing and display: %s" % [id, spec["shops"][index]]):
			return false
		var origin: Vector3 = spec["windows"][index]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin - shop.global_basis.z * 6.0, 1))
		if not _expect(not hit.is_empty() and shop.is_ancestor_of(hit["collider"]), "D%d storefront collision: %s" % [id, shop.name]):
			return false
	var walk: Vector3 = spec["walk"]
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(walk + Vector3.UP * 0.55, walk - Vector3.UP * 0.20, 1))
	if not _expect(not ground.is_empty() and absf(ground["position"].y - walk.y) < 0.18, "D%d open sidewalk and ground collision" % id):
		return false
	if id == 4:
		var bridge := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(31.5, 1, 24), Vector3(31.5, -1, 24), 1))
		var channel := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(31.5, 1, 14), Vector3(31.5, -1, 14), 1))
		if not _expect(district.find_child("MarketCanalWater", true, false) != null and not bridge.is_empty()
				and not channel.is_empty() and bridge["position"].y > channel["position"].y + 0.20, "D4 canal and walkable bridge"):
			return false
		var tree_light := district.get_node_or_null("CanalWalk") as OmniLight3D
		if not _expect(tree_light != null and tree_light.shadow_enabled, "D4 canal tree lighting casts shadows"):
			return false
	for light: OmniLight3D in district.find_children("*", "OmniLight3D", true, false):
		if not _expect(light.distance_fade_enabled, "D%d light lacks distance fade: %s" % [id, light.name]):
			return false
	for slot: String in ["day", "evening", "night"]:
		district.hub.set_time_of_day(slot, false, false)
		for lamp_name: String in spec["lamps"]:
			var lamp := district.get_node_or_null(lamp_name) as OmniLight3D
			var expected_energy: float = Look.FIXTURE_ENERGY[slot] * Look.STREET_FIXTURES[id][lamp_name]["gain"]
			if not _expect(lamp != null and lamp.visible == (slot != "day") and lamp.distance_fade_enabled
					and lamp.distance_fade_length > 0.0 and is_equal_approx(lamp.light_energy, expected_energy),
					"D%d %s lamp in %s" % [id, lamp_name, slot]):
				return false
		if not _capture_dir.is_empty() and spec.has(slot):
			if not await _capture(district, id, slot, spec[slot]):
				return false
	print("WAVE5_D%02d_OK" % id)
	return true

func _check_shop(shop: Node3D) -> bool:
	var windows := 0
	var interior_meshes := 0
	for mesh: MeshInstance3D in shop.find_children("*", "MeshInstance3D", true, false):
		var surface := mesh.material_override as ShaderMaterial
		if surface != null and surface.shader != null and surface.shader.resource_path == WINDOW_GLASS:
			windows += 1
		elif shop.to_local(mesh.global_position).z < -0.40:
			interior_meshes += 1
	return windows >= 4 and interior_meshes >= 12

func _capture(district: Node3D, id: int, slot: String, framing: Array) -> bool:
	var shot := Camera3D.new()
	district.add_child(shot)
	shot.position = framing[0]
	shot.look_at(framing[1])
	shot.fov = 63.0
	shot.make_current()
	# 只在取景阶段隐藏界面，截图来自完整运行的学区。
	for child in district.get_children():
		if child is CanvasLayer:
			child.hide()
	await process_frame
	await RenderingServer.frame_post_draw
	await process_frame
	await RenderingServer.frame_post_draw
	var view := root.get_texture().get_image()
	if not _expect(view.get_size() == Vector2i(1600, 900), "capture size: %s" % [view.get_size()]):
		return false
	var target := _capture_dir.path_join("d%02d-%s.png" % [id, slot])
	var ok := _expect(view.save_png(target) == OK, "write " + target)
	shot.queue_free()
	return ok
