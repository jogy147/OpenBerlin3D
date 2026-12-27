extends Node3D
## Enterable 3D Berlin Buildings for OpenBerlin3D 0.4:
## 6 fully furnished 3D interiors below the city (y = -80m), created on entry & freed on exit (0 FPS cost outdoors!):
## 1. baeckerei   — Kiez-Bäckerei (Schrippen/Brötchen, Brot, Pfannkuchen & Kaffee + Tageskasse)
## 2. spaeti      — Späti 24/7 (Döner, Energy-Drink, Medkit, Diebesgut verkaufen + Kasse überfallen)
## 3. elektronik  — Berlin Elektronik (4K Smart-TVs, Polizei-Scanner + 4K-FERNSEHER KLAUEN!)
## 4. waffenladen — Kiez-Waffenladen (Kevlar, Arcade-Baseballschläger, Arcade-Elektro-Taser + Ausrüstung klauen!)
## 5. autohaus    — Auto-Center Berlin (echte 3D-Showroom-Autos drin! Kaufen, Tuning + SHOWROOM-AUTO KLAUEN!)
## 6. safehouse   — Altbau-Wohnung (Schlafen, Speichern, Proviant, Diebesgut verkaufen, Tag/Nacht)

const PersonScript = preload("res://scripts/gameplay/person.gd")

const INTERIOR_ORIGIN := Vector3(0.0, -80.0, 0.0)

var active := false
var current_shop: Dictionary = {}
var return_pos := Vector3.ZERO
var interior_root: Node3D
var clerk_npc: CharacterBody3D
var clerk_scared := false
var exit_pos := Vector3.ZERO
var stealable_props: Array[Node3D] = [] # Visible 4K TVs / Showroom props that disappear when stolen!

var shop_ui: PanelContainer
var shop_ui_box: VBoxContainer
var shop_title: Label

signal purchase_item(item_id: String, cost: int)
signal theft_completed(kind: String, loot_cash: int, wanted_add: int, extra_id: String, shop_name: String)
signal safehouse_action(action_id: String)

func _ready() -> void:
	_build_shop_ui()

func _build_shop_ui() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 12
	add_child(canvas)

	shop_ui = PanelContainer.new()
	shop_ui.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	shop_ui.offset_left = -390
	shop_ui.offset_right = -20
	shop_ui.offset_top = -240
	shop_ui.offset_bottom = 240
	canvas.add_child(shop_ui)

	shop_ui_box = VBoxContainer.new()
	shop_ui.add_child(shop_ui_box)
	shop_title = Label.new()
	shop_title.add_theme_font_size_override("font_size", 18)
	shop_ui_box.add_child(shop_title)
	shop_ui.hide()

func enter_building(shop: Dictionary, player_return_pos: Vector3) -> Vector3:
	if active:
		return player_return_pos
	active = true
	current_shop = shop
	return_pos = player_return_pos
	clerk_scared = false
	stealable_props.clear()
	_clear_interior()
	var stype := String(shop.get("type", "spaeti"))
	var sname := String(shop.get("name", "Berliner Laden"))
	_build_room(stype, sname)
	_populate_ui(stype, sname)
	return INTERIOR_ORIGIN + Vector3(0.0, 0.25, 6.2 if stype == "autohaus" else 4.4)

func open_shop_menu() -> void:
	## Kaufmenü öffnen – wird von der Verkäuferin im Gespräch angeboten.
	if active:
		shop_ui.show()

func exit_building() -> Vector3:
	active = false
	current_shop = {}
	stealable_props.clear()
	shop_ui.hide()
	_clear_interior()
	return return_pos

