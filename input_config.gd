extends Node

signal device_changed(mode: String)
signal bindings_changed()

const SAVE_PATH := "user://input_bindings.json"
const AXIS_DEADZONE := 0.18
const REBIND_AXIS_THRESHOLD := 0.5
const MOUSE_MOVE_THRESHOLD_SQ := 9.0

const KEY_LABELS := {
	KEY_SPACE: "空格",
	KEY_ESCAPE: "Esc",
	KEY_SHIFT: "Shift",
	KEY_TAB: "Tab",
	KEY_ENTER: "Enter",
	KEY_KP_ENTER: "小键盘Enter",
	KEY_CTRL: "Ctrl",
	KEY_ALT: "Alt",
	KEY_BACKSPACE: "退格",
	KEY_UP: "↑",
	KEY_DOWN: "↓",
	KEY_LEFT: "←",
	KEY_RIGHT: "→",
}

const MOUSE_LABELS := {
	MOUSE_BUTTON_LEFT: "左键",
	MOUSE_BUTTON_RIGHT: "右键",
	MOUSE_BUTTON_MIDDLE: "中键",
	MOUSE_BUTTON_WHEEL_UP: "滚轮上",
	MOUSE_BUTTON_WHEEL_DOWN: "滚轮下",
	MOUSE_BUTTON_XBUTTON1: "侧键1",
	MOUSE_BUTTON_XBUTTON2: "侧键2",
}

const JOY_BUTTON_LABELS := {
	JOY_BUTTON_A: "A",
	JOY_BUTTON_B: "B",
	JOY_BUTTON_X: "X",
	JOY_BUTTON_Y: "Y",
	JOY_BUTTON_BACK: "Back",
	JOY_BUTTON_GUIDE: "Guide",
	JOY_BUTTON_START: "Start",
	JOY_BUTTON_LEFT_STICK: "LS",
	JOY_BUTTON_RIGHT_STICK: "RS",
	JOY_BUTTON_LEFT_SHOULDER: "LB",
	JOY_BUTTON_RIGHT_SHOULDER: "RB",
	JOY_BUTTON_DPAD_UP: "十字键↑",
	JOY_BUTTON_DPAD_DOWN: "十字键↓",
	JOY_BUTTON_DPAD_LEFT: "十字键←",
	JOY_BUTTON_DPAD_RIGHT: "十字键→",
}

