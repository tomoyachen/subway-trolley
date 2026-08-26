extends Node3D

## The train never advances in Z — the world scrolls toward it. This node only
## moves sideways (lane switching) and vertically (jump / dive).

signal hit_obstacle(kind: String, obstacle: Area3D)
signal coin_collected(coin: Area3D)
signal pickup_collected(pickup: Area3D)
signal lane_changed(from_x: float, to_x: float)

const GRAVITY: float = 55.0

## Tuned for TIMING TOLERANCE, and specifically against the TRAIN'S LENGTH —
## not for looking plausible. The window during which the train is above a
## body's hitbox has to be comfortably longer than the window during which the
## two hitboxes overlap in Z, or the jump becomes a frame-perfect input.
##
## That overlap grows with every metre of train, so the second carriage forced
## this up from 17.0 (which left about 2 frames of slack) to 20.0 (about 10).
## Slack is SMALLEST at low speed, so the tests check BASE_SPEED, not MAX_SPEED.
const JUMP_VELOCITY: float = 20.0

## Applied when diving mid-air, to cut a jump short.
const DIVE_VELOCITY: float = -30.0

## A lane change consumes a fixed length of TRACK, not a fixed amount of time.
##
## This is what makes the curved transition look like a real turnout. Timing the
## switch instead made its length depend on speed: 0.15s at base speed is only
## 2.1m of track, so 3m of lateral movement was crammed into 2.1m of forward
## travel — a near-perpendicular jog, not a turnout. At a fixed 5m the
## divergence is a constant ~31 degrees at any speed.
##
## Two things fall out of it:
##   * the escape distance a bait coin run has to leave is now a CONSTANT, not
##     something that has to be computed against MAX_SPEED
##   * the switch is driven by the same `travelled` value that scrolls the
##     world, so the rails and the train cannot drift out of phase
const LANE_SWITCH_DISTANCE: float = 5.0
const INVULNERABLE_TIME: float = 1.3
const BLINK_HZ: float = 8.0

## The dash shield. An ellipsoid around the 1.6 x 1.9 x 5.6 hull with enough
## margin to read as a bubble the train sits INSIDE rather than as a coat of
## paint on it.
const SHIELD_RADII := Vector3(1.25, 1.35, 3.6)
const SHIELD_COLOR := Color(0.42, 0.78, 1.0, 0.20)
## Breathing, so the shield is legible as an effect that is running. A static
## translucent shell at this alpha reads as a rendering artefact.
const SHIELD_PULSE_HZ: float = 1.6
const SHIELD_PULSE_DEPTH: float = 0.4

## The lamp: a headlight thrown from the cab front down the track. Range covers
## the near half of the visible track — far enough to matter for reaction time,
## short enough that the beam has a visible END and reads as a beam.
const LAMP_RANGE: float = 60.0
## Wide, and the width is what does the work — not the aim. Measured: sweeping
## the pitch from -9 to -2.5 degrees changed the lit ground by ONE grey level,
## because at 33 degrees the cone already floods everything from ~4m ahead out to
## the fog. Range and energy are the two knobs that matter here; the tilt only
## decides where the brightest patch sits.
const LAMP_ANGLE_DEGREES: float = 33.0
## Sampled on the ballast at 14m ahead, not eyeballed: unlit 96, energy 3 gives
## 113, energy 5 gives 174. 9 was the first attempt and blew obstacles out to
## flat white — a rock lit past the point of having a silhouette is worse than an
## unlit one, which is the opposite of what this item is for.
const LAMP_ENERGY: float = 5.0
const LAMP_COLOR := Color(1.0, 0.95, 0.80)
## Aimed slightly DOWN, at the rails rather than at the horizon. A level beam
## lights the fog and almost nothing the player has to dodge.
const LAMP_PITCH_DEGREES: float = -9.0
const LAMP_ORIGIN := Vector3(0.0, 1.65, -2.6)

var lane: int = 1
var vertical_velocity: float = 0.0
var _switch_from_x: float = 0.0
var _switch_travelled: float = LANE_SWITCH_DISTANCE
## One buffered lane step (-1 / 0 / +1). Input arriving mid-switch is not thrown
## away — it is applied the instant the train reaches the next lane centre.
var _queued_step: int = 0
var is_airborne: bool = false
var invulnerable_for: float = 0.0
var controls_enabled: bool = true

@onready var _body: Node3D = $Body

var _shield: MeshInstance3D
var _shield_material: StandardMaterial3D
var _shield_elapsed: float = 0.0
var _lamp: SpotLight3D

