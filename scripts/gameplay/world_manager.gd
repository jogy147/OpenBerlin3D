extends Node3D
## OpenBerlin3D 0.3 World Manager:
## - Streams the 52-tile (52 km²) Berlin OSM map (Alt-Tegel -> Wedding -> Mitte -> Kreuzberg, Tiergarten, Charlottenburg, Prenzlauer Berg)
## - Real StaticBody3D colliders on Buildings, TREES, Streetlamps, Ampeln, Bus Shelters & Baustellen!
## - Working German Traffic Lights (Ampeln: Rot -> Rot/Gelb -> Grün -> Gelb) with live AI obedience
## - Authentic Berlin Baustellen (U6 SEV roadworks with blinking amber barriers, containers, excavator & sign)
## - GTA IV Dynamic Night Emissive Windows, Normal Maps & Rain-Wet Reflective Asphalt!
## - Enterable Building Portals (Kiez-Späti, Autohaus/Tuning, Safehouse) + Charité-Nord Hospital + Garages

const TILE_SIZE := 1000.0
const WALL_COLLISION_PREFIXES := ["altbau", "klinker", "modern", "shopfront", "brick", "cream", "plaster", "concrete"]
const STREAM_RADIUS := 740.0

var tile_catalog: Dictionary = {}      # Vector2i -> {id, name, file, roads_file, grid}
var tile_by_id: Dictionary = {}        # String -> Vector2i
var loaded_nodes: Dictionary = {}      # Vector2i -> Node3D
var loaded_graphs: Dictionary = {}     # Vector2i -> Dictionary
var last_stream_pos := Vector3(99999, 0, 99999)
var real_tiles_count := 0
var fixture_mode := false
var spawn_pos := Vector3(0.0, 0.25, 0.0)
var hospital_pos := Vector3(0.0, 0.25, 0.0)

var garages: Array[Dictionary] = []
var shops: Array[Dictionary] = []       # Global enterable building portals
var bus_stops: Array[Dictionary] = []   # Active loaded U6 SEV / Berlin bus stops
var construction_sites: Array[Dictionary] = [] # Active loaded Baustellen

# Working German traffic lights per loaded tile
var active_signals: Array[Dictionary] = []     # {pos, yaw, phase_offset, red, yel, grn, tile}
var active_warn_lamps: Array[Dictionary] = []  # {node, tile}
var signal_clock := 0.0

# Dynamic GTA IV material caches per tile (for Night Windows + Wet Rain Asphalt!)
var tile_emissive_mats: Dictionary = {} # Vector2i -> Array[StandardMaterial3D]
var tile_asphalt_mats: Dictionary = {}  # Vector2i -> Array[StandardMaterial3D]
var tile_lamp_bulbs: Dictionary = {}    # Vector2i -> MultiMeshInstance3D
var current_night_factor := 0.0
var current_wetness := 0.0

# Shared MultiMesh geometry & textures
var mm_trunk_mesh: CylinderMesh
var mm_crown_mesh: SphereMesh
var mm_lamp_mesh: CylinderMesh
var mm_bulb_mesh: SphereMesh
var mm_bark_mat: StandardMaterial3D
var mm_leaf_mat: StandardMaterial3D
var mm_steel_mat: StandardMaterial3D
var mm_bulb_mat: StandardMaterial3D

var tex_emissive := {}
var tex_normal := {}
var sign_mats := {}
var ad_mats: Array[StandardMaterial3D] = []
var kit_cache := {}

func initialize() -> void:
	_init_shared_assets()
	_discover_tiles()
	_setup_ground_plane()
	_pick_initial_spawn()
	update_streaming(spawn_pos, true)
	_build_garages_and_shops()
	_build_fernsehturm_skyline()

func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var t := load(path) as Texture2D
		if t:
			return t
	if FileAccess.file_exists(path):
		var img := Image.new()
		if img.load(path) == OK:
			return ImageTexture.create_from_image(img)
	return null

func _init_shared_assets() -> void:
	mm_trunk_mesh = CylinderMesh.new()
	mm_trunk_mesh.top_radius = 0.16
	mm_trunk_mesh.bottom_radius = 0.28
	mm_trunk_mesh.height = 3.6
	mm_trunk_mesh.radial_segments = 7

	mm_crown_mesh = SphereMesh.new()
	mm_crown_mesh.radius = 2.15
	mm_crown_mesh.height = 3.4
	mm_crown_mesh.radial_segments = 8
	mm_crown_mesh.rings = 5

	mm_lamp_mesh = CylinderMesh.new()
	mm_lamp_mesh.top_radius = 0.06
	mm_lamp_mesh.bottom_radius = 0.11
	mm_lamp_mesh.height = 6.2
	mm_lamp_mesh.radial_segments = 6

	mm_bulb_mesh = SphereMesh.new()
	mm_bulb_mesh.radius = 0.24
	mm_bulb_mesh.height = 0.28
	mm_bulb_mesh.radial_segments = 6
	mm_bulb_mesh.rings = 4

	mm_bark_mat = StandardMaterial3D.new()
	mm_bark_mat.albedo_color = Color(0.25, 0.16, 0.10)
	mm_bark_mat.roughness = 0.92
	mm_leaf_mat = StandardMaterial3D.new()
	mm_leaf_mat.albedo_color = Color(0.15, 0.34, 0.13)
	mm_leaf_mat.roughness = 0.80
	mm_steel_mat = StandardMaterial3D.new()
	mm_steel_mat.albedo_color = Color(0.21, 0.24, 0.26)
	mm_steel_mat.metallic = 0.55
	mm_steel_mat.roughness = 0.42
	mm_bulb_mat = StandardMaterial3D.new()
	mm_bulb_mat.albedo_color = Color(1.0, 0.88, 0.62)
	mm_bulb_mat.emission_enabled = true
	mm_bulb_mat.emission = Color(1.0, 0.82, 0.46)
	mm_bulb_mat.emission_energy_multiplier = 0.2

	tex_emissive["altbau"] = _load_tex("res://assets/textures/berlin_altbau_emissive.png")
	tex_emissive["klinker"] = _load_tex("res://assets/textures/berlin_klinker_emissive.png")
	tex_emissive["modern"] = _load_tex("res://assets/textures/berlin_modern_emissive.png")
	tex_emissive["shopfront"] = _load_tex("res://assets/textures/berlin_shopfront_emissive.png")

	tex_normal["altbau"] = _load_tex("res://assets/textures/berlin_altbau_normal.png")
	tex_normal["klinker"] = _load_tex("res://assets/textures/berlin_klinker_normal.png")
	tex_normal["asphalt"] = _load_tex("res://assets/textures/berlin_asphalt_normal.png")
	tex_normal["sidewalk"] = _load_tex("res://assets/textures/berlin_sidewalk_normal.png")

	# Illuminated 3D shop signs & Berlin facade advertising billboards (cached once, zero FPS overhead!)
	for key in ["baeckerei", "spaeti", "elektronik", "waffen", "autohaus", "werkstatt", "safehouse"]:
		var stex := _load_tex("res://assets/textures/sign_%s.png" % key)
		var smat := StandardMaterial3D.new()
		smat.cull_mode = BaseMaterial3D.CULL_DISABLED
		smat.roughness = 0.35
		if stex:
			smat.albedo_texture = stex
			smat.emission_enabled = true
			smat.emission_texture = stex
			smat.emission = Color(1.0, 1.0, 1.0)
			smat.emission_energy_multiplier = 0.85
		sign_mats[key] = smat

	for ad_name in ["spree_cola", "u6_sev", "curry_koenig", "pankow_rs", "tv_sale"]:
		var atex := _load_tex("res://assets/textures/ad_%s.png" % ad_name)
		if atex:
			var amat := StandardMaterial3D.new()
			amat.cull_mode = BaseMaterial3D.CULL_DISABLED
			amat.roughness = 0.42
			amat.albedo_texture = atex
			amat.emission_enabled = true
			amat.emission_texture = atex
			amat.emission = Color(1.0, 1.0, 1.0)
			amat.emission_energy_multiplier = 0.65
			ad_mats.append(amat)

