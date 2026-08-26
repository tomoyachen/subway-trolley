extends Node3D

## Endless-runner driver. The train stays at Z=0 and the world scrolls toward
## it, so distance is a counter rather than a coordinate — no float drift.

## Where new rows appear (negative Z is ahead of the train).
const SPAWN_Z: float = -110.0
## Obstacles and sleepers are recycled once they pass this point.
const DESPAWN_Z: float = 14.0
## Where a body is definitively behind the train, and therefore spared. The hull
## ends at +2.8 and a body's hitbox reaches 0.48 along the track, so 3.3 is the
## first Z at which the two can no longer overlap.
const PASSED_Z: float = 3.3
const ROW_GAP_MIN: float = 18.0
const ROW_GAP_MAX: float = 28.0
## Written in m/s because everything else in the scene is, but chosen in the units
## the HUD prints: 16.667 m/s is exactly 60 km/h and 66.667 is exactly 240.
const BASE_SPEED: float = 16.6667
const MAX_SPEED: float = 66.6667
## Linear in distance, so the top speed is reached at a fixed point on the track:
##     speed = min(BASE_SPEED + distance * gain, MAX_SPEED)
## At 0.004 that is (66.667 - 16.667) / 0.004 = 12500m. Past there the run stops
## getting faster and only gets longer — which is why 20km did not feel any
## quicker than 10km.
const SPEED_GAIN_PER_METER: float = 0.004
## Back to five after a spell at ten. Ten was set when a hit was the only thing
## that could ever move the number; with coins buying lives back at
## COINS_PER_LIFE and the magnet hoovering up coins, ten meant a run effectively
## could not be lost, and every individual person stopped mattering.
## Hearts, and therefore also the number of pips the HUD draws.
const START_LIVES: int = 5
## What running into a gantry costs. Rocks do NOT use this — each model carries
## its own damage, because the tall one is the obstacle you are meant to go around
## rather than clear (see Rock.MODELS).
const FRAME_DAMAGE: int = 1
const GANTRY_CHANCE: float = 0.20
## Chance that an occupied lane holds a boulder instead of people. Rocks are the
## main thing that costs HP, so this is the difficulty dial.
##
## Read as a DISTANCE, and remember there are three lanes. Rows sit 18-28m apart
## and occupy 1 or 2 lanes, so:
##     spacing = 23 / (1.5 * ROCK_CHANCE)
## which at 0.30 is one rock every 51m of track — but only a third of them land
## in the lane the train is actually in, so one every ~153m needs answering.
## Rocks, gantries and people share the same lane budget (a third lane is always
## left clear, which is the fairness guarantee), so this cannot exceed
## 1 - GANTRY_CHANCE without emptying the track of people entirely.
const ROCK_CHANCE: float = 0.30

## CONSCIENCE, not health. Hitting people costs this and nothing else; hitting
## rock costs health and nothing else. The two are deliberately separate axes:
##   * survival is a skill question — dodge the boulders
##   * conscience is a moral one — when you cannot dodge everything, who goes under
## Making people cost HP collapsed the second axis into the first, so "hit one
## instead of three" was just an efficiency play, indistinguishable from any other
## runner's damage avoidance.
##
## Zero is NOT a lose condition, and neither is negative. Conscience does not stop
## the train; it is the number the run is judged by afterwards.
##
## Deliberately NOT on the HUD. A live counter turns it into a resource to
## manage, and this is meant to be a tally you are confronted with at the end —
## the officer's line is where it surfaces.

const COIN_SPACING: float = 3.2

## Coin placement weights. Coins used to go ONLY in the lane a row left clear,
## which made "grab the coins" and "stay alive" the same action — the whole
## greed-versus-safety axis was missing and every run had one optimal line.
## Now most coins ask for something.
##
##   SAFE  the old behaviour: free lane, small payout. Keeps a baseline flow.
##   BAIT  in an OCCUPIED lane, AHEAD of that lane's obstacle. Grab them and you
##         must switch out before the obstacle arrives. Biggest payout.
##   LEAP  floating above a body, only reachable mid-jump — so it rewards
##         choosing the harder answer (jump it) over the safe one (change lane).
const COIN_PLAN_SAFE: float = 0.34
const COIN_PLAN_BAIT: float = 0.42
## Remainder is LEAP.
const COIN_RUN_SAFE := Vector2i(1, 2)
const COIN_RUN_BAIT := Vector2i(2, 3)
## Tighter than the safe-run spacing so a bait run cannot stretch past the row
## in FRONT of it — see BAIT_ESCAPE_GAP.
const COIN_SPACING_BAIT: float = 2.4

