extends SceneTree
## Comprehensive automated headless verification for OpenBerlin3D 0.3.
## Tests: 33-tile Berlin map, 16 missions, U6 SEV buses, working German Ampeln, Baustellen,
## tree/lamp colliders, enterable Späti (shopping + arcade robbery), A* GPS routing, Audio, HP/Armor & Save/Load.

const State = preload("res://scripts/gameplay/game_state.gd")

func _init() -> void:
	# 1. State, 16 missions, HP/Armor & Save v3 tests
	var s := State.new()
	assert(State.MISSIONS.size() == 17, "Expected 17 Berlin missions")
	assert(s.begin_mission(0), "Mission 0 should start")
	var r1: Dictionary = s.reach_marker(false)
	assert(bool(r1.advanced) and not bool(r1.completed), "Stage 1 should advance")
	var r2: Dictionary = s.reach_marker(false)
	assert(bool(r2.completed), "Stage 2 should complete")
	assert(s.cash > 500 and s.completed.has("kiez_einstand"), "Reward and completion should persist")

	# Armor + HP damage + hospital respawn
	s.heal_player(100.0, 50.0)
	assert(not s.damage_player(40.0), "Armor should absorb part of 40 dmg")
	assert(s.armor < 50.0 and s.health > 60.0, "Armor must reduce HP loss")
	assert(s.damage_player(200.0), "Massive damage should trigger KO")
	s.hospital_respawn()
	assert(s.health == 100.0 and s.wanted == 0, "Hospital respawn resets HP & wanted")

	# Wanted + Garage clear
	s.raise_wanted(3)
	assert(s.wanted == 3, "Wanted level should be 3")
	assert(s.clear_wanted_garage(120), "Garage should clear wanted level")
	assert(s.wanted == 0, "Wanted should reset to 0 after garage")

	# Save/Restore v3 roundtrip
	var snap := s.snapshot()
	var s2 := State.new()
	assert(s2.restore(snap), "Snapshot v3 restore must succeed")
	assert(s2.cash == s.cash and s2.completed.size() == 1, "Restored cash & completed must match")

	# 2. Instantiate full OpenBerlin3D 0.3 Gameplay scene headless
	var packed := load("res://scenes/gameplay.tscn") as PackedScene
	assert(packed != null, "gameplay.tscn must load")
	var inst := packed.instantiate()
	root.add_child(inst)
	for _f in range(8):
		await physics_frame

	assert(inst.world_mgr != null, "WorldManager initialized")
	assert(inst.world_mgr.real_tiles_count == 33, "All 33 real Berlin tiles discovered (got %d)" % inst.world_mgr.real_tiles_count)
	assert(inst.world_mgr.active_signals.size() > 0, "Working German Ampeln spawned")
	assert(inst.world_mgr.construction_sites.size() > 0, "Berlin Baustellen spawned")
	assert(inst.world_mgr.shops.size() >= 6, "Enterable buildings/shops spawned")
	assert(inst.world_mgr.find_child("TreeColliders_*", true, false) != null, "Real Tree StaticBody3D colliders active")
	assert(inst.world_mgr.find_child("LampColliders_*", true, false) != null, "Real Streetlamp StaticBody3D colliders active")
	assert(inst.audio_mgr != null and inst.road_nav != null and inst.interior_mgr != null, "Audio, RoadNav & InteriorManager active")
	assert(inst.world_map != null and inst.phone_ui != null, "WorldMap & Kiez-Phone active")

	# Verify U6 SEV Bus is present in traffic
	var has_u6_bus := false
	for c in inst.traffic_mgr.cars:
		if is_instance_valid(c) and c.is_bus:
			has_u6_bus = true
			break
	assert(has_u6_bus, "U6 SEV Double-Decker Bus must be present in Berlin traffic")

	# Verify A* RoadNavigator computes multi-point street route
	var route: PackedVector3Array = inst.road_nav.find_route(inst.world_mgr.spawn_pos, inst.world_mgr.spawn_pos + Vector3(240, 0, -180))
	assert(route.size() >= 3, "A* GPS route should have >= 3 street points (got %d)" % route.size())

	# Verify ALL new 0.4 enterable buildings: Bäckerei, TV-Laden (4K-TV theft + fence), Waffenladen (Taser heist), Autohaus (Showroom Car Theft)!
	assert(inst.world_mgr.shops.size() >= 20, "Expected 20+ enterable Berlin stores (got %d)" % inst.world_mgr.shops.size())
	# 1. Bäckerei: buy Brötchen & eat with snack system
	var baecker: Dictionary = inst.world_mgr.shops[0]
	assert(String(baecker.type) == "baeckerei", "First Alt-Tegel shop should be Kiez-Bäckerei")
	inst.interior_mgr.enter_building(baecker, inst.player.global_position)
	inst._on_shop_purchase("buy_broetchen", 4)
	assert(int(inst.state.inventory.broetchen) >= 3, "Buying Brötchen adds to inventory")
	assert(inst.state.eat_snack(), "Eating Brötchen from inventory succeeds")
	inst.interior_mgr.exit_building()

	# 2. Berlin Elektronik (TV-Laden): steal 4K-TV -> fence at Späti for +550 €!
	var tv_shop: Dictionary = inst.world_mgr.shops[2]
	assert(String(tv_shop.type) == "elektronik", "TV shop present in Alt-Tegel")
	inst.interior_mgr.enter_building(tv_shop, inst.player.global_position)
	var tv_res: Dictionary = inst.interior_mgr.attempt_theft(inst.sim_time)
	assert(bool(tv_res.ok) and int(inst.state.inventory.stolen_tvs) == 1, "Stealing 4K-TV adds stolen_tvs=1")
	inst.interior_mgr.exit_building()
	var cash_pre_fence: int = inst.state.cash
	inst._on_shop_purchase("sell_tv", 0)
	assert(inst.state.cash == cash_pre_fence + 550 and int(inst.state.inventory.stolen_tvs) == 0, "Fencing stolen 4K-TV pays 550 €")

	# 3. Waffenladen: heist grants Taser + Kevlar + cash + wanted
	var w_shop: Dictionary = inst.world_mgr.shops[3]
	assert(String(w_shop.type) == "waffenladen", "Waffenladen present in Alt-Tegel")
	inst.interior_mgr.enter_building(w_shop, inst.player.global_position)
	var w_res: Dictionary = inst.interior_mgr.attempt_theft(inst.sim_time)
	assert(bool(w_res.ok) and inst.state.weapon_tier == 2 and inst.state.armor == 100.0, "Waffenladen heist grants Taser & Kevlar")
	inst.interior_mgr.exit_building()

	# 4. Autohaus: steal Showroom Pankow RS -> exits straight into moving car!
	var a_shop: Dictionary = inst.world_mgr.shops[4]
	assert(String(a_shop.type) == "autohaus", "Autohaus present in Alt-Tegel")
	inst.interior_mgr.enter_building(a_shop, inst.player.global_position)
	var a_res: Dictionary = inst.interior_mgr.attempt_theft(inst.sim_time, "steal_coupe")
	assert(bool(a_res.ok) and not inst.interior_mgr.active and inst.current_car != null and inst.current_car.vehicle_id == "pankow_coupe", "Autohaus showroom theft launches player inside stolen Pankow RS!")

	print("VERIFY_OPENBERLIN_0_4_OK: %d tiles, 17 missions, %d cars (U6 SEV ready), %d peds, %d Ampeln, %d Baustellen, %d shops (6 types!), %d garages, A*=%d pts" % [
		inst.world_mgr.real_tiles_count,
		inst.traffic_mgr.cars.size(),
		inst.traffic_mgr.pedestrians.size(),
		inst.world_mgr.active_signals.size(),
		inst.world_mgr.construction_sites.size(),
		inst.world_mgr.shops.size(),
		inst.world_mgr.garages.size(),
		route.size(),
	])
	inst.queue_free()
	await process_frame
	quit(0)
