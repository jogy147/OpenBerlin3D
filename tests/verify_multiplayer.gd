extends SceneTree
## Live 2-Peer Headless Multiplayer Verification for OpenBerlin3D 0.3 ("Berlin Kiez-Treff").
## Runs an ENet Host & ENet Client in isolated SceneMultiplayer branches over 127.0.0.1:24599,
## verifying connection, friend name exchange, real-time U6 SEV Bus vehicle sync & live chat!

const NetworkManager = preload("res://scripts/gameplay/network_manager.gd")

func _initialize() -> void:
	call_deferred("_run_test")

func _run_test() -> void:
	var host_root := Node3D.new()
	host_root.name = "HostBranch"
	root.add_child(host_root)

	var client_root := Node3D.new()
	client_root.name = "ClientBranch"
	root.add_child(client_root)

	# Give Host and Client separate SceneMultiplayer APIs on their respective subtrees
	var mp_host := SceneMultiplayer.new()
	mp_host.root_path = host_root.get_path()
	set_multiplayer(mp_host, host_root.get_path())

	var mp_client := SceneMultiplayer.new()
	mp_client.root_path = client_root.get_path()
	set_multiplayer(mp_client, client_root.get_path())

	var host_net := NetworkManager.new()
	host_net.name = "NetworkManager"
	host_root.add_child(host_net)

	var client_net := NetworkManager.new()
	client_net.name = "NetworkManager"
	client_root.add_child(client_net)

	var ok_h: bool = host_net.host_server("Host-Spieler", 24599)
	assert(ok_h, "Host server must bind UDP 24599")
	var ok_c: bool = client_net.join_server("127.0.0.1", "Gast-Spieler", 24599)
	assert(ok_c, "Client must initiate connection to 127.0.0.1:24599")

	var connected := false
	for _i in range(120):
		mp_host.poll()
		mp_client.poll()
		await process_frame
		if host_net.peers.size() == 1 and client_net.is_connected_mp and client_net.peers.size() == 1:
			connected = true
			break
	assert(connected, "Host & Client must establish live ENet handshake")

	var host_pos := Vector3(-3000.0, 0.2, -2000.0)
	var client_pos := Vector3(-2992.0, 0.2, -1995.0)
	host_net.send_chat("Treffpunkt U6 Alt-Tegel!")
	client_net.send_chat("Bin unterwegs im Pankow RS!")

	for _f in range(35):
		mp_host.poll()
		mp_client.poll()
		host_net.update_network(0.05, host_pos, 0.4, true, "berlin_bus_u6", Color(0.94, 0.74, 0.08), 14.0, 0.1, true, false, 0.0, 0, "Alt-Tegel (U6)", false, 120.0, 2)
		client_net.update_network(0.05, client_pos, -0.5, true, "pankow_coupe", Color(0.7, 0.1, 0.1), 22.0, -0.1, true, false, 0.0, 1, "Alt-Tegel (U6)", false, 120.0, 2)
		await process_frame

	var h_peers := host_net.get_peer_summaries()
	var c_peers := client_net.get_peer_summaries()
	assert(h_peers.size() == 1 and String(h_peers[0].name) == "Gast-Spieler", "Host must see friend Gast-Spieler (got %s)" % str(h_peers))
	assert(c_peers.size() == 1 and String(c_peers[0].name) == "Host-Spieler", "Client must see Host-Spieler (got %s)" % str(c_peers))
	assert(String(c_peers[0].vehicle_id) == "berlin_bus_u6", "Client must see Host driving U6 SEV Bus")
	assert(String(h_peers[0].vehicle_id) == "pankow_coupe", "Host must see Client driving Pankow RS")
	assert((c_peers[0].pos as Vector3).distance_to(host_pos) < 5.0, "Synced position must match closely")

	var client_got_chat := false
	for line in client_net.chat_history:
		if "Treffpunkt U6 Alt-Tegel!" in line:
			client_got_chat = true
	var host_got_chat := false
	for line in host_net.chat_history:
		if "Pankow RS" in line:
			host_got_chat = true
	assert(client_got_chat and host_got_chat, "Both Host & Client must receive live chat messages")

	print("VERIFY_MULTIPLAYER_OK: Host(Host-Spieler in U6 SEV Bus) <-> Client(Gast-Spieler in Pankow RS) synced + Chat verified!")
	client_net.disconnect_mp()
	host_net.disconnect_mp()
	host_root.queue_free()
	client_root.queue_free()
	await process_frame
	quit(0)
