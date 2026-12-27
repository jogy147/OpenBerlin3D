extends SceneTree
## Headless-Test: Bäckerei betreten, überfallen, wieder verlassen. Prüft, ob der Spieler
## nach dem Verlassen frei steht (nicht in einem Collider) und sich bewegen kann.
## Aufruf: godot --headless --path . --fixed-fps 60 --script tests/verify_bakery_exit.gd

var _failures: Array[String] = []

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("BAKERY_TEST_FAIL: " + msg)

func _free_at(inst: Node, pos: Vector3) -> bool:
	## Spieler selbst ausschließen, sonst trifft die Abfrage den eigenen Körper.
	## true, wenn an dieser Stelle (Körperhöhe) kein Collider steht.
	var space: PhysicsDirectSpaceState3D = inst.get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.position = pos + Vector3(0, 0.9, 0)
	q.collision_mask = 0xFFFFFFFF
	q.exclude = [inst.player.get_rid()]
	var hits: Array = space.intersect_point(q, 4)
	for h in hits:
		print("BAKERY_DBG collider=%s" % h.collider.name)
	return hits.is_empty()

func _init() -> void:
	var packed := load("res://scenes/gameplay.tscn") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	for _f in range(120):
		await physics_frame
	var shop: Dictionary = inst.world_mgr.shops[0]
	_check(String(shop.get("type", "")) == "baeckerei", "first shop is the bakery")
	for ped in inst.traffic_mgr.pedestrians:
		ped.global_position += Vector3(900.0, 0.0, 0.0)

	var door_pos: Vector3 = shop.pos + Vector3(0.0, 0.0, 0.8)
	inst.player.global_position = door_pos
	inst.interact()
	for _f in range(40):
		await physics_frame
	_check(inst.interior_mgr.active, "entered the bakery")

	inst.interior_mgr.clerk_scared = false
	inst._trigger_building_theft("default")
	for _f in range(900):
		await physics_frame
		if inst.state.robberies_done > 0:
			break
	_check(inst.state.robberies_done > 0, "robbery completed")

	inst.player.global_position = inst.interior_mgr.clerk_npc.global_position + Vector3(0.0, 0.0, 0.0) if is_instance_valid(inst.interior_mgr.clerk_npc) else inst.player.global_position
	inst.dialogue_ui.close()
	inst.player.global_position = inst.interior_mgr.clerk_npc.global_position + Vector3(0.0, 0.0, 3.0) if is_instance_valid(inst.interior_mgr.clerk_npc) else inst.player.global_position
	inst.interact()
	for _f in range(40):
		await physics_frame
	_check(not inst.interior_mgr.active, "left the bakery with interact")
	_check(not inst.dialogue_ui.is_open(), "no dialog stays open after leaving")
	_check(not inst.transition_busy, "door transition finished")

	var out_pos: Vector3 = inst.player.global_position
	_check(_free_at(inst, out_pos), "player is outside any collider after leaving (pos %s)" % str(out_pos))

	# Bewegung: Spieler muss sich nach dem Verlassen tatsächlich verschieben lassen
	var start: Vector3 = inst.player.global_position
	for _f in range(60):
		inst.player.velocity = Vector3(0.0, inst.player.velocity.y, -4.0)
		await physics_frame
	var moved: float = inst.player.global_position.distance_to(start)
	_check(moved > 1.0, "player can walk away after leaving (moved %.2f m)" % moved)

	if _failures.is_empty():
		print("BAKERY_TEST_OK: door_exit=ok free=%s moved=%.2f" % [str(_free_at(inst, out_pos)), moved])
		quit(0)
	else:
		print("BAKERY_TEST_FAILED: %d" % _failures.size())
		quit(1)