func _load_glb_scene(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var packed := load(path) as PackedScene
		if packed:
			return packed.instantiate() as Node3D
	if FileAccess.file_exists(path):
		var doc := GLTFDocument.new()
		var st := GLTFState.new()
		if doc.append_from_file(path, st) == OK:
			return doc.generate_scene(st) as Node3D
	return null

func _spawn_kit(name_id: String) -> Node3D:
	var path := "res://assets/kit/%s.glb" % name_id
	if not kit_cache.has(name_id):
		if ResourceLoader.exists(path):
			kit_cache[name_id] = load(path)
		else:
			kit_cache[name_id] = null
	var packed = kit_cache[name_id]
	if packed is PackedScene:
		return packed.instantiate() as Node3D
	return _load_glb_scene(path)

func _discover_tiles() -> void:
	var cfg_path := "res://art/data/tiles.json"
	if FileAccess.file_exists(cfg_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(cfg_path))
		if parsed is Dictionary and parsed.has("tiles"):
			for t in parsed.tiles:
				var glb := "res://assets/tiles/%s.glb" % t.id
				var rjson := "res://assets/tiles/%s_roads.json" % t.id
				var cell := Vector2i(int(t.grid[0]), int(t.grid[1]))
				if ResourceLoader.exists(glb) or FileAccess.file_exists(glb):
					var desc := {
						"id": String(t.id),
						"name": String(t.name),
						"file": glb,
						"roads_file": rjson,
						"grid": cell,
					}
					tile_catalog[cell] = desc
					tile_by_id[String(t.id)] = cell
					real_tiles_count += 1

	if tile_catalog.is_empty():
		fixture_mode = true
		var fcell := Vector2i(-3, 2)
		tile_catalog[fcell] = {
			"id": "fixture",
			"name": "Testbezirk",
			"file": "res://assets/tiles/fixture.glb",
			"roads_file": "res://assets/tiles/fixture_roads.json",
			"grid": fcell,
		}
		tile_by_id["fixture"] = fcell
		tile_by_id["tegel"] = fcell

func _setup_ground_plane() -> void:
	var body := StaticBody3D.new()
	body.name = "WorldGroundCollider"
	body.position = Vector3(-500.0, -0.5, 500.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(14000.0, 1.0, 14000.0)
	shape.shape = box
	body.add_child(shape)
	add_child(body)

func _pick_initial_spawn() -> void:
	var start_cell: Vector2i = tile_by_id.get("tegel", tile_catalog.keys()[0])
	var origin := cell_origin(start_cell)
	var desc: Dictionary = tile_catalog[start_cell]
	var graph := _load_road_graph(start_cell, desc)
	var sp: Array = graph.get("spawn", [0.0, 0.0])
	spawn_pos = origin + Vector3(float(sp[0]), 0.25, float(sp[1]))

	# Hospital respawn (Charité Campus Virchow-Klinikum if loaded, else Alt-Tegel Klinik)
	var hosp_tid := "virchow_klinikum" if tile_by_id.has("virchow_klinikum") else String(desc.id)
	var hcell: Vector2i = tile_by_id[hosp_tid]
	var hgraph := _load_road_graph(hcell, tile_catalog[hcell])
	var hsp: Array = hgraph.get("spawn", [0.0, 0.0])
	hospital_pos = cell_origin(hcell) + Vector3(float(hsp[0]), 0.25, float(hsp[1]))

func cell_origin(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * TILE_SIZE, 0.0, -cell.y * TILE_SIZE)

func world_to_cell(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / TILE_SIZE), roundi(-pos.z / TILE_SIZE))

func get_district_name(pos: Vector3) -> String:
	var cell := world_to_cell(pos)
	if tile_catalog.has(cell):
		return tile_catalog[cell].name
	return "Berlin-Umland"

func set_environment_state(night_factor: float, wetness: float) -> void:
	## Drives GTA IV atmospheric night windows, streetlamp glow, and wet reflective rain asphalt!
	var changed := absf(night_factor - current_night_factor) > 0.03 or absf(wetness - current_wetness) > 0.03
	if not changed:
		return
	current_night_factor = night_factor
	current_wetness = wetness

	if mm_bulb_mat:
		mm_bulb_mat.emission_energy_multiplier = lerpf(0.15, 4.2, night_factor)
	for smat in sign_mats.values():
		if smat is StandardMaterial3D:
			smat.emission_energy_multiplier = lerpf(0.45, 1.75, night_factor)
	for amat in ad_mats:
		amat.emission_energy_multiplier = lerpf(0.28, 1.40, night_factor)

	for mats in tile_emissive_mats.values():
		for m in mats:
			if m is StandardMaterial3D:
				m.emission_energy_multiplier = lerpf(0.0, 1.55, night_factor)

	for mats in tile_asphalt_mats.values():
		for m in mats:
			if m is StandardMaterial3D:
				# Wet Berlin asphalt becomes darker & glossy so sun/headlights/streetlamps reflect off it!
				m.roughness = lerpf(0.86, 0.16, wetness)
				m.metallic = lerpf(0.0, 0.24, wetness)
				var dark := lerpf(1.0, 0.52, wetness)
				m.albedo_color = Color(dark, dark, dark)

func update_world_dynamics(delta: float) -> void:
	## Steps authentic German traffic lights (Rot -> Rot+Gelb -> Grün -> Gelb) & blinking Baustellen lamps!
	signal_clock += delta
	var blink_on := fmod(signal_clock * 2.4, 1.0) < 0.55

	for sig in active_signals:
		var cycle := fmod(signal_clock + float(sig.phase_offset), 24.0)
		# German Ampel cycle (24s): 0-10s Grün, 10-12s Gelb, 12-22.5s Rot, 22.5-24s Rot+Gelb
		var is_green := cycle < 10.0
		var is_yellow := (cycle >= 10.0 and cycle < 12.0) or (cycle >= 22.5)
		var is_red := cycle >= 12.0
		sig.is_red = is_red
		if sig.red:
			sig.red.visible = is_red
		if sig.yel:
			sig.yel.visible = is_yellow
		if sig.grn:
			sig.grn.visible = is_green

	for wl in active_warn_lamps:
		if is_instance_valid(wl.node):
			wl.node.visible = blink_on

func is_red_light_ahead(car_pos: Vector3, car_fwd: Vector3) -> bool:
	## Returns true when a vehicle approaches a RED traffic light facing its direction of travel.
	for sig in active_signals:
		if not sig.is_red:
			continue
		var diff: Vector3 = sig.pos - car_pos
		diff.y = 0.0
		var dist_sq := diff.length_squared()
		if dist_sq < 225.0 and dist_sq > 9.0: # 3m..15m stop zone before intersection
			var d := sqrt(dist_sq)
			if car_fwd.dot(diff / d) > 0.72:
				var sig_dir := Vector3(-sin(float(sig.yaw)), 0.0, -cos(float(sig.yaw)))
				if absf(car_fwd.dot(sig_dir)) > 0.55:
					return true
	return false

func is_near_construction(pos: Vector3, radius: float = 16.0) -> bool:
	var r2 := radius * radius
	for c in construction_sites:
		if pos.distance_squared_to(c.pos) < r2:
			return true
	return false

func update_streaming(focus_pos: Vector3, force: bool = false) -> void:
	if not force and focus_pos.distance_squared_to(last_stream_pos) < 1600.0:
		return
	last_stream_pos = focus_pos
	var current := world_to_cell(focus_pos)

	for key in loaded_nodes.keys():
		if key == current:
			continue
		var center := cell_origin(key)
		var dx := maxf(0.0, absf(focus_pos.x - center.x) - TILE_SIZE * 0.5)
		var dz := maxf(0.0, absf(focus_pos.z - center.z) - TILE_SIZE * 0.5)
		if Vector2(dx, dz).length() > STREAM_RADIUS + 180.0:
			_unload_tile(key)

	for key in tile_catalog.keys():
		if loaded_nodes.has(key):
			continue
		var center := cell_origin(key)
		var dx := maxf(0.0, absf(focus_pos.x - center.x) - TILE_SIZE * 0.5)
		var dz := maxf(0.0, absf(focus_pos.z - center.z) - TILE_SIZE * 0.5)
		if key == current or Vector2(dx, dz).length() <= STREAM_RADIUS:
			_load_tile(key, tile_catalog[key])

func _unload_tile(key: Vector2i) -> void:
	if loaded_nodes.has(key):
		loaded_nodes[key].queue_free()
		loaded_nodes.erase(key)
	loaded_graphs.erase(key)
	tile_emissive_mats.erase(key)
	tile_asphalt_mats.erase(key)
	tile_lamp_bulbs.erase(key)
	for i in range(active_signals.size() - 1, -1, -1):
		if active_signals[i].tile == key:
			active_signals.remove_at(i)
	for i in range(active_warn_lamps.size() - 1, -1, -1):
		if active_warn_lamps[i].tile == key:
			active_warn_lamps.remove_at(i)
	for i in range(bus_stops.size() - 1, -1, -1):
		if bus_stops[i].tile == key:
			bus_stops.remove_at(i)
	for i in range(construction_sites.size() - 1, -1, -1):
		if construction_sites[i].tile == key:
			construction_sites.remove_at(i)

func _load_tile(cell: Vector2i, desc: Dictionary) -> void:
	var tile_root := Node3D.new()
	tile_root.name = "Tile_" + desc.id
	tile_root.position = cell_origin(cell)
	add_child(tile_root)

	var emissive_list: Array[StandardMaterial3D] = []
	var asphalt_list: Array[StandardMaterial3D] = []

	var glb_loaded := false
	var model := _load_glb_scene(desc.file)
	if model:
		tile_root.add_child(model)
		glb_loaded = true
		for child in model.find_children("*", "MeshInstance3D", true, false):
			var mi := child as MeshInstance3D
			var base_name := String(mi.name).split("_")[0].to_lower()
			if base_name in WALL_COLLISION_PREFIXES:
				mi.create_trimesh_collision()
			_enhance_tile_materials(mi, base_name, emissive_list, asphalt_list)

	if not glb_loaded:
		_build_synthetic_fallback_tile(tile_root)

	tile_emissive_mats[cell] = emissive_list
	tile_asphalt_mats[cell] = asphalt_list

	var graph := _load_road_graph(cell, desc)
	loaded_graphs[cell] = graph
	_populate_props_with_colliders(tile_root, cell, graph)
	_populate_traffic_lights(tile_root, cell, graph)
	_populate_baustellen_and_transit(tile_root, cell, graph)
	_populate_billboards(tile_root, cell, graph)
	loaded_nodes[cell] = tile_root

	# Apply current night/rain state to freshly loaded tile immediately
	for m in emissive_list:
		m.emission_energy_multiplier = lerpf(0.0, 1.55, current_night_factor)
	for m in asphalt_list:
		m.roughness = lerpf(0.86, 0.16, current_wetness)
		m.metallic = lerpf(0.0, 0.24, current_wetness)

func _enhance_tile_materials(mi: MeshInstance3D, base_name: String, emissive_list: Array, asphalt_list: Array) -> void:
	if mi.mesh == null:
		return
	for s in range(mi.mesh.get_surface_count()):
		var mat := mi.get_active_material(s)
		if not (mat is StandardMaterial3D):
			continue
		var dup := mat.duplicate() as StandardMaterial3D
		if dup == null:
			continue
		var touched := false
		if tex_normal.has(base_name) and tex_normal[base_name] != null:
			dup.normal_enabled = true
			dup.normal_texture = tex_normal[base_name]
			dup.normal_scale = 0.75 if base_name in ["asphalt", "sidewalk"] else 0.90
			touched = true
		if tex_emissive.has(base_name) and tex_emissive[base_name] != null:
			dup.emission_enabled = true
			dup.emission_texture = tex_emissive[base_name]
			dup.emission = Color(1.0, 0.92, 0.74)
			dup.emission_energy_multiplier = lerpf(0.0, 1.55, current_night_factor)
			emissive_list.append(dup)
			touched = true
		if base_name == "asphalt":
			asphalt_list.append(dup)
			touched = true
		if touched:
			mi.set_surface_override_material(s, dup)

func _load_road_graph(cell: Vector2i, desc: Dictionary) -> Dictionary:
	if loaded_graphs.has(cell):
		return loaded_graphs[cell]
	var origin := cell_origin(cell)
	if desc.has("roads_file") and FileAccess.file_exists(desc.roads_file):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(desc.roads_file))
		if parsed is Dictionary and parsed.has("roads") and not parsed.roads.is_empty():
			var world_roads: Array = []
			for r in parsed.roads:
				var wpts: Array[Vector3] = []
				for pt in r.pts:
					wpts.append(origin + Vector3(float(pt[0]), 0.08, float(pt[1])))
				if wpts.size() >= 2:
					world_roads.append({
						"name": String(r.get("name", "Berliner Straße")),
						"type": String(r.get("type", "residential")),
						"width": float(r.get("width", 7.5)),
						"speed": float(r.get("speed", 12.0)),
						"oneway": bool(r.get("oneway", false)),
						"pts": wpts,
					})
			var world_sw: Array = []
			for sw in parsed.get("sidewalks", []):
				var spts: Array[Vector3] = []
				for pt in sw:
					spts.append(origin + Vector3(float(pt[0]), 0.12, float(pt[1])))
				if spts.size() >= 2:
					world_sw.append(spts)
			var world_anchors: Array = []
			for a in parsed.get("anchors", []):
				world_anchors.append({
					"name": String(a.get("name", desc.name)),
					"pos": origin + Vector3(float(a.pos[0]), 0.12, float(a.pos[1])),
					"district": desc.name,
				})
			return {
				"tile_id": desc.id,
				"district": desc.name,
				"spawn": parsed.get("spawn", [0.0, 0.0]),
				"roads": world_roads,
				"sidewalks": world_sw,
				"props": parsed.get("props", {}),
				"anchors": world_anchors,
				"intersections": parsed.get("intersections", []),
				"bus_stops": parsed.get("bus_stops", []),
				"construction_sites": parsed.get("construction_sites", []),
				"ubahn_stops": parsed.get("ubahn_stops", []),
				"shops": parsed.get("shops", []),
			}

	# Fallback synthetic graph
	var w_roads: Array = []
	var w_sw: Array = []
	var w_anchors: Array = []
	for i in range(-3, 4):
		var c := float(i) * 120.0
		w_roads.append({"name": "Nord-Süd-Allee %d" % (i + 4), "type": "secondary", "width": 9.5, "speed": 13.5, "oneway": false, "pts": [origin + Vector3(c, 0.08, -460), origin + Vector3(c, 0.08, 460)]})
		w_roads.append({"name": "Ost-West-Damm %d" % (i + 4), "type": "secondary", "width": 9.5, "speed": 13.5, "oneway": false, "pts": [origin + Vector3(-460, 0.08, c), origin + Vector3(460, 0.08, c)]})
		w_sw.append([origin + Vector3(c + 5.8, 0.12, -440), origin + Vector3(c + 5.8, 0.12, 440)])
		w_anchors.append({"name": desc.name, "pos": origin + Vector3(c, 0.12, float((i * 73) % 300)), "district": desc.name})
	return {
		"tile_id": desc.id,
		"district": desc.name,
		"spawn": [0.0, 0.0],
		"roads": w_roads,
		"sidewalks": w_sw,
		"props": {},
		"anchors": w_anchors,
		"intersections": [{"pos": [0.0, 0.0], "yaw": 0.0, "width": 9.5, "road": "Zentrum"}],
		"bus_stops": [{"pos": [8.0, 24.0], "yaw": 0.0, "name": "U6 SEV Test"}],
		"construction_sites": [{"pos": [-6.0, 42.0], "yaw": 0.0, "road": "Teststraße", "u6": true}],
		"ubahn_stops": [],
		"shops": [{"pos": [12.0, -18.0], "yaw": 0.0, "street": "Kiezstraße"}],
	}

