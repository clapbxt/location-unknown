extends Node2D

@export var light_name : String = "" 
# example: bunks
# used to toggle lights via light manager and shadow manager

@onready var interactable: Area2D = $Interactable

func _ready() -> void:
	interactable.interact = _on_interact
	
func _on_interact() -> void:
	interactable.is_interactable = false
	_trigger()
	await get_tree().create_timer(0.2).timeout
	interactable.is_interactable = true

func _trigger() -> void:
	Global.world_lights.toggle_light(light_name)
