extends Control

var world_scale := 1.15
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var markers: Array[Dictionary] = []
var district_label := ""
var font: SystemFont
var district_plate := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	district_plate.bg_color = Color("09141ce8")
	district_plate.set_corner_radius_all(7)

func configure(rect: Rect2, scale_px_per_m: float, label_text: String) -> void:
	position = rect.position
	size = rect.size
	world_scale = scale_px_per_m
	district_label = label_text
	queue_redraw()

func update_radar(pos: Vector3, yaw: float, pois: Array[Dictionary]) -> void:
	player_pos = pos
	player_yaw = yaw
	markers = pois
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var radius := minf(size.x, size.y) * 0.46
	draw_circle(center, radius + 3.0, Color("09141cd8"))
	draw_circle(center, radius, Color("112330df"))
	draw_arc(center, radius, 0.0, TAU, 48, Color("7be8cc88"), 2.0, true)
	draw_arc(center, radius * 0.52, 0.0, TAU, 32, Color("6ca9b036"), 1.0, true)
	draw_line(center + Vector2(-radius + 8, 0), center + Vector2(radius - 8, 0), Color("6ca9b024"), 1.0)
	draw_line(center + Vector2(0, -radius + 8), center + Vector2(0, radius - 8), Color("6ca9b024"), 1.0)

	# N compass tick
	draw_string(font, center + Vector2(-5.0, -radius + 14.0), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 11, Color("9ef0d2"))

	# Draw POIs (anchors, stations, combat zones, portals, collectibles)
	for item in markers:
		var p: Vector3 = item.get("pos", Vector3.ZERO)
		var rel := Vector2(p.x - player_pos.x, p.z - player_pos.z) * world_scale
		if rel.length() > radius - 8.0:
			rel = rel.normalized() * (radius - 8.0)
		var pt := center + rel
		var kind := str(item.get("kind", "poi"))
		var col := Color("9ef0d2")
		var r := 4.0
		match kind:
			"station":
				col = Color("6de0ff")
				r = 5.5
			"anchor":
				col = Color("7ef5c6") if bool(item.get("unlocked", false)) else Color("8ea4b0")
				r = 4.6
			"combat":
				col = Color("ff8e6b")
				r = 5.0
			"collectible":
				col = Color("ffd966")
				r = 3.8
			"street_event":
				col = Color("dbacff")
				r = 5.5
			"portal":
				col = Color("b6e9ff")
				r = 4.4
		draw_circle(pt, r + 1.4, Color("0a141c"))
		draw_circle(pt, r, col)

	# Player directional chevron
	var fwd := Vector2(-sin(player_yaw), -cos(player_yaw))
	var right := Vector2(-fwd.y, fwd.x)
	var tip := center + fwd * 8.5
	var left_pt := center - fwd * 5.0 - right * 5.2
	var right_pt := center - fwd * 5.0 + right * 5.2
	draw_colored_polygon(PackedVector2Array([tip, right_pt, center - fwd * 2.0, left_pt]), Color("ffffff"))

	if not district_label.is_empty():
		var plate_width := minf(size.x, font.get_string_size(district_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 20.0)
		draw_style_box(district_plate, Rect2((size.x - plate_width) * 0.5, size.y - 21.0, plate_width, 22.0))
		draw_string(font, Vector2(0.0, size.y - 6.0), district_label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color("ecfff7"))
