extends Control
## Interactive Fullscreen 33-Tile Berlin City Map (Tab) for OpenBerlin3D 0.3.
## Displays all 33 Berlin districts (Alt-Tegel bis Mitte), loaded roads,
## glowing purple A* GPS route, Spätis, Autohaus, Safehouse, Garages, U6 SEV Buses & Police.
## Left-Click anywhere on the map to set a custom GPS waypoint; Right-Click to clear!

var world_manager: Node3D
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var traffic_cars: Array = []
var police_cars: Array = []
var remote_friends: Array = []
var gps_route := PackedVector3Array()
var target_pos := Vector3.ZERO
var has_target := false

signal custom_waypoint_set(world_pos: Vector3)
signal custom_waypoint_cleared()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()

func refresh(wm: Node3D, p_pos: Vector3, p_yaw: float, cars: Array, pol: Array, t_active: bool, t_pos: Vector3, route: PackedVector3Array, friends: Array = []) -> void:
	world_manager = wm
	player_pos = p_pos
	player_yaw = p_yaw
	traffic_cars = cars
	police_cars = pol
	remote_friends = friends
	has_target = t_active
	target_pos = t_pos
	gps_route = route
	if visible:
		queue_redraw()

func _map_rect() -> Rect2:
	var pad := 48.0
	return Rect2(pad, pad + 26.0, size.x - pad * 2.0, size.y - pad * 2.0 - 44.0)

func _world_bounds() -> Dictionary:
	# Covers full 33-tile Berlin map (Alt-Tegel bis Mitte): x in [-3500, 5500], z in [-2500, 6500]
	return {"min_x": -3600.0, "max_x": 5600.0, "min_z": -2600.0, "max_z": 6600.0}

func _world_to_screen(p: Vector3) -> Vector2:
	var r := _map_rect()
	var b := _world_bounds()
	var sx: float = (p.x - float(b.min_x)) / (float(b.max_x) - float(b.min_x))
	var sy: float = (p.z - float(b.min_z)) / (float(b.max_z) - float(b.min_z))
	return Vector2(r.position.x + sx * r.size.x, r.position.y + sy * r.size.y)

func _screen_to_world(sp: Vector2) -> Vector3:
	var r := _map_rect()
	var b := _world_bounds()
	var ux := clampf((sp.x - r.position.x) / maxf(r.size.x, 1.0), 0.0, 1.0)
	var uy := clampf((sp.y - r.position.y) / maxf(r.size.y, 1.0), 0.0, 1.0)
	return Vector3(lerpf(b.min_x, b.max_x, ux), 0.2, lerpf(b.min_z, b.max_z, uy))

func _gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var wp := _screen_to_world(event.position)
			emit_signal("custom_waypoint_set", wp)
			queue_redraw()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			emit_signal("custom_waypoint_cleared")
			queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.08, 0.93))
	var r := _map_rect()
	draw_rect(r, Color(0.07, 0.10, 0.14, 0.96))
	draw_rect(r, Color(0.28, 0.56, 0.92, 0.85), false, 2.0)

	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(r.position.x, r.position.y - 14), "OPENBERLIN3D 0.5 · STADTKARTE (33 BERLIN-KACHELN · ALT-TEGEL BIS MITTE)", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.95, 0.97, 1.0))
	draw_string(font, Vector2(r.position.x, r.end.y + 24), "Linksklick: GPS  |  Rechtsklick: Löschen  ·  Gold=Bäcker  Cyan=Späti  Blau=TV-Laden  Rot=Waffen  Orange=Autohaus  Grün=Werkstatt  Violett=Versteck  Gelb=U6 SEV", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.76, 0.84, 0.92))

	if world_manager == null:
		return

	# Draw all 33 district tiles with clean labels
	for cell in world_manager.tile_catalog.keys():
		var desc: Dictionary = world_manager.tile_catalog[cell]
		var orig: Vector3 = world_manager.cell_origin(cell)
		var p0 := _world_to_screen(orig + Vector3(-500, 0, -500))
		var p1 := _world_to_screen(orig + Vector3(500, 0, 500))
		var tr := Rect2(p0, p1 - p0)
		var is_loaded: bool = world_manager.loaded_nodes.has(cell)
		draw_rect(tr, Color(0.12, 0.18, 0.25, 0.90) if is_loaded else Color(0.09, 0.12, 0.16, 0.75))
		draw_rect(tr, Color(0.26, 0.36, 0.48, 0.55), false, 1.0)
		draw_string(font, tr.position + Vector2(6, 16), String(desc.name).left(22), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.75, 0.86, 0.96, 0.85))

	# Draw loaded OSM roads
	for g in world_manager.loaded_graphs.values():
		for road in g.roads:
			var pts: Array = road.pts
			var major: bool = road.type in ["primary", "secondary", "trunk"]
			var col := Color(0.55, 0.62, 0.70, 0.75) if major else Color(0.32, 0.38, 0.46, 0.40)
			for i in range(pts.size() - 1):
				draw_line(_world_to_screen(pts[i]), _world_to_screen(pts[i + 1]), col, 1.8 if major else 1.0)

	# Glowing purple A* GPS Route
	if has_target and gps_route.size() >= 2:
		for i in range(gps_route.size() - 1):
			draw_line(_world_to_screen(gps_route[i]), _world_to_screen(gps_route[i + 1]), Color(0.95, 0.26, 1.0, 0.95), 3.6)

	# Garages, Shops, Baustellen, U6 Buses, Police
	for g in world_manager.garages:
		draw_circle(_world_to_screen(g.pos), 6.0, Color(0.12, 0.90, 0.48))
	for s in world_manager.shops:
		var st := String(s.type)
		var scol := Color(0.18, 0.84, 1.0)
		match st:
			"baeckerei": scol = Color(0.98, 0.76, 0.22)
			"elektronik": scol = Color(0.24, 0.58, 1.0)
			"waffenladen": scol = Color(0.96, 0.22, 0.18)
			"autohaus": scol = Color(1.0, 0.58, 0.12)
			"safehouse": scol = Color(0.76, 0.40, 1.0)
		draw_circle(_world_to_screen(s.pos), 5.5, scol)
	for c in traffic_cars:
		if is_instance_valid(c) and c.is_bus:
			var bp := _world_to_screen(c.global_position)
			draw_rect(Rect2(bp - Vector2(4.5, 4.5), Vector2(9, 9)), Color(0.98, 0.82, 0.08))
	for pc in police_cars:
		if is_instance_valid(pc):
			draw_circle(_world_to_screen(pc.global_position), 5.5, Color(0.22, 0.54, 1.0))

	# Connected Online Friends with name labels!
	for fr in remote_friends:
		var fp := _world_to_screen(fr.pos as Vector3)
		draw_circle(fp, 7.2, Color(0.16, 1.0, 0.72))
		draw_circle(fp, 3.2, Color(0.02, 0.18, 0.12))
		draw_string(font, fp + Vector2(10, 4), String(fr.name), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.32, 1.0, 0.78))

	if has_target:
		var tp := _world_to_screen(target_pos)
		draw_circle(tp, 8.0, Color(0.98, 0.78, 0.14))
		draw_circle(tp, 3.5, Color(0.12, 0.08, 0.02))

	# Player Marker
	var pp := _world_to_screen(player_pos)
	draw_circle(pp, 7.5, Color(1, 1, 1))
	draw_circle(pp, 4.0, Color(0.16, 0.58, 1.0))
