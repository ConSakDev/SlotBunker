extends Node
## Temporary test harness for SlotLogic: delete it once the real slot machine works.
##
## Add as a plain Node anywhere in the test level, drag your symbol .tres files
## into Symbols, then press:
##   F3  spin once and print the result
##   F4  spin many times and print the average payout per spin

@export var symbols: Array[SlotSymbol] = []
@export var reel_count: int = 3
@export var simulation_spins: int = 10000

var _logic: SlotLogic


func _ready() -> void:
	_logic = SlotLogic.new(symbols, reel_count)


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build():
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return

	match key.physical_keycode:
		KEY_F3:
			print(_logic.spin())
		KEY_F4:
			var stats := _logic.simulate(simulation_spins)
			print("%d spins: %.2f ammo and %.2f coins per spin on average, jackpot %.1f%% of spins" % [
				stats.spins, stats.avg_ammo, stats.avg_coins, stats.jackpot_rate * 100.0])