func attempt_theft(sim_time: float, theft_kind: String = "default") -> Dictionary:
	## Handles fictional arcade robbery / shoplifting / showroom car theft across all shop types!
	if not active:
		return {"ok": false, "msg": "Du bist in keinem Laden."}
	var stype := String(current_shop.get("type", ""))
	if stype == "safehouse":
		return {"ok": false, "msg": "Das ist deine eigene Wohnung!"}
	if float(current_shop.get("cooldown", 0.0)) > sim_time:
		var rem := int(ceilf(float(current_shop.cooldown) - sim_time))
		return {"ok": false, "msg": "Alarm-Sperre aktiv! Warte %ds oder geh in einen anderen Laden." % rem}

	var sname := String(current_shop.get("name", "Laden"))
	current_shop["cooldown"] = sim_time + 110.0
	clerk_scared = true

	if stype == "elektronik":
		# Steal a glowing 4K Smart-TV right off the display wall!
		for prop in stealable_props:
			if is_instance_valid(prop) and prop.visible:
				prop.visible = false
				break
		emit_signal("theft_completed", "stolen_tv", 0, 2, "4k_tv", sname)
		return {"ok": true, "msg": "4K-Fernseher geklaut! (+1 Diebesgut · 550 € im Späti/Versteck!) Alarm + 2★ Fahndung!"}
	elif stype == "waffenladen":
		emit_signal("theft_completed", "weapon_heist", 350, 3, "taser_armor", sname)
		return {"ok": true, "msg": "Waffenladen-Raub! Gratis Kevlar + Elektro-Taser + 350 €! 3★ Fahndung – schnell raus!"}
	elif stype == "autohaus":
		var car_id := "grunewald_suv" if theft_kind == "steal_suv" else "pankow_coupe"
		emit_signal("theft_completed", "car_theft", 0, 3, car_id, sname)
		return {"ok": true, "msg": "Showroom-Durchbruch! Du rast im geklauten %s raus – 3★ Fahndung!" % ("Grunewald X5 SUV" if car_id == "grunewald_suv" else "Pankow RS Sportcoupé")}
	elif stype == "baeckerei":
		var loot := randi_range(140, 260)
		emit_signal("theft_completed", "cash_rob", loot, 1, "broetchen", sname)
		return {"ok": true, "msg": "Bäckerei-Kasse ausgeräumt! +%d € & frische Brötchen eingepackt! (1★ Fahndung)" % loot}
	else:
		# Kiez-Späti cash register robbery
		var loot := randi_range(290, 560)
		emit_signal("theft_completed", "cash_rob", loot, 2, "", sname)
		return {"ok": true, "msg": "Kiez-Überfall! +%d € aus der Kasse! Alarm schrillt – raus auf die Straße!" % loot}

# Backwards compatibility wrapper for older callers/tests
func attempt_robbery(sim_time: float) -> Dictionary:
	return attempt_theft(sim_time, "default")

func update_interior(delta: float) -> void:
	if not active or not is_instance_valid(clerk_npc):
		return
	if clerk_scared:
		var flee_target := INTERIOR_ORIGIN + Vector3(-4.4, 0.12, -4.4)
		var diff := flee_target - clerk_npc.global_position
		diff.y = 0.0
		if diff.length() > 0.35:
			clerk_npc.walk(diff.normalized(), 3.8, delta, false, false)
		else:
			clerk_npc.walk(Vector3.ZERO, 0.0, delta, false, false)
	else:
		clerk_npc.walk(Vector3.ZERO, 0.0, delta, false, false)

func _clear_interior() -> void:
	if is_instance_valid(interior_root):
		interior_root.queue_free()
	interior_root = null
	clerk_npc = null

func _add_solid_box(parent: Node3D, pos: Vector3, dim: Vector3, col: Color, emission_col: Variant = null, emit_e: float = 0.0) -> MeshInstance3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = dim
	cs.shape = bx
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = dim
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.68
	if emission_col is Color:
		mat.emission_enabled = true
		mat.emission = emission_col
		mat.emission_energy_multiplier = emit_e
	mi.material_override = mat
	sb.add_child(mi)
	parent.add_child(sb)
	return mi

func _add_decor_box(parent: Node3D, pos: Vector3, dim: Vector3, col: Color, emission_col: Variant = null, emit_e: float = 0.0) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = dim
	mi.mesh = bm
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.45
	if emission_col is Color:
		mat.emission_enabled = true
		mat.emission = emission_col
		mat.emission_energy_multiplier = emit_e
	mi.material_override = mat
	parent.add_child(mi)
	return mi

func _spawn_showroom_car(parent: Node3D, vid: String, pos: Vector3, rot_y: float) -> void:
	var path := "res://assets/vehicles/%s.glb" % vid
	var model: Node3D = null
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			model = packed.instantiate() as Node3D
	if model:
		model.position = pos
		model.rotation.y = rot_y
		parent.add_child(model)
		stealable_props.append(model)

func _build_room(room_type: String, _label_name: String) -> void:
	interior_root = Node3D.new()
	interior_root.name = "InteriorRoom"
	interior_root.position = INTERIOR_ORIGIN
	add_child(interior_root)

	var w := 18.0 if room_type == "autohaus" else 13.0
	var d := 16.0 if room_type == "autohaus" else 12.5
	var h := 4.4 if room_type == "autohaus" else 3.8

	var floor_col := Color(0.76, 0.74, 0.68)
	var wall_col := Color(0.88, 0.86, 0.80)
	var light_col := Color(1.0, 0.94, 0.82)
	match room_type:
		"baeckerei":
			floor_col = Color(0.62, 0.44, 0.28)
			wall_col = Color(0.94, 0.88, 0.76)
			light_col = Color(1.0, 0.90, 0.70)
		"elektronik":
			floor_col = Color(0.16, 0.19, 0.24)
			wall_col = Color(0.20, 0.24, 0.32)
			light_col = Color(0.84, 0.92, 1.0)
		"waffenladen":
			floor_col = Color(0.22, 0.21, 0.20)
			wall_col = Color(0.30, 0.26, 0.25)
			light_col = Color(1.0, 0.86, 0.76)
		"autohaus":
			floor_col = Color(0.20, 0.22, 0.26)
			wall_col = Color(0.16, 0.18, 0.22)
			light_col = Color(0.92, 0.96, 1.0)
		"safehouse":
			floor_col = Color(0.46, 0.32, 0.20)
			wall_col = Color(0.84, 0.80, 0.72)

	# Floor, Ceiling & 4 solid walls
	_add_solid_box(interior_root, Vector3(0, -0.25, 0), Vector3(w, 0.5, d), floor_col)
	_add_solid_box(interior_root, Vector3(0, h + 0.2, 0), Vector3(w, 0.4, d), Color(0.90, 0.90, 0.88))
	_add_solid_box(interior_root, Vector3(0, h * 0.5, -d * 0.5), Vector3(w, h, 0.35), wall_col)
	_add_solid_box(interior_root, Vector3(0, h * 0.5, d * 0.5), Vector3(w, h, 0.35), wall_col)
	_add_solid_box(interior_root, Vector3(-w * 0.5, h * 0.5, 0), Vector3(0.35, h, d), wall_col)
	_add_solid_box(interior_root, Vector3(w * 0.5, h * 0.5, 0), Vector3(0.35, h, d), wall_col)

	# Glowing Exit Door mat at south wall (+z)
	exit_pos = INTERIOR_ORIGIN + Vector3(0.0, 0.1, d * 0.5 - 0.8)
	_add_solid_box(interior_root, Vector3(0, 1.35, d * 0.5 - 0.22), Vector3(2.2, 2.7, 0.12), Color(0.12, 0.86, 0.48), Color(0.12, 0.86, 0.48), 1.4)

	var light := OmniLight3D.new()
	light.position = Vector3(0, h - 0.55, 0)
	light.omni_range = 24.0
	light.light_energy = 2.9
	light.light_color = light_col
	interior_root.add_child(light)

	if room_type == "baeckerei":
		# Warm Berlin Bakery: glass pastry showcase with golden Brötchen & loaves, wood bread racks & coffee machine!
		_add_solid_box(interior_root, Vector3(0.0, 0.55, -2.6), Vector3(5.6, 1.1, 1.05), Color(0.42, 0.24, 0.12))
		# Golden Schrippen & Brot rows inside display counter
		for bx in [-2.0, -1.2, -0.4, 0.4, 1.2, 2.0]:
			_add_decor_box(interior_root, Vector3(bx, 1.20, -2.55), Vector3(0.55, 0.22, 0.36), Color(0.84, 0.56, 0.20))
		# Warm wooden back bread wall
		for by in [1.1, 1.8, 2.5]:
			_add_solid_box(interior_root, Vector3(0.0, by, -5.6), Vector3(6.8, 0.12, 0.65), Color(0.48, 0.28, 0.14))
			for lx in [-2.6, -1.3, 0.0, 1.3, 2.6]:
				_add_decor_box(interior_root, Vector3(lx, by + 0.18, -5.55), Vector3(0.62, 0.26, 0.38), Color(0.68, 0.40, 0.16))
		# Golden Neon Bakery Header
		_add_decor_box(interior_root, Vector3(0.0, 3.05, -5.95), Vector3(6.2, 0.52, 0.12), Color(0.98, 0.74, 0.20), Color(0.98, 0.72, 0.18), 2.0)
		# Cafe tables on left
		for tz in [-1.0, 2.0]:
			_add_solid_box(interior_root, Vector3(-4.4, 0.42, tz), Vector3(1.2, 0.84, 1.2), Color(0.52, 0.34, 0.18))
		_spawn_clerk(Color(0.94, 0.92, 0.88), Vector3(0.0, 0.05, -3.9))

	elif room_type == "elektronik":
		# Berlin Elektronik (Fernsehladen!): glowing 4K Smart-TV walls that you can literally steal off the shelf!
		_add_solid_box(interior_root, Vector3(0.0, 0.55, -3.6), Vector3(4.8, 1.1, 0.90), Color(0.10, 0.14, 0.22))
		_add_decor_box(interior_root, Vector3(0.0, 2.95, -5.95), Vector3(6.8, 0.55, 0.12), Color(0.18, 0.58, 1.0), Color(0.18, 0.62, 1.0), 2.5)
		# Left & Right 4K TV Wall Shelves with vibrant glowing screens (stealable!)
		var tv_colors := [Color(0.18, 0.82, 1.0), Color(1.0, 0.42, 0.24), Color(0.32, 0.96, 0.48), Color(0.88, 0.34, 1.0)]
		for side in [-1.0, 1.0]:
			_add_solid_box(interior_root, Vector3(side * 5.6, 0.50, 0.0), Vector3(0.9, 1.0, 8.8), Color(0.12, 0.14, 0.18))
			for idx in range(3):
				var tz := -3.0 + idx * 3.0
				var tv_frame := _add_decor_box(interior_root, Vector3(side * 5.65, 1.75, tz), Vector3(0.16, 1.25, 2.2), Color(0.05, 0.05, 0.06))
				var screen_c: Color = tv_colors[(idx + (0 if side < 0 else 2)) % tv_colors.size()]
				var screen := _add_decor_box(tv_frame, Vector3(-side * 0.10, 0.0, 0.0), Vector3(0.04, 1.10, 2.02), screen_c, screen_c, 1.9)
				stealable_props.append(tv_frame)
				var _keep = screen
		_spawn_clerk(Color(0.12, 0.34, 0.78), Vector3(0.0, 0.05, -4.8))

	elif room_type == "waffenladen":
		# Fictional Arcade Tactical & Gear Shop: Kevlar vests, baseball bat & glowing blue Arcade Taser displays!
		_add_solid_box(interior_root, Vector3(0.0, 0.55, -3.0), Vector3(5.8, 1.1, 0.95), Color(0.18, 0.16, 0.15))
		_add_decor_box(interior_root, Vector3(0.0, 2.95, -5.95), Vector3(6.6, 0.55, 0.12), Color(0.92, 0.18, 0.14), Color(0.96, 0.20, 0.14), 2.4)
		# Back gear rack with protective vests & arcade items
		_add_solid_box(interior_root, Vector3(0.0, 1.5, -5.75), Vector3(7.6, 2.6, 0.35), Color(0.12, 0.12, 0.13))
		for vx in [-2.6, -1.3, 0.0, 1.3, 2.6]:
			_add_decor_box(interior_root, Vector3(vx, 1.95, -5.50), Vector3(0.55, 0.68, 0.16), Color(0.10, 0.22, 0.34)) # Kevlar vest
			_add_decor_box(interior_root, Vector3(vx, 1.15, -5.50), Vector3(0.75, 0.14, 0.12), Color(0.22, 0.76, 1.0), Color(0.22, 0.76, 1.0), 1.4) # Arcade Taser
		# Side ammo/gear crates
		for side in [-1.0, 1.0]:
			_add_solid_box(interior_root, Vector3(side * 5.2, 0.70, 0.2), Vector3(1.2, 1.4, 5.5), Color(0.24, 0.26, 0.18))
		_spawn_clerk(Color(0.22, 0.22, 0.24), Vector3(0.0, 0.05, -4.3))

	elif room_type == "autohaus":
		# Auto-Center Berlin Showroom with 3 REAL 3D vehicles parked on display pedestals inside!
		_add_solid_box(interior_root, Vector3(0.0, 0.55, -6.2), Vector3(5.2, 1.1, 0.90), Color(0.14, 0.18, 0.24))
		_add_decor_box(interior_root, Vector3(0.0, 3.35, -7.70), Vector3(9.4, 0.62, 0.12), Color(1.0, 0.54, 0.08), Color(1.0, 0.54, 0.08), 2.6)
		# 3 Illuminated Showroom Pedestals + real 3D cars!
		_add_solid_box(interior_root, Vector3(-5.2, 0.10, -0.5), Vector3(3.2, 0.20, 5.6), Color(0.32, 0.34, 0.38))
		_add_solid_box(interior_root, Vector3(0.0, 0.10, -0.8), Vector3(3.2, 0.20, 5.6), Color(0.32, 0.34, 0.38))
		_add_solid_box(interior_root, Vector3(5.2, 0.10, -0.5), Vector3(3.2, 0.20, 5.6), Color(0.32, 0.34, 0.38))
		_spawn_showroom_car(interior_root, "pankow_coupe", Vector3(-5.2, 0.22, -0.5), 0.35)
		_spawn_showroom_car(interior_root, "grunewald_suv", Vector3(0.0, 0.22, -0.8), 0.0)
		_spawn_showroom_car(interior_root, "havel_sedan", Vector3(5.2, 0.22, -0.5), -0.35)
		_spawn_clerk(Color(0.12, 0.22, 0.44), Vector3(0.0, 0.05, -7.1))

	elif room_type == "spaeti":
		_add_solid_box(interior_root, Vector3(0.0, 0.55, -3.2), Vector3(4.8, 1.1, 0.95), Color(0.28, 0.19, 0.12))
		_add_solid_box(interior_root, Vector3(0.6, 1.24, -3.1), Vector3(0.55, 0.34, 0.42), Color(0.14, 0.16, 0.18), Color(0.12, 0.95, 0.35), 0.7)
		_add_decor_box(interior_root, Vector3(0.0, 2.75, -5.95), Vector3(5.8, 0.55, 0.12), Color(0.08, 0.85, 0.95), Color(0.10, 0.85, 1.0), 2.4)
		for z in [-3.0, -0.6, 1.8]:
			_add_solid_box(interior_root, Vector3(-5.5, 1.15, z), Vector3(0.85, 2.3, 1.9), Color(0.16, 0.48, 0.68), Color(0.45, 0.82, 0.98), 0.8)
		for z in [-2.6, 0.2, 2.8]:
			_add_solid_box(interior_root, Vector3(5.2, 0.95, z), Vector3(1.1, 1.9, 1.9), Color(0.74, 0.32, 0.18))
		_spawn_clerk(Color(0.16, 0.52, 0.32), Vector3(0.0, 0.05, -4.4))

	else:
		# Cozy Berlin Altbau-Wohnung (Safehouse)
		_add_solid_box(interior_root, Vector3(-4.0, 0.35, -3.8), Vector3(2.4, 0.65, 2.6), Color(0.24, 0.34, 0.52))
		_add_solid_box(interior_root, Vector3(3.6, 0.42, -1.5), Vector3(1.4, 0.82, 3.2), Color(0.48, 0.22, 0.18))
		_add_solid_box(interior_root, Vector3(0.0, 0.40, -1.5), Vector3(1.3, 0.45, 1.8), Color(0.32, 0.22, 0.14))
		_add_solid_box(interior_root, Vector3(-3.8, 1.35, 1.5), Vector3(0.2, 1.1, 2.0), Color(0.08, 0.10, 0.12), Color(0.25, 0.55, 0.85), 0.7)
		_add_solid_box(interior_root, Vector3(0.0, 2.2, -6.0), Vector3(3.6, 1.8, 0.08), Color(0.22, 0.36, 0.52), Color(0.35, 0.50, 0.70), 0.5)

