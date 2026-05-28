# Inventory.gd
extends Node

signal inventory_changed

var items: Array[ItemData] = []

func add_item(data: ItemData):
	items.append(data)
	emit_signal("inventory_changed")

func remove_item(data: ItemData):
	items.erase(data)
	emit_signal("inventory_changed")

func get_total_value() -> float:
	var total = 0.0
	for item in items:
		total += item.value
	return total