const ACTION_DEFS := [
	{
		"id": "move_left",
		"label": "向左移动",
		"deadzone": AXIS_DEADZONE,
		"keyboard": [{"type": "key", "code": KEY_A}, {"type": "key", "code": KEY_LEFT}],
		"gamepad": [{"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": -1.0}],
	},
	{
		"id": "move_right",
		"label": "向右移动",
		"deadzone": AXIS_DEADZONE,
		"keyboard": [{"type": "key", "code": KEY_D}, {"type": "key", "code": KEY_RIGHT}],
		"gamepad": [{"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": 1.0}],
	},
	{
		"id": "move_forward",
		"label": "向前移动",
		"deadzone": AXIS_DEADZONE,
		"keyboard": [{"type": "key", "code": KEY_W}, {"type": "key", "code": KEY_UP}],
		"gamepad": [{"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": -1.0}],
	},
	{
		"id": "move_back",
		"label": "向后移动",
		"deadzone": AXIS_DEADZONE,
		"keyboard": [{"type": "key", "code": KEY_S}, {"type": "key", "code": KEY_DOWN}],
		"gamepad": [{"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": 1.0}],
	},
	{
		"id": "cam_left",
		"label": "镜头左转",
		"deadzone": AXIS_DEADZONE,
		"keyboard": [],
		"gamepad": [{"type": "joy_axis", "axis": JOY_AXIS_RIGHT_X, "value": -1.0}],
	},
	{
		"id": "cam_right",
		"label": "镜头右转",
		"deadzone": AXIS_DEADZONE,
		"keyboard": [],
		"gamepad": [{"type": "joy_axis", "axis": JOY_AXIS_RIGHT_X, "value": 1.0}],
	},
	{
		"id": "cam_up",
		"label": "镜头上抬",
		"deadzone": AXIS_DEADZONE,
		"keyboard": [],
		"gamepad": [{"type": "joy_axis", "axis": JOY_AXIS_RIGHT_Y, "value": -1.0}],
	},
	{
		"id": "cam_down",
		"label": "镜头下俯",
		"deadzone": AXIS_DEADZONE,
		"keyboard": [],
		"gamepad": [{"type": "joy_axis", "axis": JOY_AXIS_RIGHT_Y, "value": 1.0}],
	},
	{
		"id": "attack_light",
		"label": "轻击",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_F}, {"type": "mouse", "button": MOUSE_BUTTON_LEFT}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_X}],
	},
	{
		"id": "attack_heavy",
		"label": "重击",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_G}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_Y}],
	},
	{
		"id": "dash",
		"label": "闪避 / 奔跑",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_SHIFT}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_B}],
	},
	{
		"id": "jump",
		"label": "跳跃",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_SPACE}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_A}],
	},
	{
		"id": "lock_on",
		"label": "锁定目标",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_Q}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_LEFT_SHOULDER}],
	},
	{
		"id": "cycle_lock",
		"label": "切换锁定",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_TAB}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_RIGHT_SHOULDER}],
	},
	{
		"id": "style_unarmed",
		"label": "切换徒手",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_1}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_DPAD_LEFT}],
	},
	{
		"id": "style_staff",
		"label": "切换训练棍",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_2}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_DPAD_RIGHT}],
	},
	{
		"id": "interact",
		"label": "交互 / 接应",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_E}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_DPAD_DOWN}],
	},
	{
		"id": "open_map",
		"label": "城市地图",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_M}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_BACK}],
	},
	{
		"id": "open_terminal",
		"label": "个人终端",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_T}],
		"gamepad": [],
	},
	{
		"id": "pause",
		"label": "暂停 / 菜单",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_ESCAPE}],
		"gamepad": [{"type": "joy_button", "button": JOY_BUTTON_START}],
	},
	{
		"id": "toggle_fullscreen",
		"label": "切换全屏",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_F11}],
		"gamepad": [],
	},
	{
		"id": "open_model_viewer",
		"label": "模型查看",
		"deadzone": 0.5,
		"keyboard": [{"type": "key", "code": KEY_F2}],
		"gamepad": [],
	},
]

const UI_DEFAULTS := {
	"ui_up": [
		{"type": "key", "code": KEY_UP, "physical": false},
		{"type": "joy_button", "button": JOY_BUTTON_DPAD_UP},
		{"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": -1.0},
	],
	"ui_down": [
		{"type": "key", "code": KEY_DOWN, "physical": false},
		{"type": "joy_button", "button": JOY_BUTTON_DPAD_DOWN},
		{"type": "joy_axis", "axis": JOY_AXIS_LEFT_Y, "value": 1.0},
	],
	"ui_left": [
		{"type": "key", "code": KEY_LEFT, "physical": false},
		{"type": "joy_button", "button": JOY_BUTTON_DPAD_LEFT},
		{"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": -1.0},
	],
	"ui_right": [
		{"type": "key", "code": KEY_RIGHT, "physical": false},
		{"type": "joy_button", "button": JOY_BUTTON_DPAD_RIGHT},
		{"type": "joy_axis", "axis": JOY_AXIS_LEFT_X, "value": 1.0},
	],
	"ui_accept": [
		{"type": "key", "code": KEY_ENTER, "physical": false},
		{"type": "key", "code": KEY_KP_ENTER, "physical": false},
		{"type": "key", "code": KEY_SPACE, "physical": false},
		{"type": "joy_button", "button": JOY_BUTTON_A},
	],
	"ui_cancel": [
		{"type": "key", "code": KEY_ESCAPE, "physical": false},
		{"type": "joy_button", "button": JOY_BUTTON_B},
	],
}

var current_device := "keyboard"
var action_bindings := {}
var _def_map := {}
var _initialized := false

func _enter_tree() -> void:
	initialize_from_startup()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not _initialized:
		initialize_from_startup()

