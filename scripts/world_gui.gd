extends CanvasLayer

@export var fps_label : Label
@export var fade_rect : ColorRect

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	fps_label.text = "FPS : " + str(Engine.get_frames_per_second())
	fade_rect.material.set_shader_parameter("height", 1.0)
	var tween = create_tween()
	tween.tween_property(fade_rect.material, "shader_parameter/height", -1.0, 1.0)
	await tween.finished
# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	pass

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug2"):
		debug_fps()
func _fps_update() -> void:
	fps_label.text = "FPS : " + str(Engine.get_frames_per_second())

func debug_fps() -> void:
	print("Max FPS: " + str(Engine.max_fps))
	print("Max steps per frame: " + str(Engine.max_physics_steps_per_frame))
	print("Vysync: " + str(DisplayServer.window_get_vsync_mode(0)))
