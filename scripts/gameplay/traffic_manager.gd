extends Node3D
## Living Berlin traffic (18 AI vehicles incl. 2-3 dedicated U6 SEV Yellow Double-Decker Buses,
## Grunewald SUVs & Bau-LKWs) + 28 pedestrians on real OSM roads/sidewalks + In-World Mission Contacts.
## Obeys real German traffic lights (Ampeln), slows down at Baustellen, stops at U6 SEV bus shelters,
## and handles real car-to-car crashes & pedestrian knockdown physics.

const CarScript = preload("res://scripts/gameplay/car.gd")
const PersonScript = preload("res://scripts/gameplay/person.gd")

const TARGET_TRAFFIC_CARS := 18
const TARGET_U6_BUSES := 3
const TARGET_PEDESTRIANS := 28
const CAR_SPAWN_MIN := 44.0
const CAR_SPAWN_MAX := 165.0
const CAR_DESPAWN_DIST := 215.0
const PED_SPAWN_MIN := 20.0
const PED_SPAWN_MAX := 92.0
const PED_DESPAWN_DIST := 120.0

const CIVILIAN_CLASSES := [
	"spree_compact", "spree_compact", "havel_sedan", "havel_sedan",
	"havel_taxi", "havel_taxi", "kiez_van", "grunewald_suv", "grunewald_suv",
	"pankow_coupe", "bau_kipper",
]

var world_manager: Node3D
var cars: Array[CharacterBody3D] = []
var pedestrians: Array[CharacterBody3D] = []
var ped_data: Array[Dictionary] = []
var contacts: Array[Dictionary] = [] # In-world NPC mission givers
var spawn_cooldown := 0.0
var impact_cooldown := 0.0
var night_mode := false

func initialize(wm: Node3D, initial_pos: Vector3) -> void:
	world_manager = wm
	# Starter fleet right near Alt-Tegel spawn: Kompakt, Taxi, Grunewald SUV, Pankow RS & U6 SEV Bus!
	var starter_ids := ["spree_compact", "havel_taxi", "grunewald_suv", "pankow_coupe", "berlin_bus_u6"]
	for i in range(starter_ids.size()):
		var car := CarScript.new()
		car.configure(starter_ids[i])
		car.authorized = (i == 0)
		car.is_ai = false
		add_child(car)
		var z_off := 10.0 + i * 11.5 + (4.5 if starter_ids[i] == "berlin_bus_u6" else 0.0)
		car.global_position = initial_pos + Vector3(4.8, 0.15, z_off)
		cars.append(car)

	# Spawn live U6 SEV buses cruising the streets immediately!
	for _b in range(2):
		_try_spawn_traffic_car(initial_pos, 32.0, CAR_SPAWN_MAX, "berlin_bus_u6")
	for _i in range(11):
		_try_spawn_traffic_car(initial_pos, 26.0, CAR_SPAWN_MAX)
	for _j in range(24):
		_try_spawn_pedestrian(initial_pos, 14.0, PED_SPAWN_MAX)
	_spawn_mission_contacts(initial_pos)

