extends Node3D

const UI = preload("res://interface.gd")
const TIME_SCALES := [1.0, 0.5, 0.25]
const MAX_LOGS := 14

signal playback_finished(summary: Dictionary)

var arena: Node3D
var enabled := false
var is_recording := false
var is_playing := false
var tick_counter := 0
var scale_index := 0

var ui_root: Control
var frame_label: Label
var log_label: Label
var action_logs: Array[String] = []
var enemy_labels: Array[Label3D] = []

var active_sector: MeshInstance3D
var preview_sector: MeshInstance3D
var sector_timer := 0.0

var pending_actions: Array[String] = []
var recorded_snapshot := {}
var recorded_frames: Array = []
var playback_data := {}
var playback_index := 0
var playback_prev_override := false
var replay_events: Array = []
var last_recording := {}

func _ready() -> void:
	process_physics_priority = -10
	build_ui()
	build_sectors()
	if is_instance_valid(arena) and is_instance_valid(arena.fighter):
		arena.fighter.swing_hit.connect(_on_swing_hit)

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func build_ui() -> void:
	ui_root = UI.create_layer(self)
	ui_root.hide()
	UI.panel(ui_root, Rect2(24, 130, 348, 300), Color("0d1822e6"), Color("496678"))
	UI.label(ui_root, "TUNING  [F3]Debug  [F4]Slow  [F5]Rec  [F6]Play", Rect2(36, 138, 326, 22), 12, UI.MINT)
	frame_label = UI.label(ui_root, "", Rect2(36, 162, 326, 258), 12, UI.TEXT)
	frame_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	frame_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	UI.panel(ui_root, Rect2(933, 130, 323, 300), Color("0d1822e6"), Color("496678"))
	UI.label(ui_root, "INPUT & HIT LOG", Rect2(945, 138, 299, 22), 12, UI.MINT)
	log_label = UI.label(ui_root, "", Rect2(945, 162, 299, 258), 12, UI.MUTED)
	log_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func build_sectors() -> void:
	active_sector = MeshInstance3D.new()
	active_sector.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	active_sector.hide()
	add_child(active_sector)

	preview_sector = MeshInstance3D.new()
	preview_sector.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview_sector.hide()
	add_child(preview_sector)

func set_debug_enabled(on: bool) -> void:
	enabled = on
	if is_instance_valid(ui_root):
		ui_root.visible = enabled
	if not enabled:
		if is_instance_valid(active_sector):
			active_sector.hide()
		if is_instance_valid(preview_sector):
			preview_sector.hide()
		for lbl in enemy_labels:
			if is_instance_valid(lbl):
				lbl.hide()
	else:
		ensure_enemy_labels()
		refresh_ui()

func toggle_debug() -> void:
	set_debug_enabled(not enabled)
	if is_instance_valid(arena):
		arena.show_message("调试面板开启" if enabled else "调试面板关闭")

func set_time_scale(scale: float) -> void:
	Engine.time_scale = scale
	var idx := TIME_SCALES.find(scale)
	if idx >= 0:
		scale_index = idx
	if enabled:
		refresh_ui()

func cycle_time_scale() -> void:
	scale_index = (scale_index + 1) % TIME_SCALES.size()
	Engine.time_scale = TIME_SCALES[scale_index]
	if is_instance_valid(arena):
		arena.show_message("慢放 x%.2f" % Engine.time_scale)
	if enabled:
		refresh_ui()

func toggle_recording() -> void:
	if is_playing:
		return
	if not is_recording:
		start_recording()
		if is_instance_valid(arena):
			arena.show_message("开始录制输入 [F5 停止]")
	else:
		var data := stop_recording()
		if is_instance_valid(arena):
			arena.show_message("录制完成 · %d 帧" % data.get("frames", []).size())

func replay_last() -> void:
	if is_recording or is_playing:
		return
	var data := last_recording
	if data.is_empty():
		data = load_recording("user://tuning_replay.json")
	if data.is_empty():
		if is_instance_valid(arena):
			arena.show_message("没有可回放的录制")
		return
	start_playback(data)
	if is_instance_valid(arena):
		arena.show_message("开始回放输入")