## How far AHEAD of its obstacle a bait run sits (toward the train). A lane
## change costs LANE_SWITCH_DISTANCE of track at any speed, so this leaves more
## than twice the room needed to get out. Asserted in tests.
##
## The run also must not stretch past the row in FRONT of it: with 3 coins at
## 2.4 spacing the far end sits at 8.0 + 4.8 = 12.8, inside ROW_GAP_MIN of 15.
## The first version reached 18.6 and dumped the player out in front of the
## PREVIOUS row's obstacle with 3.6m to react.
const BAIT_ESCAPE_GAP: float = 11.0
## Half the length of the longest possible row of bodies. The escape gap has to
## be measured from the row's LEADING EDGE, not its nominal z: three people
## spread over 2.4m, so the nearest body sits 1.2m closer to the coins than the
## row centre and the real escape distance was 1.2m shorter than intended.
const ROW_HALF_LENGTH: float = VICTIM_SPACING * float(MAX_VICTIMS_PER_ROW - 1) * 0.5
## ARCH: a row of coins tracing the jump itself, peaking directly over the body.
## Heights are offsets added to the coin's own resting height, so the arch reads
## 0.95 / 1.85 / 2.75 / 3.65 / 2.75 / 1.85 / 0.95 in world terms.
##
## Both numbers are measured, not guessed. The apex sits at 3.65 because the real
## jump tops out with the train's floor at 3.471 and its box reaching 1.90 above
## that, so a coin centre is catchable anywhere from 3.01 to 5.83 at the peak.
##
## The 2.5m step matters more than it looks. Airtime is 0.717s, which covers 10m
## of track at BASE_SPEED but 24m at MAX_SPEED, so the arch has to be wide enough
## that a fast train has not already sailed past the low ends before it comes
## down. Measured payouts: a 15m arch returns all 7 at both 14 m/s and 34 m/s,
## while a 10m one returns only 3 at top speed.
const COIN_ARCH_OFFSETS: Array[float] = [0.0, 0.9, 1.8, 2.7, 1.8, 0.9, 0.0]
const COIN_ARCH_Z_STEP: float = 2.5

## Coins are worth the current multiplier, which climbs one step per this many
## coins taken WITHOUT damage and resets on any hit. This is what makes a clean
## run worth more than a lucky one.
const COINS_PER_MULTIPLIER_STEP: int = 6
## Ten steps, so the ceiling is 54 coins into a clean run rather than 24. Worth
## knowing what this does to COINS_PER_LIFE: a life used to cost 1000 coins at a
## best rate of x5, and now the same 1000 arrives twice as fast once the ladder
## is topped out.
const MAX_COIN_MULTIPLIER: int = 10

## POWER-UPS.
##
## Three of them, all free to pick up, and the rule they all obey: a power-up may
## grant SURVIVAL, never ABSOLUTION. Health, speed and visibility are on offer.
## The body count is not, because it is the thing the run is judged by.
##
## Dash is the one that had to be designed around that. The obvious version —
## fly over everything, or plough through it for free — hollows out the premise:
## this game is about what it costs to hit people, so an item that makes hitting
## them free removes the only question it asks. This version instead makes the
## train unstoppable and blind-fast: rocks and gantries burst apart against the
## shield at no cost in health, and every person under the wheels still counts,
## at DOUBLE the speed you can react at. It is a gamble, not an escape.
const DASH_DURATION: float = 10.0
## Applied to the world scroll, so everything moves twice as fast — including the
## lane change, which covers a fixed length of TRACK rather than a fixed time and
## therefore completes in half the seconds. Reaction time halves with it.
const DASH_SPEED_MULTIPLIER: float = 2.0

## The lamp lights the track ahead.
##
## What it is for: weather is driven by conscience, and a run in real trouble is
## a run in heavy rain and thick fog, i.e. the run that can least afford to meet
## a boulder late. The lamp is the answer to that.
##
## FREE, like everything else on the track. An earlier version CHARGED 50
## conscience for it, which was a misreading: the 50 is a CONDITION, not a price.
## The ledger stays a pure record of what happened to people, and nothing you
## drive over can move it.
const LAMP_DURATION: float = 10.0

## The lamp only appears on the track once conscience has fallen this far.
##
## The gate rather than a price, because the item is only worth anything in bad
## weather and the weather is exactly what conscience drives. At -50, against a
## dead zone of 20 and a full storm at 100, the sky is already visibly raining
## and dimming — so the lamp shows up at the point where it starts to earn its
## place, and never clutters a clear-sky run where it would be a no-op.
##
## Gating on the ledger rather than on the sky's own brightness on purpose: the
## sky is a SLEWED reading of this same number (0.22/sec), so a brightness gate
## would be the same condition with a few seconds of lag and a float comparison
## against a value that is mid-transition. One integer, one threshold.
const LAMP_MORALITY_THRESHOLD: int = -50