func _spawn_mission_contacts(initial_pos: Vector3) -> void:
	## Spawns visible Berlin NPC mission givers in the world (walk up + E to accept job!)
	var defs := [
		{"name": "Marco (Alt-Tegel)", "pos": initial_pos + Vector3(-5.5, 0.12, -5.0), "mission_idx": 0, "tint": Color(0.86, 0.44, 0.14)},
		{"name": "U6-Fahrdienstleiter", "pos": initial_pos + Vector3(8.0, 0.12, -8.5), "mission_idx": 12, "tint": Color(0.92, 0.74, 0.10)},
	]
	if world_manager and world_manager.tile_by_id.has("leopoldplatz"):
		var lp_cell: Vector2i = world_manager.tile_by_id["leopoldplatz"]
		var lp_pos: Vector3 = world_manager.cell_origin(lp_cell) + Vector3(12.0, 0.12, -8.0)
		defs.append({"name": "Kiez-Kontakt Leopoldplatz", "pos": lp_pos, "mission_idx": 13, "tint": Color(0.24, 0.72, 0.88)})
	if world_manager and world_manager.tile_by_id.has("kurt_schumacher"):
		var ks_cell: Vector2i = world_manager.tile_by_id["kurt_schumacher"]
		var ks_pos: Vector3 = world_manager.cell_origin(ks_cell) + Vector3(-14.0, 0.12, 10.0)
		defs.append({"name": "Bauleiter Kurt-Schumacher", "pos": ks_pos, "mission_idx": 14, "tint": Color(0.90, 0.36, 0.08)})

	if world_manager and world_manager.tile_by_id.has("hauptbahnhof"):
		var hbf_cell: Vector2i = world_manager.tile_by_id["hauptbahnhof"]
		var hbf_pos: Vector3 = world_manager.cell_origin(hbf_cell) + Vector3(-10.0, 0.12, 14.0)
		defs.append({"name": "Kurier-Disponent Hauptbahnhof", "pos": hbf_pos, "mission_idx": 16, "tint": Color(0.36, 0.62, 0.30)})

	if world_manager and world_manager.tile_by_id.has("leopoldplatz"):
		var lp2_cell: Vector2i = world_manager.tile_by_id["leopoldplatz"]
		var market_pos: Vector3 = world_manager.cell_origin(lp2_cell) + Vector3(-9.0, 0.12, 6.0)
		defs.append({"name": "Händler 'Kiste' (Schwarzmarkt)", "pos": market_pos, "mission_idx": -1, "kind": "market", "tint": Color(0.42, 0.30, 0.52)})

	for d in defs:
		var npc := PersonScript.new()
		npc.role = "citizen"
		npc.tint = d.tint
		add_child(npc)
		npc.global_position = d.pos
		# Glowing golden contact ring at NPC feet
		var ring := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.15
		cyl.bottom_radius = 1.15
		cyl.height = 0.08
		ring.mesh = cyl
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.82, 0.16)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.78, 0.12)
		mat.emission_energy_multiplier = 2.0
		ring.material_override = mat
		npc.add_child(ring)
		contacts.append({"npc": npc, "name": d.name, "pos": d.pos, "mission_idx": d.mission_idx, "kind": d.get("kind", "mission")})

func get_nearest_contact(pos: Vector3, max_dist: float = 3.6) -> Dictionary:
	for c in contacts:
		if is_instance_valid(c.npc) and c.npc.global_position.distance_to(pos) <= max_dist:
			return c
	return {}

func get_nearest_pedestrian(pos: Vector3, max_dist: float = 2.6) -> CharacterBody3D:
	## Nächster ansprechbarer Passant (nicht am Boden, nicht bereits im Gespräch).
	var best: CharacterBody3D = null
	var best_d := max_dist
	for ped in pedestrians:
		if is_instance_valid(ped) and not ped.knocked_down and not ped.talking:
			var d: float = ped.global_position.distance_to(pos)
			if d < best_d:
				best_d = d
				best = ped
	return best

func get_pedestrian_name(ped: CharacterBody3D) -> String:
	return ped.display_name if is_instance_valid(ped) else "Passant"

func calm_pedestrian_flee(ped: CharacterBody3D) -> void:
	var idx := pedestrians.find(ped)
	if idx >= 0 and idx < ped_data.size():
		ped_data[idx].flee = 7.5
		ped_data[idx].pause = 0.0

func spawn_player_vehicle(vid: String, near_pos: Vector3, yaw: float = 0.0) -> CharacterBody3D:
	var car := CarScript.new()
	car.configure(vid)
	car.authorized = true
	car.is_ai = false
	car.lights_on = night_mode
	add_child(car)
	car.global_position = near_pos + Vector3(0, 0.18, 0)
	car.rotation.y = yaw
	cars.append(car)
	return car

