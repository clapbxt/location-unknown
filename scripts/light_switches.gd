extends Node


@export var bunks : Area2D

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

func _on_bunks_area_shape_entered(area: Area2D) -> void:
	print(area)
	if area.name == "interact_area":
		bunks.get_node("label").show()


func _on_bunks_area_shape_exited(area: Area2D) -> void:
	print(area.name)
	if area.name == "interact_area":
		bunks.get_node("label").hide()
