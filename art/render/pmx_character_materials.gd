extends RefCounted

enum Role { CLOTH, FACE, HAIR, SKIN, SCLERA, IRIS, GLINT, METAL, INK }

const Toon := preload("res://art/render/pmx_character_toon.gdshader")
const Layer := preload("res://art/render/pmx_layer.gdshader")
const Outline := preload("res://art/render/pmx_character_outline.gdshader")
const BangsMask := preload("res://art/render/pmx_bangs_mask.gdshader")
const EyeUnderBangs := preload("res://art/render/pmx_eye_under_bangs.gdshader")
const TINT_KEYS := {Role.HAIR: &"hair", Role.IRIS: &"iris", Role.CLOTH: &"cloth"}
const AMBIENT_GROUP := &"character_ambient_mesh"
const AMBIENT_PARAMETER := &"character_ambient"
const OUTDOOR_AMBIENT := {"day": 1.0, "evening": 0.78, "night": 0.43}
const INTERIOR_AMBIENT := {"day": 0.76, "evening": 0.64, "night": 0.49}
const WAREHOUSE_AMBIENT := 0.33
static var _stencil_shaders: Dictionary = {}

static func set_ambient(root: Node, amount: float) -> void:
	for geometry: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if geometry.is_in_group(AMBIENT_GROUP):
			geometry.set_instance_shader_parameter(AMBIENT_PARAMETER, amount)

static func apply(model: Node3D, profile: Dictionary = {}) -> Dictionary:
	var report := {"surfaces": 0, "outlines": 0, "eyes_under_bangs": 0, "hidden_layers": 0}
	var appearance: Dictionary = profile.get("palette", {})
	var hidden: PackedStringArray = profile.get("hidden_layers", PackedStringArray())
	var double_sided: PackedStringArray = profile.get("double_sided", PackedStringArray())
	var vroid := bool(profile.get("vroid", false))
	var outline_ink: Color = profile.get("outline_ink", Color("303b51"))
	var shared: Dictionary = profile.get("shared_materials", {})
	var reuse := profile.has("shared_materials")
	var stencil_id := clampi(int(profile.get("bang_stencil_id", 0)), 0, 255)
	var stencil: Array[Shader] = []
	if stencil_id > 0:
		stencil = _stencil_set(stencil_id)
	for geometry: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if geometry.mesh == null:
			continue
		for index in geometry.mesh.get_surface_count():
			var native := geometry.mesh.surface_get_material(index) as BaseMaterial3D
			if native == null:
				continue
			var name := native.resource_name
			var role := material_role(name)
			if reuse and shared.has(native):
				var cached: ShaderMaterial = shared[native]
				geometry.set_surface_override_material(index, cached)
				if cached.shader == Toon:
					geometry.add_to_group(AMBIENT_GROUP)
				report["surfaces"] += 1
				report["outlines"] += int(cached.next_pass != null)
				continue
			var research_garment := String(geometry.name).begins_with("ResearchCoat_")
			var garment_shell := research_garment and name.get_slice(".", 0) == "Coat"
			var is_layer := name in hidden or native.albedo_color.a < 0.99 or name == "目影"
			var is_cutout := role in [Role.INK, Role.IRIS, Role.GLINT] or native.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			# VRoid 的眼白是实体表面，发片与眼部叠层用各自纹理的透明通道。
			if vroid and role == Role.SCLERA:
				is_layer = false
				is_cutout = false
			is_layer = is_layer or (not is_cutout and native.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA)
			if vroid and role in [Role.SCLERA, Role.INK, Role.IRIS, Role.GLINT]:
				is_layer = false
			if vroid and role == Role.HAIR and native.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				is_layer = false
				is_cutout = true
			var shade := ShaderMaterial.new()
			shade.shader = Layer if is_layer else Toon
			var pigment: Color = native.albedo_color * appearance.get(name, appearance.get(TINT_KEYS.get(role, &""), Color.WHITE))
			_set_texture(shade, native.albedo_texture, pigment)
			shade.set_shader_parameter(&"double_sided", name in double_sided or native.cull_mode == BaseMaterial3D.CULL_DISABLED)
			if is_layer:
				var disabled := name in hidden or is_zero_approx(native.albedo_color.a)
				shade.set_shader_parameter(&"hidden_layer", disabled)
				shade.render_priority = 1
				report["hidden_layers"] += int(disabled)
			else:
				_set_opaque(shade, role, is_cutout)
				geometry.add_to_group(AMBIENT_GROUP)
				if research_garment:
					shade.set_shader_parameter(&"cloth_edge_softness", 0.097)
					shade.set_shader_parameter(&"shadow_tone", Color("b8bdca"))
					shade.set_shader_parameter(&"cast_detail_shadow", garment_shell)
				var tail := shade
				var width := float(profile.get("outline_pixels", 0.78))
				if research_garment:
					width = width * 0.42 if garment_shell else 0.0
				if width > 0.0 and role in [Role.CLOTH, Role.FACE, Role.HAIR, Role.SKIN] and name not in ["口", "舌", "齒", "内着"]:
					tail = make_outline(width * (0.65 if role == Role.FACE else 1.0),
						Color("5e4853") if role in [Role.FACE, Role.SKIN] else outline_ink)
					if vroid and is_cutout and native.albedo_texture != null:
						tail.set_shader_parameter(&"color_map", native.albedo_texture)
						tail.set_shader_parameter(&"alpha_cut", 0.40)
					shade.next_pass = tail
					report["outlines"] += 1
				if not stencil.is_empty() and (role == Role.IRIS or name in profile.get("bang_materials", PackedStringArray())):
					var pass_material := ShaderMaterial.new()
					pass_material.shader = stencil[1] if role == Role.IRIS else stencil[0]
					pass_material.render_priority = 3 if role == Role.IRIS else -3
					if role == Role.IRIS:
						pass_material.set_shader_parameter(&"color_map", native.albedo_texture)
						pass_material.set_shader_parameter(&"pigment", pigment)
						pass_material.set_shader_parameter(&"veil", profile.get("eye_veil", 0.20))
						report["eyes_under_bangs"] += 1
					tail.next_pass = pass_material
			geometry.set_surface_override_material(index, shade)
			if reuse:
				shared[native] = shade
			report["surfaces"] += 1
	return report

