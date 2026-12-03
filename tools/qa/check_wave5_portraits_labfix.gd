extends SceneTree

const Profile := preload("res://protagonist_profile.gd")
const Art := preload("res://art_library.gd")
const STUDENT_CLEARANCE := 0.05
const MAX_SOLE_ERROR := 0.035
const SHOT_SIZE := Vector2i(1600, 900)
const LAB := "res://world/tokiwadai_lab/tokiwadai_lab.tscn"
const DRILL := "res://turn_based/depot_drill.tscn"

var session: Node
var shot_dir := ""
var save_path := "user://__qa_wave5_portraits_labfix_%d.json" % OS.get_process_id()

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--wave5-portraits-shots="):
			shot_dir = arg.trim_prefix("--wave5-portraits-shots=")
	call_deferred("_run")

func _run() -> void:
	session = root.get_node("GameSession")
	session.save_manager.set_isolated_save_path(save_path)
	session.start_new_chapter(false)
	if not shot_dir.is_empty():
		if not _expect(DisplayServer.get_name() != "headless" and DirAccess.make_dir_recursive_absolute(shot_dir) == OK,
				"window renderer and capture path"):
			return
		root.mode = Window.MODE_WINDOWED
		root.size = SHOT_SIZE
	if not _verify_portraits() or not await _verify_contact() or not await _verify_battle() or not await _verify_lab():
		return
	session.save_manager.delete_save(save_path)
	print("WAVE5_PORTRAITS_LABFIX_OK")
	quit()

func _verify_portraits() -> bool:
	var base := Profile.portrait()
	if not _expect(base != null and base == Profile.portrait("unknown"),
			"unknown expression falls back to the white-coat portrait"):
		return false
	var loaded: Array[Texture2D] = [base]
	for emotion: String in Profile.PORTRAIT_VARIANTS:
		var source := Image.load_from_file(Profile.asset_path(Profile.PORTRAIT_VARIANTS[emotion]))
		var texture := Profile.portrait(emotion)
		var sam := emotion.begins_with("sam_")
		var name := Profile.SAM_NAME if sam else Profile.FIREFLY_NAME
		if not _expect(source != null and texture != null and texture not in loaded
				and source.get_size() == Vector2i(1536, 2304) and texture.get_image().get_data() == source.get_data()
				and Art.get_portrait_for_line(name, "", false, "", "", "", emotion) == texture, "exact texture " + emotion):
			return false
		loaded.append(texture)
	return true

func _verify_contact() -> bool:
	session.city_calendar.restore({"day": 10, "minute": 845})
	session.save_chapter_checkpoint({"scene": "city", "flags": {"day": 2, "lesson_done": true}},
		"wave5_portraits_labfix", "常盘台理科实验教室")
	session.open_district(7)
	await scene_changed
	var district := current_scene
	district.hub.rpg.open_contact_dialogue(district.puppet, "shiramine_shiori")
	var contact: Control = district.hub.rpg.contact_dialogue
	if not _expect(is_instance_valid(contact) and contact.stage.portraits[0].texture == Profile.portrait(),
			"contact opens with the default left portrait"):
		return false
	var carrier: Control = contact.stage.carriers[0]
	var anchor := carrier.position
	contact.online_available = func() -> bool: return false
	# 用现有赠饮结算与微动作入口驱动表情，避免直接替换测试图层。
	session.trade.gift_item("hot_corn_soup")
	for action: Array in [["drink", "hot_corn_soup", "smile"], ["gaze", "", "think"], ["tease", "", "shy"]]:
		contact._select_micro_action(action[0], action[1])
		if not _expect(contact.stage.portraits[0].texture == Profile.portrait(action[2])
				and carrier.position == anchor, "contact action swaps to " + str(action[2]) + " at its anchor"):
			return false
	if not shot_dir.is_empty():
		await create_timer(0.30).timeout
		if not await _shot("firefly-expressions-ingame"):
			return false
	contact.close()
	return true

func _verify_battle() -> bool:
	change_scene_to_file(DRILL)
	await scene_changed
	var drill := current_scene
	if not _expect(drill._hero_portrait.texture == Profile.portrait("alert"), "battle opens on Firefly alert"):
		return false
	await drill._choose_slot(2)
	if not _expect(drill.battle.can_use("transform", 0), "guard fills the transform gauge"):
		return false
	if shot_dir.is_empty():
		await drill._choose_slot(3)
	else:
		drill.command_buttons[3].pressed.emit()
		if not _expect(drill._hero_portrait.texture == Profile.portrait("sam_combat"), "transform presents the Sam combat artwork"):
			return false
		if not await _shot("sam-combat-ingame"):
			return false
		while drill._busy:
			await process_frame
	if not _expect(drill.battle.armored and drill._hero_portrait.texture == Profile.portrait("sam_alert"),
			"armor readiness uses Sam alert after the transform"):
		return false
	drill._show_hero_portrait(true)
	return _expect(drill._hero_portrait.texture == Profile.portrait("sam_combat"), "armed action uses Sam combat")

