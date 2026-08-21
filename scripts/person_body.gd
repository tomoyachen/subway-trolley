class_name PersonBody
extends RefCounted

## Shared builder for "a Kenney character laid flat and tied with rope". Used by
## both the people on the rails and the one strung up on the overhead frame, so
## the measured per-model offsets live in exactly one place.

## Raw per-model measurements taken from the GLBs. The pack's pivots are not
## consistent, so the offsets have to be derived per model:
##   y_max   standing height — becomes the across-track extent once laid flat
##   x_size  width — becomes the along-track extent once laid flat
const MODELS: Array[Dictionary] = [
	{"scene": preload("res://assets/kenney/characters/character-male-a.glb"),
		"y_max": 0.6713, "x_size": 0.6640},
	{"scene": preload("res://assets/kenney/characters/character-male-b.glb"),
		"y_max": 0.6613, "x_size": 0.6640},
	{"scene": preload("res://assets/kenney/characters/character-male-d.glb"),
		"y_max": 0.7218, "x_size": 0.6640},
	{"scene": preload("res://assets/kenney/characters/character-male-f.glb"),
		"y_max": 0.6713, "x_size": 0.6640},
	{"scene": preload("res://assets/kenney/characters/character-female-b.glb"),
		"y_max": 0.7234, "x_size": 0.6640},
	{"scene": preload("res://assets/kenney/characters/character-female-c.glb"),
		"y_max": 0.7755, "x_size": 0.6640},
	{"scene": preload("res://assets/kenney/characters/character-female-d.glb"),
		"y_max": 0.7755, "x_size": 0.6640},
	{"scene": preload("res://assets/kenney/characters/character-female-f.glb"),
		"y_max": 0.6713, "x_size": 0.6640},
]

## Largest values across MODELS, so a hitbox sized from these never depends on
## which model got picked. Re-measure if the pool changes.
##
## Four men and four women. The other four characters in the pack are absent on
## purpose, and every one of them was pulling a shared maximum upward:
##   male-c    is the police officer, reserved for the arrest screen
##   male-e    is the switch operator in the HUD corner; having him also turn up
##             tied to the rails reads as a mistake
##   female-a  holds props with her arms outspread — x_size 1.0988 against
##             0.7672 for everyone else, which would have lengthened EVERY
##             victim's along-track hitbox by a third
##   female-e  is the thickest model at 0.5271 against 0.4995, and thickness is
##             what a jump has to clear
##
## That last one is the reason the pool is worth curating rather than just taking
## whatever the pack ships: the hitbox is sized to the LARGEST model so that
## difficulty never depends on a random pick, so one outlier taxes all eight.
const WIDEST_ACROSS: float = 0.7755
const THICKEST: float = 0.4995
const LONGEST_ALONG: float = 0.6640

## Bodies are posed, not left in the imported bind pose. The bind pose is a
## T-pose with the arms straight out, and since local X becomes the ALONG-TRACK
## extent once laid flat, those arms were adding 13.5% to the hitbox length that
## a jump has to clear — measured 0.7672 arms-out against 0.6640 arms-down.
##
## Measured across all 32 clips in the pack: every arms-at-the-sides pose comes
## out at 0.6640, and the only narrower standing poses (holding-both at 0.4606,
## holding-right at 0.5623) hold the arms FORWARD rather than down.
const POSE_ANIM := "idle"

## The scale both obstacle types build at. Kept here so the hitboxes declared in
## the scenes can be checked against the model measurements.
const BODY_SCALE_REFERENCE: float = 1.45

## Height above the railhead that every body's CENTRE is aligned to — a single
## typical value, applied to all models.
##
## Deliberately not "rest the lowest vertex on the rails". These are chibi
## models whose heads protrude further than their torsos, so lowest-point
## alignment actually put the HEAD on the rails and lifted the torso up to 0.17
## clear of them, by a different amount for every model. Centre alignment makes
## every body sit the same way; the cost is a little clipping at the head or a
## little float, neither of which is visible at gameplay distance.
const BODY_CENTRE_HEIGHT: float = 0.2

## Where the head mesh bottoms out, i.e. the neck line, in model-local units.
## Identical across all four models (measured), and NOT proportional to height:
## the head is roughly half the body on these proportions, so bands placed by
## fraction-of-height end up tied across the face.
const NECK_Y: float = 0.3432

## Rope positions between the feet and the neck, as fractions of NECK_Y. Three
## bands: shins, hips, and chest. NOT proportional to total height — the head is
## roughly half the body on these proportions, so bands placed by
## fraction-of-height end up tied across the face.
const ROPE_BANDS: Array[float] = [0.18, 0.5, 0.82]

