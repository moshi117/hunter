extends Node3D

const Registry := preload("res://world/world_registry.gd")
const SkyShader := preload("res://world/weather_sky.gdshader")
const PETAL := preload("res://art/textures/anime_sakura_petal_sprite.png")
const AUTO_SECONDS := 240.0
const FADE_SECONDS := 0.85
const ROAD_TEXTURES := ["anime_road_asphalt.png", "asphalt_diff.jpg", "street_pavement_clean.png", "warehouse_floor_concrete.png", "paver_base.png", "asphalt_base.png"]

signal changed(weather_id: String)

var current := "clear"
var manual := false
var seconds_left := AUTO_SECONDS
var environment: Environment
var sun: DirectionalLight3D
var rain: GPUParticles3D
var petals: GPUParticles3D
var _levels := Vector3.ZERO
var _transition: Tween
var _default_look: Dictionary = {}
var _sky_variants: Dictionary = {}
var _road_materials: Dictionary = {}
var _foliage_materials: Array[ShaderMaterial] = []
var _scenic_petals: Array[GPUParticles3D] = []
var _headless := false

func configure(world_env: WorldEnvironment, directional_light: DirectionalLight3D) -> void:
	environment = world_env.environment
	sun = directional_light
	_headless = DisplayServer.get_name() == "headless"
	capture_atmosphere()
	if not _headless:
		rain = _build_particles(true)
		petals = _build_particles(false)
		refresh_budget()

func capture_atmosphere() -> void:
	if is_instance_valid(_transition):
		_transition.kill()
	_default_look = {
		"sky": environment.sky.sky_material if environment.sky != null else null,
		"exposure": environment.tonemap_exposure,
		"ambient_color": environment.ambient_light_color,
		"sky_contribution": environment.ambient_light_sky_contribution,
		"fog_color": environment.fog_light_color,
		"fog_density": environment.fog_density,
		"sun_energy": sun.light_energy,
		"sun_color": sun.light_color,
	}
	_sky_variants.clear()

func restore_atmosphere() -> void:
	if is_instance_valid(_transition):
		_transition.kill()
	if environment.sky != null:
		environment.sky.sky_material = _default_look["sky"]
	_apply_levels(Vector3.ZERO)

func register_scene_geometry(root: Node3D) -> void:
	# Only district-owned overrides are changed. Shared art materials keep their dry values elsewhere.
	for mesh: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if mesh is GPUParticles3D and mesh.is_in_group("district_weather_petals"):
			_scenic_petals.append(mesh)
			continue
		if mesh.is_in_group("district_weather_foliage"):
			var leaves := mesh.material_override as ShaderMaterial
			if leaves != null and not _foliage_materials.has(leaves):
				_foliage_materials.append(leaves)
			continue
		if not (mesh is MeshInstance3D or mesh is MultiMeshInstance3D):
			continue
		var source := mesh.material_override as StandardMaterial3D
		if source == null or source.albedo_texture == null or source.albedo_texture.resource_path.get_file() not in ROAD_TEXTURES:
			continue
		if not _road_materials.has(source):
			_road_materials[source] = source.duplicate()
		mesh.material_override = _road_materials[source]
	_apply_levels(_levels)
	_sync_scenic_petals()

func set_weather(weather_id: String, fixed: bool, instant: bool = false) -> void:
	if weather_id not in Registry.WEATHER_IDS:
		return
	current = weather_id
	manual = fixed
	seconds_left = AUTO_SECONDS
	refresh_look(instant)
	changed.emit(current)

func refresh_look(instant: bool) -> void:
	var target: Vector3 = Registry.WEATHER_LEVELS[current]
	if is_instance_valid(_transition):
		_transition.kill()
	_use_sky(current)
	_sync_scenic_petals()
	if not _headless:
		_set_emitting(rain, current == "rain")
		_set_emitting(petals, current in ["clear", "sakura_breeze"])
		petals.amount_ratio = target.z
	if instant or _headless:
		_apply_levels(target)
	else:
		_transition = create_tween().set_ignore_time_scale(true)
		_transition.tween_method(_apply_levels, _levels, target, FADE_SECONDS).set_trans(Tween.TRANS_SINE)

func next_weather() -> String:
	return Registry.WEATHER_IDS[(Registry.WEATHER_IDS.find(current) + 1) % Registry.WEATHER_IDS.size()]

func tick(delta: float, player_pos: Vector3, camera: Camera3D, can_advance: bool) -> void:
	if not manual and can_advance:
		seconds_left -= delta
		if seconds_left <= 0.0:
			set_weather(next_weather(), false)
	if not _headless and is_instance_valid(camera):
		var lead := -camera.global_basis.z
		lead.y = 0.0
		var center := player_pos + lead * 4.5
		if rain.visible:
			rain.global_position = center + Vector3.UP * 7.5
		if petals.visible:
			petals.global_position = center + Vector3.UP * 2.7

func refresh_budget() -> void:
	if not _headless:
		rain.amount = [144, 224, 360][Registry.quality_tier]
		petals.amount = [34, 52, 75][Registry.quality_tier]

