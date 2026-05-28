extends Control

@export var startup_time : float = 1.5
@export var in_time : float = 0.5
@export var fade_in_time : float = 1.5
@export var pause_time : float = 1.5
@export var fade_out_time : float = 1.5
@export var out_time : float = 0.5
@export var splash_screen_container : Control
@export var skip_label : Label
@export var fade_rect : Node

@export var gui_fade_out : ColorRect

var splash_screens : Array
var first_input = true

func _ready() -> void:
	
	skip_label.modulate.a = 0
	get_screens()
	await get_tree().create_timer(startup_time).timeout
	fade()
	
func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("skip_splash"):
		#get_tree().change_scene_to_packed(load_scene) # DEPRECATED
			fade_out()

func get_screens() -> void:
	splash_screens = splash_screen_container.get_children()
	for screen in splash_screens:
		if screen is TextureRect:
			screen.modulate.a = 0
		if screen is VideoStreamPlayer:
			screen.hide()

func fade() -> void:
	var tween = self.create_tween()
	tween.tween_interval(in_time)
	tween.tween_property(skip_label, "modulate:a", 0.7, fade_in_time)
	
	for screen in splash_screens:
		if screen is VideoStreamPlayer:
			await get_tree().create_timer(in_time).timeout
			screen.show()
			screen.play()
			await screen.finished
			screen.hide()
			await get_tree().create_timer(out_time).timeout
		
		if screen is TextureRect:
			tween = self.create_tween()
			tween.tween_interval(in_time)
			tween.tween_property(screen, "modulate:a", 1.0, fade_in_time)
			tween.tween_interval(pause_time)
			tween.tween_property(screen, "modulate:a", 0.0, fade_out_time)
			tween.tween_interval(out_time)
			await tween.finished
		
	#get_tree().change_scene_to_packed(load_scene) # DEPRECATED
	fade_out()
	
func fade_out() -> void:
	var tween = self.create_tween()
	tween.tween_property(fade_rect, "color:a", 1.0, fade_out_time / 2)
	await tween.finished
	Global.game_controller.change_gui_scene("res://scenes/main_menu.tscn")
	print("Main menu faded into")
