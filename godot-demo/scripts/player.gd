extends CharacterBody2D

## How fast the player moves, in pixels per second.
@export var speed: float = 180.0

var coins_collected: int = 0

func _ready() -> void:
	# Lets godot_runtime_state pick this node up without a screenshot.
	add_to_group("mcp_watch")

func _physics_process(_delta: float) -> void:
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	velocity = direction * speed
	move_and_slide()

## Reported verbatim by the MCP runtime_state digest.
func _mcp_state() -> Dictionary:
	# Scalars only — the MCP bridge cannot serialize Vector2.
	return {
		"x": position.x,
		"y": position.y,
		"velocity_x": velocity.x,
		"velocity_y": velocity.y,
		"speed": speed,
		"coins_collected": coins_collected,
	}
