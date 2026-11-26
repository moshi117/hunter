extends CanvasLayer

const STYLES := {
	"normal": {"color": Color("f4f8fa"), "outline": Color("11202c"), "size": 24, "rise": 52.0, "life": 0.68},
	"blocked": {"color": Color("9cb0be"), "outline": Color("18242e"), "size": 19, "rise": 36.0, "life": 0.56},
	"break": {"color": Color("ffd46b"), "outline": Color("3a1f09"), "size": 31, "rise": 66.0, "life": 0.88},
	"takedown": {"color": Color("ff9e57"), "outline": Color("341208"), "size": 36, "rise": 74.0, "life": 1.02},
	"perfect": {"color": Color("79f7dc"), "outline": Color("0d2c2c"), "size": 30, "rise": 64.0, "life": 0.90},
	"hurt": {"color": Color("ff7070"), "outline": Color("330c0c"), "size": 25, "rise": 48.0, "life": 0.72},
}

var root_ctrl: Control
var font: SystemFont
var items: Array[Dictionary] = []

func _ready() -> void:
	layer = 12
	root_ctrl = Control.new()
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_ctrl)
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])

func spawn(world_pos: Vector3, text: String, style_key: String = "normal") -> void:
	if not is_inside_tree() or text.is_empty():
		return
	var spec: Dictionary = STYLES.get(style_key, STYLES["normal"])
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", font)
	lbl.add_theme_font_size_override("font_size", int(spec["size"]))
	lbl.add_theme_color_override("font_color", spec["color"])
	lbl.add_theme_color_override("font_outline_color", spec["outline"])
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.size = Vector2(220.0, 44.0)
	lbl.pivot_offset = Vector2(110.0, 22.0)
	root_ctrl.add_child(lbl)

	var jitter := Vector2(randf_range(-24.0, 24.0), randf_range(-10.0, 8.0))
	items.append({
		"label": lbl,
		"world_pos": world_pos,
		"offset": jitter,
		"rise": float(spec["rise"]),
		"life": float(spec["life"]),
		"age": 0.0,
	})
	_position_item(items[items.size() - 1])

func _position_item(entry: Dictionary) -> void:
	var lbl: Label = entry["label"]
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		lbl.hide()
		return
	var wp: Vector3 = entry["world_pos"]
	if cam.is_position_behind(wp):
		lbl.hide()
		return
	var sp := cam.unproject_position(wp)
	var t := clampf(float(entry["age"]) / maxf(float(entry["life"]), 0.01), 0.0, 1.0)
	var eased_rise := (1.0 - pow(1.0 - t, 2.0)) * float(entry["rise"])
	lbl.show()
	lbl.position = sp + Vector2(entry["offset"]) + Vector2(-110.0, -22.0 - eased_rise)
	var pop := lerpf(1.38, 1.0, clampf(t * 5.0, 0.0, 1.0))
	lbl.scale = Vector2(pop, pop)
	lbl.modulate.a = clampf((1.0 - t) * 2.2, 0.0, 1.0)

func _process(delta: float) -> void:
	if items.is_empty():
		return
	var real_dt := delta / maxf(Engine.time_scale, 0.05)
	for i in range(items.size() - 1, -1, -1):
		var entry: Dictionary = items[i]
		entry["age"] = float(entry["age"]) + real_dt
		if float(entry["age"]) >= float(entry["life"]):
			var lbl: Label = entry["label"]
			if is_instance_valid(lbl):
				lbl.queue_free()
			items.remove_at(i)
		else:
			_position_item(entry)
