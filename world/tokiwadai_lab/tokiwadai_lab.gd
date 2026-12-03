extends Node3D

const PlayerScene := preload("res://act/player.tscn")
const Fighter := preload("res://act/fighter.gd")
const ChaseCamera := preload("res://act/chase_camera.gd")
const Pmx := preload("res://art/render/pmx_character_materials.gd")
const CastLoader := preload("res://world/cast_avatar_loader.gd")
const Protagonist := preload("res://protagonist_profile.gd")
const StreetDialogue := preload("res://world/street_dialogue.gd")
const UI := preload("res://interface.gd")
const Furnishings := preload("res://world/tokiwadai_lab/lab_room.gd")
const TITLE := "常盘台理科实验教室"
const LESSON_KEY := "tokiwadai_lab:lesson"
const WINDOW_KEY := "tokiwadai_lab:windows"
const SPAWN := Vector3(0, 0.07, 4.33)
const POINTS := {
	"door": {"position": Vector3(0, 0, 5.03), "label": "教室门 · 返回七区"},
	"demo": {"position": Vector3(-0.85, 0, -2.64), "label": "讲台演示桌"},
	"board": {"position": Vector3(-2.94, 0, -4.92), "label": "查看黑板与课程记录"},
	"cabinet": {"position": Vector3(-5.04, 0, 0.60), "label": "查看器材清单"},
}
const STUDENTS := {
	"wannai_kinuho": {
		"name": "湾内绢保", "position": Vector3(1.80, 0, -0.55), "slots": ["day", "evening"],
		"day": "流萤老师，我们在空气进玻璃的那一格画了两条入射线。可以请您看看，法线该从哪里画起吗？",
		"evening": "流萤老师，今天的实验报告我按组夹好了。第三组换过量角器，原始记录也留在封底。",
		"answer": "我明白了。先对齐入射点，再在报告里画出测量用的法线。这样别人也能顺着图复测一遍。"
	},
	"awatsuki_maaya": {
		"name": "泡浮万彬", "position": Vector3(3.71, 0, 2.13), "slots": ["day"],
		"day": "流萤老师，我刚把棱镜转了一点，光斑的颜色就变开了。要不要把原来的位置也贴个小纸标？",
		"answer": "我用浅色胶带贴在支架底座上，每次只转一个角度。做完我再把台面擦干净。"
	},
	"hokaze_junko": {
		"name": "帆风润子", "position": Vector3(-3.38, 0, 0.09), "slots": ["day", "evening"],
		"day": "流萤老师，我多留了两张空讲义。后排有同学没看清示范，待会儿我拿给她们补记。",
		"evening": "流萤老师，窗边的讲义已经收起来了。报告看完的话，我可以先把窗扣合上，再去还教室钥匙。",
		"answer": "好的。我把这一组的原始数据和复测数据分开钉，免得下回翻找时挤在一起。"
	},
}
const LESSON := {
	"day": {
		"line": "今天做光的折射。先画法线，再把光从空气斜着射入玻璃。让大家先观察光线往哪边偏，再分组记录角度。",
		"options": ["先预测折向，再实测", "先固定量角器，再交换复测"],
		"reply": ["光线进入玻璃后偏向法线。湾内把两组的读数并排记在黑板上，并标出了测量误差。", "交换量角器以后，两组读数都落在相近的范围。湾内把校准过程补进了报告。"],
		"minutes": 24, "student": "wannai_kinuho",
	},
	"evening": {
		"line": "课后还有两份报告。湾内圈出了换过量角器的测量组，润子把借用单夹在后面。可以挑一项给学生写反馈。",
		"options": ["批注换量角器前后的误差", "整理明早的复测讲义"],
		"reply": ["报告批完。润子给原始记录加了页签，明天能直接翻到更换量角器的那一轮。", "下节课的讲义已整理，润子把供参考的复测记录附到最后一页。"],
		"minutes": 18, "student": "hokaze_junko",
	},
	"night": {
		"line": "学生已经离校。把示范棱镜和量角器放回托盘，再在明天的教案上添一条复测提示。",
		"options": ["备好示范器材与教案"],
		"reply": ["讲义与器材已备好。明天上课前，可以照着教案先核对玻璃两侧的入射方向。"],
		"minutes": 12, "student": "",
	},
}

