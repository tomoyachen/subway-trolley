extends CanvasLayer

const HIT_FLASH_TIME: float = 0.55
## Longer than the hit flash: a refilled heart is easy to miss, and unlike a
## hit there is no shake or sound cue pointing at it.
const HEAL_FLASH_TIME: float = 1.1
const PIP_LOST_COLOR := Color(0.3, 0.24, 0.26, 1.0)
## Peak alpha of the edge vignette. It can run high because the centre of the
## gradient is fully transparent — the play area never gets covered.
const VIGNETTE_PEAK: float = 0.7

@onready var _distance: Label = $Stats/Row/Distance
@onready var _speed: Label = $Stats/Speed
@onready var _coins: Label = $Stats/Coins
@onready var _multiplier: Label = $Stats/Multiplier
## Typed as the base Container: the hearts moved from an HBox to a 5-column
## Grid for ten lives, and a concrete type here silently breaks the whole HUD.
@onready var _pips: Container = $Lives/Pips
@onready var _hit: Label = $HitLabel
@onready var _heal: Label = $HealLabel
@onready var _magnet: Panel = $Powerups/Magnet
@onready var _dash: Panel = $Powerups/Dash
@onready var _lamp: Panel = $Powerups/Lamp
@onready var _vignette: TextureRect = $Vignette
@onready var _game_over: Panel = $GameOver
@onready var _exit_prompt: Panel = $ExitPrompt
@onready var _operator: Node3D = $Operator/Viewport/LeverOperator
@onready var _game_over_stats: Label = $GameOver/Stats
@onready var _game_over_charge: Label = $GameOver/Charge

var _flash_left: float = 0.0
var _heal_left: float = 0.0

func _ready() -> void:
	_hit.modulate.a = 0.0
	_heal.modulate.a = 0.0
	_magnet.visible = false
	_dash.visible = false
	_lamp.visible = false
	_vignette.modulate.a = 0.0
	_game_over.visible = false
	_exit_prompt.visible = false

func _process(delta: float) -> void:
	if _heal_left > 0.0:
		_heal_left = maxf(_heal_left - delta, 0.0)
		_heal.modulate.a = _heal_left / HEAL_FLASH_TIME
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	var t := _flash_left / HIT_FLASH_TIME
	_hit.modulate.a = t
	# Squared so the tint drops off fast while the text stays legible for the
	# whole flash.
	_vignette.modulate.a = t * t * VIGNETTE_PEAK

func refresh(distance: float, lives: int, speed: float, coins: int, multiplier: int) -> void:
	_distance.text = str(int(distance))
	_speed.text = "%.0f km/h" % (speed * 3.6)
	_coins.text = "金币 %d" % coins
	# Hidden at x1 so it reads as a reward that appears, not a stat that is
	# always there.
	_multiplier.visible = multiplier > 1
	_multiplier.text = "×%d" % multiplier
	_set_pips(lives)

## A rock gets NO wording: a heart going out says it already, and naming it adds
## a line of text to the one moment the player needs to be reading the track.
## People do get named, because nothing else on screen moves when they are hit —
## the conscience they cost is kept off the HUD deliberately.
func flash_hit(kind: String, lives: int) -> void:
	_hit.text = ""
	if kind == "frame":
		# Worth naming: half a heart AND a death, from one collision the player
		# probably read as a near miss.
		_hit.text = "撞上龙门架"
	elif kind == "gantry":
		_hit.text = "撞上吊着的人"
	elif kind != "rock":
		_hit.text = "撞到人了"
	# The red edge vignette still plays for a rock — that is damage feedback, not
	# a prompt, and it is the only cue that reads without looking away.
	_flash_left = HIT_FLASH_TIME
	_set_pips(lives)

## A countdown bar rather than a number: the only thing that matters is how much
## longer the effect lasts, and a shrinking bar reads without being parsed.
func set_magnet(remaining: float, duration: float) -> void:
	_set_bar(_magnet, remaining, duration)

func set_dash(remaining: float, duration: float) -> void:
	_set_bar(_dash, remaining, duration)

func set_lamp(remaining: float, duration: float) -> void:
	_set_bar(_lamp, remaining, duration)

## Hiding rather than emptying: the panels live in a VBox, so a spent bar has to
## leave the layout or it holds a gap open above the ones still running.
func _set_bar(panel: Panel, remaining: float, duration: float) -> void:
	panel.visible = remaining > 0.0
	if remaining <= 0.0:
		return
	var fill := panel.get_node("Fill") as ColorRect
	fill.anchor_right = clampf(remaining / maxf(duration, 0.001), 0.0, 1.0)

## Named by the caller, because the lamp announces its price here and Main is
## what knows the price.
func flash_pickup(label: String) -> void:
	_heal.text = label
	_heal_left = HEAL_FLASH_TIME

## Separate label from the hit flash on purpose: the two can overlap, and one
## label would mean a heal silently overwrites the damage message that explains
## why lives just dropped.
func flash_heal(count: int) -> void:
	_heal.text = "+%d 生命" % count
	_heal_left = HEAL_FLASH_TIME

## The officer's line, which is why it sits directly under him and above the
## neutral run stats. Both numbers are ones the player cannot work out for
## themselves: coins buy lives back, so the hearts left say nothing about how
## many people went under the train.
##
## The two are stated together on purpose — the saved count is what makes the
## dead count read as a CHOICE rather than a score. Phrased as one sentence
## across two lines instead of a wrapped paragraph: an automatic break can land
## mid-clause, and this is the one line in the game meant to be read as a
## sentence.
func show_game_over(distance: float, coins: int, people_hit: int, people_saved: int) -> void:
	if people_hit == 0:
		_game_over_charge.text = "你拯救了 %d 个人\n没有人死于你的选择。" % people_saved
	else:
		_game_over_charge.text = "虽然你拯救了 %d 个人\n但仍然有 %d 个人死于你的选择。" % [
			people_saved, people_hit]
	_game_over_stats.text = "距离 %d 米      金币 %d" % [int(distance), coins]
	_multiplier.visible = false
	_game_over.visible = true

## Mirrors the train's lane onto the switch stand in the corner.
func set_lever_lane(lane: int) -> void:
	_operator.set_lane(lane)

func show_exit_prompt() -> void:
	_exit_prompt.visible = true

func hide_exit_prompt() -> void:
	_exit_prompt.visible = false

func _set_pips(lives: int) -> void:
	for i in _pips.get_child_count():
		var pip := _pips.get_child(i) as Control
		pip.modulate = Color.WHITE if i < lives else PIP_LOST_COLOR
