extends RefCounted

const CC0_ROOT := "res://art/external/cc0/"
const ANIME_TEX_ROOT := "res://art/textures/"
const ANIME_OVERRIDES := {
	"asphalt": "anime_road_asphalt.png",
	"grass": "anime_park_grass.png",
	"plaster": "anime_plaster_facade.png",
	"wood": "anime_wood_deck.png",
}
const ANIME_SKY_OVERRIDES := {
	"day": "anime_sky_day.png",
	"evening": "anime_sky_evening.png",
	"night": "anime_sky_night.png",
}
const PBR_PRESETS := {
	"asphalt": {"diff": "asphalt_diff.jpg", "nor": "asphalt_nor.jpg"},
	"pavers": {"diff": "pavers_diff.jpg", "nor": "pavers_nor.jpg"},
	"concrete": {"diff": "concrete_diff.jpg", "nor": "concrete_nor.jpg"},
	"plaster": {"diff": "plaster_diff.jpg", "nor": "plaster_nor.jpg"},
	"grass": {"diff": "grass_diff.jpg", "nor": "grass_nor.jpg"},
	"arch_panel": {"diff": "arch_panel_diff.jpg", "nor": "arch_panel_nor.jpg"},
	"wood": {"diff": "wood_diff.jpg", "nor": "wood_nor.jpg"},
	"metal": {"diff": "metal_diff.jpg", "nor": "metal_nor.jpg"},
}
const SKY_FILES := {
	"day": "sky_day.jpg",
	"evening": "sky_evening.jpg",
	"night": "sky_night.jpg",
}

static var _tex_cache := {}
static var _mat_cache := {}

static func _load_tex(filename: String, root_dir: String = CC0_ROOT) -> Texture2D:
	var path := root_dir + filename
	if _tex_cache.has(path):
		return _tex_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[path] = tex
	return tex

static func make_pbr_material(preset: String, tint: Color, uv_scale: Vector3 = Vector3(0.28, 0.28, 0.28), roughness: float = 0.84, metallic: float = 0.0, normal_scale: float = 0.55) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s:%s" % [preset, tint.to_html(false), uv_scale, roughness, metallic]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic = metallic
	var diff_tex: Texture2D = null
	if ANIME_OVERRIDES.has(preset):
		diff_tex = _load_tex(str(ANIME_OVERRIDES[preset]), ANIME_TEX_ROOT)
	if PBR_PRESETS.has(preset):
		var spec: Dictionary = PBR_PRESETS[preset]
		if diff_tex == null:
			diff_tex = _load_tex(str(spec["diff"]))
		else:
			mat.albedo_color = tint.lerp(Color.WHITE, 0.65)
		var nor_tex := _load_tex(str(spec["nor"]))
		if diff_tex != null:
			mat.albedo_texture = diff_tex
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_scale = uv_scale
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if nor_tex != null:
			mat.normal_enabled = true
			mat.normal_texture = nor_tex
			mat.normal_scale = normal_scale * 0.65 if ANIME_OVERRIDES.has(preset) else normal_scale
	_mat_cache[key] = mat
	return mat

static func make_sky_material(time_key: String, energy: float = 1.0) -> Material:
	if ANIME_SKY_OVERRIDES.has(time_key):
		var anime_sky := _load_tex(str(ANIME_SKY_OVERRIDES[time_key]), ANIME_TEX_ROOT)
		if anime_sky != null:
			var pano_a := PanoramaSkyMaterial.new()
			pano_a.panorama = anime_sky
			pano_a.energy_multiplier = energy
			return pano_a
	if SKY_FILES.has(time_key):
		var sky_tex := _load_tex(str(SKY_FILES[time_key]))
		if sky_tex != null:
			var pano := PanoramaSkyMaterial.new()
			pano.panorama = sky_tex
			pano.energy_multiplier = energy
			return pano
	var proc := ProceduralSkyMaterial.new()
	match time_key:
		"evening":
			proc.sky_top_color = Color("3a5376")
			proc.sky_horizon_color = Color("f09c6d")
			proc.ground_bottom_color = Color("2a2634")
		"night":
			proc.sky_top_color = Color("0c1524")
			proc.sky_horizon_color = Color("1f324a")
			proc.ground_bottom_color = Color("0b121b")
		_:
			proc.sky_top_color = Color("5a9ae0")
			proc.sky_horizon_color = Color("cfe6f7")
			proc.ground_bottom_color = Color("6b7c86")
	return proc