func update_city(delta: float, actor_pos: Vector3, player_car: CharacterBody3D, police_cars: Array, wanted_level: int, is_night: bool) -> Dictionary:
	night_mode = is_night
	impact_cooldown = maxf(0.0, impact_cooldown - delta)
	spawn_cooldown -= delta
	if spawn_cooldown <= 0.0:
		spawn_cooldown = 0.50
		var bus_count := 0
		for c in cars:
			if is_instance_valid(c) and c.is_bus and c.is_ai:
				bus_count += 1
		if bus_count < TARGET_U6_BUSES and cars.size() < TARGET_TRAFFIC_CARS + 2:
			_try_spawn_traffic_car(actor_pos, CAR_SPAWN_MIN, CAR_SPAWN_MAX, "berlin_bus_u6")
		elif cars.size() < TARGET_TRAFFIC_CARS:
			_try_spawn_traffic_car(actor_pos, CAR_SPAWN_MIN, CAR_SPAWN_MAX)
		if pedestrians.size() < TARGET_PEDESTRIANS:
			_try_spawn_pedestrian(actor_pos, PED_SPAWN_MIN, PED_SPAWN_MAX)

	_update_traffic_cars(delta, actor_pos, player_car)
	_update_pedestrians(delta, actor_pos, wanted_level)
	return _check_vehicle_impacts(player_car, police_cars)

func _check_vehicle_impacts(player_car: CharacterBody3D, police_cars: Array) -> Dictionary:
	var result := {"car_hit_dmg": 0.0, "hit_police": false, "peds_hit": 0}
	if player_car == null:
		return result

	var p_pos := player_car.global_position
	var p_spd: float = absf(player_car.speed)
	var p_fwd := -player_car.global_transform.basis.z
	var hit_r: float = maxf(2.4, player_car.vehicle_size.x * 0.95 + 1.1)

	# 1. Pedestrian knockdown
	if p_spd > 2.5:
		var ped_r_sq := (hit_r * 0.95) * (hit_r * 0.95)
		for i in range(pedestrians.size()):
			var npc := pedestrians[i]
			if not is_instance_valid(npc) or npc.knocked_down:
				continue
			var diff := npc.global_position - p_pos
			diff.y = 0.0
			if diff.length_squared() < ped_r_sq:
				var launch_dir := (p_fwd * 0.7 + diff.normalized() * 0.5).normalized()
				npc.knockdown(launch_dir, clampf(p_spd * 1.15, 6.0, 18.0))
				player_car.apply_crash_damage(3.5)
				result.peds_hit += 1
				trigger_panic_near(npc.global_position, 28.0)

	# 2. Car-to-car crashes (player car vs traffic cars, U6 buses & police cars)
	if p_spd > 3.2 and impact_cooldown <= 0.0:
		var all_other: Array[CharacterBody3D] = []
		all_other.append_array(cars)
		for pc in police_cars:
			if pc is CharacterBody3D:
				all_other.append(pc)
		for other in all_other:
			if other == player_car or not is_instance_valid(other):
				continue
			var diff: Vector3 = other.global_position - p_pos
			diff.y = 0.0
			var dist: float = diff.length()
			var min_sep: float = (player_car.vehicle_size.x + other.vehicle_size.x) * 0.5 + 1.05
			if dist < min_sep and dist > 0.05:
				var push_dir: Vector3 = diff / dist
				var dmg := clampf(p_spd * 1.35, 6.0, 34.0)
				player_car.apply_crash_damage(dmg, -push_dir * clampf(p_spd * 0.28, 2.0, 6.0))
				var other_push := 0.25 if other.is_bus else 0.65
				other.apply_crash_damage(dmg * 1.1, push_dir * clampf(p_spd * other_push, 3.0, 12.0))
				if not other.is_bus:
					other.rotate_y(randf_range(-0.45, 0.45))
				player_car.speed *= 0.42
				impact_cooldown = 0.45
				result.car_hit_dmg = dmg
				if other.is_police:
					result.hit_police = true
				trigger_panic_near(p_pos, 22.0)
				break

	return result

