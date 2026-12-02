extends RefCounted

const CastLoader = preload("res://world/cast_avatar_loader.gd")
const SLOT := "local_appearance/warehouse/sam_warehouse.glb"
const REQUIRED_CLIPS: Array[StringName] = [
	&"Idle", &"Walk", &"Run", &"Punch1", &"Punch2", &"Punch3",
	&"AirBurst", &"JumpRise", &"JumpFall", &"Land", &"Stagger",
]
const OPTIONAL_ALIASES := {
	"Staff1": "Punch1", "Staff2": "Punch2", "Staff3": "Punch3",
	"RisingPunch": "Punch1", "Roundhouse": "Punch3",
	"AirKnee": "Punch1", "AirKick": "Punch2",
	"DiveElbow": "JumpFall", "DiveElbowLand": "Land",
	"StepPunch": "Punch2", "LowSweep": "Punch1", "StaffLift": "Punch2",
	"AirStaffThrust": "Punch1", "AirStaffSpin": "Punch2",
	"StaffPlunge": "JumpFall", "StaffPlungeLand": "Land", "StaffReturn": "Punch2",
	"DodgeForward": "AirBurst", "DodgeBack": "AirBurst",
	"DodgeLeft": "AirBurst", "DodgeRight": "AirBurst",
}

static func load_local_model() -> Node3D:
	# 游戏包和源码使用同样的本地外观路径。授权模型独立于 PCK 与源码。
	var base := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	var path := base.path_join(SLOT)
	if not FileAccess.file_exists(path):
		return null
	var model: Node3D = CastLoader.load_external_gltf_scene(path)
	if model == null:
		push_warning("Warehouse outfit: unreadable local GLB.")
		return null
	var players: Array[Node] = model.find_children("*", "AnimationPlayer", true, false)
	var skeleton: Skeleton3D = find_staff_skeleton(model)
	if players.size() != 1 or skeleton == null:
		return _reject(model, "requires one AnimationPlayer and a skeleton with hand.R")
	var player: AnimationPlayer = players[0] as AnimationPlayer
	for clip in REQUIRED_CLIPS:
		if not player.has_animation(clip) or player.get_animation(clip).get_track_count() == 0:
			return _reject(model, "missing animated clip %s" % clip)
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = child as MeshInstance3D
		if mesh.visible and mesh.mesh != null and mesh.skin != null and mesh.get_node_or_null(mesh.skeleton) == skeleton:
			return model
	return _reject(model, "requires a visible mesh skinned to the action skeleton")

static func find_staff_skeleton(model: Node3D) -> Skeleton3D:
	for child in model.find_children("*", "Skeleton3D", true, false):
		var skeleton: Skeleton3D = child as Skeleton3D
		if skeleton.find_bone("hand.R") >= 0:
			return skeleton
	return null

static func _reject(model: Node3D, reason: String) -> Node3D:
	model.free()
	push_warning("Warehouse outfit: %s. Using the player appearance marker." % reason)
	return null
