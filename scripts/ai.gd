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
## Guerra naval: en campaña solo si el capítulo lo pide (`navy`); `fleet` es el tope de barcos de guerra.
var navy_on := true
var fleet_cap_camp := 3
var fleet_attacking := false
## Aviación: sale unos segundos después que las tropas (vuela mucho más deprisa) y así llegan a la vez.
var air_wait := 0
var air_goal := Vector2.INF
## Aeronave que está ahorrando para fabricar ("" = por decidir).
var air_next := ""
var reserve_t := 0
var reserve_planes := 0
var fleet_go := true   # en campaña la flota solo sale a atacar con las oleadas (o el contraataque)
var fleet_cd := 0.0
var port_cd := 0.0
## Con más de 2 equipos: cuenta atrás (s) para volver a elegir al rival.
var enemy_timer := 0.0


func setup(w, t: int, diff: int) -> void:
	world = w
	team = t
	enemy_team = 1 - t if w.teams.size() == 2 else 0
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
	navy_on = bool(p.get("navy", false))
	fleet_cap_camp = int(p.get("fleet", 3))
	fleet_go = false
	wave_timer = passive_until if wave_every > 0.0 else 1.0e9


## Contraataque: todo el ejército sale ya contra el jugador (y contra su Árbol Madre).
func send_all() -> void:
	var army: Array = []
	for u in world.team_units(team):
		if not u.is_villager() and not u.is_religious() and not u.ai_ignore and not u.is_ship:
			army.append(u)
	fleet_go = true
	fleet_cd = 0.0
	_send_wave(army, true)


func _process(delta: float) -> void:
	if world == null or not world.started or world.game_over:
		return
	think_timer -= delta
	wave_timer -= delta
	if think_timer <= 0.0:
		think_timer = 1.0
		_think()


## Elige al rival: el equipo vivo cuyo Centro Urbano está más cerca del mío, penalizando al que tiene más ejército y
## edificios (a igualdad de distancia, el más débil). Con 2 equipos siempre es el otro. Devuelve -1 si no queda ninguno.
func _pick_enemy() -> int:
	if world.teams.size() == 2:
		return 1 - team
	var tc = world.get_tc(team)
	var best := -1
	var best_score := INF
	for t in world.teams.size():
		if t == team or world.is_eliminated(t):
			continue
		var etc = world.get_tc(t)
		if etc == null:
			continue
		var d: float = tc.position.distance_to(etc.position) if tc != null else 1000.0
		var strength := float(world.team_units(t).size() + 2 * world.team_buildings(t).size())
		var score := d + 6.0 * strength
		if score < best_score:
			best_score = score
			best = t
	return best


