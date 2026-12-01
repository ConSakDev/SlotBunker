class_name ShotEffects
extends Node
## Works out what a bullet does when it lands, using the "rounds" trinkets loaded
## on it (see ShotInfo). The TrinketLoadout makes one of these by itself, so there
## is nothing to add to the level.
##
## THE SYNERGY RULE: a bullet carries all its loaded effects, and EVERY hit that
## bullet makes applies ALL of them. A hit is the impact itself and each Tesla
## ricochet. So with Tesla and Black Hole rounds loaded, every arc that lands
## opens a black hole. (Each trinket has an "Applies To Ricochets" switch to turn
## that off for it.) Explosion splash is plain damage: it does not start new
## effects, which keeps chains from running away.
##
## Distances (blast radius, glue, Tesla reach...) are measured along the floor, in
## metres, and ignore height.

const BLAST_COLOR := Color(1.0, 0.55, 0.1)
const BOLT_COLOR := Color(0.55, 0.9, 1.0)
const SLAYER_COLOR := Color(0.9, 0.05, 0.08)
const HOLE_COLOR := Color(0.6, 0.2, 1.0)


## The turret calls this (through the TrinketLoadout) for every bullet that hits
## something. `base_damage` is the turret's damage before any multiplier. Returns
## true if the bullet hit an enemy (the damage is then already dealt) and false if
## it hit something else (a wall, the floor...), so the caller can deal with that.
func resolve_bullet(hit: Dictionary, base_damage: float, shot: ShotInfo) -> bool:
	var point: Vector3 = hit.get("position", Vector3.ZERO)
	var damage := base_damage * shot.multiplier
	var zone := Enemy.Zone.BODY
	var target: Enemy = null

	var hitbox := _find_hitbox(hit.get("collider", null) as Node)
	if hitbox != null:
		target = _enemy_of(hitbox)
		zone = hitbox.zone
		damage *= hitbox.damage_multiplier  # a weakspot hit does more damage...

	_hit_event(target, point, zone, damage, hit, shot, false)

	# ...and more damage means more ricochets, because the lightning starts from it.
	if target != null:
		var tesla := shot.get_data(TrinketData.Effect.TESLA)
		if tesla != null:
			var already_hit: Array = [target]
			_arc_step(point, already_hit, damage - tesla.arc_damage_loss, tesla, shot)

	return target != null


# --- One hit (the impact or a ricochet) --------------------------------------

## Everything one hit does. `target` is null when the bullet hit a wall or the
## floor: the effects that only need a spot (explosion, glue, black hole) still happen.
func _hit_event(target: Enemy, point: Vector3, zone: Enemy.Zone, damage: float,
		hit: Dictionary, shot: ShotInfo, from_arc: bool) -> void:
	# Each hit gets its own copy of the hit dictionary. The blood bonus travels in it
	# to the BloodSystem if this hit kills.
	var event := hit.duplicate()
	event["position"] = point
	event["shot"] = shot
	event["source"] = "arc" if from_arc else "bullet"
	event["blood_mult"] = _blood_multiplier(shot, zone, from_arc)

	if target != null and is_instance_valid(target) and not target.is_dead:
		# Oil: an Oil bullet coats the enemy. Any other bullet sets an oily enemy alight.
		var oil := _carried(shot, TrinketData.Effect.OIL, from_arc)
		if oil != null:
			target.apply_oil(oil.burn_tick_damage, oil.burn_tick_interval,
					oil.burn_duration, oil.oil_duration)
		elif target.oiled:
			target.ignite(event)

		var dealt := damage
		# Slayer: kills anything, elites and bosses too.
		var slayer := _carried(shot, TrinketData.Effect.SLAYER, from_arc)
		if slayer != null:
			dealt = maxf(damage, target.health + 1.0)
			spawn_burst(point, 0.7, SLAYER_COLOR)
		target.take_damage(dealt, zone, event)

	# Explosive: 50% of this hit's damage (after every other calculation) to everything
	# near where it landed, the enemy that was hit included.
	var explosive := _carried(shot, TrinketData.Effect.EXPLOSIVE, from_arc)
	if explosive != null:
		_explode(point, damage * explosive.blast_damage_fraction, explosive.blast_radius, shot, from_arc)

	var ground := Vector3(point.x, _floor_y(point.y), point.z)

	var glue := _carried(shot, TrinketData.Effect.GLUE, from_arc)
	if glue != null:
		var puddle := GluePuddle.new()
		puddle.slow_strength = glue.glue_slow
		puddle.radius = glue.glue_radius
		puddle.lifetime = glue.glue_lifetime
		_scene().add_child(puddle)
		puddle.global_position = ground

	var hole_data := _carried(shot, TrinketData.Effect.BLACK_HOLE, from_arc)
	if hole_data != null:
		var hole := BlackHole.new()
		hole.data = hole_data
		hole.shot = shot
		hole.effects = self
		_scene().add_child(hole)
		hole.global_position = ground


