class_name Turret
extends Interactable
## Unmanned window turret. While the player is interacting with it, the mouse
## aims it within yaw/pitch limits, left click fires, and the player's camera
## rides along on the gun so the barrel stays at the bottom of the screen.
##
## Expected scene layout (these names are found automatically):
##   Turret (StaticBody3D)               <- this script
##   ├─ CollisionShape3D                 (so the player can look at it and click it)
##   ├─ ExitPoint (Marker3D)             (on the floor next to the turret: where the player stands after leaving)
##   └─ YawPivot (Node3D)                (turns left and right)
##      └─ PitchPivot (Node3D)           (tilts up and down)
##         ├─ BaseMesh (MeshInstance3D)  (every mesh goes here, so the whole turret moves)
##         ├─ GunMesh (MeshInstance3D)   (-Z is the way the gun points)
##         └─ ViewPoint (Marker3D)       (behind and above the gun: the player's eyes)
##            ├─ SlotMachine (Node3D)    slot_machine.gd, the screen the player rolls on
##            ├─ AmmoCounter (Node3D)    ammo_counter.gd, the bullet count
##            └─ TrinketSocket (Node3D)  trinket_socket.gd, one per trinket slot
##
## A TrinketLoadout node (trinket_loadout.gd) anywhere in the level holds the trinkets.
## The turret asks it for what each bullet carries (damage boosts, and the rounds:
## Explosive, Oil, Tesla...) and hands every hit to it.
##
## Controls while manning it: mouse aims, left click fires, right click rolls
## the slots (costs coins), Space leaves.
## Bullets come from GameState.ammo (the GameState autoload).

## Emitted after every shot. `hit` is the raycast result (empty if nothing was hit).
signal shot_fired(hit: Dictionary)
signal dry_fired

@export_group("Nodes")
## Found by name (YawPivot, YawPivot/PitchPivot) if left empty.
@export var yaw_pivot: Node3D
@export var pitch_pivot: Node3D
## Found by name (SlotMachine, anywhere inside the turret) if left empty.
@export var slot_machine: SlotMachine

@export_group("Aiming")
@export var aim_sensitivity: float = 0.0015
## How far the gun can turn left or right from straight ahead, each way.
@export_range(0.0, 180.0, 0.5) var max_yaw_degrees: float = 40.0
## Lowest the barrel can point (negative = down).
@export_range(-89.0, 0.0, 0.5) var min_pitch_degrees: float = -15.0
## Highest the barrel can point.
@export_range(0.0, 89.0, 0.5) var max_pitch_degrees: float = 25.0

@export_group("Shooting")
@export var damage: float = 10.0
## Shots per second. Also the auto-fire rate while the button is held.
@export var fire_rate: float = 6.0
@export var max_range: float = 100.0
@export_flags_3d_physics var hit_mask: int = 0xFFFFFFFF
## Drops a short-lived red dot where each shot lands (placeholder until there are enemies).
@export var show_debug_impacts: bool = true

var _shooter: Node
var _blinds: Blinds
var _loadout: TrinketLoadout
var _trigger_held: bool = false
var _cooldown: float = 0.0


func _init() -> void:
	show_crosshair = true  # you need a crosshair to aim
	right_click_exits = false  # right click rolls the slots; Space leaves


func _ready() -> void:
	if yaw_pivot == null:
		yaw_pivot = get_node_or_null("YawPivot") as Node3D
	if pitch_pivot == null:
		pitch_pivot = get_node_or_null("YawPivot/PitchPivot") as Node3D
	if view_point == null:
		view_point = get_node_or_null("YawPivot/PitchPivot/ViewPoint") as Marker3D
	if exit_point == null:
		exit_point = get_node_or_null("ExitPoint") as Marker3D
	if slot_machine == null:
		slot_machine = find_child("SlotMachine", true, false) as SlotMachine

	if yaw_pivot == null or pitch_pivot == null:
		push_error("Turret needs a YawPivot node with a PitchPivot node inside it.")
	if slot_machine == null:
		push_warning("Turret has no SlotMachine, so right click won't roll anything.")
	if exit_point == null:
		push_warning("Turret has no ExitPoint, so the player will stay where they stood.")


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	if _trigger_held and is_interacting:
		_try_shoot()  # holding the button keeps firing at fire_rate


