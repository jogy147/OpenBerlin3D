extends Node3D
## OpenBerlin3D 0.3 — Main Open-World Gameplay Orchestrator (GTA IV Atmosphere × GTA VI Features).
## Integrates:
## - 52-tile (52 km²) Berlin OSM map (Alt-Tegel to Leopoldplatz/Wedding & full U6 SEV corridor)
## - 9 vehicle classes (incl. U6 SEV Double-Decker Bus, Grunewald SUV, Bau-LKW)
## - Working German Traffic Lights (Ampeln), Berlin Baustellen & real Tree/Lamp/Prop Collisions
## - Enterable 3D Buildings (Kiez-Späti Shop + Arcade Robbery, Autohaus & Tuning, Altbau Safehouse)
## - Pure-GDScript Procedural Sound Engine (Engine RPM, Drift, Crashes, Martinshorn Siren, Rain, Alarm)
## - OSM Road-Network A* GPS Routing (Minimap + Interactive Fullscreen Map) & Smart Police Pursuit
## - GTA IV Dynamic Sky, Weather (Rain + Wet Reflective Asphalt + 3D Rain Streaks), Night Windows & Bloom
## - GTA VI Kiez-Smartphone (P), 16 Missions, In-World Contacts, HP/Armor & Virchow-Klinikum Respawn

const State = preload("res://scripts/gameplay/game_state.gd")
const Controls = preload("res://scripts/gameplay/controls.gd")
const Person = preload("res://scripts/gameplay/person.gd")
const Car = preload("res://scripts/gameplay/car.gd")
const WorldManager = preload("res://scripts/gameplay/world_manager.gd")
const TrafficManager = preload("res://scripts/gameplay/traffic_manager.gd")
const PoliceManager = preload("res://scripts/gameplay/police_manager.gd")
const RoadNavigator = preload("res://scripts/gameplay/road_navigator.gd")
const InteriorManager = preload("res://scripts/gameplay/interior_manager.gd")
const AudioManager = preload("res://scripts/gameplay/audio_manager.gd")
const NetworkManager = preload("res://scripts/gameplay/network_manager.gd")
const Minimap = preload("res://scripts/gameplay/minimap.gd")
const WorldMap = preload("res://scripts/gameplay/world_map.gd")
const PhoneUI = preload("res://scripts/gameplay/phone_ui.gd")
const DialogueUI = preload("res://scripts/gameplay/dialogue_ui.gd")
const DialogueData = preload("res://scripts/gameplay/dialogue_data.gd")
const CityVoices = preload("res://scripts/gameplay/city_voices.gd")

const SAVE := "user://openberlin_progress_v3.json"
const WEATHER_NAMES := ["Klarer Berlin-Tag", "GTA-IV Bewölkt", "Berliner Regen", "Abend-Nebel"]
const GFX_NAMES := ["Laptop-Schnell", "Mittel", "GTA-IV Hoch", "GTA-Ultra"]

var state := State.new()
var world_mgr: WorldManager
var traffic_mgr: TrafficManager
var police_mgr: PoliceManager
var road_nav: RoadNavigator
var interior_mgr: InteriorManager
var audio_mgr: AudioManager
var net_mgr: NetworkManager
var player: Person
var current_car: Car
var last_player_car: Car
var camera: Camera3D
var sun: DirectionalLight3D
var night_fill_light: OmniLight3D
var sky_env: Environment
var sky_mat: ProceduralSkyMaterial
var marker: Node3D
var minimap: Minimap
var world_map: WorldMap
var phone_ui: PhoneUI
var dialogue_ui: DialogueUI
var city_voices: CityVoices
var talk_partner: Node3D = null # Passant, mit dem gerade gesprochen wird
var fade_rect: ColorRect
var transition_busy := false # Tür-Überblendung läuft
var last_witness_time := -99.0
var pickpocket_cd: Dictionary = {} # ped instance id -> sim_time bis zur nächsten Chance
var market_price := 150 # Tagespreis des Schwarzmarkts, wird pro Besuch neu gewürfelt

# 3D Rain MultiMesh (1 draw call, GTA IV wet atmosphere!)
var rain_mmi: MultiMeshInstance3D
var rain_offsets: Array[Vector3] = []
const RAIN_COUNT := 200

# HUD nodes
var hud_left: Label
var hud_right: Label
var mission_card: Label
var prompt_lbl: Label
var banner_lbl: Label
var banner_timer := 0.0
var last_district_banner := ""
var sprint_boost_timer := 0.0
var taser_beam: MeshInstance3D
var taser_beam_timer := 0.0
var chat_feed: Label
var chat_input: LineEdit
var chat_panel: PanelContainer
var menu: PanelContainer
var typing_chat := false

var paused := false
var yaw := 0.0
var cam_mode := 1 # 0=Nah, 1=Standard, 2=Weit
var perf_lbl: Label
var perf_visible := false
var perf_timer := 0.0
var perf_slow_time := 0.0
var auto_quality := true # F8-Overlay zeigt Bildrate; bei dauerhaft < 28 FPS sinkt die Grafikstufe automatisch
var gfx_profile := 2 # Default: 2 = GTA-IV Hoch (beautiful glow, ProceduralSky & shadows; F3 switches 0..3!)
var weather_mode := 1 # Default: 1 = GTA-IV atmospheric Berlin overcast/golden haze (F2 cycles 0..3)
var wetness := 0.18
var cam_shake := 0.0
var hud_accum := 0.0
var gps_accum := 0.0
var sim_time := 96.0 # Starts mid-morning/afternoon
var mission_choice := 0
var mission_waypoints: Array[Vector3] = []
var custom_waypoint := Vector3.ZERO
var has_custom_waypoint := false
var active_gps_route := PackedVector3Array()
var last_pad := false
var is_night := false
var night_factor := 0.0

func _ready() -> void:
	if OS.get_cmdline_user_args().has("--city-preview") or OS.get_cmdline_args().has("--city-preview"):
		get_tree().call_deferred("change_scene_to_file", "res://scenes/main.tscn")
		return
	randomize()
	Controls.install()
	_setup_atmosphere()
	_setup_rain_system()

	audio_mgr = AudioManager.new()
	audio_mgr.name = "AudioManager"
	add_child(audio_mgr)

	world_mgr = WorldManager.new()
	world_mgr.name = "WorldManager"
	add_child(world_mgr)
	world_mgr.initialize()

	road_nav = RoadNavigator.new()
	road_nav.sync_from_world(world_mgr)

	player = Person.new()
	player.is_player = true
	player.role = "player"
	player.tint = Color(0.14, 0.28, 0.42)
	add_child(player)
	player.global_position = world_mgr.spawn_pos

	traffic_mgr = TrafficManager.new()
	traffic_mgr.name = "TrafficManager"
	add_child(traffic_mgr)
	traffic_mgr.initialize(world_mgr, world_mgr.spawn_pos)

	police_mgr = PoliceManager.new()
	police_mgr.name = "PoliceManager"
	add_child(police_mgr)
	police_mgr.initialize(world_mgr, road_nav)

	interior_mgr = InteriorManager.new()
	interior_mgr.name = "InteriorManager"
	add_child(interior_mgr)
	interior_mgr.purchase_item.connect(_on_shop_purchase)
	interior_mgr.theft_completed.connect(_on_theft_completed)
	interior_mgr.safehouse_action.connect(_on_safehouse_action)

	# Glowing electric Arcade Taser beam mesh (hidden until fired with F)
	taser_beam = MeshInstance3D.new()
	var tb_box := BoxMesh.new()
	tb_box.size = Vector3(0.08, 0.08, 16.0)
	taser_beam.mesh = tb_box
	var tb_mat := StandardMaterial3D.new()
	tb_mat.albedo_color = Color(0.28, 0.90, 1.0)
	tb_mat.emission_enabled = true
	tb_mat.emission = Color(0.22, 0.85, 1.0)
	tb_mat.emission_energy_multiplier = 4.5
	taser_beam.material_override = tb_mat
	taser_beam.visible = false
	add_child(taser_beam)

	net_mgr = NetworkManager.new()
	net_mgr.name = "NetworkManager"
	add_child(net_mgr)
	net_mgr.status_changed.connect(func(txt: String):
		state.message = txt
		if phone_ui and phone_ui.visible:
			phone_ui.rebuild()
	)
	net_mgr.chat_received.connect(func(_line: String):
		_refresh_chat_feed()
		if audio_mgr:
			audio_mgr.play_mission(false)
	)
	net_mgr.peer_list_changed.connect(func():
		if phone_ui and phone_ui.visible:
			phone_ui.rebuild()
	)
	net_mgr.env_synced.connect(func(s_time: float, w_mode: int):
		if absf(sim_time - s_time) > 4.0:
			sim_time = s_time
		weather_mode = clampi(w_mode, 0, WEATHER_NAMES.size() - 1)
	)

	camera = Camera3D.new()
	camera.current = true
	camera.fov = 68.0
	camera.far = 580.0
	add_child(camera)

	_apply_gfx_profile()
	_create_mission_marker()
	_make_hud()
	_make_transition_fade()
	dialogue_ui = DialogueUI.new()
	dialogue_ui.name = "DialogueUI"
	add_child(dialogue_ui)
	dialogue_ui.choice_made.connect(_on_dialogue_choice)
	dialogue_ui.dialog_closed.connect(_on_dialog_closed)
	city_voices = CityVoices.new()
	city_voices.name = "CityVoices"
	add_child(city_voices)
	city_voices.initialize(traffic_mgr)
	_update_day_night_weather(0.016)
	_update_camera(1.0)
	_update_hud()
	if OS.get_cmdline_user_args().has("--self-test") or OS.get_cmdline_args().has("--self-test"):
		call_deferred("_run_self_test")

func _run_self_test() -> void:
	for _i in range(6):
		await get_tree().physics_frame
	print("SELF_TEST_OK: version=0.4.0 tiles=%d loaded=%d cars=%d peds=%d ampeln=%d baustellen=%d shops=%d garages=%d mp=%s" % [
		world_mgr.real_tiles_count, world_mgr.loaded_nodes.size(), traffic_mgr.cars.size(),
		traffic_mgr.pedestrians.size(), world_mgr.active_signals.size(), world_mgr.construction_sites.size(),
		world_mgr.shops.size(), world_mgr.garages.size(), str(net_mgr != null)
	])
	get_tree().quit(0)

