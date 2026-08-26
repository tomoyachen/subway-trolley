extends Node3D

## Builds the dash power-up: a stubby rocket standing on its exhaust plume.
##
## Same reasoning as magnet_shape.gd — the parts are derived from one radius and
## the fins are placed by rotating around Y, so writing the transforms by hand
## invites exactly the row-versus-column mistake that has already flipped a
## camera in this project.
##
## PROPORTIONS ARE THE WHOLE JOB. At pickup distance the silhouette is maybe
## thirty pixels tall, and a slim rocket at that size is a stick. The body is
## therefore only about twice as tall as it is wide, and the nose cone is a full
## third of the height, which is what makes the pointed end read at all.

const BODY_RADIUS: float = 0.17
const BODY_HEIGHT: float = 0.34
## Where the body ends and the cone begins.
const SHOULDER_Y: float = 0.30
const NOSE_HEIGHT: float = 0.26
## Fins jut past the body, because the outline is doing all the work: a fin
## flush with the hull disappears completely against it.
const FIN_SPAN: float = 0.15
const FIN_HEIGHT: float = 0.19
const FIN_THICKNESS: float = 0.035
const FIN_COUNT: int = 3
## The exhaust doubles as the item's own glow — it is the only emissive part, so
## a rocket seen against dark storm sky still announces itself.
const FLAME_HEIGHT: float = 0.22
const FLAME_RADIUS: float = 0.12

const HULL_COLOR := Color(0.94, 0.95, 0.97)
const TRIM_COLOR := Color(0.90, 0.24, 0.20)
const FLAME_COLOR := Color(1.0, 0.62, 0.15)
const WINDOW_COLOR := Color(0.35, 0.72, 0.95)

func _ready() -> void:
	var hull := _material(HULL_COLOR, 0.25, 0.0)
	var trim := _material(TRIM_COLOR, 0.2, 0.35)
	var flame := _material(FLAME_COLOR, 0.0, 1.5)
	var glass := _material(WINDOW_COLOR, 0.6, 0.5)

	var body := CylinderMesh.new()
	body.top_radius = BODY_RADIUS
	body.bottom_radius = BODY_RADIUS
	body.height = BODY_HEIGHT
	body.radial_segments = 12
	body.rings = 1
	_add(body, hull, Transform3D(Basis(), Vector3(0.0, SHOULDER_Y - BODY_HEIGHT * 0.5, 0.0)))

	# A cylinder with a zero top radius IS a cone, and reusing CylinderMesh keeps
	# the facet count matched to the body so the seam does not show.
	var nose := CylinderMesh.new()
	nose.top_radius = 0.0
	nose.bottom_radius = BODY_RADIUS
	nose.height = NOSE_HEIGHT
	nose.radial_segments = 12
	nose.rings = 1
	_add(nose, trim, Transform3D(Basis(), Vector3(0.0, SHOULDER_Y + NOSE_HEIGHT * 0.5, 0.0)))

	# The porthole sits proud of the hull rather than inset: a flush disc is
	# invisible at this size, and a bump catches the light.
	var port := SphereMesh.new()
	port.radius = 0.075
	port.height = 0.15
	port.radial_segments = 10
	port.rings = 6
	_add(port, glass, Transform3D(Basis(), Vector3(0.0, SHOULDER_Y - 0.11, BODY_RADIUS * 0.72)))

	_add_fins(trim)

	var plume := CylinderMesh.new()
	plume.top_radius = FLAME_RADIUS
	plume.bottom_radius = 0.0
	plume.height = FLAME_HEIGHT
	plume.radial_segments = 10
	plume.rings = 1
	var base_y: float = SHOULDER_Y - BODY_HEIGHT
	_add(plume, flame, Transform3D(Basis(), Vector3(0.0, base_y - FLAME_HEIGHT * 0.5, 0.0)))

## Three fins at 120 degrees. Each is a box pushed out to the hull and turned to
## face outward, so it reads as a blade rather than as a tab stuck on the side.
func _add_fins(material: StandardMaterial3D) -> void:
	var fin := BoxMesh.new()
	fin.size = Vector3(FIN_THICKNESS, FIN_HEIGHT, FIN_SPAN * 2.0)
	var base_y: float = SHOULDER_Y - BODY_HEIGHT
	for i in FIN_COUNT:
		var angle: float = TAU * float(i) / float(FIN_COUNT)
		# Rotate about +Y, then push along the rotated +Z. Doing it in that order
		# means one basis serves as both the orientation and the direction the
		# offset is measured in.
		var basis := Basis(Vector3(0, 1, 0), angle)
		var offset: Vector3 = basis * Vector3(0.0, 0.0, BODY_RADIUS * 0.55)
		_add(fin, material, Transform3D(basis,
			offset + Vector3(0.0, base_y + FIN_HEIGHT * 0.35, 0.0)))

func _add(mesh: Mesh, material: StandardMaterial3D, xform: Transform3D) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.transform = xform
	add_child(node)

func _material(albedo: Color, metallic: float, glow: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.metallic = metallic
	mat.roughness = 0.35
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = albedo
		mat.emission_energy_multiplier = glow
	return mat
