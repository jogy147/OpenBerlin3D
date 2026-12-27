extends CharacterBody3D
## Detailed 9-class Berlin vehicle (incl. U6 SEV Double-Decker Bus, Grunewald SUV & Bau-LKW)
## with animated wheels/steering/doors, suspension roll, turbo/armor tuning, real tree/wall/car
## crash damage + rising engine smoke + breakdown, headlights, brake lights, and patrol/amber strobes.

const VEHICLE_CLASSES := {
	"spree_compact": {"name": "Spree 3 Kompakt", "max_speed": 26.0, "accel": 10.5, "handling": 1.65, "wheel_r": 0.33, "size": Vector3(1.82, 1.45, 4.18), "color": Color(0.14, 0.34, 0.56)},
	"havel_sedan":   {"name": "Havel GT Limousine", "max_speed": 31.0, "accel": 12.0, "handling": 1.50, "wheel_r": 0.35, "size": Vector3(1.88, 1.48, 4.68), "color": Color(0.19, 0.21, 0.25)},
	"havel_taxi":    {"name": "Berliner Taxi", "max_speed": 29.0, "accel": 11.2, "handling": 1.55, "wheel_r": 0.35, "size": Vector3(1.88, 1.58, 4.68), "color": Color(0.86, 0.80, 0.66)},
	"kiez_van":      {"name": "Kiez-Transporter", "max_speed": 23.0, "accel": 8.0, "handling": 1.25, "wheel_r": 0.37, "size": Vector3(2.00, 2.08, 5.05), "color": Color(0.87, 0.88, 0.89)},
	"pankow_coupe":  {"name": "Pankow RS Sportcoupé", "max_speed": 39.0, "accel": 16.0, "handling": 1.82, "wheel_r": 0.35, "size": Vector3(1.94, 1.32, 4.46), "color": Color(0.70, 0.09, 0.11)},
	"berlin_patrol": {"name": "Streifenwagen Berlin", "max_speed": 35.0, "accel": 14.5, "handling": 1.68, "wheel_r": 0.35, "size": Vector3(1.90, 1.60, 4.72), "color": Color(0.76, 0.79, 0.83)},
	"grunewald_suv": {"name": "Grunewald X5 SUV", "max_speed": 33.5, "accel": 13.0, "handling": 1.48, "wheel_r": 0.41, "size": Vector3(2.04, 1.86, 4.88), "color": Color(0.11, 0.13, 0.16)},
	"bau_kipper":    {"name": "Berliner Bau-LKW", "max_speed": 22.0, "accel": 7.2, "handling": 1.15, "wheel_r": 0.46, "size": Vector3(2.26, 2.65, 6.40), "color": Color(0.86, 0.36, 0.06)},
	"berlin_bus_u6": {"name": "U6 SEV Linienbus", "max_speed": 21.5, "accel": 6.6, "handling": 1.05, "wheel_r": 0.50, "size": Vector3(2.54, 3.65, 11.40), "color": Color(0.94, 0.74, 0.08)},
}

const TRAFFIC_PALETTE := [
	Color(0.13, 0.32, 0.54), Color(0.62, 0.12, 0.14), Color(0.22, 0.24, 0.28),
	Color(0.82, 0.83, 0.84), Color(0.14, 0.38, 0.24), Color(0.46, 0.34, 0.20),
	Color(0.28, 0.16, 0.38), Color(0.76, 0.44, 0.12), Color(0.10, 0.11, 0.13),
]

var vehicle_id := "spree_compact"
var display_name := "Spree 3 Kompakt"
var max_speed := 26.0
var accel := 10.5
var handling := 1.60
var wheel_radius := 0.34
var vehicle_size := Vector3(1.82, 1.45, 4.18)
var speed := 0.0
var steer_angle := 0.0
var wheel_spin := 0.0
var lateral_vel := 0.0
var controlled := false
var is_ai := false
var is_police := false
var is_bus := false
var is_truck := false
var authorized := false
var integrity := 100.0
var turbo_tuned := false
var armor_plated := false
var body_color := Color(0.14, 0.34, 0.56)
var lights_on := false
var siren_on := false
var door_open_timer := 0.0
var siren_phase := 0.0
var crash_cooldown := 0.0
var last_crash_damage := 0.0
var last_hit_label := ""
var knock_vel := Vector3.ZERO
var smoke_time := 0.0
var nitro_charge := 100.0
var nitro_active := false
var is_drifting := false