## Which power-up a spawn turns into. Weights, normalised — they do NOT change
## how OFTEN one appears, only which one it is; PICKUP_CHANCE owns the rate.
##
## The magnet keeps the largest share because it is the uncomplicated treat. The
## lamp gets the smallest, and only while LAMP_MORALITY_THRESHOLD is met — above
## that threshold its share is redistributed over the other two rather than
## simply skipped, or the dash would silently absorb every lamp roll and run at
## 55% for most of a run.
const PICKUP_WEIGHT_MAGNET: float = 0.45
const PICKUP_WEIGHT_DASH: float = 0.35
## Remainder is the lamp.

## Magnet reach. Comfortably wider than the 3.0 lane spacing so it pulls from the
## neighbouring lanes, which is the whole appeal.
const MAGNET_DURATION: float = 7.0
const MAGNET_RADIUS: float = 15.0
const MAGNET_PULL_SPEED: float = 30.0
## How close a pulled coin has to get before it counts as collected.
const MAGNET_GRAB_DISTANCE: float = 1.1
## Chance per row that a magnet appears.
##
## Read as a DISTANCE, not as a percentage: rows are 18-28m apart, so 0.04 means
## one magnet every 23/0.04 = ~575m, about 30 seconds of play. The first version
## was 0.12 — a magnet every ~190m, which at a 7-second duration meant the pull
## was running roughly a third of the time and stopped reading as a treat.
const PICKUP_CHANCE: float = 0.04

## Coins buy lives back, one per this many.
##
## The threshold is only CONSUMED when a life is actually restored. Advancing it
## regardless would waste almost every early one, since a run starts at full
## health and 100 coins takes a while — so reaching 100 unhurt would silently
## burn the reward. Unclaimed thresholds instead pay out the moment there is room.
##
## 1000, not 100. At 100 the magnet alone paid for a life almost every time it
## appeared, so health was effectively free and a rock stopped being a threat.
const COINS_PER_LIFE: int = 1000
## Distance between people tied in the same row.
const VICTIM_SPACING: float = 1.2
const MAX_VICTIMS_PER_ROW: int = 3
## Sleeper proportions follow real track: a tie is roughly 1.8x the gauge in
## length and the gap between ties is about 2.3x their thickness. The first
## version was 0.9 thick on a 4.0 pitch — a ratio of 4.4 — which read as a row
## of planks rather than sleepers.
const SLEEPER_ACROSS: float = 1.5
const SLEEPER_THICKNESS: float = 0.26
const SLEEPER_SPACING: float = 0.65
## The field covers everything the camera can see, from just behind the train to
## past the spawn point.
const SLEEPER_FIELD_BEHIND: float = 16.0
const SLEEPER_FIELD_AHEAD: float = -132.0
## Camera shake on impact, in world units, decaying linearly.
const HIT_SHAKE: float = 0.40
const SHAKE_DECAY: float = 1.6
## Nearest row placed by the opening prefill.
const PREFILL_NEAREST_Z: float = -52.0
## Ignore restart input for this long after dying.
const RESTART_LOCKOUT: float = 0.7

## Curved rail transition dropped in when the train changes lanes.
const RAIL_X_OFFSET: float = 0.425
## Rail centres sit 0.08 below the railhead, matching the through rails.
const RAIL_Y: float = -0.08

@export var victim_scene: PackedScene
@export var gantry_scene: PackedScene
@export var coin_scene: PackedScene
@export var rail_transition_scene: PackedScene
@export var magnet_scene: PackedScene
@export var dash_scene: PackedScene
@export var lamp_scene: PackedScene
@export var rock_scene: PackedScene
## Leave at 0 for a different run every time; set non-zero to reproduce a
## specific run exactly (useful when playtesting through MCP).
@export var rng_seed: int = 0

var speed: float = BASE_SPEED
var distance: float = 0.0
var lives: int = START_LIVES
var coins: int = 0
var coin_multiplier: int = 1
## People run down this run. NOT derivable from lives: coins buy lives back, so
## START_LIVES - lives undercounts every run that ever healed.
var people_hit: int = 0
## Conscience: everyone the train got past alive, minus everyone it ran down.
##
## DERIVED, not accumulated. The first version started at 100 and subtracted 5
## per body, which made it exactly `100 - 5 * people_hit` — a second copy of a
## number the game already had, and one that said nothing about the people who
## were spared. Saving 200 scored the same as saving 3.
##
## A function rather than a var for the same reason: a stored total can drift out
## of step with the two counters it is supposed to summarise, and there is nothing
## it could offer in exchange.
##
## Negative is meaningful — it means the run did net harm — so it is not clamped.
##
## Only people move this. Power-ups are free, so nothing else can.
func morality() -> int:
	return people_saved - people_hit
## People the train got past untouched. Counted as they cross PASSED_Z, so it
## only ever covers people the player actually had to answer for.
var people_saved: int = 0
var is_game_over: bool = false

var _dist_to_next_row: float = 0.0
var _sleeper_field: MultiMeshInstance3D
var _shake: float = 0.0
var _restart_lockout: float = 0.0
var _camera_home: Vector3

