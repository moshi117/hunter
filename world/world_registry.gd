extends RefCounted

const CATALOG_PATH := "res://data/world/districts.json"

static var _cache: Dictionary = {}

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

static func apply_time_atmosphere(world_env: WorldEnvironment, sun: DirectionalLight3D, time_id: String, cc0_script: GDScript) -> void:
	if not is_instance_valid(world_env) or world_env.environment == null:
		return
	var env := world_env.environment
	if env.sky == null:
		env.sky = Sky.new()
		env.sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	var scenic_kit: GDScript = load("res://world/scenic_kit.gd")
	if scenic_kit != null:
		scenic_kit.sync_time_of_day(time_id)
	match time_id:
		"evening":
			env.sky.sky_material = cc0_script.make_sky_material("evening", 0.98)
			env.ambient_light_color = Color("f2bfa0")
			env.ambient_light_energy = 0.58
			env.fog_light_color = Color("df9d7c")
			env.fog_density = 0.0018
			env.fog_sky_affect = 0.08
			if is_instance_valid(sun):
				sun.rotation_degrees = Vector3(-20.0, -118.0, 0.0)
				sun.light_color = Color("ffc88c")
				sun.light_energy = 1.72
		"night":
			env.sky.sky_material = cc0_script.make_sky_material("night", 0.60)
			env.ambient_light_color = Color("86a8cc")
			env.ambient_light_energy = 0.56
			env.fog_light_color = Color("17283b")
			env.fog_density = 0.0028
			env.fog_sky_affect = 0.18
			if is_instance_valid(sun):
				sun.rotation_degrees = Vector3(-42.0, -48.0, 0.0)
				sun.light_color = Color("c8e0ff")
				sun.light_energy = 1.18
		_:
			env.sky.sky_material = cc0_script.make_sky_material("day", 1.06)
			env.ambient_light_color = Color("b5d7fc")
			env.ambient_light_energy = 0.56
			env.fog_light_color = Color("b7d4e6")
			env.fog_density = 0.0014
			env.fog_sky_affect = 0.0
			if is_instance_valid(sun):
				sun.rotation_degrees = Vector3(-38.0, -133.0, 0.0)
				sun.light_color = Color("ffefd4")
				sun.light_energy = 1.76