# Node references for live 3D animation
var visual: Node3D
var body_node: Node3D
var steer_nodes: Array[Node3D] = []
var wheel_nodes: Array[Node3D] = []
var door_l: Node3D
var headlight_beam: SpotLight3D
var siren_light: OmniLight3D
var lightbar_blue: MeshInstance3D
var lightbar_red: MeshInstance3D
var smoke_puffs: Array[MeshInstance3D] = []
var smoke_mat: StandardMaterial3D

# AI road state
var ai_road_pts: Array = []
var ai_pt_idx := 0
var ai_dir := 1
var ai_cruise_speed := 11.0
var ai_lane_offset := 1.85
var bus_stop_wait := 0.0

func configure(vid: String, custom_tint: Variant = null) -> void:
	vehicle_id = vid if VEHICLE_CLASSES.has(vid) else "spree_compact"
	var cfg: Dictionary = VEHICLE_CLASSES[vehicle_id]
	display_name = cfg.name
	max_speed = cfg.max_speed
	accel = cfg.accel
	handling = cfg.handling
	wheel_radius = cfg.wheel_r
	vehicle_size = cfg.size
	is_police = vehicle_id == "berlin_patrol"
	is_bus = vehicle_id == "berlin_bus_u6"
	is_truck = vehicle_id == "bau_kipper"
	body_color = custom_tint if custom_tint is Color else cfg.color

func apply_turbo_upgrade() -> void:
	if not turbo_tuned:
		turbo_tuned = true
		max_speed *= 1.22
		accel *= 1.25
		handling *= 1.08

func apply_armor_upgrade() -> void:
	armor_plated = true
	integrity = 100.0

func _ready() -> void:
	var cfg: Dictionary = VEHICLE_CLASSES.get(vehicle_id, VEHICLE_CLASSES["spree_compact"])
	vehicle_size = cfg.size
	collision_layer = 2
	collision_mask = 1 | 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(vehicle_size.x, vehicle_size.y * 0.86, vehicle_size.z)
	shape.shape = box
	shape.position.y = vehicle_size.y * 0.48
	add_child(shape)

	_load_or_build_visual(vehicle_size)
	_setup_lights(vehicle_size)
	_setup_smoke(vehicle_size)

func _load_glb_scene(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			return packed.instantiate() as Node3D
	if FileAccess.file_exists(path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(path, st) == OK:
			return doc.generate_scene(st) as Node3D
	return null

func _load_or_build_visual(sz: Vector3) -> void:
	var glb_path := "res://assets/vehicles/%s.glb" % vehicle_id
	visual = _load_glb_scene(glb_path)
	if visual == null:
		visual = _load_glb_scene("res://assets/vehicles/spree_compact.glb")
	if visual == null:
		visual = _build_detailed_fallback(sz)
	add_child(visual)

	body_node = visual.find_child("Body", true, false) as Node3D
	if body_node == null:
		body_node = visual
	door_l = visual.find_child("Door_L", true, false) as Node3D
	for sname in ["Steer_FL", "Steer_FR"]:
		var sn := visual.find_child(sname, true, false) as Node3D
		if sn:
			steer_nodes.append(sn)
	for wname in ["Wheel_FL", "Wheel_FR", "Wheel_RL", "Wheel_RR"]:
		var wn := visual.find_child(wname, true, false) as Node3D
		if wn:
			wheel_nodes.append(wn)
	lightbar_blue = visual.find_child("Lightbar_Blue", true, false) as MeshInstance3D
	lightbar_red = visual.find_child("Lightbar_Red", true, false) as MeshInstance3D

	if vehicle_id not in ["havel_taxi", "berlin_patrol", "berlin_bus_u6", "bau_kipper"]:
		apply_paint(body_color)

func _build_detailed_fallback(sz: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "VehicleRoot"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var m_paint := StandardMaterial3D.new()
	m_paint.albedo_color = body_color
	m_paint.roughness = 0.25
	var m_glass := StandardMaterial3D.new()
	m_glass.albedo_color = Color(0.08, 0.14, 0.20)
	_add_mesh_box(body, "ChassisLower", Vector3(0, sz.y * 0.42, 0), Vector3(sz.x, sz.y * 0.55, sz.z), m_paint)
	_add_mesh_box(body, "CabinGlass", Vector3(0, sz.y * 0.78, 0.10), Vector3(sz.x * 0.88, sz.y * 0.40, sz.z * 0.62), m_glass)
	return root

func _add_mesh_box(parent: Node3D, n: String, pos: Vector3, dim: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	var b := BoxMesh.new()
	b.size = dim
	mi.mesh = b
	mi.position = pos
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _setup_lights(sz: Vector3) -> void:
	headlight_beam = SpotLight3D.new()
	headlight_beam.position = Vector3(0, minf(sz.y * 0.48, 0.92), -sz.z * 0.49)
	headlight_beam.spot_range = 38.0
	headlight_beam.spot_angle = 40.0
	headlight_beam.light_energy = 2.8
	headlight_beam.light_color = Color(1.0, 0.96, 0.86)
	headlight_beam.visible = false
	add_child(headlight_beam)

	if is_police or is_truck:
		siren_light = OmniLight3D.new()
		siren_light.position = Vector3(0, sz.y + 0.35, 0.0 if is_police else -sz.z * 0.28)
		siren_light.omni_range = 15.0 if is_police else 10.0
		siren_light.light_energy = 3.2 if is_police else 2.0
		siren_light.light_color = Color(0.15, 0.45, 1.0) if is_police else Color(1.0, 0.60, 0.05)
		siren_light.visible = false
		add_child(siren_light)

func _setup_smoke(sz: Vector3) -> void:
	smoke_mat = StandardMaterial3D.new()
	smoke_mat.albedo_color = Color(0.65, 0.65, 0.68, 0.55)
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sm := SphereMesh.new()
	sm.radius = 0.36
	sm.height = 0.72
	sm.radial_segments = 7
	sm.rings = 4
	for _i in range(4):
		var puff := MeshInstance3D.new()
		puff.mesh = sm
		puff.material_override = smoke_mat
		puff.position = Vector3(0, minf(sz.y * 0.65, 1.25), -sz.z * 0.34)
		puff.visible = false
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(puff)
		smoke_puffs.append(puff)

func apply_paint(col: Color) -> void:
	body_color = col
	if visual == null:
		return
	for mesh in visual.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat and (mat.resource_name == "Paint" or String(mi.name) == "ChassisLower"):
				var dup := mat.duplicate() as StandardMaterial3D
				if dup:
					dup.albedo_color = col
					mi.set_surface_override_material(s, dup)

func trigger_door_anim() -> void:
	door_open_timer = 0.85

func repair_and_repaint(new_color: Color) -> void:
	integrity = 100.0
	if not is_bus and not is_police:
		apply_paint(new_color)

func apply_crash_damage(amount: float, push_vec: Vector3 = Vector3.ZERO, hit_label: String = "") -> void:
	if amount <= 0.0:
		return
	var scaled := amount * (0.48 if armor_plated else (0.55 if is_bus or is_truck else 1.0))
	integrity = maxf(0.0, integrity - scaled)
	last_crash_damage = maxf(last_crash_damage, scaled)
	if not hit_label.is_empty():
		last_hit_label = hit_label
	knock_vel += push_vec
	if integrity <= 0.0:
		speed = 0.0

func consume_crash_damage() -> float:
	var d := last_crash_damage
	last_crash_damage = 0.0
	return d

func consume_hit_label() -> String:
	var l := last_hit_label
	last_hit_label = ""
	return l

func drive(input: Vector2, handbrake: bool, delta: float, boost: bool = false) -> void:
	crash_cooldown = maxf(0.0, crash_cooldown - delta)
	var throttle := -input.y
	nitro_active = boost and throttle > 0.15 and nitro_charge > 2.0 and integrity > 15.0
	if nitro_active:
		nitro_charge = maxf(0.0, nitro_charge - delta * 34.0)
	else:
		nitro_charge = minf(100.0, nitro_charge + delta * 14.0)
	var boost_mult := 1.32 if nitro_active else 1.0
	var eff_max := max_speed * (0.45 if integrity < 25.0 else 1.0) * boost_mult
	var target_spd := throttle * (eff_max if throttle >= 0.0 else 8.0)
	var rate := (accel * 2.2) if handbrake else ((accel * (1.7 if nitro_active else 1.0)) if absf(throttle) > 0.05 else accel * 0.42)
	if integrity <= 0.0:
		target_spd = 0.0
	speed = move_toward(speed, 0.0 if handbrake else target_spd, rate * delta)

	var target_steer := -input.x * (0.38 if is_bus else 0.48)
	steer_angle = lerpf(steer_angle, target_steer, clampf(delta * 10.0, 0.0, 1.0))
	is_drifting = false
	if absf(speed) > 0.25:
		var drift_boost := 1.45 if (handbrake and absf(speed) > 7.0) else 1.0
		if handbrake and absf(speed) > 7.5 and absf(input.x) > 0.25:
			is_drifting = true
		var speed_factor := clampf(absf(speed) / 6.0, 0.25, 1.0) * (1.0 - clampf(absf(speed) / (max_speed * 2.1), 0.0, 0.35))
		rotate_y(steer_angle * handling * 2.5 * drift_boost * speed_factor * delta * signf(speed))
		var target_lat := -steer_angle * absf(speed) * (0.30 if handbrake else 0.06)
		lateral_vel = lerpf(lateral_vel, target_lat, clampf(delta * 6.0, 0.0, 1.0))
	else:
		lateral_vel = lerpf(lateral_vel, 0.0, clampf(delta * 8.0, 0.0, 1.0))

	var pre_speed := speed
	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	velocity = fwd * speed + right * lateral_vel + knock_vel
	velocity.y = -4.5 if is_on_floor() else velocity.y - 18.0 * delta
	knock_vel = knock_vel.move_toward(Vector3.ZERO, 24.0 * delta)
	move_and_slide()

	# Real, responsive collision damage against buildings, TREES, streetlamps, Ampeln & Baustellen!
	if crash_cooldown <= 0.0:
		for n in range(get_slide_collision_count()):
			var col := get_slide_collision(n)
			if absf(col.get_normal().y) < 0.52 and absf(pre_speed) > 2.8:
				var collider := col.get_collider()
				var cname := String(collider.name) if collider else ""
				var label := ""
				if cname.begins_with("Tree"):
					label = "Baum gerammt!"
				elif cname.begins_with("Baustelle"):
					label = "Baustellen-Absperrung gerammt!"
				elif cname.begins_with("Lamp") or cname.begins_with("Ampel"):
					label = "Laterne/Ampelmast gerammt!"
				var dmg := clampf(absf(pre_speed) * 1.55, 5.0, 42.0)
				apply_crash_damage(dmg, col.get_normal() * clampf(absf(pre_speed) * 0.32, 1.8, 6.2), label)
				speed = -pre_speed * 0.22
				crash_cooldown = 0.36
				break

	_animate_visuals(delta, throttle, handbrake)

func drive_ai(target_pos: Vector3, desired_speed: float, delta: float, blocked: bool = false, use_physics: bool = false) -> void:
	var to_target := target_pos - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	if integrity <= 0.0:
		blocked = true
	if dist < 0.2 or blocked:
		speed = move_toward(speed, 0.0, 18.0 * delta)
		if use_physics:
			drive(Vector2.ZERO, true, delta)
		else:
			if knock_vel.length_squared() > 0.05:
				global_position += knock_vel * delta
				knock_vel = knock_vel.move_toward(Vector3.ZERO, 18.0 * delta)
			_animate_visuals(delta, 0.0, true)
		return

	var desired_dir := to_target / dist
	var fwd := -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var cross_y := fwd.cross(desired_dir).y
	var dot_f := fwd.dot(desired_dir)
	var steer_in := clampf(-cross_y * 2.4, -1.0, 1.0)
	if dot_f < 0.0:
		steer_in = 1.0 if cross_y < 0.0 else -1.0
	var corner_scale := clampf(1.0 - absf(steer_in) * 0.45, 0.42, 1.0)

	if use_physics:
		var throttle_norm := clampf((desired_speed * corner_scale) / max_speed, 0.0, 1.0)
		drive(Vector2(steer_in, -throttle_norm), false, delta)
		return

	var target_spd := desired_speed * corner_scale
	speed = move_toward(speed, target_spd, accel * 0.9 * delta)
	steer_angle = lerpf(steer_angle, -steer_in * (0.35 if is_bus else 0.42), clampf(delta * 8.0, 0.0, 1.0))
	rotate_y(steer_angle * handling * 2.3 * delta * clampf(speed / 5.0, 0.35, 1.0))
	global_position += (-global_transform.basis.z * speed + knock_vel) * delta
	global_position.y = 0.14
	knock_vel = knock_vel.move_toward(Vector3.ZERO, 16.0 * delta)
	_animate_visuals(delta, 0.4, false)

func idle(delta: float) -> void:
	is_drifting = false
	if absf(speed) > 0.05:
		drive(Vector2.ZERO, true, delta)
	else:
		if knock_vel.length_squared() > 0.05:
			global_position += knock_vel * delta
			knock_vel = knock_vel.move_toward(Vector3.ZERO, 18.0 * delta)
		_animate_visuals(delta, 0.0, false)

func _animate_visuals(delta: float, throttle: float, braking: bool) -> void:
	wheel_spin -= (speed / maxf(wheel_radius, 0.2)) * delta
	for sn in steer_nodes:
		sn.rotation.y = steer_angle
	for wn in wheel_nodes:
		wn.rotation.x = wheel_spin

	if body_node and body_node != visual:
		var target_roll := clampf(-steer_angle * (speed / max_speed) * (0.09 if is_bus else 0.14), -0.09, 0.09)
		var target_pitch := clampf((-throttle * 0.03) + (0.045 if (braking and speed > 2.0) else 0.0), -0.05, 0.06)
		body_node.rotation.z = lerpf(body_node.rotation.z, target_roll, clampf(delta * 8.0, 0.0, 1.0))
		body_node.rotation.x = lerpf(body_node.rotation.x, target_pitch, clampf(delta * 8.0, 0.0, 1.0))

	if door_l:
		var open_ang := 0.0
		if door_open_timer > 0.0:
			door_open_timer = maxf(0.0, door_open_timer - delta)
			open_ang = -sin((door_open_timer / 0.85) * PI) * 1.05
		door_l.rotation.y = lerpf(door_l.rotation.y, open_ang, clampf(delta * 14.0, 0.0, 1.0))

	if headlight_beam:
		headlight_beam.visible = controlled and lights_on and integrity > 0.0

	if (is_police or is_truck) and siren_light:
		var active := siren_on if is_police else true
		siren_light.visible = active
		if active:
			siren_phase += delta * (10.0 if is_police else 6.0)
			var phase_a := sin(siren_phase) >= 0.0
			if is_police:
				siren_light.light_color = Color(0.12, 0.45, 1.0) if phase_a else Color(1.0, 0.15, 0.12)
			else:
				siren_light.light_color = Color(1.0, 0.62, 0.04)
				siren_light.light_energy = 2.2 if phase_a else 0.25
			if lightbar_blue:
				lightbar_blue.visible = phase_a
			if lightbar_red:
				lightbar_red.visible = not phase_a
		else:
			if lightbar_blue:
				lightbar_blue.visible = true
			if lightbar_red:
				lightbar_red.visible = true

	var smoking := integrity < 68.0
	if smoking:
		smoke_time += delta * 1.6
		if integrity <= 0.0:
			smoke_mat.albedo_color = Color(0.95, 0.36, 0.08, 0.72)
		elif integrity < 35.0:
			smoke_mat.albedo_color = Color(0.16, 0.16, 0.18, 0.68)
		else:
			smoke_mat.albedo_color = Color(0.68, 0.68, 0.72, 0.48)
		for i in range(smoke_puffs.size()):
			var phase := fmod(smoke_time + float(i) * 0.25, 1.0)
			var puff := smoke_puffs[i]
			puff.visible = true
			puff.position.y = minf(vehicle_size.y * 0.65, 1.25) + phase * 1.85
			puff.position.x = sin(smoke_time * 3.0 + i) * 0.22 * phase
			var sc := 0.55 + phase * 1.35
			puff.scale = Vector3(sc, sc, sc)
	else:
		for puff in smoke_puffs:
			if puff.visible:
				puff.visible = false
