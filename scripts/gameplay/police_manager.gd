extends Node3D
## OpenBerlin3D 0.3 Police Pursuit Manager:
## - Routes Berlin Patrol Cruisers along real OSM streets via A* RoadNavigator (instead of blindly ramming buildings!)
## - Switches to direct close-range intercept when within line-of-sight (< 38m)
## - Tracks GTA VI-style Last-Known-Position & Search Radius when breaking line of sight!

const CarScript = preload("res://scripts/gameplay/car.gd")
const PersonScript = preload("res://scripts/gameplay/person.gd")

var world_manager: Node3D
var road_nav: RefCounted
var patrol_cars: Array[CharacterBody3D] = []
var patrol_routes: Array = [] # Parallel array of {pts: PackedVector3Array, idx: int, timer: float}
var officers: Array[CharacterBody3D] = []
var contact_time := 0.0
var is_detected := false
var last_known_pos := Vector3.ZERO
var search_radius := 65.0

func initialize(wm: Node3D, nav: RefCounted = null) -> void:
	world_manager = wm
	road_nav = nav

func update_pursuit(delta: float, actor_pos: Vector3, wanted_level: int, in_car: bool, is_night: bool, inside_building: bool = false) -> Dictionary:
	var target_cars := clampi(wanted_level, 0, 4)
	var target_officers := clampi(wanted_level, 0, 3)

	while patrol_cars.size() < target_cars:
		_spawn_patrol_car(actor_pos, is_night)
	while patrol_cars.size() > target_cars:
		var removed: CharacterBody3D = patrol_cars.pop_back()
		if is_instance_valid(removed):
			removed.queue_free()
		if not patrol_routes.is_empty():
			patrol_routes.pop_back()

	while officers.size() < target_officers:
		_spawn_officer(actor_pos)
	while officers.size() > target_officers:
		var off: CharacterBody3D = officers.pop_back()
		if is_instance_valid(off):
			off.queue_free()

	if wanted_level == 0:
		contact_time = 0.0
		is_detected = false
		return {"detected": false, "caught": false, "player_dmg": 0.0}

	if inside_building:
		# Police wait outside on the street if you ducked into a Späti/Safehouse
		is_detected = false
		return {"detected": false, "caught": false, "player_dmg": 0.0}

	var detected := false
	var close := false
	var player_dmg := 0.0

	for i in range(patrol_cars.size()):
		var pc := patrol_cars[i]
		if not is_instance_valid(pc):
			continue
		var rdata: Dictionary = patrol_routes[i]
		pc.lights_on = true
		pc.siren_on = true
		var d := pc.global_position.distance_to(actor_pos)
		if d > 230.0:
			pc.global_position = _pick_pursuit_spawn(actor_pos, 68.0, 130.0)
			pc.speed = 6.0
			rdata.timer = 0.0

		var steer_target := actor_pos
		if d > 36.0 and road_nav != null:
			# Use real OSM road-network A* navigation to route around Berlin blocks!
			rdata.timer = float(rdata.timer) - delta
			if rdata.timer <= 0.0 or (rdata.pts as PackedVector3Array).is_empty():
				rdata.pts = road_nav.find_route(pc.global_position, actor_pos, 220)
				rdata.idx = 1
				rdata.timer = 2.4
			var rpts: PackedVector3Array = rdata.pts
			if rpts.size() >= 2:
				var idx: int = clampi(int(rdata.idx), 0, rpts.size() - 1)
				if pc.global_position.distance_to(rpts[idx]) < 12.0 and idx < rpts.size() - 1:
					idx += 1
					rdata.idx = idx
				steer_target = rpts[idx]

		var chase_speed := 17.5 + wanted_level * 3.1
		if d < 9.0:
			chase_speed = 5.0
		pc.drive_ai(steer_target, chase_speed, delta, false, d < 65.0)

		if d < 56.0:
			detected = true
			last_known_pos = actor_pos
		if d < (6.4 if in_car else 4.2):
			close = true

	for off in officers:
		if not is_instance_valid(off):
			continue
		var diff := actor_pos - off.global_position
		diff.y = 0.0
		var d := diff.length()
		if d > 135.0:
			off.global_position = _pick_pursuit_spawn(actor_pos, 26.0, 48.0)
			continue
		off.walk(diff.normalized() if d > 0.2 else Vector3.ZERO, 4.3 + wanted_level * 0.35, delta, false, d < 25.0)
		if d < 32.0:
			detected = true
			last_known_pos = actor_pos
		if d < 2.2:
			close = true
			if not in_car:
				player_dmg += 14.0 * delta

	is_detected = detected
	if detected:
		search_radius = 60.0 + wanted_level * 12.0
	else:
		search_radius = maxf(35.0, search_radius - delta * 1.5)

	contact_time = contact_time + delta if close else maxf(0.0, contact_time - delta * 1.5)
	var caught := contact_time >= 2.8
	if caught:
		contact_time = 0.0
		clear_all()
	return {"detected": detected, "caught": caught, "player_dmg": player_dmg}

func clear_all() -> void:
	for pc in patrol_cars:
		if is_instance_valid(pc):
			pc.queue_free()
	patrol_cars.clear()
	patrol_routes.clear()
	for off in officers:
		if is_instance_valid(off):
			off.queue_free()
	officers.clear()
	contact_time = 0.0
	is_detected = false

func _spawn_patrol_car(actor_pos: Vector3, is_night: bool) -> void:
	var pc := CarScript.new()
	pc.configure("berlin_patrol")
	pc.is_ai = true
	pc.is_police = true
	pc.siren_on = true
	pc.lights_on = is_night or true
	add_child(pc)
	var sp := _pick_pursuit_spawn(actor_pos, 58.0, 115.0)
	pc.global_position = sp
	var to_p := (actor_pos - sp)
	pc.rotation.y = atan2(-to_p.x, -to_p.z)
	patrol_cars.append(pc)
	patrol_routes.append({"pts": PackedVector3Array(), "idx": 0, "timer": 0.0})

func _spawn_officer(actor_pos: Vector3) -> void:
	var off := PersonScript.new()
	off.role = "officer"
	add_child(off)
	off.global_position = _pick_pursuit_spawn(actor_pos, 24.0, 46.0)
	officers.append(off)

func _pick_pursuit_spawn(actor_pos: Vector3, min_d: float, max_d: float) -> Vector3:
	if world_manager:
		var roads: Array = world_manager.get_nearby_roads(actor_pos, max_d)
		if not roads.is_empty():
			for _i in range(20):
				var r: Dictionary = roads[randi() % roads.size()]
				var pt: Vector3 = r.pts[randi() % r.pts.size()]
				var d := pt.distance_to(actor_pos)
				if d >= min_d and d <= max_d:
					return pt + Vector3(0, 0.15, 0)
	var ang := randf() * TAU
	var dist := randf_range(min_d, max_d)
	return actor_pos + Vector3(cos(ang) * dist, 0.15, sin(ang) * dist)
