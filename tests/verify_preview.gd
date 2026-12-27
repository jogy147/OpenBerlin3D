extends SceneTree
func _init() -> void:
	call_deferred("_run")
func _run() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	if main.available.is_empty() or main.loaded.is_empty() or not main.last_import_error.is_empty():
		printerr("[FAIL] City tile import: ", main.last_import_error)
		quit(1)
		return
	print("[PASS] GLB city geometry imported into actual Godot scene, available=",main.available.size()," loaded=",main.loaded.size())
	var model: Node3D = main.loaded.values()[0]
	if model.find_children("*","MeshInstance3D",true,false).size()<3:
		printerr("[FAIL] Missing meshes")
		quit(1)
		return
	print("[PASS] Multiple city meshes and source label available")
	if main.fixture_mode and not main.status.text.contains("TESTGEOMETRIE"):
		quit(1)
		return
	for filename in ["compact_car","streetlamp","bench","street_tree","traffic_signal","altbau_facade_8m"]:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file("res://assets/kit/%s.glb" % filename,state)!=OK:
			printerr("[FAIL] Kit asset: ",filename);quit(1);return
	print("[PASS] Six kit assets import as GLB")
	main.anchor = Vector3(90000,50,90000)
	main._refresh_tiles()
	if not main.loaded.is_empty():
		printerr("[FAIL] Tile unload");quit(1);return
	print("[PASS] Distant tile unloaded")
	quit(0)
