extends Control

@export_group("GUI Pages")
@export var credits_ui : Node
@export var settings_ui : Node

@export_group("Scenes")
@export var world_scene : String
@export var world_gui_scene : String

@export var fade_rect : ColorRect

func _ready() -> void:
	settings_ui.hide()
	credits_ui.hide()
	fade_rect.material.set_shader_parameter("height", -1.0)

func _process(_delta: float) -> void:
	pass


func _on_exit_button_pressed() -> void:
	get_tree().quit()


func _credits_button() -> void:
	credits_ui.show()
func _exit_credits_button() -> void:
	credits_ui.hide()


func _settings_button() -> void:
	settings_ui.show()
func _exit_settings() -> void:
	settings_ui.hide()


func _play_button() -> void:
	print( "Starting game" )
	print( Global.set_game_state("transition") )
	
	var tween = create_tween()
	tween.tween_property(fade_rect.material, "shader_parameter/height", 1.0, 1.0)
	await tween.finished
	
	Global.game_controller.change_gui_scene(world_gui_scene)
	Global.game_controller.change_2d_scene(world_scene)
	
	print( Global.set_game_state("playing") )
	