## The blood bonus of a kill: Serrated doubles it, and Slayer makes a weakspot kill
## ten times bigger. If both are loaded they multiply.
func _blood_multiplier(shot: ShotInfo, zone: Enemy.Zone, from_arc: bool) -> float:
	var multiplier := 1.0
	var serrated := _carried(shot, TrinketData.Effect.SERRATED, from_arc)
	if serrated != null:
		multiplier *= serrated.blood_multiplier
	var slayer := _carried(shot, TrinketData.Effect.SLAYER, from_arc)
	if slayer != null and zone == Enemy.Zone.HEAD:
		multiplier *= slayer.blood_multiplier
	return multiplier


## The data of a round the bullet carries, unless this hit is a ricochet and that
## trinket is set not to apply to ricochets.
func _carried(shot: ShotInfo, effect: TrinketData.Effect, from_arc: bool) -> TrinketData:
	var data := shot.get_data(effect)
	if data == null:
		return null
	if from_arc and not data.applies_to_ricochets:
		return null
	return data


# --- Explosive ---------------------------------------------------------------

func _explode(center: Vector3, amount: float, radius: float, shot: ShotInfo, from_arc: bool) -> void:
	spawn_burst(center, radius, BLAST_COLOR)
	for enemy in _enemies_within(center, radius):
		var splash := {
			"position": enemy.global_position,
			"shot": shot,
			"source": "blast",
			"blood_mult": _blood_multiplier(shot, Enemy.Zone.BODY, from_arc),
		}
		# The blast counts as "another kind of bullet", so it sets oily enemies alight.
		if enemy.oiled and shot.get_data(TrinketData.Effect.OIL) == null:
			enemy.ignite(splash)
		enemy.take_damage(amount, Enemy.Zone.BODY, splash)


# --- Tesla -------------------------------------------------------------------

## One jump of the lightning. It picks a random enemy near where it is now that it
## hasn't hit yet, hits it with `arc_damage` (as a ricochet hit, so the other loaded
## effects apply to it too), then jumps again with `arc_damage` reduced by a fixed
## amount. It stops when the damage reaches 0 or there is nobody left in reach.
func _arc_step(origin: Vector3, already_hit: Array, arc_damage: float,
		data: TrinketData, shot: ShotInfo) -> void:
	if arc_damage <= 0.0:
		return

	var candidates: Array[Enemy] = []
	for enemy in _enemies_within(origin, data.arc_reach):
		if not already_hit.has(enemy):
			candidates.append(enemy)
	if candidates.is_empty():
		return

	var next: Enemy = candidates.pick_random()
	already_hit.append(next)

	var landing := next.global_position + Vector3(0.0, 0.9, 0.0)
	_spawn_bolt(origin, landing)
	_hit_event(next, landing, Enemy.Zone.BODY, arc_damage, {}, shot, true)

	var next_damage := arc_damage - data.arc_damage_loss
	if next_damage > 0.0:
		get_tree().create_timer(data.arc_delay).timeout.connect(
				_arc_step.bind(landing, already_hit, next_damage, data, shot))


