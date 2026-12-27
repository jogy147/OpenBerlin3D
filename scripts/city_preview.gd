extends Node3D
## 16-tile Berlin 3D City Preview with free-fly & ground inspection, plus one-click jump into gameplay.

const TILE_SIZE := 1000.0
var available: Dictionary = {}
var loaded: Dictionary = {}
var current_cell := Vector2i(9999, 9999)
var fly_mode := true
var anchor := Vector3(-3000.0, 260.0, -2000.0)
var yaw := 0.0
var pitch := -0.42
var fixture_mode := false
var last_import_error := ""
var camera: Camera3D
var avatar: Node3D
var status: Label

func _ready() -> void:
	var cfg_path := "res://art/data/tiles.json"
	if FileAccess.file_exists(cfg_path):
		var cfg: Variant = JSON.parse_string(FileAccess.get_file_as_string(cfg_path))
		if cfg is Dictionary and cfg.has("tiles"):
			for t in cfg.tiles:
				var glb := "res://assets/tiles/%s.glb" % t.id
				if ResourceLoader.exists(glb) or FileAccess.file_exists(glb):
					var cell := Vector2i(int(t.grid[0]), int(t.grid[1]))
					available[cell] = {"id": t.id, "name": t.name, "file": glb}
	if available.is_empty() and (ResourceLoader.exists("res://assets/tiles/fixture.glb") or FileAccess.file_exists("res://assets/tiles/fixture.glb")):
		fixture_mode = true
		available[Vector2i(-3, 2)] = {"id": "fixture", "name": "Künstlicher Testblock", "file": "res://assets/tiles/fixture.glb"}

	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.50, 0.68, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.84, 0.89, 0.96)
	env.ambient_light_energy = 0.68
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -35, 0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	add_child(sun)

	camera = Camera3D.new()
	camera.far = 3200
	camera.current = true
	add_child(camera)

	avatar = Node3D.new()
	add_child(avatar)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	body.mesh = capsule
	body.position.y = 0.9
	avatar.add_child(body)

	var hud := CanvasLayer.new()
	add_child(hud)
	var bar := ColorRect.new()
	bar.color = Color(0.03, 0.05, 0.08, 0.92)
	bar.size = Vector2(1280, 92)
	hud.add_child(bar)

	status = Label.new()
	status.position = Vector2(14, 10)
	status.add_theme_font_size_override("font_size", 16)
	hud.add_child(status)

	var play_btn := Button.new()
	play_btn.text = "Spielwelt starten (Alt-Tegel)"
	play_btn.position = Vector2(1010, 24)
	play_btn.custom_minimum_size = Vector2(248, 42)
	play_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/gameplay.tscn"))
	hud.add_child(play_btn)

	if not available.is_empty():
		var first: Vector2i = Vector2i(-3, 2) if available.has(Vector2i(-3, 2)) else available.keys()[0]
		anchor = Vector3(first.x * TILE_SIZE, 280.0, -first.y * TILE_SIZE + 220.0)
	_refresh_tiles()
	_update_camera()

func _cell() -> Vector2i:
	return Vector2i(roundi(anchor.x / TILE_SIZE), roundi(-anchor.z / TILE_SIZE))

func _refresh_tiles() -> void:
	var center := _cell()
	if center == current_cell:
		return
	current_cell = center
	for key in loaded.keys():
		if absi(key.x - center.x) > 1 or absi(key.y - center.y) > 1:
			loaded[key].queue_free()
			loaded.erase(key)
	for key in available.keys():
		if loaded.has(key) or absi(key.x - center.x) > 1 or absi(key.y - center.y) > 1:
			continue
		var desc: Dictionary = available[key]
		var model: Node3D = null
		if ResourceLoader.exists(desc.file):
			var packed := load(desc.file) as PackedScene
			if packed:
				model = packed.instantiate() as Node3D
		if model == null:
			var doc := GLTFDocument.new()
			var st := GLTFState.new()
			var err := doc.append_from_file(desc.file, st)
			if err != OK:
				last_import_error = "%s: %s" % [desc.id, error_string(err)]
				continue
			model = doc.generate_scene(st) as Node3D
		if model == null:
			continue
		add_child(model)
		model.position = Vector3(key.x * TILE_SIZE, 0, -key.y * TILE_SIZE)
		loaded[key] = model
	_update_status()

func _update_status() -> void:
	var source := "© OpenStreetMap-Mitwirkende · ODbL · openstreetmap.org/copyright"
	if fixture_mode:
		source = "TESTGEOMETRIE – zuerst tools/build_all.sh für die 24 Berlin-Kacheln ausführen"
	var district: String = available[current_cell].name if available.has(current_cell) else "außerhalb vorhandener Kacheln"
	status.text = "OPENBERLIN3D 0.3 STADTVORSCHAU | %s | %d/%d Kacheln geladen | %s\nWASD/Pfeile: bewegen · Q/E: Höhe · V: Boden/Flug · rechte Maustaste: Kamera\n%s" % [
		district, loaded.size(), available.size(), "Flug" if fly_mode else "Bodenansicht", source
	]

func _update_camera() -> void:
	avatar.visible = not fly_mode
	avatar.position = Vector3(anchor.x, 0.08, anchor.z)
	camera.rotation = Vector3(pitch, yaw, 0)
	if fly_mode:
		camera.position = anchor
	else:
		camera.position = avatar.position + Vector3(0, 3.8, 0) + Basis(Vector3.UP, yaw) * Vector3(0, 0, 6)
		camera.look_at(avatar.position + Vector3(0, 1.3, 0))

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw -= event.relative.x * 0.004
		pitch = clampf(pitch - event.relative.y * 0.004, -1.45, -0.05)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_V:
		fly_mode = not fly_mode
		anchor.y = 140 if fly_mode else 0
		_update_status()

func _process(delta: float) -> void:
	var direction := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	).limit_length()
	anchor += Basis(Vector3.UP, yaw) * Vector3(direction.x, 0, direction.y) * (120.0 if fly_mode else 6.0) * delta
	if fly_mode:
		anchor.y = clampf(anchor.y + (float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q))) * 90.0 * delta, 16, 950)
	_refresh_tiles()
	_update_camera()