@onready var room: Node3D = $Room
@onready var cast_root: Node3D = $Cast
@onready var hud: Control = $CanvasLayer/Hud
var dressing := Furnishings.new()
var pupil_nodes: Dictionary = {}
var puppet: CharacterBody3D
var camera: Camera3D
var dialogue: StreetDialogue
var current_slot := ""
var bulletin: Label
var preview: Panel
var preview_text: Label
var heading := 0.0
var pitch := 0.20
var _leaving := false

func _ready() -> void:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "DengXian", "Noto Sans CJK SC"])
	var theme := Theme.new()
	theme.default_font = font
	hud.theme = theme
	dressing.build(room, font, $WorldEnvironment, $WindowSun, $RoomFill)
	_spawn_cast()
	puppet = PlayerScene.instantiate() as CharacterBody3D
	puppet.dark_outfit_override = 0
	puppet.set_mode(Fighter.Mode.ROAM)
	puppet.position = SPAWN
	add_child(puppet)
	var transferred_health: int = GameSession.take_tokiwadai_health()
	if transferred_health >= 0:
		puppet.health = mini(transferred_health, puppet.maximum_health())
	if not puppet.figure.firefly_model_loaded:
		# 本机外观缺失时，仍提供可操作的角色位置标记。
		puppet.figure.hide()
		var marker := Label3D.new()
		marker.font = font
		marker.text = "◆ 流萤"
		marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		marker.position.y = 1.2
		marker.pixel_size = 0.006
		puppet.add_child(marker)
	camera = ChaseCamera.new()
	add_child(camera)
	camera.far = 96.0
	bulletin = UI.porcelain_label(hud, "", Rect2(36, 25, 540, 42), 19)
	preview = UI.interaction_prompt(hud)
	preview_text = UI.porcelain_label(preview, "", Rect2(13, 0, 414, 42), 15)
	preview.hide()
	refresh_time()

func _spawn_cast() -> void:
	for id: String in STUDENTS:
		var spec: Dictionary = STUDENTS[id]
		var actor := CastLoader.instantiate_avatar(id, &"Idle")
		if actor != null:
			actor.name = id
			actor.position = spec["position"]
			actor.rotation.y = 0.36 if actor.position.x < 0.0 else -0.43
			cast_root.add_child(actor)
			pupil_nodes[id] = actor

func refresh_time() -> void:
	var slot: String = GameSession.open_world_time_slot
	current_slot = slot if LESSON.has(slot) else GameSession.city_calendar.time_slot()
	dressing.illuminate(current_slot, _completed(WINDOW_KEY))
	Pmx.set_ambient(self, Pmx.INTERIOR_AMBIENT[current_slot])
	GameSession.audio.set_open_world_time(self, current_slot)
	for id: String in pupil_nodes:
		var actor: Node3D = pupil_nodes[id]
		actor.visible = current_slot in STUDENTS[id]["slots"]
		actor.process_mode = Node.PROCESS_MODE_INHERIT if actor.visible else Node.PROCESS_MODE_DISABLED
	bulletin.text = "%s　·　%s" % [TITLE, GameSession.city_calendar.label()]

func _physics_process(_delta: float) -> void:
	camera.sample_collision(puppet.global_position + Vector3.UP * 1.17, heading, pitch)
	puppet.desire = Vector3.ZERO
	if not is_instance_valid(dialogue) and not _leaving:
		var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		puppet.desire = Vector3(input.x, 0, input.y).rotated(Vector3.UP, heading)

