extends PanelContainer
## GTA VI-inspired Kiez-Smartphone UI (Key: P / Online Lobby: F6) for OpenBerlin3D 0.3.
## Apps: Online / Multiplayer (Host, Join IP, Friend GPS & Teleport), Missions (16 jobs),
## Autohaus-Lieferdienst, Wetter & Grafik, Audio & Stats.

const State = preload("res://scripts/gameplay/game_state.gd")

var header_lbl: Label
var content_box: VBoxContainer
var current_tab := "missions"
var contact_names: Array = [] # Namen der Kontakte, gesetzt von gameplay.gd
var contact_callable: Array = [] # true = per Telefon erreichbar
var state_ref: RefCounted
var net_ref: Node3D

var saved_name := "Berliner"
var saved_ip := "127.0.0.1"
var saved_port := "24565"

signal start_mission_requested(idx: int)
signal call_requested(kind: String, arg: int)
signal order_vehicle_requested(vid: String, cost: int)
signal weather_set_requested(idx: int)
signal time_set_requested(hour_val: float)
signal gfx_set_requested(idx: int)
signal open_map_requested()
signal mute_toggled()
signal save_requested()
signal mp_host_requested(pname: String, port: int)
signal mp_join_requested(ip: String, pname: String, port: int)
signal mp_disconnect_requested()
signal mp_gps_friend_requested(peer_id: int)
signal mp_tp_friend_requested(peer_id: int)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	offset_left = -384
	offset_right = -16
	offset_top = -560
	offset_bottom = -112
	hide()

	var root_v := VBoxContainer.new()
	add_child(root_v)

	header_lbl = Label.new()
	header_lbl.text = "📱 KIEZ-PHONE · BERLIN 5G"
	header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_lbl.add_theme_font_size_override("font_size", 17)
	root_v.add_child(header_lbl)

	var tabs := HBoxContainer.new()
	root_v.add_child(tabs)
	for pair in [["online", "Online"], ["missions", "Aufträge"], ["contacts", "Anrufe"], ["cars", "Autos"], ["world", "Wetter"]]:
		var tb := Button.new()
		tb.text = pair[1]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tab_id: String = pair[0]
		tb.pressed.connect(func():
			current_tab = tab_id
			rebuild()
		)
		tabs.add_child(tb)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(348, 345)
	root_v.add_child(scroll)

	content_box = VBoxContainer.new()
	content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content_box)

	var foot := HBoxContainer.new()
	root_v.add_child(foot)
	var b_map := Button.new()
	b_map.text = "Karte [Tab]"
	b_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_map.pressed.connect(func(): emit_signal("open_map_requested"))
	foot.add_child(b_map)

	var b_save := Button.new()
	b_save.text = "Speichern"
	b_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_save.pressed.connect(func(): emit_signal("save_requested"))
	foot.add_child(b_save)

	var b_close := Button.new()
	b_close.text = "Zu [P]"
	b_close.pressed.connect(func(): hide())
	foot.add_child(b_close)

func open_phone(st: RefCounted, net: Node3D = null, tab: String = "") -> void:
	state_ref = st
	if net != null:
		net_ref = net
	if not tab.is_empty():
		current_tab = tab
	show()
	rebuild()

