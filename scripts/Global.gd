extends Node

var game_controller : GameController
var world_lights : Node2D

var game_state = "main_menu"
# allowed states:
# main_menu, transition, playing, camera

func set_game_state(state: String) -> String:
	game_state = state
	return ("Game State: " + str(game_state))
