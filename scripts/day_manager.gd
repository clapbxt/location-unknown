extends Node

signal day_ended(success: bool)
signal quota_updated(current: float, required: float)

var day: int = 1
var quota_required: float = 100.0
var quota_filled: float = 0.0
var day_duration: float = 300.0  # seconds, tune this
var time_remaining: float = day_duration

var day_active: bool = false

func start_day():
	time_remaining = day_duration
	day_active = true

func _process(delta):
	if not day_active: return
	time_remaining -= delta
	if time_remaining <= 0:
		end_day()

func feed_hatch(value: float):
	quota_filled += value
	emit_signal("quota_updated", quota_filled, quota_required)

func end_day():
	day_active = false
	var success = quota_filled >= quota_required
	emit_signal("day_ended", success)

func next_day():
	day += 1
	quota_required *= 1.3  # scales each day, tune this
	quota_filled = 0.0
	start_day()