static func material_role(name: String) -> Role:
	var key := name.to_lower()
	# 量产 VRoid GLB 带 F00/M00 编号，手工整理的版本保留同一组无编号材质名。
	if "eyewhite" in key or "sclera" in key:
		return Role.SCLERA
	if "eyehighlight" in key or "eyeextra" in key:
		return Role.GLINT
	if "eyelash" in key or "eyeline" in key or "facebrow" in key or "facemouth" in key:
		return Role.INK
	if "eyeiris" in key:
		return Role.IRIS
	if "_hair" in key or key.begins_with("hair"):
		return Role.HAIR
	if "_face_00_skin" in key or key.begins_with("face_00_skin"):
		return Role.FACE
	if "_body_00_skin" in key or key.begins_with("body_00_skin"):
		return Role.SKIN
	if key.contains("金屬") or key.contains("金属") or "metal" in key:
		return Role.METAL
	if key.begins_with("顏") or key.begins_with("顔") or key.begins_with("face") or key.begins_with("skin_face") or key.begins_with("face_00"):
		return Role.FACE
	if key.begins_with("髪") or key.begins_with("後腦勺") or key.begins_with("hair"):
		return Role.HAIR
	if key.begins_with("肌") or key.begins_with("skin") or key == "neck":
		return Role.SKIN
	if key.begins_with("眉") or key == "目影" or "lash" in key or "eyeline" in key or "brow" in key:
		return Role.INK
	if key in ["目光", "eye highlight"] or "glint" in key or key.begins_with("eyehighlight"):
		return Role.GLINT
	if key in ["白目", "eye white"] or "sclera" in key or key.begins_with("eyewhite"):
		return Role.SCLERA
	if key == "目" or key == "瞳孔" or "iris" in key or key.begins_with("eye"):
		return Role.IRIS
	return Role.CLOTH

static func _set_texture(material: ShaderMaterial, texture: Texture2D, pigment: Color) -> void:
	material.set_shader_parameter(&"textured", texture != null)
	if texture != null:
		material.set_shader_parameter(&"color_map", texture)
	material.set_shader_parameter(&"pigment", pigment)

static func _set_opaque(material: ShaderMaterial, role: Role, cutout: bool) -> void:
	const COOL := Color("b4becf")
	const WARM := Color("d7b0b8")
	material.set_shader_parameter(&"surface_kind", int(role))
	material.set_shader_parameter(&"alpha_cut", 0.40 if cutout else 0.0)
	material.set_shader_parameter(&"shadow_tone", WARM if role in [Role.FACE, Role.SKIN] else COOL)
	material.set_shader_parameter(&"cast_detail_shadow", role not in [Role.INK, Role.SCLERA, Role.IRIS, Role.GLINT])

static func make_outline(width: float, ink: Color = Color("303b51")) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = Outline
	material.set_shader_parameter(&"ink", ink)
	material.set_shader_parameter(&"stroke_pixels", width)
	return material

static func _stencil_set(id: int) -> Array[Shader]:
	if _stencil_shaders.has(id):
		return _stencil_shaders[id]
	var pair: Array[Shader] = []
	for source in [BangsMask, EyeUnderBangs]:
		var shader := Shader.new()
		shader.code = source.code.replace(", 87;", ", %d;" % id)
		pair.append(shader)
	_stencil_shaders[id] = pair
	return pair
