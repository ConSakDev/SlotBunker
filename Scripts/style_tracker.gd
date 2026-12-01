class_name StyleTracker
extends Node
## The style system and the wave payout. It watches every kill the wave spawner
## reports, keeps a live kill COMBO going, and when a wave is cleared it pays the
## player coins: a base amount plus bonuses for style.
##
##   Wave clear   base pay, a little more every wave
##   Headshots    1 coin for every 2 headshots
##   Best combo   1 coin for every 3 kills in the best combo of the wave
##   Flawless     a flat bonus if neither the door nor the player took any damage
##
## A combo is a chain of kills where each one comes within Combo Window seconds of
## the last. Wait too long and the chain drops back to zero.
##
## Add it as a plain Node in the level (it finds the WaveSpawner by itself). The
## StyleHud shows everything on screen, and later systems (the Prep shop, the
## TV voice) can listen to the signals below.

## The combo count changed. 0 means the combo ended.
signal combo_changed(count: int)
## A kill was scored. `combo` is the combo count including this kill.
signal kill_scored(enemy: Enemy, zone: Enemy.Zone, combo: int)
## A wave was cleared and the coins were paid. The dictionary holds: wave, kills,
## headshots, best_combo, flawless (bool), base, headshot_pay, combo_pay,
## flawless_pay and total.
signal wave_paid(summary: Dictionary)

## Found by name (WaveSpawner) in the level if left empty.
@export var spawner: WaveSpawner

@export_group("Wave pay")
## Coins for clearing wave 1.
@export var base_pay: int = 3
## Extra coins for every wave after the first (wave 10 pays base + 9 x this).
@export var pay_per_wave: int = 1

@export_group("Style bonuses")
## One bonus coin for every this many headshot kills in the wave.
@export_range(1, 20, 1, "or_greater") var headshots_per_coin: int = 2
## One bonus coin for every this many kills in the wave's best combo.
@export_range(1, 20, 1, "or_greater") var combo_per_coin: int = 3
## Bonus for a wave where the door and the player took no damage at all.
@export var flawless_pay: int = 3

@export_group("Combo")
## Seconds you have to land the next kill before the combo drops.
@export_range(0.5, 10.0, 0.1, "or_greater") var combo_window: float = 2.5

## Prints kills and payouts to the Output panel.
@export var debug_prints: bool = true

## The combo right now (0 = none).
var combo: int = 0
## Stats for the wave in progress.
var kills: int = 0
var headshots: int = 0
var best_combo: int = 0
var is_flawless: bool = true

var _combo_clock: float = 0.0


func _enter_tree() -> void:
	# So the HUD can find this without a hand-made link. Done here rather than in
	# _ready so it works whichever node happens to get ready first.
	add_to_group("style_tracker")


func _ready() -> void:
	if spawner == null and owner != null:
		spawner = owner.find_child("WaveSpawner", true, false) as WaveSpawner
	if spawner == null:
		push_error("StyleTracker needs the WaveSpawner. Assign it in the Inspector.")
		return

	spawner.wave_started.connect(_on_wave_started)
	spawner.wave_cleared.connect(_on_wave_cleared)
	spawner.enemy_killed.connect(_on_enemy_killed)
	GameState.player_damaged.connect(_on_player_damaged)
	_connect_door.call_deferred()  # the Hallway may not have found its door yet


func _process(delta: float) -> void:
	if combo <= 0:
		return
	_combo_clock -= delta
	if _combo_clock <= 0.0:
		combo = 0
		combo_changed.emit(0)


## How much of the combo timer is left, 1 (just refreshed) down to 0 (about to drop).
func combo_time_fraction() -> float:
	if combo <= 0:
		return 0.0
	return clampf(_combo_clock / combo_window, 0.0, 1.0)


func _connect_door() -> void:
	var hallway := spawner.hallway
	if hallway != null and hallway.door != null:
		hallway.door.damaged.connect(_on_door_damaged)
	elif debug_prints:
		print("StyleTracker: no door found, so only damage to the player can break the flawless bonus.")


func _on_wave_started(_wave_number: int, _wave: WaveData) -> void:
	kills = 0
	headshots = 0
	best_combo = 0
	is_flawless = true
	if combo != 0:
		combo = 0
		combo_changed.emit(0)


func _on_enemy_killed(enemy: Enemy, zone: Enemy.Zone, _hit: Dictionary) -> void:
	kills += 1
	if zone == Enemy.Zone.HEAD:
		headshots += 1

	combo += 1
	_combo_clock = combo_window
	best_combo = maxi(best_combo, combo)

	if debug_prints:
		print("Style: %s killed (%s shot), combo x%d" % [enemy.name, Enemy.Zone.keys()[zone], combo])
	kill_scored.emit(enemy, zone, combo)
	combo_changed.emit(combo)


func _on_door_damaged(_amount: float, _health: float) -> void:
	if spawner.is_wave_active and is_flawless:
		is_flawless = false
		if debug_prints:
			print("Style: the door was hit, so this wave is no longer flawless")


func _on_player_damaged(_amount: float) -> void:
	if spawner.is_wave_active:
		is_flawless = false


func _on_wave_cleared(wave_number: int) -> void:
	var base := base_pay + pay_per_wave * (wave_number - 1)
	var headshot_pay := floori(float(headshots) / float(maxi(headshots_per_coin, 1)))
	var combo_pay := floori(float(best_combo) / float(maxi(combo_per_coin, 1)))
	var flawless_bonus := flawless_pay if is_flawless else 0
	var total := base + headshot_pay + combo_pay + flawless_bonus

	GameState.add_coins(total)

	var summary := {
		"wave": wave_number,
		"kills": kills,
		"headshots": headshots,
		"best_combo": best_combo,
		"flawless": is_flawless,
		"base": base,
		"headshot_pay": headshot_pay,
		"combo_pay": combo_pay,
		"flawless_pay": flawless_bonus,
		"total": total,
	}
	if debug_prints:
		print("Wave %d paid %d coins: clear %d, headshots %d (x%d), combo %d (best x%d), flawless %d" % [
				wave_number, total, base, headshot_pay, headshots, combo_pay, best_combo, flawless_bonus])
	wave_paid.emit(summary)
