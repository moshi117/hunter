extends RefCounted

const ROOT := "res://art/textures/city/"
static var _cache: Dictionary = {}

static func texture(id: String) -> Texture2D:
	return load(ROOT + id + ".png") as Texture2D

static func pbr(id: String, tint: Color, scale_factor: float) -> StandardMaterial3D:
	var key := "%s:%s:%.4f" % [id, tint.to_html(false), scale_factor]
	if not _cache.has(key):
		var mat := _pbr_maps(id)
		mat.albedo_color = tint.lerp(Color.WHITE, 0.50)
		mat.uv1_scale = Vector3.ONE * scale_factor
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		_cache[key] = mat
	return _cache[key]

static func marked_road(repeats: float) -> StandardMaterial3D:
	var mat := _pbr_maps("asphalt")
	mat.uv1_scale = Vector3(1.0, repeats, 1.0)
	return mat

static func _pbr_maps(id: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = texture(id + "_base")
	mat.normal_texture = texture(id + "_normal")
	mat.normal_enabled = true
	mat.normal_scale = 0.32 if id == "paver" else 0.50
	mat.roughness_texture = texture(id + "_rough")
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness = 0.96
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat
