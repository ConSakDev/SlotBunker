class_name CoinSlot
extends Node3D
## The coin slot on the slot machine. Every time a roll is paid for, a coin
## appears, flies to this node's position and slips in edge-first. The lever
## gets pulled once it is in (the SlotMachine handles that timing).
##
## Put this node exactly where the coin should go in: the middle of the slot's
## opening. Its blue arrow (+Z) should point out of the slot toward the player,
## because the coin arrives from that side and its face looks that way.
##
## The coin it spawns is a plain gold placeholder disc. To use your own model, make
## a small scene whose root is a Node3D (face of the coin toward +Z) and drag it
## into Coin Scene.
##
## Where the coin starts: add a Marker3D child named CoinStart (for example down
## near the bottom of the screen, where the player's hand would be). Without
## one, it starts at Start Offset instead.
##
##   CoinSlot (Node3D)              <- this script, in the slot's opening
##   └─ CoinStart (Marker3D)        (optional)
##
## It finds the SlotMachine by itself (a parent, or anywhere in the turret scene).

const COIN_COLOR := Color(1.0, 0.8, 0.2)

## Found automatically if left empty.
@export var machine: SlotMachine
## Your own coin. Leave empty for the gold placeholder.
@export var coin_scene: PackedScene
## Found by name (CoinStart) if left empty.
@export var start_point: Node3D
## Where the coin starts if there is no CoinStart, in this node's own space.
## +Z is toward the player, so the default is a bit down and toward you.
@export var start_offset: Vector3 = Vector3(0.0, -0.15, 0.2)

@export_group("Motion")
## Diameter of the placeholder coin, in metres.
@export var coin_size: float = 0.05
## How high the coin arcs above a straight line on its way to the slot.
@export var arc_height: float = 0.05
## How many times the coin spins around while it flies.
@export var spins: float = 1.5
## How far the coin slides into the slot before it disappears.
@export var insert_depth: float = 0.03


func _ready() -> void:
	if start_point == null:
		start_point = get_node_or_null("CoinStart") as Node3D
	if machine == null:
		machine = SlotMachine.find_for(self)
	if machine == null:
		push_error("CoinSlot can't find a SlotMachine. Put it inside the SlotMachine node, or assign it.")
		return
	machine.coin_insert_started.connect(_on_coin_insert_started)


func _on_coin_insert_started() -> void:
	var coin := _make_coin()
	add_child(coin)

	var start := start_offset
	if start_point != null:
		start = to_local(start_point.global_position)
	coin.position = start

	# The last part of the time is the coin sliding in; the rest is the flight.
	var total := maxf(machine.coin_insert_time, 0.02)
	var flight := total * 0.7
	var slide := total - flight

	var tween := create_tween()
	tween.tween_method(_fly.bind(coin, start), 0.0, 1.0, flight) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# Turn edge-on and push into the slot, shrinking a little as it goes.
	tween.tween_property(coin, "rotation:y", PI * 0.5, slide)
	tween.parallel().tween_property(coin, "position", Vector3(0.0, 0.0, -insert_depth), slide)
	tween.parallel().tween_property(coin, "scale", Vector3.ONE * 0.4, slide)
	tween.tween_callback(coin.queue_free)


## Moves the coin along its arc. `t` goes from 0 (start) to 1 (at the slot).
## (The bound arguments come after the one the tween passes in.)
func _fly(t: float, coin: Node3D, start: Vector3) -> void:
	var arc := Vector3(0.0, sin(t * PI) * arc_height, 0.0)
	coin.position = start.lerp(Vector3.ZERO, t) + arc
	coin.rotation.z = t * TAU * spins


func _make_coin() -> Node3D:
	if coin_scene != null:
		var custom := coin_scene.instantiate() as Node3D
		if custom != null:
			return custom
		push_warning("Coin Scene's root must be a Node3D. Using the placeholder coin.")

	var disc := CylinderMesh.new()
	disc.top_radius = coin_size * 0.5
	disc.bottom_radius = coin_size * 0.5
	disc.height = coin_size * 0.12
	disc.radial_segments = 24
	disc.rings = 1

	var material := StandardMaterial3D.new()
	material.albedo_color = COIN_COLOR
	material.metallic = 0.8
	material.roughness = 0.35
	material.emission_enabled = true  # so it still looks golden in a dark bunker
	material.emission = COIN_COLOR
	material.emission_energy_multiplier = 0.5
	disc.material = material

	var mesh := MeshInstance3D.new()
	mesh.mesh = disc
	mesh.rotation_degrees.x = 90.0  # a cylinder stands on its end; tip it so its face points at +Z
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var coin := Node3D.new()
	coin.name = "Coin"
	coin.add_child(mesh)
	return coin
