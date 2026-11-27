extends RefCounted

const PORTRAIT_DIR := "res://art/portraits/"
const TEX_DIR := "res://art/textures/"
const StreetCatalog := preload("res://world/street_catalog.gd")
const STREET_PORTRAITS := {
	"student_female": "npc_student_female.png",
	"student_male": "npc_student_male.png",
	"researcher": "npc_researcher.png",
	"shopkeeper": "npc_shopkeeper.png",
	"volunteer": "npc_volunteer.png",
	"port_engineer": "npc_port_engineer.png",
}

const BACKDROPS := {
	"city": "market_evening_backdrop.png",
	"cafe": "cafe_window_backdrop.png",
	"school": "school_lab_backdrop.png",
	"depot": "depot_night_backdrop.png",
	"warehouse": "depot_night_backdrop.png",
	"market": "market_evening_backdrop.png",
	"railcar": "railcar_interior_backdrop.png",
}

const OPTIONAL_PORTRAITS := {
	"御坂": "misaka_mikoto_neutral.png",
	"佐天": "saten_ruiko_cheerful.png",
	"初春": "uiharu_kazari_gentle.png",
	"舞夏": "tsuchimikado_maika_neutral.png",
	"婚后": "kongou_mitsuko_neutral.png",
	"相原": "aihara_neutral.png",
	"吹寄": "fukiyose_seiri_neutral.png",
}

static var _tex_cache := {}
static var _mat_cache := {}

static func load_tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	_tex_cache[path] = tex
	return tex

static func get_portrait_by_name(filename: String) -> Texture2D:
	return load_tex(PORTRAIT_DIR + filename)

static func get_scene_backdrop(scene_id: String) -> Texture2D:
	if not BACKDROPS.has(scene_id):
		return null
	return load_tex(TEX_DIR + str(BACKDROPS[scene_id]))

static func get_portrait_for_line(speaker: String, text: String = "", classified: bool = false, scene_id: String = "", portrait_id: String = "") -> Texture2D:
	var role := portrait_id.trim_prefix("npc_")
	if STREET_PORTRAITS.has(role):
		return get_portrait_by_name(STREET_PORTRAITS[role])
	if not classified:
		for street_role: String in STREET_PORTRAITS:
			if speaker == StreetCatalog.role(street_role).get("name"):
				return get_portrait_by_name(STREET_PORTRAITS[street_role])
	if speaker.contains("白峰") or speaker.contains("栞"):
		return get_portrait_by_name("shiramine_shiori_neutral.png")
	if speaker.contains("技师"):
		return get_portrait_by_name("test_technician_neutral.png")
	if speaker.contains("黑崎") or speaker.contains("护卫队长"):
		return get_portrait_by_name("kurosaki_captain_neutral.png")
	if speaker.contains("久世"):
		var night_mode := classified or scene_id in ["depot", "warehouse"]
		if night_mode:
			if text.contains("打") or text.contains("突破") or text.contains("黑崎") or text.contains("上") or text.contains("强攻") or text.contains("压制"):
				return get_portrait_by_name("kuse_ritsu_night_combat.png")
			return get_portrait_by_name("kuse_ritsu_night_alert.png")
		if text.contains("？") or text.contains("杠杆") or text.contains("纸桥") or text.contains("数据") or text.contains("算") or text.contains("记"):
			return get_portrait_by_name("kuse_ritsu_casual_think.png")
		if text.contains("谢") or text.contains("不错") or text.contains("甜") or text.contains("走吧") or text.contains("好"):
			return get_portrait_by_name("kuse_ritsu_casual_smile.png")
		return get_portrait_by_name("kuse_ritsu_casual_neutral.png")
	for name: String in OPTIONAL_PORTRAITS:
		if speaker.contains(name):
			return get_portrait_by_name(OPTIONAL_PORTRAITS[name])
	return null

static func is_left_speaker(speaker: String) -> bool:
	return speaker.contains("久世")

static func make_tiled_material(tex_file: String, tint: Color = Color.WHITE, uv_scale: Vector3 = Vector3(0.30, 0.30, 0.30), roughness: float = 0.80, metallic: float = 0.0, emission_energy: float = 0.0) -> StandardMaterial3D:
	var key := "%s:%s:%s:%s:%s:%s" % [tex_file, tint.to_html(false), uv_scale, roughness, metallic, emission_energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic = metallic
	var tex := load_tex(TEX_DIR + tex_file)
	if tex != null:
		mat.albedo_texture = tex
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = uv_scale
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = tint
		if tex != null:
			mat.emission_texture = tex
		mat.emission_energy_multiplier = emission_energy
	_mat_cache[key] = mat
	return mat
