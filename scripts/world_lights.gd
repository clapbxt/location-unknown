extends Node2D

var world: Node2D

func _ready() -> void:
	Global.world_lights = self

	for child in get_children():
		if child is not Node2D:
			continue
	
func toggle_light(light_name: String) -> bool:
	if light_name.is_empty():
		print("No ID or Name passed")
		return false
		
	var cur_light : Node2D = get_node(light_name)
	if cur_light:
		cur_light.visible = !cur_light.visible
	
	return true