## Bones whose geometry must NOT size a rope ring.
##
## The rope goes around the TORSO AND LEGS. The arms hang alongside them and are
## not what is being bound, but with the arms posed DOWN they occupy every band
## from the chest to the shins — and they stand well clear of the body, so
## letting them into the fit inflated every ring. Measured on male-a at the shin
## band: 0.2722 with the arms against 0.1489 for the legs alone, i.e. the ankle
## rope came out 83% oversize, hanging visibly loose across the track.
##
## Tucking the arms in instead was tried and abandoned: adducting the arm bones
## only reaches 0.2153 at 32 degrees, which is still 45% oversize and by then the
## arms are folded across the crotch.
const ARM_BONES: Array[String] = ["arm-left", "arm-right"]

## Slack around each band, PER BAND, in model-local units.
##
## 0.022 was a skin-tight fit measured off the mesh and looked pinched — rope has
## thickness and a real binding leaves a little air — so the hips and chest sit at
## 0.038.
##
## The shins are tighter on purpose. Their band is not wide because of the arms
## (those are excluded, see ARM_BONES); it is wide because on these chibi
## proportions the two legs side by side genuinely measure about the same as the
## hips — 0.149 against 0.151 model-local. True, and it still looks wrong: an
## ankle rope drawn the same size as the one round the torso reads as a mistake.
## 0.028 brings that ring to 0.50 along the track against the hips' 0.53, which is
## the smallest it goes before it starts cutting into the legs.
const CLEARANCE: Array[float] = [0.028, 0.038, 0.038]

## Lays a standing character flat across the rails: the local up-axis becomes
## world X (head-to-toe across the track) and local depth becomes world Y (body
## thickness becomes height).
##
## Basis(x, y, z) takes COLUMN vectors — unlike the nine-float Transform3D
## constructor, which takes ROWS. Using this form avoids transposing the matrix
## by accident, which silently reverses the rotation.
const LAY_FLAT := Basis(Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0))

static var _rope_material: StandardMaterial3D
static var _rope_mesh: TorusMesh
static var _measurements: Dictionary = {}

## Adds one laid-flat character, with its rope, under `parent`. Returns the
## across-track (X) extent of the body that was built.
static func build(parent: Node3D, body_scale: float, model_index: int) -> float:
	var index := model_index % MODELS.size()
	var data: Dictionary = MODELS[index]
	var model: Node3D = (data["scene"] as PackedScene).instantiate()
	model.name = "Character"
	# In the tree first: the AnimationPlayer's track paths and the skeleton only
	# resolve once the node is parented.
	parent.add_child(model)
	_apply_pose(model)
	var measured: Dictionary = _measure(model, index)
	model.transform = Transform3D(
		LAY_FLAT.scaled(Vector3.ONE * body_scale),
		Vector3(
			# Centre the body across the lane: the pivot is at the feet, so
			# without this the head hangs out one side.
			-float(data["y_max"]) * 0.5 * body_scale,
			# Body centre to the shared height. Local Z maps to world Y.
			BODY_CENTRE_HEIGHT - float(measured["centre_z"]) * body_scale,
			0.0))
	# Rope is a CHILD OF THE BODY, positioned in the body's own local space, so
	# it is defined relative to the person and never to the ground. However the
	# body is placed, scaled, or knocked flying, the rope goes with it.
	_add_rope(model, measured["slabs"])
	return float(data["y_max"]) * body_scale

## Freezes the body into POSE_ANIM's first frame and then drops the
## AnimationPlayer: the pose lives in the skeleton once applied, and a screenful
## of obstacles does not need dozens of players ticking to hold a static pose.
static func _apply_pose(model: Node3D) -> void:
	var player := model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if player == null or not player.has_animation(POSE_ANIM):
		return
	player.play(POSE_ANIM)
	# update=true applies it immediately rather than on the next frame.
	player.seek(0.0, true)
	player.queue_free()

static func _ensure_rope_resources() -> void:
	if _rope_material == null:
		_rope_material = StandardMaterial3D.new()
		_rope_material.albedo_texture = _make_rope_texture()
		# Repeated around the ring so the diagonal twist reads as laid rope.
		_rope_material.uv1_scale = Vector3(7.0, 2.0, 1.0)
		_rope_material.roughness = 0.85
		# A whisper of emission only. Hemp is much less visible at range than
		# the red marker it replaced; this claws a little back without glowing.
		_rope_material.emission_enabled = true
		_rope_material.emission = Color(0.62, 0.5, 0.32)
		_rope_material.emission_energy_multiplier = 0.18
	if _rope_mesh == null:
		_rope_mesh = TorusMesh.new()
		_rope_mesh.inner_radius = 0.54
		_rope_mesh.outer_radius = 0.62
		# Deliberately coarse: three rings per body across a screenful of
		# obstacles adds up, and nobody counts segments at this distance.
		_rope_mesh.rings = 10
		_rope_mesh.ring_segments = 6

