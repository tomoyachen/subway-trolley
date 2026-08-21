extends Area3D

## Spun about world Y so the disc catches the light and flashes edge-on, the
## classic pickup read. Rotating the whole Area3D is safe because the hitbox is
## a sphere.
const SPIN_DEGREES_PER_SEC: float = 220.0

## Pickup flourish: the coin lifts away and dissolves rather than blinking out
## of existence, so the reward registers.
const RISE_SPEED: float = 6.5
const FADE_TIME: float = 0.62
const SPIN_BOOST: float = 3.0

var _collected: bool = false
var _fade_elapsed: float = 0.0
var _material: StandardMaterial3D

@onready var _mesh: MeshInstance3D = $Mesh

func _ready() -> void:
	# The cylinder's own axis is Y; stand it up so the face points down the
	# track at the player. Done here rather than as a baked matrix in the scene
	# to keep the intent readable.
	_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)

func _process(delta: float) -> void:
	var spin := SPIN_DEGREES_PER_SEC
	if _collected:
		spin *= SPIN_BOOST
		_advance_pickup(delta)
	rotate_y(deg_to_rad(spin * delta))

## Claims the coin. Returns false if it was ALREADY claimed, which is the only
## thing standing between the player and free money: monitorable is cleared with
## set_deferred (Godot refuses to change it inside a signal callback), so it stays
## live until the end of the frame — and the train arcing through a coin makes its
## Area exit and re-enter, firing area_entered a second time. Measured payouts of
## 8 and 10 coins from a 7-coin arch before this returned a value.
func collect() -> bool:
	if _collected:
		return false
	_collected = true
	# Godot refuses to flip monitorable during signal emission, and this runs
	# inside the train's area_entered callback.
	set_deferred("monitorable", false)
	# The material lives in the scene file, so every coin shares one instance —
	# fading it directly would fade every coin on screen. Fade a private copy.
	_material = _mesh.get_active_material(0).duplicate() as StandardMaterial3D
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mesh.set_surface_override_material(0, _material)
	return true

func _advance_pickup(delta: float) -> void:
	_fade_elapsed += delta
	position.y += RISE_SPEED * delta
	var remaining := 1.0 - _fade_elapsed / FADE_TIME
	if remaining <= 0.0:
		queue_free()
		return
	_material.albedo_color.a = remaining
	# Shrinking as it fades keeps it from reading as a coin the player missed.
	var shrink := 0.55 + 0.45 * remaining
	_mesh.scale = Vector3(shrink, shrink, shrink)
