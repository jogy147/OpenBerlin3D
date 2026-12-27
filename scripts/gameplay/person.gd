extends CharacterBody3D
## Stylized-realistic Berlin character with LOOPING Blender skeletal animations,
## lightweight kinematic mode for smooth laptop FPS on NPCs, and knockdown tumble when hit by a car.

const DialogueData = preload("res://scripts/gameplay/dialogue_data.gd")

var is_player := false
var role := "citizen" # "player" | "citizen" | "officer"
var display_name := "" # Sprechername im Dialog (fiktiv, wird beim ersten Spawn gesetzt)
var talking := false # true während der Spieler mit diesem NPC spricht (bleibt dann stehen)
var tint := Color(0.24, 0.40, 0.56)
var facing := 0.0
var steps := 0.0
var action_timer := 0.0

# Knockdown / car-hit state
var knocked_down := false
var knockdown_timer := 0.0
var knock_vel := Vector3.ZERO

var model_root: Node3D
var anim_player: AnimationPlayer
var current_anim := ""
var fallback_legs: Array[Node3D] = []
var fallback_arms: Array[Node3D] = []

func _ready() -> void:
	if display_name == "":
		display_name = DialogueData.PED_NAMES[randi() % DialogueData.PED_NAMES.size()]
	collision_layer = 4
	collision_mask = 1 | 2
	var s := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.30
	cap.height = 1.78
	s.shape = cap
	s.position.y = 0.89
	add_child(s)

	model_root = Node3D.new()
	add_child(model_root)
	_load_or_build_character()

func _load_or_build_character() -> void:
	var glb_path := "res://assets/characters/%s.glb" % role
	var rigged: Node3D = null
	if ResourceLoader.exists(glb_path):
		var packed := load(glb_path) as PackedScene
		if packed:
			rigged = packed.instantiate() as Node3D
	elif FileAccess.file_exists(glb_path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(glb_path, st) == OK:
			rigged = doc.generate_scene(st) as Node3D
	if rigged:
		model_root.add_child(rigged)
		anim_player = rigged.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_enable_looping_animations()
		if role == "citizen":
			_tint_jacket(rigged, tint)
		_play_anim("Idle", 1.0)
		return

	_build_fallback()

func _enable_looping_animations() -> void:
	## Critical fix: glTF imports animations with LOOP_NONE by default!
	## Enable LOOP_LINEAR on Idle/Walk/Run/Drive so legs & arms cycle continuously.
	if anim_player == null:
		return
	for anim_name in ["Idle", "Walk", "Run", "Drive"]:
		if anim_player.has_animation(anim_name):
			var anim := anim_player.get_animation(anim_name)
			if anim:
				anim.loop_mode = Animation.LOOP_LINEAR

func _tint_jacket(root: Node3D, col: Color) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in range(mi.mesh.get_surface_count()):
			var mat := mi.get_active_material(s)
			if mat and (mat.resource_name == "Jacket" or String(mi.name).begins_with("Torso") or String(mi.name).begins_with("UpperArm")):
				var dup := mat.duplicate() as StandardMaterial3D
				if dup:
					dup.albedo_color = col
					mi.set_surface_override_material(s, dup)

func _build_fallback() -> void:
	var jacket_col := Color(0.07, 0.16, 0.38) if role == "officer" else tint
	var pants_col := Color(0.06, 0.10, 0.22) if role == "officer" else Color(0.11, 0.13, 0.17)
	_make_box(model_root, Vector3(0, 1.18, 0), Vector3(0.44, 0.56, 0.24), jacket_col)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.14
	sphere.height = 0.28
	head.mesh = sphere
	head.position.y = 1.62
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.74, 0.56, 0.43)
	head.material_override = skin
	model_root.add_child(head)
	if role == "officer":
		_make_box(model_root, Vector3(0, 1.74, 0), Vector3(0.24, 0.08, 0.25), Color(0.05, 0.13, 0.34))
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.11, 0.86, 0)
		model_root.add_child(leg)
		_make_box(leg, Vector3(0, -0.40, 0), Vector3(0.16, 0.78, 0.18), pants_col)
		fallback_legs.append(leg)
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.28, 1.42, 0)
		model_root.add_child(arm)
		_make_box(arm, Vector3(0, -0.28, 0), Vector3(0.12, 0.54, 0.14), jacket_col)
		fallback_arms.append(arm)

func _make_box(parent: Node3D, pos: Vector3, dim: Vector3, col: Color) -> void:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = dim
	m.mesh = b
	m.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.75
	m.material_override = mat
	parent.add_child(m)

func trigger_action() -> void:
	action_timer = 0.45
	_play_anim("Action", 1.3)

func knockdown(impact_dir: Vector3, power: float) -> void:
	knocked_down = true
	knockdown_timer = 5.5
	var flat := Vector3(impact_dir.x, 0.0, impact_dir.z)
	if flat.length() < 0.05:
		flat = Vector3.FORWARD
	flat = flat.normalized()
	knock_vel = flat * clampf(power, 5.0, 18.0) + Vector3(0.0, clampf(power * 0.32, 2.5, 6.0), 0.0)
	facing = atan2(-flat.x, -flat.z)
	model_root.rotation.y = facing
	_play_anim("Jump", 1.0)

func _play_anim(anim_name: String, speed_scale: float = 1.0) -> void:
	if anim_player == null:
		return
	anim_player.speed_scale = speed_scale
	if current_anim == anim_name and anim_player.is_playing():
		return
	if anim_player.has_animation(anim_name):
		anim_player.play(anim_name, 0.14)
		current_anim = anim_name

func _update_knockdown(delta: float) -> void:
	knockdown_timer -= delta
	# Arc + ground skid physics (lightweight, zero trimesh stalls)
	global_position += knock_vel * delta
	if global_position.y > 0.12:
		knock_vel.y -= 18.0 * delta
	else:
		global_position.y = 0.12
		knock_vel.y = 0.0
		knock_vel.x = move_toward(knock_vel.x, 0.0, 18.0 * delta)
		knock_vel.z = move_toward(knock_vel.z, 0.0, 18.0 * delta)

	# Smoothly tip character flat onto pavement
	var target_pitch := PI * 0.48 if knockdown_timer > 0.7 else 0.0
	model_root.rotation.x = lerpf(model_root.rotation.x, target_pitch, clampf(delta * 10.0, 0.0, 1.0))
	model_root.position.y = lerpf(model_root.position.y, 0.22 if knockdown_timer > 0.7 else 0.0, clampf(delta * 10.0, 0.0, 1.0))

	if knockdown_timer <= 0.0:
		knocked_down = false
		model_root.rotation.x = 0.0
		model_root.position.y = 0.0

func walk(dir: Vector3, speed: float, delta: float, jump: bool = false, use_physics: bool = true) -> void:
	if knocked_down:
		_update_knockdown(delta)
		return

	dir.y = 0.0
	if dir.length() > 1.0:
		dir = dir.normalized()

	var moving := dir.length_squared() > 0.01
	if moving:
		facing = atan2(-dir.x, -dir.z)
		model_root.rotation.y = lerp_angle(model_root.rotation.y, facing, clampf(delta * 12.0, 0.0, 1.0))
		steps += delta * (9.5 if speed > 5.0 else 6.0)

	if use_physics:
		velocity.x = move_toward(velocity.x, dir.x * speed, 24.0 * delta)
		velocity.z = move_toward(velocity.z, dir.z * speed, 24.0 * delta)
		if is_on_floor():
			velocity.y = 5.4 if jump else -0.6
		else:
			velocity.y -= 18.0 * delta
		move_and_slide()
	else:
		# Fast kinematic sidewalk movement for background pedestrians (massive laptop CPU savings!)
		global_position += dir * speed * delta
		global_position.y = 0.12

	var airborne := use_physics and not is_on_floor()
	if action_timer > 0.0:
		action_timer -= delta
	elif airborne:
		_play_anim("Jump", 1.0)
	elif moving:
		if speed > 5.0:
			_play_anim("Run", clampf(speed / 5.5, 1.0, 1.7))
		else:
			_play_anim("Walk", clampf(speed / 2.6, 0.85, 1.5))
	else:
		_play_anim("Idle", 1.0)

	if fallback_legs.size() == 2:
		var swing := sin(steps) * (0.85 if speed > 5.0 else 0.58) if moving else 0.0
		for i in range(2):
			fallback_legs[i].rotation.x = lerpf(fallback_legs[i].rotation.x, swing * (1.0 if i == 0 else -1.0), clampf(delta * 14.0, 0.0, 1.0))
			fallback_arms[i].rotation.x = -fallback_legs[i].rotation.x * 0.65
			if action_timer > 0.0 and i == 1:
				fallback_arms[i].rotation.x = -1.35
