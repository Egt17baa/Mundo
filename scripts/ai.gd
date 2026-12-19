class_name EnemyAI
extends Node
## IA de un bando: gestiona la economía, construye, avanza de época, se defiende y ataca por oleadas.

var world
var team := 1
var enemy_team := 0
var difficulty := 1
var think_timer := 0.0
var wave_timer := 300.0
var wave_size := 8
var waves_sent := 0
## Parámetros de campaña (vacío = partida libre, comportamiento clásico).
var camp := false
var passive_until := 0.0
var wave_every := 0.0
var aggression := 0.5
var target_gatherers := false


func setup(w, t: int, diff: int) -> void:
	world = w
	team = t
	enemy_team = 1 - t
	difficulty = diff
	wave_timer = [480.0, 330.0, 230.0][diff]
	wave_size = [5, 8, 12][diff]
	think_timer = randf()


## Aplica los parámetros `enemy` de un capítulo de campaña.
## passive_until: segundos sin atacar · wave_every: periodo de oleadas (0 = sin oleadas) ·
## aggression: ≥ 0,6 ataca al Árbol Madre en las últimas oleadas · target_gatherers: acosa a los aldeanos.
func apply_campaign(p: Dictionary) -> void:
	camp = true
	passive_until = float(p.get("passive_until", 0.0))
	wave_every = float(p.get("wave_every", 0.0))
	aggression = float(p.get("aggression", 0.5))
	target_gatherers = bool(p.get("target_gatherers", false))
	wave_timer = passive_until if wave_every > 0.0 else 1.0e9


## Contraataque: todo el ejército sale ya contra el jugador (y contra su Árbol Madre).
func send_all() -> void:
	var army: Array = []
	for u in world.team_units(team):
		if not u.is_villager() and not u.is_religious() and not u.ai_ignore:
			army.append(u)
	_send_wave(army, true)


func _process(delta: float) -> void:
	if world == null or not world.started or world.game_over:
		return
	think_timer -= delta
	wave_timer -= delta
	if think_timer <= 0.0:
		think_timer = 1.0
		_think()


func _think() -> void:
	var tc = world.get_tc(team)
	if tc == null:
		return
	var ep: int = world.epoch(team)
	var villagers: Array = []
	var army: Array = []
	var religious := 0
	for u in world.team_units(team):
		if u.ai_ignore:
			continue
		if u.is_villager():
			villagers.append(u)
		else:
			army.append(u)
			if u.is_religious():
				religious += 1
	var pop: int = world.pop(team)
	var cap: int = world.pop_cap(team)

	# 1. Aldeanos
	var want_vill := mini(12 + ep * 4 + difficulty * 2, 40)
	if villagers.size() < want_vill and tc.queue.size() < 2:
		tc.enqueue("aldeano")

	# 2. Casas
	if cap < GameData.MAX_POP and cap - pop <= 4 and not _building_in_progress("casa"):
		_build("casa", villagers, tc.position)

	# 3. Edificios clave
	if villagers.size() >= 6 and _count("cuartel") == 0:
		_build("cuartel", villagers, tc.position)
	if _food_nodes_near(tc.position, 550.0) < 4 + ep and not _building_in_progress("granja"):
		_build("granja", villagers, tc.position, 90.0, 280.0)
	if villagers.size() >= 10 and _count("cuartel") > 0 and _count("templo") == 0:
		_build("templo", villagers, tc.position)
	if ep >= 2 and _count("establo") == 0:
		_build("establo", villagers, tc.position)
	if ep >= 3 and _count("taller") == 0:
		_build("taller", villagers, tc.position)
	if ep >= 5 and _count("fabrica") == 0:
		_build("fabrica", villagers, tc.position)
	if ep >= 1 and _count("torre") < 1 + difficulty and villagers.size() >= 10:
		_build("torre", villagers, tc.position, 150.0, 300.0)
	if _count("almacen") < 3 and not _building_in_progress("almacen"):
		for rt in ["wood", "gold", "stone"]:
			var r = world.find_resource(rt, tc.position, 1400.0, team)
			if r != null:
				var drop = world.nearest_dropoff(team, r.position)
				var dpos: Vector2 = drop.position if drop != null else tc.position
				if dpos.distance_to(r.position) > 420.0:
					if _build("almacen", villagers, r.position, 50.0, 120.0):
						break

	# 4. Avanzar de época
	if world.can_advance(team) and villagers.size() >= 8 + ep * 3:
		world.start_advance(team)

	# 5. Ejército (solo cuando la economía es razonable)
	# Ahorra para la siguiente época salvo que ya tenga un ejército mínimo o le ataquen.
	var saving: bool = world.can_advance(team) and villagers.size() >= 8 + ep * 3 \
		and army.size() >= 4 and world.find_enemy_near(team, tc.position, 700.0) == null
	if villagers.size() >= 6 and not saving:
		for b in world.team_buildings(team):
			if b.kind == "centro" or b.kind == "puerto" or not b.complete or b.queue.size() >= 2:
				continue
			if b.kind == "templo" and religious + b.queue.size() >= 1 + difficulty:
				continue
			var options: Array = b.trainable_units()
			if options.is_empty():
				continue
			# Preferir las unidades de la época más reciente
			var best_ep := 0
			for k in options:
				best_ep = maxi(best_ep, int(GameData.UNITS[k]["epoch"]))
			var modern: Array = []
			for k in options:
				if int(GameData.UNITS[k]["epoch"]) >= best_ep - 1:
					modern.append(k)
			var pick: String = modern[randi() % modern.size()]
			if world.can_afford(team, GameData.UNITS[pick]["cost"]):
				b.enqueue(pick)

	# 6. Aldeanos ociosos
	_assign_villagers(villagers, ep, tc)

	# 7. Defensa
	var threat = world.find_enemy_near(team, tc.position, 700.0)
	if threat != null:
		for u in army:
			if u.state == Unit.State.IDLE or (u.state == Unit.State.MOVE and not u.attack_move):
				u.order_attack(threat)

	# 8. Oleadas de ataque
	if camp:
		if wave_timer <= 0.0 and wave_every > 0.0 and army.size() >= 2:
			_send_wave(army, false)
			wave_timer = wave_every
		return
	if wave_timer <= 0.0 and army.size() >= wave_size:
		var target = _attack_target()
		if target != null:
			for u in army:
				u.order_move(target.position, true)
			waves_sent += 1
			wave_timer = [220.0, 160.0, 110.0][difficulty]
			wave_size += 2 + difficulty
			if enemy_team == GameData.PLAYER:
				world.notify_once("wave", "¡Un ejército enemigo se acerca!", 20.0)