## Exposed so the overhead frame can hang its body with strands of matching rope.
static func rope_material() -> StandardMaterial3D:
	_ensure_rope_resources()
	return _rope_material

## Real rings around the body, not straps laid over it: two flat straps read as
## "sticks on a corpse", a closed loop reads as rope.
##
## Each ring is fitted to the slice of body it sits on, ARMS EXCLUDED (see
## ARM_BONES). One shared diameter cannot work, and the measurements say why: the
## torso-and-legs slice runs from about +/-0.13 at the chest to +/-0.16 at the
## hips, so a single size floats at one band while cutting through another.
static func _add_rope(model: Node3D, slabs: Array) -> void:
	_ensure_rope_resources()

	var rope := Node3D.new()
	rope.name = "Rope"
	model.add_child(rope)

	# In the body's own space the long axis IS local Y, which is also the torus
	# axis — so no rotation is needed at all, only a per-axis scale to match the
	# slice. That simplification is the point of working in the body's frame.
	for i in slabs.size():
		var slab: Dictionary = slabs[i]
		var clearance: float = CLEARANCE[mini(i, CLEARANCE.size() - 1)]
		var ring := MeshInstance3D.new()
		ring.mesh = _rope_mesh
		ring.material_override = _rope_material
		ring.transform = Transform3D(
			Basis(
				Vector3((float(slab["x_half"]) + clearance) / _rope_mesh.outer_radius, 0.0, 0.0),
				Vector3(0.0, 1.0, 0.0),
				Vector3(0.0, 0.0, (float(slab["z_half"]) + clearance) / _rope_mesh.outer_radius)),
			Vector3(float(slab["x_centre"]), float(slab["y"]), float(slab["z_centre"])))
		rope.add_child(ring)

## Measures the body in MODEL-LOCAL space, so the numbers are independent of how
## the body is later placed or scaled. Cached per model — every instance of a
## model measures identically, so the vertex walk only happens once.
##
## The head is excluded throughout: it is the widest and most protruding part of
## a chibi model and would dominate any measurement it appeared in.
static func _measure(model: Node3D, model_index: int) -> Dictionary:
	if _measurements.has(model_index):
		return _measurements[model_index]

	var to_local: Transform3D = model.global_transform.affine_inverse()
	# Bands are fitted to the body the rope is actually around — arms excluded.
	var points: Array[Vector3] = []
	for w in skinned_world_points(model, false, false):
		points.append(to_local * w)

	# The depth centre is a placement value for the WHOLE body, so it keeps the
	# arms: leaving them out would shift every body by half an arm's thickness.
	var z_lo := INF
	var z_hi := -INF
	for w in skinned_world_points(model):
		var v: Vector3 = to_local * w
		z_lo = minf(z_lo, v.z)
		z_hi = maxf(z_hi, v.z)

	const SLAB := 0.05
	var slabs: Array = []
	for fraction in ROPE_BANDS:
		var y: float = NECK_Y * fraction
		var x_lo := INF
		var x_hi := -INF
		var band_z_lo := INF
		var band_z_hi := -INF
		for v in points:
			if absf(v.y - y) > SLAB:
				continue
			x_lo = minf(x_lo, v.x)
			x_hi = maxf(x_hi, v.x)
			band_z_lo = minf(band_z_lo, v.z)
			band_z_hi = maxf(band_z_hi, v.z)
		if x_lo > x_hi:
			continue  # no geometry here; better no ring than one in mid-air
		slabs.append({
			"y": y,
			"x_centre": (x_lo + x_hi) * 0.5,
			"x_half": (x_hi - x_lo) * 0.5,
			"z_centre": (band_z_lo + band_z_hi) * 0.5,
			"z_half": (band_z_hi - band_z_lo) * 0.5,
		})

	# The chest band is the NARROWEST slice of all three — the torso has already
	# tapered toward the neck, measuring 0.126 across against 0.171 at the hips —
	# so fitting it to its own slice made the topmost rope look undersized next to
	# the other two, as if it were a different, thinner rope. It is raised to the
	# largest band instead: a binding that runs up the body does not get daintier
	# as it approaches the neck.
	if slabs.size() == ROPE_BANDS.size():
		var widest := 0.0
		var thickest := 0.0
		for slab in slabs:
			widest = maxf(widest, float(slab["x_half"]))
			thickest = maxf(thickest, float(slab["z_half"]))
		var chest: Dictionary = slabs[slabs.size() - 1]
		chest["x_half"] = widest
		chest["z_half"] = thickest

	var result := {"centre_z": (z_lo + z_hi) * 0.5, "slabs": slabs}
	_measurements[model_index] = result
	return result

