extends Node3D

## Builds the lamp power-up: a light bulb, glass envelope over a screw base.
##
## The glass is EMISSIVE AND TRANSLUCENT, and both halves matter. Emissive alone
## is a solid yellow ball; translucent alone disappears against a bright sky. The
## item's whole promise is "this will light things up", so it has to look lit.
##
## It also has to read in the dark, because the run that most wants a lamp is the
## run in a storm — which is exactly when every other pickup's silhouette stops
## working.

const GLASS_RADIUS: float = 0.20
## Squashed slightly: a perfect sphere on a stem reads as a lollipop, and the
## bulb's real profile is wider than it is tall above the neck.
const GLASS_SQUASH: float = 0.92
const GLASS_Y: float = 0.34
## The waist between envelope and base. A bulb without one is a ball on a can.
const NECK_HEIGHT: float = 0.09
const NECK_RADIUS: float = 0.115
const BASE_HEIGHT: float = 0.17
const BASE_RADIUS: float = 0.125
## Screw thread, faked as three stacked rings — at this size actual helical
## geometry would be invisible and the ridges are the only cue that says "screw
## base" rather than "grey cylinder".
const THREAD_COUNT: int = 3
const THREAD_RADIUS: float = 0.014
## The filament, a bright core floating inside the glass. Without it the
## envelope is a frosted blob; with it there is something to be lit BY.
const FILAMENT_RADIUS: float = 0.062

const GLASS_COLOR := Color(1.0, 0.93, 0.62, 0.55)
const FILAMENT_COLOR := Color(1.0, 0.97, 0.80)
const BRASS_COLOR := Color(0.72, 0.62, 0.36)
const CONTACT_COLOR := Color(0.28, 0.28, 0.30)

func _ready() -> void:
	var brass := _material(BRASS_COLOR, 0.85, 0.0, false)
	var contact := _material(CONTACT_COLOR, 0.6, 0.0, false)
	var filament := _material(FILAMENT_COLOR, 0.0, 2.4, false)
	var glass := _material(GLASS_COLOR, 0.0, 0.9, true)

	var core := SphereMesh.new()
	core.radius = FILAMENT_RADIUS
	core.height = FILAMENT_RADIUS * 2.0
	core.radial_segments = 10
	core.rings = 6
	_add(core, filament, Transform3D(Basis(), Vector3(0.0, GLASS_Y, 0.0)))

	# Added AFTER the filament so alpha-blended glass sorts in front of the solid
	# core it is meant to be enclosing.
	var envelope := SphereMesh.new()
	envelope.radius = GLASS_RADIUS
	envelope.height = GLASS_RADIUS * 2.0 * GLASS_SQUASH
	envelope.radial_segments = 18
	envelope.rings = 10
	_add(envelope, glass, Transform3D(Basis(), Vector3(0.0, GLASS_Y, 0.0)))

	var neck := CylinderMesh.new()
	neck.top_radius = NECK_RADIUS
	neck.bottom_radius = BASE_RADIUS
	neck.height = NECK_HEIGHT
	neck.radial_segments = 12
	neck.rings = 1
	var neck_y: float = GLASS_Y - GLASS_RADIUS * GLASS_SQUASH - NECK_HEIGHT * 0.35
	_add(neck, brass, Transform3D(Basis(), Vector3(0.0, neck_y, 0.0)))

	var base := CylinderMesh.new()
	base.top_radius = BASE_RADIUS
	base.bottom_radius = BASE_RADIUS * 0.86
	base.height = BASE_HEIGHT
	base.radial_segments = 12
	base.rings = 1
	var base_centre: float = neck_y - NECK_HEIGHT * 0.5 - BASE_HEIGHT * 0.5
	_add(base, brass, Transform3D(Basis(), Vector3(0.0, base_centre, 0.0)))

	_add_threads(brass, base_centre)

	# The solder tip at the very bottom, dark against the brass.
	var tip := SphereMesh.new()
	tip.radius = 0.055
	tip.height = 0.08
	tip.radial_segments = 10
	tip.rings = 5
	_add(tip, contact, Transform3D(Basis(),
		Vector3(0.0, base_centre - BASE_HEIGHT * 0.5, 0.0)))

func _add_threads(material: StandardMaterial3D, base_centre: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = BASE_RADIUS * 0.90
	ring.outer_radius = BASE_RADIUS * 0.90 + THREAD_RADIUS * 2.0
	ring.rings = 12
	ring.ring_segments = 6
	for i in THREAD_COUNT:
		# Spread across the base's height, inset at both ends so the top and
		# bottom rims stay clean.
		var t: float = (float(i) + 0.5) / float(THREAD_COUNT)
		var y: float = base_centre + BASE_HEIGHT * (0.5 - t) * 0.8
		_add(ring, material, Transform3D(Basis(), Vector3(0.0, y, 0.0)))

func _add(mesh: Mesh, material: StandardMaterial3D, xform: Transform3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.transform = xform
	add_child(node)

func _material(
		albedo: Color, metallic: float, glow: float,
		translucent: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = 0.3
	if translucent:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		# Both faces: the back of the envelope showing through the front is what
		# makes it read as a hollow bulb rather than a coloured disc.
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = albedo
		mat.emission_energy_multiplier = glow
	return mat