func _setup_atmosphere() -> void:
	var we := WorldEnvironment.new()
	sky_env = Environment.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.24, 0.44, 0.68)
	sky_mat.sky_horizon_color = Color(0.64, 0.68, 0.72)
	sky_mat.ground_bottom_color = Color(0.14, 0.15, 0.16)
	sky_mat.ground_horizon_color = Color(0.42, 0.44, 0.46)
	sky_mat.sun_angle_max = 18.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky_env.background_mode = Environment.BG_SKY
	sky_env.sky = sky
	sky_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	sky_env.ambient_light_sky_contribution = 0.72
	sky_env.ambient_light_energy = 0.72
	sky_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	sky_env.tonemap_exposure = 1.05
	sky_env.adjustment_enabled = true
	sky_env.adjustment_contrast = 1.08
	sky_env.adjustment_saturation = 0.90 # Signature gritty GTA IV desaturated filmic Berlin look!
	sky_env.fog_enabled = true
	sky_env.fog_light_color = Color(0.56, 0.62, 0.68)
	sky_env.fog_density = 0.0012
	sky_env.glow_enabled = true
	sky_env.glow_intensity = 0.55
	sky_env.glow_strength = 0.85
	sky_env.glow_bloom = 0.18
	sky_env.glow_hdr_threshold = 1.05
	we.environment = sky_env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	add_child(sun)

	# Warm urban streetlamp ambient pool around player at night
	night_fill_light = OmniLight3D.new()
	night_fill_light.omni_range = 24.0
	night_fill_light.light_color = Color(1.0, 0.78, 0.44)
	night_fill_light.light_energy = 0.0
	add_child(night_fill_light)

func _setup_rain_system() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(0.025, 1.35, 0.025)
	mm.mesh = bm
	mm.instance_count = RAIN_COUNT

	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.76, 0.84, 0.94, 0.36)
	rmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	rain_mmi = MultiMeshInstance3D.new()
	rain_mmi.multimesh = mm
	rain_mmi.material_override = rmat
	rain_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_mmi.visible = false
	add_child(rain_mmi)

	for _i in range(RAIN_COUNT):
		rain_offsets.append(Vector3(randf_range(-18.0, 18.0), randf_range(0.0, 18.0), randf_range(-18.0, 18.0)))

func _apply_gfx_profile() -> void:
	match gfx_profile:
		0: # Laptop-Schnell
			sun.shadow_enabled = false
			sky_env.glow_enabled = false
			sky_env.ssao_enabled = false
			camera.far = 380.0
		1: # Mittel
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			sun.directional_shadow_max_distance = 95.0
			sky_env.glow_enabled = true
			sky_env.ssao_enabled = false
			camera.far = 520.0
		2: # GTA-IV Hoch (Empfohlen!)
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_max_distance = 165.0
			sky_env.glow_enabled = true
			sky_env.ssao_enabled = false
			camera.far = 760.0
		3: # GTA-Ultra (Max Grafik!)
			sun.shadow_enabled = true
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_max_distance = 240.0
			sky_env.glow_enabled = true
			sky_env.ssao_enabled = true
			sky_env.ssao_radius = 1.4
			sky_env.ssao_intensity = 1.35
			camera.far = 1100.0

func _create_mission_marker() -> void:
	marker = Node3D.new()
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.8
	cyl.bottom_radius = 2.8
	cyl.height = 0.14
	ring.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.74, 0.12)
	mat.emission_enabled = true
	mat.emission = Color(0.95, 0.65, 0.06)
	mat.emission_energy_multiplier = 2.2
	ring.material_override = mat
	marker.add_child(ring)

	var beam := MeshInstance3D.new()
	var bcyl := CylinderMesh.new()
	bcyl.top_radius = 0.35
	bcyl.bottom_radius = 1.4
	bcyl.height = 42.0
	beam.mesh = bcyl
	beam.position.y = 21.0
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.98, 0.78, 0.16, 0.24)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.emission_enabled = true
	bmat.emission = Color(0.98, 0.72, 0.10)
	bmat.emission_energy_multiplier = 1.6
	beam.material_override = bmat
	marker.add_child(beam)
	add_child(marker)
	marker.hide()

func _make_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)

	# Top-left: District, FPS, Cash, Rep, Wanted, Weather
	var top_l := PanelContainer.new()
	top_l.position = Vector2(14, 12)
	top_l.custom_minimum_size = Vector2(495, 114)
	canvas.add_child(top_l)
	hud_left = Label.new()
	hud_left.add_theme_font_size_override("font_size", 15)
	top_l.add_child(hud_left)

	# Top-right: Vehicle speed, damage, active mission & timer
	var top_r := PanelContainer.new()
	top_r.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	top_r.offset_left = -450
	top_r.offset_right = -14
	top_r.offset_top = 12
	top_r.offset_bottom = 130
	canvas.add_child(top_r)
	hud_right = Label.new()
	hud_right.add_theme_font_size_override("font_size", 15)
	hud_right.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_r.add_child(hud_right)

	# Performance overlay (F8): FPS, Draw-Calls, Kacheln, Grafikstufe
	perf_lbl = Label.new()
	perf_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	perf_lbl.offset_left = 14
	perf_lbl.offset_top = -120
	perf_lbl.add_theme_font_size_override("font_size", 13)
	perf_lbl.add_theme_color_override("font_color", Color(0.72, 1.0, 0.72))
	perf_lbl.visible = false
	canvas.add_child(perf_lbl)

	# Center GTA Cinematic Banner (District changes, Mission Complete, Arrested, Robbery!)
	banner_lbl = Label.new()
	banner_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner_lbl.offset_left = -380
	banner_lbl.offset_right = 380
	banner_lbl.offset_top = 138
	banner_lbl.offset_bottom = 205
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_lbl.add_theme_font_size_override("font_size", 32)
	banner_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	banner_lbl.add_theme_constant_override("outline_size", 8)
	banner_lbl.hide()
	canvas.add_child(banner_lbl)

	# Bottom-left: Live 2D Berlin Radar Minimap + HP/Armor bars
	minimap = Minimap.new()
	minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.offset_left = 14
	minimap.offset_right = 234
	minimap.offset_top = -256
	minimap.offset_bottom = -14
	canvas.add_child(minimap)

	# Bottom-right: Contextual prompt & controls
	var bottom := PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 248
	bottom.offset_right = -16
	bottom.offset_top = -100
	bottom.offset_bottom = -14
	canvas.add_child(bottom)
	prompt_lbl = Label.new()
	prompt_lbl.add_theme_font_size_override("font_size", 14)
	prompt_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(prompt_lbl)

	# Live Multiplayer In-Game Chat Feed + Input (Key: T)
	chat_panel = PanelContainer.new()
	chat_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	chat_panel.offset_left = 14
	chat_panel.offset_right = 410
	chat_panel.offset_top = -418
	chat_panel.offset_bottom = -266
	canvas.add_child(chat_panel)
	var chat_v := VBoxContainer.new()
	chat_panel.add_child(chat_v)
	chat_feed = Label.new()
	chat_feed.add_theme_font_size_override("font_size", 13)
	chat_feed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chat_feed.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chat_v.add_child(chat_feed)
	chat_input = LineEdit.new()
	chat_input.placeholder_text = "Nachricht an Freunde schreiben (Enter senden, Esc abbrechen)..."
	chat_input.hide()
	chat_input.text_submitted.connect(func(txt: String):
		net_mgr.send_chat(txt)
		chat_input.text = ""
		chat_input.hide()
		typing_chat = false
	)
	chat_v.add_child(chat_input)
	chat_panel.hide()

	# GTA VI Kiez-Smartphone (P) + Online Multiplayer Lobby (F6)
	phone_ui = PhoneUI.new()
	canvas.add_child(phone_ui)
	phone_ui.start_mission_requested.connect(_start_mission_by_index)
	phone_ui.call_requested.connect(_on_phone_call)
	phone_ui.order_vehicle_requested.connect(_on_order_vehicle)
	phone_ui.mp_host_requested.connect(func(pname: String, port: int):
		net_mgr.host_server(pname, port)
		chat_panel.show()
	)
	phone_ui.mp_join_requested.connect(func(ip: String, pname: String, port: int):
		net_mgr.join_server(ip, pname, port)
		chat_panel.show()
	)
	phone_ui.mp_disconnect_requested.connect(func():
		net_mgr.disconnect_mp()
		chat_panel.hide()
	)
	phone_ui.mp_gps_friend_requested.connect(func(pid: int):
		var fp: Variant = net_mgr.get_peer_position(pid)
		if fp is Vector3:
			custom_waypoint = fp
			has_custom_waypoint = true
			gps_accum = 99.0
			state.message = "GPS-Route direkt zum Freund gesetzt!"
	)
	phone_ui.mp_tp_friend_requested.connect(func(pid: int):
		var fp: Variant = net_mgr.get_peer_position(pid)
		if fp is Vector3:
			if interior_mgr.active:
				interior_mgr.exit_building()
			var target_p: Vector3 = (fp as Vector3) + Vector3(3.5, 0.3, 3.5)
			if current_car != null:
				current_car.global_position = target_p
				current_car.speed = 0.0
			else:
				player.global_position = target_p
			world_mgr.update_streaming(target_p, true)
			state.message = "Direkt zu deinem Freund in Berlin teleportiert!"
	)
	phone_ui.weather_set_requested.connect(func(widx: int):
		weather_mode = widx
		state.message = "Wetter: %s (F2)" % WEATHER_NAMES[weather_mode]
	)
	phone_ui.time_set_requested.connect(func(hval: float):
		_set_clock_hour(hval)
		state.message = "Uhrzeit umgestellt auf %02d:00 Uhr." % int(hval)
	)
	phone_ui.gfx_set_requested.connect(func(gidx: int):
		gfx_profile = gidx
		_apply_gfx_profile()
		state.message = "Grafik-Profil: %s (F3)" % GFX_NAMES[gfx_profile]
	)
	phone_ui.open_map_requested.connect(func():
		phone_ui.hide()
		_toggle_world_map()
	)
	phone_ui.mute_toggled.connect(func():
		var m := audio_mgr.toggle_mute()
		state.message = "Ton: %s (F4)" % ("STUMM" if m else "AN")
	)
	phone_ui.save_requested.connect(save_progress)

	# Fullscreen Interactive 33-Tile Berlin City Map (Tab)
	world_map = WorldMap.new()
	canvas.add_child(world_map)
	world_map.custom_waypoint_set.connect(func(wp: Vector3):
		custom_waypoint = wp
		has_custom_waypoint = true
		gps_accum = 99.0
		state.message = "GPS-Ziel gesetzt (%s)! Folge der lila Route." % world_mgr.get_district_name(wp)
	)
	world_map.custom_waypoint_cleared.connect(func():
		has_custom_waypoint = false
		active_gps_route = PackedVector3Array()
		state.message = "Eigenes GPS-Ziel gelöscht."
	)

	# Center Pause Menu
	menu = PanelContainer.new()
	menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	menu.offset_left = -260
	menu.offset_right = 260
	menu.offset_top = -225
	menu.offset_bottom = 225
	canvas.add_child(menu)
	var v := VBoxContainer.new()
	menu.add_child(v)
	var title := Label.new()
	title.text = "OPENBERLIN3D 1.0 RC1 · PAUSE & MENÜ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	v.add_child(title)
	mission_card = Label.new()
	mission_card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(mission_card)

	var buttons := [
		"Weiterspielen",
		"Online / Multiplayer (F6)",
		"Nächste Mission starten (M)",
		"Stadtkarte öffnen (Tab)",
		"Kiez-Smartphone öffnen (P)",
		"Stadtvorschau (52 Kacheln)",
		"Speichern (F5)",
		"Laden (F9)",
		"Beenden",
	]
	for item in buttons:
		var btn := Button.new()
		btn.text = item
		v.add_child(btn)
		btn.pressed.connect(func():
			match item:
				"Weiterspielen": toggle_pause()
				"Online / Multiplayer (F6)":
					toggle_pause()
					_open_phone("online")
				"Nächste Mission starten (M)":
					toggle_pause()
					start_selected_mission()
				"Stadtkarte öffnen (Tab)":
					toggle_pause()
					_toggle_world_map()
				"Kiez-Smartphone öffnen (P)":
					toggle_pause()
					_open_phone("")
				"Stadtvorschau (52 Kacheln)":
					get_tree().change_scene_to_file("res://scenes/main.tscn")
				"Speichern (F5)": save_progress()
				"Laden (F9)": load_progress()
				"Beenden": get_tree().quit()
		)
	menu.hide()