func rebuild() -> void:
	for c in content_box.get_children():
		c.queue_free()
	if state_ref == null:
		return
	var online_tag := ""
	if net_ref != null and net_ref.is_connected_mp:
		online_tag = " · 🟢 %d Online" % (net_ref.peers.size() + 1)
	header_lbl.text = "📱 KIEZ-PHONE · %d €%s" % [state_ref.cash, online_tag]

	if current_tab == "online":
		_build_online_tab()
	elif current_tab == "missions":
		for i in range(State.MISSIONS.size()):
			var m: Dictionary = State.MISSIONS[i]
			var done: bool = state_ref.completed.has(m.id)
			var btn := Button.new()
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.text = "%s [%s] %s (%d €)" % ["✓" if done else "•", m.category, m.title, m.reward]
			var idx := i
			btn.pressed.connect(func():
				emit_signal("start_mission_requested", idx)
				hide()
			)
			content_box.add_child(btn)
	elif current_tab == "contacts":
		var hint := Label.new()
		hint.text = "Kontakte per Anruf erreichbar. Wer nur am Ort ist, geht nicht ans Telefon."
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content_box.add_child(hint)
		var taxi := Button.new()
		taxi.text = "🚕 Taxi rufen (40 €)"
		taxi.alignment = HORIZONTAL_ALIGNMENT_LEFT
		taxi.pressed.connect(func():
			emit_signal("call_requested", "taxi", 0)
			hide()
		)
		content_box.add_child(taxi)
		for i in range(contact_names.size()):
			var cb := Button.new()
			cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			var reachable: bool = contact_callable[i] if i < contact_callable.size() else true
			cb.text = ("📞 %s" % contact_names[i]) if reachable else ("✗ %s (nur vor Ort)" % contact_names[i])
			cb.disabled = not reachable
			var cidx := i
			cb.pressed.connect(func():
				emit_signal("call_requested", "contact", cidx)
				hide()
			)
			content_box.add_child(cb)
	elif current_tab == "cars":
		var info := Label.new()
		info.text = "Lieferdienst direkt an deine Straße:"
		content_box.add_child(info)
		var offers := [
			{"id": "spree_compact", "name": "Spree 3 Kompakt", "cost": 250},
			{"id": "havel_taxi", "name": "Berliner Taxi", "cost": 350},
			{"id": "grunewald_suv", "name": "Grunewald X5 SUV", "cost": 650},
			{"id": "pankow_coupe", "name": "Pankow RS Sportcoupé", "cost": 950},
			{"id": "bau_kipper", "name": "Berliner Bau-LKW", "cost": 450},
			{"id": "berlin_bus_u6", "name": "U6 SEV Doppeldecker-Bus", "cost": 500},
		]
		for o in offers:
			var b := Button.new()
			b.text = "%s — %d €" % [o.name, o.cost]
			var vid: String = o.id
			var cost: int = o.cost
			b.pressed.connect(func():
				emit_signal("order_vehicle_requested", vid, cost)
				hide()
			)
			content_box.add_child(b)
	else:
		var w_lbl := Label.new()
		w_lbl.text = "Berliner Wetter (F2):"
		content_box.add_child(w_lbl)
		var weathers := ["Klarer Berlin-Tag", "GTA-IV Bewölkt", "Berliner Regen (Nasser Asphalt)", "Abend-Nebel"]
		for wi in range(weathers.size()):
			var wb := Button.new()
			wb.text = weathers[wi]
			var widx := wi
			wb.pressed.connect(func(): emit_signal("weather_set_requested", widx))
			content_box.add_child(wb)

		var t_lbl := Label.new()
		t_lbl.text = "Tageszeit:"
		content_box.add_child(t_lbl)
		for pair in [[10.0, "Morgen / Mittag"], [18.5, "Goldener Sonnenuntergang"], [22.5, "Berliner Nacht (Leuchtende Fenster)"]]:
			var tb := Button.new()
			tb.text = pair[1]
			var hval: float = pair[0]
			tb.pressed.connect(func(): emit_signal("time_set_requested", hval))
			content_box.add_child(tb)

		var g_lbl := Label.new()
		g_lbl.text = "Grafik-Profil (F3):"
		content_box.add_child(g_lbl)
		for gi in range(4):
			var gnames := ["0: Laptop-Schnell", "1: Mittel (Schatten)", "2: GTA-IV Hoch (Glow + Schatten)", "3: GTA-Ultra (SSAO + Max Sicht)"]
			var gb := Button.new()
			gb.text = gnames[gi]
			var gidx := gi
			gb.pressed.connect(func(): emit_signal("gfx_set_requested", gidx))
			content_box.add_child(gb)

		var mb := Button.new()
		mb.text = "🔊 Ton Ein / Aus (F4)"
		mb.pressed.connect(func(): emit_signal("mute_toggled"))
		content_box.add_child(mb)

