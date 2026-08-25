extends Node3D

## The sky answers to the ledger. A run that spares people warms up and clears;
## a run that runs them down darkens and rains.
##
## CONTINUOUS, not stepped. Conscience moves one point at a time, so a threshold
## that flipped a switch would show as a visible snap on a single body — and the
## interesting states are the in-between ones anyway. Every value below is a lerp
## driven by one signed number, and the thresholds are only where that number
## reaches 0 and 1.

## Nothing at all happens inside this band. It has to be wide enough that ordinary
## play does not sit on the boundary flickering.
const DEAD_ZONE: float = 20.0
## Where the sky is fully sunny (or fully stormy). Between DEAD_ZONE and this the
## effect ramps smoothly.
##
## These two are THE tuning knobs, and worth knowing before turning them:
## conscience is structurally positive, because a row occupies one or two lanes of
## three and everyone in the others is spared for free. A train that never dodges
## at all still measures +81 after 2km. So the sunny half is reachable on a long
## run and the stormy half currently is not — see the note in README.
const FULL_AT: float = 100.0

## How fast the sky may move, in mood units per second. Conscience can jump by
## three when a row goes under the train, and the weather answering instantly
## reads as a glitch rather than a consequence.
const SLEW_PER_SEC: float = 0.22

# --- what "fully sunny" and "fully stormy" mean, per channel -----------------
##
## Both ends are deliberately far from neutral. The first pass kept the sunny end
## inside "a nicer blue sky" and the stormy end inside "a greyer blue sky", and the
## result was legible only side by side — on its own, neither read as weather. The
## sunny end is now a SUNSET (the hue moves, not just the brightness) and the
## stormy end is genuinely dark.
const SUN_ENERGY := Vector3(0.20, 1.10, 1.55)
const SKY_TOP_STORM := Color(0.06, 0.065, 0.085)
const SKY_TOP_NEUTRAL := Color(0.28, 0.35, 0.50)
## A SUNSET GRADIENT: violet overhead against an orange horizon, rather than a
## warmer version of the neutral blue. That is the hue change, and the two ends
## have to disagree — a sky that is warm from top to bottom washes the whole frame
## into one sepia tone and the train stops having a colour of its own (measured:
## at (0.80, 0.48, 0.36) up top, every surface in the shot was the same orange).
const SKY_TOP_SUNNY := Color(0.40, 0.36, 0.60)
const SKY_HORIZON_STORM := Color(0.19, 0.20, 0.23)
const SKY_HORIZON_NEUTRAL := Color(0.60, 0.62, 0.66)
## Strongly golden, and not just for looks: ambient light in this scene comes FROM
## THE SKY, so the sky's hue is what tints every surface the sun is not hitting
## directly. A saturated blue sunny sky measured colder on the track than the
## neutral one did — the blue ambient beat the warm directional light. Sampled
## rather than eyeballed; see the note in README.
const SKY_HORIZON_SUNNY := Color(1.00, 0.55, 0.26)
const SUN_COLOR_STORM := Color(0.52, 0.57, 0.68)
const SUN_COLOR_NEUTRAL := Color(1.00, 1.00, 1.00)
const SUN_COLOR_SUNNY := Color(1.00, 0.70, 0.42)
const FOG_DENSITY := Vector3(0.032, 0.0035, 0.0016)
const FOG_COLOR_STORM := Color(0.17, 0.18, 0.21)
const FOG_COLOR_NEUTRAL := Color(0.58, 0.62, 0.68)
const FOG_COLOR_SUNNY := Color(0.92, 0.60, 0.38)
const FOG_SKY_AFFECT := Vector3(1.0, 1.0, 0.30)

## The sun is a BILLBOARD placed ahead of the train, not the procedural sky's own
## disc. Two reasons, both measured:
##   * the sky's disc is drawn wherever the DirectionalLight points, and this
##     scene's light comes from behind — the disc lands off-camera. The visible
##     sky is a narrow band near the horizon (the camera looks down 20 degrees),
##     so anything above ~23 degrees of elevation is outside the frame.
##   * sun_angle_max has no alpha. Fading a sun IN needs one, and a sprite has it.
## Placed far enough out to sit behind every obstacle, near enough to stay inside
## the camera's range.
const SUN_POSITION := Vector3(0.0, 24.0, -90.0)
const SUN_SIZE: float = 21.0
## Red, and it only stays red because the disc is ALPHA-BLENDED rather than
## additive (see _build_sun). Added to a bright sunset sky, (1.0, 0.42, 0.20) came
## out as a pale yellow-white blob: every channel clipped.
const SUN_CORE := Color(1.0, 0.42, 0.20)

