extends Node3D

func play_effect(id: String, at: Vector3) -> void:
	GameSession.audio.play_effect(id, at)

func play_impact_outcome(outcome: String, at: Vector3) -> void:
	if outcome in ["shield_break", "armor_shatter", "posture_broken"]:
		play_effect("shield_break", at)