func record_action(action_name: String) -> void:
	if is_recording and not is_playing:
		pending_actions.append(action_name)
	push_log("IN  " + action_name)

func push_log(entry: String) -> void:
	action_logs.append("[%04d] %s" % [tick_counter, entry])
	if action_logs.size() > MAX_LOGS:
		action_logs.pop_front()

func _on_swing_hit(move: Dictionary, direction: Vector3) -> void:
	var clip: String = str(move.get("clip", move.get("label", "swing")))
	var hps: Array = []
	for guard in arena.opponents:
		hps.append(guard.health)
	if is_playing:
		replay_events.append({
			"tick": tick_counter,
			"clip": clip,
			"hit_count": arena.hit_count,
			"target_hps": hps,
		})
	push_log("HIT %s x%d" % [clip, arena.hit_count])
	if enabled:
		show_sector(active_sector, arena.fighter.global_position, direction, float(move["reach"]), float(move["arc"]), Color("ffa95e"))
		sector_timer = 0.24

func show_sector(mesh_node: MeshInstance3D, origin: Vector3, direction: Vector3, reach: float, arc: float, color: Color) -> void:
	var geometry := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(color, 0.28)
	var extent := acos(clampf(arc, -1.0, 1.0))
	var segments := maxi(12, ceili(extent * 16.0))
	geometry.surface_begin(Mesh.PRIMITIVE_TRIANGLES, mat)
	for i in range(segments):
		var a := lerpf(-extent, extent, float(i) / segments)
		var b := lerpf(-extent, extent, float(i + 1) / segments)
		geometry.surface_add_vertex(Vector3.ZERO)
		geometry.surface_add_vertex(Vector3(sin(a) * reach, 0.0, cos(a) * reach))
		geometry.surface_add_vertex(Vector3(sin(b) * reach, 0.0, cos(b) * reach))
	geometry.surface_end()
	mesh_node.mesh = geometry
	mesh_node.global_position = origin + Vector3.UP * 0.09
	mesh_node.rotation = Vector3(0.0, atan2(direction.x, direction.z), 0.0)
	mesh_node.reset_physics_interpolation()
	mesh_node.show()

func _vec3_arr(v: Vector3) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)]

func _arr_vec3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))

func capture_snapshot() -> Dictionary:
	var f: CharacterBody3D = arena.fighter
	var opps: Array = []
	for g in arena.opponents:
		opps.append({
			"pos": _vec3_arr(g.position),
			"heading": _vec3_arr(g.heading),
			"behavior": g.behavior,
			"health": g.health,
			"maximum": g.maximum,
			"physics": g.is_physics_processing(),
			"can_start": g.can_start,
		})
	return {
		"fighter": {
			"pos": _vec3_arr(f.position),
			"aim": _vec3_arr(f.aim),
			"style": f.style,
			"health": f.health,
		},
		"camera": {
			"yaw": arena.camera_yaw,
			"pitch": arena.camera_pitch,
		},
		"locked_index": arena.opponents.find(arena.locked),
		"update_guards": not arena.override_control,
		"opponents": opps,
	}

