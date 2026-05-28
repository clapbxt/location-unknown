extends Node2D

@export var camera_name : String = "" 
# example: back, top, left

@onready var interactable: Area2D = $Interactable

func _ready() -> void:
	interactable.interact = _on_interact
	
func _on_interact() -> void:
	interactable.is_interactable = false
	_trigger()
	await get_tree().create_timer(0.2).timeout
	interactable.is_interactable = true

func _trigger() -> void:
	var cur_gui = Global.game_controller.current_gui_scene
	if (cur_gui.name == "world_gui"):
		
		var camera_view = cur_gui.get_node("camera_view")
		if (camera_view):
			
			camera_view.visible = !camera_view.visible
			
			if camera_view.visible:
				print( Global.set_game_state("camera") )
			else:
				print( Global.set_game_state("playing") )