func _try_spawn_traffic_car(focus: Vector3, min_d: float, max_d: float, forced_vid: String = "") -> void:
	var roads: Array = world_manager.get_nearby_roads(focus, max_d)
	if roads.is_empty():
		return
	for _attempt in range(22):
		var road: Dictionary = roads[randi() % roads.size()]
		# U6 SEV buses prefer wider primary/secondary/tertiary streets!
		if forced_vid == "berlin_bus_u6" and float(road.width) < 7.5 and _attempt < 14:
			continue
		var pts: Array = road.pts
		if pts.size() < 2:
			continue
		var idx := randi() % (pts.size() - 1)
		var a: Vector3 = pts[idx]
		var b: Vector3 = pts[idx + 1]
		var pos := a.lerp(b, randf())
		var dist := pos.distance_to(focus)
		if dist < min_d or dist > max_d:
			continue
		var seg_dir := (b - a)
		seg_dir.y = 0.0
		if seg_dir.length() < 1.0:
			continue
		seg_dir = seg_dir.normalized()
		var dir_sign := 1 if (road.oneway or randf() > 0.5) else -1
		var travel_dir := seg_dir * float(dir_sign)
		var right_vec := Vector3(-travel_dir.z, 0.0, travel_dir.x)
		var lane_off := clampf(float(road.width) * 0.24, 1.4, 2.5)
		var spawn_p := pos + right_vec * lane_off + Vector3(0, 0.14, 0)

		var clear := true
		for other in cars:
			if is_instance_valid(other) and other.global_position.distance_to(spawn_p) < 14.0:
				clear = false
				break
		if not clear:
			continue

		var vid: String = forced_vid if not forced_vid.is_empty() else CIVILIAN_CLASSES[randi() % CIVILIAN_CLASSES.size()]
		var car := CarScript.new()
		var tint: Variant = null
		if vid not in ["havel_taxi", "berlin_bus_u6", "bau_kipper"]:
			tint = CarScript.TRAFFIC_PALETTE[randi() % CarScript.TRAFFIC_PALETTE.size()]
		car.configure(vid, tint)
		car.is_ai = true
		car.authorized = false
		car.ai_road_pts = pts
		car.ai_pt_idx = idx + 1 if dir_sign > 0 else idx
		car.ai_dir = dir_sign
		var base_spd := float(road.speed) * (0.72 if vid == "berlin_bus_u6" else randf_range(0.75, 1.05))
		car.ai_cruise_speed = clampf(base_spd, 7.5, car.max_speed * 0.65)
		car.ai_lane_offset = lane_off
		car.lights_on = night_mode
		add_child(car)
		car.global_position = spawn_p
		car.rotation.y = atan2(-travel_dir.x, -travel_dir.z)
		cars.append(car)
		return

