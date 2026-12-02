extends RefCounted

const CONFIG := preload("res://data/characters/firefly_locomotion.json")
const OPPOSITE_DOT := -0.95
const REVERSE_INPUT_DOT := 0.85
const MIN_FULL_STRIDE_RATIO := 0.9

enum Kind { NONE, BRAKE, PIVOT }

var kind := Kind.NONE
var time := 0.0
var duration := 0.0
var _start_speed: float
var _start_yaw: float
var _yaw_delta: float
var _before: Vector2
var _after: Vector2

func begin_brake(previous: Vector2, yaw: float) -> void:
	_begin(previous, yaw)
	kind = Kind.BRAKE
	duration = float(CONFIG.data["stop_duration"])

func begin_pivot(previous: Vector2, requested: Vector2, yaw: float) -> float:
	_begin(previous, yaw)
	kind = Kind.PIVOT
	duration = float(CONFIG.data["pivot_duration"])
	_after = requested.normalized()
	_yaw_delta = angle_difference(_start_yaw, atan2(_after.x, _after.y))
	return _yaw_delta

func _begin(previous: Vector2, yaw: float) -> void:
	time = 0.0
	_start_yaw = yaw
	_start_speed = previous.length()
	_before = previous.normalized()

func reset() -> void:
	kind = Kind.NONE

func follows_input(held: bool, requested: Vector2) -> bool:
	if kind == Kind.BRAKE:
		return requested.length_squared() < 0.001
	return held and requested.normalized().dot(_after) > REVERSE_INPUT_DOT

func finished() -> bool:
	return time >= duration - 0.00001

func advance(delta: float) -> Vector2:
	var previous := _travel(time)
	time = minf(time + delta, duration)
	# 每个物理帧走积分曲线的位移差，支撑脚与 Blender 的位移保持一致。
	return (_travel(time) - previous) / delta

func facing() -> float:
	if kind == Kind.BRAKE:
		return _start_yaw
	var start := float(CONFIG.data["pivot_face_begin"])
	var end := float(CONFIG.data["pivot_face_end"])
	var t := clampf((time - start) / (end - start), 0.0, 1.0)
	var turn := t * t * t * (10.0 + t * (-15.0 + 6.0 * t))
	return _start_yaw + _yaw_delta * turn

func _travel(seconds: float) -> Vector2:
	if kind == Kind.BRAKE:
		return _before * _brake(seconds, float(CONFIG.data["stop_brake_time"]), float(CONFIG.data["stop_brake_power"]))
	var stop := float(CONFIG.data["pivot_brake_time"])
	var launch_time := float(CONFIG.data["pivot_launch_time"])
	var elapsed := maxf(0.0, seconds - stop)
	var ramp := minf(elapsed, launch_time)
	var run_speed := float(CONFIG.data["run_speed"])
	var launch := run_speed * (0.5 * ramp * ramp / launch_time + elapsed - ramp)
	return _before * _brake(seconds, stop, float(CONFIG.data["pivot_brake_power"])) + _after * launch

func _brake(seconds: float, brake_time: float, power: float) -> float:
	var remaining := 1.0 - clampf(seconds / brake_time, 0.0, 1.0)
	return _start_speed * brake_time * (1.0 - pow(remaining, power + 1.0)) / (power + 1.0)