func _unhandled_input(event: InputEvent) -> void:
	if not is_interacting or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if event is InputEventMouseMotion:
		_aim(event as InputEventMouseMotion)
	elif event.is_action_pressed("primary_action"):
		_trigger_held = true
		if not _blinds_open():
			print("Turret: the blinds are closed, so it can't fire. Pull the start lever to open them.")
		_try_shoot()
	elif event.is_action_released("primary_action"):
		_trigger_held = false
	elif event.is_action_pressed("secondary_action") and slot_machine != null:
		slot_machine.try_spin()  # costs coins; does nothing while the reels are still turning


func _on_interaction_started(player: Node) -> void:
	_shooter = player
	_trigger_held = false  # a click that was still held from entering doesn't count


func _on_interaction_ended(_player: Node) -> void:
	_trigger_held = false


# --- Aiming ----------------------------------------------------------------

func _aim(motion: InputEventMouseMotion) -> void:
	var max_yaw := deg_to_rad(max_yaw_degrees)
	yaw_pivot.rotation.y = clampf(
			yaw_pivot.rotation.y - motion.relative.x * aim_sensitivity, -max_yaw, max_yaw)

	pitch_pivot.rotation.x = clampf(
			pitch_pivot.rotation.x - motion.relative.y * aim_sensitivity,
			deg_to_rad(min_pitch_degrees), deg_to_rad(max_pitch_degrees))


# --- Shooting --------------------------------------------------------------

## The gun can't fire through closed blinds (the shots would just hit them).
## With no Blinds in the level it always fires.
func _blinds_open() -> bool:
	if _blinds == null:
		_blinds = get_tree().get_first_node_in_group("blinds") as Blinds
	return _blinds == null or _blinds.is_open()


func _try_shoot() -> void:
	if _cooldown > 0.0 or not _blinds_open():
		return
	_cooldown = 1.0 / maxf(fire_rate, 0.01)

	if not GameState.spend_ammo():
		dry_fired.emit()
		print("Turret: out of ammo")
		return

	# What this bullet carries: the damage boost and any loaded rounds (Explosive,
	# Oil, Tesla...). Each shot fired uses up one of each, whether it hits or not.
	var shot := _consume_shot()
	var hit := _fire_ray()
	shot_fired.emit(hit)
	if hit.is_empty():
		return

	if show_debug_impacts:
		_spawn_debug_impact(hit.position)
	_apply_damage(hit, shot)


## Asks the TrinketLoadout what the next bullet carries. With no loadout in the
## level it is a plain bullet.
func _consume_shot() -> ShotInfo:
	if _loadout == null:
		_loadout = get_tree().get_first_node_in_group("trinket_loadout") as TrinketLoadout
	if _loadout == null:
		return ShotInfo.new()
	return _loadout.consume_shot()


## Hitscan: the shot lands exactly where the crosshair is pointing.
func _fire_ray() -> Dictionary:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return {}

	var from := camera.global_position
	var to := from - camera.global_transform.basis.z * max_range

	var exclude: Array[RID] = [get_rid()]
	if _shooter is CollisionObject3D:
		exclude.append((_shooter as CollisionObject3D).get_rid())

	var query := PhysicsRayQueryParameters3D.create(from, to, hit_mask, exclude)
	return get_world_3d().direct_space_state.intersect_ray(query)


## The TrinketLoadout works out what the bullet does where it landed (damage, and
## every loaded round). If it didn't hit an enemy, anything else with a
## `take_hit(damage, hit)` method still gets hurt the old way.
func _apply_damage(hit: Dictionary, shot: ShotInfo) -> void:
	if _loadout != null and _loadout.resolve_hit(hit, damage, shot):
		return

	var node := hit.collider as Node
	while node != null:
		if node.has_method("take_hit"):
			node.take_hit(damage * shot.multiplier, hit)
			return
		node = node.get_parent()


func _spawn_debug_impact(point: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.RED
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var sphere := SphereMesh.new()
	sphere.radius = 0.05
	sphere.height = 0.1
	sphere.material = material

	var marker := MeshInstance3D.new()
	marker.mesh = sphere
	get_tree().current_scene.add_child(marker)
	marker.global_position = point
	get_tree().create_timer(2.0).timeout.connect(marker.queue_free)
