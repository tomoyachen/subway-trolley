extends Node3D

## Freezes the officer into a held pose: right arm forward, left arm down.
##
## `holding-right` is the pack's clip for exactly that, and it measures 0.5623
## wide against 0.7672 for the imported T-pose — the arms-out bind pose is what
## you get if nothing is applied, which reads as a scarecrow rather than someone
## reaching for you.
const POSE_ANIM := "holding-right"

func _ready() -> void:
	var player := $Officer.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player == null or not player.has_animation(POSE_ANIM):
		push_warning("police_arrest: '%s' missing; the officer stays in its T-pose" % POSE_ANIM)
		return
	player.play(POSE_ANIM)
	# update=true applies the frame now; the pose then lives in the skeleton, so
	# the player is not needed to hold it.
	player.seek(0.0, true)
	player.queue_free()