func _verify_lab() -> bool:
	session.open_world_time_slot = "day"
	change_scene_to_file(LAB)
	await scene_changed
	var lab := current_scene
	if not _expect(lab.pupil_nodes.size() == 3, "three students are loaded"):
		return false
	await physics_frame
	var furniture: Array[CollisionShape3D] = []
	for body: StaticBody3D in lab.room.find_children("*", "StaticBody3D", true, false):
		if body.name == &"StoolBody" or str(body.get_parent().name).begins_with("StudentBench") \
				or body.get_parent().name == &"DemonstrationBench":
			furniture.append(body.get_child(0) as CollisionShape3D)
	if not _expect(furniture.size() == 19, "six tables, one demonstration table and twelve stool shapes"):
		return false
	for id: String in lab.pupil_nodes:
		var actor: Node3D = lab.pupil_nodes[id]
		var player: AnimationPlayer = actor.animations
		var idle := player.get_animation("Idle")
		var smallest := INF
		var sole_min := INF
		var sole_max := -INF
		for at: float in [0.0, idle.length * 0.25, idle.length * 0.50, idle.length * 0.75]:
			player.seek(at, true)
			var rig: Skeleton3D = actor.skeleton
			rig.force_update_all_bone_transforms()
			if not _expect(_sleeve_follows_arm(rig, "L") and _sleeve_follows_arm(rig, "R"), id + " fitted sleeve bones"):
				return false
			var mesh: MeshInstance3D = actor.find_child("Body", true, false)
			var points := _body_samples(mesh, rig)
			if not _expect(points.size() > 2, id + " shoe and body skin samples"):
				return false
			for side in 2:
				sole_min = minf(sole_min, points[side].y)
				sole_max = maxf(sole_max, points[side].y)
			for index in range(2, points.size()):
				for shape in furniture:
					smallest = minf(smallest, _floor_clearance(points[index], shape))
		if not _expect(absf(sole_min) < MAX_SOLE_ERROR and absf(sole_max) < MAX_SOLE_ERROR
				and smallest >= STUDENT_CLEARANCE, "%s closest furniture %.3f m, sole %.3f–%.3f m" % [id, smallest, sole_min, sole_max]):
			return false
	return true

func _sleeve_follows_arm(rig: Skeleton3D, side: String) -> bool:
	var upper := rig.find_bone("J_Bip_%s_UpperArm" % side)
	var lower := rig.find_bone("J_Bip_%s_LowerArm" % side)
	var sleeve := rig.find_bone("J_Aim_%s_TopsUpperArm" % side)
	var skin_helper := rig.find_bone("J_Aim_%s_Shoulder" % side)
	if mini(upper, mini(lower, mini(sleeve, skin_helper))) < 0:
		return false
	var arm := (rig.get_bone_global_pose(lower).origin - rig.get_bone_global_pose(upper).origin).normalized()
	var sign_x := 1.0 if side == "L" else -1.0
	var cuff := rig.get_bone_global_pose(sleeve).basis.x.normalized() * sign_x
	var skin_axis := rig.get_bone_global_pose(skin_helper).basis.x.normalized() * sign_x
	return cuff.y < -0.75 and arm.dot(cuff) > 0.99 and arm.dot(skin_axis) > 0.99

func _body_samples(mesh: MeshInstance3D, rig: Skeleton3D) -> PackedVector3Array:
	# 无头渲染无 GPU 蒙皮，按模型的绑定矩阵、权重和实时骨骼姿势计算采样点。
	var points := PackedVector3Array([Vector3(0, INF, 0), Vector3(0, INF, 0)])
	var skin := mesh.skin
	var joints: Array[Transform3D] = []
	for bind in skin.get_bind_count():
		var bone := skin.get_bind_bone(bind)
		if bone < 0:
			bone = rig.find_bone(skin.get_bind_name(bind))
		joints.append(rig.global_transform * rig.get_bone_global_pose(bone) * skin.get_bind_pose(bind))
	for surface in mesh.mesh.get_surface_count():
		var material := mesh.mesh.surface_get_material(surface)
		if material.resource_name.contains("Hair"):
			continue
		var shoes := material.resource_name.contains("Shoes")
		var arrays := mesh.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var influences := indices.size() / vertices.size()
		for index in vertices.size():
			var point := Vector3.ZERO
			for influence in influences:
				var entry := index * influences + influence
				if weights[entry] > 0.0:
					point += (joints[indices[entry]] * vertices[index]) * weights[entry]
			if shoes:
				var side := int(vertices[index].x > 0.0)
				points[side] = Vector3(0.0, minf(points[side].y, point.y), 0.0)
			if point.y < 1.05:
				points.append(point)
	return points

func _floor_clearance(world_at: Vector3, collision: CollisionShape3D) -> float:
	var local := collision.to_local(world_at)
	var flat := Vector2(local.x, local.z)
	var shape := collision.shape
	if shape is CylinderShape3D:
		return flat.length() - shape.radius if world_at.y <= collision.global_position.y + shape.height * 0.5 else INF
	var prism := shape as BoxShape3D
	if world_at.y > collision.global_position.y + prism.size.y * 0.5 + 0.06:
		return INF
	var gap := flat.abs() - Vector2(prism.size.x, prism.size.z) * 0.5
	return gap.max(Vector2.ZERO).length() + minf(0.0, maxf(gap.x, gap.y))

func _shot(name: String) -> bool:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	return _expect(image.get_size() == SHOT_SIZE and image.save_png(shot_dir.path_join(name + ".png")) == OK, "1600x900 " + name)

func _expect(pass_check: bool, detail: String) -> bool:
	if pass_check:
		print("WAVE5_PORTRAITS_PASS ", detail)
	else:
		printerr("WAVE5_PORTRAITS_LABFIX_FAILED: " + detail)
		session.save_manager.delete_save(save_path)
		quit(1)
	return pass_check