func _process(delta: float) -> void:
	var modal := is_instance_valid(dialogue)
	if not modal and not _leaving:
		var stick := Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
		heading = wrapf(heading - stick.x * delta * 2.5, -PI, PI)
		pitch = clampf(pitch + stick.y * delta * 1.4, 0.16, 0.56)
		if GameSession.tick_city_clock(delta):
			if current_slot != GameSession.open_world_time_slot:
				refresh_time()
			else:
				bulletin.text = "%s　·　%s" % [TITLE, GameSession.city_calendar.label()]
	var origin := puppet.get_global_transform_interpolated().origin + Vector3.UP * 1.17
	camera.follow(origin, origin, heading, pitch, 0.0, delta)
	var at := "" if modal or _leaving else _nearby()
	preview.visible = not at.is_empty()
	if not at.is_empty():
		var key: String = GameSession.input.get_action_hint("interact", "", true)
		var caption: String = POINTS[at]["label"] if POINTS.has(at) else "和%s聊聊" % STUDENTS[at]["name"]
		preview_text.text = "%s  %s" % [key, caption]

func _unhandled_input(event: InputEvent) -> void:
	if _leaving:
		return
	if is_instance_valid(dialogue):
		dialogue.handle_input(event)
		if event.is_action_pressed("interact") or event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		heading = wrapf(heading - event.relative.x * 0.004, -PI, PI)
		pitch = clampf(pitch + event.relative.y * 0.0024, 0.16, 0.56)
	elif event.is_action_pressed("interact"):
		_interact()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		_open({"speaker": "流萤", "line": "教室门外通往学舍之园入口。", "ambient": true,
			"options": [{"label": "继续留在教室"}, {"label": "返回七区入口"}],
			"choose": func(index: int) -> Dictionary:
				if index == 1:
					_exit_lab()
				return {}})
		get_viewport().set_input_as_handled()

func _nearby() -> String:
	var nearest := ""
	var best := 1.52 * 1.52
	for id: String in POINTS:
		var distance := puppet.global_position.distance_squared_to(POINTS[id]["position"])
		if distance < best:
			nearest = id
			best = distance
	for id: String in pupil_nodes:
		var actor: Node3D = pupil_nodes[id]
		if actor.visible:
			var distance := puppet.global_position.distance_squared_to(actor.global_position)
			if distance < best:
				nearest = id
				best = distance
	return nearest

func _interact() -> void:
	var at := _nearby()
	match at:
		"door": _exit_lab()
		"demo": _open_lesson()
		"board", "cabinet": _open_inventory(at)
		_:
			if STUDENTS.has(at):
				_open_student(at)

func _exit_lab() -> void:
	_leaving = true
	puppet.controls_enabled = false
	GameSession.exit_tokiwadai_lab(puppet.health)

func _open(spec: Dictionary) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	puppet.desire = Vector3.ZERO
	puppet.controls_enabled = false
	puppet.play_motion("Idle", 1.0, 0.12)
	dialogue = StreetDialogue.new()
	if not spec.has("title"):
		spec["title"] = TITLE
	spec["roomy"] = true
	dialogue.setup(hud, hud.theme, spec, null)
	dialogue.closed.connect(func() -> void:
		dialogue = null
		if not _leaving:
			puppet.controls_enabled = true)

func _completed(key: String) -> bool:
	return key in GameSession.terminal_threads.day_record(GameSession.city_calendar.day_offset)["events"]

func _open_lesson() -> void:
	if _completed(LESSON_KEY):
		_open({"speaker": "流萤", "line": "今天的教研记录已经签收。黑板旁仍可以查看课程安排与器材清单。", "ambient": true})
		return
	var chapter: Dictionary = LESSON[current_slot]
	var options: Array[Dictionary] = []
	for text: String in chapter["options"]:
		options.append({"label": text})
	_open({"speaker": "流萤", "line": chapter["line"], "ambient": true, "options": options,
		"choose": _finish_lesson.bind(chapter)})