func _populate_props_with_colliders(tile_root: Node3D, cell: Vector2i, graph: Dictionary) -> void:
	## Renders trees & streetlamps via fast MultiMesh AND attaches real StaticBody3D colliders
	## so vehicles NEVER drive through trees or streetlamps without crashing!
	var props: Dictionary = graph.get("props", {})
	if props.is_empty():
		return

	var trees: Array = props.get("tree", [])
	var t_count := mini(trees.size(), 95)
	if t_count > 0:
		var mm_tr := MultiMesh.new()
		mm_tr.transform_format = MultiMesh.TRANSFORM_3D
		mm_tr.mesh = mm_trunk_mesh
		mm_tr.instance_count = t_count

		var mm_cr := MultiMesh.new()
		mm_cr.transform_format = MultiMesh.TRANSFORM_3D
		mm_cr.mesh = mm_crown_mesh
		mm_cr.instance_count = t_count

		# Single compound StaticBody3D holding ALL tree trunk colliders in this tile (ultra fast physics!)
		var tree_body := StaticBody3D.new()
		tree_body.name = "TreeColliders_" + graph.tile_id
		tree_body.collision_layer = 1
		var shared_trunk_shape := CylinderShape3D.new()
		shared_trunk_shape.radius = 0.36
		shared_trunk_shape.height = 4.2

		for i in range(t_count):
			var item: Array = trees[i]
			var px := float(item[0])
			var pz := float(item[1])
			var sc := 0.85 + fmod(absf(px * 0.13 + pz * 0.07), 0.38)
			mm_tr.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(sc, sc, sc)), Vector3(px, 1.8 * sc, pz)))
			mm_cr.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(sc, sc, sc)), Vector3(px, 4.5 * sc, pz)))
			var cs := CollisionShape3D.new()
			cs.shape = shared_trunk_shape
			cs.position = Vector3(px, 2.1, pz)
			tree_body.add_child(cs)

		tile_root.add_child(tree_body)
		var mmi_tr := MultiMeshInstance3D.new()
		mmi_tr.multimesh = mm_tr
		mmi_tr.material_override = mm_bark_mat
		mmi_tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile_root.add_child(mmi_tr)

		var mmi_cr := MultiMeshInstance3D.new()
		mmi_cr.multimesh = mm_cr
		mmi_cr.material_override = mm_leaf_mat
		mmi_cr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile_root.add_child(mmi_cr)

	var lamps: Array = props.get("lamp", [])
	var l_count := mini(lamps.size(), 70)
	if l_count > 0:
		var mm_lp := MultiMesh.new()
		mm_lp.transform_format = MultiMesh.TRANSFORM_3D
		mm_lp.mesh = mm_lamp_mesh
		mm_lp.instance_count = l_count

		var mm_blb := MultiMesh.new()
		mm_blb.transform_format = MultiMesh.TRANSFORM_3D
		mm_blb.mesh = mm_bulb_mesh
		mm_blb.instance_count = l_count

		var lamp_body := StaticBody3D.new()
		lamp_body.name = "LampColliders_" + graph.tile_id
		lamp_body.collision_layer = 1
		var shared_lamp_shape := CylinderShape3D.new()
		shared_lamp_shape.radius = 0.16
		shared_lamp_shape.height = 5.5

		for i in range(l_count):
			var item: Array = lamps[i]
			var lx := float(item[0])
			var lz := float(item[1])
			mm_lp.set_instance_transform(i, Transform3D(Basis(), Vector3(lx, 3.1, lz)))
			mm_blb.set_instance_transform(i, Transform3D(Basis(), Vector3(lx, 6.25, lz)))
			var cs := CollisionShape3D.new()
			cs.shape = shared_lamp_shape
			cs.position = Vector3(lx, 2.75, lz)
			lamp_body.add_child(cs)

		tile_root.add_child(lamp_body)
		var mmi_lp := MultiMeshInstance3D.new()
		mmi_lp.multimesh = mm_lp
		mmi_lp.material_override = mm_steel_mat
		mmi_lp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile_root.add_child(mmi_lp)

		var mmi_blb := MultiMeshInstance3D.new()
		mmi_blb.multimesh = mm_blb
		mmi_blb.material_override = mm_bulb_mat
		mmi_blb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tile_root.add_child(mmi_blb)
		tile_lamp_bulbs[cell] = mmi_blb