func initialize_from_startup() -> void:
	_build_def_map()
	reset_to_defaults(false)
	if not should_ignore_saved_bindings() and FileAccess.file_exists(SAVE_PATH):
		load_bindings(SAVE_PATH, true)
	_initialized = true

func _build_def_map() -> void:
	_def_map.clear()
	for def in ACTION_DEFS:
		_def_map[def["id"]] = def

func should_ignore_saved_bindings() -> bool:
	var args := OS.get_cmdline_args()
	var user_args := OS.get_cmdline_user_args()
	return ("--script" in args
		or "--act-check" in args or "--act-check" in user_args
		or "--smoke" in args or "--smoke" in user_args)

func _input(event: InputEvent) -> void:
	var next := _detect_device(event)
	if not next.is_empty() and next != current_device:
		current_device = next
		device_changed.emit(current_device)

func _detect_device(event: InputEvent) -> String:
	if event is InputEventJoypadButton:
		return "gamepad" if event.pressed else ""
	if event is InputEventJoypadMotion:
		return "gamepad" if absf(event.axis_value) > AXIS_DEADZONE else ""
	if event is InputEventKey:
		return "keyboard" if event.pressed else ""
	if event is InputEventMouseButton:
		return "keyboard" if event.pressed else ""
	if event is InputEventMouseMotion:
		return "keyboard" if event.relative.length_squared() >= MOUSE_MOVE_THRESHOLD_SQ else ""
	return ""

func get_device_mode() -> String:
	return current_device

func is_gamepad() -> bool:
	return current_device == "gamepad"

func get_action_order() -> Array[String]:
	var ids: Array[String] = []
	for def in ACTION_DEFS:
		ids.append(def["id"])
	return ids

func get_action_label(action_name: String) -> String:
	if _def_map.has(action_name):
		return _def_map[action_name]["label"]
	return action_name

func get_action_def(action_name: String) -> Dictionary:
	return _def_map.get(action_name, {})

func _dict_to_event(data: Dictionary) -> InputEvent:
	var kind: String = str(data.get("type", ""))
	match kind:
		"key":
			var ev := InputEventKey.new()
			ev.device = -1
			var phys := int(data.get("physical_keycode", 0))
			var code := int(data.get("keycode", 0))
			if phys == 0 and code == 0 and data.has("code"):
				var fallback := int(data["code"])
				if bool(data.get("physical", true)):
					phys = fallback
				else:
					code = fallback
			ev.physical_keycode = phys
			ev.keycode = code
			return ev
		"mouse":
			var ev := InputEventMouseButton.new()
			ev.device = -1
			ev.button_index = int(data.get("button_index", data.get("button", 0)))
			return ev
		"joy_button":
			var ev := InputEventJoypadButton.new()
			ev.device = -1
			ev.button_index = int(data.get("button_index", data.get("button", 0)))
			return ev
		"joy_axis":
			var ev := InputEventJoypadMotion.new()
			ev.device = -1
			ev.axis = int(data.get("axis", 0))
			ev.axis_value = 1.0 if float(data.get("axis_value", data.get("value", 1.0))) >= 0.0 else -1.0
			return ev
	return null

func _event_to_dict(event: InputEvent) -> Dictionary:
	if event is InputEventKey:
		return {
			"type": "key",
			"physical_keycode": int(event.physical_keycode),
			"keycode": int(event.keycode),
		}
	if event is InputEventMouseButton:
		return {
			"type": "mouse",
			"button_index": int(event.button_index),
		}
	if event is InputEventJoypadButton:
		return {
			"type": "joy_button",
			"button_index": int(event.button_index),
		}
	if event is InputEventJoypadMotion:
		return {
			"type": "joy_axis",
			"axis": int(event.axis),
			"axis_value": 1.0 if event.axis_value >= 0.0 else -1.0,
		}
	return {}

