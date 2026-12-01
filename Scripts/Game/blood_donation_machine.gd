class_name BloodDonationMachine
extends Interactable
## A machine in the bunker where the player trades health for coins. It's the
## safety valve for bad luck: with no coins you can't roll the slots, so you
## bleed a little to get some.
##
## Look at it and left-click (no camera move). The rules:
##   - it only works while you are out of coins (turn off Only When Broke to allow it any time)
##   - it takes Health Cost HP and gives Coins Given coins
##   - it never takes you down to 0 HP: if it would, it refuses
##
## Expected scene layout:
##   BloodDonationMachine (StaticBody3D)   <- this script
##   ├─ CollisionShape3D                   (so the player can look at it and click it)
##   └─ meshes...                          (anything visible)
##
## A floating label above it shows the price, and the result of each click.

## A donation went through.
signal donated(coins: int, health_spent: float)
## The click was refused, with the reason in words.
signal refused(reason: String)

const IDLE_COLOR := Color(1.0, 0.85, 0.4)
const OK_COLOR := Color(0.4, 1.0, 0.5)
const REFUSE_COLOR := Color(1.0, 0.4, 0.35)

@export_group("Trade")
## Health taken for one donation.
@export var health_cost: float = 10.0
@export var coins_given: int = 3
## Only works while the player has 0 coins.
@export var only_when_broke: bool = true
## Each donation makes the next one cost this much more health (0 = flat price).
@export var cost_increase_per_use: float = 0.0

@export_group("Label")
@export var show_label: bool = true
## Where the floating label sits, relative to this node.
@export var label_offset: Vector3 = Vector3(0.0, 1.2, 0.0)

## How many donations have been made this run.
var uses: int = 0

var _label: Label3D
var _message_id: int = 0


func _init() -> void:
	quick_use = true  # one click, no camera move


func _ready() -> void:
	if show_label:
		_build_label()
		_show_idle()


## What the next donation will cost in health.
func current_cost() -> float:
	return health_cost + cost_increase_per_use * uses


func _on_used(_player: Node) -> void:
	if GameState.is_game_over:
		return

	if only_when_broke and GameState.coins > 0:
		_refuse("YOU STILL HAVE COINS")
		return

	var cost := current_cost()
	if not GameState.spend_health(cost):
		_refuse("NOT ENOUGH BLOOD")
		return

	GameState.add_coins(coins_given)
	uses += 1
	print("Blood donation: -%.0f HP, +%d coins (%.0f HP left)" % [cost, coins_given, GameState.health])
	donated.emit(coins_given, cost)
	_say("+%d COINS" % coins_given, OK_COLOR)


func _refuse(reason: String) -> void:
	print("Blood donation refused: ", reason)
	refused.emit(reason)
	_say(reason, REFUSE_COLOR)


# --- Label -----------------------------------------------------------------

## Shows a message for a moment, then goes back to the price.
func _say(text: String, color: Color) -> void:
	if _label == null:
		return
	_message_id += 1
	_label.text = text
	_label.modulate = color
	get_tree().create_timer(1.5).timeout.connect(_restore_idle.bind(_message_id))


func _restore_idle(id: int) -> void:
	if id == _message_id:  # unless a newer message replaced this one
		_show_idle()


func _show_idle() -> void:
	if _label == null:
		return
	var text := "BLOOD DONATION\n-%d HP  >  +%d COINS" % [roundi(current_cost()), coins_given]
	if only_when_broke:
		text += "\n(only when you have no coins)"
	_label.text = text
	_label.modulate = IDLE_COLOR


func _build_label() -> void:
	_label = Label3D.new()
	_label.name = "StatusLabel"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED  # always turns to face the player
	_label.font_size = 48
	_label.pixel_size = 0.0035
	_label.outline_size = 10
	_label.shaded = false
	_label.position = label_offset
	add_child(_label)
