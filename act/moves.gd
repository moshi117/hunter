extends RefCounted

const STYLES := ["徒手", "训练棍"]
const MOVES := [
	[
		{"windup": 0.075, "length": 0.25, "damage": 16, "reach": 2.0, "arc": 0.18, "push": 0.55, "stop": 0.030},
		{"windup": 0.10, "length": 0.30, "damage": 20, "reach": 2.25, "arc": 0.14, "push": 0.75, "stop": 0.039},
		{"windup": 0.13, "length": 0.43, "damage": 32, "reach": 2.65, "arc": -0.11, "push": 3.3, "stop": 0.066},
	],
	[
		{"windup": 0.13, "length": 0.34, "damage": 17, "reach": 3.15, "arc": 0.10, "push": 0.74, "stop": 0.035},
		{"windup": 0.15, "length": 0.39, "damage": 21, "reach": 3.35, "arc": -0.18, "push": 1.1, "stop": 0.047},
		{"windup": 0.17, "length": 0.47, "damage": 29, "reach": 3.60, "arc": -0.52, "push": 2.6, "stop": 0.070},
	],
]

const SPECIAL := [
	{
		"heavy": {"label": "上勾挑空", "clip": "RisingPunch", "windup": 0.14, "length": 0.49, "damage": 18, "reach": 2.2, "arc": 0.18, "push": 0.26, "stop": 0.046, "lift": 5.75, "jump_cancel": true},
		"branch": {"label": "转身回旋踢", "clip": "Roundhouse", "windup": 0.17, "length": 0.48, "damage": 29, "reach": 2.73, "arc": -0.28, "push": 2.45, "stop": 0.059},
		"air_1": {"label": "空中膝击", "clip": "AirKnee", "windup": 0.10, "length": 0.28, "damage": 18, "reach": 2.1, "arc": -0.04, "push": 0.29, "stop": 0.036, "lift": 1.95},
		"air_2": {"label": "空中横踢", "clip": "AirKick", "windup": 0.13, "length": 0.35, "damage": 24, "reach": 2.55, "arc": -0.22, "push": 0.88, "stop": 0.051, "lift": 1.25},
		"dive": {"label": "坠地肘击", "clip": "DiveElbow", "windup": 0.13, "length": 0.30, "damage": 30, "reach": 2.8, "arc": -1.0, "push": 1.48, "stop": 0.063, "dive": true},
		"counter": {"label": "滑步直拳", "clip": "StepPunch", "windup": 0.10, "length": 0.34, "damage": 22, "reach": 2.55, "arc": 0.13, "push": 1.2, "stop": 0.043, "drive": 11.8, "counter": true, "posture_damage": 48},
	},
	{
		"heavy": {"label": "低身横扫", "clip": "LowSweep", "windup": 0.20, "length": 0.54, "damage": 25, "reach": 3.65, "arc": -0.67, "push": 1.0, "stop": 0.053, "stun": 0.62},
		"branch": {"label": "转棍上挑", "clip": "StaffLift", "windup": 0.18, "length": 0.53, "damage": 20, "reach": 3.2, "arc": -0.15, "push": 0.34, "stop": 0.051, "lift": 5.65, "jump_cancel": true},
		"air_1": {"label": "空中突刺", "clip": "AirStaffThrust", "windup": 0.11, "length": 0.30, "damage": 19, "reach": 3.3, "arc": 0.25, "push": 0.35, "stop": 0.042, "lift": 1.82},
		"air_2": {"label": "空中转棍", "clip": "AirStaffSpin", "windup": 0.16, "length": 0.39, "damage": 25, "reach": 3.38, "arc": -0.59, "push": 0.85, "stop": 0.051, "lift": 1.28},
		"dive": {"label": "落地砸棍", "clip": "StaffPlunge", "windup": 0.15, "length": 0.36, "damage": 32, "reach": 3.4, "arc": -1.0, "push": 1.65, "stop": 0.070, "dive": true},
		"counter": {"label": "侧身回棍", "clip": "StaffReturn", "windup": 0.13, "length": 0.40, "damage": 24, "reach": 3.38, "arc": -0.27, "push": 1.23, "stop": 0.049, "drive": 10.0, "counter": true, "posture_damage": 50},
	},
]
