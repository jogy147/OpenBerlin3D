extends Node3D
## OpenBerlin3D 0.3 Online / LAN Multiplayer Manager ("Berlin Kiez-Treff").
## Built on Godot 4 ENetMultiplayerPeer (UDP 24565, up to 16 players).
## Features:
## - Host or Join via LAN IP, VPN (Tailscale/ZeroTier) or Internet (UDP 24565)
## - Real-time 20 Hz sync of remote players on foot AND driving any of the 9 Berlin vehicles (incl. U6 SEV Bus!)
## - Floating 3D Nameplates (Label3D), smooth interpolation, live In-Game Chat, Time/Weather host sync
## - Friend GPS & Teleport-to-Friend support for instant Berlin meetups!

const PersonScript = preload("res://scripts/gameplay/person.gd")
const CarScript = preload("res://scripts/gameplay/car.gd")

const DEFAULT_PORT := 24565
const MAX_PLAYERS := 16
const SYNC_INTERVAL := 0.05 # 20 Hz smooth network updates

var is_connected_mp := false
var is_host := false
var local_name := "Berliner"
var current_port := DEFAULT_PORT
var peers: Dictionary = {} # peer_id:int -> {name, pos, target_pos, yaw, target_yaw, in_car, vehicle_id, car_color, speed, steer, lights, siren, walk_spd, wanted, district, inside, person_node, car_node, label_node, current_veh_id}
var chat_history: Array[String] = []
var sync_accum := 0.0
var env_sync_accum := 0.0

signal status_changed(text: String)
signal chat_received(line: String)
signal peer_list_changed()
signal env_synced(sim_time: float, weather_mode: int)

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func get_local_lan_ips() -> String:
	var ips: Array[String] = []
	for addr in IP.get_local_addresses():
		if ":" in addr or addr.begins_with("127.") or addr.begins_with("169.254."):
			continue
		if not ips.has(addr):
			ips.append(addr)
	return ", ".join(ips) if not ips.is_empty() else "127.0.0.1"

func host_server(player_name: String, port: int = DEFAULT_PORT) -> bool:
	disconnect_mp()
	local_name = player_name.strip_edges()
	if local_name.is_empty():
		local_name = "Host-Berlin"
	current_port = clampi(port, 1024, 65535)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(current_port, MAX_PLAYERS)
	if err != OK:
		emit_signal("status_changed", "Server-Start fehlgeschlagen (Port %d belegt? Fehler %s)" % [current_port, error_string(err)])
		return false
	multiplayer.multiplayer_peer = peer
	is_connected_mp = true
	is_host = true
	var msg := "✓ Server gestartet! Port %d · Deine LAN-IP: %s" % [current_port, get_local_lan_ips()]
	_push_chat("[SYSTEM] " + msg)
	emit_signal("status_changed", msg)
	emit_signal("peer_list_changed")
	return true

func join_server(ip_addr: String, player_name: String, port: int = DEFAULT_PORT) -> bool:
	disconnect_mp()
	local_name = player_name.strip_edges()
	if local_name.is_empty():
		local_name = "Gast-Berlin"
	var clean_ip := ip_addr.strip_edges()
	if clean_ip.is_empty():
		clean_ip = "127.0.0.1"
	current_port = clampi(port, 1024, 65535)
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(clean_ip, current_port)
	if err != OK:
		emit_signal("status_changed", "Verbindung zu %s:%d fehlgeschlagen (%s)" % [clean_ip, current_port, error_string(err)])
		return false
	multiplayer.multiplayer_peer = peer
	is_host = false
	emit_signal("status_changed", "Verbinde mit %s:%d ..." % [clean_ip, current_port])
	return true

func disconnect_mp() -> void:
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = null
	for pid in peers.keys():
		_free_peer_nodes(peers[pid])
	peers.clear()
	var was_connected := is_connected_mp
	is_connected_mp = false
	is_host = false
	if was_connected:
		_push_chat("[SYSTEM] Multiplayer getrennt (Offline-Modus).")
		emit_signal("status_changed", "Offline-Modus (Einzelspieler).")
		emit_signal("peer_list_changed")

func send_chat(text: String) -> void:
	var clean := text.strip_edges()
	if clean.is_empty():
		return
	var line := "%s: %s" % [local_name, clean]
	_push_chat(line)
	if is_connected_mp:
		rpc("_rpc_chat", line)

func announce_event(text: String) -> void:
	if not is_connected_mp:
		return
	var line := "★ %s %s" % [local_name, text]
	_push_chat(line)
	rpc("_rpc_chat", line)

