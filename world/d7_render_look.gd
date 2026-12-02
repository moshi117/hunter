extends RefCounted

const StreetLeaves := preload("res://world/d7_street_leaves.gdshader")

const STREET := {
	"day": {
		"ambient": Color("b5cdee"), "ambient_energy": 0.43, "sky": 0.25,
		"sun": Color("fff0de"), "sun_energy": 1.57, "sun_angle": Vector3(-42.0, -126.0, 0.0),
		"fog": Color("a7c3da"), "fog_density": 0.00145,
	},
	"evening": {
		"ambient": Color("9fbada"), "ambient_energy": 0.40, "sky": 0.25,
		"sun": Color("ffca9c"), "sun_energy": 1.53, "sun_angle": Vector3(-18.0, -109.0, 0.0),
		"fog": Color("bfa8ba"), "fog_density": 0.00190,
	},
	"night": {
		"ambient": Color("7b91b1"), "ambient_energy": 0.16, "sky": 0.10,
		"sun": Color("b9cceb"), "sun_energy": 0.33, "sun_angle": Vector3(-35.0, -48.0, 0.0),
		"fog": Color("25334e"), "fog_density": 0.00210,
	},
}
const CAFE := {
	"day": {
		"ambient": Color("bbcbd9"), "ambient_energy": 0.34,
		"sun": Color("fff1d9"), "sun_energy": 1.22, "sun_angle": Vector3(-32.0, 67.0, 0.0),
		"window": Color("e4f2fb"), "window_energy": 0.62, "lamp_energy": 0.59, "exposure": 0.95,
	},
	"evening": {
		"ambient": Color("a9b4d2"), "ambient_energy": 0.38,
		"sun": Color("ffcd9c"), "sun_energy": 1.13, "sun_angle": Vector3(-22.0, 69.0, 0.0),
		"window": Color("f8dfce"), "window_energy": 0.52, "lamp_energy": 0.87, "exposure": 0.98,
	},
	"night": {
		"ambient": Color("a1acc7"), "ambient_energy": 0.33,
		"sun": Color("99b7e4"), "sun_energy": 0.48, "sun_angle": Vector3(-34.0, 69.0, 0.0),
		"window": Color("7591b6"), "window_energy": 0.32, "lamp_energy": 1.13, "exposure": 1.05,
	},
}

# 站台棚口低饱和暖光，餐厅门头用更暖的局部灯，帮助夜间看清入口。
const STREET_FIXTURES := {
	7: {
		"StationEntranceLamp": {"position": Vector3(7.02, 2.56, -17.92), "color": Color("ffe5bc"), "radius": 5.8},
		"CafeEntranceLamp": {"position": Vector3(-10.75, 2.73, -2.85), "color": Color("ffd39f"), "radius": 4.6},
		"BookstoreEntranceLamp": {"position": Vector3(10.19, 2.34, 16.54), "color": Color("ffcf96"), "radius": 2.8},
	},
	15: {
		"WestArcadeLamp": {"position": Vector3(-41.6, 2.85, -11.4), "color": Color("ffc292"), "radius": 9.0, "gain": 1.6},
		"EastArcadeLamp": {"position": Vector3(41.6, 2.85, -14.0), "color": Color("ffd7ae"), "radius": 8.5},
		"WestPlazaLamp": {"position": Vector3(-11.6, 3.9, 18), "color": Color("ffce99"), "radius": 11.0},
		"EastPlazaLamp": {"position": Vector3(11.6, 3.9, 18), "color": Color("ffdbb0"), "radius": 11.0},
		"SouthWestLamp": {"position": Vector3(-11.6, 3.9, 34), "color": Color("ffd3ae"), "radius": 11.0},
		"SouthEastLamp": {"position": Vector3(11.6, 3.9, 34), "color": Color("ffe1c5"), "radius": 11.0},
		"AlleyNeon": {"position": Vector3(-38.3, 3.32, 7.1), "color": Color("fa8dcc"), "radius": 7.8, "gain": 1.45},
		"AlleyCrossingLamp": {"position": Vector3(-36.2, 3.81, 12.25), "color": Color("ffc994"), "radius": 10.5, "gain": 1.65},
		"AlleyNorthLamp": {"position": Vector3(-37.85, 3.81, -7.55), "color": Color("a9e9fa"), "radius": 9.6},
	},
	18: {
		"WestLabCanopy": {"position": Vector3(-41, 2.55, -55.8), "color": Color("fff0d6"), "radius": 8.9, "gain": 1.4},
		"EastLabCanopy": {"position": Vector3(41, 2.55, -55.8), "color": Color("fff0d6"), "radius": 8.9, "gain": 1.4},
		"WestLabWalk": {"position": Vector3(-48.3, 3.65, -50), "color": Color("eff8ff"), "radius": 9.0},
		"EastLabWalk": {"position": Vector3(48.3, 3.65, -50), "color": Color("eff8ff"), "radius": 9.0},
		"WestBridgeWalk": {"position": Vector3(-48.3, 3.65, -39), "color": Color("e4f4ff"), "radius": 9.0},
		"EastBridgeWalk": {"position": Vector3(48.3, 3.65, -39), "color": Color("e4f4ff"), "radius": 9.0},
		"WestPromenadeLamp": {"position": Vector3(-18.6, 3.75, 59), "color": Color("f4eddb"), "radius": 10.0},
		"EastPromenadeLamp": {"position": Vector3(18.6, 3.75, 59), "color": Color("f4eddb"), "radius": 10.0},
	},
	11: {
		"DepotWestLamp": {"position": Vector3(41, 3.7, -26.1), "color": Color("ffd196"), "radius": 11.0, "gain": 1.8},
		"DepotEastLamp": {"position": Vector3(51, 3.7, -26.1), "color": Color("d5ebff"), "radius": 11.0, "gain": 1.8},
		"PlatformWestLamp": {"position": Vector3(-4, 3.6, 38.4), "color": Color("ffe2ad"), "radius": 10.5, "gain": 1.8},
		"PlatformEastLamp": {"position": Vector3(4, 3.6, 38.4), "color": Color("d8edf9"), "radius": 10.5, "gain": 1.5},
		"DispatchLaneLamp": {"position": Vector3(28.5, 3.6, -56.6), "color": Color("ffd293"), "radius": 9.5, "gain": 2.1},
		"DispatchWindowFill": {"position": Vector3(24.9, 2.23, -52.8), "color": Color("ffdfb2"), "radius": 5.6, "gain": 1.1},
		"CargoLaneLamp": {"position": Vector3(17.5, 3.65, -61.6), "color": Color("c6e7ff"), "radius": 11.0, "gain": 1.9},
		"OuterBerthLamp": {"position": Vector3(-59, 6.20, -105.8), "color": Color("ffd093"), "radius": 13.0, "gain": 1.7},
		"MooringLamp": {"position": Vector3(6, 3.7, -98.6), "color": Color("d8ecff"), "radius": 10.5, "gain": 1.6},
	},
}
const FIXTURE_ENERGY := {"day": 0.0, "evening": 0.68, "night": 1.30}

