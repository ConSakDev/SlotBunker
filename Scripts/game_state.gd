extends Node
## Shared run state: the resources every system reads and writes.
##
## Registered as an autoload named GameState (Project Settings > Globals >
## Autoload), so any script can use it directly: GameState.add_coins(5).
## The turret spends ammo from here; the slot machine, blood system and shop add to it.

signal coins_changed(coins: int)
signal ammo_changed(ammo: int)
signal health_changed(health: float, max_health: float)
## The player was hurt by something (not by trading blood at the donation machine).
signal player_damaged(amount: float)
## The blood bar changed. `blood` is how full it is, out of `blood_per_coin`.
signal blood_changed(blood: float, blood_per_coin: float)
## The blood bar filled up and turned into `coins` coin(s).
signal blood_coin_earned(coins: int)
## The run is lost (the bunker door was destroyed, or the player died).
signal game_over

## Slot spins cost coins, so you start with some or you could never roll for bullets.
const STARTING_COINS: int = 10
## The turret starts empty; the slot machine is how you get bullets.
const STARTING_AMMO: int = 0
const MAX_HEALTH: float = 100.0
## How much blood fills the bar for one coin.
const BLOOD_PER_COIN: float = 100.0

var coins: int = STARTING_COINS:
	set(value):
		coins = maxi(value, 0)
		coins_changed.emit(coins)

var ammo: int = STARTING_AMMO:
	set(value):
		ammo = maxi(value, 0)
		ammo_changed.emit(ammo)

var health: float = MAX_HEALTH:
	set(value):
		health = clampf(value, 0.0, MAX_HEALTH)
		health_changed.emit(health, MAX_HEALTH)

## Blood collected toward the next coin (0 up to BLOOD_PER_COIN).
var blood: float = 0.0:
	set(value):
		blood = maxf(value, 0.0)
		blood_changed.emit(blood, BLOOD_PER_COIN)


var is_game_over: bool = false


func add_coins(amount: int) -> void:
	coins += amount


## Returns false (and spends nothing) if the player can't afford it.
func spend_coins(amount: int) -> bool:
	if coins < amount:
		return false
	coins -= amount
	return true


func add_ammo(amount: int) -> void:
	ammo += amount


## Returns false (and spends nothing) if there isn't enough ammo.
func spend_ammo(amount: int = 1) -> bool:
	if ammo < amount:
		return false
	ammo -= amount
	return true


## Hurts the player. At 0 health the run is over.
func damage_player(amount: float) -> void:
	if is_game_over or amount <= 0.0:
		return

	health -= amount
	print("Player took %.0f damage (%.0f HP left)" % [amount, health])
	player_damaged.emit(amount)
	if health <= 0.0:
		trigger_game_over()


func heal_player(amount: float) -> void:
	health += amount


## Pays with health on purpose (the blood donation machine). Never kills: it
## returns false and takes nothing if that would leave the player at 0 HP.
func spend_health(amount: float) -> bool:
	if health <= amount:
		return false
	health -= amount
	return true


## Adds blood to the bar. Every full bar turns into one coin.
func add_blood(amount: float) -> void:
	var total := blood + amount
	var coins_earned := 0
	while total >= BLOOD_PER_COIN:
		total -= BLOOD_PER_COIN
		coins_earned += 1

	blood = total
	if coins_earned > 0:
		add_coins(coins_earned)
		blood_coin_earned.emit(coins_earned)


## Call at the start of a new run.
func reset_run() -> void:
	coins = STARTING_COINS
	ammo = STARTING_AMMO
	health = MAX_HEALTH
	blood = 0.0
	is_game_over = false


## Ends the run. Safe to call more than once.
func trigger_game_over() -> void:
	if is_game_over:
		return
	is_game_over = true
	print("GAME OVER")
	game_over.emit()


# --- Debug keys (editor / debug builds only; delete later) -----------------

func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	match key.physical_keycode:
		KEY_F1:
			add_ammo(10)
			print("[debug] +10 ammo -> ", ammo)
		KEY_F2:
			add_coins(10)
			print("[debug] +10 coins -> ", coins)
		KEY_H:
			damage_player(10.0)
		KEY_J:
			heal_player(10.0)
			print("[debug] +10 health -> ", health)
		KEY_K:
			add_blood(25.0)
			print("[debug] +25 blood -> ", blood)
