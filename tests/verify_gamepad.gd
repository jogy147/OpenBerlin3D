extends SceneTree
## Headless-Test: jede Spielaktion hat eine Xbox-Taste (oder Trigger) und keine Taste ist doppelt belegt.
## Aufruf: godot --headless --path . --script tests/verify_gamepad.gd

const Controls = preload("res://scripts/gameplay/controls.gd")

func _init() -> void:
	Controls.install()
	var needed := ["ob_forward","ob_backward","ob_left","ob_right","ob_interact","ob_sprint","ob_jump","ob_action","ob_rob","ob_eat","ob_mission","ob_pause","ob_brake","ob_lights","ob_camera","ob_garage","ob_phone","ob_map","ob_weapon","ob_pickpocket"]
	var failed := 0
	var seen := {}
	for action in needed:
		var has_pad := false
		var pad_id := ""
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton:
				has_pad = true
				pad_id = "btn%d" % e.button_index
			elif e is InputEventJoypadMotion:
				has_pad = true
				pad_id = "axis%d_%d" % [e.axis, int(signf(e.axis_value))]
		if not has_pad:
			failed += 1
			push_error("GAMEPAD_TEST_FAIL: %s has no controller input" % action)
		elif seen.has(pad_id) and seen[pad_id] != action:
			failed += 1
			push_error("GAMEPAD_TEST_FAIL: %s and %s share %s" % [action, seen[pad_id], pad_id])
		else:
			seen[pad_id] = action
	if failed == 0:
		print("GAMEPAD_TEST_OK: %d actions mapped, no conflicts" % needed.size())
		quit(0)
	else:
		print("GAMEPAD_TEST_FAILED: %d" % failed)
		quit(1)