func update_network(
	delta: float,
	pos: Vector3,
	yaw: float,
	in_car: bool,
	vehicle_id: String,
	car_color: Color,
	car_speed: float,
	steer: float,
	lights_on: bool,
	siren_on: bool,
	walk_spd: float,
	wanted: int,
	district: String,
	inside: bool,
	sim_time: float,
	weather_mode: int
) -> void:
	# Smoothly interpolate & animate all connected remote friends
	for pid in peers.keys():
		_update_remote_avatar(peers[pid], delta)

	if not is_connected_mp:
		return

	sync_accum += delta
	if sync_accum >= SYNC_INTERVAL:
		sync_accum = 0.0
		if not peers.is_empty():
			rpc("_rpc_state", pos, yaw, in_car, vehicle_id, car_color, car_speed, steer, lights_on, siren_on, walk_spd, wanted, district, inside)

	if is_host and not peers.is_empty():
		env_sync_accum += delta
		if env_sync_accum >= 2.5:
			env_sync_accum = 0.0
			rpc("_rpc_sync_env", sim_time, weather_mode)

func get_peer_summaries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pid in peers.keys():
		var p: Dictionary = peers[pid]
		out.append({
			"id": pid,
			"name": String(p.name),
			"pos": p.pos as Vector3,
			"district": String(p.district),
			"in_car": bool(p.in_car),
			"vehicle_id": String(p.vehicle_id),
			"wanted": int(p.wanted),
		})
	return out

func get_peer_position(peer_id: int) -> Variant:
	if peers.has(peer_id):
		return peers[peer_id].pos
	return null

func _on_peer_connected(peer_id: int) -> void:
	_create_peer_entry(peer_id, "Spieler #%d" % peer_id)
	# Introduce ourselves directly to the new peer
	rpc_id(peer_id, "_rpc_hello", local_name)
	emit_signal("peer_list_changed")

func _on_peer_disconnected(peer_id: int) -> void:
	if peers.has(peer_id):
		var pname: String = String(peers[peer_id].name)
		_free_peer_nodes(peers[peer_id])
		peers.erase(peer_id)
		_push_chat("[SYSTEM] %s hat Berlin verlassen." % pname)
		emit_signal("status_changed", "%s getrennt (%d Freunde online)." % [pname, peers.size()])
		emit_signal("peer_list_changed")

func _on_connected_to_server() -> void:
	is_connected_mp = true
	var msg := "✓ Verbunden mit Berlin-Server! Willkommen, %s." % local_name
	_push_chat("[SYSTEM] " + msg)
	emit_signal("status_changed", msg)
	rpc("_rpc_hello", local_name)
	emit_signal("peer_list_changed")

func _on_connection_failed() -> void:
	disconnect_mp()
	emit_signal("status_changed", "Verbindung fehlgeschlagen! Prüfe IP & Port (UDP %d)." % current_port)

func _on_server_disconnected() -> void:
	disconnect_mp()
	emit_signal("status_changed", "Verbindung zum Host-Server verloren.")

@rpc("any_peer", "reliable")
func _rpc_hello(pname: String) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not peers.has(sender):
		_create_peer_entry(sender, pname)
	else:
		peers[sender].name = pname
	_push_chat("[SYSTEM] ✓ %s ist jetzt in Berlin online!" % pname)
	emit_signal("status_changed", "%s ist beigetreten (%d online)." % [pname, peers.size()])
	emit_signal("peer_list_changed")

@rpc("any_peer", "reliable")
func _rpc_chat(line: String) -> void:
	_push_chat(line)

@rpc("any_peer", "unreliable_ordered")
func _rpc_state(
	pos: Vector3, yaw: float, in_car: bool, vehicle_id: String, car_color: Color,
	car_speed: float, steer: float, lights_on: bool, siren_on: bool,
	walk_spd: float, wanted: int, district: String, inside: bool
) -> void:
	var sender := multiplayer.get_remote_sender_id()
	if not peers.has(sender):
		_create_peer_entry(sender, "Spieler #%d" % sender)
	var p: Dictionary = peers[sender]
	if (p.pos as Vector3).distance_to(pos) > 45.0:
		p.pos = pos
	p.target_pos = pos
	p.target_yaw = yaw
	p.in_car = in_car
	p.vehicle_id = vehicle_id
	p.car_color = car_color
	p.speed = car_speed
	p.steer = steer
	p.lights = lights_on
	p.siren = siren_on
	p.walk_spd = walk_spd
	p.wanted = wanted
	p.district = district
	p.inside = inside

@rpc("authority", "unreliable_ordered")
func _rpc_sync_env(sim_time: float, weather_mode: int) -> void:
	if not is_host:
		emit_signal("env_synced", sim_time, weather_mode)