func _ready() -> void:
	add_to_group("mcp_watch")
	position.x = Track.LANE_X[lane]
	$Area.area_entered.connect(_on_area_entered)
	_build_shield()
	_build_lamp()

## Built in code rather than authored in train.tscn for the same reason the
## magnet is: the radii are derived from the hull box, and a literal in the scene
## would silently stop matching the moment the hull changes.
func _build_shield() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
	_shield_material = StandardMaterial3D.new()
	_shield_material.albedo_color = SHIELD_COLOR
	# UNSHADED, and this is not a shortcut: a lit translucent shell picks up the
	# scene's directional light and goes opaque-white on the side facing it,
	# which hides the train the shield is supposed to be protecting.
	_shield_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shield_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Both faces, so the far wall of the bubble is visible through the near one —
	# that overlap is what gives it volume instead of looking like a decal.
	_shield_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	# The shell must not write depth, or it occludes the train inside it.
	_shield_material.no_depth_test = false
	_shield = MeshInstance3D.new()
	_shield.name = "Shield"
	_shield.mesh = mesh
	_shield.material_override = _shield_material
	_shield.scale = SHIELD_RADII
	# Centred on the hull box, which sits at y = 0.95.
	_shield.position = Vector3(0.0, 0.95, 0.0)
	_shield.visible = false
	# Child of Body, so the invulnerability blink hides the shield with the train
	# instead of leaving a bubble hanging over empty track.
	_body.add_child(_shield)

func _build_lamp() -> void:
	_lamp = SpotLight3D.new()
	_lamp.name = "Lamp"
	_lamp.position = LAMP_ORIGIN
	# A spotlight points down its own -Z, which is already forward here, so only
	# the downward tilt has to be applied.
	_lamp.rotation = Vector3(deg_to_rad(LAMP_PITCH_DEGREES), 0.0, 0.0)
	_lamp.spot_range = LAMP_RANGE
	_lamp.spot_angle = LAMP_ANGLE_DEGREES
	# Soft edge: a hard cone rim sweeping over the sleepers reads as a bug.
	_lamp.spot_angle_attenuation = 0.6
	_lamp.light_energy = LAMP_ENERGY
	_lamp.light_color = LAMP_COLOR
	# No shadows on purpose. This is a mobile gl_compatibility build, a shadowed
	# spot is the single most expensive thing that could be added to it, and the
	# lamp exists to reveal obstacles — casting them into darkness works against
	# the one job it has.
	_lamp.shadow_enabled = false
	_lamp.visible = false
	add_child(_lamp)

## Main owns the timer; this is only the visual half.
func set_shield(active: bool) -> void:
	if _shield == null:
		return
	_shield.visible = active
	if not active:
		_shield_elapsed = 0.0

func set_lamp(active: bool) -> void:
	if _lamp != null:
		_lamp.visible = active

func _physics_process(delta: float) -> void:
	if _shield != null and _shield.visible:
		_shield_elapsed += delta
		_shield_material.albedo_color.a = SHIELD_COLOR.a * lerpf(
			1.0 - SHIELD_PULSE_DEPTH, 1.0,
			0.5 + 0.5 * sin(_shield_elapsed * SHIELD_PULSE_HZ * TAU))

	if invulnerable_for > 0.0:
		invulnerable_for -= delta
		# Visible 65% of each cycle. At 50% a five-metre train reads as "gone"
		# rather than "invulnerable".
		_body.visible = fmod(invulnerable_for * BLINK_HZ, 1.0) > 0.35
		if invulnerable_for <= 0.0:
			_body.visible = true

	if controls_enabled:
		_read_input()

	if is_airborne:
		vertical_velocity -= GRAVITY * delta
		position.y += vertical_velocity * delta
		if position.y <= 0.0:
			position.y = 0.0
			vertical_velocity = 0.0
			is_airborne = false