func restore_snapshot(snap: Dictionary) -> void:
	var f: CharacterBody3D = arena.fighter
	var fs: Dictionary = snap["fighter"]
	f.recover_platform(_arr_vec3(fs["pos"]))
	f.aim = _arr_vec3(fs["aim"]).normalized()
	f.style = clampi(int(fs["style"]), 0, 1)
	if is_instance_valid(f.weapon):
		f.weapon.visible = f.style == 1
	f.health = int(fs["health"])
	f.invulnerable = 0.0
	f.rotation = Vector3.ZERO
	if is_instance_valid(f.figure):
		f.figure.rotation = Vector3(0.0, PI, 0.0)
		f.figure.current = ""
		f.figure.play_motion("Idle", 1.0, 0.0)
	f.reset_physics_interpolation()

	arena.phase = 0
	arena.outcome = false
	arena.hit_count = 0
	arena.hit_clock = 0.0
	arena.message_time = 0.0
	arena.shake = 0.0
	arena.lock_distance_hold = false
	arena.set_halted(false)
	arena.hud.hide_modal()
	arena.hud.flash_label.text = ""
	arena.set_finish_marker_visible(false)

	var opps: Array = snap["opponents"]
	for i in range(mini(opps.size(), arena.opponents.size())):
		var od: Dictionary = opps[i]
		var g: CharacterBody3D = arena.opponents[i]
		g.maximum = int(od["maximum"])
		g.reset_state(_arr_vec3(od["pos"]), _arr_vec3(od["heading"]).normalized())
		g.health = int(od["health"])
		g.can_start = bool(od.get("can_start", true))
		g.set_physics_process(bool(od.get("physics", true)))

	var cam: Dictionary = snap["camera"]
	arena.camera_yaw = float(cam["yaw"])
	arena.camera_pitch = float(cam["pitch"])
	arena.camera.initialized = false
	arena.camera.boom_length = 0.0

	var lidx := int(snap.get("locked_index", -1))
	arena.set_lock(arena.opponents[lidx] if lidx >= 0 and lidx < arena.opponents.size() else null)
	arena.update_camera(1.0, true)
	arena.camera.reset_physics_interpolation()
	arena.update_objective()

func start_recording() -> void:
	is_recording = true
	tick_counter = 0
	pending_actions.clear()
	recorded_frames.clear()
	recorded_snapshot = capture_snapshot()

func commit_recorded_frame() -> void:
	if not is_recording:
		return
	var d: Vector3 = arena.fighter.desire
	recorded_frames.append({
		"desire": [snappedf(d.x, 0.0001), snappedf(d.z, 0.0001)],
		"yaw": snappedf(arena.camera_yaw, 0.0001),
		"actions": pending_actions.duplicate(),
	})
	pending_actions.clear()

func stop_recording(save_path: String = "user://tuning_replay.json") -> Dictionary:
	is_recording = false
	pending_actions.clear()
	last_recording = {
		"version": 1,
		"snapshot": recorded_snapshot,
		"frames": recorded_frames,
	}
	if not save_path.is_empty():
		save_recording(save_path, last_recording)
	return last_recording

func save_recording(path: String, data: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data))
	return OK