func _think() -> void:
	var tc = world.get_tc(team)
	if tc == null or world.is_eliminated(team):
		return
	if world.teams.size() > 2:
		enemy_timer -= 1.0
		if enemy_timer <= 0.0 or world.is_eliminated(enemy_team):
			enemy_timer = 20.0
			var pe := _pick_enemy()
			if pe >= 0:
				enemy_team = pe
	var ep: int = world.epoch(team)
	var villagers: Array = []
	var army: Array = []
	var ships: Array = []
	var fishers: Array = []
	var religious := 0
	var planes := 0
	for u in world.team_units(team):
		if u.ai_ignore:
			continue
		if u.is_villager():
			villagers.append(u)
		elif u.is_fishing():
			fishers.append(u)
		elif u.is_ship:
			ships.append(u)
		else:
			army.append(u)
			if u.is_religious():
				religious += 1
			elif u.is_air:
				planes += 1
	var pop: int = world.pop(team)
	var cap: int = world.pop_cap(team)

	# 1. Aldeanos
	var want_vill := mini(12 + ep * 4 + difficulty * 2, 40)
	if villagers.size() < want_vill and tc.queue.size() < 2:
		_enq(tc, "aldeano")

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
	if ep >= 8 and _count("centro_datos") == 0 and not _building_in_progress("centro_datos"):
		_build("centro_datos", villagers, tc.position, 150.0, 420.0)
	if ep >= 8 and _count("aerodromo") == 0 and not _building_in_progress("aerodromo"):
		_build("aerodromo", villagers, tc.position, 160.0, 460.0)
	if navy_on and _count("puerto") == 0 and not _building_in_progress("puerto") \
			and villagers.size() >= (6 if difficulty >= 2 else 8) and world.res(team, "wood") >= 190.0:
		port_cd -= 1.0
		if port_cd <= 0.0:
			port_cd = 8.0
			_build_port(villagers, army, tc)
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

	# 3b. Obras propias sin constructor (los mataron o los reclamaron): se retoman de una en una.
	for b in world.team_buildings(team):
		if b.complete:
			continue
		var busy := false
		for v in villagers:
			if v.state == Unit.State.BUILD and (v.target == b or world.replica):
				busy = true
				break
		if not busy:
			_assign_builders(b, villagers, 1)
			break

	# 4. Avanzar de época
	if world.can_advance(team) and villagers.size() >= 8 + ep * 3:
		_advance()

	# 5. Ejército (solo cuando la economía es razonable)
	# Ahorra para la siguiente época salvo que ya tenga un ejército mínimo o le ataquen.
	var saving: bool = world.can_advance(team) and villagers.size() >= 8 + ep * 3 \
		and army.size() >= 4 and world.find_enemy_near(team, tc.position, 700.0) == null
	# Desde la Edad Digital reserva oro para el Centro de datos, el Aeródromo y un mínimo de aeronaves: con el ejército
	# básico hecho y sin enemigos cerca, solo produce el Aeródromo.
	var reserve: bool = ep >= 8 and army.size() - planes >= 8 and planes < 2 + difficulty \
		and world.find_enemy_near(team, tc.position, 700.0) == null
	# Tope: si en 60 s no consigue otra aeronave (falta un recurso, obra parada...), vuelve a producir tropas 90 s.
	if planes > reserve_planes:
		reserve_t = 0
	reserve_planes = planes
	if reserve_t < 0:
		reserve_t += 1
		reserve = false
	elif reserve:
		reserve_t += 1
		if reserve_t > 60:
			reserve_t = -90
	if villagers.size() >= 6 and not saving:
		for b in world.team_buildings(team):
			if reserve and b.kind != "aerodromo":
				continue
			if b.kind == "centro" or b.kind == "puerto" or not b.complete or b.queue.size() >= 2:
				continue
			if b.kind == "templo" and religious + b.queue.size() >= 1 + difficulty:
				continue
			if b.kind == "aerodromo" and planes + b.queue.size() >= 3 + 2 * difficulty:
				continue
			var options: Array = b.trainable_units()
			if options.is_empty():
				continue
			if b.kind == "aerodromo":
				if air_next == "" or not options.has(air_next):
					air_next = _pick_plane(options)
				if world.can_afford(team, GameData.UNITS[air_next]["cost"]):
					_enq(b, air_next)
					air_next = ""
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
				_enq(b, pick)

	# 5b. Pesca y flota
	if navy_on or not ships.is_empty():
		_naval(villagers, army, ships, fishers, ep, tc, saving)

	# 6. Aldeanos ociosos
	_assign_villagers(villagers, ep, tc)

	# 7. Defensa
	var threat = world.find_enemy_near(team, tc.position, 700.0)
	if threat != null:
		for u in army:
			if (u.state == Unit.State.IDLE or (u.state == Unit.State.MOVE and not u.attack_move)) and world.can_attack(u, threat):
				_attack(u, threat)
	# Aeronaves enemigas sobre la base: salen a por ellas las propias (el resto dispara a lo que se le acerca).
	for u in army:
		if u.is_air and u.state == Unit.State.IDLE:
			var raider = world.find_enemy_near(team, tc.position, 900.0, true, u)
			if raider != null:
				_attack(u, raider)

	if air_goal.x < INF:
		air_wait -= 1
		if air_wait <= 0:
			for u in army:
				if u.is_air:
					_move(u, air_goal, true)
			air_goal = Vector2.INF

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
				if not u.is_air:
					_move(u, target.position, true)
			_launch_air(target.position)
			waves_sent += 1
			wave_timer = [220.0, 160.0, 110.0][difficulty]
			wave_size += 2 + difficulty
			if world.is_human(enemy_team):
				world.notify_once("wave", "¡Un ejército enemigo se acerca!", 20.0, Vector2.INF, enemy_team)


## Puerto en la orilla más cercana al Centro Urbano (World.find_dock_spot). Si el jugador-IA aún no ha explorado
## la costa, manda a una unidad a verla y vuelve a intentarlo.
func _build_port(villagers: Array, army: Array, tc) -> bool:
	if not world.has_water() or not world.can_afford(team, GameData.BUILDINGS["puerto"]["cost"]):
		return false
	for i in 4:
		var near: Vector2 = tc.position
		if i > 0:
			near += Vector2.from_angle(randf() * TAU) * randf_range(150.0, 600.0)
		var spot: Vector2 = world.find_dock_spot(team, near)
		if spot == Vector2.INF:
			continue
		var reason: String = world.check_place(team, "puerto", spot)
		if reason == "":
			if _place(villagers, "puerto", spot, 2):
				return true
		elif reason.contains("explorar"):
			var scout = null
			for u in army:
				if u.state == Unit.State.IDLE:
					scout = u
					break
			if scout == null and not villagers.is_empty():
				scout = villagers[0]
			if scout != null:
				_move(scout, spot)
			return false
	return false