## Oleada de campaña. En las últimas oleadas (aggression ≥ 0,6) parte del ejército va a por el Árbol Madre.
func _send_wave(army: Array, everything: bool) -> void:
	var target = _attack_target()
	if target == null or army.is_empty():
		return
	var final_waves := aggression >= 0.6 and (waves_sent >= 2 or everything)
	var tree = null
	for b in world.team_buildings(enemy_team, "arbol_madre"):
		tree = b
	var n_send := army.size() if everything else maxi(2, int(ceil(float(army.size()) * clampf(0.4 + aggression * 0.6, 0.0, 1.0))))
	var victim = null
	if target_gatherers:
		victim = _gatherer_target()
	var i := 0
	for u in army:
		if i >= n_send:
			break
		if u.is_religious():
			continue
		if final_waves and tree != null and i % 2 == 1:
			u.order_attack(tree)
		elif victim != null and i % 3 != 0:
			u.order_move(victim.position, true)
		else:
			u.order_move(target.position, true)
		i += 1
	waves_sent += 1
	if enemy_team == GameData.PLAYER:
		world.notify_once("wave", "¡Un ejército enemigo se acerca!", 20.0)


## Aldeano del jugador que recolecta (el oro primero), para acosarlo.
func _gatherer_target():
	var best = null
	for u in world.team_units(enemy_team):
		if not u.is_villager() or u.dead:
			continue
		if u.gather_type == "gold":
			return u
		if best == null and u.state == Unit.State.GATHER:
			best = u
	return best


func _attack_target():
	var tc = world.get_tc(enemy_team)
	if tc != null:
		return tc
	var bs: Array = world.team_buildings(enemy_team)
	return bs[0] if not bs.is_empty() else null


func _food_nodes_near(p: Vector2, r: float) -> int:
	var n := 0
	for res_node in world.resources:
		if res_node.res_type != "food" or res_node.dead or res_node.is_fish:
			continue
		if res_node.is_farm and res_node.team != team:
			continue
		var rp: Vector2 = res_node.position
		if rp.distance_to(p) <= r:
			n += 1
	return n


func _count(k: String) -> int:
	return world.team_buildings(team, k).size()


func _building_in_progress(k: String) -> bool:
	for b in world.team_buildings(team, k):
		if not b.complete:
			return true
	return false


func _build(k: String, villagers: Array, center: Vector2, min_d: float = 120.0, max_d: float = 420.0) -> bool:
	if villagers.is_empty():
		return false
	var d: Dictionary = GameData.BUILDINGS[k]
	if int(d["epoch"]) > world.epoch(team) or not world.can_afford(team, d["cost"]):
		return false
	for attempt in 30:
		var p: Vector2 = center + Vector2.from_angle(randf() * TAU) * randf_range(min_d, max_d)
		if world.can_place(k, p):
			var b = world.place_building(team, k, p)
			if b == null:
				return false
			var builders := 1 if k in ["casa", "granja", "almacen"] else 2
			var sorted := villagers.duplicate()
			sorted.sort_custom(func(a, c): return a.position.distance_squared_to(p) < c.position.distance_squared_to(p))
			var assigned := 0
			for v in sorted:
				if v.state == Unit.State.BUILD:
					continue
				v.order_build(b)
				assigned += 1
				if assigned >= builders:
					break
			return true
	return false


func _assign_villagers(villagers: Array, ep: int, tc) -> void:
	var weights := {"food": 0.5, "wood": 0.5, "gold": 0.0, "stone": 0.0}
	if ep >= 1:
		weights = {"food": 0.4, "wood": 0.3, "gold": 0.2, "stone": 0.1}
	if ep >= 2:
		weights = {"food": 0.38, "wood": 0.27, "gold": 0.25, "stone": 0.1}
	var counts := {"food": 0, "wood": 0, "gold": 0, "stone": 0}
	for v in villagers:
		if v.state != Unit.State.IDLE and v.gather_type != "":
			counts[v.gather_type] += 1
	var total := villagers.size()
	for v in villagers:
		if v.state != Unit.State.IDLE:
			continue
		var order: Array = GameData.RES_TYPES.duplicate()
		order.sort_custom(func(a, b): return weights[a] * total - counts[a] > weights[b] * total - counts[b])
		for rt in order:
			var r = world.find_resource(rt, tc.position, 1500.0, team)
			if r != null:
				v.order_gather(r)
				counts[rt] += 1
				break
