extends RefCounted

const CC0_ROOT := "res://art/external/cc0/"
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

static func _load_tex(filename: String) -> Texture2D:
	if _tex_cache.has(filename):
		return _tex_cache[filename]
	var path := CC0_ROOT + filename
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[filename] = tex
	return tex

static func make_pbr_material(preset: String, tint: Color, uv_scale: Vector3 = Vector3(0.28, 0.28, 0.28), roughness: float = 0.84, metallic: float = 0.0, normal_scale: float = 0.55) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s:%s" % [preset, tint.to_html(false), uv_scale, roughness, metallic]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic = metallic
	if PBR_PRESETS.has(preset):
		var spec: Dictionary = PBR_PRESETS[preset]
		var diff_tex := _load_tex(str(spec["diff"]))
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
			mat.normal_scale = normal_scale
	_mat_cache[key] = mat
	return mat

static func make_sky_material(time_key: String, energy: float = 1.0) -> Material:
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