## Rain covers the visible track rather than the whole world: everything past the
## fog is invisible anyway.
##
## The near edge is what matters, and it is a narrow target. The camera sits at
## z = +8.5, y = 6.6, pitched 20 degrees down with an ~86-degree vertical field, so
## the bottom edge of a portrait screen looks at ground around z = +5 and the
## bottom THIRD of it covers z = +5 back to z = 0. A box that stopped at z = -2
## therefore left the lower third of the screen permanently dry — which is exactly
## what it did. It now reaches +6.
## Not further, though: the first version reached z = +13, i.e. past the lens, and
## perspective blew those drops up into white poles a metre wide on screen.
##
## Deliberately SMALLER than the visible world, not larger. The first version
## covered 26x68m, and a fixed number of drops spread over that much ground is
## thin everywhere; most of them were also far enough out to be lost in the fog.
## Density is what reads as heavy rain, so the volume is now only the stretch
## where a drop is actually legible — roughly a third of the footprint, at 40%
## more drops.
const RAIN_BOX := Vector3(16.0, 2.0, 34.0)
const RAIN_ORIGIN := Vector3(0.0, 15.0, -11.0)
const RAIN_PARTICLES: int = 1100
const RAIN_FALL_SPEED: float = 34.0
## Light rain is faint and short-streaked, heavy rain is bright and long. Both are
## driven WITHOUT touching `amount`: CPUParticles3D has no amount_ratio (that is a
## GPU-particles property), and assigning `amount` reallocates the pool, which
## visibly restarts the whole system mid-transition.
const RAIN_ALPHA_MAX: float = 0.5
const RAIN_STREAK := Vector2(0.45, 1.15)

@export var main_path: NodePath = NodePath("..")

var _main: Node
var _sun: DirectionalLight3D
var _env: Environment
var _sky: ProceduralSkyMaterial
var _rain: CPUParticles3D
var _rain_material: StandardMaterial3D
var _sun_disc: MeshInstance3D
var _sun_material: StandardMaterial3D
## Current position on the storm..sun axis, -1 to 1. Chases the target.
var _mood: float = 0.0

func _ready() -> void:
	_main = get_node_or_null(main_path)
	var world := get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
	_sun = get_parent().get_node_or_null("Sun") as DirectionalLight3D
	if world != null:
		_env = world.environment
		if _env != null and _env.sky != null:
			_sky = _env.sky.sky_material as ProceduralSkyMaterial
	_build_rain()
	_build_sun()
	# Apply once so a scene opened at conscience 0 is not left on whatever the
	# .tscn happened to have.
	_apply(0.0)

## The signed mood conscience asks for: 0 inside the dead zone, +/-1 at FULL_AT.
static func mood_for(conscience: int) -> float:
	var span: float = maxf(FULL_AT - DEAD_ZONE, 1.0)
	if float(conscience) > DEAD_ZONE:
		return clampf((float(conscience) - DEAD_ZONE) / span, 0.0, 1.0)
	if float(conscience) < -DEAD_ZONE:
		return -clampf((-float(conscience) - DEAD_ZONE) / span, 0.0, 1.0)
	return 0.0

func _process(delta: float) -> void:
	if _main == null:
		return
	var target: float = mood_for(_main.morality())
	_mood = move_toward(_mood, target, SLEW_PER_SEC * delta)
	_apply(_mood)

## One number in, every channel out. Split at zero because the neutral sky is not
## the midpoint between storm and sun — it is its own value, and a single lerp
## across the whole range would drift the default look.
func _apply(mood: float) -> void:
	var storm: float = maxf(-mood, 0.0)
	var sun: float = maxf(mood, 0.0)

	if _sun != null:
		_sun.light_energy = _pick(SUN_ENERGY, mood)
		_sun.light_color = _pick_color(
			SUN_COLOR_STORM, SUN_COLOR_NEUTRAL, SUN_COLOR_SUNNY, mood)

	if _sky != null:
		_sky.sky_top_color = _pick_color(
			SKY_TOP_STORM, SKY_TOP_NEUTRAL, SKY_TOP_SUNNY, mood)
		_sky.sky_horizon_color = _pick_color(
			SKY_HORIZON_STORM, SKY_HORIZON_NEUTRAL, SKY_HORIZON_SUNNY, mood)
		# The ground half of the procedural sky is what the distance reads as, so
		# it has to move with the top or the horizon line splits in two.
		_sky.ground_horizon_color = _sky.sky_horizon_color

	if _env != null:
		_env.fog_density = _pick(FOG_DENSITY, mood)
		_env.fog_light_color = _pick_color(
			FOG_COLOR_STORM, FOG_COLOR_NEUTRAL, FOG_COLOR_SUNNY, mood)
		# Fog tints the SKY too, at full strength by default — which flattened the
		# whole sunset into one orange field and hid the sky's own gradient
		# completely. Backed off as the sun comes out so the gradient survives; left
		# at full in a storm, where a sky lost in murk is the point.
		_env.fog_sky_affect = _pick(FOG_SKY_AFFECT, mood)

	if _sun_disc != null:
		# Grows as well as brightens: a faint small sun reads as "morning", a full
		# bright one as noon, and the two together make the ramp legible at a
		# glance instead of only in the corner of the eye.
		_sun_disc.visible = sun > 0.001
		_sun_disc.scale = Vector3.ONE * lerpf(0.55, 1.0, sun)
		if _sun_material != null:
			_sun_material.albedo_color.a = sun

	if _rain != null:
		_rain.emitting = storm > 0.001
		if _rain_material != null:
			_rain_material.albedo_color.a = RAIN_ALPHA_MAX * storm
		var streak: float = lerpf(RAIN_STREAK.x, RAIN_STREAK.y, storm)
		_rain.scale_amount_min = streak
		_rain.scale_amount_max = streak * 1.3