func normalize_event(raw_event: InputEvent, expected_device: String = "") -> InputEvent:
	if raw_event is InputEventKey:
		if not expected_device.is_empty() and expected_device != "keyboard":
			return null
		var ev := InputEventKey.new()
		ev.device = -1
		if raw_event.physical_keycode != KEY_NONE:
			ev.physical_keycode = raw_event.physical_keycode
			ev.keycode = KEY_NONE
		elif raw_event.keycode != KEY_NONE:
			ev.keycode = raw_event.keycode
			ev.physical_keycode = KEY_NONE
		else:
			return null
		return ev
	if raw_event is InputEventMouseButton:
		if not expected_device.is_empty() and expected_device != "keyboard":
			return null
		var ev := InputEventMouseButton.new()
		ev.device = -1
		ev.button_index = raw_event.button_index
		return ev
	if raw_event is InputEventJoypadButton:
		if not expected_device.is_empty() and expected_device != "gamepad":
			return null
		var ev := InputEventJoypadButton.new()
		ev.device = -1
		ev.button_index = raw_event.button_index
		return ev
	if raw_event is InputEventJoypadMotion:
		if not expected_device.is_empty() and expected_device != "gamepad":
			return null
		if absf(raw_event.axis_value) < REBIND_AXIS_THRESHOLD:
			return null
		var ev := InputEventJoypadMotion.new()
		ev.device = -1
		ev.axis = raw_event.axis
		ev.axis_value = 1.0 if raw_event.axis_value > 0.0 else -1.0
		return ev
	return null

func events_equal(a: InputEvent, b: InputEvent) -> bool:
	if a == null or b == null:
		return false
	if a is InputEventKey and b is InputEventKey:
		var ka: int = a.physical_keycode if a.physical_keycode != KEY_NONE else a.keycode
		var kb: int = b.physical_keycode if b.physical_keycode != KEY_NONE else b.keycode
		return ka != KEY_NONE and ka == kb
	if a is InputEventMouseButton and b is InputEventMouseButton:
		return a.button_index == b.button_index
	if a is InputEventJoypadButton and b is InputEventJoypadButton:
		return a.button_index == b.button_index
	if a is InputEventJoypadMotion and b is InputEventJoypadMotion:
		return a.axis == b.axis and signf(a.axis_value) == signf(b.axis_value)
	return false

func _has_event(events: Array, target: InputEvent) -> bool:
	for existing in events:
		if events_equal(existing, target):
			return true
	return false

func _event_device(event: InputEvent) -> String:
	if event is InputEventKey or event is InputEventMouseButton:
		return "keyboard"
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		return "gamepad"
	return ""

func _ensure_ui_defaults() -> void:
	for action_name in UI_DEFAULTS:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, 0.2)
		var existing := InputMap.action_get_events(action_name)
		for spec in UI_DEFAULTS[action_name]:
			var ev := _dict_to_event(spec)
			if ev != null and not _has_event(existing, ev):
				InputMap.action_add_event(action_name, ev)
				existing.append(ev)

func _apply_to_input_map() -> void:
	_ensure_ui_defaults()
	for def in ACTION_DEFS:
		var id: String = def["id"]
		var dz: float = float(def["deadzone"])
		if not InputMap.has_action(id):
			InputMap.add_action(id, dz)
		else:
			InputMap.action_set_deadzone(id, dz)
		InputMap.action_erase_events(id)
		var entry: Dictionary = action_bindings.get(id, {"keyboard": [], "gamepad": []})
		for ev in entry.get("keyboard", []):
			if ev is InputEvent:
				InputMap.action_add_event(id, ev)
		for ev in entry.get("gamepad", []):
			if ev is InputEvent:
				InputMap.action_add_event(id, ev)

func reset_to_defaults(save: bool = true) -> void:
	if _def_map.is_empty():
		_build_def_map()
	action_bindings.clear()
	for def in ACTION_DEFS:
		var kb: Array = []
		for spec in def["keyboard"]:
			var ev := _dict_to_event(spec)
			if ev != null:
				kb.append(ev)
		var gp: Array = []
		for spec in def["gamepad"]:
			var ev := _dict_to_event(spec)
			if ev != null:
				gp.append(ev)
		action_bindings[def["id"]] = {"keyboard": kb, "gamepad": gp}
	_apply_to_input_map()
	if save:
		save_bindings()
	bindings_changed.emit()

