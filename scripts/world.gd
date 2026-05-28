extends Node2D

func _ready() -> void:
	$CanvasModulate.visible = true
	DayManager.day_ended.connect(_on_day_ended)
	DayManager.start_day()

func _on_day_ended(success):
	if success:
		# show "day complete" UI, then:
		DayManager.next_day()
	else:
		pass
		# run ends, show death screen
