extends Area3D

## A boulder on the rails. The one obstacle that costs the train HP.
##
## People no longer damage the train at all — they cost conscience. That split is
## the whole point: the rock is what can end the run, so the trolley problem is
## never "avoid the row or die", it is "you can survive either way, choose who
## goes under the wheels".

## Which rock from Kenney's Nature Kit. Swappable: every model in that pack sits
## on its own base at local y = 0, so any of them drops in here. rock_largeD
## reads clearest at gameplay distance — the tall ones look like standing stones
## and the small ones are easy to miss.
const MODEL := preload("res://assets/kenney/nature/rock_largeD.glb")

## The Nature Kit models are untextured and ship with a 'dirt' surface (sandy
## orange) and a 'grass' surface (mint green) — a grass-topped boulder, which on
## railway ballast reads as scenery rather than an obstacle. All surfaces share
## one vertex cloud, so a single material_override recolours the lot.
const STONE_COLOR := Color(0.46, 0.47, 0.5)

## Chosen so the boulder is about as tall as a person lying across the rails
## (0.738 against 0.725). Height is what a jump has to clear, so matching the two
## keeps one timing window for every ground obstacle instead of two.
const ROCK_SCALE: float = 1.3

## Cosmetic launch, in the same relative-to-scroll terms as victim.gd: the world
## moves toward a stationary train, so own.z must beat the scroll to read as
## thrown forward. Heavier and less lively than a body — a rock tumbles, it does
## not fly.
const LAUNCH_UP: float = 7.0
const FORWARD_BOOST: float = 5.0
const LAUNCH_SIDE: float = 3.0
const SPIN_SPEED: float = 6.0
const FALL: float = 26.0
const STRUCK_LIFETIME: float = 1.6

var struck: bool = false

var _velocity: Vector3 = Vector3.ZERO
var _spin: Vector3 = Vector3.ZERO
var _struck_for: float = 0.0

@onready var _body: Node3D = $Body

func _ready() -> void:
	var model: Node3D = MODEL.instantiate()
	model.scale = Vector3.ONE * ROCK_SCALE
	# Cosmetic, so the global RNG is correct: drawing from Main's seeded layout
	# RNG here would make rng_seed stop reproducing a run.
	model.rotation.y = randf() * TAU
	var stone := StandardMaterial3D.new()
	stone.albedo_color = STONE_COLOR
	stone.roughness = 0.9
	_body.add_child(model)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = stone

## Called by Main once the hit has been counted. Cosmetic only; the area stops
## being monitorable so a tumbling rock cannot register a second hit.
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
