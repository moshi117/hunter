extends RefCounted

const Rules := preload("res://turn_based/battle_rules.gd")

static func win(scene: Node) -> bool:
	for _turn in 12:
		if scene.battle.phase != Rules.Phase.PLAYER:
			return scene.battle.phase == Rules.Phase.WON and is_instance_valid(scene.result_layer)
		var slot := 0
		if scene.battle.armored:
			slot = 1
		elif scene.command_buttons.size() == 4:
			slot = 3 if not scene.command_buttons[3].disabled else 2
		scene.command_buttons[slot].pressed.emit()
		for _frame in 240:
			if not scene.get("_busy"):
				break
			await scene.get_tree().process_frame
		if scene.get("_busy"):
			return false
	return false
