class_name ShotEffects
extends Node
## Works out what a bullet does when it lands, using the "rounds" trinkets loaded
## on it (see ShotInfo). The TrinketLoadout makes one of these by itself, so there
## is nothing to add to the level.
##
## This script knows NOTHING about individual trinkets. It deals the damage and calls
## the hooks of every round the bullet carries (see rounds_trinket.gd): each trinket's
## own script does its effect. It also offers the shared helpers they use (explode,
## enemies_within, spawn_burst...).
##
## THE SYNERGY RULE: a bullet carries all its loaded rounds, and EVERY hit that bullet
## makes applies ALL of them. A hit is the impact itself and each Tesla ricochet. So
## with Tesla and Black Hole rounds loaded, every arc that lands opens a black hole.
## (Each trinket has an "Applies To Ricochets" switch to turn that off for it.)
## Explosion splash is plain damage: it does not start new effects, which keeps
## chains from running away.
##
## Distances (blast radius, glue, black hole...) are measured along the floor, in
## metres, and ignore height.

const BOLT_COLOR := Color(0.55, 0.9, 1.0)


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

	var made := hit_event(target, point, zone, damage, hit, shot, false)

	# ...and more damage means more Tesla ricochets, because the lightning starts from it.
	if target != null:
		for data in shot.effects:
			data.on_impact(made)

	return target != null


# --- One hit (the impact or a ricochet) --------------------------------------

## Everything one hit does: hands the hit to every loaded round, deals the damage,
## and lets the rounds react. `target` is null when the bullet hit a wall or the
## floor: the rounds that only need a spot (explosion, glue, black hole) still work.
## Returns the ShotHit (rounds that start new hits, like Tesla, call this too).
func hit_event(target: Enemy, point: Vector3, zone: Enemy.Zone, damage: float,
		hit: Dictionary, shot: ShotInfo, from_arc: bool) -> ShotHit:
	# Each hit gets its own copy of the hit dictionary. The blood bonus travels in it
	# to the BloodSystem if this hit kills.
	var event := hit.duplicate()
	event["position"] = point
	event["shot"] = shot
	event["source"] = "arc" if from_arc else "bullet"
	event["blood_mult"] = blood_multiplier(shot, zone, from_arc)

	var h := ShotHit.new()
	h.effects = self
	h.shot = shot
	h.target = target
	h.point = point
	h.zone = zone
	h.damage = damage
	h.event = event
	h.from_arc = from_arc

	# The rounds that apply to this hit (a ricochet skips the ones turned off for it).
	var active: Array[RoundsTrinket] = []
	for data in shot.effects:
		if from_arc and not data.applies_to_ricochets:
			continue
		active.append(data)

	if h.has_target():
		for data in active:
			data.modify_hit(h)  # Oil coats it, Slayer makes the hit lethal...

		# Any bullet that didn't just coat the enemy in oil sets an oily enemy alight.
		if h.target.oiled and not h.oil_applied:
			h.target.ignite(event)

		var dealt := h.damage
		if h.kill_outright:
			dealt = maxf(h.damage, h.target.health + 1.0)
		h.target.take_damage(dealt, h.zone, event)

	for data in active:
		data.after_hit(h)  # Explosive, Glue, Black Hole...

	return h


## The blood multiplier of a kill by this bullet: every round it carries gets to
## change it (Serrated, Slayer), and they multiply.
func blood_multiplier(shot: ShotInfo, zone: Enemy.Zone, from_arc: bool) -> float:
	var multiplier := 1.0
	for data in shot.effects:
		if from_arc and not data.applies_to_ricochets:
			continue
		multiplier *= data.blood_factor(zone)
	return multiplier


# --- Helpers for the trinkets ---------------------------------------------------

## A blast: `amount` damage to every enemy within `radius` of `center`.
func explode(center: Vector3, amount: float, radius: float, shot: ShotInfo,
		from_arc: bool, color: Color = Color(1.0, 0.55, 0.1)) -> void:
	spawn_burst(center, radius, color)
	for enemy in enemies_within(center, radius):
		var splash := {
			"position": enemy.global_position,
			"shot": shot,
			"source": "blast",
			"blood_mult": blood_multiplier(shot, Enemy.Zone.BODY, from_arc),
			"blood_scatter": radius,  # a kill by the blast sends its blood flying around
		}
		# The blast counts as "another kind of bullet", so it sets oily enemies alight
		# (unless this bullet is itself coating enemies in oil).
		if enemy.oiled and not shot.has_oil():
			enemy.ignite(splash)
		enemy.take_damage(amount, Enemy.Zone.BODY, splash)


## Living enemies within `radius` metres of a spot, measured along the floor.
func enemies_within(center: Vector3, radius: float) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead:
			continue
		var flat := Vector2(center.x - enemy.global_position.x, center.z - enemy.global_position.z)
		if flat.length() <= radius:
			found.append(enemy)
	return found


## The living enemy closest to a spot (measured along the floor), ignoring the ones in
## `skip`. No range limit. Returns null if there is no such enemy.
func nearest_enemy(center: Vector3, skip: Array) -> Enemy:
	var best: Enemy = null
	var best_dist := INF
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy == null or enemy.is_dead or skip.has(enemy):
			continue
		var flat := Vector2(center.x - enemy.global_position.x, center.z - enemy.global_position.z)
		var dist := flat.length()
		if dist < best_dist:
			best_dist = dist
			best = enemy
	return best


## Height of the hallway floor (from any enemy's hallway), or `default_y` if no
## enemy is around to ask.
func floor_y(default_y: float) -> float:
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Enemy
		if enemy != null and enemy.hallway != null:
			return enemy.hallway.global_position.y
	return default_y


## Where effects that are placed in the world (puddles, black holes...) are added.
func scene() -> Node:
	var current := get_tree().current_scene
	return current if current != null else get_tree().root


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
	scene().add_child(ball)
	ball.global_position = center
	ball.scale = Vector3.ONE * maxf(radius, 0.1) * 0.3

	# The sphere is 1 metre wide, so a scale of 2 x radius makes it `radius` metres in radius.
	var tween := ball.create_tween().set_parallel(true)
	tween.tween_property(ball, "scale", Vector3.ONE * maxf(radius, 0.1) * 2.0, 0.25) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.25)
	tween.chain().tween_callback(ball.queue_free)


## A jagged bolt of lightning from one point to another that vanishes quickly.
func spawn_bolt(from: Vector3, to: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = BOLT_COLOR
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var holder := Node3D.new()
	scene().add_child(holder)  # at the world's origin, so global positions work directly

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
