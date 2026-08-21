class_name Rock
extends Area3D

## A boulder on the rails. The one obstacle that costs the train HP.
##
## People no longer damage the train at all — they cost conscience. That split is
## the whole point: the rock is what can end the run, so the trolley problem is
## never "avoid the row or die", it is "you can survive either way, choose who
## goes under the wheels".

## The rock pool. Every entry costs the same single life — that is the only thing
## deliberately NOT distinguished. Each one keeps its own real size and therefore
## its own hitbox, so a tall rock is genuinely a taller obstacle to clear.
##
## Sizes are MEASURED IN-ENGINE at scale 1, not read from the glTF header, which
## disagrees: these models carry a 0.05 skirt below their own origin, so a rock
## placed at y=0 sits slightly sunk into the ballast — which is what makes it look
## bedded in rather than dropped on. `top` is the drawn height ABOVE y=0, and it
## is what the hitbox height is built from; the buried skirt must not be included
## or every rock would collide below the railhead.
##
## Any model from the pack can be added: 30 rocks, all built on their own base.
## Re-measure `top`/`wide`/`deep` when adding one — tests read these numbers.
const MODELS: Array[Dictionary] = [
	{"scene": preload("res://assets/kenney/nature/rock_largeD.glb"),
		"top": 0.5183, "wide": 1.0688, "deep": 1.0303},
	{"scene": preload("res://assets/kenney/nature/rock_tallA.glb"),
		"top": 0.9459, "wide": 0.9831, "deep": 0.6832},
]

## ONE uniform scale for the whole pack, chosen as the LARGEST value at which
## every model still clears the 7-frame jump bar.
##
## The binding model is rock_tallA. Height decides how much of the jump arc the
## train spends above an obstacle, so the tall rock sets the limit for all of
## them: at 1.30 it stands 1.185 high and leaves only 6.6 frames of slack at base
## speed, which is not a window a player can hit at 60Hz. 1.18 puts it at 1.116
## and back over the bar, while still being drawn to roughly 1.65x the flat
## boulder's 0.612 — clearly the tall one, which is the point of it being in the
## pool at all.
##
## Two rejected alternatives, recorded because the numbers matter:
##   * 1.05 cleared the bar comfortably but came out NARROWER than the flat
##     boulder, so the tall rock read as the smaller rock
##   * scaling height and footprint separately fixed the look, but that is
##     per-axis machinery to maintain for one model, and it buried the trade-off
##     rather than resolving it
const ROCK_SCALE: float = 1.18

## How far inside the drawn silhouette the hitbox sits, per side. An obstacle
## whose hitbox exceeds its visual stops the train on air, and at this size a few
## centimetres of forgiveness is invisible.
const HITBOX_INSET: float = 0.045

## The Nature Kit models are untextured and ship with a 'dirt' surface (sandy
## orange) and a 'grass' surface (mint green) — a grass-topped boulder, which on
## railway ballast reads as scenery rather than an obstacle. All surfaces share
## one vertex cloud, so a single material_override recolours the lot.
const STONE_COLOR := Color(0.46, 0.47, 0.5)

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

## Which model to build. -1 picks one at random, which is what gameplay does;
## tests pin it so every entry in the pool can be measured.
@export var model_index: int = -1

var struck: bool = false

var _velocity: Vector3 = Vector3.ZERO
var _spin: Vector3 = Vector3.ZERO
var _struck_for: float = 0.0

@onready var _body: Node3D = $Body

func _ready() -> void:
	# Cosmetic, so the global RNG is correct here: which rock appears and how it
	# is turned affect nothing, and drawing from Main's seeded layout RNG would
	# make rng_seed stop reproducing a run.
	var index: int = model_index if model_index >= 0 else randi() % MODELS.size()
	var data: Dictionary = MODELS[index % MODELS.size()]
	var model: Node3D = (data["scene"] as PackedScene).instantiate()
	model.scale = Vector3.ONE * ROCK_SCALE
	var turn: float = randf() * TAU
	model.rotation.y = turn
	var stone := StandardMaterial3D.new()
	stone.albedo_color = STONE_COLOR
	stone.roughness = 0.9
	_body.add_child(model)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = stone
	_add_shape(data, turn)

## The hitbox is built per instance from the model's own measurements, and TURNED
## WITH IT. A box that stayed axis-aligned while the rock spun would be wider
## than the rock whenever the two disagreed — for the narrow models that is a
## third of a metre of air on each side.
func _add_shape(data: Dictionary, turn: float) -> void:
	var height: float = float(data["top"]) * ROCK_SCALE
	var box := BoxShape3D.new()
	box.size = Vector3(
		maxf(float(data["wide"]) * ROCK_SCALE - HITBOX_INSET * 2.0, 0.1),
		# Spans the railhead to the drawn top. The buried skirt is left out.
		maxf(height - HITBOX_INSET, 0.1),
		maxf(float(data["deep"]) * ROCK_SCALE - HITBOX_INSET * 2.0, 0.1))
	var shape := CollisionShape3D.new()
	shape.name = "Shape"
	shape.shape = box
	shape.position = Vector3(0.0, box.size.y * 0.5, 0.0)
	shape.rotation.y = turn
	add_child(shape)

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
