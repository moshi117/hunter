extends RefCounted

const LEGACY_ID := "kuse_ritsu"
const FIREFLY_NAME := "流萤"
const LEGACY_NAME := "久世律"
const LOCAL_DIRECTORY := "local_appearance/firefly/protagonist"
const MODEL_FILE := "firefly.glb"
const MOTION_FILE := "firefly_motion.glb"
const PORTRAIT_FILE := "firefly_research.png"
const PORTRAIT_FALLBACK := "firefly_neutral.png"

static var _portraits: Dictionary = {}

static func asset_path(file: String) -> String:
	var base := ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	return base.path_join(LOCAL_DIRECTORY).path_join(file)

static func model_path() -> String:
	return asset_path(MODEL_FILE)

static func uses_firefly() -> bool:
	return "--render-baseline" not in OS.get_cmdline_user_args() and FileAccess.file_exists(model_path())

static func display_name() -> String:
	return FIREFLY_NAME if uses_firefly() else LEGACY_NAME

static func is_player(speaker: String, character_id: String = "") -> bool:
	return character_id in [LEGACY_ID, "firefly"] or (
		character_id.is_empty() and (speaker.contains("久世") or speaker.begins_with(FIREFLY_NAME)))

static func portrait() -> Texture2D:
	if not uses_firefly():
		return null
	var research := _load_portrait(PORTRAIT_FILE)
	return research if research != null else _load_portrait(PORTRAIT_FALLBACK)

static func _load_portrait(filename: String) -> Texture2D:
	if not _portraits.has(filename):
		var path := asset_path(filename)
		if FileAccess.file_exists(path):
			var image := Image.load_from_file(path)
			if image != null and not image.is_empty():
				_portraits[filename] = ImageTexture.create_from_image(image)
	return _portraits.get(filename)

static func text(value: String) -> String:
	if not value.contains("久世") or not uses_firefly():
		return value
	# 保留存档、对白角色和关系网的内部 ID，旧文本在读取时跟随本机主角。
	return value.replace("久世律", FIREFLY_NAME).replace("久世先生", "流萤小姐").replace(
		"久世君", FIREFLY_NAME).replace("久世", FIREFLY_NAME)
