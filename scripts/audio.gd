extends Node

## All game audio in one place. Non-positional on purpose: everything the player
## hears is either their own train or UI, so 3D panning would only add noise.

const BASE_ROLL_PITCH: float = 0.82
const MAX_ROLL_PITCH: float = 1.3

## One-shots need a small pool. A single player cuts its own tail off when the
## train mows through a row of three, which is exactly when the feedback matters
## most.
const SFX_VOICES: int = 4

## -6 dB is half the perceived loudness. Coins fire constantly, so at the same
## level as an impact they dominate everything else.
const COIN_VOLUME_DB: float = -6.0

@export var hit_body: AudioStream
@export var hit_gantry: AudioStream
@export var coin: AudioStream

var _voices: Array[AudioStreamPlayer] = []
var _next_voice: int = 0

@onready var _bgm: AudioStreamPlayer = $Bgm
@onready var _rolling: AudioStreamPlayer = $Rolling

func _ready() -> void:
	# Looping is a property of the STREAM, not the player, and Godot imports
	# .ogg with loop off — so a bed track would play once and stop.
	_enable_loop(_bgm)
	_enable_loop(_rolling)
	_bgm.play()
	_rolling.play()
	for i in SFX_VOICES:
		var voice := AudioStreamPlayer.new()
		voice.bus = _bgm.bus
		add_child(voice)
		_voices.append(voice)

func _enable_loop(player: AudioStreamPlayer) -> void:
	if player.stream is AudioStreamOggVorbis:
		(player.stream as AudioStreamOggVorbis).loop = true

## Ties the rolling noise to how fast the world is actually moving, so speeding
## up is audible as well as visible.
func set_speed(speed: float, base_speed: float, max_speed: float) -> void:
	var t: float = clampf(
		(speed - base_speed) / maxf(max_speed - base_speed, 0.001), 0.0, 1.0)
	_rolling.pitch_scale = lerpf(BASE_ROLL_PITCH, MAX_ROLL_PITCH, t)

## Structure or flesh. A gantry POST and a rock are both "the train hit
## something solid"; the hanging person and someone on the rails are both bodies.
func play_hit(kind: String) -> void:
	var structural := kind == "frame" or kind == "rock"
	_play(hit_gantry if structural else hit_body, 0.0)

func play_coin(multiplier: int) -> void:
	# Pitch climbs with the multiplier: the streak becomes audible, which is the
	# whole point of having one.
	_play(coin, COIN_VOLUME_DB, 1.0 + 0.07 * float(multiplier - 1))

func set_running(running: bool) -> void:
	if running and not _rolling.playing:
		_rolling.play()
	elif not running and _rolling.playing:
		_rolling.stop()

func _play(stream: AudioStream, volume_db: float, pitch: float = 1.0) -> void:
	if stream == null:
		return
	var voice := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	voice.stream = stream
	voice.volume_db = volume_db
	voice.pitch_scale = pitch
	voice.play()