func _set_clock_hour(target_hour: float) -> void:
	# Maps 0..24h onto sim_time (20s per in-game hour -> 480s full day)
	var shifted := fposmod(target_hour - 9.0, 24.0)
	sim_time = shifted * 20.0

func _update_perf(delta: float) -> void:
	## Misst die Bildrate einmal pro Sekunde, zeigt sie an und senkt die Grafikstufe bei Dauerlast.
	perf_timer += delta
	if perf_timer < 1.0:
		return
	perf_timer = 0.0
	var fps := Engine.get_frames_per_second()
	if perf_visible:
		var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		perf_lbl.text = "FPS %d · Draw-Calls %d · Kacheln %d · Grafik %s · Auto %s" % [
			fps, draws, world_mgr.real_tiles_count, GFX_NAMES[gfx_profile], "AN" if auto_quality else "AUS"]
	if not auto_quality or gfx_profile == 0:
		perf_slow_time = 0.0
		return
	if fps < 28:
		perf_slow_time += 1.0
		if perf_slow_time >= 4.0:
			perf_slow_time = 0.0
			gfx_profile -= 1
			_apply_gfx_profile()
			state.message = "Bildrate niedrig: Grafik automatisch auf %s gestellt (F3 · F8 zeigt FPS)." % GFX_NAMES[gfx_profile]
	else:
		perf_slow_time = 0.0

func _physics_process(delta: float) -> void:
	if paused or world_map.visible:
		return
	_update_perf(delta)
	sim_time += delta
	_update_day_night_weather(delta)

	var inside: bool = interior_mgr.active
	var actor_pos := _actor_position()

	if not inside:
		world_mgr.update_streaming(actor_pos)
		world_mgr.update_world_dynamics(delta)
		road_nav.sync_from_world(world_mgr)
	else:
		interior_mgr.update_interior(delta)

	var talking_now := typing_chat or dialogue_ui.is_open()
	var direction := Vector2.ZERO if talking_now else Controls.movement()
	var walk_spd := 0.0
	if current_car != null and not inside:
		var use_nitro := (not typing_chat) and Input.is_action_pressed("ob_sprint")
		current_car.drive(direction, false if typing_chat else Input.is_action_pressed("ob_brake"), delta, use_nitro)
		if current_car.nitro_active:
			cam_shake = maxf(cam_shake, 0.08)
		player.global_position = current_car.global_position
		yaw = lerp_angle(yaw, current_car.rotation.y, clampf(delta * 3.5, 0.0, 1.0))
	else:
		var move_dir := Basis(Vector3.UP, yaw) * Vector3(direction.x, 0.0, direction.y)
		if sprint_boost_timer > 0.0:
			sprint_boost_timer = maxf(0.0, sprint_boost_timer - delta)
		var sprint_spd := 10.2 if sprint_boost_timer > 0.0 else 7.6
		var spd := (sprint_spd if (not typing_chat and Input.is_action_pressed("ob_sprint")) else 4.3)
		if inside:
			spd = minf(spd, 4.6)
		player.walk(move_dir, spd, delta, (not talking_now and Input.is_action_just_pressed("ob_jump") and not inside))
		if move_dir.length() > 0.1:
			walk_spd = spd

	actor_pos = _actor_position()
	if not inside:
		city_voices.update(delta, {"wanted": state.wanted, "night": is_night, "focus": actor_pos})
	_update_interaction_prompt()
	var impact: Dictionary = {}
	if not inside:
		impact = traffic_mgr.update_city(delta, actor_pos, current_car, police_mgr.patrol_cars, state.wanted, is_night)

	if current_car != null and not inside:
		var wall_dmg: float = current_car.consume_crash_damage()
		var hit_lbl: String = current_car.consume_hit_label()
		var car_dmg: float = float(impact.get("car_hit_dmg", 0.0))
		var peds_hit: int = int(impact.get("peds_hit", 0))
		var total_dmg := maxf(wall_dmg, car_dmg)
		if peds_hit > 0:
			_witnesses_call(actor_pos, "Unfall", false)
			cam_shake = maxf(cam_shake, 0.35)
			audio_mgr.play_crash(0.45)
			state.raise_wanted(1)
			state.message = "Passant angefahren! Polizei alarmiert (Fahndung %d★)!" % state.wanted
		elif bool(impact.get("hit_police", false)):
			cam_shake = maxf(cam_shake, 0.58)
			audio_mgr.play_crash(0.85)
			state.raise_wanted(1)
			state.message = "Streifenwagen gerammt! Zustand %d%% · Fahndung %d★" % [int(current_car.integrity), state.wanted]
		elif total_dmg >= 4.0:
			cam_shake = maxf(cam_shake, clampf(total_dmg * 0.025, 0.20, 0.78))
			audio_mgr.play_crash(clampf(total_dmg / 32.0, 0.25, 1.0))
			if total_dmg >= 18.0:
				# Severe high-speed crash also injures driver slightly!
				if state.damage_player(total_dmg * 0.45):
					_trigger_hospital_respawn()
					return
			if current_car.integrity <= 0.0:
				state.message = "Totalschaden! Aussteigen (E) oder in grüner Kiez-Werkstatt (G) reparieren."
			elif not hit_lbl.is_empty():
				state.message = "%s Fahrzeugzustand: %d%%" % [hit_lbl, int(current_car.integrity)]
			else:
				state.message = "Unfall! Fahrzeugzustand: %d%%" % int(current_car.integrity)

	var p_res: Dictionary = police_mgr.update_pursuit(delta, interior_mgr.return_pos if inside else actor_pos, state.wanted, current_car != null, is_night, inside)
	state.update_heat(delta, bool(p_res.detected))
	if float(p_res.get("player_dmg", 0.0)) > 0.0:
		if state.damage_player(float(p_res.player_dmg)):
			_trigger_hospital_respawn()
			return
	if bool(p_res.caught):
		state.caught()
		_show_banner("FESTGENOMMEN!", Color(0.98, 0.24, 0.20), 3.2)
		_reset_actor()

	state.tick_mission(delta)
	if not inside:
		_update_mission_marker(actor_pos)
		if actor_pos.y < -6.0:
			_reset_actor()
		_update_gps_route(delta, actor_pos)

	# Continuous Procedural Audio (Engine, Drift, Police Martinshorn, Rain, Footsteps)
	var siren_active := (state.wanted > 0 and not inside) or (current_car != null and current_car.is_police and current_car.siren_on)
	audio_mgr.update_continuous(
		delta,
		current_car != null and not inside,
		current_car.speed if current_car != null else 0.0,
		current_car.max_speed if current_car != null else 26.0,
		current_car.is_bus if current_car != null else false,
		current_car.is_drifting if current_car != null else false,
		siren_active,
		1.0 if (weather_mode == 2 and not inside) else 0.0,
		walk_spd
	)

	_update_camera(delta)
	if taser_beam_timer > 0.0:
		taser_beam_timer -= delta
		if taser_beam_timer <= 0.0 and taser_beam:
			taser_beam.visible = false
	if banner_timer > 0.0:
		banner_timer -= delta
		banner_lbl.modulate.a = clampf(banner_timer * 1.4, 0.0, 1.0)
		if banner_timer <= 0.0:
			banner_lbl.hide()
	hud_accum += delta
	if hud_accum >= 0.10:
		hud_accum = 0.0
		_update_hud()

	var radar_pos := interior_mgr.return_pos if inside else actor_pos
	var net_district: String = world_mgr.get_district_name(radar_pos)
	net_mgr.update_network(
		delta,
		radar_pos,
		current_car.rotation.y if (current_car != null and not inside) else yaw,
		current_car != null and not inside,
		current_car.vehicle_id if current_car != null else "",
		current_car.body_color if current_car != null else Color.WHITE,
		current_car.speed if current_car != null else 0.0,
		current_car.steer_angle if current_car != null else 0.0,
		current_car.lights_on if current_car != null else false,
		current_car.siren_on if current_car != null else false,
		walk_spd,
		state.wanted,
		net_district,
		inside,
		sim_time,
		weather_mode
	)

	var gps_target := _active_gps_target()
	minimap.update_radar(
		world_mgr,
		radar_pos,
		current_car.rotation.y if (current_car != null and not inside) else yaw,
		traffic_mgr.cars,
		police_mgr.patrol_cars,
		gps_target.active,
		gps_target.pos,
		active_gps_route,
		state.wanted,
		police_mgr.last_known_pos,
		police_mgr.search_radius,
		state.health,
		state.armor,
		delta,
		net_mgr.get_peer_summaries()
	)

