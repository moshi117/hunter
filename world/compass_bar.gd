extends Control

const UI := preload("res://interface.gd")
const CARDINALS := [
	{"angle": 0.0, "label": "N"},
	{"angle": PI * 0.25, "label": "NE"},
	{"angle": PI * 0.5, "label": "E"},
	{"angle": PI * 0.75, "label": "SE"},
	{"angle": PI, "label": "S"},
	{"angle": -PI * 0.75, "label": "SW"},
	{"angle": -PI * 0.5, "label": "W"},
	{"angle": -PI * 0.25, "label": "NW"},
]

var player_pos := Vector3.ZERO
var player_yaw := 0.0
var pois: Array[Dictionary] = []
var tracked_pos := Vector3.INF
var tracked_label := ""
var font: SystemFont
var compass_plate: StyleBoxFlat

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	compass_plate = UI.style(UI.SEA_GLASS, Color("ffffff74"), 13, 1, 0.0)

func configure(rect: Rect2) -> void:
	position = rect.position
	size = rect.size
	queue_redraw()

func update_compass(pos: Vector3, yaw: float, markers: Array[Dictionary], track_pos: Vector3 = Vector3.INF, track_name: String = "") -> void:
	player_pos = pos
	player_yaw = yaw
	pois = markers
	tracked_pos = track_pos
	tracked_label = track_name
	queue_redraw()

func _bearing_delta(target_angle: float) -> float:
	# Camera forward in Godot for yaw is (-sin(yaw), -cos(yaw)); north (0, -1) is yaw = 0.
	# Convert player_yaw so clockwise east = +PI/2
	var cam_heading := wrapf(-player_yaw, -PI, PI)
	return wrapf(target_angle - cam_heading, -PI, PI)

func _draw() -> void:
	var w := size.x
	var h := size.y
	var cx := w * 0.5
	var fov_span := PI * 0.72

	draw_style_box(compass_plate, Rect2(0, 0, w, h))
	draw_line(Vector2(cx, 2), Vector2(cx, 7), UI.MINT, 1.0, true)

	for c in CARDINALS:
		var rel := _bearing_delta(float(c["angle"]))
		if absf(rel) > fov_span * 0.5:
			continue
		var x := cx + (rel / (fov_span * 0.5)) * (w * 0.44)
		var is_major: bool = str(c["label"]).length() == 1
		draw_line(Vector2(x, 4), Vector2(x, 8 if is_major else 6), Color("d6efeb" if is_major else "abc6cc"), 1.0, true)
		draw_string(font, Vector2(x - 14.0, 19.0), str(c["label"]), HORIZONTAL_ALIGNMENT_CENTER, 28.0, 12 if is_major else 10, UI.TEXT)

	for item in pois:
		var p: Vector3 = item.get("pos", Vector3.ZERO)
		var kind := str(item.get("kind", "poi"))
		var delta_xz := Vector2(p.x - player_pos.x, p.z - player_pos.z)
		var dist := delta_xz.length()
		if dist > 155.0 or (dist < 2.0 and kind != "street_event"):
			continue
		var angle := atan2(delta_xz.x, -delta_xz.y)
		var rel := _bearing_delta(angle)
		if kind == "street_event":
			rel = clampf(rel, -fov_span * 0.48, fov_span * 0.48)
		elif absf(rel) > fov_span * 0.5:
			continue
		var x := cx + (rel / (fov_span * 0.5)) * (w * 0.44)
		if kind == "street_event":
			var p2 := Vector2(x, h - 8.0)
			draw_colored_polygon(PackedVector2Array([p2 + Vector2(0, -7), p2 + Vector2(7, 0), p2 + Vector2(0, 7), p2 + Vector2(-7, 0)]), Color("dbacff"))
			draw_string(font, p2 + Vector2(-2.4, 3), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("312047"))
			var badge := Vector2(clampf(x - 22.0, 0.0, w - 44.0), h + 1.0)
			draw_style_box(compass_plate, Rect2(badge, Vector2(44, 17)))
			draw_string(font, badge + Vector2(0, 12), "%d m" % roundi(dist), HORIZONTAL_ALIGNMENT_CENTER, 44, 11, Color("ecd5ff"))
			continue
		var col := Color("9ef0d2")
		match kind:
			"station": col = Color("6de0ff")
			"anchor": col = Color("7ef5c6") if bool(item.get("unlocked", false)) else Color("9db2be")
			"combat": col = Color("ff8e6b")
			"collectible", "daily": col = Color("ffd966")
			"trial": col = Color("ffd45e")
			"jump_pad": col = Color("76f5e3")
		draw_circle(Vector2(x, h - 4.0), 2.0, col, true, -1.0, true)

	if tracked_pos.is_finite():
		var delta_t := Vector2(tracked_pos.x - player_pos.x, tracked_pos.z - player_pos.z)
		var angle := atan2(delta_t.x, -delta_t.y)
		var rel := clampf(_bearing_delta(angle), -fov_span * 0.48, fov_span * 0.48)
		var x := cx + (rel / (fov_span * 0.5)) * (w * 0.44)
		var pts := PackedVector2Array([Vector2(x, 2), Vector2(x + 5, 8), Vector2(x, 14), Vector2(x - 5, 8)])
		draw_colored_polygon(pts, Color("ffe066"))
