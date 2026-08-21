extends Area3D

## Shared behaviour for the power-ups. They only need to look collectable and
## refuse to be taken twice; what they DO lives in Main, which owns the timers.

const SPIN_DEGREES_PER_SEC: float = 95.0
const BOB_HEIGHT: float = 0.11
const BOB_HZ: float = 1.3

var _taken: bool = false
var _elapsed: float = 0.0
var _spin_home_y: float = 0.0

@onready var _spin: Node3D = $Spin

func _ready() -> void:
	_spin_home_y = _spin.position.y

func _process(delta: float) -> void:
	if _taken:
		return
	_elapsed += delta
	_spin.rotate_y(deg_to_rad(SPIN_DEGREES_PER_SEC * delta))
	_spin.position.y = _spin_home_y + sin(_elapsed * BOB_HZ * TAU) * BOB_HEIGHT

## Claims the pickup. Returns false if it was already claimed — the train's Area
## can report the same overlap twice, and monitorable can only be cleared with
## set_deferred from inside a signal callback, so the guard has to be here.
func take() -> bool:
	if _taken:
		return false
	_taken = true
	set_deferred("monitorable", false)
	queue_free()
	return true
