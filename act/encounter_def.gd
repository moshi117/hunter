class_name EncounterDef
extends Resource

@export var id := ""
@export var title := ""
@export var subtitle := ""
@export var is_mission := false
@export_file("*.tscn") var stage_scene_path := ""
@export var spawn_point := Vector3.ZERO
@export var respawn_point := Vector3.ZERO
@export var two_phase_respawn := false
@export var exit_point := Vector3.ZERO
@export var use_enemy_bounds := false
@export var enemy_bounds := Rect2()
@export var enemies: Array[Dictionary] = []
@export var require_clear_for_exit := true
@export var bridge_hint_threshold_x := 3.10
@export var fall_y_threshold := -3.2
@export var objective_combat := ""
@export var objective_traversal := ""
@export var objective_exit := ""
@export var finish_title := ""
@export var finish_body := ""
@export var challenge_rules: Dictionary = {}