func _update_traffic_cars(delta: float, focus: Vector3, player_car: CharacterBody3D) -> void:
	for i in range(cars.size() - 1, -1, -1):
		var car := cars[i]
		if not is_instance_valid(car):
			cars.remove_at(i)
			continue
		if car == player_car:
			continue
		var dist_player := car.global_position.distance_to(focus)
		if car.is_ai and dist_player > CAR_DESPAWN_DIST:
			car.queue_free()
			cars.remove_at(i)
			continue
		if not car.is_ai:
			car.idle(delta)
			continue

		if car.ai_road_pts.size() < 2:
			car.idle(delta)
			continue

		# U6 SEV Bus: briefly pauses at nearby Berlin bus stops (Haltestellen)!
		if car.is_bus:
			if car.bus_stop_wait > 0.0:
				car.bus_stop_wait -= delta
				car.drive_ai(car.global_position, 0.0, delta, true, false)
				continue
			elif car.bus_stop_wait < -0.05:
				car.bus_stop_wait = minf(0.0, car.bus_stop_wait + delta)
			else:
				for bs in world_manager.bus_stops:
					if car.global_position.distance_squared_to(bs.pos) < 81.0:
						car.bus_stop_wait = 3.8 # Wait 3.8s at U6 SEV stop
						break

		var target_pt: Vector3 = car.ai_road_pts[clampi(car.ai_pt_idx, 0, car.ai_road_pts.size() - 1)]
		var prev_idx: int = clampi(int(car.ai_pt_idx) - int(car.ai_dir), 0, car.ai_road_pts.size() - 1)
		var prev_pt: Vector3 = car.ai_road_pts[prev_idx]
		var seg := (target_pt - prev_pt)
		seg.y = 0.0
		var travel := seg.normalized() if seg.length() > 0.1 else -car.global_transform.basis.z
		var right_vec := Vector3(-travel.z, 0.0, travel.x)
		var lane_target: Vector3 = target_pt + right_vec * float(car.ai_lane_offset)

		if car.global_position.distance_to(lane_target) < 5.8:
			car.ai_pt_idx += car.ai_dir
			if car.ai_pt_idx >= car.ai_road_pts.size() or car.ai_pt_idx < 0:
				if not _pick_connecting_road(car):
					car.ai_dir = -car.ai_dir
					car.ai_pt_idx = clampi(car.ai_pt_idx + car.ai_dir * 2, 0, car.ai_road_pts.size() - 1)

		var blocked := false
		var fwd := -car.global_transform.basis.z
		# 1. Obey real German RED traffic lights (Ampeln)!
		if world_manager.is_red_light_ahead(car.global_position, fwd):
			blocked = true

		# 2. Avoid rear-ending other cars & player
		if not blocked:
			var safe_gap := 15.0 if car.is_bus else 11.5
			for other in cars:
				if other == car or not is_instance_valid(other):
					continue
				var diff := other.global_position - car.global_position
				var d := diff.length()
				if d < safe_gap and d > 0.1 and fwd.dot(diff / d) > 0.72:
					blocked = true
					break
		if not blocked and player_car == null:
			var diff_p := focus - car.global_position
			var dp := diff_p.length()
			if dp < 8.5 and dp > 0.1 and fwd.dot(diff_p / dp) > 0.68:
				blocked = true

		# 3. Slow down cleanly around Berlin Baustellen!
		var cruise: float = float(car.ai_cruise_speed)
		if not blocked and world_manager.is_near_construction(car.global_position, 18.0):
			cruise = minf(cruise, 5.2)

		car.drive_ai(lane_target, cruise, delta, blocked, false)
		if car.is_bus and car.bus_stop_wait <= 0.0 and car.bus_stop_wait > -0.05:
			for bs in world_manager.bus_stops:
				if car.global_position.distance_squared_to(bs.pos) < 81.0:
					car.bus_stop_wait = -14.0 # Cooldown before next stop
					break

func _pick_connecting_road(car: CharacterBody3D) -> bool:
	var roads: Array = world_manager.get_nearby_roads(car.global_position, 48.0)
	var pos := car.global_position
	var best_road: Dictionary = {}
	var best_idx := 0
	var best_dir := 1
	var best_d := 24.0
	for r in roads:
		if r.pts == car.ai_road_pts or r.pts.size() < 2:
			continue
		var d0: float = pos.distance_to(r.pts[0])
		if d0 < best_d:
			best_d = d0
			best_road = r
			best_idx = 1
			best_dir = 1
		if not r.oneway:
			var dn: float = pos.distance_to(r.pts[r.pts.size() - 1])
			if dn < best_d:
				best_d = dn
				best_road = r
				best_idx = r.pts.size() - 2
				best_dir = -1
	if best_road.is_empty():
		return false
	car.ai_road_pts = best_road.pts
	car.ai_pt_idx = best_idx
	car.ai_dir = best_dir
	car.ai_lane_offset = clampf(float(best_road.width) * 0.24, 1.4, 2.5)
	return true