func _active_gps_target() -> Dictionary:
	if state.mission >= 0 and not mission_waypoints.is_empty():
		return {"active": true, "pos": _current_waypoint()}
	if has_custom_waypoint:
		return {"active": true, "pos": custom_waypoint}
	return {"active": false, "pos": Vector3.ZERO}

func _update_gps_route(delta: float, actor_pos: Vector3) -> void:
	var tgt := _active_gps_target()
	if not tgt.active:
		active_gps_route = PackedVector3Array()
		return
	if has_custom_waypoint and state.mission < 0 and actor_pos.distance_to(custom_waypoint) < 16.0:
		has_custom_waypoint = false
		active_gps_route = PackedVector3Array()
		audio_mgr.play_mission(false)
		state.message = "GPS-Ziel erreicht!"
		return
	gps_accum += delta
	if gps_accum >= 0.85:
		gps_accum = 0.0
		active_gps_route = road_nav.find_route(actor_pos, tgt.pos, 320)

func _update_day_night_weather(delta: float) -> void:
	var cycle := fmod(sim_time / 480.0, 1.0)
	var elev := sin(cycle * TAU) # >0 day, <0 night
	is_night = elev < 0.08
	night_factor = clampf((0.18 - elev) / 0.42, 0.0, 1.0)

	sun.rotation_degrees.x = lerpf(-8.0, -68.0, clampf((elev + 0.2) / 1.2, 0.0, 1.0))
	var weather_sun_scale := 1.0 if weather_mode == 0 else (0.72 if weather_mode == 1 else (0.45 if weather_mode == 2 else 0.58))
	sun.light_energy = clampf((0.16 + maxf(0.0, elev) * 1.22) * weather_sun_scale, 0.14, 1.38)

	# GTA IV atmospheric sky palette by time-of-day + weather
	var top_col: Color
	var hor_col: Color
	if elev > 0.25:
		if weather_mode == 0:
			top_col = Color(0.22, 0.48, 0.82)
			hor_col = Color(0.68, 0.78, 0.88)
			sun.light_color = Color(1.0, 0.97, 0.90)
		elif weather_mode == 1: # Signature GTA IV moody Liberty/Berlin overcast
			top_col = Color(0.32, 0.38, 0.44)
			hor_col = Color(0.62, 0.63, 0.61)
			sun.light_color = Color(0.96, 0.90, 0.78)
		elif weather_mode == 2: # Berliner Regen
			top_col = Color(0.16, 0.20, 0.25)
			hor_col = Color(0.36, 0.40, 0.45)
			sun.light_color = Color(0.76, 0.82, 0.90)
		else: # Nebel
			top_col = Color(0.46, 0.50, 0.54)
			hor_col = Color(0.66, 0.68, 0.70)
			sun.light_color = Color(0.94, 0.92, 0.86)
	elif elev > -0.10:
		var t := clampf((elev + 0.10) / 0.35, 0.0, 1.0)
		top_col = Color(0.08, 0.10, 0.20).lerp(Color(0.38, 0.32, 0.46), t)
		hor_col = Color(0.16, 0.16, 0.24).lerp(Color(0.88, 0.48, 0.28), t)
		sun.light_color = Color(1.0, 0.66, 0.38)
	else:
		top_col = Color(0.02, 0.03, 0.07)
		hor_col = Color(0.07, 0.09, 0.15)
		sun.light_color = Color(0.55, 0.66, 0.88)

	sky_mat.sky_top_color = top_col
	sky_mat.sky_horizon_color = hor_col
	sky_env.fog_light_color = hor_col
	sky_env.ambient_light_energy = lerpf(0.76, 0.26, night_factor) * (0.78 if weather_mode == 2 else 1.0)

	var base_fog := 0.00055 if gfx_profile >= 2 else 0.0014
	if weather_mode == 2:
		base_fog = 0.0022
	elif weather_mode == 3:
		base_fog = 0.0038
	elif weather_mode == 1:
		base_fog *= 1.35
	sky_env.fog_density = base_fog

	# Smoothly drive wet reflective asphalt & glowing night windows!
	var target_wet := 0.95 if weather_mode == 2 else (0.28 if weather_mode == 1 else 0.0)
	wetness = move_toward(wetness, target_wet, delta * 0.25)
	if world_mgr:
		world_mgr.set_environment_state(night_factor, wetness)

	# Warm streetlamp ambient fill near player at night
	night_fill_light.global_position = _actor_position() + Vector3(0, 6.5, 0)
	night_fill_light.light_energy = lerpf(0.0, 1.4, night_factor) if not interior_mgr.active else 0.0

	# Animate 3D Berlin Rain Streaks around camera when raining!
	var raining := (weather_mode == 2) and not interior_mgr.active
	rain_mmi.visible = raining
	if raining:
		var cam_p := camera.global_position
		var mm := rain_mmi.multimesh
		for i in range(RAIN_COUNT):
			var o := rain_offsets[i]
			o.y -= delta * 24.0
			o.x -= delta * 1.8
			if o.y < -4.0:
				o.y = randf_range(12.0, 18.0)
				o.x = randf_range(-18.0, 18.0)
				o.z = randf_range(-18.0, 18.0)
			rain_offsets[i] = o
			mm.set_instance_transform(i, Transform3D(Basis(), cam_p + o))

func _current_waypoint() -> Vector3:
	if state.mission < 0 or mission_waypoints.is_empty():
		return Vector3.ZERO
	return mission_waypoints[clampi(state.mission_stage - 1, 0, mission_waypoints.size() - 1)]

func _update_mission_marker(actor_pos: Vector3) -> void:
	if state.mission < 0:
		if has_custom_waypoint:
			marker.global_position = custom_waypoint + Vector3(0, 0.10, 0)
			marker.show()
		else:
			marker.hide()
		return
	var target := _current_waypoint()
	marker.global_position = target + Vector3(0, 0.10, 0)
	marker.show()
	var reach_r := 6.5 if current_car != null else 3.8
	var flat_dist := Vector2(actor_pos.x - target.x, actor_pos.z - target.z).length()
	if flat_dist < reach_r:
		var integ: float = current_car.integrity if current_car != null else 100.0
		var res: Dictionary = state.reach_marker(current_car != null, integ)
		if bool(res.completed):
			audio_mgr.play_mission(true)
			_show_banner("MISSION GESCHAFFT!", Color(1.0, 0.82, 0.16), 3.4)
			mission_waypoints.clear()
			active_gps_route = PackedVector3Array()
		elif bool(res.advanced):
			audio_mgr.play_mission(false)
			gps_accum = 99.0

func _actor_position() -> Vector3:
	if interior_mgr and interior_mgr.active:
		return player.global_position
	return current_car.global_position if current_car != null else player.global_position