## Coins taken since the last hit; drives coin_multiplier.
var _clean_coins: int = 0
## Coin total the next life is owed at.
var _next_heal_at: int = COINS_PER_LIFE
var magnet_left: float = 0.0
var dash_left: float = 0.0
var lamp_left: float = 0.0

## Obstacle layout only. Anything cosmetic must NOT draw from this, or a fixed
## rng_seed stops reproducing the same run.
var _rng := RandomNumberGenerator.new()
## Cosmetics (camera shake). Always randomised, never affects layout.
var _fx_rng := RandomNumberGenerator.new()

@onready var _train: Node3D = $Train
@onready var _obstacles: Node3D = $Obstacles
@onready var _hud: CanvasLayer = $HUD
@onready var _camera: Camera3D = $Camera3D
@onready var _audio: Node = $Audio

func _ready() -> void:
	add_to_group("mcp_watch")
	if rng_seed == 0:
		_rng.randomize()
	else:
		_rng.seed = rng_seed
	_fx_rng.randomize()
	_camera_home = _camera.position
	_build_sleepers()
	_train.hit_obstacle.connect(_on_train_hit)
	_train.coin_collected.connect(_on_coin_collected)
	_train.pickup_collected.connect(_on_pickup_collected)
	_train.lane_changed.connect(_on_lane_changed)
	_prefill_track()
	_hud.set_lever_lane(_train.lane)
	_hud.refresh(distance, lives, speed, coins, coin_multiplier)

## Shake runs in _process, not _physics_process, so it stays smooth and keeps
## going after game over.
func _process(delta: float) -> void:
	_process_restart(delta)
	if _shake <= 0.0:
		return
	_shake = maxf(_shake - SHAKE_DECAY * delta, 0.0)
	if _shake <= 0.0:
		_camera.position = _camera_home
		return
	_camera.position = _camera_home + Vector3(
		_fx_rng.randf_range(-_shake, _shake),
		_fx_rng.randf_range(-_shake, _shake) * 0.7,
		0.0)

func _physics_process(delta: float) -> void:
	if is_game_over:
		return

	_tick_powerups(delta)
	# The dash multiplies the RAMPED speed rather than replacing it, so it is
	# worth the same fraction of a second saved late in a run as early — and it
	# deliberately exceeds MAX_SPEED, which is what makes it read as an overdrive
	# rather than as "you reached top speed slightly sooner".
	speed = minf(BASE_SPEED + distance * SPEED_GAIN_PER_METER, MAX_SPEED)
	if dash_left > 0.0:
		speed *= DASH_SPEED_MULTIPLIER
	_audio.set_speed(speed, BASE_SPEED, MAX_SPEED)
	var travelled := speed * delta
	distance += travelled

	# Same `travelled` drives the lane change as drives the scroll, so the train
	# and its curved rails cannot fall out of phase.
	_train.advance(travelled)
	_scroll_sleepers(travelled)
	_scroll_obstacles(travelled)

	_dist_to_next_row -= travelled
	if _dist_to_next_row <= 0.0:
		_spawn_row(SPAWN_Z)
		_dist_to_next_row = _rng.randf_range(ROW_GAP_MIN, ROW_GAP_MAX)

	_hud.refresh(distance, lives, speed, coins, coin_multiplier)

## All three run independently and may overlap: they occupy different systems
## (coins, speed, light) and nothing is gained by making them exclusive.
func _tick_powerups(delta: float) -> void:
	if magnet_left > 0.0:
		magnet_left = maxf(magnet_left - delta, 0.0)
		_pull_coins(delta)
		_hud.set_magnet(magnet_left, MAGNET_DURATION)
	if dash_left > 0.0:
		dash_left = maxf(dash_left - delta, 0.0)
		# The shield is the ONLY signal that the train cannot be hurt right now.
		# The blink that marks mercy frames would be wrong here — it says "about
		# to be vulnerable again", and a dash is four full seconds.
		_train.set_shield(dash_left > 0.0)
		_hud.set_dash(dash_left, DASH_DURATION)
	if lamp_left > 0.0:
		lamp_left = maxf(lamp_left - delta, 0.0)
		_train.set_lamp(lamp_left > 0.0)
		_hud.set_lamp(lamp_left, LAMP_DURATION)

## Steers loose coins toward the train while the magnet is up. Collection goes
## through the normal path, so the multiplier, the sound and the
## hundred-coins-a-life rule all behave exactly as if they had been driven over.
func _pull_coins(delta: float) -> void:
	for child in _obstacles.get_children():
		if not child.is_in_group("coin"):
			continue
		var coin := child as Node3D
		var offset: Vector3 = _train.position - coin.position
		var distance_to: float = offset.length()
		if distance_to > MAGNET_RADIUS:
			continue
		if distance_to <= MAGNET_GRAB_DISTANCE:
			_on_coin_collected(coin as Area3D)
			continue
		coin.position += offset.normalized() * MAGNET_PULL_SPEED * delta