func _populate_traffic_lights(tile_root: Node3D, cell: Vector2i, graph: Dictionary) -> void:
	## Places working 3D Berlin Ampeln at real OSM road intersections!
	var inters: Array = graph.get("intersections", [])
	var origin := cell_origin(cell)
	var count := mini(inters.size(), 10)
	for i in range(count):
		var it: Dictionary = inters[i]
		var px := float(it.pos[0])
		var pz := float(it.pos[1])
		var yaw := float(it.get("yaw", 0.0))
		var rw := float(it.get("width", 8.0))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var local_pos := Vector3(px, 0.08, pz) + right * (rw * 0.5 + 1.1) - fwd * 4.2

		var sig_node := _spawn_kit("traffic_signal")
		if sig_node == null:
			continue
		sig_node.position = local_pos
		sig_node.rotation.y = yaw + PI
		tile_root.add_child(sig_node)

		# Solid collider on the Ampel pole
		var sb := StaticBody3D.new()
		sb.name = "AmpelCollider_%d" % i
		sb.position = local_pos + Vector3(0, 2.4, 0)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.22
		cyl.height = 4.8
		cs.shape = cyl
		sb.add_child(cs)
		tile_root.add_child(sb)

		var r_mesh := sig_node.find_child("Ampel_Red*", true, false) as Node3D
		var y_mesh := sig_node.find_child("Ampel_Yellow*", true, false) as Node3D
		var g_mesh := sig_node.find_child("Ampel_Green*", true, false) as Node3D
		active_signals.append({
			"pos": origin + Vector3(px, 0.1, pz),
			"yaw": yaw,
			"phase_offset": float((i * 7) % 24),
			"is_red": false,
			"red": r_mesh,
			"yel": y_mesh,
			"grn": g_mesh,
			"tile": cell,
		})