func get_slot_event(action_name: String, device_mode: String, slot_index: int) -> InputEvent:
	if not action_bindings.has(action_name):
		return null
	var list: Array = action_bindings[action_name].get(device_mode, [])
	if slot_index >= 0 and slot_index < list.size():
		return list[slot_index]
	return null

func get_slot_text(action_name: String, device_mode: String, slot_index: int) -> String:
	var ev := get_slot_event(action_name, device_mode, slot_index)
	return format_event(ev) if ev != null else "未绑定"

func rebind_slot(action_name: String, device_mode: String, slot_index: int, raw_event: InputEvent, save: bool = true) -> Dictionary:
	if not action_bindings.has(action_name):
		return {"ok": false}
	var norm := normalize_event(raw_event, device_mode)
	if norm == null:
		return {"ok": false}
	var list: Array = action_bindings[action_name].get(device_mode, [])
	var old_event: InputEvent = list[slot_index] if slot_index >= 0 and slot_index < list.size() else null
	if old_event != null and events_equal(old_event, norm):
		return {"ok": true, "unchanged": true, "label": format_event(norm)}

	var swapped_with := ""
	var replaced_from := ""
	# Deduplicate within the same action first (e.g., primary vs secondary slot)
	for i in range(list.size() - 1, -1, -1):
		if i != slot_index and events_equal(list[i], norm):
			if old_event != null:
				list[i] = old_event.duplicate()
			else:
				list.remove_at(i)
				if i < slot_index:
					slot_index -= 1
			break

	# Handle conflict across all other actions on the same device
	for other_def in ACTION_DEFS:
		var other_id: String = other_def["id"]
		if other_id == action_name:
			continue
		var other_list: Array = action_bindings[other_id].get(device_mode, [])
		for i in range(other_list.size() - 1, -1, -1):
			if events_equal(other_list[i], norm):
				if old_event != null and not _has_event(other_list, old_event):
					other_list[i] = old_event.duplicate()
					swapped_with = get_action_label(other_id)
				else:
					other_list.remove_at(i)
					replaced_from = get_action_label(other_id)

	if slot_index >= 0 and slot_index < list.size():
		list[slot_index] = norm
	else:
		list.append(norm)

	_apply_to_input_map()
	if save:
		save_bindings()
	bindings_changed.emit()
	return {
		"ok": true,
		"label": format_event(norm),
		"swapped_with": swapped_with,
		"replaced_from": replaced_from,
	}

func clear_slot(action_name: String, device_mode: String, slot_index: int, save: bool = true) -> void:
	if not action_bindings.has(action_name):
		return
	var list: Array = action_bindings[action_name].get(device_mode, [])
	if slot_index >= 0 and slot_index < list.size():
		list.remove_at(slot_index)
		_apply_to_input_map()
		if save:
			save_bindings()
		bindings_changed.emit()

func save_bindings(path: String = SAVE_PATH) -> Error:
	var serialized := {}
	for def in ACTION_DEFS:
		var id: String = def["id"]
		var entry: Dictionary = action_bindings.get(id, {"keyboard": [], "gamepad": []})
		var kb_arr: Array = []
		for ev in entry.get("keyboard", []):
			var d := _event_to_dict(ev)
			if not d.is_empty():
				kb_arr.append(d)
		var gp_arr: Array = []
		for ev in entry.get("gamepad", []):
			var d := _event_to_dict(ev)
			if not d.is_empty():
				gp_arr.append(d)
		serialized[id] = {"keyboard": kb_arr, "gamepad": gp_arr}
	var payload := {"version": 1, "bindings": serialized}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(payload, "\t"))
	return OK

