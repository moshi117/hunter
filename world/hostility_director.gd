extends Node

const AiClient := preload("res://world/ai_chat_client.gd")
const Bonds := preload("res://world/bond_manager.gd")
const Registry := preload("res://world/world_registry.gd")

var world_root: Node3D
var hub: Node
var district_id := 7
var active_attacker_id := ""
var active_attacker_name := ""
var patrol_timer := 18.0

func configure(root: Node3D, hub_node: Node, dist_id: int) -> void:
	world_root = root
	hub = hub_node
	district_id = dist_id

func trigger_ambush(character_id: String, custom_opener: String = "", player: CharacterBody3D = null) -> bool:
	var p := AiClient.persona(character_id)
	if p.is_empty():
		return false
	var target_player: CharacterBody3D = player if is_instance_valid(player) else (world_root.get("puppet") as CharacterBody3D if is_instance_valid(world_root) and "puppet" in world_root else null)
	if target_player == null:
		return false
	var cname := str(p.get("name", Bonds.person(character_id).get("name", character_id)))
	var tier := str(p.get("combat_tier", "civilian"))
	var opener := custom_opener.strip_edges()
	if opener.is_empty():
		opener = str(p.get("ambush_opener", "别怪我不客气了！"))

	if tier == "civilian":
		GameSession.bonds.set_ambush_cooldown(character_id, 180.0)
		var allied := _find_social_ally(character_id)
		if not allied.is_empty():
			GameSession.adjust_bond_points(allied, -4, cname + "传开了恶评", false)
		if is_instance_valid(hub):
			hub.show_toast("%s 彻底翻脸，亲友圈风评下降  ·  「%s」" % [cname, opener.substr(0, 24)], 4.2)
		return true

	if not is_instance_valid(world_root) or not world_root.has_method("start_hostile_ambush"):
		return false
	active_attacker_id = character_id
	active_attacker_name = cname
	GameSession.bonds.set_ambush_cooldown(character_id, 200.0)

	var forward: Vector3 = -target_player.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized() if forward.length_squared() > 0.01 else Vector3.BACK
	var half := float(Registry.get_district(district_id).get("half_extent", 110.0)) - 6.0
	var spawn_at: Vector3 = target_player.global_position + forward * 5.2
	spawn_at.x = clampf(spawn_at.x, -half, half)
	spawn_at.z = clampf(spawn_at.z, -half, half)
	spawn_at.y = target_player.global_position.y

	var prefix := "夜间突袭" if tier == "underworld_assassin" else ("治安拦截" if tier == "enforcer" else "当场制裁")
	if is_instance_valid(hub):
		hub.show_toast("⚠ %s · %s：%s" % [prefix, cname, opener.substr(0, 32)], 4.4)
	var hp := int(p.get("ambush_hp", 95))
	var role := str(p.get("ambush_role", "student_female"))
	var ok: bool = bool(world_root.start_hostile_ambush(spawn_at, "%s · %s" % [prefix, cname], hp, role, cname))
	if not ok:
		active_attacker_id = ""
		active_attacker_name = ""
	return ok

func _find_social_ally(exclude_id: String) -> String:
	for f in Bonds.character_friends(exclude_id):
		if f is Dictionary:
			var fid := str(f.get("id", ""))
			if not fid.is_empty() and fid != exclude_id:
				return fid
	var fdata := Bonds.faction_of(exclude_id)
	if not fdata.is_empty():
		for mid in Bonds.faction_members(str(fdata["id"])):
			if mid != exclude_id:
				return mid
	for id: String in Bonds.all_people():
		if id == exclude_id:
			continue
		var prof := Bonds.person(id)
		if int(prof.get("district", 0)) == district_id:
			return id
	return ""

func tick_roam(delta: float, player: CharacterBody3D, time_id: String, combat_active: bool, modal_open: bool) -> void:
	if combat_active or modal_open or not is_instance_valid(player) or DisplayServer.get_name() == "headless":
		return
	patrol_timer -= delta
	if patrol_timer > 0.0:
		return
	patrol_timer = 26.0
	var candidates: Array[String] = []
	for id: String in Bonds.all_people():
		if not GameSession.bonds.is_hostile(id) or not GameSession.bonds.is_ambush_ready(id):
			continue
		var p := AiClient.persona(id)
		if str(p.get("combat_tier", "civilian")) == "civilian":
			continue
		var prof := Bonds.person(id)
		var same_district := int(prof.get("district", 0)) == district_id
		var night_raid := Bonds.is_night_contact(id) and time_id == "night" and str(p.get("combat_tier", "")) == "underworld_assassin"
		if same_district or night_raid:
			candidates.append(id)
	if candidates.is_empty():
		return
	var picked := candidates[randi() % candidates.size()]
	trigger_ambush(picked, "", player)

func finish_ambush(cleared: bool, player: CharacterBody3D) -> void:
	var attacker_id := active_attacker_id
	var attacker_name := active_attacker_name if not active_attacker_name.is_empty() else "袭击者"
	active_attacker_id = ""
	active_attacker_name = ""
	if cleared:
		GameSession.award_exploration_points(18)
		var note := ""
		if not attacker_id.is_empty():
			GameSession.bonds.log_event(attacker_id, GameSession.public_story_day(), 0, "在街头突袭中被久世律击退")
			var ripples := GameSession.bonds.apply_relation_ripple(attacker_id, -14, GameSession.public_story_day(), "街头交锋落败")
			if not ripples.is_empty():
				note = " · 牵动 %d 位相关人物" % ripples.size()
		if is_instance_valid(hub):
			hub.show_toast("击退了 %s 的突袭 · 获得 18 探索点%s" % [attacker_name, note], 4.0)
		return
	if is_instance_valid(player) and player.health <= 0:
		var lost := GameSession.apply_ambush_defeat_penalty(attacker_id)
		if district_id == 7:
			GameSession.pending_hospital_recovery = false
			GameSession.hospital_recovery_lost = 0
			player.recover_platform(Vector3(104.0, 0.05, 38.0))
			if is_instance_valid(hub):
				hub.show_toast("遭遇突袭负伤，已送至第七学区医院门前 · 医疗费 ¥%d" % lost, 4.6)
		else:
			GameSession.open_district(7)
	elif is_instance_valid(hub):
		hub.show_toast("已摆脱 %s 的追击 · 对方进入警戒冷却" % attacker_name, 3.2)