func _populate_baustellen_and_transit(tile_root: Node3D, cell: Vector2i, graph: Dictionary) -> void:
	var origin := cell_origin(cell)

	# 1. Berlin Bus Shelters (U6 SEV Haltestellen)
	for bs in graph.get("bus_stops", []):
		var lpos := Vector3(float(bs.pos[0]), 0.08, float(bs.pos[1]))
		var yaw := float(bs.get("yaw", 0.0))
		var sh := _spawn_kit("bus_shelter")
		if sh:
			sh.position = lpos
			sh.rotation.y = yaw + PI * 0.5
			tile_root.add_child(sh)
			_add_box_collider(tile_root, "ShelterCollider", lpos + Vector3(0, 1.3, 0), Vector3(3.6, 2.6, 1.6), yaw + PI * 0.5)
		bus_stops.append({"pos": origin + lpos, "yaw": yaw, "name": String(bs.get("name", "Haltestelle")), "tile": cell})

	# 2. U-Bahn Entrances along the U6 corridor
	for ub in graph.get("ubahn_stops", []):
		var lpos := Vector3(float(ub.pos[0]), 0.08, float(ub.pos[1]))
		var yaw := float(ub.get("yaw", 0.0))
		var ent := _spawn_kit("ubahn_entrance")
		if ent:
			ent.position = lpos
			ent.rotation.y = yaw
			tile_root.add_child(ent)
			_add_box_collider(tile_root, "UBahnCollider", lpos + Vector3(0, 1.2, 0), Vector3(3.4, 2.4, 4.6), yaw)

	# 3. Authentic Berlin Baustellen (U6 SEV Roadworks with barriers, cones, excavator, container & sign!)
	for c_idx in range(graph.get("construction_sites", []).size()):
		var cs_data: Dictionary = graph.construction_sites[c_idx]
		var lpos := Vector3(float(cs_data.pos[0]), 0.06, float(cs_data.pos[1]))
		var yaw := float(cs_data.get("yaw", 0.0))
		var site_root := Node3D.new()
		site_root.position = lpos
		site_root.rotation.y = yaw
		tile_root.add_child(site_root)

		# Leading BAUSTELLE U6 sign board + cones + red-white blinking barriers + excavator + container
		var board := _spawn_kit("baustelle_board")
		if board:
			board.position = Vector3(0.0, 0.0, -7.2)
			site_root.add_child(board)

		for bz in [-5.4, 5.4]:
			var bar := _spawn_kit("construction_barrier")
			if bar:
				bar.position = Vector3(0.0, 0.0, bz)
				site_root.add_child(bar)
				var wlamp := bar.find_child("WarningLamp", true, false) as Node3D
				if wlamp:
					active_warn_lamps.append({"node": wlamp, "tile": cell})

		for cz in [-4.0, -1.5, 1.5, 4.0]:
			var cone := _spawn_kit("traffic_cone")
			if cone:
				cone.position = Vector3(-1.55, 0.0, cz)
				site_root.add_child(cone)

		var bagger := _spawn_kit("excavator")
		if bagger:
			bagger.position = Vector3(0.35, 0.0, -1.2)
			bagger.rotation.y = 0.45
			site_root.add_child(bagger)

		var cont := _spawn_kit("construction_container")
		if cont:
			cont.position = Vector3(0.85, 0.0, 2.5)
			site_root.add_child(cont)

		# Solid Baustelle collider so hitting the roadworks stops & damages your car!
		_add_box_collider(tile_root, "BaustelleCollider_%d" % c_idx, lpos + Vector3(0, 1.2, 0), Vector3(3.1, 2.5, 11.4), yaw)
		construction_sites.append({"pos": origin + lpos, "yaw": yaw, "road": String(cs_data.get("road", "Baustelle")), "tile": cell})

