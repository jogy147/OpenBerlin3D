extends Node3D
## Stadtstimmen: Passanten in der Nähe sprechen kurze Sprechblasen (Label3D über dem Kopf).
## Ihr Tonfall hängt von der Lage ab: ruhig, nachts, Alarm bei Fahndung, Flucht nach Panik.

const DialogueData = preload("res://scripts/gameplay/dialogue_data.gd")
const BUBBLE_NAME := "SpeechBubble"
const TALK_RADIUS := 13.0
const INTERVAL_MIN := 2.2
const INTERVAL_MAX := 4.6

var traffic_mgr: Node
var _timer := 1.5
var _ctx: Dictionary = {}

func initialize(tm: Node) -> void:
	traffic_mgr = tm

## ctx: {"wanted": int, "night": bool, "focus": Vector3}
func update(delta: float, ctx: Dictionary) -> void:
	_ctx = ctx
	if traffic_mgr == null:
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = randf_range(INTERVAL_MIN, INTERVAL_MAX)
	var focus: Vector3 = ctx.get("focus", Vector3.ZERO)
	var candidates: Array[CharacterBody3D] = []
	for ped in traffic_mgr.pedestrians:
		if is_instance_valid(ped) and not ped.knocked_down and not ped.talking:
			if ped.global_position.distance_to(focus) < TALK_RADIUS:
				candidates.append(ped)
	if candidates.is_empty():
		return
	var ped: CharacterBody3D = candidates[randi() % candidates.size()]
	var fleeing := false
	var idx: int = traffic_mgr.pedestrians.find(ped)
	if idx >= 0 and idx < traffic_mgr.ped_data.size():
		fleeing = float(traffic_mgr.ped_data[idx].get("flee", 0.0)) > 0.0
	say(ped, _pick_line(fleeing), 3.2)

func _pick_line(fleeing: bool) -> String:
	var wanted := int(_ctx.get("wanted", 0))
	if fleeing:
		return DialogueData.flee_line()
	if wanted >= 2:
		return DialogueData.alarm_line()
	if bool(_ctx.get("night", false)) and randf() < 0.5:
		return DialogueData.night_line()
	return DialogueData.calm_line()

## Zeigt eine Sprechblase über dem Passanten. Ersetzt eine laufende Blase.
func say(ped: Node3D, text: String, duration: float = 3.0) -> void:
	if not is_instance_valid(ped):
		return
	var old := ped.get_node_or_null(BUBBLE_NAME)
	if old:
		old.queue_free()
	var label := Label3D.new()
	label.name = BUBBLE_NAME
	label.text = text
	label.font_size = 36
	label.pixel_size = 0.0065
	label.outline_size = 10
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.modulate = Color(1.0, 0.97, 0.88)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = false
	label.double_sided = true
	label.position = Vector3(0, 2.25, 0)
	label.width = 420.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ped.add_child(label)
	var tw := label.create_tween()
	tw.tween_interval(duration)
	tw.tween_property(label, "modulate:a", 0.0, 0.5)
	tw.tween_callback(label.queue_free)

## Lässt den nächsten Passanten bei [origin] eine Zeile sagen (z. B. Zeuge ruft 110).
func say_nearest(origin: Vector3, text: String, radius: float = 26.0) -> void:
	if traffic_mgr == null:
		return
	var best: Node3D = null
	var best_d := radius
	for ped in traffic_mgr.pedestrians:
		if is_instance_valid(ped) and not ped.knocked_down:
			var d: float = ped.global_position.distance_to(origin)
			if d < best_d:
				best_d = d
				best = ped
	if best:
		say(best, text, 4.0)
