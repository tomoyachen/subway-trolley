extends Node3D

## Builds the horseshoe magnet: two straight legs joined at the top by a real
## semicircular arc.
##
## It used to be three boxes — two legs and a flat bar across the top — and at
## gameplay distance that reads as a lowercase "n" or a doorway, not a magnet.
## The arc is the whole silhouette, so it has to actually curve.
##
## Built in code rather than authored in the .tscn because the arc is eight
## segments whose transforms are derived from one radius: hand-writing eight
## Transform3D literals invites exactly the row-versus-column mistake that has
## already silently flipped a camera in this project.

## Half the distance between the legs, and therefore the arc's radius — the arc
## has to spring from the leg centres or there is a visible kink at the joint.
const HALF_SPAN: float = 0.21
const BAR_RADIUS: float = 0.085
## Short legs on purpose. At 0.44 the whole thing stood 0.80 tall against 0.59
## wide — a ratio of 1.36, which reads as a tuning fork or an upside-down U. A
## horseshoe magnet is about as wide as it is tall, so the legs only need to be
## long enough to show below the arc: 0.24 puts the ratio at 0.97.
const LEG_LENGTH: float = 0.24
## Where the legs end and the arc begins.
const SHOULDER_Y: float = 0.22
## Silver pole tips. A plain red U still reads as a letter; the two-tone ends are
## what say "magnet". Shortened with the legs to keep the same proportion.
const TIP_LENGTH: float = 0.11
## Eight segments over 180 degrees is 22.5 degrees per joint — at this size the
## facets are well under a pixel of deviation, and it matches the chunky look of
## everything else in the scene.
const ARC_SEGMENTS: int = 8

func _ready() -> void:
	var red := _material(Color(0.87, 0.16, 0.16), 0.3, true)
	var steel := _material(Color(0.86, 0.88, 0.92), 0.8, false)

	var leg := CylinderMesh.new()
	leg.top_radius = BAR_RADIUS
	leg.bottom_radius = BAR_RADIUS
	leg.height = LEG_LENGTH
	leg.radial_segments = 10
	leg.rings = 1

	var tip := CylinderMesh.new()
	tip.top_radius = BAR_RADIUS
	tip.bottom_radius = BAR_RADIUS
	tip.height = TIP_LENGTH
	tip.radial_segments = 10
	tip.rings = 1

	var leg_centre_y: float = SHOULDER_Y - LEG_LENGTH * 0.5
	for side in [-1.0, 1.0]:
		_add(leg, red, Transform3D(Basis(), Vector3(side * HALF_SPAN, leg_centre_y, 0.0)))
		_add(tip, steel, Transform3D(Basis(), Vector3(
			side * HALF_SPAN, leg_centre_y - (LEG_LENGTH + TIP_LENGTH) * 0.5, 0.0)))

	_add_arc(red)

## The arc as a chain of cylinders spanning chord to chord. Each one is stretched
## to its chord length so the ends meet on the circle instead of leaving gaps.
func _add_arc(material: StandardMaterial3D) -> void:
	var step: float = PI / float(ARC_SEGMENTS)
	var chord: float = 2.0 * HALF_SPAN * sin(step * 0.5)
	var segment := CylinderMesh.new()
	segment.top_radius = BAR_RADIUS
	segment.bottom_radius = BAR_RADIUS
	# Slightly long so consecutive segments overlap rather than showing a seam.
	segment.height = chord * 1.08
	segment.radial_segments = 10
	segment.rings = 1
	for i in ARC_SEGMENTS:
		var a0: float = PI - float(i) * step
		var a1: float = PI - float(i + 1) * step
		var p0 := _on_arc(a0)
		var p1 := _on_arc(a1)
		var d: Vector3 = p1 - p0
		# A cylinder's own axis is +Y. Rotating +Y by t about +Z gives
		# (-sin t, cos t, 0), so matching the chord means t = atan2(-dx, dy).
		# Everything here lies in the XY plane, which is what makes a single
		# angle enough instead of a full look-at basis.
		var t: float = atan2(-d.x, d.y)
		_add(segment, material, Transform3D(Basis(Vector3(0, 0, 1), t), (p0 + p1) * 0.5))

func _on_arc(angle: float) -> Vector3:
	return Vector3(cos(angle) * HALF_SPAN, SHOULDER_Y + sin(angle) * HALF_SPAN, 0.0)

func _add(mesh: Mesh, material: StandardMaterial3D, xform: Transform3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.transform = xform
	add_child(node)

func _material(albedo: Color, metallic: float, glow: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = 0.35
	if glow:
		mat.emission_enabled = true
		mat.emission = albedo.darkened(0.15)
		mat.emission_energy_multiplier = 0.3
	return mat
