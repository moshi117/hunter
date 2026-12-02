extends RefCounted

const CATALOG_PATH := "res://data/world/districts.json"
const WEATHER_IDS := ["clear", "cloudy", "rain", "sakura_breeze"]
const WEATHER_NAMES := {"clear": "晴朗微风", "cloudy": "薄云", "rain": "学园细雨", "sakura_breeze": "花吹雪"}
const WEATHER_LEVELS := {
	"clear": Vector3(0.0, 0.0, 0.16),
	"cloudy": Vector3(0.55, 0.0, 0.0),
	"rain": Vector3(1.0, 1.0, 0.0),
	"sakura_breeze": Vector3(0.10, 0.0, 1.0),
}

static func weather_name(weather_id: String) -> String:
	return WEATHER_NAMES.get(weather_id, WEATHER_NAMES["clear"])

static func sanitize_weather_selection(raw: Variant) -> Dictionary:
	var selections := {}
	if raw is Dictionary:
		for district in raw:
			var code := str(district)
			var id := str(raw[district])
			if code.is_valid_int() and int(code) >= 1 and int(code) <= 23 and id in WEATHER_IDS:
				selections[str(int(code))] = id
	return selections

const DESKTOP_QUALITY := 1
static var _cache: Dictionary = {}
static var quality_tier := DESKTOP_QUALITY

static func set_quality_tier(tier: int) -> void:
	quality_tier = tier
	var extreme := tier == 2
	var ao_quality := [RenderingServer.ENV_SSAO_QUALITY_LOW, RenderingServer.ENV_SSAO_QUALITY_MEDIUM, RenderingServer.ENV_SSAO_QUALITY_HIGH]
	var il_quality := [RenderingServer.ENV_SSIL_QUALITY_LOW, RenderingServer.ENV_SSIL_QUALITY_MEDIUM, RenderingServer.ENV_SSIL_QUALITY_HIGH]
	RenderingServer.environment_set_ssao_quality(ao_quality[tier], not extreme, 0.5, 2, 38.0, 95.0)
	RenderingServer.environment_set_ssil_quality(il_quality[tier], not extreme, 0.5, 2, 35.0, 85.0)
	RenderingServer.environment_set_ssr_half_size(not extreme)
	RenderingServer.environment_set_volumetric_fog_volume_size([64, 96, 128][tier], [48, 64, 96][tier])

static func _load_catalog() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	if FileAccess.file_exists(CATALOG_PATH):
		var raw := FileAccess.get_file_as_string(CATALOG_PATH)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			_cache = parsed
	if _cache.is_empty():
		_cache = {"districts": [], "time_slots": []}
	return _cache

static func get_all_districts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _load_catalog().get("districts", []):
		if item is Dictionary:
			out.append(item)
	return out

static func get_playable_districts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in get_all_districts():
		if bool(d.get("playable", false)):
			out.append(d)
	return out

static func get_district(district_id: int) -> Dictionary:
	for d in get_all_districts():
		if int(d.get("id", -1)) == district_id:
			return d
	return {}

static func get_time_slots() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in _load_catalog().get("time_slots", []):
		if item is Dictionary:
			out.append(item)
	return out

static func get_time_label(time_id: String) -> String:
	for t in get_time_slots():
		if str(t.get("id", "")) == time_id:
			return "%s %s" % [str(t.get("label", "")), str(t.get("clock", ""))]
	return "晴朗正午 13:30"

static func apply_sun_quality(sun: DirectionalLight3D) -> void:
	if not is_instance_valid(sun):
		return
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality_tier == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = [52.0, 66.0, 78.0][quality_tier]

static func apply_realtime_quality(env: Environment, time_id: String = "day") -> void:
	if env == null:
		return
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	env.tonemap_white = 4.2
	env.ssao_enabled = true
	env.ssao_radius = 1.25
	env.ssao_intensity = 1.30
	env.ssao_power = 1.45
	env.ssil_enabled = quality_tier >= 1
	env.ssil_radius = 3.8
	env.ssil_intensity = [0.38, 0.48, 0.55][quality_tier]
	env.ssr_enabled = quality_tier >= 1
	env.ssr_max_steps = [14, 22, 40][quality_tier]
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.glow_enabled = true
	env.glow_bloom = 0.08
	env.glow_intensity = 0.34
	env.glow_hdr_threshold = 1.05
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0022 if time_id == "night" else (0.0018 if time_id == "evening" else 0.0012)
	env.volumetric_fog_albedo = Color("365773") if time_id == "night" else (Color("f5b994") if time_id == "evening" else Color("cce4f5"))
	env.volumetric_fog_emission = Color("0c1c2c") if time_id == "night" else (Color("30180c") if time_id == "evening" else Color("142230"))
	env.volumetric_fog_emission_energy = 0.18
	env.volumetric_fog_length = [54.0, 74.0, 110.0][quality_tier]
	env.volumetric_fog_anisotropy = 0.62
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05

static func apply_time_atmosphere(world_env: WorldEnvironment, sun: DirectionalLight3D, time_id: String, cc0_script: GDScript) -> void:
	if not is_instance_valid(world_env) or world_env.environment == null:
		return
	var env := world_env.environment
	if env.sky == null:
		env.sky = Sky.new()
		env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	apply_realtime_quality(env, time_id)
	var scenic_kit: GDScript = load("res://world/scenic_kit.gd")
	if scenic_kit != null:
		scenic_kit.sync_time_of_day(time_id)
	apply_sun_quality(sun)
	match time_id:
		"evening":
			env.sky.sky_material = cc0_script.make_sky_material("evening", 1.02)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.72
			env.ambient_light_color = Color("f2bfa0")
			env.ambient_light_energy = 0.62
			env.fog_enabled = true
			env.fog_light_color = Color("df9d7c")
			env.fog_density = 0.0014
			env.fog_sky_affect = 0.08
			if is_instance_valid(sun):
				sun.rotation_degrees = Vector3(-18.0, -118.0, 0.0)
				sun.light_color = Color("ffc88c")
				sun.light_energy = 1.78
		"night":
			env.sky.sky_material = cc0_script.make_sky_material("night", 0.68)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.55
			env.ambient_light_color = Color("86a8cc")
			env.ambient_light_energy = 0.58
			env.fog_enabled = true
			env.fog_light_color = Color("17283b")
			env.fog_density = 0.0022
			env.fog_sky_affect = 0.16
			if is_instance_valid(sun):
				sun.rotation_degrees = Vector3(-40.0, -48.0, 0.0)
				sun.light_color = Color("c8e0ff")
				sun.light_energy = 1.22
		_:
			env.sky.sky_material = cc0_script.make_sky_material("day", 1.08)
			env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			env.ambient_light_sky_contribution = 0.76
			env.ambient_light_color = Color("b5d7fc")
			env.ambient_light_energy = 0.62
			env.fog_enabled = true
			env.fog_light_color = Color("b7d4e6")
			env.fog_density = 0.0011
			env.fog_sky_affect = 0.0
			if is_instance_valid(sun):
				sun.rotation_degrees = Vector3(-36.0, -133.0, 0.0)
				sun.light_color = Color("ffefd4")
				sun.light_energy = 1.82
