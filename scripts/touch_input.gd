extends Node

## Translates touch gestures into the same input actions the keyboard uses, so
## nothing downstream needs to know which one the player is on.
##
## Deliberately gesture-based rather than on-screen buttons: a runner needs the
## whole screen for reading the track, and thumb-sized buttons over a portrait
## viewport would cover the lane the player is trying to see.

## Minimum travel before a drag counts as a swipe, as a fraction of the shorter
## screen edge — so it scales across phone sizes instead of being a pixel value
## tuned to one device.
const SWIPE_FRACTION: float = 0.045
## A swipe must beat this ratio on its dominant axis, otherwise a sloppy
## diagonal would fire both a lane change and a jump.
const AXIS_DOMINANCE: float = 1.35
## A touch held longer than this stops being a swipe candidate: without it, a
## finger resting on the screen fires a swipe whenever it finally drifts.
const MAX_SWIPE_TIME: float = 0.45
## A tap (no meaningful movement) jumps — the most common action deserves the
## least precise gesture.
const TAP_MAX_TIME: float = 0.28

var _active_index: int = -1
var _start_position: Vector2 = Vector2.ZERO
var _start_time: float = 0.0
var _consumed: bool = false
## True once the finger has travelled far enough to count as a drag, whether
## or not a direction could be read from it.
var _moved: bool = false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_touch(event)
	elif event is InputEventScreenDrag:
		_handle_drag(event)

func _handle_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		# Ignore ADDITIONAL fingers, but never ignore a fresh press on the index
		# we are already tracking. Bailing out whenever _active_index != -1
		# deadlocks input permanently if a touch-up is ever missed — which does
		# happen when the app is backgrounded mid-gesture.
		if _active_index != -1 and event.index != _active_index:
			return
		_active_index = event.index
		_start_position = event.position
		_start_time = _now()
		_consumed = false
		_moved = false
		return

	if event.index != _active_index:
		return
	# _moved, not _consumed: an ambiguous diagonal is a swipe the player got
	# wrong, not a tap. Without this it degrades into a jump, which is worse
	# than doing nothing — it makes the train leap at the moment the player was
	# trying to change lanes.
	if not _moved and not _consumed and _now() - _start_time <= TAP_MAX_TIME:
		_fire("jump")
	_active_index = -1

func _handle_drag(event: InputEventScreenDrag) -> void:
	if event.index != _active_index or _consumed:
		return
	if _now() - _start_time > MAX_SWIPE_TIME:
		return
	var delta := event.position - _start_position
	var threshold := _swipe_threshold()
	if delta.length() < threshold:
		return
	_moved = true

	if absf(delta.x) > absf(delta.y) * AXIS_DOMINANCE:
		_fire("move_right" if delta.x > 0.0 else "move_left")
	elif absf(delta.y) > absf(delta.x) * AXIS_DOMINANCE:
		_fire("dive" if delta.y > 0.0 else "jump")
	else:
		# Too diagonal to read. Leave the gesture open so the player can keep
		# dragging into a clear direction instead of getting a wrong action.
		return
	_consumed = true

var _pending: Array[String] = []
var _pending_frame: int = -1

## Holds the action down until a LATER physics frame than the one it was
## pressed in. Two traps here, both of which make gestures silently do nothing:
##
##  * Pressing and releasing in the same call is invisible downstream — by the
##    time train.gd runs, the action is already up and is_action_just_pressed()
##    reports false.
##  * Releasing in _physics_process without the frame check is just as broken.
##    Touch events arrive in the input phase, which runs before every
##    _physics_process, and this node sits earlier in the scene than the train —
##    so "next frame" would still be the same frame from the train's point of
##    view. Comparing physics frame numbers is what actually makes it robust to
##    node ordering.
func _fire(action: String) -> void:
	Input.action_press(action)
	_pending.append(action)
	_pending_frame = Engine.get_physics_frames()

func _physics_process(_delta: float) -> void:
	if _pending.is_empty() or Engine.get_physics_frames() == _pending_frame:
		return
	for action in _pending:
		Input.action_release(action)
	_pending.clear()

func _swipe_threshold() -> float:
	var size := get_viewport().get_visible_rect().size
	return minf(size.x, size.y) * SWIPE_FRACTION

func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0
