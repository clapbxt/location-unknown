# item.gd
extends Node2D

@export var data: ItemData
@onready var interactable = $Interactable

func _ready():
	$Sprite2D.texture = data.texture
	interactable.interact_name = data.item_name
	interactable.interact = _on_interact
	$Interactable/CollisionShape2D.shape.radius = data.radius

func _on_interact():
	interactable.is_interactable = false
	InventoryManager.add_item(data)
	queue_free()