func _push_chat(line: String) -> void:
	chat_history.append(line)
	while chat_history.size() > 8:
		chat_history.pop_front()
	emit_signal("chat_received", line)

func _create_peer_entry(peer_id: int, pname: String) -> void:
	var person := PersonScript.new()
	person.role = "player"
	person.tint = Color.from_hsv(fmod(float(peer_id) * 0.27, 1.0), 0.72, 0.85)
	add_child(person)
	person.collision_layer = 0
	person.collision_mask = 0

	var lbl := Label3D.new()
	lbl.text = pname
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.font_size = 38
	lbl.pixel_size = 0.0085
	lbl.modulate = Color(0.25, 0.96, 0.72)
	lbl.outline_modulate = Color(0.03, 0.05, 0.08)
	lbl.outline_size = 8
	add_child(lbl)

	peers[peer_id] = {
		"name": pname,
		"pos": Vector3.ZERO,
		"target_pos": Vector3.ZERO,
		"yaw": 0.0,
		"target_yaw": 0.0,
		"in_car": false,
		"vehicle_id": "",
		"current_veh_id": "",
		"car_color": Color(0.2, 0.5, 0.8),
		"speed": 0.0,
		"steer": 0.0,
		"lights": false,
		"siren": false,
		"walk_spd": 0.0,
		"wanted": 0,
		"district": "Alt-Tegel",
		"inside": false,
		"person_node": person,
		"car_node": null,
		"label_node": lbl,
	}

func _free_peer_nodes(p: Dictionary) -> void:
	if is_instance_valid(p.get("person_node")):
		p.person_node.queue_free()
	if is_instance_valid(p.get("car_node")):
		p.car_node.queue_free()
	if is_instance_valid(p.get("label_node")):
		p.label_node.queue_free()

func _update_remote_avatar(p: Dictionary, delta: float) -> void:
	var smooth := clampf(delta * 12.0, 0.0, 1.0)
	var cur_pos: Vector3 = (p.pos as Vector3).lerp(p.target_pos as Vector3, smooth)
	var cur_yaw: float = lerp_angle(float(p.yaw), float(p.target_yaw), smooth)
	p.pos = cur_pos
	p.yaw = cur_yaw

	var person: CharacterBody3D = p.person_node
	var lbl: Label3D = p.label_node
	var inside: bool = bool(p.inside)
	var in_car: bool = bool(p.in_car) and not inside

	if in_car:
		person.visible = false
		var vid: String = String(p.vehicle_id)
		if vid.is_empty():
			vid = "spree_compact"
		if p.car_node == null or not is_instance_valid(p.car_node) or String(p.current_veh_id) != vid:
			if is_instance_valid(p.car_node):
				p.car_node.queue_free()
			var rcar := CarScript.new()
			rcar.configure(vid, p.car_color)
			rcar.is_ai = false
			rcar.controlled = false
			add_child(rcar)
			rcar.collision_layer = 0
			rcar.collision_mask = 0
			p.car_node = rcar
			p.current_veh_id = vid
		var car_n: CharacterBody3D = p.car_node
		car_n.visible = true
		car_n.global_position = cur_pos
		car_n.rotation.y = cur_yaw
		car_n.speed = float(p.speed)
		car_n.steer_angle = float(p.steer)
		car_n.lights_on = bool(p.lights)
		car_n.siren_on = bool(p.siren)
		car_n._animate_visuals(delta, 0.3 if absf(float(p.speed)) > 1.0 else 0.0, false)
	else:
		if is_instance_valid(p.car_node):
			p.car_node.visible = false
		person.visible = not inside
		if not inside:
			var move_vec := ((p.target_pos as Vector3) - cur_pos)
			move_vec.y = 0.0
			person.global_position = cur_pos
			var dir := move_vec.normalized() if move_vec.length() > 0.06 else Vector3.ZERO
			person.walk(dir, float(p.walk_spd), delta, false, false)
			if dir.length() < 0.05:
				person.model_root.rotation.y = lerp_angle(person.model_root.rotation.y, cur_yaw, smooth)

	if is_instance_valid(lbl):
		lbl.visible = not inside
		var h_off := 4.4 if (in_car and String(p.vehicle_id) == "berlin_bus_u6") else (2.45 if in_car else 2.15)
		lbl.global_position = cur_pos + Vector3(0.0, h_off, 0.0)
		var star_s := (" " + "★".repeat(int(p.wanted))) if int(p.wanted) > 0 else ""
		lbl.text = "%s%s" % [String(p.name), star_s]
