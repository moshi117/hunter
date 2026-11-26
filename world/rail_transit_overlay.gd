extends CanvasLayer

const UI = preload("res://interface.gd")
const ArtLib = preload("res://art_library.gd")

var root: Control
var progress_bar: ProgressBar
var route_label: Label
var status_label: Label
var elapsed := 0.0
var duration := 1.05
var on_complete: Callable
var finished := false

func configure(from_name: String, to_name: String, callback: Callable, instant: bool = false) -> void:
	layer = 90
	on_complete = callback
	duration = 0.02 if (instant or DisplayServer.get_name() == "headless") else 1.05
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var cabin_tex := ArtLib.get_scene_backdrop("railcar")
	if cabin_tex != null:
		var cabin := TextureRect.new()
		cabin.texture = cabin_tex
		cabin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cabin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		cabin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cabin.modulate = Color("9cb4c2")
		root.add_child(cabin)

	var bg := ColorRect.new()
	bg.color = Color("071019a8") if cabin_tex != null else Color("071019f4")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)

	var card := UI.panel(root, Rect2(290, 232, 700, 236), Color("0e1c28f5"), Color("7ce8ccaa"))
	UI.label(card, "学园都市环线电车  ·  跨学区换乘", Rect2(32, 24, 636, 30), 16, UI.MINT)
	route_label = UI.label(card, "%s   ━━▶   %s" % [from_name, to_name], Rect2(32, 66, 636, 48), 26, UI.TEXT)
	status_label = UI.label(card, "列车已发车，正在切换学区街景……", Rect2(32, 122, 636, 26), 15, UI.MUTED)

	progress_bar = ProgressBar.new()
	progress_bar.position = Vector2(32, 168)
	progress_bar.size = Vector2(636, 12)
	progress_bar.max_value = 100.0
	progress_bar.value = 0.0
	progress_bar.show_percentage = false
	progress_bar.add_theme_stylebox_override("background", UI.style(Color("1c3140"), Color("1c3140"), 6, 0, 0.0))
	progress_bar.add_theme_stylebox_override("fill", UI.style(UI.MINT, UI.MINT, 6, 0, 0.0))
	card.add_child(progress_bar)
	UI.pop_in(card)

func _process(delta: float) -> void:
	if finished:
		return
	elapsed += delta
	var t := clampf(elapsed / maxf(duration, 0.01), 0.0, 1.0)
	if is_instance_valid(progress_bar):
		progress_bar.value = t * 100.0
	if t >= 0.72 and is_instance_valid(status_label):
		status_label.text = "即将进站，准备下车……"
	if t >= 1.0:
		finished = true
		if on_complete.is_valid():
			on_complete.call()
		queue_free()
