extends Node

## Turns Android's back gesture into a two-step exit: the first press pauses and
## warns, the second quits. A single mis-swipe near the screen edge otherwise
## throws away the whole run.
##
## Requires `application/config/quit_on_go_back = false` in project settings —
## Godot's default is to quit immediately on the back request, before any of
## this code gets a say.
##
## This node runs with process_mode = ALWAYS so it can still read input while
## the tree is paused. Main deliberately does NOT, or the game would keep
## simulating behind the prompt.

signal paused_changed(paused: bool)

## An exported NodePath resolved in _ready, rather than an exported CanvasLayer.
## A hand-written `hud = NodePath("../HUD")` in the scene file does NOT resolve
## to a node reference — it silently stayed null, so the first back press paused
## the game and showed nothing while the second still quit.
@export var hud_path: NodePath = ^"../HUD"

var hud: CanvasLayer
var _armed: bool = false

func _ready() -> void:
	hud = get_node_or_null(hud_path) as CanvasLayer
	if hud == null:
		push_warning("PauseGate: hud_path did not resolve; the exit prompt will not show")

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_GO_BACK_REQUEST:
		return
	if _armed:
		get_tree().quit()
		return
	_arm()

func _arm() -> void:
	_armed = true
	get_tree().paused = true
	if hud != null:
		hud.show_exit_prompt()
	paused_changed.emit(true)

func _resume() -> void:
	_armed = false
	get_tree().paused = false
	if hud != null:
		hud.hide_exit_prompt()
	paused_changed.emit(false)

func _unhandled_input(event: InputEvent) -> void:
	if not _armed:
		return
	# Any deliberate touch or key resumes. Touch is checked as a raw event
	# rather than through the gesture layer: touch_input.gd synthesises actions
	# with Input.action_press(), which produces no InputEvent at all.
	if event is InputEventScreenTouch and event.pressed:
		_resume()
	elif event is InputEventKey and event.pressed and not event.echo:
		_resume()