## Which power-up this is comes from the node's own group rather than from a
## field on Main, so adding a fourth means adding a scene and a branch, not
## threading a new enum through the train and the HUD as well.
func _on_pickup_collected(pickup: Area3D) -> void:
	if not pickup.take():
		return
	var label := "吸铁石"
	if pickup.is_in_group("dash"):
		dash_left = DASH_DURATION
		_train.set_shield(true)
		label = "冲刺"
	elif pickup.is_in_group("lamp"):
		lamp_left = LAMP_DURATION
		_train.set_lamp(true)
		label = "电灯"
	else:
		magnet_left = MAGNET_DURATION
	_audio.play_coin(MAX_COIN_MULTIPLIER)
	_hud.flash_pickup(label)

## Restart is POLLED, not handled as an event. touch_input.gd synthesises input
## with Input.action_press(), which updates action state but never produces an
## InputEvent — so an _unhandled_input() check works with a keyboard and does
## nothing at all under a finger, which is the only input a phone has.
func _process_restart(delta: float) -> void:
	if not is_game_over:
		return
	# Swallow input briefly, otherwise the tap that caused the crash also
	# restarts the run before the player has read the score.
	_restart_lockout = maxf(_restart_lockout - delta, 0.0)
	if _restart_lockout <= 0.0 and Input.is_action_just_pressed("jump"):
		get_tree().reload_current_scene()

# --- world scrolling ---

## y = 0 is the RAILHEAD, not the ground: the train model's wheels bottom out at
## its own local 0, so the running surface has to be 0 for the wheels to sit on
## the rails. Sleepers and ballast therefore live at negative Y.
##
## Three sleepers per row, one per track — a single tie spanning all three lanes
## read as one absurdly long sleeper shared by three independent tracks.
##
## Realistic spacing needs ~680 sleepers on screen, which is far too many
## individual nodes for a phone, so the whole field is ONE MultiMesh drawn in a
## single call.
func _build_sleepers() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(SLEEPER_ACROSS, 0.16, SLEEPER_THICKNESS)

	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	var rows := int((SLEEPER_FIELD_BEHIND - SLEEPER_FIELD_AHEAD) / SLEEPER_SPACING)
	multi.instance_count = rows * Track.LANE_COUNT
	var index := 0
	for r in rows:
		var z := SLEEPER_FIELD_BEHIND - float(r) * SLEEPER_SPACING
		for lane_x in Track.LANE_X:
			multi.set_instance_transform(index, Transform3D(Basis(), Vector3(lane_x, 0.0, z)))
			index += 1

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.23, 0.19, 0.16)
	material.roughness = 0.9

	_sleeper_field = MultiMeshInstance3D.new()
	_sleeper_field.multimesh = multi
	_sleeper_field.material_override = material
	# Rails occupy -0.16..0, so the sleepers sit directly beneath them.
	_sleeper_field.position = Vector3(0.0, -0.24, 0.0)
	add_child(_sleeper_field)

## The field is periodic, so scrolling it by distance MODULO the pitch is
## seamless and needs no recycling at all — one node moves instead of hundreds.
func _scroll_sleepers(_travelled: float) -> void:
	_sleeper_field.position.z = fmod(distance, SLEEPER_SPACING)

func _scroll_obstacles(travelled: float) -> void:
	for obstacle in _obstacles.get_children():
		var node := obstacle as Node3D
		node.position.z += travelled
		_tally_if_passed(node)
		if node.position.z > DESPAWN_Z:
			node.queue_free()

## Counts a person the train got past without touching.
##
## Deliberately NOT counted at despawn: DESPAWN_Z is 14m behind the train, so on
## the frame the last life goes the officer's line would be missing everyone
## still between the rear coupling and that line.
##
## The tally is also NOT `spawned - people_hit`: people still ahead of the train
## have not been spared, they just have not been reached yet, and the run ends
## with a track full of them.
func _tally_if_passed(node: Node3D) -> void:
	# Rocks are in the obstacle group but are not people, so they must not land
	# in a count the officer reads out as lives spared.
	if node.position.z <= PASSED_Z or not node.is_in_group("obstacle"):
		return
	if node.is_in_group("rock"):
		return
	if node.has_meta(&"tallied"):
		return
	node.set_meta(&"tallied", true)
	# get() rather than node.struck: this is typed as Node3D, and the flag lives
	# on the victim/gantry scripts. A struck body normally flies AWAY from the
	# camera and never reaches PASSED_Z at all, but the guard is what makes that
	# a detail of the launch tuning rather than a correctness dependency.
	#
	# A gantry carries TWO flags, and the right one is body_struck: the timber can
	# still be standing after a shallow jump has torn the person off it, and
	# reading `struck` there counted that person as spared as well as killed. With
	# conscience defined as saved minus hit, the two cancelled and the death
	# vanished from the ledger entirely.
	var spared: Variant = node.get(&"body_struck")
	if spared == null:
		spared = node.get(&"struck")
	if not spared:
		people_saved += 1