func _finish_lesson(index: int, chapter: Dictionary) -> Dictionary:
	if _completed(LESSON_KEY):
		return {"ok": false, "message": "今天的教研记录已经登记。"}
	var session := GameSession
	var date: int = session.city_calendar.day_offset
	var clock: Dictionary = session.city_calendar.snapshot()
	var slot: String = session.open_world_time_slot
	var inbox: Dictionary = session.terminal_threads.snapshot()
	var bonds: Dictionary = session.bonds.snapshot()
	var recent: Array = session.recent_city_events.duplicate()
	session.terminal_threads.day_record(date)["events"].append(LESSON_KEY)
	session.remember_city_event("常盘台理科教研")
	var id: String = chapter["student"]
	var gained := 0
	if not id.is_empty() and session.bonds.contact_available(id, session.public_story_day()):
		gained = session.bonds.add_delta(id, 2)
		if gained > 0:
			session.bonds.log_event(id, session.public_story_day(), gained, "常盘台理科教研")
	session.advance_city_time(int(chapter["minutes"]), false)
	if session._save_exploration(true) != OK:
		session.terminal_threads.restore(inbox)
		session.bonds.restore(bonds)
		session.city_calendar.restore(clock)
		session.open_world_time_slot = slot
		session.recent_city_events.assign(recent)
		return {"ok": false, "message": "这次记录没能保存，可以再试一次。"}
	refresh_time()
	var result: String = chapter["reply"][index]
	var favorite := "" if gained <= 0 else "　%s好感 +%d" % [STUDENTS[id]["name"], gained]
	return {"ok": true, "reply": result + "\n教研记录已登记" + favorite}

func _open_inventory(point: String) -> void:
	var report := "今日教研记录已登记。" if _completed(LESSON_KEY) else "今日教研记录待填写。"
	var stock := "器材清单　棱镜、天平、烧杯、量角器与护目镜。清点后擦净水槽。"
	var choice := [{"label": "查器材清单"}, {"label": "查看课程记录"}]
	_open({"speaker": "实验室值日记录", "title": "实验室台账", "ambient": true,
		"line": stock if point == "cabinet" else ("今日课程　光的折射与读数复测。\n" + report),
		"options": choice, "choose": func(index: int) -> Dictionary:
			return {"reply": stock if index == 0 else "光的折射与读数复测。\n" + report}})

func _open_student(id: String) -> void:
	var spec: Dictionary = STUDENTS[id]
	var actor: Node3D = pupil_nodes[id]
	var facing := puppet.global_position - actor.global_position
	actor.rotation.y = atan2(facing.x, facing.z)
	actor.play_motion("Talk", 1.0, 0.14)
	var evening := current_slot == "evening"
	var options: Array[Dictionary] = [{"label": "一起核对记录"}]
	var can_close := evening and id == "hokaze_junko" and not _completed(WINDOW_KEY)
	if can_close:
		options.append({"label": "关窗并整理讲义"})
	_open({"speaker": spec["name"], "portrait_id": id, "ambient": Protagonist.portrait() == null,
		"line": spec["evening" if evening else "day"], "options": options,
		"choose": func(index: int) -> Dictionary:
			if index == 1 and can_close:
				return _close_windows()
			return {"reply": spec["answer"]}})
	dialogue.closed.connect(func() -> void: actor.play_motion("Idle", 1.0, 0.14))

func _close_windows() -> Dictionary:
	var threads := GameSession.terminal_threads
	var before: Dictionary = threads.snapshot()
	threads.day_record(GameSession.city_calendar.day_offset)["events"].append(WINDOW_KEY)
	if GameSession._save_exploration(true) != OK:
		threads.restore(before)
		return {"ok": false, "message": "关窗记录没能保存，稍后再试。"}
	refresh_time()
	return {"reply": "润子扣好窗锁，压齐最后一叠讲义。今天收工了，流萤老师。"}