func _update_camera(delta: float) -> void:
	var inside: bool = interior_mgr and interior_mgr.active
	var focus := _actor_position() + Vector3(0, (2.2 if (current_car != null and current_car.is_bus) else 1.55) if (current_car != null and not inside) else 1.45, 0)
	var dists := [3.0, 3.8, 4.5] if inside else ([10.2, 13.5, 17.5] if (current_car != null and current_car.is_bus) else ([6.8, 9.2, 12.6] if current_car != null else [4.4, 6.0, 8.2]))
	var heights := [1.3, 1.6, 2.0] if inside else ([4.4, 5.6, 7.2] if (current_car != null and current_car.is_bus) else ([2.8, 3.9, 5.4] if current_car != null else [2.2, 3.0, 4.2]))
	var cam_basis := Basis(Vector3.UP, yaw)
	var target := focus + cam_basis * Vector3(0.0, heights[cam_mode], dists[cam_mode])

	var query := PhysicsRayQueryParameters3D.create(focus, target, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		target = hit.position + (focus - hit.position).normalized() * 0.45

	camera.global_position = camera.global_position.lerp(target, clampf(delta * 9.0, 0.0, 1.0))
	if cam_shake > 0.0:
		cam_shake = maxf(0.0, cam_shake - delta * 2.2)
		camera.global_position += Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * cam_shake * 0.45
	var target_fov := 68.0 + (clampf(absf(current_car.speed) * 0.42, 0.0, 16.0) if (current_car != null and not inside) else 0.0)
	camera.fov = lerpf(camera.fov, target_fov, clampf(delta * 5.0, 0.0, 1.0))
	if camera.global_position.distance_squared_to(focus) > 0.001:
		camera.look_at(focus)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		last_pad = true
	if event is InputEventKey and event.pressed:
		last_pad = false
	if typing_chat:
		if event.is_action_pressed("ob_pause"):
			chat_input.hide()
			typing_chat = false
			get_viewport().set_input_as_handled()
		return
	if dialogue_ui.is_open():
		return
	if event.is_action_pressed("ob_map"):
		if not paused:
			_toggle_world_map()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ob_pause"):
		if world_map.visible:
			world_map.hide()
		elif phone_ui.visible:
			phone_ui.hide()
		else:
			toggle_pause()
		get_viewport().set_input_as_handled()
		return
	if paused or world_map.visible:
		return
	if event.is_action_pressed("ob_multiplayer"):
		_open_phone("online")
		return
	if event.is_action_pressed("ob_chat"):
		chat_panel.show()
		chat_input.show()
		chat_input.grab_focus()
		typing_chat = true
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ob_phone"):
		if phone_ui.visible:
			phone_ui.hide()
		else:
			_open_phone("")
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		yaw -= event.relative.x * 0.0045
	if event.is_action_pressed("ob_interact"):
		interact()
	if event.is_action_pressed("ob_pickpocket"):
		_pickpocket()
	if event.is_action_pressed("ob_weapon"):
		state.message = state.cycle_weapon()
	if event.is_action_pressed("ob_rob"):
		if interior_mgr.active:
			_trigger_building_theft("default")
	if event.is_action_pressed("ob_eat"):
		if state.eat_snack():
			audio_mgr.play_mission(false)
	if event.is_action_pressed("ob_action"):
		arcade_action()
	if event.is_action_pressed("ob_mission"):
		start_selected_mission()
	if event.is_action_pressed("ob_mission_prev"):
		mission_choice = (mission_choice + 1) % State.MISSIONS.size()
		var m: Dictionary = State.MISSIONS[mission_choice]
		state.message = "Ausgewählt (%d/%d): [%s] %s (%d €) – M zum Starten" % [mission_choice + 1, State.MISSIONS.size(), m.category, m.title, m.reward]
	if event.is_action_pressed("ob_lights") and current_car != null:
		current_car.lights_on = not current_car.lights_on
		state.message = "Scheinwerfer %s." % ("AN" if current_car.lights_on else "AUS")
	if event.is_action_pressed("ob_radio") and current_car != null:
		var rname: String = audio_mgr.cycle_radio()
		state.message = "📻 Autoradio: %s (Q zum Wechseln)" % rname
		_show_banner("📻 " + rname, Color(0.32, 0.88, 1.0), 2.0)
	if event.is_action_pressed("ob_siren") and current_car != null:
		if current_car.is_police:
			current_car.siren_on = not current_car.siren_on
			state.message = "Blaulicht & Martinshorn %s." % ("AN" if current_car.siren_on else "AUS")
		else:
			audio_mgr.play_horn(current_car.is_bus)
			traffic_mgr.trigger_panic_near(current_car.global_position, 12.0)
	if event.is_action_pressed("ob_camera"):
		cam_mode = (cam_mode + 1) % 3
	if event.is_action_pressed("ob_weather"):
		weather_mode = (weather_mode + 1) % WEATHER_NAMES.size()
		state.message = "Berliner Wetter: %s (F2)" % WEATHER_NAMES[weather_mode]
	if event.is_action_pressed("ob_gfx"):
		gfx_profile = (gfx_profile + 1) % GFX_NAMES.size()
		_apply_gfx_profile()
		state.message = "Grafik-Profil: %s (F3)" % GFX_NAMES[gfx_profile]
	if event.is_action_pressed("ob_perf"):
		perf_visible = not perf_visible
		perf_lbl.visible = perf_visible
		perf_timer = 1.0
		state.message = "Performance-Anzeige: %s (F8)" % ("AN" if perf_visible else "AUS")
	if event.is_action_pressed("ob_mute"):
		var m := audio_mgr.toggle_mute()
		state.message = "Audio: %s (F4)" % ("STUMM" if m else "AN")
	if event.is_action_pressed("ob_garage"):
		use_garage()
	if event.is_action_pressed("ob_save"):
		save_progress()
	if event.is_action_pressed("ob_load"):
		load_progress()

func _refresh_chat_feed() -> void:
	if chat_feed:
		chat_feed.text = "\n".join(net_mgr.chat_history)
		if net_mgr.is_connected_mp or not net_mgr.chat_history.is_empty():
			chat_panel.show()

func _toggle_world_map() -> void:
	if world_map.visible:
		world_map.hide()
		return
	var tgt := _active_gps_target()
	var pos := interior_mgr.return_pos if interior_mgr.active else _actor_position()
	world_map.show()
	world_map.refresh(world_mgr, pos, yaw, traffic_mgr.cars, police_mgr.patrol_cars, tgt.active, tgt.pos, active_gps_route, net_mgr.get_peer_summaries())

func interact() -> bool:
	if transition_busy:
		return false
	# 1. Inside a building: talk to the clerk, otherwise leave through the door
	if interior_mgr.active:
		var clerk := interior_mgr.clerk_npc
		if is_instance_valid(clerk) and clerk.global_position.distance_to(player.global_position) < 2.8:
			_open_clerk_dialog()
			return true
		audio_mgr.play_door()
		_fade_then(func():
			player.global_position = interior_mgr.exit_building()
			state.message = "Zurück auf den Berliner Straßen."
		)
		return true

	# 2. Driving a vehicle: exit vehicle
	if current_car != null:
		if absf(current_car.speed) > 2.4:
			state.message = "Zum Aussteigen erst abbremsen (C / Leertaste)."
			return false
		var side_off := current_car.vehicle_size.x * 0.5 + 1.25
		var exit_pos := current_car.global_position - current_car.global_transform.basis.x * side_off + Vector3(0, 0.15, 0)
		var q := PhysicsRayQueryParameters3D.create(current_car.global_position + Vector3.UP, exit_pos + Vector3.UP, 1)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			exit_pos = current_car.global_position + current_car.global_transform.basis.x * side_off + Vector3(0, 0.15, 0)
		current_car.trigger_door_anim()
		audio_mgr.play_door()
		current_car.controlled = false
		last_player_car = current_car
		current_car = null
		player.global_position = exit_pos
		player.show()
		player.collision_layer = 4
		player.velocity = Vector3.ZERO
		state.message = "Fahrzeug verlassen."
		return true

	# 3. Talk to a mission contact, or to a passant standing right next to you
	var contact: Dictionary = traffic_mgr.get_nearest_contact(player.global_position, 3.6)
	if not contact.is_empty():
		_open_contact_dialog(contact)
		return true
	var ped := traffic_mgr.get_nearest_pedestrian(player.global_position, 2.4)
	if ped != null:
		_open_passant_dialog(ped)
		return true

	# 4. Enter nearby Berlin Building (Kiez-Späti, Autohaus/Tuning, Altbau Safehouse)!
	var shop: Dictionary = world_mgr.get_nearest_shop(player.global_position, 4.2)
	if not shop.is_empty():
		audio_mgr.play_door()
		var origin := player.global_position
		var sname := String(shop.get("name", "Laden"))
		_fade_then(func():
			player.global_position = interior_mgr.enter_building(shop, origin)
			yaw = 0.0
			state.message = "Betreten: %s" % sname
			_show_banner(sname, Color(0.55, 0.92, 1.0), 2.2)
		)
		return true

	# 5. Enter nearby vehicle (civilian car, U6 SEV Bus, Bau-LKW or Police cruiser!)
	var closest: Car = traffic_mgr.get_nearest_car(player.global_position, 5.4) as Car
	if closest == null:
		for pc in police_mgr.patrol_cars:
			if is_instance_valid(pc) and pc.global_position.distance_to(player.global_position) < 4.8:
				closest = pc as Car
				break
	if closest == null:
		state.message = "Kein Fahrzeug, Gebäude oder Kontakt in Reichweite."
		return false

	current_car = closest
	last_player_car = closest
	closest.controlled = true
	closest.is_ai = false
	closest.lights_on = is_night
	closest.trigger_door_anim()
	audio_mgr.play_door()
	player.hide()
	player.collision_layer = 0
	player.velocity = Vector3.ZERO
	yaw = closest.rotation.y
	if not closest.authorized:
		closest.authorized = true
		state.raise_wanted(2 if closest.is_police else 1)
		traffic_mgr.trigger_panic_near(closest.global_position, 24.0)
		state.message = "%s übernommen – Fahndung ausgelöst!" % closest.display_name
	else:
		state.message = "%s übernommen." % closest.display_name
	return true

func _trigger_building_theft(kind: String = "default") -> void:
	var res: Dictionary = interior_mgr.attempt_theft(sim_time, kind)
	state.message = String(res.msg)
	if bool(res.ok):
		audio_mgr.play_alarm()

func _on_theft_completed(kind: String, loot_cash: int, wanted_add: int, extra_id: String, shop_name: String) -> void:
	state.cash += loot_cash
	state.reputation += 2
	state.robberies_done += 1
	state.raise_wanted(wanted_add)
	match kind:
		"stolen_tv":
			state.inventory.stolen_tvs = int(state.inventory.get("stolen_tvs", 0)) + 1
			audio_mgr.play_cash()
			_show_banner("📺 4K-FERNSEHER GEKLAUT! (+%d★)" % wanted_add, Color(0.26, 0.72, 1.0), 3.2)
			if net_mgr:
				net_mgr.announce_event("hat einen 4K-TV bei %s geklaut! (%d★)" % [shop_name, state.wanted])
		"weapon_heist":
			state.heal_player(0.0, 100.0)
			state.grant_weapon(2)
			audio_mgr.play_cash()
			_show_banner("⚡ WAFFENLADEN-RAUB! TASER + WESTE", Color(1.0, 0.26, 0.20), 3.4)
			if net_mgr:
				net_mgr.announce_event("hat %s ausgeraubt! (%d★)" % [shop_name, state.wanted])
		"car_theft":
			# Dramatic Showroom Getaway: smash out onto the Berlin street INSIDE the stolen car!
			audio_mgr.play_glass_break()
			var street_pos: Vector3 = interior_mgr.exit_building() + Vector3(3.5, 0.18, 3.5)
			var stolen_car := traffic_mgr.spawn_player_vehicle(extra_id, street_pos, yaw) as Car
			stolen_car.authorized = true
			stolen_car.controlled = true
			stolen_car.lights_on = is_night
			stolen_car.speed = 11.5
			current_car = stolen_car
			last_player_car = stolen_car
			player.hide()
			player.collision_layer = 0
			player.global_position = stolen_car.global_position
			cam_shake = 0.65
			_show_banner("🏎 SHOWROOM-AUTO GEKLAUT! (+%d★)" % wanted_add, Color(1.0, 0.56, 0.12), 3.4)
			if net_mgr:
				net_mgr.announce_event("hat einen %s aus %s geklaut! (%d★)" % [stolen_car.display_name, shop_name, state.wanted])
		_:
			if extra_id == "broetchen":
				state.inventory.broetchen = int(state.inventory.get("broetchen", 0)) + 3
			audio_mgr.play_cash()
			_show_banner("KIEZ-ÜBERFALL! +%d €" % loot_cash, Color(1.0, 0.42, 0.16), 3.0)
			if net_mgr:
				net_mgr.announce_event("hat %s überfallen! (+%d € · %d★)" % [shop_name, loot_cash, state.wanted])

func _on_shop_purchase(item_id: String, cost: int) -> void:
	if item_id == "rob_trigger":
		_trigger_building_theft("default")
		return
	if item_id == "steal_coupe" or item_id == "steal_suv":
		_trigger_building_theft(item_id)
		return
	if item_id == "sell_tv":
		var tvs: int = int(state.inventory.get("stolen_tvs", 0))
		if tvs <= 0:
			state.message = "Du hast keinen geklauten 4K-Fernseher dabei! (Geh zu Berlin Elektronik!)"
			return
		var earn := tvs * 550
		state.inventory.stolen_tvs = 0
		state.cash += earn
		state.reputation += tvs * 2
		audio_mgr.play_cash()
		_show_banner("DIEBESGUT VERKAUFT! +%d €" % earn, Color(0.22, 0.94, 0.52), 2.8)
		state.message = "%d geklaute(n) 4K-TV für +%d € verkauft!" % [tvs, earn]
		return
	if not state.spend_cash(cost):
		return
	audio_mgr.play_cash()
	match item_id:
		"buy_broetchen":
			state.heal_player(15.0, 0.0)
			state.inventory.broetchen = int(state.inventory.get("broetchen", 0)) + 2
			state.message = "🥐 Frische Schrippen gekauft (+15 HP & +2 im Proviant · Taste B zum Essen)!"
		"buy_brot":
			state.heal_player(35.0, 0.0)
			state.inventory.brot = int(state.inventory.get("brot", 0)) + 1
			state.message = "🍞 Warmes Kiez-Brot gekauft (+35 HP & +1 Brot im Proviant · Taste B)!"
		"buy_kaffee":
			state.heal_player(45.0, 0.0)
			sprint_boost_timer = 32.0
			state.message = "☕ Pfannkuchen & Kaffee / Energy (+45 HP + 32s Turbo-Sprint)!"
		"buy_scanner":
			state.has_scanner = true
			state.message = "📡 Polizei-Scanner aktiv! Fahndungsstufe sinkt jetzt 40% schneller!"
		"buy_tv":
			state.reputation += 3
			state.message = "📺 4K Smart-TV für deine Altbau-Wohnung geliefert (+3 Ruf)!"
		"buy_bat":
			state.grant_weapon(1)
			state.message = "🏏 Arcade-Baseballschläger ausgerüstet! (Taste F · Y wechselt)"
		"buy_knife":
			state.grant_weapon(3)
			state.message = "🔪 Messer ausgerüstet! Nahkampf auf F (Y wechselt die Waffe)."
		"buy_taser":
			state.grant_weapon(2)
			state.message = "⚡ Arcade-Elektro-Taser ausgerüstet! Taste F betäubt Verfolger bis 18 m!"
		"snack":
			state.heal_player(45.0, 0.0)
			state.message = "🥙 Döner & Mate genossen (+45 HP)."
		"medkit":
			state.heal_player(100.0, 0.0)
			state.message = "🩹 Erste-Hilfe-Set angewendet (100% HP)."
		"armor":
			state.heal_player(0.0, 100.0)
			state.message = "🛡 Kevlar-Schutzweste angelegt (100% Panzerung)!"
		"repair_kit":
			if is_instance_valid(last_player_car):
				last_player_car.integrity = 100.0
				state.message = "🔧 Werkzeug-Set: Letztes Fahrzeug repariert (100%)."
			else:
				state.inventory.repair_kits += 1
				state.message = "🔧 Werkzeug-Set eingepackt."
		"buy_suv":
			_spawn_ordered_outside("grunewald_suv", "Grunewald X5 SUV")
		"buy_coupe":
			_spawn_ordered_outside("pankow_coupe", "Pankow RS Sportcoupé")
		"buy_bus":
			_spawn_ordered_outside("berlin_bus_u6", "U6 SEV Linienbus")
		"tune_turbo":
			if is_instance_valid(last_player_car):
				last_player_car.apply_turbo_upgrade()
				state.message = "🔥 Turbo-Tuning eingebaut (%s: +22%% Topspeed)!" % last_player_car.display_name
			else:
				state.message = "Erst einmal in ein Auto einsteigen, dann tunen!"
				state.cash += cost
		"tune_armor":
			if is_instance_valid(last_player_car):
				last_player_car.apply_armor_upgrade()
				state.message = "🛡 Fahrzeug-Panzerung montiert (%s: 50%% weniger Crash-Schaden)!" % last_player_car.display_name
			else:
				state.message = "Erst einmal in ein Auto einsteigen, dann panzern!"
				state.cash += cost
		"tune_respray":
			state.wanted = 0
			police_mgr.clear_all()
			if is_instance_valid(last_player_car):
				last_player_car.repair_and_repaint(Car.TRAFFIC_PALETTE[randi() % Car.TRAFFIC_PALETTE.size()])
			state.message = "Fahrzeug neu lackiert & Fahndung gelöscht!"

func _spawn_ordered_outside(vid: String, label: String) -> void:
	var spawn_at := interior_mgr.return_pos + Vector3(5.0, 0.15, 4.0)
	last_player_car = traffic_mgr.spawn_player_vehicle(vid, spawn_at) as Car
	state.message = "%s geliefert! Steht draußen vor der Tür bereit." % label

func _on_order_vehicle(vid: String, cost: int) -> void:
	if not state.spend_cash(cost):
		return
	audio_mgr.play_cash()
	var base := interior_mgr.return_pos if interior_mgr.active else _actor_position()
	var spawn_at := base + Vector3(5.5, 0.15, 5.5)
	last_player_car = traffic_mgr.spawn_player_vehicle(vid, spawn_at) as Car
	state.message = "Kiez-Lieferdienst: %s steht direkt neben dir bereit!" % last_player_car.display_name

func _on_safehouse_action(action_id: String) -> void:
	match action_id:
		"rest_save":
			state.heal_player(100.0, 0.0)
			sim_time += 120.0 # +6 in-game hours
			save_progress()
			audio_mgr.play_mission(false)
			state.message = "Ausgeruht (+100% HP), 6 Std. vergangen & Spiel gespeichert!"
		"time_night":
			_set_clock_hour(22.5)
			state.message = "Berliner Nacht eingestellt – schau dir die leuchtenden Fenster & Laternen an!"
		"time_day":
			_set_clock_hour(11.0)
			state.message = "Berliner Tag eingestellt."
		"exit":
			interact()

func use_garage() -> void:
	if current_car == null:
		state.message = "Fahre mit einem Fahrzeug in eine grüne Kiez-Werkstatt (G)."
		return
	var g: Dictionary = world_mgr.get_nearest_garage(current_car.global_position)
	if g.is_empty() or current_car.global_position.distance_to(g.pos) > 14.0:
		state.message = "Keine Kiez-Werkstatt in Reichweite (grüner Marker auf der Minimap)."
		return
	if state.clear_wanted_garage(120):
		audio_mgr.play_cash()
		var new_col: Color = Car.TRAFFIC_PALETTE[randi() % Car.TRAFFIC_PALETTE.size()]
		current_car.repair_and_repaint(new_col)
		police_mgr.clear_all()

func arcade_action() -> void:
	if current_car != null or interior_mgr.active:
		return
	player.trigger_action()
	var fwd := -Basis(Vector3.UP, yaw).z
	if state.weapon_tier == 2:
		# Glowing Arcade Elektro-Taser (18m stun beam on pursuing police & NPCs!)
		audio_mgr.play_taser()
		taser_beam.global_position = player.global_position + Vector3(0, 1.35, 0) + fwd * 8.2
		taser_beam.rotation = Vector3(0, yaw, 0)
		taser_beam.visible = true
		taser_beam_timer = 0.16
		var hits := 0
		for off in police_mgr.officers:
			if is_instance_valid(off):
				var diff := off.global_position - player.global_position
				var d := diff.length()
				if d < 18.0 and d > 0.2 and fwd.dot(diff / d) > 0.72:
					off.knockdown(fwd, 9.0)
					hits += 1
		for npc in traffic_mgr.pedestrians:
			if is_instance_valid(npc):
				var diff := npc.global_position - player.global_position
				var d := diff.length()
				if d < 18.0 and d > 0.2 and fwd.dot(diff / d) > 0.78:
					npc.knockdown(fwd, 8.0)
					hits += 1
		if hits > 0:
			_witnesses_call(player.global_position, "Taser", true)
			state.raise_wanted(1)
			traffic_mgr.trigger_panic_near(player.global_position, 32.0)
			state.message = "⚡ Elektro-Taser Treffer (%d betäubt)! Fahndung %d★" % [hits, state.wanted]
		else:
			state.message = "⚡ Elektro-Taser abgefeuert!"
		return

	if state.weapon_tier == 4:
		_fire_pistol(fwd)
		return
	var reach := 3.4 if state.weapon_tier == 1 else (2.6 if state.weapon_tier == 3 else 2.4)
	var power := 11.0 if state.weapon_tier == 1 else (9.0 if state.weapon_tier == 3 else 6.0)
	for off in police_mgr.officers:
		if is_instance_valid(off) and off.global_position.distance_to(player.global_position) < reach:
			off.knockdown(fwd, power)
			audio_mgr.play_crash(0.35)
			state.raise_wanted(1)
			state.message = "%s-Treffer gegen Streife! Fahndung %d★" % [state.weapon_label(), state.wanted]
			return
	for npc in traffic_mgr.pedestrians:
		if is_instance_valid(npc) and npc.global_position.distance_to(player.global_position) < reach:
			if state.weapon_tier == 1 or state.weapon_tier == 3:
				npc.knockdown(fwd, power)
				audio_mgr.play_crash(0.30)
			_witnesses_call(player.global_position, "Angriff", false)
			state.raise_wanted(1)
			traffic_mgr.trigger_panic_near(player.global_position, 28.0)
			state.message = "Arcade-Konflikt (%s) – Streife alarmiert!" % state.weapon_label()
			return
	state.message = "%s eingesetzt." % state.weapon_label()

func start_selected_mission() -> void:
	_start_mission_by_index(mission_choice)
	mission_choice = (mission_choice + 1) % State.MISSIONS.size()

func _start_mission_by_index(idx: int) -> void:
	if state.mission >= 0:
		state.message = "Aktiver Auftrag läuft bereits – folge der lila GPS-Route auf der Minimap."
		return
	if not state.begin_mission(idx):
		return
	audio_mgr.play_mission(false)
	var m: Dictionary = State.MISSIONS[idx]
	mission_waypoints.clear()
	var pref_tiles: Array = m.get("preferred_tiles", ["tegel"])
	var ref_pos := interior_mgr.return_pos if interior_mgr.active else _actor_position()
	var stages := int(m.get("stages", 2))
	for s in range(stages):
		var tid: String = String(pref_tiles[s % pref_tiles.size()])
		var wp: Vector3 = world_mgr.pick_mission_point(tid, ref_pos, 150.0, 2200.0)
		mission_waypoints.append(wp)
		ref_pos = wp
	gps_accum = 99.0

# ---------------------------------------------------------------------------
# Gespräche, Zeugen und Übergänge
# ---------------------------------------------------------------------------

func _dialog_ctx() -> Dictionary:
	var pos := _actor_position()
	return {
		"wanted": state.wanted,
		"hour": fposmod(sim_time / 20.0 + 9.0, 24.0),
		"district": world_mgr.get_district_name(pos),
		"night": is_night,
	}

func _begin_talk(partner: Node3D) -> void:
	_end_talk()
	talk_partner = partner
	partner.set("talking", true)

func _end_talk() -> void:
	if is_instance_valid(talk_partner):
		talk_partner.set("talking", false)

func _open_passant_dialog(ped: CharacterBody3D) -> void:
	_begin_talk(ped)
	dialogue_ui.show_dialog(DialogueData.passant(traffic_mgr.get_pedestrian_name(ped), _dialog_ctx()))

func _open_contact_dialog(contact: Dictionary) -> void:
	if String(contact.get("kind", "mission")) == "market":
		_open_market_dialog(contact)
		return
	var idx := int(contact.mission_idx)
	var m: Dictionary = State.MISSIONS[idx]
	_begin_talk(contact.npc)
	dialogue_ui.show_dialog(DialogueData.contact({
		"name": contact.name,
		"mission_idx": idx,
		"title": m.get("title", "Auftrag"),
		"briefing": m.get("briefing", ""),
		"reward": int(m.get("reward", 0)),
		"done": state.completed.has(String(m.get("id", ""))),
		"active": state.mission >= 0,
	}))

func _open_clerk_dialog() -> void:
	talk_partner = null
	var shop_name := String(interior_mgr.current_shop.get("name", "Laden"))
	var stype := String(interior_mgr.current_shop.get("type", ""))
	var speaker := "Verkäufer"
	match stype:
		"baeckerei": speaker = "Verkäuferin Frau Krause"
		"spaeti": speaker = "Kassiererin Yasemin"
		"waffenladen": speaker = "Waffenhändler Tobi"
		"elektronik", "autohaus": speaker = "Verkäufer Herr Nowak"
	dialogue_ui.show_dialog(DialogueData.clerk(shop_name, interior_mgr.clerk_scared, speaker))

func _on_dialog_closed() -> void:
	_end_talk()

func _on_dialogue_choice(action: String, arg: Variant) -> void:
	match action:
		"mission":
			_start_mission_by_index(int(arg))
		"open_shop":
			interior_mgr.open_shop_menu()
		"market_buy_pistol":
			if state.owned_weapons.has(4):
				state.message = "Die Pistole hast du schon."
			elif state.spend_cash(int(arg)):
				state.grant_weapon(4)
				state.add_ammo(6)
				state.message = "Pistole gekauft (+6 Schuss). Y wechselt die Waffe, F schießt."
		"market_buy_ammo":
			if state.spend_cash(int(arg)):
				state.add_ammo(15)
				state.message = "15 Schuss Munition gekauft (Munition: %d)." % state.ammo
		"market_sell":
			var have := int(state.inventory.get("market_goods", 0))
			if have > 0:
				state.inventory["market_goods"] = 0
				state.cash += int(arg)
				state.reputation += 1
				state.message = "Schwarzmarkt: %d Ware verkauft, +%d €." % [have, int(arg)]
		"panic":
			if is_instance_valid(talk_partner) and talk_partner is CharacterBody3D:
				traffic_mgr.calm_pedestrian_flee(talk_partner)
				city_voices.say(talk_partner, DialogueData.flee_line(), 2.5)
		_:
			pass

func _update_interaction_prompt() -> void:
	var text := ""
	if not dialogue_ui.is_open() and current_car == null and not world_map.visible and not paused:
		if interior_mgr.active:
			var clerk := interior_mgr.clerk_npc
			if is_instance_valid(clerk) and clerk.global_position.distance_to(player.global_position) < 2.8:
				text = "[E] Mit dem Verkäufer reden"
			else:
				text = "[E] Zum Ausgang"
		else:
			var contact: Dictionary = traffic_mgr.get_nearest_contact(player.global_position, 3.6)
			if not contact.is_empty():
				text = "[E] Mit %s reden" % String(contact.name)
			else:
				var ped := traffic_mgr.get_nearest_pedestrian(player.global_position, 2.4)
				if ped != null:
					text = "[E] Mit %s reden  ·  [O] Taschendiebstahl" % traffic_mgr.get_pedestrian_name(ped)
	dialogue_ui.set_prompt(text)

func _witnesses_call(origin: Vector3, reason: String, announce: bool) -> void:
	## Passanten in Sichtweite rufen die 110. Einmal pro 20 Sekunden.
	if sim_time - last_witness_time < 20.0:
		return
	var seen := false
	for ped in traffic_mgr.pedestrians:
		if is_instance_valid(ped) and not ped.knocked_down and ped.global_position.distance_to(origin) < 24.0:
			seen = true
			break
	if not seen:
		return
	last_witness_time = sim_time
	city_voices.say_nearest(origin, DialogueData.witness_line(), 24.0)
	if state.wanted == 0:
		state.raise_wanted(1)
		if announce:
			state.message = "Zeuge (%s) ruft die 110 – Fahndung 1★" % reason
	elif announce:
		state.message = "Zeuge (%s) ruft die 110!" % reason

func _make_transition_fade() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	fade_rect = ColorRect.new()
	fade_rect.color = Color(0, 0, 0, 1)
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_rect.modulate.a = 0.0
	fade_rect.visible = false
	layer.add_child(fade_rect)

func _fade_then(action: Callable) -> void:
	## Tür-Überblendung: schwarz werden, Aktion (Teleport) ausführen, wieder hell.
	transition_busy = true
	fade_rect.visible = true
	var tw := create_tween()
	tw.tween_property(fade_rect, "modulate:a", 1.0, 0.16)
	tw.tween_callback(action)
	tw.tween_property(fade_rect, "modulate:a", 0.0, 0.24)
	tw.tween_callback(func():
		fade_rect.visible = false
		transition_busy = false
	)

# ---------------------------------------------------------------------------
# Telefon, Taxi, Taschendiebstahl, Schwarzmarkt
# ---------------------------------------------------------------------------

func _fire_pistol(fwd: Vector3) -> void:
	## Pistole: Sofortschuss per Raycast bis 60 m. Schüsse machen sofort Fahndung.
	if state.ammo <= 0:
		state.message = "Keine Munition! Munition gibt's auf dem Schwarzmarkt."
		return
	state.ammo -= 1
	audio_mgr.play_crash(0.55)
	var origin := player.global_position + Vector3(0, 1.4, 0)
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * 60.0)
	q.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	state.raise_wanted(2)
	traffic_mgr.trigger_panic_near(player.global_position, 40.0)
	_witnesses_call(player.global_position, "Schüsse", true)
	if hit.is_empty():
		state.message = "Schuss in die Nacht. Munition: %d" % state.ammo
		return
	var col = hit.collider
	if col is CharacterBody3D and col != player and col.has_method("knockdown"):
		col.knockdown(fwd, 12.0)
		state.message = "Treffer! Munition: %d · Fahndung %d★" % [state.ammo, state.wanted]
	else:
		state.message = "Schuss gegen %s. Munition: %d" % ["eine Wand" if not col is Car else "ein Auto", state.ammo]