## Pesca y flota de guerra: pesqueros, barcos del Puerto, defensa del puerto y ataque en grupo.
func _naval(villagers: Array, army: Array, ships: Array, fishers: Array, ep: int, tc, saving: bool) -> void:
	var port = null
	for b in world.team_buildings(team, "puerto"):
		if b.complete:
			port = b
			break
	if port != null and navy_on:
		var fish_bank = world.find_resource("food", port.position, 3000.0, team, true)
		# 1. Pesqueros (2 a 5 según la época y la dificultad)
		var want_fish := clampi(2 + ep / 3 + (1 if difficulty >= 2 else 0), 2, 5)
		var queued_fish := 0
		for k in port.queue:
			if k == "pesquero":
				queued_fish += 1
		if fish_bank != null and fishers.size() + queued_fish < want_fish and port.queue.size() < 2 and villagers.size() >= 6:
			_enq(port, "pesquero")
		# 2. Barcos de guerra: el mejor de la época, sin ahogar la economía ni el ejército de tierra
		var cap: int = fleet_cap_camp if camp else [5, 6, 8][difficulty]
		var queued_war := 0
		for k in port.queue:
			if k != "pesquero":
				queued_war += 1
		var land_ok: bool = camp or army.size() >= 2 + difficulty * 2
		var ratio_ok: bool = camp or ships.size() < 2 + army.size() / 3
		if ships.size() + queued_war < cap and queued_war == 0 and port.queue.size() < 2 and not saving \
				and villagers.size() >= 8 and land_ok and ratio_ok:
			var pick := _pick_ship(port, ships)
			if pick != "" and world.can_afford(team, GameData.UNITS[pick]["cost"]):
				_enq(port, pick)
	# 3. Los pesqueros ociosos buscan otro banco
	for f in fishers:
		if f.state == Unit.State.IDLE:
			var bank = world.find_resource("food", f.position, 3000.0, team, true)
			if bank != null:
				_gather(f, bank)
	_fleet(ships, port, tc)


## Mejor barco de guerra de la época; en la Moderna mezcla destructores y submarinos (2:1).
func _pick_ship(port, ships: Array) -> String:
	var best_ep := -1
	var naval: Array = []
	for k in port.trainable_units():
		if String(GameData.UNITS[k]["cls"]) == "naval":
			naval.append(k)
			best_ep = maxi(best_ep, int(GameData.UNITS[k]["epoch"]))
	var cands: Array = []
	for k in naval:
		if int(GameData.UNITS[k]["epoch"]) == best_ep:
			cands.append(k)
	if cands.is_empty():
		return ""
	if cands.has("submarino") and cands.has("destructor"):
		var subs := 0
		for s in ships:
			if s.kind == "submarino":
				subs += 1
		for k in port.queue:
			if k == "submarino":
				subs += 1
		return "submarino" if subs * 2 < ships.size() - subs else "destructor"
	return cands[randi() % cands.size()]


## Órdenes de la flota cada pocos segundos: defender el puerto y atacar en grupo.
func _fleet(ships: Array, port, tc) -> void:
	if ships.is_empty():
		fleet_attacking = false
		return
	fleet_cd -= 1.0
	if fleet_cd > 0.0:
		return
	fleet_cd = 3.0
	var home: Vector2 = port.position if port != null else tc.position
	var lead = ships[0]
	for s in ships:
		if s.kind != "submarino":
			lead = s
			break
	# Defensa: barcos (y tropas en la orilla) enemigos cerca del puerto
	var threat = world.find_enemy_near(team, home, 700.0, true, lead)
	if threat != null:
		for s in ships:
			if _free(s) and s.position.distance_to(home) < 1300.0 and world.can_attack(s, threat):
				_attack(s, threat)
		return
	var min_ships := 2 if camp else 4
	if fleet_attacking and ships.size() < 2:
		fleet_attacking = false
	elif not fleet_attacking and ships.size() >= min_ships and fleet_go:
		fleet_attacking = true
	if not fleet_attacking:
		# Reagrupa junto al puerto
		var rally: Vector2 = world.nearest_water(home, true)
		for s in ships:
			if s.state == Unit.State.IDLE and s.position.distance_to(rally) > 450.0:
				_move(s, rally)
		return
	var center := Vector2.ZERO
	for s in ships:
		center += s.position
	center /= float(ships.size())
	var target = _naval_target(center, lead)
	if target == null:
		var etc = world.get_tc(enemy_team)
		var goal: Vector2 = world.nearest_water(etc.position, true) if etc != null else center
		for s in ships:
			if s.state == Unit.State.IDLE and s.position.distance_to(goal) > 400.0:
				_move(s, goal, true)
		return
	for s in ships:
		if not _free(s):
			continue
		if target is Unit:
			if world.can_attack(s, target):
				_attack(s, target)
		elif s.kind == "submarino":
			_move(s, lead.position, true)   # los submarinos escoltan: solo atacan barcos
		else:
			_attack(s, target)