# --- spawning ---

## The visible track starts populated. Spawning only from SPAWN_Z meant the
## first row had to travel 110m before it was reachable, which read as roughly
## 150m of empty track at the start of every run.
func _prefill_track() -> void:
	var z := PREFILL_NEAREST_Z
	while z > SPAWN_Z:
		_spawn_row(z)
		z -= _rng.randf_range(ROW_GAP_MIN, ROW_GAP_MAX)
	# z has now passed the spawn point; the next row is due once the world has
	# scrolled far enough to carry that position up to SPAWN_Z.
	_dist_to_next_row = SPAWN_Z - z

## Occupies one or two lanes, never all three, so a safe lane always exists.
func _spawn_row(z: float) -> void:
	var lanes := _shuffled_lanes()
	var occupied_count := _rng.randi_range(1, Track.LANE_COUNT - 1)
	# Which lanes got people ON THE RAILS, as opposed to a gantry. The coin arch
	# needs this: it is an invitation to JUMP, and a gantry is the one obstacle
	# that punishes jumping.
	var ground_lanes: Array[int] = []
	for i in occupied_count:
		var roll := _rng.randf()
		if roll < GANTRY_CHANCE:
			_add(gantry_scene, lanes[i], z)
		elif roll < GANTRY_CHANCE + ROCK_CHANCE:
			# A boulder, and the only thing in the row that can cost a life. Not
			# added to ground_lanes: the coin arch is an invitation to jump, and
			# its apex was measured against a person's height. Arching over a
			# rock would be asking for a jump this arch was never timed for.
			_add(rock_scene, lanes[i], z)
		else:
			ground_lanes.append(lanes[i])
			# One to three people, each carrying their own hitbox and their own
			# share of the conscience cost, laid out along the rails around z.
			var count := _rng.randi_range(1, MAX_VICTIMS_PER_ROW)
			for k in count:
				var offset := (float(k) - float(count - 1) * 0.5) * VICTIM_SPACING
				_add(victim_scene, lanes[i], z + offset)
	_spawn_coins(lanes, occupied_count, ground_lanes, z)

## Obstacles scroll from -Z toward the train at 0, so the player meets the LESS
## negative z first. A bait run therefore sits at z + gap — ahead of its
## obstacle in encounter order, not behind it.
func _spawn_coins(
		lanes: Array[int], occupied_count: int, ground_lanes: Array[int], z: float) -> void:
	var roll := _rng.randf()
	# An arch over a gantry lane would lure the player into jumping at the one
	# obstacle that only hits airborne trains. With no ground victims in this row
	# there is nothing to arch over, so fall back to the safe-lane run.
	if roll >= COIN_PLAN_SAFE + COIN_PLAN_BAIT and ground_lanes.is_empty():
		roll = 0.0
	# A power-up sits in the lane the row left clear, so reaching one is never a
	# choice between the item and a life.
	if _rng.randf() < PICKUP_CHANCE:
		_add(_pick_powerup(), lanes[occupied_count], z - COIN_SPACING * 2.0)

	if roll < COIN_PLAN_SAFE:
		var free_lane: int = lanes[occupied_count]
		for k in _rng.randi_range(COIN_RUN_SAFE.x, COIN_RUN_SAFE.y):
			_add(coin_scene, free_lane, z - float(k) * COIN_SPACING).add_to_group("coin_safe")
		return

	var risky_lane: int = lanes[_rng.randi_range(0, occupied_count - 1)]
	if roll < COIN_PLAN_SAFE + COIN_PLAN_BAIT:
		for k in _rng.randi_range(COIN_RUN_BAIT.x, COIN_RUN_BAIT.y):
			_add(coin_scene, risky_lane,
				z + ROW_HALF_LENGTH + BAIT_ESCAPE_GAP
					+ float(k) * COIN_SPACING_BAIT).add_to_group("coin_bait")
		return

	_spawn_arch(ground_lanes[_rng.randi_range(0, ground_lanes.size() - 1)], z)

## An arch of coins over a lane holding people ON THE RAILS, peaking above them.
## The reward for answering that obstacle with a jump instead of a lane change —
## which is why it must never appear over a gantry.
##
## Laid from the train's side outward: the player meets the LESS negative z
## first, so index 0 has to be the near, low end or the arch runs backwards and
## asks for a descent before the climb.
func _spawn_arch(lane: int, z: float) -> void:
	var peak := float(COIN_ARCH_OFFSETS.size() - 1) * 0.5
	for i in COIN_ARCH_OFFSETS.size():
		var along: float = z + (peak - float(i)) * COIN_ARCH_Z_STEP
		_add(coin_scene, lane, along, COIN_ARCH_OFFSETS[i]).add_to_group("coin_arch")

