class_name Building
extends Entity
## Edificio: construcción por aldeanos, cola de entrenamiento y defensa (torres y centro urbano).

const MAX_QUEUE := 50

var complete := false
var progress := 0.0
var build_time := 10.0
var queue: Array = []
var train_timer := 0.0
var rally := Vector2.ZERO
var has_rally := false
var atk := 0.0
var attack_range := 0.0
var cooldown := 2.0
var cd_timer := 0.0
var scan_timer := 0.0
var attack_target = null


func setup(w, t: int, k: String, built: bool) -> void:
	world = w
	team = t
	kind = k
	def = GameData.BUILDINGS[k]
	max_hp = float(def["hp"])
	radius = float(def["radius"])
	armor = float(def.get("armor", 1))
	if k == "arbol_madre":
		# El Árbol Madre crece con la época del equipo (PV y armadura).
		var ep: int = w.epoch(t) if w != null else 0
		max_hp = GameData.tree_hp(ep)
		armor = GameData.tree_armor(ep)
	cls = "building"
	build_time = float(def["time"])
	atk = float(def.get("atk", 0))
	attack_range = float(def.get("range", 0))
	cooldown = float(def.get("cd", 2.0))
	if built:
		complete = true
		progress = build_time
		hp = max_hp
	else:
		hp = max_hp * 0.1


## Recalcula PV y armadura del Árbol Madre al cambiar la época (mantiene la fracción de vida).
func refresh_tree_stats() -> void:
	if kind != "arbol_madre":
		return
	var frac := hp / maxf(max_hp, 1.0)
	var ep: int = world.epoch(team)
	max_hp = GameData.tree_hp(ep)
	armor = GameData.tree_armor(ep)
	hp = max_hp * frac


func pop_provided() -> int:
	return int(def.get("pop", 0)) if complete else 0


func is_dropoff() -> bool:
	return complete and bool(def.get("dropoff", false))


func trainable_units() -> Array:
	var out: Array = []
	if not complete:
		return out
	# Solo las unidades de la época actual y la anterior (las antiguas quedan obsoletas);
	# si no hay ninguna, las más modernas disponibles.
	var ep: int = world.epoch(team)
	var available: Array = []
	var newest := -1
	for k in def.get("trains", []):
		var ue := int(GameData.UNITS[k]["epoch"])
		if ue <= ep:
			available.append(k)
			newest = maxi(newest, ue)
	for k in available:
		var ue2 := int(GameData.UNITS[k]["epoch"])
		if ue2 >= ep - 1 or ue2 == newest or bool(GameData.UNITS[k].get("always", false)):
			out.append(k)
	return out


## Añade una unidad a la cola. Devuelve "" si va bien o el motivo del fallo.
func enqueue(unit_kind: String) -> String:
	if not complete:
		return "El edificio no está terminado"
	if queue.size() >= MAX_QUEUE:
		return "La cola está llena"
	var cost: Dictionary = GameData.UNITS[unit_kind]["cost"]
	if not world.can_afford(team, cost):
		return "Recursos insuficientes"
	world.spend(team, cost)
	queue.append(unit_kind)
	return ""


func cancel_last() -> void:
	if queue.is_empty():
		return
	var k: String = queue.pop_back()
	world.refund(team, GameData.UNITS[k]["cost"])
	if queue.is_empty():
		train_timer = 0.0


func train_progress() -> float:
	if queue.is_empty():
		return 0.0
	return clampf(train_timer / float(GameData.UNITS[queue[0]]["time"]), 0.0, 1.0)


func add_progress(amount: float) -> void:
	if complete or dead:
		return
	progress += amount
	hp = minf(max_hp, hp + max_hp * 0.9 * amount / build_time)
	if progress >= build_time:
		complete = true
		world.on_building_completed(self)


func _process(delta: float) -> void:
	if dead:
		return
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta)
	if world.replica:
		return   # el invitado solo dibuja: el estado llega por la red
	if not complete:
		return
	if not queue.is_empty():
		_train(delta)
	if atk > 0.0:
		_defend(delta)


func _train(delta: float) -> void:
	if world.pop(team) >= world.pop_cap(team):
		if world.is_human(team):
			world.notify_once("pop", "Población al máximo: construye casas", 10.0, Vector2.INF, team)
		return
	var k: String = queue[0]
	train_timer += delta * world.train_mult(team)
	if train_timer >= float(GameData.UNITS[k]["time"]):
		train_timer = 0.0
		queue.pop_front()
		var spawn := position + Vector2(randf_range(-radius, radius) * 0.6, radius + 14.0)
		if String(GameData.UNITS[k]["cls"]) in ["naval", "fishing"]:
			# Los barcos nacen en el agua más cercana al puerto.
			spawn = world.nearest_water(position) + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
		var u = world.spawn_unit(team, k, spawn)
		world.sound_team(team, "ready")
		if has_rally:
			var r = world.pick_resource(rally, 20.0)
			if r != null and (u.is_villager() or u.is_fishing()):
				u.order_gather(r)
			else:
				u.order_move(rally)


func _defend(delta: float) -> void:
	cd_timer -= delta
	scan_timer -= delta
	# Campaña: multiplicador de alcance de las torres (p. ej. +40 % en el capítulo 5).
	var rng := attack_range
	if kind == "torre":
		rng *= float(world.tower_mult[team])
	if Entity.alive(attack_target) and attack_target.team == team:
		attack_target = null
	if Entity.alive(attack_target):
		var tpos: Vector2 = attack_target.position
		var trad: float = attack_target.radius
		if position.distance_to(tpos) - trad > rng + radius:
			attack_target = null
	else:
		attack_target = null
	if attack_target == null and scan_timer <= 0.0:
		scan_timer = 0.5
		attack_target = world.find_enemy_near(team, position, rng + radius, true, self)
	if attack_target != null and cd_timer <= 0.0:
		cd_timer = cooldown
		var tcls: String = attack_target.cls
		world.spawn_projectile(self, attack_target, atk * GameData.damage_mult("building", tcls), false)
		world.sound_at("rifle" if world.epoch(team) >= 4 else "bow", position)
