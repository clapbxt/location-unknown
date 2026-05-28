extends CharacterBody2D

@export var speed : int = 300
@export var accel : int = 2000
@export var friction : int = 2500
@export var rotation_speed : float = 4.0
@export var player_sprite : AnimatedSprite2D

@export var flashlight : Node2D
var world : Node2D
var light_id : int

func _ready() -> void:
	world = get_parent()


func _physics_process(delta: float) -> void:
	move(delta)


func move(delta: float) -> void:
	
	if Global.game_state != "playing":
		player_sprite.stop()
		
		return
		
	var move_input = Input.get_axis("move_forward", "move_back")
	var turn_input = Input.get_axis("move_left", "move_right")
	
	rotation += turn_input * rotation_speed * delta
	
	var forward = Vector2.UP.rotated(rotation)
	
		
	if move_input != 0:
		velocity = velocity.move_toward(-forward * move_input * speed, accel * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, friction * delta)
	
	# Animation
	if move_input != 0:
		player_sprite.play("walking")
	else:
		player_sprite.set_frame_and_progress(0, 0)
		player_sprite.stop()
	
	move_and_slide()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("flashlight"):
		flashlight.visible = !flashlight.visible
		
	await get_tree().create_timer(0.3).timeout
