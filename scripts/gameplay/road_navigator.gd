extends RefCounted
## Lightweight OSM Road-Network Spatial Graph & A* Pathfinder for OpenBerlin3D 0.3.
## Powers real turn-by-turn GTA GPS routes (Minimap + Fullscreen Map) AND Police road pursuit!

const QUANT := 10.0 # Merge road vertices within 10m into clean intersections

var nodes: Dictionary = {}       # Vector2i -> Vector3 (world pos)
var adj: Dictionary = {}         # Vector2i -> Array[Vector2i]
var last_tile_sig := ""

func sync_from_world(world_mgr: Node3D) -> void:
	if world_mgr == null:
		return
	var keys: Array = world_mgr.loaded_graphs.keys()
	keys.sort()
	var sig := str(keys)
	if sig == last_tile_sig and not nodes.is_empty():
		return
	last_tile_sig = sig
	nodes.clear()
	adj.clear()

	for g in world_mgr.loaded_graphs.values():
		for r in g.roads:
			var pts: Array = r.pts
			if pts.size() < 2:
				continue
			var prev_key := _add_node(pts[0])
			# Sample along road polyline (every point for short segments)
			for i in range(1, pts.size()):
				var cur_key := _add_node(pts[i])
				if cur_key != prev_key:
					_connect(prev_key, cur_key)
					prev_key = cur_key

func _quant(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / QUANT), roundi(p.z / QUANT))

func _add_node(p: Vector3) -> Vector2i:
	var k := _quant(p)
	if not nodes.has(k):
		nodes[k] = Vector3(p.x, 0.12, p.z)
		adj[k] = []
	return k

func _connect(a: Vector2i, b: Vector2i) -> void:
	var la: Array = adj[a]
	if not la.has(b):
		la.append(b)
	var lb: Array = adj[b]
	if not lb.has(a):
		lb.append(a)

func _nearest_node(pos: Vector3) -> Variant:
	var best_k: Variant = null
	var best_d := 1e12
	var base := _quant(pos)
	# Fast local ring search first
	for r in range(0, 9):
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if abs(dx) != r and abs(dz) != r:
					continue
				var k := Vector2i(base.x + dx, base.y + dz)
				if nodes.has(k):
					var d := pos.distance_squared_to(nodes[k])
					if d < best_d:
						best_d = d
						best_k = k
		if best_k != null:
			return best_k
	# Fallback global scan across loaded tiles
	for k in nodes.keys():
		var d := pos.distance_squared_to(nodes[k])
		if d < best_d:
			best_d = d
			best_k = k
	return best_k

func find_route(from_pos: Vector3, to_pos: Vector3, max_expansions: int = 380) -> PackedVector3Array:
	var route := PackedVector3Array()
	if nodes.is_empty():
		route.append(from_pos)
		route.append(to_pos)
		return route

	var start_k = _nearest_node(from_pos)
	var goal_k = _nearest_node(to_pos)
	if start_k == null or goal_k == null or start_k == goal_k:
		route.append(from_pos)
		route.append(to_pos)
		return route

	var goal_pos: Vector3 = nodes[goal_k]
	var open_list: Array[Vector2i] = [start_k]
	var in_open: Dictionary = {start_k: true}
	var closed: Dictionary = {}
	var came_from: Dictionary = {}
	var g_score: Dictionary = {start_k: 0.0}
	var f_score: Dictionary = {start_k: nodes[start_k].distance_to(goal_pos)}

	var best_reached: Vector2i = start_k
	var best_h: float = nodes[start_k].distance_to(goal_pos)
	var expansions := 0

	while not open_list.is_empty() and expansions < max_expansions:
		expansions += 1
		var cur_idx := 0
		var cur_k: Vector2i = open_list[0]
		var cur_f: float = f_score.get(cur_k, 1e12)
		for i in range(1, open_list.size()):
			var fk: float = f_score.get(open_list[i], 1e12)
			if fk < cur_f:
				cur_f = fk
				cur_k = open_list[i]
				cur_idx = i

		open_list.remove_at(cur_idx)
		in_open.erase(cur_k)
		closed[cur_k] = true

		if cur_k == goal_k:
			best_reached = cur_k
			break

		var cur_pos: Vector3 = nodes[cur_k]
		var h_now := cur_pos.distance_to(goal_pos)
		if h_now < best_h:
			best_h = h_now
			best_reached = cur_k

		for nb in adj.get(cur_k, []):
			if closed.has(nb):
				continue
			var nb_pos: Vector3 = nodes[nb]
			var tent_g: float = float(g_score[cur_k]) + cur_pos.distance_to(nb_pos)
			if tent_g < float(g_score.get(nb, 1e12)):
				came_from[nb] = cur_k
				g_score[nb] = tent_g
				f_score[nb] = tent_g + nb_pos.distance_to(goal_pos) * 1.15
				if not in_open.has(nb):
					open_list.append(nb)
					in_open[nb] = true

	# Reconstruct path
	var rev: Array[Vector3] = []
	var walk_k: Vector2i = best_reached
	while came_from.has(walk_k):
		rev.append(nodes[walk_k])
		walk_k = came_from[walk_k]
	rev.append(nodes[start_k])
	rev.reverse()

	route.append(from_pos)
	for p in rev:
		route.append(p)
	if best_reached == goal_k or rev.size() > 1:
		route.append(to_pos)
	return route
