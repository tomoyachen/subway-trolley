extends Area3D

## A person strung up on the overhead frame. Gameplay-wise this is the "do NOT
## jump" obstacle: the hitbox sits above the grounded train's roof, so it only
## connects if the player is airborne.
##
## It used to be a plain yellow sign. Making it a body keeps both obstacle types
## thematically the same thing and removes the one prop in the scene that was
## invented rather than dictated by the premise.

const BODY_SCALE: float = 1.45
## Matches the hitbox centre in gantry.tscn.
const HANG_HEIGHT: float = 2.45

## An impact tears the whole thing down. Two pieces fly, not one: the timber
## frame (with the rope strand still attached to it) and the body it was holding.
## Tuned so the frame lumbers and the body snaps away, which reads as the rope
## letting go rather than everything being one rigid prop.
const FRAME_LAUNCH_UP: float = 6.0
const FRAME_FORWARD_BOOST: float = 4.0
const FRAME_SPIN: float = 3.4
const BODY_LAUNCH_UP: float = 11.0
const BODY_FORWARD_BOOST: float = 8.0
const BODY_SIDE: float = 4.5
const BODY_SPIN: float = 12.0
const FALL: float = 26.0
## Debris flies AWAY from the camera, so it never satisfies Main's "scrolled
## past the train" despawn rule and needs its own lifetime.
const STRUCK_LIFETIME: float = 1.8

## The frame is down. Separate from body_struck: the person can be torn off while
## the timber still stands, and then the posts remain a hazard.
var struck: bool = false
var body_struck: bool = false

var _frame_velocity: Vector3 = Vector3.ZERO
var _frame_spin: Vector3 = Vector3.ZERO
var _body_velocity: Vector3 = Vector3.ZERO
var _body_spin: Vector3 = Vector3.ZERO
var _struck_for: float = 0.0

@onready var _body: Node3D = $Body
@onready var _frame: Node3D = $Frame

## Radius of the strands tying the body to the beam. Matched by eye to the
## rings' own tube so it reads as the same rope.
const STRAND_RADIUS: float = 0.045

func _ready() -> void:
	PersonBody.build(_body, BODY_SCALE, randi())
	_hang_from_beam()

## Without these the body simply floats under the frame. Every rope ring gets a
## vertical strand up to the underside of the beam, so the load path is visible.
## Positions are read from the actual ring and beam geometry rather than
## hard-coded, so retuning either one keeps the strands attached.
func _hang_from_beam() -> void:
	var rings := _body.get_node("Character/Rope").get_children()
	if rings.is_empty():
		return
	# One strand only, from the ring nearest the neck — the body wears three
	# bands, but it hangs from a single rope.
	var highest: MeshInstance3D = rings[0]
	for ring in rings:
		if (ring as Node3D).global_position.y > highest.global_position.y:
			highest = ring
	rings = [highest]
	var beam := $Frame/Beam as MeshInstance3D
	var beam_underside: float = beam.position.y - (beam.mesh as BoxMesh).size.y * 0.5

	var mesh := CylinderMesh.new()
	mesh.top_radius = STRAND_RADIUS
	mesh.bottom_radius = STRAND_RADIUS
	mesh.radial_segments = 6
	mesh.rings = 1

	var to_local: Transform3D = global_transform.affine_inverse()
	for ring in rings:
		var node := ring as MeshInstance3D
		# The ring's bounds in THIS node's space, so the strand meets its top.
		var bounds: AABB = (to_local * node.global_transform) * node.get_aabb()
		var top: float = bounds.end.y
		var length: float = beam_underside - top
		if length <= 0.01:
			continue
		var strand := MeshInstance3D.new()
		strand.mesh = mesh
		strand.material_override = PersonBody.rope_material()
		# CylinderMesh runs along its own Y, which is already vertical here.
		strand.scale = Vector3(1.0, length / mesh.height, 1.0)
		strand.position = Vector3(
			bounds.position.x + bounds.size.x * 0.5,
			top + length * 0.5,
			bounds.position.z + bounds.size.z * 0.5)
		# Parented to the frame, not to this node: the rope belongs to the
		# structure, so when the gantry is knocked down the strand goes with it.
		_frame.add_child(strand)

## An impact brings the whole structure down. The frame and its rope go one way,
## the body another, both tumbling — so the rope visibly lets go of the person
## rather than the entire prop sliding away as one rigid object.
##
## `world_speed` is how fast the world is scrolling: debris has to outrun the
## train, not merely stop, or it appears to hang in front of it.
## A POST went under the train: the whole structure comes down, and whoever was
## roped to it comes down with it. Returns true if THIS call is what flung the
## body, so a person already torn off by an earlier clip is not charged twice.
func strike(world_speed: float) -> bool:
	if struck:
		return false
	struck = true
	# Godot refuses to flip monitorable during signal emission.
	set_deferred("monitorable", false)
	_frame_velocity = Vector3(
		randf_range(-1.5, 1.5), FRAME_LAUNCH_UP, -(world_speed + FRAME_FORWARD_BOOST))
	_frame_spin = Vector3(
		randf_range(-1.0, 1.0), randf_range(-0.4, 0.4), randf_range(-1.0, 1.0)
	).normalized() * FRAME_SPIN
	if body_struck:
		return false
	_fling_body(world_speed)
	return true

## Only the PERSON was hit — the train went over the top and never touched a
## post. The timber stays standing, and its posts stay dangerous; the body is
## torn off the rope. Returns true if this call is what flung it.
func strike_body(world_speed: float) -> bool:
	if body_struck:
		return false
	# Only the body's own area stops monitoring. The frame is untouched, so
	# clipping a post afterwards must still register.
	var hanging := get_node_or_null("Hanging") as Area3D
	if hanging != null:
		hanging.set_deferred("monitorable", false)
	_fling_body(world_speed)
	return true

func _fling_body(world_speed: float) -> void:
	body_struck = true
	_body_velocity = Vector3(
		randf_range(-BODY_SIDE, BODY_SIDE), BODY_LAUNCH_UP,
		-(world_speed + BODY_FORWARD_BOOST))
	_body_spin = Vector3(
		randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)
	).normalized() * BODY_SPIN

## The two pieces animate INDEPENDENTLY, because they can be knocked loose
## independently. A body-only hit leaves the timber standing, and a standing
## frame must keep scrolling and despawning like any other obstacle instead of
## deleting itself on the debris timer.
func _physics_process(delta: float) -> void:
	if struck:
		_struck_for += delta
		if _struck_for >= STRUCK_LIFETIME:
			queue_free()
			return
		_frame_velocity.y -= FALL * delta
		_frame.position += _frame_velocity * delta
		_frame.rotation += _frame_spin * delta
	if not body_struck:
		return
	_body_velocity.y -= FALL * delta
	_body.position += _body_velocity * delta
	_body.rotation += _body_spin * delta
