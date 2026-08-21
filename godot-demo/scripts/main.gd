extends Node2D

const COIN_POSITIONS: Array[Vector2] = [
	Vector2(120, 90),
	Vector2(520, 90),
	Vector2(120, 270),
	Vector2(520, 270),
	Vector2(320, 180),
]

@export var coin_scene: PackedScene

var score: int = 0

@onready var _score_label: Label = $UI/ScoreLabel

func _ready() -> void:
	add_to_group("mcp_watch")
	_spawn_coins()
	_refresh_label()

func _spawn_coins() -> void:
	for coin_position in COIN_POSITIONS:
		var coin := coin_scene.instantiate() as Area2D
		coin.position = coin_position
		coin.collected.connect(_on_coin_collected)
		$Coins.add_child(coin)

func _on_coin_collected(_coin: Area2D) -> void:
	score += 1
	_refresh_label()
	if score == COIN_POSITIONS.size():
		_score_label.text = "All %d coins collected!" % score

func _refresh_label() -> void:
	_score_label.text = "Coins: %d / %d" % [score, COIN_POSITIONS.size()]

func _mcp_state() -> Dictionary:
	return {
		"score": score,
		"total_coins": COIN_POSITIONS.size(),
		"coins_remaining": get_tree().get_nodes_in_group("coins").size(),
	}
