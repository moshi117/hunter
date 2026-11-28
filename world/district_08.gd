extends "res://world/open_district_base.gd"

const Layout := preload("res://world/districts/d08/d08_layout.gd")
const LayoutScene := preload("res://world/districts/d08/d08_layout.tscn")
const Housing := preload("res://world/housing_manager.gd")
const FACULTY_HOME := "d08_faculty_home"

func _configure_district() -> void:
	district_id = 8
	district_name = "第八学区 · 老街与教职员住宅"
	district_short = "第八学区"
	district_subtitle = "老街 · 教职员住宅区"
	spawn_point = Layout.STATION_SPAWN
	station_point = Layout.STATION_SPAWN
	rng.seed = 808

func _build_environment() -> void:
	world_env_node = WorldEnvironment.new()
	world_env_node.environment = Environment.new()
	add_child(world_env_node)
	sun_light = DirectionalLight3D.new()
	sun_light.shadow_enabled = true
	add_child(sun_light)
	RegistryBase.apply_time_atmosphere(world_env_node, sun_light, "day", CC0)

func _build_world_geometry() -> void:
	art.add_child(LayoutScene.instantiate())

func _build_perimeter_walls() -> void:
	# The layout already includes its rectangular walkable perimeter.
	pass

func _populate_open_world() -> void:
	hub.add_static_poi(station_point, "station", "第八学区站")
	var home := Housing.property(FACULTY_HOME)
	var title := str(home["name"])
	var prompt := "回家 · " + title if GameSession.housing.owns(FACULTY_HOME) else "看房 · " + title
	add_portal(Layout.RESIDENCE_DOOR, title, prompt, _visit_faculty_home, "d9ad75")
	hub.add_anchor("d08_station", "第八学区站前", Vector3(4.2, 0.05, 44.0), true)
	hub.add_collectible("d08_old_street", "老街手绘导览", Vector3(5.8, 0.05, -28.0))

func _visit_faculty_home() -> void:
	if not GameSession.city_life_unlocked() and not GameSession.housing.owns(FACULTY_HOME):
		hub.show_toast("完成首日交接后，可来了解这套住宅。")
		return
	var home := Housing.property(FACULTY_HOME)
	GameSession.visit_home(home, Layout.RESIDENCE_DOOR + Vector3(-1.35, 0.05, 0.0))
