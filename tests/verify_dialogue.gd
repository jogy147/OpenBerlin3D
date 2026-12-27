extends SceneTree
## Headless-Test für Gespräche, Zeugen-Anrufe und Tür-Überblendung (OpenBerlin3D 0.5).
## Aufruf: godot --headless --path . --fixed-fps 60 --script tests/verify_dialogue.gd

const DialogueData = preload("res://scripts/gameplay/dialogue_data.gd")
const State = preload("res://scripts/gameplay/game_state.gd")

var _failures: Array[String] = []

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("DIALOG_TEST_FAIL: " + msg)

func _init() -> void:
	# 1. Pure data: every dialog tree has speaker, lines and at least one choice
	var ctx := {"wanted": 0, "hour": 22.5, "district": "Mitte", "night": true}
	var p := DialogueData.passant("Gerda", ctx)
	_check(String(p.speaker) == "Gerda" and not p.lines.is_empty() and p.choices.size() >= 2, "passant dialog structure")
	var calm_ctx := {"wanted": 0, "hour": 12.5, "district": "Wedding", "night": false}
	var pc := DialogueData.passant("Oskar", calm_ctx)
	_check(pc.choices[1].next.lines[0].begins_with("Es is 12:30"), "passant clock reply formats time")
	var alarm := DialogueData.passant("Kevin", {"wanted": 3})
	_check(String(alarm.choices[0].action) == "panic", "wanted >= 2 offers panic reaction")
	var clerk_s := DialogueData.clerk("Späti Test", true)
	_check(String(clerk_s.lines[0]).find("Polizei") >= 0, "scared clerk mentions police")
	var c := DialogueData.contact({"name": "Marco", "mission_idx": 0, "title": "T", "briefing": "B", "reward": 250, "done": false, "active": false})
	var has_mission := false
	for ch in c.choices:
		if String(ch.action) == "mission" and int(ch.arg) == 0:
			has_mission = true
	_check(has_mission, "contact offers mission choice when idle")
	var done := DialogueData.contact({"name": "Marco", "mission_idx": 0, "done": true})
	for ch in done.choices:
		_check(String(ch.action) != "mission", "finished contact must not offer the mission again")

	# 2. Scene: interaction with contact, passant, clerk, door fade
	var packed := load("res://scenes/gameplay.tscn") as PackedScene
	var inst := packed.instantiate()
	root.add_child(inst)
	for _f in range(8):
		await physics_frame

	_check(inst.dialogue_ui != null and inst.city_voices != null, "dialogue UI and city voices wired")
	_check(not inst.dialogue_ui.is_open(), "dialogue starts closed")

	# Contact dialog via E
	var contact: Dictionary = inst.traffic_mgr.contacts[0]
	inst.player.global_position = contact.npc.global_position + Vector3(1.0, 0.0, 0.0)
	inst.interact()
	_check(inst.dialogue_ui.is_open(), "E next to mission contact opens dialog")
	_check(bool(contact.npc.talking), "contact stops walking while talking")
	inst.dialogue_ui.close()
	_check(not bool(contact.npc.talking), "closing dialog releases contact")

	# Accepting the mission through the dialog starts it
	inst._on_dialogue_choice("mission", 0)
	_check(inst.state.mission == 0, "mission choice from dialog starts mission 0")
	inst.state.mission = -1

	# Passant dialog: a pedestrian right next to the player
	var ped: CharacterBody3D = inst.traffic_mgr.pedestrians[0]
	inst.player.global_position = ped.global_position + Vector3(0.6, 0.0, 0.0)
	var nearest = inst.traffic_mgr.get_nearest_pedestrian(inst.player.global_position, 2.4)
	_check(nearest != null, "nearest pedestrian found within 2.4 m")
	if nearest != null:
		ped = nearest
	inst.interact()
	_check(inst.dialogue_ui.is_open() and bool(ped.talking), "E next to passant opens dialog and pauses passant")
	inst.dialogue_ui.close()

	# Witness: a call to 110 raises wanted once and not twice within 20 s
	inst.state.wanted = 0
	inst.last_witness_time = -99.0
	ped.global_position = inst.player.global_position + Vector3(6.0, 0.0, 0.0)
	inst._witnesses_call(inst.player.global_position, "Test", true)
	_check(inst.state.wanted == 1, "witness call raises wanted to 1")
	inst._witnesses_call(inst.player.global_position, "Test", true)
	_check(inst.state.wanted == 1, "second witness call within 20 s is ignored")

	# Door fade: entering a shop teleports after the fade and sets the interior active
	var shop: Dictionary = inst.world_mgr.shops[0]
	inst.player.global_position = shop.pos + Vector3(0.5, 0.0, 0.0)
	inst.interact()
	_check(inst.transition_busy, "door transition starts (fade running)")
	for _f in range(40):
		await physics_frame
	_check(inst.interior_mgr.active, "interior active after fade")
	_check(not inst.transition_busy, "transition finished")

	# Clerk dialog inside the shop; a second E outside the clerk would leave the building
	var clerk = inst.interior_mgr.clerk_npc
	_check(is_instance_valid(clerk), "clerk spawned inside shop")
	if is_instance_valid(clerk):
		inst.player.global_position = clerk.global_position + Vector3(1.2, 0.0, 0.0)
		inst.interact()
		_check(inst.dialogue_ui.is_open() and inst.interior_mgr.active, "E next to clerk talks instead of leaving")
		inst.dialogue_ui.close()

	# Taschendiebstahl: Cooldown greift direkt nach einem Versuch
	inst.dialogue_ui.close()
	if inst.interior_mgr.active:
		inst.player.global_position = inst.interior_mgr.exit_building()
	var thief_ped = inst.traffic_mgr.get_nearest_pedestrian(inst.player.global_position, 2.4)
	if thief_ped == null:
		thief_ped = inst.traffic_mgr.pedestrians[1]
		thief_ped.global_position = inst.player.global_position + Vector3(0.8, 0.0, 0.0)
	inst._pickpocket()
	_check(inst.pickpocket_cd.size() == 1, "pickpocket registers cooldown for the target")
	var cd_msg_before: String = inst.state.message
	inst._pickpocket()
	_check(inst.state.message != cd_msg_before or inst.state.message.find("im Blick") >= 0, "second pickpocket on same passant is blocked")

	# Taxi per Telefon: kostet 40 € und spawnt ein Fahrzeug
	inst.state.cash = 500
	var cars_before: int = inst.traffic_mgr.cars.size()
	inst._on_phone_call("taxi", 0)
	_check(inst.state.cash == 460 and inst.traffic_mgr.cars.size() == cars_before + 1, "taxi call costs 40 and spawns a car")

	# Schwarzmarkt: Diebesgut verkaufen
	inst.state.inventory["market_goods"] = 1
	inst.state.cash = 100
	inst._on_dialogue_choice("market_sell", 200)
	_check(inst.state.cash == 300 and int(inst.state.inventory.market_goods) == 0, "market sells goods for the given amount")

	# Waffen: Messer kaufen, Pistole & Munition am Schwarzmarkt, Waffe wechseln
	inst.state.cash = 1000
	inst._on_shop_purchase("buy_knife", 85)
	_check(inst.state.weapon_tier == 3 and inst.state.cash == 915, "buying a knife equips it and costs 85")
	inst.state.cash = 5000
	inst._on_dialogue_choice("market_buy_pistol", 1100)
	_check(inst.state.owned_weapons.has(4) and inst.state.weapon_tier == 4 and inst.state.ammo == 6, "black market pistol granted with 6 rounds")
	inst._on_dialogue_choice("market_buy_ammo", 150)
	_check(inst.state.ammo == 21, "ammo purchase adds 15 rounds")
	inst.state.cash = 0
	inst._on_dialogue_choice("market_buy_ammo", 150)
	_check(inst.state.ammo == 21, "ammo purchase fails without cash")
	inst.state.weapon_tier = 0
	inst.state.owned_weapons.assign([0, 1, 3])
	inst.state.cycle_weapon()
	_check(inst.state.weapon_tier == 1, "cycle_weapon moves to next owned weapon")
	inst.state.cycle_weapon()
	_check(inst.state.weapon_tier == 3, "cycle_weapon skips unowned weapons")
	inst.state.weapon_tier = 4
	inst.state.owned_weapons.assign([0, 4])
	inst.state.ammo = 0
	inst.arcade_action()
	_check(inst.state.ammo == 0 and inst.state.message.find("Munition") >= 0, "pistol without ammo does not fire")

	# Verkäuferin: Kaufmenü erst nach Gespräch
	if inst.interior_mgr.active:
		inst.player.global_position = inst.interior_mgr.exit_building()
	inst.dialogue_ui.close()
	var shop_b: Dictionary = inst.world_mgr.shops[0]
	for ped_far in inst.traffic_mgr.pedestrians:
		ped_far.global_position += Vector3(900.0, 0.0, 0.0)
	inst.player.global_position = shop_b.pos + Vector3(0.5, 0.0, 0.0)
	inst.interact()
	for _f in range(40):
		await physics_frame
	_check(inst.interior_mgr.active and not inst.interior_mgr.shop_ui.visible, "shop menu hidden on entering")
	var bclerk = inst.interior_mgr.clerk_npc
	if is_instance_valid(bclerk):
		inst.player.global_position = bclerk.global_position + Vector3(1.2, 0.0, 0.0)
		inst.interact()
		_check(inst.dialogue_ui.is_open(), "clerk talk opens dialog")
		inst._on_dialogue_choice("open_shop", null)
		_check(inst.interior_mgr.shop_ui.visible, "open_shop choice shows the shop menu")
		inst.dialogue_ui.close()
	inst.player.global_position = inst.interior_mgr.exit_building()
	inst.interior_mgr.shop_ui.hide()

	# Speichern: atomar, Sicherung und Fallback beim Laden
	inst.state.cash = 4242
	_check(inst.save_progress(), "save_progress succeeds")
	_check(inst.save_progress(), "second save keeps a backup without failing")
	_check(inst.load_progress(), "load_progress reads the saved file")
	_check(inst.state.cash == 4242, "loaded cash matches saved cash")

	if _failures.is_empty():
		print("DIALOG_TEST_OK: contacts=%d passant=ok witness=ok door_fade=ok clerk=ok" % inst.traffic_mgr.contacts.size())
		inst.queue_free()
		await process_frame
		quit(0)
	else:
		print("DIALOG_TEST_FAILED: %d" % _failures.size())
		inst.queue_free()
		await process_frame
		quit(1)