func _free(s) -> bool:
	return s.state == Unit.State.IDLE or (s.state == Unit.State.MOVE and not s.attack_move) \
		or (s.state == Unit.State.MOVE and s.position.distance_to(s.move_target) < 30.0)


## Objetivo naval: barcos enemigos detectados, luego el Puerto y luego edificios alcanzables desde el agua.
func _naval_target(center: Vector2, lead):
	var best = null
	var bd := INF
	for u in world.units:
		if u.team != enemy_team or u.dead or not u.is_ship or not world.can_attack(lead, u):
			continue
		var d: float = center.distance_to(u.position) - (400.0 if u.cls == "naval" else 0.0)
		if d < bd:
			bd = d
			best = u
	if best != null:
		return best
	var rng: float = lead.attack_range - 10.0
	for b in world.buildings:
		if b.team != enemy_team or b.dead or world.land_to_water(b.position) - float(b.radius) > rng:
			continue
		var d2: float = center.distance_to(b.position) - (600.0 if b.kind == "puerto" else 0.0)
		if d2 < bd:
			bd = d2
			best = b
	return best


## Siguiente aeronave: de la edad más reciente; la nave nodriza, solo si ya puede pagarla y no tiene otra.
func _pick_plane(options: Array) -> String:
	var best_ep := 0
	for k in options:
		best_ep = maxi(best_ep, int(GameData.UNITS[k]["epoch"]))
	var cands: Array = []
	for k in options:
		if int(GameData.UNITS[k]["epoch"]) < best_ep:
			continue
		if k == "nodriza":
			if not world.can_afford(team, GameData.UNITS[k]["cost"]):
				continue
			var owned := false
			for u in world.team_units(team):
				owned = owned or u.kind == k
			if owned:
				continue
		cands.append(k)
	return cands[randi() % cands.size()]


## Programa la salida de las aeronaves para que lleguen con las tropas (que avanzan a unos 90 px/s).
func _launch_air(goal: Vector2) -> void:
	var tc = world.get_tc(team)
	air_goal = goal
	air_wait = int((tc.position.distance_to(goal) if tc != null else 1500.0) / 160.0)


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
	_launch_air(target.position)
	for u in army:
		if i >= n_send:
			break
		if u.is_religious() or u.is_air:
			continue
		if final_waves and tree != null and i % 2 == 1:
			_attack(u, tree)
		elif victim != null and i % 3 != 0:
			_move(u, victim.position, true)
		else:
			_move(u, target.position, true)
		i += 1
	if waves_sent >= 1:
		fleet_go = true
	waves_sent += 1
	if world.is_human(enemy_team):
		world.notify_once("wave", "¡Un ejército enemigo se acerca!", 20.0, Vector2.INF, enemy_team)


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
			return _place(villagers, k, p, 1 if k in ["casa", "granja", "almacen"] else 2)
	return false


## Los n aldeanos más cercanos a p que no estén ya construyendo.
func _pick_builders(p: Vector2, villagers: Array, n: int) -> Array:
	var sorted := villagers.duplicate()
	sorted.sort_custom(func(a, c): return a.position.distance_squared_to(p) < c.position.distance_squared_to(p))
	var out: Array = []
	for v in sorted:
		if v.state == Unit.State.BUILD:
			continue
		out.append(v)
		if out.size() >= n:
			break
	return out


func _assign_builders(b, villagers: Array, builders: int) -> void:
	for v in _pick_builders(b.position, villagers, builders):
		_build_at(v, b)