## Vertices of the POSED body in WORLD space.
##
## The head is excluded BY DEFAULT because it is the widest and most protruding
## part of a chibi model and would dominate the rope-band fitting it was written
## for. Callers checking how the whole body sits — its centring in the lane, its
## overall extent — must pass include_head, or they measure a headless torso and
## conclude the body is off-centre by half a head.
##
## World, not model-local, on purpose: callers need different spaces, and having
## this return "the model's space" invited exactly one bug — the rope test
## multiplied by the model transform a second time and measured a body nearly
## three times its real height.
##
## Mesh.surface_get_arrays() returns BIND-POSE vertices and
## MeshInstance3D.get_aabb() returns bind-pose bounds — neither moves when bones
## do. Measuring either one reports the T-pose no matter what is on screen, which
## is how the rope rings ended up fitted to outspread arms. So the skinning is
## done by hand: blend each vertex by its bone weights.
## `include_arms = false` drops every vertex whose dominant bone is an arm — see
## ARM_BONES. There is one mesh for the whole body, so this cannot be done by
## skipping nodes the way the head is.
static func skinned_world_points(
		model: Node3D, include_head := false, include_arms := true) -> Array[Vector3]:
	var points: Array[Vector3] = []
	var stack: Array = [model]
	while stack.size() > 0:
		var cur: Node = stack.pop_back()
		# The rope is a CHILD of the body, so an unfiltered walk measures the
		# rings as if they were flesh — and then every "does the ring enclose the
		# body" check compares the rings against themselves and reports a slack
		# of exactly 0.000, which looks like a perfect fit rather than a bug.
		if String(cur.name) == "Rope":
			continue
		for c in cur.get_children():
			stack.append(c)
		if not (cur is MeshInstance3D):
			continue
		if not include_head and "head" in String(cur.name):
			continue
		var mi := cur as MeshInstance3D
		var skeleton := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var skin: Skin = mi.skin
		var mesh: Mesh = mi.mesh
		if skeleton == null or skin == null:
			for si in mesh.get_surface_count():
				for v in mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
					points.append(mi.global_transform * v)
			continue
		# One matrix per bind index, built once rather than per vertex.
		var mats: Array[Transform3D] = []
		var is_arm: Array[bool] = []
		for bi in skin.get_bind_count():
			# glTF skins bind by NAME, so get_bind_bone() returns -1 here.
			var bone: int = skin.get_bind_bone(bi)
			if bone < 0:
				bone = skeleton.find_bone(skin.get_bind_name(bi))
			mats.append(skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bi))
			is_arm.append(skeleton.get_bone_name(bone) in ARM_BONES)
		var to_world: Transform3D = skeleton.global_transform
		for si in mesh.get_surface_count():
			var arrays: Array = mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per: int = bones.size() / maxi(verts.size(), 1)
			for vi in verts.size():
				var posed := Vector3.ZERO
				# Classified by the HEAVIEST bone, not by "any arm weight": the
				# shoulder seam blends arm and torso, so dropping every vertex
				# with a trace of arm weight would eat into the ribs.
				var top_weight := 0.0
				var arm := false
				for k in per:
					var w: float = weights[vi * per + k]
					if w > 0.0:
						var bind: int = bones[vi * per + k]
						posed += (mats[bind] * verts[vi]) * w
						if w > top_weight:
							top_weight = w
							arm = is_arm[bind]
				if arm and not include_arms:
					continue
				points.append(to_world * posed)
	return points

## Hemp with a dark diagonal twist, generated rather than shipped as an asset —
## it is 24x24 pixels of solid colour and a stripe.
static func _make_rope_texture() -> ImageTexture:
	const SIZE := 24
	var hemp := Color(0.78, 0.63, 0.40)
	var twist := Color(0.40, 0.28, 0.15)
	var image := Image.create(SIZE, SIZE, false, Image.FORMAT_RGB8)
	for y in SIZE:
		for x in SIZE:
			image.set_pixel(x, y, twist if (x + y) % 8 < 3 else hemp)
	return ImageTexture.create_from_image(image)
