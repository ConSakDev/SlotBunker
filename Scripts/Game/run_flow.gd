class_name RunFlow
extends Node
## Conducts the run: when waves start, and the Prep pauses between stages.
##
## A STAGE is a block of Waves Per Stage waves (5 by default). The game starts in
## the PREP phase with the blinds closed. Pulling the start lever begins stage 1:
## the blinds open, then the waves run one after another. When the last wave of the
## stage is cleared, the blinds close, spawning stops and the player has free time
## (to roll the slots, shop, make changes) until the lever is pulled again.
##
## With Auto Start Next Stage on, there is no pause: the next stage begins by itself
## and the blinds stay open. On the start lever, HOLDING the click turns it on (and
## starts the stage if the game is paused), and a quick click while it is on turns
## it off, so the game pauses after that stage's last wave. Turning it on or off
## here does nothing else by itself.
##
## Add it as a plain Node in the level. It finds the WaveSpawner and the Blinds by
## itself. While a RunFlow exists, the spawner does not start waves on its own.
## Other systems (the vending machine, the coupon shop) listen to its signals.

## A stage began (the lever was pulled, or auto start rolled into the next one).
signal stage_started(stage_number: int)
## The last wave of a stage was cleared. Always sent, whether the game then pauses
## or not, so the vending machine can restock either way.
signal stage_cleared(stage_number: int)
## The pause began (only when auto start is off). The blinds close a moment later.
signal prep_started(stage_number: int)
signal auto_start_changed(enabled: bool)

enum Phase {
	PREP,    ## waiting for the lever
	COMBAT,  ## a stage is running
}

## Found by name (WaveSpawner) in the level if left empty.
@export var spawner: WaveSpawner
## Found automatically (the Blinds node joins a group) if left empty. Without
## blinds the lever still works; there is just nothing to see opening.
@export var blinds: Blinds
## How many waves make a stage. Set it to 1 or 2 to test the whole cycle quickly.
@export_range(1, 50, 1, "or_greater") var waves_per_stage: int = 5
## No pause between stages: the next one begins by itself. The start lever turns
## this on (hold the click) and off (click it while it is on).
@export var auto_start_next_stage: bool = false

@export_group("Timing")
## Seconds after the last enemy dies before the blinds start closing.
@export var prep_delay: float = 1.5

## Prints phase changes to the Output panel.
@export var debug_prints: bool = true

var phase: Phase = Phase.PREP
## The stage in progress, or the one that just ended while paused. 0 = none yet.
var stage: int = 0


func _enter_tree() -> void:
	# The spawner looks for this group to know that someone else decides when waves start.
	add_to_group("run_flow")


func _ready() -> void:
	if spawner == null and owner != null:
		spawner = owner.find_child("WaveSpawner", true, false) as WaveSpawner
	if spawner == null:
		push_error("RunFlow needs the WaveSpawner. Assign it in the Inspector.")
		return

	if blinds == null:
		blinds = get_tree().get_first_node_in_group("blinds") as Blinds
	if blinds == null:
		push_warning("RunFlow found no Blinds node. The lever will still start the waves, just without blinds.")

	spawner.wave_cleared.connect(_on_wave_cleared)
	if debug_prints:
		print("RunFlow: waiting in Prep. Pull the start lever to begin stage 1 (%d waves per stage)." % waves_per_stage)


## Which wave of the current stage is running (1 to Waves Per Stage). It is 0 before
## the first stage, and in the short gap just after auto start rolls into a new stage.
func wave_in_stage() -> int:
	if spawner == null or stage <= 0:
		return 0
	return clampi(spawner.wave_number - (stage - 1) * waves_per_stage, 0, waves_per_stage)


## The wave number that ends the current stage (stage 1 ends at wave 5, stage 2 at 10...).
func stage_last_wave() -> int:
	return maxi(stage, 1) * waves_per_stage


## Begins the next stage. The lever calls this. Returns false if it can't
## (a stage is already running, or the game is over).
func start_stage() -> bool:
	if spawner == null or phase != Phase.PREP or GameState.is_game_over:
		return false

	stage += 1
	phase = Phase.COMBAT
	if debug_prints:
		print("RunFlow: stage %d begins" % stage)
	stage_started.emit(stage)

	# The first wave waits until the blinds are all the way open.
	if blinds == null or blinds.is_open():
		spawner.start_next_wave()
	else:
		blinds.opened.connect(spawner.start_next_wave, CONNECT_ONE_SHOT)
		blinds.open()
	return true


func set_auto_start(enabled: bool) -> void:
	if enabled == auto_start_next_stage:
		return
	auto_start_next_stage = enabled
	if debug_prints:
		print("RunFlow: auto start is now %s" % ("ON (no pauses between stages)" if enabled else "OFF"))
	auto_start_changed.emit(enabled)


func toggle_auto_start() -> void:
	set_auto_start(not auto_start_next_stage)


func _on_wave_cleared(wave_number: int) -> void:
	if GameState.is_game_over:
		return

	if wave_number % waves_per_stage != 0:
		_start_next_wave_after(spawner.time_between_waves)  # still inside the stage
		return

	if debug_prints:
		print("RunFlow: stage %d cleared" % stage)
	stage_cleared.emit(stage)

	if auto_start_next_stage:
		stage += 1
		if debug_prints:
			print("RunFlow: auto start is on, so stage %d begins right away" % stage)
		stage_started.emit(stage)
		_start_next_wave_after(spawner.time_between_waves)
		return

	phase = Phase.PREP
	if debug_prints:
		print("RunFlow: Prep begins. Pull the lever to start stage %d." % (stage + 1))
	prep_started.emit(stage)
	get_tree().create_timer(prep_delay).timeout.connect(_close_blinds)


func _close_blinds() -> void:
	# If the lever was already pulled during the short delay, the blinds stay open.
	if phase == Phase.PREP and not GameState.is_game_over and blinds != null:
		blinds.close()


func _start_next_wave_after(seconds: float) -> void:
	get_tree().create_timer(seconds).timeout.connect(_start_next_wave_now)


func _start_next_wave_now() -> void:
	if phase == Phase.COMBAT and not GameState.is_game_over:
		spawner.start_next_wave()
