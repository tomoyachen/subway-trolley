extends Area2D

signal collected(coin: Area2D)

var is_collected: bool = false

func _ready() -> void:
	add_to_group("coins")
	add_to_group("mcp_watch")
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if is_collected or not body is CharacterBody2D:
		return
	is_collected = true
	body.coins_collected += 1
	collected.emit(self)
	queue_free()

func _mcp_state() -> Dictionary:
	# Scalars only — the MCP bridge cannot serialize Vector2.
	return {
		"x": position.x,
		"y": position.y,
		"is_collected": is_collected,
	}