# --- Black hole --------------------------------------------------------------

## An enemy reached the centre of a black hole: it explodes. A normal enemy dies;
## an elite takes a percentage of its max health instead.
func hole_kill(enemy: Enemy, data: TrinketData, shot: ShotInfo) -> void:
	if enemy == null or not is_instance_valid(enemy) or enemy.is_dead:
		return
	var amount := enemy.max_health
	if enemy.is_elite:
		amount = enemy.max_health * data.hole_elite_percent

	var event := {
		"position": enemy.global_position,
		"shot": shot,
		"source": "hole",
		"blood_mult": _blood_multiplier(shot, Enemy.Zone.BODY, false),
	}
	spawn_burst(enemy.global_position + Vector3(0.0, 0.9, 0.0), 1.0, HOLE_COLOR)
	enemy.take_damage(amount, Enemy.Zone.BODY, event)


# --- Looking things up ---------------------------------------------------------

func _find_hitbox(node: Node) -> Hitbox:
	while node != null:
		if node is Hitbox:
			return node as Hitbox
		node = node.get_parent()
	return null


func _enemy_of(node: Node) -> Enemy:
	while node != null:
		if node is Enemy:
			return node as Enemy
		node = node.get_parent()
	return null


## Living enemies within `radius` metres of a spot, measured along the floor.
func _enemies_within(center: Vector3, radius: float) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead:
			continue
		var flat := Vector2(center.x - enemy.global_position.x, center.z - enemy.global_position.z)
		if flat.length() <= radius:
			found.append(enemy)
	return found


## Height of the hallway floor (from any enemy's hallway), or `default_y` if no
## enemy is around to ask.
func _floor_y(default_y: float) -> float:
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.hallway != null:
			return enemy.hallway.global_position.y
	return default_y


func _scene() -> Node:
	var scene := get_tree().current_scene
	return scene if scene != null else get_tree().root


# --- Placeholder visual effects (cheap shapes, to be replaced with real art) ----

## A ball that swells to `radius` and fades. Used for explosions and small bursts.
func spawn_burst(center: Vector3, radius: float, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color.r, color.g, color.b, 0.85)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.material = material

	var ball := MeshInstance3D.new()
	ball.mesh = sphere
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_scene().add_child(ball)
	ball.global_position = center
	ball.scale = Vector3.ONE * maxf(radius, 0.1) * 0.3

	# The sphere is 1 metre wide, so a scale of 2 x radius makes it `radius` metres in radius.
	var tween := ball.create_tween().set_parallel(true)
	tween.tween_property(ball, "scale", Vector3.ONE * maxf(radius, 0.1) * 2.0, 0.25) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.25)
	tween.chain().tween_callback(ball.queue_free)


## A jagged bolt of lightning from one point to another that vanishes quickly.
func _spawn_bolt(from: Vector3, to: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = BOLT_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var holder := Node3D.new()
	_scene().add_child(holder)  # at the world's origin, so global positions work directly

	var along := to - from
	var side := along.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.001 else Vector3.RIGHT

	var segments := 5
	var points: Array[Vector3] = [from]
	for i in range(1, segments):
		var t := float(i) / float(segments)
		points.append(from + along * t
				+ side * randf_range(-0.15, 0.15) + Vector3.UP * randf_range(-0.15, 0.15))
	points.append(to)

	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		if length < 0.001:
			continue
		var box := BoxMesh.new()
		box.size = Vector3(0.04, 0.04, length)
		box.material = material

		var segment := MeshInstance3D.new()
		segment.mesh = box
		segment.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(segment)
		var up := Vector3.UP if absf((b - a).normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		segment.look_at_from_position((a + b) * 0.5, b, up)

	get_tree().create_timer(0.18).timeout.connect(holder.queue_free)
