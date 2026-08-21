extends Area3D

## ONE person tied across the rails, worth one life.
##
## This used to be a group node with a single shared hitbox, which meant
## clipping the edge of a three-person row cost all three lives. Each person
## now carries their own hitbox, so damage matches how many bodies the train
## actually went over — and swerving out mid-row costs only what you already hit.
## That is also what makes the trolley problem playable rather than decorative:
## "hit one instead of three" is a move you can actually execute.

const BODY_SCALE: float = 1.45

## Cosmetic launch values.
##
## The launch has to be expressed RELATIVE TO THE WORLD SCROLL, not as a fixed
## velocity. The train is stationary and the world moves toward it at `speed`,
## so a body given a plain +Z shove inherits that scroll on top and rockets
## BACKWARDS past the camera — which is what the first version did and looked
## wrong. To appear thrown forward, its own velocity must beat the scroll:
## own.z = -(speed + FORWARD_BOOST) leaves a net FORWARD_BOOST m/s up-track
## regardless of how fast the run has got.
const LAUNCH_UP: float = 12.0
const FORWARD_BOOST: float = 9.0
const LAUNCH_SIDE: float = 4.0
const SPIN_SPEED: float = 11.0
const FALL: float = 26.0
## Bodies now fly AWAY from the camera, so they never satisfy Main's
## "scrolled past the train" despawn rule. They need their own lifetime.
const STRUCK_LIFETIME: float = 1.6

var struck: bool = false

var _velocity: Vector3 = Vector3.ZERO
var _spin: Vector3 = Vector3.ZERO
var _struck_for: float = 0.0

@onready var _body: Node3D = $Body

func _ready() -> void:
	# Cosmetic only, so the global RNG is correct here: it must not consume
	# draws from Main's seeded layout RNG.
	PersonBody.build(_body, BODY_SCALE, randi())

## Called by Main once the hit has been counted. Cosmetic only; the area stops
## being monitorable so a tumbling body cannot register a second hit.
## `world_speed` is how fast the world is currently scrolling — see FORWARD_BOOST.
func strike(world_speed: float) -> void:
	if struck:
		return
	struck = true
	# Godot refuses to flip monitorable during signal emission — a direct
	# assignment fails with "Function blocked during in/out signal" and the
	# double-hit guard silently does nothing.
	set_deferred("monitorable", false)
	_velocity = Vector3(
		randf_range(-LAUNCH_SIDE, LAUNCH_SIDE),
		LAUNCH_UP,
		-(world_speed + FORWARD_BOOST))
	_spin = Vector3(
		randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
	).normalized() * SPIN_SPEED

func _physics_process(delta: float) -> void:
	if not struck:
		return
	_struck_for += delta
	_velocity.y -= FALL * delta
	position += _velocity * delta
	rotation += _spin * delta
	if _struck_for >= STRUCK_LIFETIME:
		queue_free()
