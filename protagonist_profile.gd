extends RefCounted

const LEGACY_ID := "kuse_ritsu"
const FIREFLY_ID := "firefly"
const SAM_ID := "sam"
const FIREFLY_NAME := "流萤"
const SAM_NAME := "萨姆"
const PUBLIC_ROLE := "常盘台中学正式理科教师"
const LOCAL_DIRECTORY := "local_appearance/firefly/protagonist"
const MODEL_FILE := "firefly.glb"
const MOTION_FILE := "firefly_motion.glb"
const PORTRAIT_FILE := "firefly_research.png"
const PORTRAIT_FALLBACK := "firefly_neutral.png"
const PORTRAIT_VARIANTS := {
	"smile": "firefly_smile.png", "think": "firefly_think.png", "shy": "firefly_shy.png",
	"alert": "firefly_alert.png", "combat": "firefly_combat.png",
	"sam_alert": "sam_alert.png", "sam_combat": "sam_combat.png",
}

static var _portraits: Dictionary = {}

static func _base_path() -> String:
	return ProjectSettings.globalize_path("res://") if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()

static func asset_path(file: String) -> String:
	return _base_path().path_join(LOCAL_DIRECTORY).path_join(file)

static func model_path() -> String:
	return asset_path(MODEL_FILE)

static func uses_firefly() -> bool:
	return "--render-baseline" not in OS.get_cmdline_user_args() and FileAccess.file_exists(model_path())

static func display_name() -> String:
	return FIREFLY_NAME

static func is_player(speaker: String, character_id: String = "") -> bool:
	return character_id in [LEGACY_ID, FIREFLY_ID, SAM_ID] or (
		character_id.is_empty() and speaker in [FIREFLY_NAME, "流萤老师", SAM_NAME])

static func portrait(emotion: String = "neutral") -> Texture2D:
	var variant: String = PORTRAIT_VARIANTS.get(_portrait_emotion(emotion), "")
	if not variant.is_empty():
		var texture := _load_portrait(asset_path(variant))
		if texture != null:
			return texture
	var research := _load_portrait(asset_path(PORTRAIT_FILE))
	return research if research != null else _load_portrait(asset_path(PORTRAIT_FALLBACK))

static func warehouse_portrait() -> Texture2D:
	return _load_portrait(_base_path().path_join("local_appearance/warehouse/sam_neutral.png"))

static func armored_emotion(emotion: String) -> String:
	return "sam_combat" if emotion in ["combat", "sam_combat"] else "sam_alert"

static func _portrait_emotion(emotion: String) -> String:
	match emotion:
		"laugh", "smug": return "smile"
		"surprise": return "think"
		"sweat": return "shy"
		"angry", "serious": return "alert"
	return emotion

static func _load_portrait(path: String) -> Texture2D:
	if not _portraits.has(path):
		if FileAccess.file_exists(path):
			var image := Image.load_from_file(path)
			if image != null and not image.is_empty():
				_portraits[path] = ImageTexture.create_from_image(image)
	return _portraits.get(path)
