extends Control
## GTA-style 2D Berlin Radar Minimap (OpenBerlin3D 0.3):
## Shows real OSM roads, glowing purple/magenta A* GPS street route, U6 SEV yellow buses,
## Ampeln, Baustellen, enterable Spätis/Autohaus/Safehouse, Kiez-Werkstatt garages,
## flashing police + GTA VI search radius, AND live HP (green) & Armor (blue) bars below!

var world_manager: Node3D
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var traffic_cars: Array = []
var police_cars: Array = []
var remote_friends: Array = []
var gps_route := PackedVector3Array()
var mission_target := Vector3.ZERO
var has_target := false
var wanted_level := 0
var search_center := Vector3.ZERO
var search_radius := 0.0
var player_hp := 100.0
var player_armor := 0.0
var pulse := 0.0
var redraw_accum := 0.0
var cached_roads: Array = []
var last_road_cache_pos := Vector3(99999, 0, 99999)
const MAP_RANGE := 220.0

func _ready() -> void:
	custom_minimum_size = Vector2(220, 242)
	size = Vector2(220, 242)

func update_radar(
	wm: Node3D,
	p_pos: Vector3,
	p_yaw: float,
	cars: Array,
	pol_cars: Array,
	target_active: bool,
	target_pos: Vector3,
	route_pts: PackedVector3Array,
	wanted: int,
	s_center: Vector3,
	s_radius: float,
	hp: float,
	armor: float,
	delta: float,
	friends: Array = []
) -> void:
	world_manager = wm
	player_pos = p_pos
	player_yaw = p_yaw
	traffic_cars = cars
	police_cars = pol_cars
	remote_friends = friends
	has_target = target_active
	mission_target = target_pos
	gps_route = route_pts
	wanted_level = wanted
	search_center = s_center
	search_radius = s_radius
	player_hp = hp
	player_armor = armor
	pulse += delta * 6.0
	redraw_accum += delta
	if redraw_accum >= 0.08:
		redraw_accum = 0.0
		if world_manager and player_pos.distance_squared_to(last_road_cache_pos) > 400.0:
			cached_roads = world_manager.get_nearby_roads(player_pos, MAP_RANGE)
			last_road_cache_pos = player_pos
		queue_redraw()

func _radar_center() -> Vector2:
	return Vector2(size.x * 0.5, 108.0)

func _radar_radius() -> float:
	return 100.0

func _to_map(world_pt: Vector3) -> Vector2:
	var center := _radar_center()
	var radius := _radar_radius() - 3.0
	var rel := Vector2(world_pt.x - player_pos.x, world_pt.z - player_pos.z)
	return center + (rel / MAP_RANGE) * radius

