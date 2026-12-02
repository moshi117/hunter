extends SceneTree

const Stage = preload("res://act/stage.gd")
const Moves = preload("res://act/moves.gd")

const ALL_ACTIONS := [
	"move_left", "move_right", "move_forward", "move_back",
	"cam_left", "cam_right", "cam_up", "cam_down",
	"attack_light", "attack_heavy", "dash", "jump",
	"lock_on", "cycle_lock", "style_unarmed", "style_staff",
	"interact", "open_map", "open_terminal", "pause", "toggle_fullscreen", "open_model_viewer",
]

const DUAL_DEVICE_ACTIONS := [
	"move_left", "move_right", "move_forward", "move_back",
	"attack_light", "attack_heavy", "dash", "jump",
	"lock_on", "cycle_lock", "style_unarmed", "style_staff",
	"interact", "open_map", "pause",
]

const CAM_ACTIONS := ["cam_left", "cam_right", "cam_up", "cam_down"]

var had_existing_save := false
var saved_backup := ""
var device_events: Array[String] = []

func _initialize() -> void:
	call_deferred("_run_all")

func tick(frames: int) -> void:
	for i in range(frames):
		await physics_frame

func until(predicate: Callable, frames: int = 90) -> bool:
	for i in range(frames):
		if predicate.call():
			return true
		await physics_frame
	return false

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		_restore_user_save()
		printerr("INPUT_CHECK_FAILED: " + detail)
		quit(1)
	return ok

func gs() -> Node:
	return root.get_node("GameSession")

func _backup_user_save() -> void:
	var path: String = gs().input.SAVE_PATH
	had_existing_save = FileAccess.file_exists(path)
	if had_existing_save:
		saved_backup = FileAccess.get_file_as_string(path)