func _open_phone(tab: String) -> void:
	var names: Array = []
	var callable: Array = []
	for c in traffic_mgr.contacts:
		names.append(String(c.name))
		callable.append(String(c.get("kind", "mission")) != "market")
	phone_ui.contact_names = names
	phone_ui.contact_callable = callable
	phone_ui.open_phone(state, net_mgr, tab)

func _on_phone_call(kind: String, arg: int) -> void:
	if kind == "taxi":
		_order_taxi()
	elif kind == "contact" and arg >= 0 and arg < traffic_mgr.contacts.size():
		_open_contact_dialog(traffic_mgr.contacts[arg])

func _order_taxi() -> void:
	if current_car != null or interior_mgr.active:
		state.message = "Ein Taxi kannst du nur zu Fuß rufen."
		return
	if not state.spend_cash(40):
		state.message = "Zu wenig Geld für ein Taxi (40 €)."
		return
	var fwd := -Basis(Vector3.UP, yaw).z
	traffic_mgr.spawn_player_vehicle("havel_taxi", _actor_position() + fwd * 9.0, yaw)
	state.message = "Taxi ist unterwegs – steig mit E ein."

func _pickpocket() -> void:
	## Taschendiebstahl an einem Passanten in Reichweite. Erfolg: Bargeld, manchmal Diebesgut.
	if current_car != null or interior_mgr.active or dialogue_ui.is_open():
		return
	var ped := traffic_mgr.get_nearest_pedestrian(player.global_position, 1.9)
	if ped == null:
		state.message = "Kein Passant in Reichweite für Taschendiebstahl."
		return
	var key := ped.get_instance_id()
	if float(pickpocket_cd.get(key, -99.0)) > sim_time:
		state.message = "Der Passant hat dich im Blick. Warte kurz."
		return
	pickpocket_cd[key] = sim_time + 25.0
	player.trigger_action()
	if randf() < 0.62:
		var loot := randi_range(12, 95)
		state.cash += loot
		var extra := ""
		if randf() < 0.45:
			state.inventory["market_goods"] = int(state.inventory.get("market_goods", 0)) + 1
			extra = " + 1 Diebesgut (Schwarzmarkt am Leopoldplatz)"
		state.message = "Taschendiebstahl gelungen: +%d €%s. Niemand hat's bemerkt." % [loot, extra]
	else:
		city_voices.say(ped, "Hey! Finger weg von meiner Tasche!", 3.0)
		traffic_mgr.calm_pedestrian_flee(ped)
		_witnesses_call(ped.global_position, "Taschendiebstahl", true)
		if state.message == "":
			state.message = "Entdeckt! Der Passant schreit und flieht."

