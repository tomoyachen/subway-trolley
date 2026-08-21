extends Node3D

## The figure at the switch stand, bottom-left of the screen. This is the actual
## trolley problem: the player is not dodging, they are throwing a lever and
## choosing who the train hits.
##
## The lever angle maps to the CURRENT LANE rather than flicking and returning,
## so it doubles as a lane indicator — a real interlocking lever stays where you
## put it.
##
## He faces AWAY from the camera, which also settles which hand reaches the
## lever: seen from behind, his right hand is on the viewer's right, so the stand
## belongs at +X.

## Lever throw at the outer lanes. The centre lane is upright.
const THROW_DEGREES: float = 28.0
## How fast the arm catches up, as a fraction closed per second.
const FOLLOW_SPEED: float = 9.0

const IDLE_ANIM := "idle"
const PULL_ANIM := "interact-right"

@onready var _arm: Node3D = $Lever/Arm
@onready var _anim: AnimationPlayer = $Person/AnimationPlayer

var _target_degrees: float = 0.0
var _current_degrees: float = 0.0

func _ready() -> void:
	# Kenney's clips do not ship with a loop mode set, so idle plays once and
	# freezes without this.
	if _anim.has_animation(IDLE_ANIM):
		_anim.get_animation(IDLE_ANIM).loop_mode = Animation.LOOP_LINEAR
		_anim.play(IDLE_ANIM)
	_anim.animation_finished.connect(_on_anim_finished)

func set_lane(lane: int) -> void:
	# Lane 0 is leftmost. Map to a throw of -1..+1 around the centre lane.
	var centre := float(Track.LANE_COUNT - 1) * 0.5
	var side := (float(lane) - centre) / maxf(centre, 0.001)
	var previous := _target_degrees
	_target_degrees = side * THROW_DEGREES
	if is_equal_approx(previous, _target_degrees):
		return
	# Arm only — he stands his ground. Shifting the whole body sideways on every
	# lane change read as sliding across the platform rather than working a lever.
	if _anim.has_animation(PULL_ANIM):
		_anim.play(PULL_ANIM)

func _on_anim_finished(name: StringName) -> void:
	if name == PULL_ANIM and _anim.has_animation(IDLE_ANIM):
		_anim.play(IDLE_ANIM)

func _process(delta: float) -> void:
	if not is_equal_approx(_current_degrees, _target_degrees):
		# Exponential approach: snappy at the start, settles without overshoot.
		_current_degrees = lerpf(
			_current_degrees, _target_degrees, minf(FOLLOW_SPEED * delta, 1.0))
		# Negative because the arm leans toward the lane: +X is screen-right in
		# this inset, and a positive Z rotation tips the top of the arm to -X.
		_arm.rotation.z = deg_to_rad(-_current_degrees)