## Draws from the LAYOUT rng, not the cosmetic one: which power-up is on the
## track is part of what a run is, so a fixed rng_seed has to reproduce it.
## The roll is drawn UNCONDITIONALLY, before the gate is consulted. Skipping it
## while the lamp is locked would make the rng stream depend on the ledger, and a
## fixed rng_seed would stop reproducing a run the moment the player hit someone.
func _pick_powerup() -> PackedScene:
	var roll := _rng.randf()
	var magnet_share := PICKUP_WEIGHT_MAGNET
	var dash_share := PICKUP_WEIGHT_DASH
	if morality() > LAMP_MORALITY_THRESHOLD:
		var total: float = magnet_share + dash_share
		magnet_share /= total
		dash_share /= total
	if roll < magnet_share:
		return magnet_scene
	if roll < magnet_share + dash_share:
		return dash_scene
	return lamp_scene

func _add(scene: PackedScene, lane: int, z: float, y: float = 0.0) -> Node3D:
	var node := scene.instantiate() as Node3D
	node.position = Vector3(Track.LANE_X[lane], y, z)
	_obstacles.add_child(node)
	return node

## Fisher-Yates against the seeded RNG, so a fixed rng_seed reproduces a run.
func _shuffled_lanes() -> Array[int]:
	var lanes: Array[int] = [0, 1, 2]
	for i in range(lanes.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var swap := lanes[i]
		lanes[i] = lanes[j]
		lanes[j] = swap
	return lanes

# --- damage, mercy frames and pickups ---

## Structures cost health, people cost conscience. Nothing costs both, and one
## collision can charge both pools — a gantry post takes half a life AND kills
## the person roped to it.
##
##   rock    one life, or two for the upright model. The obstacle the run is
##           lost to.
##   frame   one life, and the whole thing comes down with the body on it, so it
##           is also a person hit. Reached by a post when changing lanes, or by
##           the crossbeam when jumping high enough.
##   gantry  the hanging person, reached by jumping at a gantry in your own lane.
##           The timber is untouched, so it costs conscience only.
##   victim  a person on the rails. Conscience only.
func _on_train_hit(kind: String, obstacle: Area3D) -> void:
	if is_game_over:
		return
	# The scroll speed drives every launch, so debris reads as thrown forward at
	# any speed rather than dropping straight down.
	var hit_a_person := false
	# A dashing train takes no damage at all — but everything it touches still
	# happens. Structures burst apart against the shield, and people still count.
	var shielded := dash_left > 0.0
	match kind:
		"rock":
			# Mercy frames exist only for damage, because only damage ends the
			# run. Two boulders inside the window would take two lives for what
			# reads as one collision.
			if _train.invulnerable_for > 0.0:
				return
			if not shielded:
				# Per rock, not per class: the upright one costs two.
				lives = maxi(lives - obstacle.damage, 0)
				_train.grant_invulnerability()
			# Thrown clear either way, or the train visibly drives through a
			# boulder that is still standing.
			if obstacle.has_method("strike"):
				obstacle.strike(speed)
		"frame":
			if _train.invulnerable_for > 0.0:
				return
			if not shielded:
				lives = maxi(lives - FRAME_DAMAGE, 0)
				_train.grant_invulnerability()
			# strike() reports whether THIS call flung the body. A person already
			# torn off by an earlier clip must not be charged twice.
			hit_a_person = obstacle.strike(speed)
		"gantry":
			# The body area only. Its parent owns the animation, because the
			# timber has to stay standing.
			var frame: Node = obstacle.get_parent()
			hit_a_person = frame.strike_body(speed)
		_:
			hit_a_person = true
			if obstacle.has_method("strike"):
				obstacle.strike(speed)

	if hit_a_person:
		# NO invulnerability check on this branch, and no shield check either: a
		# person under the train is a person hit, always. Mercy frames and the
		# dash shield protect the train, not the conscience.
		people_hit += 1

	# Any hit wipes the multiplier. Without this, ploughing through a row is free
	# whenever the player is already out of conscience.
	#
	# The one exception is a SHIELDED hit on a structure: it cost nothing, so
	# charging the coin streak for it would make the dash a punishment for using
	# it. Hitting a person is not exempt — that is the point of the shield being
	# no protection at all against the ledger.
	if hit_a_person or not shielded:
		_clean_coins = 0
		coin_multiplier = 1
	_shake = HIT_SHAKE
	_audio.play_hit(kind)
	# The red vignette means DAMAGE. A shielded structure hit did none, so it gets
	# the shake and the noise but no alarm.
	if hit_a_person or not shielded:
		_hud.flash_hit(kind, lives)
	if lives <= 0:
		_game_over()

func _on_lane_changed(from_x: float, to_x: float) -> void:
	_hud.set_lever_lane(_train.lane)
	_lay_rail_transition(from_x, to_x)

## Drops in the pre-baked turnout joining the two lanes.
##
## The shape is FIXED — a lane change always covers the same lateral offset over
## the same length of track with the same easing — so it is baked once by
## tools/gen_rail_transition.py and simply instantiated here. Building the
## geometry at runtime on every switch was work that produced the identical mesh
## every time.
##
## Regenerate the scene if LANE_SWITCH_DISTANCE, the lane spacing, or
## Train.switch_ease() change; the baked curve has to match the path the train
## actually takes or it visibly rides off its own rails.
func _lay_rail_transition(from_x: float, to_x: float) -> void:
	# The baked asset spans exactly one lane gap, so it only lines up when the
	# switch starts from a lane centre. Train.is_switching() gates the input to
	# guarantee that; this catches any future path that bypasses the gate.
	if Track.LANE_X.find(snappedf(from_x, 0.01)) == -1:
		push_warning("rail transition requested from x=%.3f, not a lane centre" % from_x)
		return
	var trail: Node3D = rail_transition_scene.instantiate()
	trail.position = Vector3(from_x, RAIL_Y, 0.0)
	# The asset is baked for a RIGHTWARD switch; mirror it for the other way.
	if to_x < from_x:
		trail.scale = Vector3(-1.0, 1.0, 1.0)
	# Scrolls and despawns with everything else, but is NOT an obstacle.
	trail.add_to_group("decor")
	_obstacles.add_child(trail)

func _on_coin_collected(coin: Area3D) -> void:
	# Claim it FIRST. area_entered can fire twice for the same coin, and paying
	# before claiming hands out the reward twice.
	if not coin.collect():
		return
	coins += coin_multiplier
	_clean_coins += 1
	coin_multiplier = mini(
		1 + _clean_coins / COINS_PER_MULTIPLIER_STEP, MAX_COIN_MULTIPLIER)
	_audio.play_coin(coin_multiplier)
	_grant_owed_lives()
	_hud.refresh(distance, lives, speed, coins, coin_multiplier)

## Pays out every life the coin total has earned, while there is room for it. A
## while loop rather than a single check: one pickup is worth up to
## MAX_COIN_MULTIPLIER, and several thresholds can be owed at once if they went
## unclaimed at full health.
func _grant_owed_lives() -> void:
	var healed := 0
	while coins >= _next_heal_at and lives < START_LIVES:
		lives += 1
		_next_heal_at += COINS_PER_LIFE
		healed += 1
	if healed > 0:
		_hud.flash_heal(healed)

func _game_over() -> void:
	is_game_over = true
	# The rolling noise has to stop or the wreck keeps accelerating audibly.
	_audio.set_running(false)
	_restart_lockout = RESTART_LOCKOUT
	_train.controls_enabled = false
	_hud.show_game_over(distance, coins, people_hit, people_saved)

# --- agent observation ---

## Plain scalars only — the MCP bridge cannot serialize Vector2/Vector3.
func _mcp_state() -> Dictionary:
	return {
		"distance_m": snappedf(distance, 0.01),
		"speed": snappedf(speed, 0.01),
		"lives": lives,
		"max_lives": START_LIVES,
		"coins": coins,
		"people_hit": people_hit,
		"morality": morality(),
		"people_saved": people_saved,
		"magnet_left": snappedf(magnet_left, 0.01),
		"dash_left": snappedf(dash_left, 0.01),
		"lamp_left": snappedf(lamp_left, 0.01),
		"coin_multiplier": coin_multiplier,
		"is_game_over": is_game_over,
		"obstacle_count": _obstacles.get_child_count(),
		"upcoming": _upcoming(),
		"lane_x": Track.LANE_X,
		"max_speed": MAX_SPEED,
	}

## The next few things ahead, nearest first — lets an agent verify a dodge or a
## pickup was correct without taking a screenshot.
func _upcoming() -> Array:
	var ahead: Array = []
	for obstacle in _obstacles.get_children():
		var node := obstacle as Node3D
		if node.position.z > 2.0:
			continue
		# Scenery shares the Obstacles node so it scrolls for free, but it must
		# never be reported as something to dodge or collect. The old default of
		# "coin" for anything ungrouped made rail transitions look collectable.
		if not (node.is_in_group("obstacle") or node.is_in_group("coin")):
			continue
		var kind := "coin"
		if node.is_in_group("gantry"):
			kind = "gantry"
		elif node.is_in_group("victim"):
			kind = "victim"
		elif node.is_in_group("rock"):
			kind = "rock"
		ahead.append({
			"lane": Track.LANE_X.find(snappedf(node.position.x, 0.01)),
			"kind": kind,
			"distance_m": snappedf(-node.position.z, 0.01),
		})
	ahead.sort_custom(func(a, b): return a["distance_m"] < b["distance_m"])
	return ahead.slice(0, 8)