func _open_market_dialog(contact: Dictionary) -> void:
	_begin_talk(contact.npc)
	market_price = randi_range(120, 220)
	# Gesprächskonsequenzen: Ruf verändert Preise. Stammkunden kriegen mehr, Verdächtige weniger.
	var rep := state.reputation
	var factor := 1.0
	var pistol_price := 1100
	var note := ""
	if rep >= 50:
		factor = 1.15
		pistol_price = 950
		note = "Du bist hier Stammkundschaft, dafür gibt's Rabatt."
	elif state.wanted >= 3:
		factor = 0.85
		pistol_price = 1300
		note = "Du bist heiß, die Polizei sucht dich. Ich zahl weniger und die Knarre kostet mehr."
	market_price = int(round(market_price * factor))
	dialogue_ui.show_dialog(DialogueData.market({
		"have": int(state.inventory.get("market_goods", 0)),
		"price": market_price,
		"cash": state.cash,
		"has_pistol": state.owned_weapons.has(4),
		"pistol_price": pistol_price,
		"note": note,
	}))

func _trigger_hospital_respawn() -> void:
	if interior_mgr.active:
		interior_mgr.exit_building()
	state.hospital_respawn()
	_show_banner("VIRCHOW-KLINIKUM · ENTLASSEN", Color(0.95, 0.30, 0.25), 3.4)
	if current_car != null:
		current_car.controlled = false
		current_car.speed = 0.0
		current_car = null
	player.show()
	player.collision_layer = 4
	player.global_position = world_mgr.hospital_pos
	player.velocity = Vector3.ZERO
	police_mgr.clear_all()
	world_mgr.update_streaming(player.global_position, true)

