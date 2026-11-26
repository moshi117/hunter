class_name EnemyArchetype
extends RefCounted

enum Kind {
	STRIKER = 0,
	GUARD = 1,
	RANGED = 2,
	BRUISER = 3,
	ELITE = 4,
}

const STRIKER := Kind.STRIKER
const GUARD := Kind.GUARD
const RANGED := Kind.RANGED
const BRUISER := Kind.BRUISER
const ELITE := Kind.ELITE

const DEFINITIONS := {
	STRIKER: {
		"id": "striker",
		"display_name": "机动护卫",
		"max_health": 56,
		"max_posture": 65.0,
		"move_speed": 2.85,
		"preferred_min_range": 0.0,
		"preferred_max_range": 0.0,
		"has_shield": false,
		"shield_damage_ratio": 1.0,
		"super_armor_on_charge": false,
		"token_priority": 1.0,
		"capsule_radius": 0.4,
		"capsule_height": 1.57,
		"body_scale": Vector3.ONE,
		"body_color": Color("657f96"),
		"head_color": Color("263a49"),
		"visor_color": Color("f89475"),
		"leg_color": Color("374c5a"),
		"attacks": [
			{
				"kind": "melee",
				"reach": 1.64,
				"arc": 0.39,
				"windup": 0.43,
				"recovery": 0.72,
				"damage": 10,
				"tone": Color("f4b972"),
				"super_armor": false,
			},
		],
	},
	GUARD: {
		"id": "guard",
		"display_name": "重型护卫",
		"max_health": 78,
		"max_posture": 85.0,
		"move_speed": 2.05,
		"preferred_min_range": 0.0,
		"preferred_max_range": 0.0,
		"has_shield": true,
		"shield_damage_ratio": 0.30,
		"super_armor_on_charge": false,
		"token_priority": 1.5,
		"capsule_radius": 0.4,
		"capsule_height": 1.57,
		"body_scale": Vector3.ONE,
		"body_color": Color("777466"),
		"head_color": Color("263a49"),
		"visor_color": Color("f89475"),
		"leg_color": Color("374c5a"),
		"shield_color": Color("b18a62"),
		"attacks": [
			{
				"kind": "melee",
				"reach": 2.25,
				"arc": -0.48,
				"windup": 0.62,
				"recovery": 0.87,
				"damage": 14,
				"tone": Color("fc926f"),
				"super_armor": false,
			},
		],
	},
	RANGED: {
		"id": "ranged",
		"display_name": "远程电击手",
		"max_health": 48,
		"max_posture": 50.0,
		"move_speed": 2.60,
		"preferred_min_range": 5.5,
		"preferred_max_range": 9.0,
		"has_shield": false,
		"shield_damage_ratio": 1.0,
		"super_armor_on_charge": false,
		"token_priority": 2.0,
		"capsule_radius": 0.38,
		"capsule_height": 1.55,
		"body_scale": Vector3(0.94, 0.98, 0.94),
		"body_color": Color("3f5f73"),
		"head_color": Color("1e2f3d"),
		"visor_color": Color("ff5252"),
		"leg_color": Color("2c3f4c"),
		"emitter_color": Color("5ee7ff"),
		"attacks": [
			{
				"kind": "ranged_shot",
				"reach": 12.0,
				"arc": 0.96,
				"windup": 0.95,
				"recovery": 1.15,
				"damage": 12,
				"tone": Color("ff4757"),
				"projectile_speed": 22.0,
				"super_armor": false,
			},
		],
	},
	BRUISER: {
		"id": "bruiser",
		"display_name": "重装突击手",
		"max_health": 115,
		"max_posture": 110.0,
		"move_speed": 1.95,
		"preferred_min_range": 0.0,
		"preferred_max_range": 0.0,
		"has_shield": false,
		"shield_damage_ratio": 1.0,
		"super_armor_on_charge": true,
		"token_priority": 2.5,
		"capsule_radius": 0.46,
		"capsule_height": 1.70,
		"body_scale": Vector3(1.16, 1.08, 1.16),
		"body_color": Color("5e454a"),
		"head_color": Color("2e2429"),
		"visor_color": Color("ff7847"),
		"leg_color": Color("3a3036"),
		"armor_color": Color("7d5956"),
		"attacks": [
			{
				"kind": "melee",
				"reach": 2.45,
				"arc": -0.35,
				"windup": 0.78,
				"recovery": 1.05,
				"damage": 20,
				"tone": Color("ff7847"),
				"super_armor": true,
			},
		],
	},
	ELITE: {
		"id": "elite",
		"display_name": "护卫队长",
		"max_health": 165,
		"max_posture": 135.0,
		"move_speed": 2.55,
		"preferred_min_range": 0.0,
		"preferred_max_range": 0.0,
		"has_shield": false,
		"shield_damage_ratio": 1.0,
		"super_armor_on_charge": true,
		"token_priority": 4.0,
		"capsule_radius": 0.46,
		"capsule_height": 1.82,
		"body_scale": Vector3(1.18, 1.22, 1.18),
		"body_color": Color("303a4b"),
		"head_color": Color("1e2533"),
		"visor_color": Color("ffb847"),
		"leg_color": Color("232c3b"),
		"armor_color": Color("4a576d"),
		"trim_color": Color("ffba52"),
		"attacks": [
			{
				"kind": "melee",
				"reach": 2.75,
				"arc": -0.45,
				"windup": 0.75,
				"recovery": 0.90,
				"damage": 22,
				"tone": Color("ff9f43"),
				"super_armor": true,
			},
			{
				"kind": "hazard_zone",
				"reach": 8.5,
				"arc": -1.0,
				"windup": 0.42,
				"recovery": 1.15,
				"damage": 18,
				"hazard_radius": 2.2,
				"hazard_delay": 0.90,
				"tone": Color("ff4757"),
				"super_armor": false,
			},
		],
	},
}

static func get_spec(kind: int) -> Dictionary:
	return DEFINITIONS.get(kind, DEFINITIONS[STRIKER])

static func get_display_name(kind: int) -> String:
	return str(get_spec(kind).get("display_name", "机动护卫"))

static func get_attacks(kind: int) -> Array:
	return get_spec(kind).get("attacks", DEFINITIONS[STRIKER]["attacks"])

static func get_primary_attack(kind: int) -> Dictionary:
	var attacks := get_attacks(kind)
	return attacks[0] if not attacks.is_empty() else DEFINITIONS[STRIKER]["attacks"][0]

static func compute_posture_damage(
	move: Dictionary,
	broke_shield: bool = false,
	blocked_by_shield: bool = false,
	shattered_armor: bool = false
) -> float:
	var base: float
	if move.has("posture_damage"):
		base = float(move["posture_damage"])
	else:
		var dmg := float(move.get("damage", 0))
		var push := float(move.get("push", 0.0))
		var lift := float(move.get("lift", 0.0))
		var stun := float(move.get("stun", 0.0))
		var is_counter := bool(move.get("counter", false))
		base = dmg * 0.65 + push * 5.0 + lift * 2.5 + stun * 18.0 + (28.0 if is_counter else 0.0)
	if blocked_by_shield:
		base *= 0.35
	elif broke_shield:
		base *= 1.35
	if shattered_armor:
		base *= 1.50
	return maxf(base, 0.0)