func _build_online_tab() -> void:
	var lan_ip: String = net_ref.get_local_lan_ips() if net_ref != null else "127.0.0.1"
	var st_lbl := Label.new()
	st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if net_ref != null and net_ref.is_connected_mp:
		var mode_s := "HOST-SERVER" if net_ref.is_host else "VERBUNDEN (GAST)"
		st_lbl.text = "🟢 ONLINE (%s) · Port %d\nDeine LAN-IP: %s\nChat: Taste [T] zum Schreiben!" % [mode_s, net_ref.current_port, lan_ip]
	else:
		st_lbl.text = "⚫ OFFLINE · Triff deinen Freund in Berlin!\nDeine LAN-IP: %s\n(Internet: Port 24565 UDP oder Tailscale/ZeroTier)" % lan_ip
	content_box.add_child(st_lbl)

	var name_row := HBoxContainer.new()
	content_box.add_child(name_row)
	var nl := Label.new()
	nl.text = "Name:"
	nl.custom_minimum_size = Vector2(58, 0)
	name_row.add_child(nl)
	var name_in := LineEdit.new()
	name_in.text = saved_name
	name_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_in.text_changed.connect(func(v: String): saved_name = v)
	name_row.add_child(name_in)

	var ip_row := HBoxContainer.new()
	content_box.add_child(ip_row)
	var il := Label.new()
	il.text = "IP:"
	il.custom_minimum_size = Vector2(58, 0)
	ip_row.add_child(il)
	var ip_in := LineEdit.new()
	ip_in.text = saved_ip
	ip_in.placeholder_text = "z.B. 192.168.178.20"
	ip_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_in.text_changed.connect(func(v: String): saved_ip = v)
	ip_row.add_child(ip_in)

	var port_in := LineEdit.new()
	port_in.text = saved_port
	port_in.custom_minimum_size = Vector2(68, 0)
	port_in.text_changed.connect(func(v: String): saved_port = v)
	ip_row.add_child(port_in)

	var btn_host := Button.new()
	btn_host.text = "🌐 Berlin-Server hosten (Freund einladen)"
	btn_host.pressed.connect(func():
		var pnum := int(saved_port) if saved_port.is_valid_int() else 24565
		emit_signal("mp_host_requested", saved_name, pnum)
		rebuild()
	)
	content_box.add_child(btn_host)

	var btn_join := Button.new()
	btn_join.text = "🤝 Mit Freund verbinden (IP oben)"
	btn_join.pressed.connect(func():
		var pnum := int(saved_port) if saved_port.is_valid_int() else 24565
		emit_signal("mp_join_requested", saved_ip, saved_name, pnum)
		rebuild()
	)
	content_box.add_child(btn_join)

	if net_ref != null and net_ref.is_connected_mp:
		var btn_disc := Button.new()
		btn_disc.text = "✖ Verbindung trennen"
		btn_disc.pressed.connect(func():
			emit_signal("mp_disconnect_requested")
			rebuild()
		)
		content_box.add_child(btn_disc)

		var flbl := Label.new()
		var summaries: Array[Dictionary] = net_ref.get_peer_summaries()
		flbl.text = "Freunde in Berlin (%d):" % summaries.size()
		content_box.add_child(flbl)
		if summaries.is_empty():
			var empty_l := Label.new()
			empty_l.text = "Warte auf deinen Freund (IP: %s:%d)..." % [lan_ip, net_ref.current_port]
			empty_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content_box.add_child(empty_l)
		else:
			for fr in summaries:
				var frow := HBoxContainer.new()
				content_box.add_child(frow)
				var info_l := Label.new()
				info_l.text = "🟢 %s (%s)" % [String(fr.name), String(fr.district).left(14)]
				info_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				frow.add_child(info_l)

				var pid: int = int(fr.id)
				var b_gps := Button.new()
				b_gps.text = "GPS"
				b_gps.pressed.connect(func():
					emit_signal("mp_gps_friend_requested", pid)
					hide()
				)
				frow.add_child(b_gps)

				var b_tp := Button.new()
				b_tp.text = "Porten"
				b_tp.pressed.connect(func():
					emit_signal("mp_tp_friend_requested", pid)
					hide()
				)
				frow.add_child(b_tp)