# ---------------------------------------------------------------- Órdenes
# En solitario y en el anfitrión actúan directamente sobre las entidades. En el invitado (mundo réplica) la IA
# solo puede emitir órdenes de red (Commands), que ejecuta el anfitrión tras validarlas.

func _move(u, p: Vector2, aggressive: bool = false) -> void:
	if world.replica:
		Commands.issue({"t": "move", "ids": [u.net_id], "pos": p, "aggr": aggressive, "q": 1})
	else:
		u.order_move(p, aggressive)


func _attack(u, e) -> void:
	if world.replica:
		Commands.issue({"t": "attack", "ids": [u.net_id], "target": e.net_id, "q": 1})
	else:
		u.order_attack(e)


func _gather(u, r) -> void:
	if world.replica:
		Commands.issue({"t": "gather", "ids": [u.net_id], "target": r.net_id, "q": 1})
	else:
		u.order_gather(r)


func _build_at(u, b) -> void:
	if world.replica:
		Commands.issue({"t": "build", "ids": [u.net_id], "target": b.net_id, "q": 1})
	else:
		u.order_build(b)


func _enq(b, k: String) -> void:
	if world.replica:
		Commands.issue({"t": "train", "id": b.net_id, "kind": k, "n": 1, "q": 1})
	else:
		b.enqueue(k)


func _advance() -> void:
	if world.replica:
		Commands.issue({"t": "advance", "q": 1})
	else:
		world.start_advance(team)


## Coloca un edificio y le asigna constructores. true si se ha colocado (en el invitado, si se ha enviado la orden).
func _place(villagers: Array, k: String, p: Vector2, n_builders: int) -> bool:
	if world.replica:
		var ids: Array = []
		for v in _pick_builders(p, villagers, n_builders):
			ids.append(v.net_id)
		Commands.issue({"t": "place", "kind": k, "pos": p, "ids": ids, "q": 1})
		return true
	var b = world.place_building(team, k, p)
	if b == null:
		return false
	_assign_builders(b, villagers, n_builders)
	return true


func _assign_villagers(villagers: Array, ep: int, tc) -> void:
	var weights := {"food": 0.5, "wood": 0.5, "gold": 0.0, "stone": 0.0}
	if ep >= 1:
		weights = {"food": 0.4, "wood": 0.3, "gold": 0.2, "stone": 0.1}
	if ep >= 2:
		weights = {"food": 0.38, "wood": 0.27, "gold": 0.25, "stone": 0.1}
	# Reparto dinámico: lo que sobra pesa menos y los pesqueros ya aportan comida.
	var fishers := 0
	for u in world.team_units(team):
		if u.is_ship and u.is_fishing():
			fishers += 1
	weights["food"] = maxf(0.1, float(weights["food"]) - 0.05 * float(fishers))
	for rt in weights:
		if world.res(team, rt) > 1500.0:
			weights[rt] = float(weights[rt]) * 0.25
	var wsum := 0.0
	for rt in weights:
		wsum += float(weights[rt])
	for rt in weights:
		weights[rt] = float(weights[rt]) / maxf(wsum, 0.001)
	var counts := {"food": 0, "wood": 0, "gold": 0, "stone": 0}
	for v in villagers:
		if v.state != Unit.State.IDLE and v.gather_type != "":
			counts[v.gather_type] += 1
	var total := villagers.size()
	# Si un recurso se acumula (> 2000), pasa hasta 2 de sus recolectores al recurso que más falta.
	var short := ""
	for rt in weights:
		if float(weights[rt]) > 0.0 and (short == "" or world.res(team, rt) < world.res(team, short)):
			short = rt
	if short != "" and world.res(team, short) < 400.0:
		for rt in weights:
			if rt == short or world.res(team, rt) <= 2000.0:
				continue
			var moved := 0
			for v in villagers:
				if moved >= 2:
					break
				if v.gather_type == rt and v.state == Unit.State.GATHER:
					var r = world.find_resource(short, tc.position, 1500.0, team)
					if r == null:
						break
					_gather(v, r)
					counts[rt] -= 1
					counts[short] += 1
					moved += 1
	for v in villagers:
		if v.state != Unit.State.IDLE:
			continue
		var order: Array = GameData.RES_TYPES.duplicate()
		order.sort_custom(func(a, b): return weights[a] * total - counts[a] > weights[b] * total - counts[b])
		for rt in order:
			var r = world.find_resource(rt, tc.position, 1500.0, team)
			if r != null:
				_gather(v, r)
				counts[rt] += 1
				break