func _populate_billboards(tile_root: Node3D, cell: Vector2i, graph: Dictionary) -> void:
	## Places illuminated fictional Berlin advertising billboards along major streets in each tile!
	if ad_mats.is_empty():
		return
	var anchors: Array = graph.get("anchors", [])
	var max_ads := mini(anchors.size(), 5)
	var board_mesh := QuadMesh.new()
	board_mesh.size = Vector2(5.4, 2.7)
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.14
	post_mesh.bottom_radius = 0.18
	post_mesh.height = 3.8
	post_mesh.radial_segments = 6

	var origin := cell_origin(cell)
	for i in range(max_ads):
		var a: Dictionary = anchors[i]
		var lpos: Vector3 = (a.pos as Vector3) - origin + Vector3(6.5 if (i % 2 == 0) else -6.5, 0.0, 4.5)
		var yaw := float(((cell.x * 13 + cell.y * 7 + i * 3) % 4)) * (PI * 0.5)
		var holder := Node3D.new()
		holder.position = lpos
		holder.rotation.y = yaw

		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.position.y = 1.9
		post.material_override = mm_steel_mat
		post.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(post)

		var face := MeshInstance3D.new()
		face.mesh = board_mesh
		face.position.y = 4.6
		face.material_override = ad_mats[absi(cell.x * 5 + cell.y * 3 + i) % ad_mats.size()]
		face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(face)

		tile_root.add_child(holder)

func _add_box_collider(parent: Node3D, col_name: String, pos: Vector3, dim: Vector3, yaw: float) -> void:
	var sb := StaticBody3D.new()
	sb.name = col_name
	sb.position = pos
	sb.rotation.y = yaw
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = dim
	cs.shape = bx
	sb.add_child(cs)
	parent.add_child(sb)

func _build_synthetic_fallback_tile(tile_root: Node3D) -> void:
	var m_ground := StandardMaterial3D.new()
	m_ground.albedo_color = Color(0.18, 0.27, 0.17)
	var m_road := StandardMaterial3D.new()
	m_road.albedo_color = Color(0.14, 0.15, 0.16)
	var m_bldg := StandardMaterial3D.new()
	m_bldg.albedo_color = Color(0.72, 0.65, 0.54)

	var g_mesh := MeshInstance3D.new()
	var g_box := BoxMesh.new()
	g_box.size = Vector3(1000, 0.1, 1000)
	g_mesh.mesh = g_box
	g_mesh.position.y = -0.05
	g_mesh.material_override = m_ground
	tile_root.add_child(g_mesh)

	for i in range(-3, 4):
		var c := float(i) * 120.0
		for is_ns in [true, false]:
			var r := MeshInstance3D.new()
			var rb := BoxMesh.new()
			rb.size = Vector3(10, 0.04, 960) if is_ns else Vector3(960, 0.04, 10)
			r.mesh = rb
			r.position = Vector3(c, 0.02, 0) if is_ns else Vector3(0, 0.02, c)
			r.material_override = m_road
			tile_root.add_child(r)

	for ix in range(-3, 3):
		for iz in range(-3, 3):
			var sb := StaticBody3D.new()
			sb.position = Vector3(ix * 120.0 + 60.0, 8.0, iz * 120.0 + 60.0)
			var cs := CollisionShape3D.new()
			var bshape := BoxShape3D.new()
			bshape.size = Vector3(72, 16, 72)
			cs.shape = bshape
			sb.add_child(cs)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(72, 16, 72)
			mi.mesh = bm
			mi.material_override = m_bldg
			sb.add_child(mi)
			tile_root.add_child(sb)

func _build_garages_and_shops() -> void:
	# 1. Green Kiez-Werkstatt repair/repaint garages across Berlin
	var garage_tiles := ["tegel", "borsig", "scharnweber", "alt_reinickendorf", "kurt_schumacher", "muellerstrasse", "leopoldplatz"]
	var used_cells: Array[Vector2i] = []
	for tid in garage_tiles:
		if not tile_by_id.has(tid):
			continue
		var cell: Vector2i = tile_by_id[tid]
		if used_cells.has(cell):
			continue
		used_cells.append(cell)
		var desc: Dictionary = tile_catalog[cell]
		var graph := _load_road_graph(cell, desc)
		var gpos := cell_origin(cell) + Vector3(40.0, 0.12, -35.0)
		if not graph.anchors.is_empty():
			var idx := mini(1, graph.anchors.size() - 1)
			gpos = graph.anchors[idx].pos
		garages.append({"name": "Kiez-Werkstatt " + desc.name, "pos": gpos, "tile_id": tid})
		_create_beacon(gpos, Color(0.10, 0.88, 0.46), 4.2, true, "werkstatt")

	if garages.is_empty():
		var fallback_pos := spawn_pos + Vector3(38.0, 0.0, -24.0)
		garages.append({"name": "Kiez-Werkstatt Depot", "pos": fallback_pos, "tile_id": "fixture"})
		_create_beacon(fallback_pos, Color(0.10, 0.88, 0.46), 4.2, true, "werkstatt")

	# 2. Enterable Berlin Buildings (Bäckerei, Späti, Fernsehladen, Waffenladen, Autohaus & Safehouse!)
	shops.append({"id": "baeckerei_tegel", "type": "baeckerei", "name": "Kiez-Bäckerei Alt-Tegel", "pos": spawn_pos + Vector3(-10.0, 0.10, -7.0), "cooldown": 0.0})
	shops.append({"id": "spaeti_tegel_start", "type": "spaeti", "name": "Späti 24/7 Alt-Tegel", "pos": spawn_pos + Vector3(-12.0, 0.10, -20.0), "cooldown": 0.0})
	shops.append({"id": "elektronik_tegel", "type": "elektronik", "name": "Berlin Elektronik · 4K TV Alt-Tegel", "pos": spawn_pos + Vector3(14.0, 0.10, -6.0), "cooldown": 0.0})
	shops.append({"id": "waffen_tegel", "type": "waffenladen", "name": "Kiez-Waffenladen Alt-Tegel", "pos": spawn_pos + Vector3(16.0, 0.10, 12.0), "cooldown": 0.0})
	shops.append({"id": "autohaus_tegel_start", "type": "autohaus", "name": "Auto-Center Berlin · Alt-Tegel", "pos": spawn_pos + Vector3(18.0, 0.10, -22.0), "cooldown": 0.0})
	shops.append({"id": "safehouse_tegel", "type": "safehouse", "name": "Altbau-Wohnung · Alt-Tegel", "pos": spawn_pos + Vector3(-14.0, 0.10, 12.0), "cooldown": 0.0})

	var shop_cycle := ["baeckerei", "spaeti", "elektronik", "waffenladen", "autohaus"]
	var shop_tiles := [
		"tegel_sued", "tegel_ost", "wittenau", "borsig", "eichborndamm", "alt_reinickendorf",
		"holzhauser_sued", "scharnweber", "residenzstrasse", "kurt_schumacher",
		"afrikanische_str", "muellerstrasse", "osloer_strasse", "virchow_klinikum", "leopoldplatz", "wedding_mitte"
	]
	var cycle_idx := 0
	for tid in shop_tiles:
		if not tile_by_id.has(tid):
			continue
		var cell: Vector2i = tile_by_id[tid]
		var desc: Dictionary = tile_catalog[cell]
		var graph := _load_road_graph(cell, desc)
		var origin := cell_origin(cell)
		var raw_shops: Array = graph.get("shops", [])
		var per_tile := mini(maxi(raw_shops.size(), 1), 2)
		for k in range(per_tile):
			var pos := origin + Vector3(18.0 + k * 42.0, 0.10, 12.0 - k * 28.0)
			if k < raw_shops.size():
				pos = origin + Vector3(float(raw_shops[k].pos[0]), 0.10, float(raw_shops[k].pos[1]))
			elif k < graph.anchors.size():
				pos = graph.anchors[k].pos + Vector3(6.0, 0.0, 4.0)
			var stype: String = shop_cycle[cycle_idx % shop_cycle.size()]
			cycle_idx += 1
			shops.append({"id": "%s_%s_%d" % [stype, tid, k], "type": stype, "name": _shop_prefix(stype) + String(desc.name), "pos": pos, "cooldown": 0.0})

	if tile_by_id.has("leopoldplatz"):
		var lp_cell: Vector2i = tile_by_id["leopoldplatz"]
		shops.append({"id": "safehouse_wedding", "type": "safehouse", "name": "Altbau-Wohnung · Leopoldplatz", "pos": cell_origin(lp_cell) + Vector3(-16.0, 0.10, 14.0), "cooldown": 0.0})

	for s in shops:
		var stype: String = String(s.type)
		var sign_key := "waffen" if stype == "waffenladen" else stype
		_create_beacon(s.pos, _shop_color(stype), 1.9, false, sign_key)