func load_recording(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

func start_playback(data: Dictionary) -> void:
	if data.is_empty() or not data.has("snapshot") or not data.has("frames"):
		return
	playback_prev_override = arena.override_control
	arena.override_control = true
	restore_snapshot(data["snapshot"])
	playback_data = data
	playback_index = 0
	tick_counter = 0
	replay_events.clear()
	is_playing = true

func build_summary() -> Dictionary:
	var f: CharacterBody3D = arena.fighter
	var opps: Array = []
	for g in arena.opponents:
		opps.append({
			"pos": _vec3_arr(g.position),
			"health": g.health,
			"active": g.active,
		})
	return {
		"frames": playback_index,
		"fighter_pos": _vec3_arr(f.position),
		"fighter_health": f.health,
		"fighter_style": f.style,
		"hit_count": arena.hit_count,
		"opponents": opps,
		"hit_events": replay_events.duplicate(true),
	}

func _physics_process(delta: float) -> void:
	if is_playing:
		var frames: Array = playback_data["frames"]
		if playback_index < frames.size():
			var frame: Dictionary = frames[playback_index]
			var d: Array = frame["desire"]
			arena.fighter.desire = Vector3(float(d[0]), 0.0, float(d[1]))
			arena.camera_yaw = float(frame["yaw"])
			for act in frame["actions"]:
				arena.perform_action(str(act))
			if bool(playback_data["snapshot"].get("update_guards", false)):
				var preparing := false
				for guard in arena.opponents:
					if guard.active and guard.prep > 0.0:
						preparing = true
				for guard in arena.opponents:
					guard.can_start = not preparing or guard.prep > 0.0
			playback_index += 1
			tick_counter += 1
		else:
			is_playing = false
			arena.override_control = playback_prev_override
			var summary := build_summary()
			playback_finished.emit(summary)
	elif is_recording:
		tick_counter += 1
	elif enabled:
		tick_counter += 1

	if not enabled:
		return
	if sector_timer > 0.0:
		sector_timer = maxf(0.0, sector_timer - delta)
		if sector_timer <= 0.0:
			active_sector.hide()
	var f: CharacterBody3D = arena.fighter
	if not f.attack.is_empty() and not f.resolved:
		show_sector(preview_sector, f.global_position, f.aim, float(f.attack["reach"]), float(f.attack["arc"]), Color("88e6ff"))
	else:
		preview_sector.hide()
	refresh_ui()

func ensure_enemy_labels() -> void:
	while enemy_labels.size() < arena.opponents.size():
		var lbl := Label3D.new()
		lbl.font_size = 24
		lbl.pixel_size = 0.005
		lbl.outline_size = 2
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color("f6e3a1")
		add_child(lbl)
		enemy_labels.append(lbl)

func refresh_ui() -> void:
	var f: CharacterBody3D = arena.fighter
	var mode_str := "PLAY" if is_playing else ("REC" if is_recording else "IDLE")
	var clip_str: String = f.figure.current if is_instance_valid(f.figure) else "-"
	var mv_str := "-"
	if not f.attack.is_empty():
		var w := float(f.attack.get("windup", 0.0))
		var l := float(f.attack.get("length", 0.0))
		mv_str = "%s %.3f/%.3f/%.3f (%df)" % [str(f.attack.get("label", "Combo")), f.swing_clock, w, l, roundi(f.swing_clock * 60.0)]
	var cam: Camera3D = arena.camera
	var lock_str := "-"
	if is_instance_valid(arena.locked):
		lock_str = "HP:%d pos:(%.1f,%.1f)" % [arena.locked.health, arena.locked.position.x, arena.locked.position.z]
	frame_label.text = (
		"Scale: %.2fx  Mode: %s  Tick: %d\n" +
		"Style: %d  Clip: %s  Floor: %s\n" +
		"Combo: %d  AirChain: %d  AirBurst: %s\n" +
		"Move: %s\n" +
		"Buf: atk=%.2f hvy=%s jmp=%.2f jc=%s(%.2f)\n" +
		"     df=%.2f grace=%.2f\n" +
		"Tmr: dash=%.2f evd=%.2f inv=%.2f stg=%.2f hs=%.3f\n" +
		"Cam: boom=%.2f swp=%.2f fov=%.1f hold=%s\n" +
		"Lock: %s"
	) % [
		Engine.time_scale, mode_str, tick_counter,
		f.style, clip_str, str(f.is_on_floor()),
		f.combo, f.aerial_chain, str(f.can_air_burst),
		mv_str,
		f.attack_buffer, str(f.heavy_queued), f.jump_buffer, str(f.jump_cancel), f.jump_cancel_left,
		f.dodge_follow, f.chain_grace,
		f.dash_left, f.evade_left, f.invulnerable, f.stagger, f.hitstop,
		cam.boom_length, cam.sweep_result, cam.fov, str(arena.lock_distance_hold),
		lock_str,
	]
	log_label.text = "\n".join(action_logs)
	ensure_enemy_labels()
	for i in range(arena.opponents.size()):
		var g: CharacterBody3D = arena.opponents[i]
		var lbl := enemy_labels[i]
		if g.active:
			lbl.global_position = g.global_position + Vector3.UP * 2.35
			lbl.text = "HP %d/%d  prep %.2f\nstag %.2f  cd %.2f" % [g.health, g.maximum, g.prep, g.stagger, g.cooldown]
			lbl.show()
		else:
			lbl.hide()