func _restore_user_save() -> void:
	var path: String = gs().input.SAVE_PATH
	if had_existing_save:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(saved_backup)
	elif FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _make_key(code: Key, pressed: bool = true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	return ev

func _send_joy_btn(btn: JoyButton) -> void:
	var down := InputEventJoypadButton.new()
	down.device = 0
	down.button_index = btn
	down.pressed = true
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	await physics_frame
	var up := InputEventJoypadButton.new()
	up.device = 0
	up.button_index = btn
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()

func _set_joy_axis(axis: JoyAxis, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.device = 0
	ev.axis = axis
	ev.axis_value = value
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func _has_kb_event(action: String) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey or ev is InputEventMouseButton:
			return true
	return false

func _has_gp_event(action: String) -> bool:
	for ev in InputMap.action_get_events(action):
		if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
			return true
	return false

func _on_device_changed(mode: String) -> void:
	device_events.append(mode)

func _run_all() -> void:
	_backup_user_save()
	var ic: Node = gs().input
	if not expect(is_instance_valid(ic), "GameSession.input is initialized"):
		return

	# 1. Verify all actions registered + keyboard/gamepad coverage + built-in ui_*
	for act in ALL_ACTIONS:
		if not expect(InputMap.has_action(act), "action registered: " + act):
			return
	for act in DUAL_DEVICE_ACTIONS:
		if not expect(_has_kb_event(act) and _has_gp_event(act), "dual-device bindings present for " + act):
			return
	for act in CAM_ACTIONS:
		if not expect(_has_gp_event(act) and is_equal_approx(InputMap.action_get_deadzone(act), 0.18), "right stick camera binding & deadzone 0.18 for " + act):
			return
	for act in ["toggle_fullscreen", "open_model_viewer"]:
		if not expect(_has_kb_event(act), "keyboard binding present for " + act):
			return
	for act in ["ui_up", "ui_down", "ui_left", "ui_right", "ui_accept", "ui_cancel"]:
		if not expect(_has_kb_event(act) and _has_gp_event(act), "built-in ui action supports keyboard and gamepad: " + act):
			return
	if not expect(_make_joy_match("ui_accept", JOY_BUTTON_A) and _make_joy_match("ui_cancel", JOY_BUTTON_B), "ui_accept uses A and ui_cancel uses B"):
		return

	# 2. Verify --script ignores stale user://input_bindings.json, rebind, conflict swap, save/load, reset
	var dirty_save := FileAccess.open(ic.SAVE_PATH, FileAccess.WRITE)
	if not expect(dirty_save != null, "can write test bindings file"):
		return
	dirty_save.store_string('{"version":1,"bindings":{"attack_light":{"keyboard":[{"type":"key","physical_keycode":75,"keycode":0}],"gamepad":[]}}}')
	dirty_save.close()
	ic.initialize_from_startup()
	if not expect(ic.get_action_hint("attack_light", "keyboard", true) == "F", "startup in --script mode ignores stale user://input_bindings.json"):
		return

	var res_rebind: Dictionary = ic.rebind_slot("attack_light", "keyboard", 0, _make_key(KEY_J), true)
	if not expect(res_rebind.get("ok", false) and _make_key(KEY_J).is_action("attack_light") and not _make_key(KEY_F).is_action("attack_light"), "rebind updates InputMap immediately"):
		return
	if not expect(ic.get_action_hint("attack_light", "keyboard", true) == "J", "hint updates after rebind"):
		return

	var res_swap: Dictionary = ic.rebind_slot("attack_heavy", "keyboard", 0, _make_key(KEY_J), true)
	if not expect(res_swap.get("ok", false) and _make_key(KEY_J).is_action("attack_heavy") and _make_key(KEY_G).is_action("attack_light"), "same-device conflict automatically swaps old binding"):
		return

	# Tamper in memory (no save), then force reload from disk to prove persistence round-trip
	ic.rebind_slot("attack_heavy", "keyboard", 0, _make_key(KEY_U), false)
	if not expect(_make_key(KEY_U).is_action("attack_heavy"), "in-memory tamper applied before reload"):
		return
	if not expect(ic.load_bindings(ic.SAVE_PATH, true), "force load_bindings reads saved JSON"):
		return
	if not expect(_make_key(KEY_J).is_action("attack_heavy") and _make_key(KEY_G).is_action("attack_light"), "reload restores persisted bindings"):
		return

	ic.reset_to_defaults(true)
	if not expect(_make_key(KEY_F).is_action("attack_light") and _make_key(KEY_G).is_action("attack_heavy"), "reset_to_defaults restores F and G"):
		return

	# 3. Verify RebindPanel in shell.tscn (Esc cancels listen, rebind via _input, reset button)
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await tick(2)
	var shell := current_scene
	shell.system_menu_btn.pressed.emit()
	await tick(2)
	if not expect(is_instance_valid(shell.rebind_btn) and is_instance_valid(shell.controls_btn), "shell system settings exposes controls and rebind buttons"):
		return
	shell.show_controls(shell.root)
	await tick(1)
	if not expect(is_instance_valid(shell.controls_layer), "shell opens controls overlay"):
		return
	shell.close_controls()
	await tick(1)
	shell.open_rebind(shell.root)
	await tick(2)
	var rp: Control = shell.rebind_panel
	if not expect(is_instance_valid(rp) and rp.slot_buttons.size() == (ALL_ACTIONS.size() - 6) * 3
			and rp._find_slot_button("attack_light", "keyboard", 0) == null
			and rp._find_slot_button("open_terminal", "keyboard", 0) != null
			and ic.get_action_hint("open_terminal", "keyboard", true) == "T", "rebind panel includes the terminal and omits legacy combat actions"):
		return
	rp._begin_listen("interact", "keyboard", 0)
	await tick(2)
	rp._input(_make_key(KEY_ESCAPE, true))
	if not expect(not rp.listening and ic.get_action_hint("interact", "keyboard", true) == "E", "Esc cancels listening without changing binding"):
		return
	rp._begin_listen("interact", "keyboard", 0)
	await tick(2)
	rp._input(_make_key(KEY_K, true))
	if not expect(not rp.listening and ic.get_action_hint("interact", "keyboard", true) == "K", "rebind panel captures key and updates binding"):
		return
	rp._on_reset_pressed()
	if not expect(ic.get_action_hint("interact", "keyboard", true) == "E", "rebind panel reset button restores default"):
		return
	rp.close()
	await tick(2)

	# 4. Verify device_changed signal + deadzone filtering + hint updates
	ic.device_changed.connect(_on_device_changed)
	device_events.clear()
	_set_joy_axis(JOY_AXIS_RIGHT_X, 0.12)
	await tick(2)
	_set_joy_axis(JOY_AXIS_RIGHT_X, 0.0)
	if not expect(ic.get_device_mode() == "keyboard" and device_events.is_empty(), "axis below deadzone 0.18 does not switch to gamepad"):
		return
	await _send_joy_btn(JOY_BUTTON_X)
	if not expect(ic.get_device_mode() == "gamepad" and device_events == ["gamepad"], "gamepad button emits device_changed('gamepad')"):
		return
	if not expect(ic.get_action_hint("attack_light") == "X" and ic.get_action_hint("jump") == "A" and ic.get_action_hint("interact") == "十字键↓", "gamepad hints update dynamically"):
		return
	Input.parse_input_event(_make_key(KEY_F, true))
	Input.flush_buffered_events()
	await tick(1)
	Input.parse_input_event(_make_key(KEY_F, false))
	Input.flush_buffered_events()
	if not expect(ic.get_device_mode() == "keyboard" and device_events == ["gamepad", "keyboard"], "keyboard press emits device_changed('keyboard')"):
		return

	# 5. Full gamepad gameplay loop in act/arena.tscn (left stick move, right stick camera, attacks, jump, finish)
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	await tick(2)
	var arena := current_scene
	var hero: CharacterBody3D = arena.fighter
	var foe: CharacterBody3D = arena.opponents[0]
	for guard in arena.opponents:
		guard.can_start = false
		guard.set_physics_process(false)
	foe.health = 500
	foe.maximum = 500

	await _send_joy_btn(JOY_BUTTON_DPAD_LEFT)
	await tick(1)
	if not expect(ic.is_gamepad() and arena.hud.footer_label.text.contains("左摇杆") and arena.hud.footer_label.text.contains("右摇杆"), "arena HUD switches footer hints to gamepad"):
		return

	var pos_before := hero.global_position
	_set_joy_axis(JOY_AXIS_LEFT_X, 0.90)
	_set_joy_axis(JOY_AXIS_LEFT_Y, -0.50)
	await tick(14)
	_set_joy_axis(JOY_AXIS_LEFT_X, 0.0)
	_set_joy_axis(JOY_AXIS_LEFT_Y, 0.0)
	await tick(2)
	if not expect(hero.global_position.distance_to(pos_before) > 0.35, "left stick moves fighter in arena"):
		return

	var yaw_before: float = arena.camera_yaw
	var pitch_before: float = arena.camera_pitch
	_set_joy_axis(JOY_AXIS_RIGHT_X, 0.90)
	_set_joy_axis(JOY_AXIS_RIGHT_Y, 0.70)
	await tick(14)
	_set_joy_axis(JOY_AXIS_RIGHT_X, 0.0)
	_set_joy_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await tick(2)
	if not expect(arena.camera_yaw < yaw_before - 0.15 and arena.camera_pitch > pitch_before + 0.05, "right stick rotates arena camera"):
		return

	hero.position = Vector3(-9.0, 0.04, 2.1)
	hero.velocity = Vector3.ZERO
	foe.position = Vector3(-9.0, 0.04, 0.65)
	arena.camera_yaw = 0.0
	await tick(4)
	await _send_joy_btn(JOY_BUTTON_LEFT_SHOULDER)
	await tick(2)
	if not expect(is_instance_valid(arena.locked), "LB locks target"):
		return
	var first_locked: Node = arena.locked
	await _send_joy_btn(JOY_BUTTON_RIGHT_SHOULDER)
	await tick(2)
	if not expect(is_instance_valid(arena.locked) and arena.locked != first_locked, "RB cycles locked target"):
		return
	arena.set_lock(foe)
	await tick(4)

	await _send_joy_btn(JOY_BUTTON_X)
	if not expect(await until(func() -> bool: return foe.health < foe.maximum), "gamepad X executes light attack"):
		return
	await tick(2)
	if not expect(arena.hud.follow_label.text.contains("X") and arena.hud.follow_label.text.contains("Y"), "follow_label displays gamepad button prompts"):
		return
	await _send_joy_btn(JOY_BUTTON_Y)
	if not expect(await until(func() -> bool: return hero.figure.current == "Roundhouse"), "gamepad Y chains heavy finisher"):
		return
	await tick(38)

	await _send_joy_btn(JOY_BUTTON_DPAD_RIGHT)
	await tick(2)
	if not expect(hero.style == 1 and hero.weapon.visible, "DPAD right equips training staff"):
		return
	await _send_joy_btn(JOY_BUTTON_DPAD_LEFT)
	await tick(2)
	if not expect(hero.style == 0 and not hero.weapon.visible, "DPAD left equips unarmed style"):
		return

	await _send_joy_btn(JOY_BUTTON_A)
	if not expect(await until(func() -> bool: return hero.position.y > 0.35), "gamepad A jumps"):
		return
	await _send_joy_btn(JOY_BUTTON_B)
	if not expect(not hero.is_air_burst and hero.dash_left <= 0.0, "gamepad B does not trigger an airborne dash in ordinary form"):
		return
	await tick(45)

	# Pause & resume via gamepad Start
	await _send_joy_btn(JOY_BUTTON_START)
	await tick(2)
	if not expect(arena.halted and is_instance_valid(arena.hud.modal), "gamepad Start opens pause menu"):
		return
	await _send_joy_btn(JOY_BUTTON_START)
	await tick(2)
	if not expect(not arena.halted and not is_instance_valid(arena.hud.modal), "gamepad Start resumes combat"):
		return

	# Clear opponents -> proceed to exit -> interact with DPAD_DOWN
	hero.recover_platform(Vector3(-8.5, 0.045, 2.0))
	await tick(2)
	for enemy in arena.opponents:
		enemy.position = hero.position + Vector3.FORWARD
	await tick(2)
	arena.resolve_swing(Moves.MOVES[1][2].merged({"damage": 999}, true), Vector3.FORWARD)
	await tick(2)
	if not expect(arena.phase == 1, "arena reaches extraction phase"):
		return
	hero.position = Stage.EXIT
	hero.velocity = Vector3.ZERO
	await tick(3)
	if not expect(arena.hud.objective.text.contains("十字键↓"), "extraction prompt reflects gamepad interact key"):
		return
	await _send_joy_btn(JOY_BUTTON_DPAD_DOWN)
	await tick(2)
	if not expect(arena.outcome and is_instance_valid(arena.hud.modal), "gamepad interact finishes training and opens completion modal"):
		return

	# 6. Quick verification in district.tscn with gamepad
	change_scene_to_file("res://district.tscn")
	await scene_changed
	await tick(2)
	var district := current_scene
	var d_yaw_before: float = district.yaw
	_set_joy_axis(JOY_AXIS_RIGHT_X, 0.85)
	await tick(10)
	_set_joy_axis(JOY_AXIS_RIGHT_X, 0.0)
	if not expect(district.yaw < d_yaw_before - 0.1, "right stick rotates district camera"):
		return
	district.puppet.position = district.NOTICE_POINT + Vector3(0.8, 0.0, 0.8)
	await tick(2)
	await _send_joy_btn(JOY_BUTTON_DPAD_DOWN)
	await tick(2)
	if not expect(district.reading and is_instance_valid(district.dialogue), "gamepad interact opens district dialogue"):
		return
	await _send_joy_btn(JOY_BUTTON_A)
	await tick(2)
	if not expect(not district.reading, "gamepad A closes district dialogue"):
		return
	await _send_joy_btn(JOY_BUTTON_BACK)
	await tick(2)
	if not expect(is_instance_valid(district.hub) and district.hub.is_map_open(), "gamepad Back opens district open-world map"):
		return
	await _send_joy_btn(JOY_BUTTON_B)
	await tick(2)
	if not expect(not district.hub.is_map_open(), "gamepad B closes district open-world map"):
		return

	_restore_user_save()
	print("INPUT_CHECK_OK: 21 actions + ui_* dual-device bindings, save/load/swap/reset, RebindPanel, device_changed, gamepad arena combat/extraction, 3D district navigation")
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await tick(2)
	quit()

func _make_joy_match(action: String, btn: JoyButton) -> bool:
	var ev := InputEventJoypadButton.new()
	ev.button_index = btn
	return ev.is_action(action)