func _reset_actor() -> void:
	if interior_mgr.active:
		interior_mgr.exit_building()
	if current_car != null:
		current_car.controlled = false
		current_car.speed = 0.0
		current_car = null
	player.show()
	player.collision_layer = 4
	player.global_position = world_mgr.spawn_pos
	player.velocity = Vector3.ZERO
	police_mgr.clear_all()

func toggle_pause() -> void:
	paused = not paused
	menu.visible = paused
	if paused:
		var m: Dictionary = State.MISSIONS[mission_choice]
		mission_card.text = "Nächster Auftrag: [%s] %s (%d €)\nAbgeschlossen: %d / %d Missionen · %d Berlin-Kacheln aktiv" % [
			m.category, m.title, m.reward, state.completed.size(), State.MISSIONS.size(), world_mgr.loaded_nodes.size()
		]
		(menu.get_child(0).get_child(2) as Button).grab_focus()

func save_progress() -> bool:
	## Sicher speichern: erst temporär schreiben, dann umbenennen. Die alte Version bleibt als .bak erhalten.
	var tmp := SAVE + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		state.message = "Speichern fehlgeschlagen."
		return false
	f.store_string(JSON.stringify(state.snapshot()))
	f.close()
	var dir := DirAccess.open("user://")
	if dir == null:
		state.message = "Speichern fehlgeschlagen (Ordner nicht erreichbar)."
		return false
	if dir.file_exists(SAVE.get_file()):
		if dir.file_exists(SAVE.get_file() + ".bak"):
			dir.remove(SAVE.get_file() + ".bak")
		dir.rename(SAVE.get_file(), SAVE.get_file() + ".bak")
	if dir.rename(tmp.get_file(), SAVE.get_file()) != OK:
		state.message = "Speichern fehlgeschlagen."
		return false
	state.message = "Spielstand gespeichert (%d € · %d/%d Missionen)." % [state.cash, state.completed.size(), State.MISSIONS.size()]
	return true

func _read_save_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return state.restore(data)

func load_progress() -> bool:
	## Lädt den Spielstand. Ist die Hauptdatei beschädigt, wird die Sicherung (.bak) genutzt.
	if not FileAccess.file_exists(SAVE) and not FileAccess.file_exists(SAVE + ".bak"):
		state.message = "Kein Spielstand vorhanden."
		return false
	if not _read_save_file(SAVE):
		if not _read_save_file(SAVE + ".bak"):
			state.message = "Spielstand ist beschädigt und auch die Sicherung ist unbrauchbar."
			return false
		state.message = "Hauptspielstand beschädigt – Sicherung geladen."
	_reset_actor()
	return true

func _show_banner(text: String, col: Color = Color(0.98, 0.84, 0.20), dur: float = 2.6) -> void:
	if banner_lbl == null:
		return
	banner_lbl.text = text
	banner_lbl.add_theme_color_override("font_color", col)
	banner_lbl.modulate.a = 1.0
	banner_lbl.show()
	banner_timer = dur

func _update_hud() -> void:
	var inside: bool = interior_mgr.active
	var actor_pos := interior_mgr.return_pos if inside else _actor_position()
	var district: String = String(interior_mgr.current_shop.get("name", "Innenraum")) if inside else world_mgr.get_district_name(actor_pos)
	if not inside and district != last_district_banner and not last_district_banner.is_empty():
		_show_banner(district.to_upper(), Color(0.88, 0.94, 1.0), 2.4)
	if not inside:
		last_district_banner = district
	var stars := "★".repeat(state.wanted) + "☆".repeat(5 - state.wanted)
	var clock_hr := int(fmod(sim_time / 20.0 + 9.0, 24.0))
	var clock_min := int(fmod(sim_time * 3.0, 60.0))
	var fps := Engine.get_frames_per_second()

	var online_str := (" · 🟢 Online (%d)" % (net_mgr.peers.size() + 1)) if (net_mgr and net_mgr.is_connected_mp) else ""
	var tv_str := (" | 📺 %d TVs" % int(state.inventory.get("stolen_tvs", 0))) if int(state.inventory.get("stolen_tvs", 0)) > 0 else ""
	var food_cnt := int(state.inventory.get("broetchen", 0)) + int(state.inventory.get("brot", 0))
	hud_left.text = "OPENBERLIN3D 1.0 RC1 · %s · %d FPS (%s)%s\nGeld: %d € | Ruf: %d | HP: %d | Weste: %d | %02d:%02d\nFahndung: %s | Ausrüstung: %s | 🥐 %d%s\nWetter: %s | %d Kacheln · %d Läden · © OSM (ODbL)" % [
		district, fps, GFX_NAMES[gfx_profile], online_str, state.cash, state.reputation, int(state.health), int(state.armor), clock_hr, clock_min,
		stars, state.weapon_label(), food_cnt, tv_str, WEATHER_NAMES[weather_mode], world_mgr.real_tiles_count, world_mgr.shops.size()
	]

	var veh_line := "Im Gebäude (E: Verlassen · R: Klauen/Überfallen)" if inside else "Zu Fuß (E: Auto/Laden · B: Brötchen essen · F: %s)" % state.weapon_label()
	if current_car != null and not inside:
		var tune_tag := (" [TURBO]" if current_car.turbo_tuned else "") + (" [PANZER]" if current_car.armor_plated else "")
		veh_line = "%s%s · %d km/h · Zustand %d%% · Nitro %d%%" % [current_car.display_name, tune_tag, int(absf(current_car.speed) * 3.6), int(current_car.integrity), int(current_car.nitro_charge)]

	var m_line := "Kein Auftrag · M: Start · P: Smartphone (%d/%d)" % [state.completed.size(), State.MISSIONS.size()]
	if state.mission >= 0:
		var m: Dictionary = state.current_mission()
		var dist_m := int(actor_pos.distance_to(_current_waypoint()))
		var t_str := (" · ⏱ %ds" % int(ceilf(state.mission_timer))) if float(m.get("time_limit", 0.0)) > 0.0 else ""
		m_line = "[%s] %s\nEtappe %d/%d · Ziel: %d m%s" % [m.category, m.title, state.mission_stage, int(m.stages), dist_m, t_str]
	elif has_custom_waypoint:
		m_line = "GPS-Wegpunkt: %d m (%s)" % [int(actor_pos.distance_to(custom_waypoint)), world_mgr.get_district_name(custom_waypoint)]

	hud_right.text = "%s\n%s" % [veh_line, m_line]

	# Contextual proximity prompt (e.g. near Späti, Autohaus, Contact or U6 Bus!)
	var context_hint := ""
	if not inside and current_car == null:
		var near_shop: Dictionary = world_mgr.get_nearest_shop(player.global_position, 4.2)
		if not near_shop.is_empty():
			context_hint = "▶ [E] Betreten: %s" % near_shop.name
		else:
			var near_c: Dictionary = traffic_mgr.get_nearest_contact(player.global_position, 3.6)
			if not near_c.is_empty():
				context_hint = "▶ [E] Sprechen mit %s (Auftrag)" % near_c.name

	var help := "WASD: Fahren/Laufen · E: Auto/Gebäude · F6: Multiplayer · T: Chat · Tab: Karte · P: Handy · F2: Wetter · F3: Grafik"
	if not context_hint.is_empty():
		prompt_lbl.text = context_hint + "\n" + help
	else:
		prompt_lbl.text = state.message + "\n" + help