func _spawn_clerk(jacket_tint: Color, pos: Vector3) -> void:
	clerk_npc = PersonScript.new()
	clerk_npc.role = "citizen"
	clerk_npc.tint = jacket_tint
	interior_root.add_child(clerk_npc)
	clerk_npc.position = pos

func _add_btn(label_txt: String, item_id: String, cost: int, is_safe: bool = false) -> void:
	var b := Button.new()
	b.text = label_txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(func():
		if is_safe:
			emit_signal("safehouse_action", item_id)
		else:
			emit_signal("purchase_item", item_id, cost)
	)
	shop_ui_box.add_child(b)

func _populate_ui(room_type: String, room_name: String) -> void:
	for child in shop_ui_box.get_children():
		if child != shop_title:
			child.queue_free()
	shop_title.text = room_name

	var hint := Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	shop_ui_box.add_child(hint)

	match room_type:
		"baeckerei":
			hint.text = "Frisch gebacken im Kiez! Sprich mit der Verkäuferin (E) und wähle „Ich möchte etwas kaufen“. Brötchen heilen oder wandern als Proviant ins Inventar (B)."
			_add_btn("🥐 Berliner Schrippe / Brötchen (+15 HP + Proviant) — 4 €", "buy_broetchen", 4)
			_add_btn("🍞 Frisches Kiez-Brot (+35 HP + Proviant) — 10 €", "buy_brot", 10)
			_add_btn("🍩 Pfannkuchen & Kaffee (+45 HP + 30s Sprint-Boost) — 14 €", "buy_kaffee", 14)
			_add_btn("⚠ TAGESKASSE ÜBERFALLEN [R] (+1★ Fahndung)", "rob_trigger", 0)
		"elektronik":
			hint.text = "4K-Fernseher & Kiez-Elektronik! Du kannst einen 4K-TV von der Wand KLAUEN und im Späti/Versteck für 550 € verkaufen!"
			_add_btn("📡 Polizei-Scanner (Fahndung sinkt 40% schneller!) — 320 €", "buy_scanner", 320)
			_add_btn("📺 4K Smart-TV kaufen (+3 Ruf im Kiez) — 380 €", "buy_tv", 380)
			_add_btn("⚠ 4K-FERNSEHER KLAUEN! [R] (Diebesgut 550 € · +2★)", "rob_trigger", 0)
		"waffenladen":
			hint.text = "Fiktive Arcade-Ausrüstung! Sprich mit dem Waffenhändler (E). Waffen nutzt du auf [F], wechseln mit [Y]."
			_add_btn("🛡 Kevlar-Schutzweste (+100 Panzerung) — 220 €", "armor", 220)
			_add_btn("🏏 Arcade-Baseballschläger (starker Schlag auf F) — 180 €", "buy_bat", 180)
			_add_btn("⚡ Arcade-Elektro-Taser (18m Betäubung auf F!) — 420 €", "buy_taser", 420)
			_add_btn("🔪 Kampfmesser (Nahkampf, stärker als Fäuste) — 85 €", "buy_knife", 85)
			_add_btn("⚠ AUSRÜSTUNG & KASSE KLAUEN! [R] (Gratis Taser+Weste · +3★)", "rob_trigger", 0)
		"autohaus":
			hint.text = "Showroom mit echten Fahrzeugen! Legal kaufen, tunen — oder direkt einen Luxuswagen KLAUEN & rausrasen!"
			_add_btn("🚙 Grunewald X5 SUV kaufen — 650 €", "buy_suv", 650)
			_add_btn("🏎 Pankow RS Sportcoupé kaufen — 950 €", "buy_coupe", 950)
			_add_btn("🚌 U6 SEV Linienbus chartern — 500 €", "buy_bus", 500)
			_add_btn("🔥 Turbo-Tuning (+22% Topspeed) — 450 €", "tune_turbo", 450)
			_add_btn("🛡 Fahrzeug-Panzerung (50% Schutz) — 400 €", "tune_armor", 400)
			_add_btn("⚠ PANKOW RS SHOWROOM-WAGEN KLAUEN! [R] (+3★)", "steal_coupe", 0)
			_add_btn("⚠ GRUNEWALD X5 SUV KLAUEN! (+3★)", "steal_suv", 0)
		"spaeti":
			hint.text = "Späti 24/7: Snacks, Erste Hilfe, Diebesgut verkaufen oder Kasse überfallen!"
			_add_btn("🥙 Döner & Mate (+45 HP) — 25 €", "snack", 25)
			_add_btn("⚡ Energy-Drink (35s Turbo-Sprint) — 15 €", "buy_kaffee", 15)
			_add_btn("🩹 Erste-Hilfe-Set (+100 HP) — 80 €", "medkit", 80)
			_add_btn("🔧 Werkzeug-Set (Auto reparieren) — 90 €", "repair_kit", 90)
			_add_btn("💰 Geklauten 4K-TV verkaufen (+550 € pro TV!)", "sell_tv", 0)
			_add_btn("⚠ KASSE ÜBERFALLEN [R] (+2★ Fahndung)", "rob_trigger", 0)
		_:
			hint.text = "Dein Berliner Versteck (Altbau-Wohnung). Erholen, Proviant essen, Diebesgut zu Geld machen & speichern!"
			_add_btn("🛏 Schlafen (100% HP + Speichern + 6 Std. vor)", "rest_save", 0, true)
			_add_btn("💰 Geklauten 4K-TV verkaufen (+550 €)", "sell_tv", 0, false)
			_add_btn("🌙 Auf Berliner Nacht umschalten", "time_night", 0, true)
			_add_btn("☀ Auf Berliner Tag umschalten", "time_day", 0, true)

	_add_btn("← Gebäude verlassen [E]", "exit", 0, true)
