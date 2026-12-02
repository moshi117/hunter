extends RefCounted

const Protagonist := preload("res://protagonist_profile.gd")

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
const EMOTIONS := ["neutral", "smile", "laugh", "smug", "surprise", "serious", "angry", "shy", "think", "sweat"]
const EMOTION_FALLBACKS := {
	"laugh": ["smile", "neutral"],
	"smug": ["smile", "neutral"],
	"angry": ["serious", "neutral"],
	"sweat": ["surprise", "shy", "think", "neutral"],
	"shy": ["smile", "neutral"],
	"think": ["neutral"],
	"surprise": ["neutral"],
	"serious": ["neutral"],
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
	"上条": "kamijou_touma_neutral.png",
	"茵蒂克丝": "index_neutral.png",
	"食蜂": "shokuhou_misaki_neutral.png",
	"军霸": "sogiita_gunha_neutral.png",
	"黄泉川": "yomikawa_aiho_neutral.png",
	"固法": "konori_mii_neutral.png",
	"铁装": "tessou_tsuzuri_neutral.png",
	"小萌": "tsukuyomi_komoe_neutral.png",
	"帆风": "hokaze_junko_neutral.png",
	"湾内": "wannai_kinuho_neutral.png",
	"泡浮": "awatsuki_maaya_neutral.png",
	"麦野": "mugino_shizuri_neutral.png",
	"绢旗": "kinuhata_saiai_neutral.png",
	"芙兰达": "frenda_seivelun_neutral.png",
	"泷壶": "takitsubo_rikou_neutral.png",
	"滨面": "hamazura_shiage_neutral.png",
	"华野": "hanano_choubi_neutral.png",
	"垣根": "kakine_teitoku_neutral.png",
	"心理定规": "measure_heart_neutral.png",
	"猎虎": "yumiya_rakko_neutral.png",
	"誉望": "yobou_banka_neutral.png",
	"一方通行": "accelerator_neutral.png",
	"最后之作": "last_order_neutral.png",
	"黑子": "shirai_kuroko_neutral.png",
	"冥土追魂": "heaven_canceller_neutral.png",
	"元春": "tsuchimikado_motoharu_neutral.png",
	"结标": "musujime_awaki_neutral.png",
	"丽塔": "iizumi_rita_neutral.png",
	"太郎丸": "seike_taroumaru_neutral.png",
	"药丸": "yakumaru_itsuki_neutral.png",
	"鸣羽": "sakuragi_naruha_neutral.png",
	"数多": "kihara_amata_neutral.png",
	"幻生": "kihara_gensei_neutral.png",
	"警策": "kouzaku_mitori_neutral.png",
	"博士": "professor_member_neutral.png",
	"马场": "baba_yoshio_neutral.png",
	"佐久": "saku_tatsuhiko_neutral.png",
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
	if filename.begins_with("kuse_ritsu_casual_") or filename.begins_with("kuse_ritsu_night_"):
		var player_tex := Protagonist.portrait()
		if player_tex != null:
			return player_tex
	return load_tex(PORTRAIT_DIR + filename)

static func infer_emotion(text: String) -> String:
	if text.contains("哈哈哈") or text.contains("哈哈") or text.contains("大笑"):
		return "laugh"
	if text.contains("可恶") or text.contains("混蛋") or text.contains("找死") or text.contains("闭嘴") or text.contains("滚") or text.contains("别挡"):
		return "angry"
	if text.contains("哼") or text.contains("呵") or text.contains("得意") or text.contains("算你识相") or text.contains("雕虫小技"):
		return "smug"
	if text.contains("不幸") or text.contains("冷汗") or text.contains("糟了") or text.contains("呜") or text.contains("对不起"):
		return "sweat"
	if text.contains("？！") or text.contains("居然") or text.contains("什"):
		return "surprise"
	if text.contains("？") or text.contains("觉得") or text.contains("莫非") or text.contains("记录"):
		return "think"
	if text.contains("脸红") or text.contains("别乱") or text.contains("那个……"):
		return "shy"
	if text.contains("小心") or text.contains("必须") or text.contains("站住"):
		return "serious"
	if text.contains("谢") or text.contains("太好了") or text.contains("不错"):
		return "smile"
	return "neutral"

static func line_emotion(line: Dictionary) -> String:
	var emotion := str(line.get("emotion", ""))
	if emotion in EMOTIONS:
		return emotion
	return infer_emotion(str(line.get("text", "")))

static func portrait_for_entry(line: Dictionary, scene_id: String = "", fallback_file: String = "") -> Texture2D:
	return get_portrait_for_line(str(line.get("speaker", "")), str(line.get("text", "")),
		line.get("visibility") == "classified", scene_id, str(line.get("portrait_id", "")),
		str(line.get("character_id", "")), line_emotion(line), fallback_file)

static func get_scene_backdrop(scene_id: String) -> Texture2D:
	if not BACKDROPS.has(scene_id):
		return null
	return load_tex(TEX_DIR + str(BACKDROPS[scene_id]))

static func get_portrait_for_line(speaker: String, text: String = "", classified: bool = false, scene_id: String = "", portrait_id: String = "", character_id: String = "", emotion: String = "neutral", fallback_file: String = "") -> Texture2D:
	if Protagonist.is_player(speaker, character_id):
		var player_tex := Protagonist.portrait()
		if player_tex != null:
			return player_tex
	if character_id.is_valid_identifier():
		var key := "index" if character_id == "index_librorum" else character_id
		if character_id == "kuse_ritsu":
			key += "_night" if classified or scene_id in ["depot", "warehouse"] else "_casual"
		var exact: Texture2D
		if emotion in EMOTIONS and (emotion != "neutral" or not fallback_file.is_empty() or character_id != "kuse_ritsu"):
			exact = get_portrait_by_name(key + "_" + emotion + ".png")
		if exact == null and EMOTION_FALLBACKS.has(emotion):
			for alt: String in EMOTION_FALLBACKS[emotion]:
				var resolved := ("alert" if alt == "neutral" and key == "kuse_ritsu_night" else alt)
				exact = get_portrait_by_name(key + "_" + resolved + ".png")
				if exact != null:
					break
		if exact == null and not fallback_file.is_empty():
			exact = get_portrait_by_name(fallback_file)
		if exact == null and emotion != "neutral":
			var neutral := "alert" if key == "kuse_ritsu_night" else "neutral"
			exact = get_portrait_by_name(key + "_" + neutral + ".png")
		if exact == null and character_id != "kuse_ritsu":
			exact = get_portrait_by_name(key + "_neutral.png")
		if exact != null:
			return exact
		# An explicit identity must not pick up another person's portrait through a shared surname.
		if character_id not in ["kuse_ritsu", "aihara", "uiharu_kazari", "saten_ruiko", "test_technician", "kurosaki_captain"] and not STREET_PORTRAITS.has(portrait_id.trim_prefix("npc_")):
			return null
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

static func is_left_speaker(speaker: String, character_id: String = "") -> bool:
	return Protagonist.is_player(speaker, character_id)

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