func _try_spawn_pedestrian(focus: Vector3, min_d: float, max_d: float) -> void:
	var sidewalks: Array = world_manager.get_nearby_sidewalks(focus, max_d)
	if sidewalks.is_empty():
		return
	for _attempt in range(24):
		var path: Array = sidewalks[randi() % sidewalks.size()]
		if path.size() < 2:
			continue
		var idx := randi() % (path.size() - 1)
		var pos: Vector3 = path[idx].lerp(path[idx + 1], randf())
		var d := pos.distance_to(focus)
		if d < min_d or d > max_d:
			continue
		var npc := PersonScript.new()
		npc.role = "citizen"
		npc.tint = Color.from_hsv(randf(), randf_range(0.22, 0.65), randf_range(0.28, 0.72))
		add_child(npc)
		npc.global_position = pos + Vector3(0, 0.12, 0)
		pedestrians.append(npc)
		ped_data.append({
			"path": path,
			"idx": idx + 1,
			"dir": 1 if randf() > 0.5 else -1,
			"speed": randf_range(1.25, 2.05),
			"pause": 0.0,
			"flee": 0.0,
		})
		return

func trigger_panic_near(origin: Vector3, radius: float = 28.0) -> void:
	for i in range(pedestrians.size()):
		if is_instance_valid(pedestrians[i]) and pedestrians[i].global_position.distance_to(origin) < radius:
			ped_data[i].flee = 7.5
			ped_data[i].pause = 0.0

func _update_pedestrians(delta: float, focus: Vector3, wanted_level: int) -> void:
	for i in range(pedestrians.size() - 1, -1, -1):
		var npc := pedestrians[i]
		if not is_instance_valid(npc):
			pedestrians.remove_at(i)
			ped_data.remove_at(i)
			continue
		var dist_focus := npc.global_position.distance_to(focus)
		if dist_focus > PED_DESPAWN_DIST:
			npc.queue_free()
			pedestrians.remove_at(i)
			ped_data.remove_at(i)
			continue

		if npc.knocked_down or npc.talking:
			npc.walk(Vector3.ZERO, 0.0, delta, false, false)
			continue

		var info: Dictionary = ped_data[i]
		if wanted_level >= 2 and dist_focus < 20.0:
			info.flee = maxf(float(info.flee), 4.0)

		if float(info.flee) > 0.0:
			info.flee = float(info.flee) - delta
			var away := npc.global_position - focus
			away.y = 0.0
			if away.length() > 0.1:
				npc.walk(away.normalized(), 5.6, delta, false, false)
			continue

		if float(info.pause) > 0.0:
			info.pause = float(info.pause) - delta
			npc.walk(Vector3.ZERO, 0.0, delta, false, false)
			continue

		var path: Array = info.path
		var target: Vector3 = path[clampi(int(info.idx), 0, path.size() - 1)]
		var to_t := target - npc.global_position
		to_t.y = 0.0
		if to_t.length() < 1.3:
			info.idx = int(info.idx) + int(info.dir)
			if int(info.idx) >= path.size() or int(info.idx) < 0:
				info.dir = -int(info.dir)
				info.idx = clampi(int(info.idx) + int(info.dir) * 2, 0, path.size() - 1)
				if randf() < 0.25:
					info.pause = randf_range(1.5, 4.0)
			continue

		npc.walk(to_t.normalized(), float(info.speed), delta, false, false)

func get_nearest_car(pos: Vector3, max_dist: float = 5.4) -> CharacterBody3D:
	var best: CharacterBody3D = null
	var best_d := max_dist
	for c in cars:
		if not is_instance_valid(c):
			continue
		var lim := max_dist + (2.4 if c.is_bus else 0.0)
		var d := c.global_position.distance_to(pos)
		if d < best_d and d <= lim:
			best_d = d
			best = c
	return best
