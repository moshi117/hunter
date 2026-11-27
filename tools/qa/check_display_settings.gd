extends SceneTree

const DisplaySettings = preload("res://display_settings.gd")

var ds: Node
var original_settings: PackedByteArray
var had_settings := false
var settings_backed_up := false

func _initialize() -> void:
	call_deferred("exercise")

func expect(ok: bool, detail: String) -> bool:
	if not ok:
		printerr("DISPLAY_SETTINGS_CHECK_FAILED: " + detail)
		cleanup()
		quit(1)
	return ok

func cleanup() -> void:
	Engine.max_fps = 0
	if is_instance_valid(get_root()):
		get_root().scaling_3d_scale = 1.0
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	if is_instance_valid(ds):
		ds.apply_dict({})
		ds.runtime_applied = false
	if settings_backed_up:
		if had_settings:
			var file := FileAccess.open(DisplaySettings.SAVE_PATH, FileAccess.WRITE)
			file.store_buffer(original_settings)
		elif FileAccess.file_exists(DisplaySettings.SAVE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(DisplaySettings.SAVE_PATH))

func wait_frames(n: int = 2) -> void:
	for i in range(n):
		await process_frame

func exercise() -> void:
	var session := get_root().get_node_or_null("GameSession")
	if not expect(is_instance_valid(session) and is_instance_valid(session.display_settings), "GameSession attaches display_settings on startup"):
		return
	ds = session.display_settings

	# Ensure clean slate before tests.
	var save_abs := ProjectSettings.globalize_path(DisplaySettings.SAVE_PATH)
	had_settings = FileAccess.file_exists(DisplaySettings.SAVE_PATH)
	if had_settings:
		original_settings = FileAccess.get_file_as_bytes(DisplaySettings.SAVE_PATH)
		DirAccess.remove_absolute(save_abs)
	settings_backed_up = true

	# 1. Verify CLI override suppression for benchmark/QA flags.
	if not expect(ds.startup_override_skipped, "--script suppresses startup display override"):
		return
	for flag in ["--act-benchmark", "--benchmark", "--district-benchmark", "--smoke", "--act-check", "--script", "--script=res://foo.gd"]:
		if not expect(DisplaySettings.args_skip_display_override(PackedStringArray([flag])), "CLI flag %s suppresses display override" % flag):
			return
	if not expect(not DisplaySettings.args_skip_display_override(PackedStringArray(["--fullscreen"])), "normal flags allow startup display apply"):
		return

	# 2. Exercise all VSync modes, FPS limits, 3D render scales, and fullscreen toggles.
	var is_headless := DisplayServer.get_name() == "headless"
	for mode in [0, 1, 2]:
		ds.set_vsync_mode(mode)
		if not expect(ds.vsync_mode == mode, "vsync_mode=%d updated" % mode):
			return
		if not is_headless and not expect(DisplayServer.window_get_vsync_mode() == mode, "DisplayServer vsync_mode=%d applied" % mode):
			return

	for fps in [0, 60, 120, 144, 240]:
		ds.set_fps_limit(fps)
		if not expect(ds.fps_limit == fps and Engine.max_fps == fps, "fps_limit=%d applied to Engine.max_fps" % fps):
			return

	for scale_val in [0.75, 0.85, 1.0, 1.25]:
		ds.set_render_scale(scale_val)
		if not expect(is_equal_approx(ds.render_scale, scale_val) and is_equal_approx(get_root().scaling_3d_scale, scale_val), "render_scale=%.2f applied to root viewport" % scale_val):
			return

	ds.set_fullscreen(true)
	if not expect(ds.fullscreen == true, "fullscreen=true recorded"):
		return
	if not is_headless and not expect(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN, "DisplayServer entered fullscreen"):
		return
	session.toggle_fullscreen()
	if not expect(ds.fullscreen == false, "GameSession.toggle_fullscreen syncs fullscreen=false"):
		return
	if not is_headless and not expect(DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED, "DisplayServer returned to windowed"):
		return

	# 3. Verify root viewport 3D scaling integration in district.tscn.
	change_scene_to_file("res://district.tscn")
	await scene_changed
	var dist_scene := current_scene
	if not expect(is_instance_valid(dist_scene), "district.tscn loads cleanly"):
		return
	ds.set_render_scale(0.75)
	if not expect(is_equal_approx(get_root().scaling_3d_scale, 0.75), "district.tscn scaling_3d_scale updates live to 0.75"):
		return
	ds.set_render_scale(1.25)
	if not expect(is_equal_approx(get_root().scaling_3d_scale, 1.25), "district.tscn scaling_3d_scale updates live to 1.25"):
		return
	ds.set_render_scale(0.85)
	change_scene_to_file("res://district.tscn")
	await scene_changed
	if not expect(is_equal_approx(get_root().scaling_3d_scale, 0.85), "reloaded district.tscn preserves active 0.85 scale"):
		return

	# 4. Verify JSON persistence, reload, and invalid value sanitization.
	ds.set_vsync_mode(2)
	ds.set_fps_limit(144)
	ds.set_render_scale(0.85)
	ds.set_fullscreen(true)
	if not expect(FileAccess.file_exists(DisplaySettings.SAVE_PATH), "user://display_settings.json created"):
		return
	var raw_json := FileAccess.get_file_as_string(DisplaySettings.SAVE_PATH)
	var parsed: Variant = JSON.parse_string(raw_json)
	if not expect(parsed is Dictionary and int(parsed.get("vsync_mode", -1)) == 2 and int(parsed.get("fps_limit", -1)) == 144 and is_equal_approx(float(parsed.get("render_scale", 0.0)), 0.85) and bool(parsed.get("fullscreen", false)) == true, "JSON file stores exact values"):
		return

	ds.vsync_mode = 0
	ds.fps_limit = 60
	ds.render_scale = 1.0
	ds.fullscreen = false
	if not expect(ds.load_settings(), "load_settings reads user://display_settings.json"):
		return
	ds.apply_settings()
	if not expect(ds.vsync_mode == 2 and ds.fps_limit == 144 and Engine.max_fps == 144 and is_equal_approx(ds.render_scale, 0.85) and is_equal_approx(get_root().scaling_3d_scale, 0.85) and ds.fullscreen == true, "reloaded JSON restores all settings and applies them"):
		return

	ds.apply_dict({"vsync_mode": 99, "fps_limit": 77, "render_scale": 9.9, "fullscreen": false})
	if not expect(ds.vsync_mode == 1 and ds.fps_limit == 0 and is_equal_approx(ds.render_scale, 1.0) and ds.fullscreen == false, "invalid settings sanitize to safe defaults"):
		return

	# 5. Verify Shell main menu UI integration & streamlined system settings modal.
	change_scene_to_file("res://shell.tscn")
	await scene_changed
	await wait_frames(2)
	var shell: Node = current_scene
	var has_primary_focus: bool = (is_instance_valid(shell.continue_button) and shell.continue_button.has_focus()) or (is_instance_valid(shell.chapter_button) and shell.chapter_button.has_focus())
	if not expect(has_primary_focus and is_instance_valid(shell.system_menu_btn), "shell.gd focuses primary start/continue button and exposes system_menu_btn"):
		return
	shell.system_menu_btn.pressed.emit()
	await wait_frames(2)
	if not expect(is_instance_valid(shell.system_layer) and is_instance_valid(shell.settings_button) and shell.settings_button.text == "画面设置", "shell.gd system settings opens and exposes 画面设置 button"):
		return
	var shell_btn: Button = shell.settings_button
	shell_btn.pressed.emit()
	await wait_frames(2)
	if not expect(is_instance_valid(shell.settings_panel), "clicking 画面设置 in shell opens DisplaySettingsPanel"):
		return
	var panel: Control = shell.settings_panel
	panel.vsync_buttons[0].pressed.emit()
	panel.fps_buttons[120].pressed.emit()
	panel.scale_buttons[0.75].pressed.emit()
	panel.screen_buttons[false].pressed.emit()
	panel.quality_buttons[2].pressed.emit()
	if not expect(ds.quality_tier == 2, "quality tier switches from the display panel"):
		return
	if not expect(ds.vsync_mode == 0 and ds.fps_limit == 120 and Engine.max_fps == 120 and is_equal_approx(ds.render_scale, 0.75) and is_equal_approx(get_root().scaling_3d_scale, 0.75) and ds.fullscreen == false, "panel buttons update and apply settings immediately"):
		return
	panel.page_button.pressed.emit()
	panel.sliders["Master"].value = 62
	panel.sliders["Music"].value = 0
	panel.sliders["SFX"].value = 43
	if not expect(panel.audio_page.visible and is_equal_approx(ds.audio_levels["Master"], 0.62) and ds.audio_levels["Music"] == 0.0 and is_equal_approx(ds.audio_levels["SFX"], 0.43), "audio sliders immediately update all three mix levels"):
		return
	panel.back_button.pressed.emit()
	await wait_frames(2)
	if not expect(not is_instance_valid(shell.settings_panel) and shell.settings_button.has_focus(), "closing shell settings panel restores focus"):
		return
	shell.close_system_settings()
	await wait_frames(2)
	if not expect(not is_instance_valid(shell.system_layer) and shell.system_menu_btn.has_focus(), "closing system settings restores focus to system_menu_btn"):
		return
	ds.apply_dict({})
	if not expect(ds.load_settings() and ds.quality_tier == 2 and is_equal_approx(ds.audio_levels["Master"], 0.62) and ds.audio_levels["Music"] == 0.0 and is_equal_approx(ds.audio_levels["SFX"], 0.43), "quality and audio settings persist, including mute"):
		return
	ds.apply_dict({"audio_levels": {"Master": 1.5, "Music": -0.4, "SFX": "broken"}})
	if not expect(ds.audio_levels["Master"] == 1.0 and ds.audio_levels["Music"] == 0.0 and ds.audio_levels["SFX"] == DisplaySettings.AUDIO_DEFAULTS["SFX"], "audio values are clamped and invalid values use defaults"):
		return

	# 6. Verify ACT HUD pause modal UI integration.
	change_scene_to_file("res://act/arena.tscn")
	await scene_changed
	await wait_frames(2)
	var arena := current_scene
	arena.toggle_pause()
	await wait_frames(2)
	if not expect(arena.halted and is_instance_valid(arena.hud.modal), "arena pause opens modal"):
		return
	arena.hud.open_display_settings()
	await wait_frames(2)
	if not expect(is_instance_valid(arena.hud.settings_panel), "HUD pause modal opens DisplaySettingsPanel"):
		return
	arena.hud.settings_panel.fps_buttons[240].pressed.emit()
	arena.hud.settings_panel.scale_buttons[1.25].pressed.emit()
	if not expect(ds.fps_limit == 240 and Engine.max_fps == 240 and is_equal_approx(get_root().scaling_3d_scale, 1.25), "HUD settings panel updates FPS and 3D render scale"):
		return
	arena.hud.close_settings()
	await wait_frames(2)
	if not expect(not is_instance_valid(arena.hud.settings_panel) and is_instance_valid(arena.hud.modal), "closing HUD settings returns to pause modal"):
		return
	arena.toggle_pause()
	await wait_frames(2)
	if not expect(not arena.halted and not is_instance_valid(arena.hud.modal), "resuming combat closes pause modal"):
		return

	cleanup()
	if not expect(FileAccess.file_exists(DisplaySettings.SAVE_PATH) == had_settings and (not had_settings or FileAccess.get_file_as_bytes(DisplaySettings.SAVE_PATH) == original_settings), "original display and audio settings restored"):
		return
	print("DISPLAY_SETTINGS_CHECK_OK: vsync, FPS, rendering scale, fullscreen, audio slider persistence and mute, shell & HUD UI")
	quit()