func _draw() -> void:
	var center := _radar_center()
	var radius := _radar_radius()

	# Outer GTA rim (flashes blue/red when wanted)
	var rim_col := Color(0.24, 0.56, 0.96, 0.92)
	if wanted_level > 0:
		rim_col = Color(0.15, 0.45, 1.0, 0.95) if sin(pulse) >= 0.0 else Color(0.98, 0.18, 0.16, 0.95)
	draw_circle(center, radius + 3.5, rim_col)
	draw_circle(center, radius, Color(0.05, 0.08, 0.11, 0.92))

	# Compass rings
	draw_arc(center, radius * 0.5, 0, TAU, 36, Color(1, 1, 1, 0.07), 1.0)
	draw_string(ThemeDB.fallback_font, center + Vector2(-5, -radius + 14), "N", HORIZONTAL_ALIGNMENT_CENTER, -1, 12, Color(0.85, 0.92, 1.0, 0.78))

	# Real OSM roads
	if world_manager:
		for r in cached_roads:
			var pts: Array = r.pts
			var major: bool = r.type in ["primary", "secondary", "trunk"]
			var rcol := Color(0.48, 0.53, 0.60, 0.70) if major else Color(0.30, 0.34, 0.40, 0.46)
			var lw := 2.4 if major else 1.3
			for i in range(pts.size() - 1):
				var a := _to_map(pts[i])
				var b := _to_map(pts[i + 1])
				if a.distance_to(center) <= radius and b.distance_to(center) <= radius:
					draw_line(a, b, rcol, lw)

		# Glowing purple/magenta GTA A* GPS Route!
		if has_target and gps_route.size() >= 2:
			for i in range(gps_route.size() - 1):
				var a := _to_map(gps_route[i])
				var b := _to_map(gps_route[i + 1])
				if a.distance_to(center) <= radius and b.distance_to(center) <= radius:
					draw_line(a, b, Color(0.92, 0.24, 0.98, 0.92), 3.4)

		# Active Baustellen (orange dots)
		for c in world_manager.construction_sites:
			var cp := _to_map(c.pos)
			if cp.distance_to(center) <= radius - 5.0:
				draw_rect(Rect2(cp - Vector2(3, 3), Vector2(6, 6)), Color(0.98, 0.52, 0.08, 0.92))

		# Working Traffic Lights (red/green mini dots)
		for sig in world_manager.active_signals:
			var sp := _to_map(sig.pos)
			if sp.distance_to(center) <= radius - 5.0:
				draw_circle(sp, 2.0, Color(0.98, 0.16, 0.14) if sig.is_red else Color(0.14, 0.92, 0.32))

		# Enterable Shops (Gold=Bäcker, Cyan=Späti, Blau=TV-Laden, Rot=Waffen, Orange=Autohaus, Violett=Versteck)
		for sh in world_manager.shops:
			var shp := _to_map(sh.pos)
			if shp.distance_to(center) <= radius - 5.0:
				var st := String(sh.type)
				var scol := Color(0.18, 0.84, 1.0)
				match st:
					"baeckerei": scol = Color(0.98, 0.76, 0.22)
					"elektronik": scol = Color(0.24, 0.58, 1.0)
					"waffenladen": scol = Color(0.96, 0.22, 0.18)
					"autohaus": scol = Color(1.0, 0.58, 0.12)
					"safehouse": scol = Color(0.76, 0.42, 1.0)
				draw_circle(shp, 3.8, scol)

		# Green Kiez-Werkstatt repair garages
		for g in world_manager.garages:
			var gp := _to_map(g.pos)
			var off := gp - center
			if off.length() > radius - 8.0:
				gp = center + off.normalized() * (radius - 8.0)
			draw_circle(gp, 4.4, Color(0.12, 0.90, 0.48, 0.95))

	# GTA VI-style Wanted Search Circle around last known position
	if wanted_level > 0 and search_radius > 5.0:
		var sc := _to_map(search_center)
		if sc.distance_to(center) <= radius:
			var sr := minf((search_radius / MAP_RANGE) * radius, radius * 0.75)
			draw_arc(sc, sr, 0, TAU, 32, Color(0.98, 0.25, 0.22, 0.45), 1.8)

	# Civilian traffic + bright yellow U6 SEV Buses!
	for c in traffic_cars:
		if not is_instance_valid(c):
			continue
		var cp := _to_map(c.global_position)
		if cp.distance_to(center) <= radius - 4.0:
			if c.is_bus:
				draw_rect(Rect2(cp - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), Color(0.98, 0.82, 0.08, 0.98))
			else:
				draw_circle(cp, 2.1, Color(0.76, 0.80, 0.85, 0.70))

	# Flashing Police Patrol Cars
	var pcol := Color(0.18, 0.52, 1.0) if sin(pulse * 1.4) >= 0.0 else Color(1.0, 0.22, 0.18)
	for pc in police_cars:
		if not is_instance_valid(pc):
			continue
		var pp := _to_map(pc.global_position)
		var off := pp - center
		if off.length() > radius - 6.0:
			pp = center + off.normalized() * (radius - 6.0)
		draw_circle(pp, 4.2, pcol)

	# Connected Online Friends (bright glowing lime-cyan icons, clamped to rim so you always find them!)
	for fr in remote_friends:
		var fp := _to_map(fr.pos as Vector3)
		var off := fp - center
		if off.length() > radius - 7.0:
			fp = center + off.normalized() * (radius - 7.0)
		draw_circle(fp, 5.4, Color(0.16, 1.0, 0.72, 0.98))
		draw_circle(fp, 2.3, Color(0.02, 0.16, 0.10))

	# Active Mission / Custom GPS Waypoint
	if has_target:
		var mp := _to_map(mission_target)
		var off := mp - center
		if off.length() > radius - 7.0:
			mp = center + off.normalized() * (radius - 7.0)
		draw_circle(mp, 5.5 + sin(pulse) * 1.1, Color(0.98, 0.76, 0.12, 0.96))
		draw_circle(mp, 2.2, Color(0.12, 0.08, 0.02))

	# Player directional triangle
	var fwd := Vector2(-sin(player_yaw), -cos(player_yaw))
	var right := Vector2(cos(player_yaw), -sin(player_yaw))
	var tri := PackedVector2Array([
		center + fwd * 8.5,
		center - fwd * 5.5 + right * 5.2,
		center - fwd * 5.5 - right * 5.2,
	])
	draw_colored_polygon(tri, Color(0.98, 0.98, 1.0))

	# GTA Health (green) & Armor (blue) bars right under the radar!
	var bar_y := 218.0
	var bar_w := 98.0
	var hp_ratio := clampf(player_hp / 100.0, 0.0, 1.0)
	var ar_ratio := clampf(player_armor / 100.0, 0.0, 1.0)
	draw_rect(Rect2(10, bar_y, bar_w, 12), Color(0.08, 0.12, 0.10, 0.92))
	var hp_col := Color(0.16, 0.84, 0.36) if hp_ratio > 0.30 else Color(0.95, 0.22, 0.18)
	draw_rect(Rect2(11, bar_y + 1, (bar_w - 2) * hp_ratio, 10), hp_col)

	draw_rect(Rect2(112, bar_y, bar_w, 12), Color(0.08, 0.11, 0.16, 0.92))
	draw_rect(Rect2(113, bar_y + 1, (bar_w - 2) * ar_ratio, 10), Color(0.20, 0.64, 0.98))