## Vector3 as (storm, neutral, sunny) — a compact way to write a three-stop ramp
## for a scalar without three separate constants.
func _pick(stops: Vector3, mood: float) -> float:
	if mood < 0.0:
		return lerpf(stops.y, stops.x, -mood)
	return lerpf(stops.y, stops.z, mood)

func _pick_color(storm: Color, neutral: Color, sunny: Color, mood: float) -> Color:
	if mood < 0.0:
		return neutral.lerp(storm, -mood)
	return neutral.lerp(sunny, mood)

## An additive billboard. Additive rather than plain alpha so it reads as light
## rather than as a pale sticker pinned to the sky, and fog-exempt so a 90-unit
## distance does not grey it out.
func _build_sun() -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(SUN_SIZE, SUN_SIZE)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# MIX, not ADD. Additive reads as light, which is what a sun ought to be, but
	# the sunset sky behind it is already bright: adding a red disc to it clipped
	# every channel and produced a white blob. Alpha blending puts the disc's own
	# colour on screen, which is the only way it reads as a RED sun.
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(SUN_CORE.r, SUN_CORE.g, SUN_CORE.b, 0.0)
	# A quad with a flat colour is a literal white SQUARE in the sky. The disc
	# comes from a radial alpha ramp: solid core, soft falloff, nothing at the
	# corners. Same GradientTexture2D trick the HUD vignette uses.
	mat.albedo_texture = _sun_texture()
	mat.disable_fog = true
	mat.disable_receive_shadows = true
	mesh.material = mat
	_sun_material = mat

	_sun_disc = MeshInstance3D.new()
	_sun_disc.name = "SunDisc"
	_sun_disc.mesh = mesh
	_sun_disc.position = SUN_POSITION
	_sun_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sun_disc.visible = false
	add_child(_sun_disc)

## Solid to 30% of the radius, then a long falloff — the falloff is the glow, and
## it is what stops the edge reading as a cut-out.
func _sun_texture() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.30, 0.52, 1.0])
	grad.colors = PackedColorArray([
		Color(1, 1, 1, 1), Color(1, 1, 1, 0.92),
		Color(1, 0.95, 0.82, 0.32), Color(1, 0.9, 0.7, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	return tex

## CPUParticles3D, not GPUParticles3D: the mobile export runs on
## gl_compatibility, and CPU particles are the ones guaranteed to simulate there.
## 900 thin quads is cheap because they are unshaded and never cast shadows.
func _build_rain() -> void:
	var mesh := QuadMesh.new()
	# Tall and narrow, so a falling quad reads as a streak.
	# Thin. A drop only has to be a hairline to read as rain, and at 0.035 the
	# near ones looked like scaffolding.
	mesh.size = Vector2(0.018, 0.60)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.72, 0.78, 0.88, 0.5)
	# Billboarded so the streaks face the camera from any angle, with y kept
	# vertical — rain does not tumble.
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.disable_receive_shadows = true
	# Heavy rain comes with dense fog (0.032 against 0.0035 neutral), and a fogged
	# drop is tinted toward the storm's own dark grey — which is to say erased. The
	# rain was nearly invisible in a downpour until this was turned off: the harder
	# it rained, the less rain you could see.
	mat.disable_fog = true
	mesh.material = mat
	_rain_material = mat

	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.mesh = mesh
	_rain.amount = RAIN_PARTICLES
	_rain.lifetime = (RAIN_ORIGIN.y + 2.0) / RAIN_FALL_SPEED
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = RAIN_BOX * 0.5
	_rain.direction = Vector3(0.0, -1.0, 0.0)
	_rain.spread = 0.0
	_rain.initial_velocity_min = RAIN_FALL_SPEED
	_rain.initial_velocity_max = RAIN_FALL_SPEED * 1.15
	_rain.gravity = Vector3(0.0, -6.0, 0.0)
	_rain.position = RAIN_ORIGIN
	_rain.emitting = false
	add_child(_rain)
