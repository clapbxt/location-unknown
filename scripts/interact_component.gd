extends Node2D

var interact_label
var current_interactions : Array = []
var can_interact : bool = true
func _ready() -> void:
	interact_label = Global.game_controller.current_gui_scene.get_node("InteractLabel")

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and can_interact:
		if current_interactions:
			can_interact = false
			await current_interactions[0].interact.call()
			can_interact = true

func _process(delta: float) -> void:
	if current_interactions:
		current_interactions.sort_custom(_sort_by_nearest)
		if current_interactions[0].is_interactable:
			interact_label.text = current_interactions[0].interact_name
			interact_label.show()
	else:
		interact_label.hide()

func _sort_by_nearest(area1, area2) -> bool:
	var area1_dist = global_position.distance_to(area1.global_position)
	var area2_dist = global_position.distance_to(area2.global_position)
	return area1_dist < area2_dist
	
func _interact_range_entered(area: Area2D) -> void:
	current_interactions.push_back(area)

func _interact_range_area_exited(area: Area2D) -> void:
	current_interactions.erase(area)
