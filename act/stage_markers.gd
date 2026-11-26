class_name StageMarkers
extends Node3D

signal encounter_triggered

@export var auto_start := false
@export var two_phase_respawn := false

var spawn_point := Vector3.ZERO
var has_spawn_point := false
var respawn_point := Vector3.ZERO
var has_respawn_point := false
var exit_point := Vector3.ZERO
var has_exit_point := false
var finish_marker: MeshInstance3D
var encounter_trigger: Area3D
var triggered := false
var has_enemy_bounds := false
var enemy_bounds := Rect2()
var _parse_root: Node

func _ready() -> void:
	var root := _infer_stage_root()
	if _parse_root != root:
		parse(self, root)

func _infer_stage_root() -> Node:
	var parent := get_parent()
	if parent == null or (is_inside_tree() and parent == get_tree().root):
		return self
	return parent

static func _is_stage_markers(node: Node) -> bool:
	var scr: Script = node.get_script()
	return scr != null and scr.resource_path == "res://act/stage_markers.gd"

static func resolve_for_stage(stage_root: Node) -> Node3D:
	var markers: Node3D = null
	if _is_stage_markers(stage_root):
		markers = stage_root as Node3D
	else:
		markers = _find_stage_markers(stage_root)
	if markers == null:
		var script_res: Script = load("res://act/stage_markers.gd")
		markers = Node3D.new()
		markers.set_script(script_res)
		markers.name = "StageMarkers"
		stage_root.add_child(markers)
		markers.parse(stage_root, stage_root)
		return markers
	markers.parse(markers, stage_root)
	return markers

static func _find_stage_markers(node: Node) -> Node3D:
	for child in node.get_children():
		if _is_stage_markers(child):
			return child as Node3D
		var nested := _find_stage_markers(child)
		if nested != null:
			return nested
	return null

func parse(search_root: Node, stage_root: Node = null) -> void:
	if stage_root == null:
		stage_root = _infer_stage_root()
	_parse_root = stage_root

	var spawn_node := _find_node(search_root, stage_root, "SpawnPoint")
	if spawn_node is Node3D:
		spawn_point = _stage_local_pos(spawn_node, stage_root)
		has_spawn_point = true

	var respawn_node := _find_node(search_root, stage_root, "RespawnPoint")
	if respawn_node is Node3D:
		respawn_point = _stage_local_pos(respawn_node, stage_root)
		has_respawn_point = true
		if respawn_node.has_meta("two_phase_respawn"):
			two_phase_respawn = two_phase_respawn or bool(respawn_node.get_meta("two_phase_respawn"))

	var exit_node := _find_node(search_root, stage_root, "ExitPoint")
	if exit_node is Node3D:
		exit_point = _stage_local_pos(exit_node, stage_root)
		has_exit_point = true
		var marker := exit_node.get_node_or_null("finish_marker")
		if marker == null:
			marker = exit_node.find_child("finish_marker", true, false)
		if marker is MeshInstance3D:
			finish_marker = marker
	if finish_marker == null:
		var stage_finish := _find_node(search_root, stage_root, "finish_marker")
		if stage_finish is MeshInstance3D:
			finish_marker = stage_finish
	if is_instance_valid(finish_marker):
		finish_marker.hide()

	var trigger_node := _find_node(search_root, stage_root, "EncounterTrigger")
	if trigger_node is Area3D:
		encounter_trigger = trigger_node
		encounter_trigger.monitoring = true
		encounter_trigger.collision_mask = encounter_trigger.collision_mask | 2
		if trigger_node.has_meta("auto_start"):
			auto_start = auto_start or bool(trigger_node.get_meta("auto_start"))
		if not encounter_trigger.body_entered.is_connected(_on_trigger_body_entered):
			encounter_trigger.body_entered.connect(_on_trigger_body_entered)

	var bounds_node := _find_node(search_root, stage_root, "EnemyBounds")
	if bounds_node != null:
		_parse_enemy_bounds(bounds_node, stage_root)

func _find_node(primary: Node, fallback: Node, target_name: String) -> Node:
	if primary != null:
		var found := primary.get_node_or_null(target_name)
		if found == null:
			found = primary.find_child(target_name, true, false)
		if found != null:
			return found
	if fallback != null and fallback != primary:
		var found := fallback.get_node_or_null(target_name)
		if found == null:
			found = fallback.find_child(target_name, true, false)
		if found != null:
			return found
	return null

func _parse_enemy_bounds(bounds_node: Node, stage_root: Node) -> void:
	if bounds_node.has_meta("bounds") and bounds_node.get_meta("bounds") is Rect2:
		enemy_bounds = bounds_node.get_meta("bounds")
		has_enemy_bounds = true
		return
	if bounds_node.has_meta("rect") and bounds_node.get_meta("rect") is Rect2:
		enemy_bounds = bounds_node.get_meta("rect")
		has_enemy_bounds = true
		return
	var shape_node: CollisionShape3D = bounds_node as CollisionShape3D
	if shape_node == null:
		for child in bounds_node.get_children():
			if child is CollisionShape3D:
				shape_node = child
				break
	if shape_node != null and shape_node.shape is BoxShape3D:
		var box := shape_node.shape as BoxShape3D
		var center := _stage_local_pos(shape_node, stage_root)
		enemy_bounds = Rect2(center.x - box.size.x * 0.5, center.z - box.size.z * 0.5, box.size.x, box.size.z)
		has_enemy_bounds = true
		return
	var min_node := bounds_node.get_node_or_null("Min")
	var max_node := bounds_node.get_node_or_null("Max")
	if min_node is Node3D and max_node is Node3D:
		var a := _stage_local_pos(min_node, stage_root)
		var b := _stage_local_pos(max_node, stage_root)
		enemy_bounds = Rect2(minf(a.x, b.x), minf(a.z, b.z), absf(b.x - a.x), absf(b.z - a.z))
		has_enemy_bounds = true

static func _stage_local_pos(node: Node3D, stage_root: Node) -> Vector3:
	if node == stage_root:
		return Vector3.ZERO
	if node.is_inside_tree() and stage_root is Node3D and stage_root.is_inside_tree():
		return (stage_root as Node3D).to_local(node.global_position)
	var pos := node.position
	var cur := node.get_parent()
	while cur != null and cur != stage_root:
		if cur is Node3D:
			pos = (cur as Node3D).transform * pos
		cur = cur.get_parent()
	return pos

func requires_trigger() -> bool:
	return is_instance_valid(encounter_trigger) and not auto_start

func check_overlap(player: Node3D) -> void:
	if triggered or not requires_trigger() or not is_instance_valid(player):
		return
	if encounter_trigger.overlaps_body(player):
		triggered = true
		encounter_triggered.emit()

func _on_trigger_body_entered(body: Node3D) -> void:
	if triggered or not requires_trigger():
		return
	if body is CollisionObject3D and ((body as CollisionObject3D).collision_layer & 2) != 0:
		triggered = true
		encounter_triggered.emit()

func get_respawn_position(phase: int) -> Vector3:
	if two_phase_respawn and phase == 0 and has_spawn_point:
		return spawn_point
	if has_respawn_point:
		return respawn_point
	return spawn_point
