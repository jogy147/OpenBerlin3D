extends RefCounted
## Unified keyboard & Xbox/gamepad action bindings for OpenBerlin3D 0.3.

static func install() -> void:
	var bindings := {
		"ob_forward": [KEY_W, KEY_UP],
		"ob_backward": [KEY_S, KEY_DOWN],
		"ob_left": [KEY_A, KEY_LEFT],
		"ob_right": [KEY_D, KEY_RIGHT],
		"ob_interact": [KEY_E],
		"ob_sprint": [KEY_SHIFT],
		"ob_jump": [KEY_SPACE],
		"ob_action": [KEY_F],
		"ob_rob": [KEY_R],
		"ob_eat": [KEY_B],
		"ob_mission": [KEY_M],
		"ob_mission_prev": [KEY_N],
		"ob_pause": [KEY_ESCAPE],
		"ob_save": [KEY_F5],
		"ob_load": [KEY_F9],
		"ob_brake": [KEY_C, KEY_SPACE],
		"ob_lights": [KEY_L],
		"ob_radio": [KEY_Q],
		"ob_camera": [KEY_V],
		"ob_siren": [KEY_H],
		"ob_garage": [KEY_G],
		"ob_weather": [KEY_F2],
		"ob_gfx": [KEY_F3],
		"ob_perf": [KEY_F8],
		"ob_mute": [KEY_F4],
		"ob_multiplayer": [KEY_F6],
		"ob_chat": [KEY_T],
		"ob_map": [KEY_TAB],
		"ob_phone": [KEY_P],
		"ob_pickpocket": [KEY_O],
		"ob_weapon": [KEY_Y],
	}
	for action in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.20)
		for key in bindings[action]:
			var e := InputEventKey.new()
			e.physical_keycode = key
			if not InputMap.action_has_event(action, e):
				InputMap.action_add_event(action, e)

	var axes := {
		"ob_left": [JOY_AXIS_LEFT_X, -1.0],
		"ob_right": [JOY_AXIS_LEFT_X, 1.0],
		"ob_forward": [JOY_AXIS_LEFT_Y, -1.0],
		"ob_backward": [JOY_AXIS_LEFT_Y, 1.0],
		"ob_camera": [JOY_AXIS_TRIGGER_LEFT, 1.0],   # LT: Kamera wechseln (V)
		"ob_garage": [JOY_AXIS_TRIGGER_RIGHT, 1.0],  # RT: Garage (G)
	}
	for action in axes:
		var e := InputEventJoypadMotion.new()
		e.axis = axes[action][0]
		e.axis_value = axes[action][1]
		if not InputMap.action_has_event(action, e):
			InputMap.action_add_event(action, e)

	## Belegung: linker Stick = Laufen/Fahren, A = Interagieren, X = Aktion/Waffe,
	## Y = Springen, B = Bremsen/Aussteigen. Digitalkreuz = Handy, Karte, Waffe wechseln, Taschendiebstahl.
	var buttons := {
		"ob_interact": JOY_BUTTON_A,
		"ob_jump": JOY_BUTTON_Y,
		"ob_action": JOY_BUTTON_X,
		"ob_brake": JOY_BUTTON_B,
		"ob_eat": JOY_BUTTON_LEFT_SHOULDER,         # LB: Brötchen essen (B auf Tastatur)
		"ob_rob": JOY_BUTTON_RIGHT_SHOULDER,        # RB: Raub / Klauen (R auf Tastatur)
		"ob_sprint": JOY_BUTTON_LEFT_STICK,         # Stick-Klick: Sprint
		"ob_lights": JOY_BUTTON_RIGHT_STICK,        # Stick-Klick rechts: Blinklicht (L)
		"ob_mission": JOY_BUTTON_BACK,              # Back: Mission starten (M)
		"ob_pause": JOY_BUTTON_START,               # Start: Pause
		"ob_phone": JOY_BUTTON_DPAD_UP,             # Digitalkreuz oben: Handy (P)
		"ob_map": JOY_BUTTON_DPAD_DOWN,             # Digitalkreuz unten: Karte (Tab)
		"ob_weapon": JOY_BUTTON_DPAD_LEFT,          # Digitalkreuz links: Waffe wechseln (Y)
		"ob_pickpocket": JOY_BUTTON_DPAD_RIGHT,     # Digitalkreuz rechts: Taschendiebstahl (O)
	}
	for action in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = buttons[action]
		if not InputMap.action_has_event(action, e):
			InputMap.action_add_event(action, e)

static func movement() -> Vector2:
	return Input.get_vector("ob_left", "ob_right", "ob_forward", "ob_backward", 0.18)