func load_bindings(path: String = SAVE_PATH, force: bool = false) -> bool:
	if not force and should_ignore_saved_bindings():
		return false
	if not FileAccess.file_exists(path):
		return false
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return false
	var saved_bindings: Variant = parsed.get("bindings", {})
	if not (saved_bindings is Dictionary):
		return false

	# Start from defaults so missing/newly added actions are auto-completed.
	reset_to_defaults(false)
	for def in ACTION_DEFS:
		var id: String = def["id"]
		if not saved_bindings.has(id):
			continue
		var raw_entry: Variant = saved_bindings[id]
		if not (raw_entry is Dictionary):
			continue
		for dev in ["keyboard", "gamepad"]:
			if not raw_entry.has(dev):
				continue
			var raw_list: Variant = raw_entry[dev]
			if not (raw_list is Array):
				continue
			var loaded_events: Array = []
			for item in raw_list:
				if item is Dictionary:
					var ev := _dict_to_event(item)
					if ev != null and _event_device(ev) == dev and not _has_event(loaded_events, ev):
						loaded_events.append(ev)
			action_bindings[id][dev] = loaded_events
	_apply_to_input_map()
	bindings_changed.emit()
	return true

func format_event(event: InputEvent) -> String:
	if event is InputEventKey:
		var code: int = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		if KEY_LABELS.has(code):
			return KEY_LABELS[code]
		var s := OS.get_keycode_string(code)
		return s if not s.is_empty() else "Key %d" % code
	if event is InputEventMouseButton:
		return MOUSE_LABELS.get(event.button_index, "鼠标%d" % event.button_index)
	if event is InputEventJoypadButton:
		return JOY_BUTTON_LABELS.get(event.button_index, "手柄按键%d" % event.button_index)
	if event is InputEventJoypadMotion:
		var pos: bool = event.axis_value >= 0.0
		match event.axis:
			JOY_AXIS_LEFT_X: return "左摇杆→" if pos else "左摇杆←"
			JOY_AXIS_LEFT_Y: return "左摇杆↓" if pos else "左摇杆↑"
			JOY_AXIS_RIGHT_X: return "右摇杆→" if pos else "右摇杆←"
			JOY_AXIS_RIGHT_Y: return "右摇杆↓" if pos else "右摇杆↑"
			JOY_AXIS_TRIGGER_LEFT: return "LT"
			JOY_AXIS_TRIGGER_RIGHT: return "RT"
		return "摇杆轴%d%s" % [event.axis, "+" if pos else "-"]
	return "未绑定"

func get_action_hint(action_name: String, mode: String = "", primary_only: bool = false) -> String:
	var target_mode := current_device if mode.is_empty() else mode
	if not InputMap.has_action(action_name):
		return "未绑定"
	var labels: Array[String] = []
	for ev in InputMap.action_get_events(action_name):
		if _event_device(ev) != target_mode:
			continue
		var text := format_event(ev)
		if text not in labels:
			labels.append(text)
		if primary_only:
			return labels[0]
	if labels.is_empty():
		return "未绑定"
	return " / ".join(labels)

func get_move_hint(mode: String = "") -> String:
	var target_mode := current_device if mode.is_empty() else mode
	var f := get_action_hint("move_forward", target_mode, true)
	var l := get_action_hint("move_left", target_mode, true)
	var b := get_action_hint("move_back", target_mode, true)
	var r := get_action_hint("move_right", target_mode, true)
	if target_mode == "gamepad":
		if f == "左摇杆↑" and l == "左摇杆←" and b == "左摇杆↓" and r == "左摇杆→":
			return "左摇杆"
	else:
		if f == "W" and l == "A" and b == "S" and r == "D":
			return "WASD"
	return "%s/%s/%s/%s" % [f, l, b, r]

func get_camera_hint(mode: String = "") -> String:
	var target_mode := current_device if mode.is_empty() else mode
	if target_mode == "gamepad":
		var u := get_action_hint("cam_up", target_mode, true)
		var l := get_action_hint("cam_left", target_mode, true)
		var d := get_action_hint("cam_down", target_mode, true)
		var r := get_action_hint("cam_right", target_mode, true)
		if u == "右摇杆↑" and l == "右摇杆←" and d == "右摇杆↓" and r == "右摇杆→":
			return "右摇杆"
		return "%s/%s/%s/%s" % [u, l, d, r]
	return "右键"

func get_style_hint(mode: String = "") -> String:
	var target_mode := current_device if mode.is_empty() else mode
	return "%s / %s" % [get_action_hint("style_unarmed", target_mode, true), get_action_hint("style_staff", target_mode, true)]