func _shop_prefix(stype: String) -> String:
	match stype:
		"baeckerei": return "Kiez-Bäckerei "
		"elektronik": return "Berlin Elektronik "
		"waffenladen": return "Kiez-Waffenladen "
		"autohaus": return "Auto-Center "
		"safehouse": return "Altbau-Wohnung "
		_: return "Späti 24/7 "

func _shop_color(stype: String) -> Color:
	match stype:
		"baeckerei": return Color(0.96, 0.72, 0.22)
		"elektronik": return Color(0.22, 0.56, 1.0)
		"waffenladen": return Color(0.95, 0.22, 0.18)
		"autohaus": return Color(0.98, 0.54, 0.10)
		"safehouse": return Color(0.72, 0.38, 0.98)
		_: return Color(0.16, 0.82, 0.98)

func _build_fernsehturm_skyline() -> void:
	## Iconic Berlin Fernsehturm silhouette visible on the southeastern Alexanderplatz horizon!
	var tower := Node3D.new()
	tower.name = "FernsehturmSkyline"
	# True direction SE toward Alexanderplatz, scaled slightly so it frames the Berlin skyline cleanly
	tower.position = Vector3(3100.0, 0.0, 3850.0)
	add_child(tower)

	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.76, 0.77, 0.78)
	concrete.roughness = 0.75
	var sphere_m := StandardMaterial3D.new()
	sphere_m.albedo_color = Color(0.84, 0.86, 0.90)
	sphere_m.metallic = 0.78
	sphere_m.roughness = 0.20
	sphere_m.emission_enabled = true
	sphere_m.emission = Color(0.95, 0.84, 0.56)
	sphere_m.emission_energy_multiplier = 0.35
	var spire_red := StandardMaterial3D.new()
	spire_red.albedo_color = Color(0.92, 0.14, 0.10)
	spire_red.emission_enabled = true
	spire_red.emission = Color(1.0, 0.18, 0.12)
	spire_red.emission_energy_multiplier = 2.6

	var shaft := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.bottom_radius = 18.0
	sc.top_radius = 9.0
	sc.height = 250.0
	shaft.mesh = sc
	shaft.position.y = 125.0
	shaft.material_override = concrete
	tower.add_child(shaft)

	var ball := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 28.0
	sp.height = 56.0
	ball.mesh = sp
	ball.position.y = 228.0
	ball.material_override = sphere_m
	tower.add_child(ball)

	var spire := MeshInstance3D.new()
	var spc := CylinderMesh.new()
	spc.bottom_radius = 5.0
	spc.top_radius = 0.8
	spc.height = 145.0
	spire.mesh = spc
	spire.position.y = 320.0
	spire.material_override = concrete
	tower.add_child(spire)

	var beacon := MeshInstance3D.new()
	var bs := SphereMesh.new()
	bs.radius = 4.5
	bs.height = 9.0
	beacon.mesh = bs
	beacon.position.y = 392.0
	beacon.material_override = spire_red
	tower.add_child(beacon)
	active_warn_lamps.append({"node": beacon, "tile": Vector2i(999, 999)})

func _create_beacon(pos: Vector3, col: Color, radius: float, with_arch: bool, sign_key: String = "") -> void:
	var root := Node3D.new()
	root.position = pos
	var ring := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.14
	ring.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(col.r, col.g, col.b, 0.85)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.9
	ring.material_override = mat
	root.add_child(ring)

	if with_arch:
		var arch := MeshInstance3D.new()
		var ab := BoxMesh.new()
		ab.size = Vector3(7.0, 0.55, 0.55)
		arch.mesh = ab
		arch.position = Vector3(0, 4.2, 0)
		arch.material_override = mat
		root.add_child(arch)
	else:
		_build_storefront(root, col)

	# Large illuminated 3D Storefront Signboard right above the entrance!
	if not sign_key.is_empty() and sign_mats.has(sign_key):
		var sign_y := 5.35 if with_arch else 3.65
		var frame := MeshInstance3D.new()
		var fbox := BoxMesh.new()
		fbox.size = Vector3(4.15, 1.56, 0.18)
		frame.mesh = fbox
		frame.position = Vector3(0, sign_y, 0)
		frame.material_override = mm_steel_mat
		frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(frame)

		var qm := QuadMesh.new()
		qm.size = Vector2(4.0, 1.44)
		var zq := 0.10 if with_arch else 0.34
		for z_off in [zq, -zq]:
			var face := MeshInstance3D.new()
			face.mesh = qm
			face.position = Vector3(0, sign_y, z_off)
			if z_off < 0.0:
				face.rotation.y = PI
			face.material_override = sign_mats[sign_key]
			face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(face)
	add_child(root)

