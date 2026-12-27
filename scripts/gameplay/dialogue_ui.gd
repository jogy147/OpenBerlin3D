extends CanvasLayer
## Gesprächsfenster und Interaktions-Hinweis für NPCs.
## Bedienung: Tasten 1–4 oder Maus wählen eine Antwort, E/Leertaste/Enter = erste Antwort,
## Esc oder Gamepad B = Gespräch beenden.

signal choice_made(action: String, arg: Variant)
signal dialog_closed

var _open := false
var _current: Dictionary = {}
var _choice_buttons: Array[Button] = []
var _panel: PanelContainer
var _speaker: Label
var _text: RichTextLabel
var _choice_box: VBoxContainer
var _prompt: Label

func _ready() -> void:
	layer = 20

	_prompt = Label.new()
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_top = -150
	_prompt.offset_bottom = -124
	_prompt.offset_left = -320
	_prompt.offset_right = 320
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size", 17)
	_prompt.add_theme_color_override("font_color", Color(1.0, 0.92, 0.45))
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_prompt.add_theme_constant_override("outline_size", 4)
	_prompt.hide()
	add_child(_prompt)

	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -360
	_panel.offset_right = 360
	_panel.offset_top = -292
	_panel.offset_bottom = -14
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.08, 0.92)
	sb.border_color = Color(0.98, 0.84, 0.20)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.hide()
	add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)

	_speaker = Label.new()
	_speaker.add_theme_font_size_override("font_size", 18)
	_speaker.add_theme_color_override("font_color", Color(0.98, 0.84, 0.20))
	v.add_child(_speaker)

	_text = RichTextLabel.new()
	_text.bbcode_enabled = false
	_text.fit_content = true
	_text.custom_minimum_size = Vector2(680, 60)
	_text.add_theme_font_size_override("normal_font_size", 17)
	v.add_child(_text)

	_choice_box = VBoxContainer.new()
	_choice_box.add_theme_constant_override("separation", 4)
	v.add_child(_choice_box)

func is_open() -> bool:
	return _open

## Zeigt einen Hinweis über dem Spieler, z. B. "[E] Mit Gerda reden".
func set_prompt(text: String) -> void:
	if _open or text == "":
		_prompt.hide()
		return
	_prompt.text = text
	_prompt.show()

func show_dialog(d: Dictionary) -> void:
	_open = true
	_current = d
	_prompt.hide()
	_panel.show()
	_speaker.text = String(d.get("speaker", ""))
	var lines: Array = d.get("lines", [])
	_text.text = "\n".join(PackedStringArray(lines))
	_text.visible_ratio = 0.0
	create_tween().tween_property(_text, "visible_ratio", 1.0, 0.45)
	_rebuild_choices(d.get("choices", []))

func close() -> void:
	if not _open:
		return
	_open = false
	_current = {}
	_panel.hide()
	emit_signal("dialog_closed")

func _rebuild_choices(choices: Array) -> void:
	for b in _choice_buttons:
		b.queue_free()
	_choice_buttons.clear()
	if choices.is_empty():
		choices = [{"label": "Weiter", "action": "close"}]
	for i in range(mini(choices.size(), 4)):
		var c: Dictionary = choices[i]
		var btn := Button.new()
		btn.text = "[%d]  %s" % [i + 1, String(c.get("label", "..."))]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.focus_mode = Control.FOCUS_NONE
		btn.custom_minimum_size = Vector2(0, 30)
		btn.pressed.connect(_choose.bind(c))
		_choice_box.add_child(btn)
		_choice_buttons.append(btn)

func _choose(c: Dictionary) -> void:
	var action := String(c.get("action", "close"))
	if c.has("next"):
		show_dialog(c["next"])
	else:
		close()
	if action != "" and action != "close":
		emit_signal("choice_made", action, c.get("arg", null))

func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var idx := -1
		match event.keycode:
			KEY_1: idx = 0
			KEY_2: idx = 1
			KEY_3: idx = 2
			KEY_4: idx = 3
			KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: idx = 0
			KEY_ESCAPE:
				close()
				get_viewport().set_input_as_handled()
				return
		if idx >= 0:
			_pick(idx)
			get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		if event.button_index == JOY_BUTTON_A:
			_pick(0)
			get_viewport().set_input_as_handled()
		elif event.button_index == JOY_BUTTON_B:
			close()
			get_viewport().set_input_as_handled()

func _pick(idx: int) -> void:
	var choices: Array = _current.get("choices", [])
	if choices.is_empty():
		close()
		return
	if idx < choices.size():
		_choose(choices[idx])
