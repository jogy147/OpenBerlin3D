extends SceneTree
## Packs OpenBerlin3D 0.3.1 into a standalone native Godot .pck archive using built-in PCKPacker.
## Usage: godot --headless --path . --script tools/pack_pck.gd -- /path/to/output.pck

var count := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out_path := args[0] if not args.is_empty() else "/tmp/openberlin3d-engine.pck"

	var packer := PCKPacker.new()
	var err := packer.pck_start(out_path)
	if err != OK:
		printerr("PCK_START_FAILED: ", error_string(err))
		quit(1)
		return

	# Core project & data files
	_add_single(packer, "res://project.godot")
	_add_single(packer, "res://art/data/tiles.json")
	_add_dir(packer, "res://scenes")
	_add_dir(packer, "res://scripts")
	_add_dir(packer, "res://tests")
	# Include road graphs + .import metadata (compiled .scn/.ctex live in .godot/imported/)
	# Keep raw assets/textures/*.png (6 MB) and .glb.import/.png.import/.jpg.import so ResourceLoader resolves every asset!
	_add_dir(packer, "res://assets/characters", true)
	_add_dir(packer, "res://assets/vehicles", true)
	_add_dir(packer, "res://assets/kit", true)
	_add_dir(packer, "res://assets/textures", false)
	_add_dir(packer, "res://assets/tiles", true)
	_add_dir(packer, "res://.godot/imported", false)
	for meta in [
		"res://.godot/uid_cache.bin",
		"res://.godot/global_script_class_cache.cfg",
		"res://.godot/extension_list.cfg",
	]:
		if FileAccess.file_exists(meta):
			_add_single(packer, meta)

	err = packer.flush(true)
	if err != OK:
		printerr("PCK_FLUSH_FAILED: ", error_string(err))
		quit(1)
		return
	print("PCK_PACKED_OK: %d files -> %s" % [count, out_path])
	quit(0)

func _add_single(packer: PCKPacker, res_path: String) -> void:
	if not FileAccess.file_exists(res_path):
		return
	var abs_p := ProjectSettings.globalize_path(res_path)
	if packer.add_file(res_path, abs_p) == OK:
		count += 1

func _add_dir(packer: PCKPacker, res_dir: String, skip_raw_imported: bool = false) -> void:
	var da := DirAccess.open(res_dir)
	if da == null:
		return
	da.list_dir_begin()
	var fn := da.get_next()
	while not fn.is_empty():
		if not fn.begins_with(".") or fn == ".godot":
			var child := res_dir.path_join(fn)
			if da.current_is_dir():
				_add_dir(packer, child, skip_raw_imported)
			else:
				if skip_raw_imported and (fn.ends_with(".glb") or fn.ends_with(".png") or fn.ends_with(".jpg")):
					# Raw source file already compiled into .godot/imported/ via .import file!
					pass
				else:
					_add_single(packer, child)
		fn = da.get_next()
	da.list_dir_end()