func _build_storefront(root: Node3D, col: Color) -> void:
	## Ladenfront statt Glaskasten: Fassade mit Pfeilern, Schaufenstern, Tür und Kollision.
	var W := 7.0
	var H := 4.6
	var D := 0.6
	var mat_wall := StandardMaterial3D.new()
	mat_wall.albedo_color = Color(0.86, 0.80, 0.70)
	mat_wall.roughness = 0.9
	var mat_trim := StandardMaterial3D.new()
	mat_trim.albedo_color = Color(0.22, 0.20, 0.18)
	mat_trim.roughness = 0.6
	var mat_glass := StandardMaterial3D.new()
	mat_glass.albedo_color = Color(col.r, col.g, col.b, 0.40)
	mat_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_glass.emission_enabled = true
	mat_glass.emission = col
	mat_glass.emission_energy_multiplier = 0.9
	# Pfeiler links & rechts, Sturz über der Tür (mit Kollision)
	_storefront_box(root, "PierL", Vector3(-2.225, H * 0.5, 0.0), Vector3(2.55, H, D), mat_wall, true)
	_storefront_box(root, "PierR", Vector3(2.225, H * 0.5, 0.0), Vector3(2.55, H, D), mat_wall, true)
	_storefront_box(root, "Lintel", Vector3(0.0, 3.675, 0.0), Vector3(1.9, 1.85, D), mat_wall, true)
	# Gesims oben, Sockel unten
	_storefront_box(root, "Cornice", Vector3(0.0, H + 0.12, 0.0), Vector3(W + 0.3, 0.24, D + 0.18), mat_trim, false)
	_storefront_box(root, "Plinth", Vector3(0.0, 0.22, D * 0.5 + 0.02), Vector3(W, 0.44, 0.05), mat_trim, false)
	# Leuchtende Schaufenster links und rechts, Glastür in der Mitte
	for sx in [-2.2, 2.2]:
		_storefront_box(root, "Window", Vector3(sx, 1.85, D * 0.5 + 0.02), Vector3(2.05, 1.9, 0.04), mat_glass, false)
	_storefront_box(root, "DoorGlass", Vector3(0.0, 1.375, D * 0.5 + 0.02), Vector3(1.9, 2.75, 0.04), mat_glass, false)

func _storefront_box(root: Node3D, nm: String, pos: Vector3, dim: Vector3, mat: Material, collide: bool) -> void:
	var m := MeshInstance3D.new()
	m.name = nm
	var b := BoxMesh.new()
	b.size = dim
	m.mesh = b
	m.position = pos
	m.material_override = mat
	root.add_child(m)
	if collide:
		_add_box_collider(root, nm + "_Col", pos, dim, 0.0)

func get_nearest_garage(pos: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var best_d := 1e9
	for g in garages:
		var d: float = pos.distance_to(g.pos)
		if d < best_d:
			best_d = d
			best = g
	return best

func get_nearest_shop(pos: Vector3, max_dist: float = 4.2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for s in shops:
		var d: float = pos.distance_to(s.pos)
		if d < best_d:
			best_d = d
			best = s
	return best

func get_all_loaded_roads() -> Array:
	var out: Array = []
	for g in loaded_graphs.values():
		out.append_array(g.roads)
	return out

func get_nearby_roads(focus: Vector3, radius: float) -> Array:
	var out: Array = []
	var limit_sq := (radius + 90.0) * (radius + 90.0)
	for g in loaded_graphs.values():
		for r in g.roads:
			var pts: Array = r.pts
			if pts.is_empty():
				continue
			var mid: Vector3 = pts[pts.size() / 2]
			var p0: Vector3 = pts[0]
			var p1: Vector3 = pts[pts.size() - 1]
			if p0.distance_squared_to(focus) <= limit_sq or mid.distance_squared_to(focus) <= limit_sq or p1.distance_squared_to(focus) <= limit_sq:
				out.append(r)
	return out

func get_all_loaded_sidewalks() -> Array:
	var out: Array = []
	for g in loaded_graphs.values():
		out.append_array(g.sidewalks)
	return out

func get_nearby_sidewalks(focus: Vector3, radius: float) -> Array:
	var out: Array = []
	var limit_sq := (radius + 70.0) * (radius + 70.0)
	for g in loaded_graphs.values():
		for sw in g.sidewalks:
			if sw.size() < 2:
				continue
			var mid: Vector3 = sw[sw.size() / 2]
			var p0: Vector3 = sw[0]
			if p0.distance_squared_to(focus) <= limit_sq or mid.distance_squared_to(focus) <= limit_sq:
				out.append(sw)
	if out.size() < 12:
		for r in get_nearby_roads(focus, radius):
			var pts: Array = r.pts
			if pts.size() >= 2:
				var sw_gen: Array[Vector3] = []
				var off := float(r.width) * 0.5 + 1.35
				for i in range(pts.size()):
					var a: Vector3 = pts[i]
					var b: Vector3 = pts[mini(i + 1, pts.size() - 1)]
					var prev: Vector3 = pts[maxi(i - 1, 0)]
					var d := (b - prev)
					d.y = 0.0
					if d.length() > 0.05:
						var right := Vector3(-d.z, 0.0, d.x).normalized()
						sw_gen.append(a + right * off)
				if sw_gen.size() >= 2:
					out.append(sw_gen)
	return out

func pick_mission_point(preferred_tile_id: String, reference_pos: Vector3, min_dist: float = 160.0, max_dist: float = 1800.0) -> Vector3:
	if tile_by_id.has(preferred_tile_id):
		var cell: Vector2i = tile_by_id[preferred_tile_id]
		var desc: Dictionary = tile_catalog[cell]
		var graph := _load_road_graph(cell, desc)
		var candidates: Array = graph.get("anchors", [])
		candidates.shuffle()
		for a in candidates:
			var d: float = reference_pos.distance_to(a.pos)
			if d >= min_dist and d <= max_dist:
				return a.pos
		if not candidates.is_empty():
			return candidates[0].pos

	var all_anchors: Array = []
	for g in loaded_graphs.values():
		all_anchors.append_array(g.get("anchors", []))
	all_anchors.shuffle()
	for a in all_anchors:
		var d: float = reference_pos.distance_to(a.pos)
		if d >= min_dist:
			return a.pos

	var angle := randf() * TAU
	var dist := randf_range(min_dist, minf(max_dist, 420.0))
	return reference_pos + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
