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
		"top": 0.5183, "wide": 1.0688, "deep": 1.0303, "scale": 1.50,
		"jumpable": true, "damage": 1},
	{"scene": preload("res://assets/kenney/nature/rock_tallA.glb"),
		"top": 0.9459, "wide": 0.9831, "deep": 0.6832, "scale": 3.00,
		"jumpable": false, "damage": 2},
]

## `scale` is per model because the two rocks are meant to be answered
## DIFFERENTLY, even though they cost the same life.
##
## Height decides how much of the jump arc the train spends above an obstacle, so
## height is what makes a rock jumpable or not:
##
##   rock_largeD  1.50 -> drawn 0.78 high, 7.8 frames of slack at base speed.
##                Clearable, so a boulder in the lane you are committed to is
##                never unavoidable damage — but this is NEAR THE CEILING. The bar
##                is 7 frames and 1.6 would fall under it, so this one cannot grow
##                much further without becoming a second go-around rock.
##   rock_tallA   3.00 -> drawn 2.84 high, half again the train's 1.90 roof.
##                -8.2 frames at base speed, so at the start of a run it is
##                answered by the lever rather than the jump — the same grammar
##                the gantry already uses. Fair because a row never fills all
##                three lanes, so a clear lane always exists.
##
##                IT OPENS UP AT SPEED, and that is intended. Airtime does not
##                change with speed but the Z overlap shrinks, so by 240 km/h the
##                slack is +12.2 frames and the same rock can be cleared. Reaching
##                that speed takes 12.5km, so it reads as a skill ceiling: the
##                obstacle you could only steer around early is one you can jump
##                once the run has gone far enough. The test prints both numbers
##                and only holds the BASE_SPEED half, because that is the end
##                where the player has no other answer available.
##                It is nearly as wide as a lane (2.95 drawn against 3.0 spacing)
##                and spills onto the neighbouring track visually. It still cannot
##                HIT a train there — the probe checks the real bound (lane
##                spacing minus the train's half width) rather than a lane's width.
##
## `jumpable` states which of the two a model is, so the geometry probe can hold
## each to the right bar instead of one bar that would have to be wrong for one of
## them. Both roles are asserted: the flat one must clear 7 frames, the tall one
## must NOT, or it has quietly become another jumpable rock.
##
## `damage` follows from the role. The flat one costs a life like anything else
## solid; the upright one costs TWO, because failing to answer it means failing to
## do the one thing that answers it. Out of five, that makes a tall rock the most
## expensive mistake in the game — which is the point of it being unmistakably the
## biggest thing on the track.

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

## Lives this rock takes, read by Main. Per model, not per class: see MODELS.
var damage: int = 1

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
	damage = int(data["damage"])
	var scale_factor: float = float(data["scale"])
	model.scale = Vector3.ONE * scale_factor
	var turn: float = randf() * TAU
	model.rotation.y = turn
	var stone := StandardMaterial3D.new()
	stone.albedo_color = STONE_COLOR
	stone.roughness = 0.9
	_body.add_child(model)
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = stone
	_add_shape(data, scale_factor, turn)

## The hitbox is built per instance from the model's own measurements, and TURNED
## WITH IT. A box that stayed axis-aligned while the rock spun would be wider
## than the rock whenever the two disagreed — for the narrow models that is a
## third of a metre of air on each side.
func _add_shape(data: Dictionary, scale_factor: float, turn: float) -> void:
	var height: float = float(data["top"]) * scale_factor
	var box := BoxShape3D.new()
	box.size = Vector3(
		maxf(float(data["wide"]) * scale_factor - HITBOX_INSET * 2.0, 0.1),
		# Spans the railhead to the drawn top. The buried skirt is left out.
		maxf(height - HITBOX_INSET, 0.1),
		maxf(float(data["deep"]) * scale_factor - HITBOX_INSET * 2.0, 0.1))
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