static func enabled() -> bool:
	return "--render-baseline" not in OS.get_cmdline_user_args()

static func apply_street(environment: Environment, sun: DirectionalLight3D, slot: String, district_id: int = 7) -> void:
	if not enabled() or environment == null or not is_instance_valid(sun):
		return
	var profile: Dictionary = STREET.get(slot, STREET["day"])
	if district_id != 7 and slot == "night":
		profile = profile.merged({"ambient_energy": 0.24, "sun_energy": 0.49}, true)
	_apply_palette(environment, sun, profile)
	# 保留天空和天气系统的控制权，只替换天气混合之前的色彩基准。
	environment.ambient_light_sky_contribution = profile["sky"]
	environment.fog_enabled = true
	environment.fog_light_color = profile["fog"]
	environment.fog_density = profile["fog_density"]
	environment.fog_sky_affect = 0.0
	environment.volumetric_fog_emission_energy = 0.06

static func apply_street_fixtures(world: Node3D, slot: String, district_id: int = 7) -> void:
	if not enabled():
		return
	var energy: float = FIXTURE_ENERGY.get(slot, 0.0)
	var fixtures: Dictionary = STREET_FIXTURES.get(district_id, {})
	for fixture_id: String in fixtures:
		var spec: Dictionary = fixtures[fixture_id]
		var light := world.get_node_or_null(fixture_id) as OmniLight3D
		if light == null:
			light = OmniLight3D.new()
			light.name = fixture_id
			light.position = spec["position"]
			light.light_color = spec["color"]
			light.omni_range = spec["radius"]
			light.omni_attenuation = 1.45
			light.shadow_enabled = false
			# 港区与商业街只为镜头附近的灯池保留实时光照。
			light.distance_fade_enabled = true
			light.distance_fade_begin = 45.0
			light.distance_fade_length = 15.0
			world.add_child(light)
		light.light_energy = energy * float(spec.get("gain", 1.0))
		light.visible = energy > 0.0

static func style_tree_canopy(root: Node3D, variant: String = "emerald") -> void:
	var foliage := root.find_child("StreetTreeFoliage", true, false) as MeshInstance3D
	if foliage == null:
		return
	var leaves := ShaderMaterial.new()
	leaves.shader = StreetLeaves
	match variant:
		"sakura":
			leaves.set_shader_parameter(&"tinted_canopy", true)
			leaves.set_shader_parameter(&"shade_leaf", Color("885977"))
			leaves.set_shader_parameter(&"sun_leaf", Color("f5bfcb"))
		"autumn":
			leaves.set_shader_parameter(&"tinted_canopy", true)
			leaves.set_shader_parameter(&"shade_leaf", Color("805437"))
			leaves.set_shader_parameter(&"sun_leaf", Color("e8b363"))
	foliage.material_override = leaves
	foliage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	foliage.add_to_group("district_weather_foliage")

static func apply_cafe(environment: Environment, sun: DirectionalLight3D, slot: String) -> Dictionary:
	if not enabled():
		return {}
	var profile: Dictionary = CAFE.get(slot, CAFE["day"])
	if environment != null and is_instance_valid(sun):
		_apply_palette(environment, sun, profile)
		environment.ambient_light_sky_contribution = 0.0
		environment.volumetric_fog_enabled = false
	return profile

static func _apply_palette(environment: Environment, sun: DirectionalLight3D, profile: Dictionary) -> void:
	# 低一点的漫射底光保留体积感，也让白墙和白大褂能在同一镜头里区分。
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = profile["ambient"]
	environment.ambient_light_energy = profile["ambient_energy"]
	if profile.has("exposure"):
		environment.tonemap_exposure = profile["exposure"]
	environment.tonemap_white = 3.70
	environment.adjustment_enabled = true
	environment.adjustment_saturation = 1.01
	environment.adjustment_contrast = 1.08
	environment.ssao_radius = 0.82
	environment.ssao_intensity = 0.92
	environment.ssao_power = 1.14
	environment.glow_bloom = 0.032
	environment.glow_intensity = 0.27
	environment.glow_hdr_threshold = 1.30
	sun.light_color = profile["sun"]
	sun.light_energy = profile["sun_energy"]
	sun.rotation_degrees = profile["sun_angle"]
	sun.light_angular_distance = 0.86