func _use_sky(weather_id: String) -> void:
	if environment.sky == null:
		return
	var source: Material = _default_look["sky"]
	if weather_id not in ["rain", "cloudy"] or not source is PanoramaSkyMaterial:
		environment.sky.sky_material = source
		return
	if not _sky_variants.has(weather_id):
		var sky := ShaderMaterial.new()
		sky.shader = SkyShader
		sky.set_shader_parameter("panorama", source.panorama)
		sky.set_shader_parameter("cloud_color", Color("8ba8b8") if weather_id == "rain" else Color("c5d6e5"))
		sky.set_shader_parameter("cover", 0.86 if weather_id == "rain" else 0.56)
		sky.set_shader_parameter("sky_energy", source.energy_multiplier)
		_sky_variants[weather_id] = sky
	environment.sky.sky_material = _sky_variants[weather_id]

func _apply_levels(levels: Vector3) -> void:
	_levels = levels
	var overcast := levels.x
	var wet := levels.y
	var baseline_ambient: Color = _default_look["ambient_color"]
	var baseline_fog: Color = _default_look["fog_color"]
	var baseline_sun: Color = _default_look["sun_color"]
	environment.tonemap_exposure = float(_default_look["exposure"]) * lerpf(1.0, 0.91, overcast)
	environment.ambient_light_sky_contribution = float(_default_look["sky_contribution"]) * lerpf(1.0, 0.84, overcast)
	environment.ambient_light_color = baseline_ambient.lerp(Color("b3c8db"), overcast * 0.43)
	environment.fog_light_color = baseline_fog.lerp(Color("a6bdcd"), overcast * 0.43)
	environment.fog_density = float(_default_look["fog_density"]) + overcast * 0.003
	sun.light_energy = float(_default_look["sun_energy"]) * lerpf(1.0, 0.48, overcast)
	sun.light_color = baseline_sun.lerp(Color("d7e8fd"), overcast * 0.58)
	for source: StandardMaterial3D in _road_materials:
		var road: StandardMaterial3D = _road_materials[source]
		road.roughness = lerpf(source.roughness, maxf(0.34, source.roughness - 0.30), wet)
		road.albedo_color = source.albedo_color.darkened(wet * 0.15)
	for foliage in _foliage_materials:
		foliage.set_shader_parameter(&"breeze", 0.58 + 0.62 * levels.z + 0.36 * wet)
		foliage.set_shader_parameter(&"wetness", wet)

func _set_emitting(particles: GPUParticles3D, enabled: bool) -> void:
	particles.emitting = enabled
	particles.visible = enabled

func _sync_scenic_petals() -> void:
	for emitter in _scenic_petals:
		_set_emitting(emitter, current == "sakura_breeze")
		emitter.amount_ratio = 0.35 if Registry.quality_tier == 0 else 0.7

func _build_particles(is_rain: bool) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = "RainStreaks" if is_rain else "BreezePetals"
	particles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particles.fixed_fps = 30
	particles.lifetime = 1.08 if is_rain else 5.0
	particles.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 27, 40))
	var motion := ParticleProcessMaterial.new()
	motion.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	motion.emission_box_extents = Vector3(9, 2.6, 9) if is_rain else Vector3(9, 2.2, 9)
	motion.direction = Vector3(0.12, -1.0, 0.04) if is_rain else Vector3(0.7, -0.3, 0.22)
	motion.spread = 7.0 if is_rain else 36.0
	motion.initial_velocity_min = 9.0 if is_rain else 0.6
	motion.initial_velocity_max = 15.0 if is_rain else 1.8
	motion.gravity = Vector3(0.75, -6.8, 0.0) if is_rain else Vector3(0.13, -0.18, 0.0)
	motion.scale_min = 0.70 if is_rain else 0.36
	motion.scale_max = 1.3 if is_rain else 0.82
	if not is_rain:
		motion.angular_velocity_min = -52.0
		motion.angular_velocity_max = 52.0
	particles.process_material = motion
	var quad := QuadMesh.new()
	quad.size = Vector2(0.013, 0.32) if is_rain else Vector2(0.18, 0.18)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED if is_rain else BaseMaterial3D.BILLBOARD_PARTICLES
	material.albedo_color = Color("d4e9f79c") if is_rain else Color("ffedf5e4")
	if is_rain:
		var ramp := Gradient.new()
		ramp.offsets = PackedFloat32Array([0.0, 0.22, 0.68, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.52), Color.WHITE, Color(1, 1, 1, 0)])
		var streak := GradientTexture2D.new()
		streak.gradient = ramp
		streak.width = 4
		streak.height = 32
		streak.fill_from = Vector2(0.5, 0.0)
		streak.fill_to = Vector2(0.5, 1.0)
		material.albedo_texture = streak
	else:
		material.albedo_texture = PETAL
	quad.material = material
	particles.draw_pass_1 = quad
	_set_emitting(particles, false)
	add_child(particles)
	return particles