## Advances the lane change by however far the WORLD moved this frame. Main
## calls this with the same `travelled` it scrolls everything else by, which is
## what keeps the train and its curved rails exactly in step — no frame-order
## subtleties, because there is only one number driving both.
##
## This is also where a buffered input gets spent: the moment the train lands on
## a lane centre, a queued step starts the next switch and its turnout is laid
## from that centre. Dropping the input instead broke a perfectly reasonable
## move — two quick swipes the same way to cross two lanes.
func advance(track_delta: float) -> void:
	if _switch_travelled >= LANE_SWITCH_DISTANCE:
		position.x = Track.LANE_X[lane]
		if _queued_step == 0:
			return
		var step := _queued_step
		_queued_step = 0
		if not _begin_switch(step):
			return
	# ACCUMULATE FIRST, then position. Main calls this BEFORE it scrolls the
	# world, so by the end of the frame the rails will have moved by
	# track_delta — the train has to be at the matching point on the curve, not
	# one frame behind it. Positioning first leaves it 0.21 off its own track,
	# two rail widths, through the steep middle of the curve.
	_switch_travelled = minf(_switch_travelled + track_delta, LANE_SWITCH_DISTANCE)
	position.x = lerpf(_switch_from_x, Track.LANE_X[lane],
		switch_ease(_switch_travelled / LANE_SWITCH_DISTANCE))

## The easing curve for a lane change. Exposed because the baked turnout
## (tools/gen_rail_transition.py) is sampled from the SAME function — if the two
## ever disagree the train visibly rides off its own track.
static func switch_ease(u: float) -> float:
	return smoothstep(0.0, 1.0, clampf(u, 0.0, 1.0))

## Starts a switch from the CURRENT LANE CENTRE. Returns false when the step is
## clamped at an outer lane and nothing happens.
##
## The start is taken from Track.LANE_X, not from position.x: the baked turnout
## spans exactly one lane gap, so it only lines up from an exact centre, and
## float drift in position.x would slowly skew it.
func _begin_switch(step: int) -> bool:
	var target := clampi(lane + step, 0, Track.LANE_COUNT - 1)
	if target == lane:
		return false
	_switch_from_x = Track.LANE_X[lane]
	lane = target
	_switch_travelled = 0.0
	lane_changed.emit(_switch_from_x, Track.LANE_X[lane])
	return true

## True while a lane change is still in progress, i.e. the train is between
## tracks rather than on one.
func is_switching() -> bool:
	return _switch_travelled < LANE_SWITCH_DISTANCE

func _read_input() -> void:
	var step := 0
	if Input.is_action_just_pressed("move_left"):
		step = -1
	if Input.is_action_just_pressed("move_right"):
		step = 1
	if step != 0:
		if is_switching():
			# Buffer it rather than acting now: a turnout laid from between the
			# tracks starts off-rail and ends short of the destination lane.
			# Last input wins, so a change of mind is honoured.
			_queued_step = step
		else:
			_begin_switch(step)

	if Input.is_action_just_pressed("jump") and not is_airborne:
		vertical_velocity = JUMP_VELOCITY
		is_airborne = true
	if Input.is_action_just_pressed("dive") and is_airborne:
		vertical_velocity = DIVE_VELOCITY

## Mercy frames are granted by Main, never here. Whether a hit was the LAST
## body in a run — and therefore earns invulnerability — is a fact about the
## obstacle layout, which only Main can see.
func grant_invulnerability() -> void:
	invulnerable_for = INVULNERABLE_TIME

func _on_area_entered(area: Area3D) -> void:
	# Pickups are collected even during invulnerability: the mercy window exists
	# to stop repeat rock damage, not to make the player miss coins.
	if area.is_in_group("coin"):
		coin_collected.emit(area)
		return
	if area.is_in_group("pickup"):
		pickup_collected.emit(area)
		return
	# Every hit is reported, invulnerable or not. Whether mercy frames apply is a
	# RULE, and the rules live in Main: they cover rocks (which cost health) and
	# deliberately do not cover people (who cost conscience — a body under the
	# train counts even one frame after a boulder).
	# A gantry reports as two different things, because it IS two things: a timber
	# structure and a person roped to it, on separate areas.
	var kind := "victim"
	if area.is_in_group("gantry_frame"):
		kind = "frame"
	elif area.is_in_group("gantry_body"):
		kind = "gantry"
	elif area.is_in_group("rock"):
		kind = "rock"
	hit_obstacle.emit(kind, area)

## Plain scalars only — the MCP bridge cannot serialize Vector2/Vector3.
func _mcp_state() -> Dictionary:
	return {
		"lane": lane,
		"x": snappedf(position.x, 0.01),
		"y": snappedf(position.y, 0.01),
		"vertical_velocity": snappedf(vertical_velocity, 0.01),
		"is_airborne": is_airborne,
		"invulnerable": invulnerable_for > 0.0,
		"shield": _shield != null and _shield.visible,
		"lamp": _lamp != null and _lamp.visible,
		"lane_x_targets": Track.LANE_X,
	}
