class_name World
extends Node2D
## Mundo de juego: mapa, listas de entidades, economía por equipo, épocas y consultas espaciales.

signal message(text: String)
signal game_finished(victory: bool)
signal epoch_changed(team: int, epoch: int)
## Campaña: un edificio ha sido destruido / completado.
signal building_destroyed(kind: String, team: int, b)
signal building_completed(b)
## Se emite al crear cualquier entidad (unidad, edificio, recurso, proyectil o marcador).
signal entity_spawned(e)

const MAP_SIZE := Vector2(3200, 3200)
const CELL := 64.0
## Radio del tronco de un árbol para el movimiento (px): las unidades se cuelan entre árboles pero no los atraviesan.
const TRUNK_R := 9.0

var units: Array = []
var buildings: Array = []
var resources: Array = []
var teams: Array = []
var difficulty := 1
var start_epoch := 0
var epoch_locked := false
var started := false
var game_over := false
var elapsed := 0.0
var objects: Node2D
var fx: Node2D
var fog: Fog
var sfx = null
var grid := {}
## Rejilla espacial de árboles vivos (celdas de CELL px): los árboles no se mueven.
var tree_grid := {}
## Rutas: rejilla de navegación gruesa con A* (ver pathfinder.gd).
var nav: Pathfinder
## Misma rejilla con más margen, para unidades grandes (asedio, caballería).
var nav_big: Pathfinder
var notified := {}
## Campaña: la partida la gestiona el gestor de campaña (la destrucción del CU enemigo no termina sola).
var campaign_mode := false
## Última época (índice) a la que se puede avanzar (campaña); 99 = sin límite.
var max_epoch := 99
## Edificios de campaña construibles por el jugador además de BUILD_ORDER (p. ej. "arca" en el capítulo 8).
var buildable_extra: Array = []
## Multiplicador de alcance de las torres de cada equipo.
var tower_mult := [1.0, 1.0]
## Recursos recogidos por equipo y tipo desde el inicio de la partida.
var gathered_res := [{}, {}]
var pop_count := [0, 0]
var cap_cache := [0, 0]
var last_alert_pos := Vector2.ZERO
var stats := [
	{"trained": 0, "lost": 0, "kills": 0, "gathered": 0.0},
	{"trained": 0, "lost": 0, "kills": 0, "gathered": 0.0},
]


func start(diff: int, seed_value: int = 0, era: int = 0, lock_era: bool = false) -> void:
	difficulty = diff
	start_epoch = clampi(era, 0, GameData.EPOCHS.size() - 1)
	epoch_locked = lock_era
	if seed_value != 0:
		seed(seed_value)
	else:
		randomize()
	objects = Node2D.new()
	objects.name = "Objects"
	add_child(objects)
	fx = Node2D.new()
	fx.name = "FX"
	add_child(fx)
	gathered_res = [{}, {}]
	teams = []
	for i in 2:
		var t := {"epoch": start_epoch, "advancing": false, "advance_timer": 0.0}
		for r in GameData.RES_TYPES:
			t[r] = float(GameData.START_RES[r]) + float(GameData.ERA_BONUS_RES[r]) * start_epoch
		teams.append(t)
	nav = Pathfinder.new()
	nav.setup(MAP_SIZE, 13.0)
	nav_big = Pathfinder.new()
	nav_big.setup(MAP_SIZE, 19.0)
	_generate_map()
	nav.label_now()
	nav_big.label_now()
	_recompute_caps()
	fog = Fog.new()
	fog.name = "Fog"
	add_child(fog)
	fog.setup(self, GameData.PLAYER)
	started = true


func _process(delta: float) -> void:
	if not started or game_over:
		return
	elapsed += delta
	_rebuild_grid()
	nav.process(delta)
	nav_big.process(delta)
	for t in 2:
		var td: Dictionary = teams[t]
		if td["advancing"]:
			td["advance_timer"] = float(td["advance_timer"]) + delta * train_mult(t)
			if float(td["advance_timer"]) >= GameData.EPOCH_TIME:
				td["advancing"] = false
				td["advance_timer"] = 0.0
				td["epoch"] = int(td["epoch"]) + 1
				var ename := GameData.epoch_name(int(td["epoch"]))
				if t == GameData.PLAYER:
					message.emit("¡Has entrado en la %s!" % ename)
					sound("fanfare%d" % int(td["epoch"]))
				else:
					message.emit("El enemigo ha avanzado a la %s" % ename)
				epoch_changed.emit(t, int(td["epoch"]))
				for tb in team_buildings(t, "arbol_madre"):
					tb.refresh_tree_stats()


# ---------------------------------------------------------------- Generación del mapa

func _generate_map() -> void:
	var bases := [Vector2(520, MAP_SIZE.y - 520), Vector2(MAP_SIZE.x - 520, 520)]
	for t in 2:
		_spawn_base(t, bases[t])
	# Bosques repartidos por el mapa
	var placed := 0
	var tries := 0
	while placed < 16 and tries < 400:
		tries += 1
		var c := Vector2(randf_range(150, MAP_SIZE.x - 150), randf_range(150, MAP_SIZE.y - 150))
		if c.distance_to(bases[0]) < 480.0 or c.distance_to(bases[1]) < 480.0:
			continue
		_forest(c, randi_range(10, 24), randf_range(70.0, 150.0))
		placed += 1
	# Oro y piedra en el centro y en zonas intermedias (simétricos)
	var center := MAP_SIZE * 0.5
	_cluster("gold", center + Vector2(-90, -90), 4, 30.0, 500.0)
	_cluster("stone", center + Vector2(90, 90), 4, 30.0, 450.0)
	for k in 3:
		var p := Vector2(randf_range(700, 1300), randf_range(1500, 2500))
		var mirrored := MAP_SIZE - p
		var rt := "gold" if k % 2 == 0 else "stone"
		_cluster(rt, p, 3, 26.0, 400.0)
		_cluster(rt, mirrored, 3, 26.0, 400.0)
	for k in 4:
		var p3 := Vector2(randf_range(400, 1500), randf_range(1600, 2800))
		_cluster("food", p3, 5, 45.0, 150.0)
		_cluster("food", MAP_SIZE - p3, 5, 45.0, 150.0)


func _spawn_base(t: int, base: Vector2) -> void:
	spawn_building(t, "centro", base, true)
	var away := (MAP_SIZE * 0.5 - base).normalized()
	var n_vill := 4 + GameData.ERA_BONUS_VILLAGERS * start_epoch
	for i in n_vill:
		spawn_unit(t, "aldeano", base + Vector2.from_angle(float(i) * TAU / float(n_vill) + 0.4) * 85.0)
	# Casas iniciales si se empieza en una época avanzada
	for h in start_epoch:
		var ang := (-away).angle() + (float(h) - float(start_epoch - 1) * 0.5) * 0.6
		spawn_building(t, "casa", base + Vector2.from_angle(ang) * 135.0, true)
	var side := Vector2(-away.y, away.x)
	_cluster("food", base + side * 210.0 + away * 40.0, 8, 50.0, 200.0)
	_cluster("food", base - side * 230.0 + away * 160.0, 5, 40.0, 150.0)
	_forest(base - away * 280.0 + side * 80.0, 32, 120.0)
	_forest(base - side * 300.0 - away * 60.0, 18, 90.0)
	_cluster("gold", base + away * 270.0 - side * 120.0, 4, 30.0, 400.0)
	_cluster("stone", base + away * 230.0 + side * 190.0, 4, 30.0, 350.0)


func _cluster(type: String, center: Vector2, n: int, spread: float, amount: float) -> void:
	for i in n:
		for attempt in 6:
			var p := clamp_pos(center + Vector2(randf_range(-spread, spread), randf_range(-spread, spread)))
			if _free_spot(p, 26.0):
				spawn_resource(type, p, amount)
				break


func _forest(center: Vector2, n: int, spread: float) -> void:
	for i in n:
		for attempt in 6:
			var p := clamp_pos(center + Vector2.from_angle(randf() * TAU) * sqrt(randf()) * spread)
			if _free_spot(p, 20.0):
				spawn_resource("wood", p, 100.0)
				break


func _free_spot(p: Vector2, r: float) -> bool:
	if p.x < 40 or p.y < 40 or p.x > MAP_SIZE.x - 40 or p.y > MAP_SIZE.y - 40:
		return false
	for res in resources:
		var rp: Vector2 = res.position
		if p.distance_to(rp) < r:
			return false
	for b in buildings:
		var bp: Vector2 = b.position
		var br: float = b.radius
		if p.distance_to(bp) < r + br + 40.0:
			return false
	return true


# ---------------------------------------------------------------- Creación de entidades

func spawn_unit(t: int, k: String, p: Vector2) -> Unit:
	var u := Unit.new()
	u.setup(self, t, k)
	u.position = clamp_pos(p)
	if fog != null and t != GameData.PLAYER:
		u.visible = fog.is_visible_at(u.position)
	objects.add_child(u)
	units.append(u)
	pop_count[t] += 1
	stats[t]["trained"] += 1
	entity_spawned.emit(u)
	return u


func spawn_building(t: int, k: String, p: Vector2, built: bool) -> Building:
	var b := Building.new()
	b.setup(self, t, k, built)
	b.position = p
	if fog != null and t != GameData.PLAYER:
		b.visible = fog.is_explored_at(p)
	objects.add_child(b)
	buildings.append(b)
	nav.add_building(p, b.radius)
	nav_big.add_building(p, b.radius)
	entity_spawned.emit(b)
	return b


func spawn_resource(type: String, p: Vector2, amount: float, farm: bool = false, owner_team: int = -1) -> ResourceNode:
	var r := ResourceNode.new()
	r.setup(self, type, amount, farm, owner_team)
	r.position = p
	objects.add_child(r)
	resources.append(r)
	if type == "wood" and not farm:
		var tk := Vector2i(int(p.x / CELL), int(p.y / CELL))
		if tree_grid.has(tk):
			tree_grid[tk].append(r)
		else:
			tree_grid[tk] = [r]
		nav.add_tree(p)
		nav_big.add_tree(p)
	entity_spawned.emit(r)
	return r


func spawn_projectile(src, tgt, dmg: float, siege: bool) -> void:
	var pr := Projectile.new()
	pr.world = self
	pr.setup(src, tgt, dmg, siege)
	fx.add_child(pr)
	entity_spawned.emit(pr)


func spawn_marker(p: Vector2, c: Color, size: float = 18.0, dur: float = 0.5) -> void:
	if fx == null:
		return
	var m := FxMarker.new()
	m.setup(p, c, size, dur)
	fx.add_child(m)
	entity_spawned.emit(m)


# ---------------------------------------------------------------- Eventos

func on_entity_died(e) -> void:
	spawn_marker(e.position, Color(1, 0.5, 0.2), e.radius + 10.0, 0.6)
	sound_at("collapse" if e is Building else "death", e.position)
	var t: int = e.team
	stats[t]["lost"] += 1
	stats[1 - t]["kills"] += 1
	if e is Unit:
		units.erase(e)
		pop_count[t] -= 1
	elif e is Building:
		buildings.erase(e)
		nav.remove_building(e.position, e.radius)
		nav_big.remove_building(e.position, e.radius)
		_recompute_caps()
		building_destroyed.emit(e.kind, t, e)
		if e.kind == "centro" and get_tc(t) == null and not game_over:
			# En campaña solo la caída del CU del jugador termina la partida: el enemigo lo gestionan los objetivos.
			if not campaign_mode or t == GameData.PLAYER:
				game_over = true
				game_finished.emit(t != GameData.PLAYER)


## Un religioso ha convertido a la unidad u: pasa al equipo new_team.
func convert_unit(u, new_team: int) -> void:
	if not Entity.alive(u) or u.team == new_team:
		return
	var old: int = u.team
	pop_count[old] -= 1
	pop_count[new_team] += 1
	stats[new_team]["kills"] += 1
	u.team = new_team
	u.auto_convert = new_team != GameData.PLAYER
	u.stop()
	u.gather_type = ""
	u.carry = 0.0
	u.set_selected(false)
	u.visible = new_team == GameData.PLAYER or fog == null or fog.is_visible_at(u.position)
	spawn_marker(u.position, Color(1, 0.95, 0.6), 26.0, 0.9)
	if new_team == GameData.PLAYER:
		message.emit("¡Has convertido a un %s enemigo!" % u.display_name())
		sound("complete")
	elif old == GameData.PLAYER:
		last_alert_pos = u.position
		message.emit("¡El enemigo ha convertido a tu %s!" % u.display_name())
		sound("alert")


func on_resource_depleted(r) -> void:
	resources.erase(r)
	if r.res_type == "wood" and not r.is_farm:
		var tk := Vector2i(int(r.position.x / CELL), int(r.position.y / CELL))
		if tree_grid.has(tk):
			tree_grid[tk].erase(r)
		nav.remove_tree(r.position)
		nav_big.remove_tree(r.position)


func on_building_completed(b) -> void:
	if b.kind == "granja":
		var farm := spawn_resource("food", b.position, 450.0, true, b.team)
		for u in units:
			if u.target == b:
				u.order_gather(farm)
		buildings.erase(b)
		nav.remove_building(b.position, b.radius)
		nav_big.remove_building(b.position, b.radius)
		b.dead = true
		b.queue_free()
		return
	_recompute_caps()
	building_completed.emit(b)
	if b.team == GameData.PLAYER:
		message.emit("%s terminado" % b.display_name())
		sound("complete")


func _recompute_caps() -> void:
	cap_cache = [0, 0]
	for b in buildings:
		if b.team < 2:
			cap_cache[b.team] += b.pop_provided()
	for t in 2:
		cap_cache[t] = mini(cap_cache[t], GameData.MAX_POP)


func notify(text: String) -> void:
	message.emit(text)


func notify_once(key: String, text: String, cooldown: float, pos: Vector2 = Vector2.INF) -> void:
	var last: float = float(notified.get(key, -9999.0))
	if elapsed - last < cooldown:
		return
	notified[key] = elapsed
	if pos != Vector2.INF:
		last_alert_pos = pos
	if key == "attacked" or key == "wave":
		sound("alert")
	message.emit(text)


func sound(sound_name: String) -> void:
	if sfx != null:
		sfx.play(sound_name)


func sound_at(sound_name: String, pos: Vector2) -> void:
	if sfx != null:
		sfx.play_at(sound_name, pos)


# ---------------------------------------------------------------- Economía

func res(t: int, r: String) -> float:
	return float(teams[t][r])


func can_afford(t: int, cost: Dictionary) -> bool:
	for r in cost:
		if res(t, r) < float(cost[r]):
			return false
	return true


func spend(t: int, cost: Dictionary) -> void:
	for r in cost:
		teams[t][r] = res(t, r) - float(cost[r])


func refund(t: int, cost: Dictionary) -> void:
	for r in cost:
		teams[t][r] = res(t, r) + float(cost[r])


func add_res(t: int, r: String, amount: float) -> void:
	if r == "":
		return
	teams[t][r] = res(t, r) + amount
	stats[t]["gathered"] += amount
	if amount > 0.0:
		gathered_res[t][r] = float(gathered_res[t].get(r, 0.0)) + amount


func epoch(t: int) -> int:
	if teams.is_empty():
		return 0
	if t >= teams.size():
		t = GameData.PLAYER   # equipo neutral (Santuario): la época del jugador
	return int(teams[t]["epoch"])


func pop(t: int) -> int:
	return pop_count[t]


func pop_cap(t: int) -> int:
	return cap_cache[t]


func _ai_bonus(t: int) -> float:
	return float(GameData.AI_ECO_BONUS[difficulty]) if t == GameData.ENEMY else 1.0


func gather_mult(t: int) -> float:
	return (1.0 + 0.12 * epoch(t)) * _ai_bonus(t)


func build_mult(t: int) -> float:
	return (1.0 + 0.1 * epoch(t)) * _ai_bonus(t)


func train_mult(t: int) -> float:
	return _ai_bonus(t)


func is_advancing(t: int) -> bool:
	return bool(teams[t]["advancing"])


func advance_progress(t: int) -> float:
	return float(teams[t]["advance_timer"]) / GameData.EPOCH_TIME


func can_advance(t: int) -> bool:
	if epoch_locked or epoch(t) >= max_epoch:
		return false
	return epoch(t) < GameData.EPOCHS.size() - 1 and not is_advancing(t)


func advance_cost(t: int) -> Dictionary:
	if epoch(t) >= GameData.EPOCHS.size() - 1:
		return {}
	return GameData.EPOCHS[epoch(t) + 1]["cost"]


func start_advance(t: int) -> String:
	if not can_advance(t):
		return "No puedes avanzar ahora"
	var cost := advance_cost(t)
	if not can_afford(t, cost):
		return "Recursos insuficientes para avanzar de época"
	spend(t, cost)
	teams[t]["advancing"] = true
	teams[t]["advance_timer"] = 0.0
	if t == GameData.PLAYER:
		message.emit("Avanzando a la %s..." % GameData.epoch_name(epoch(t) + 1))
	return ""


# ---------------------------------------------------------------- Construcción

func check_place(t: int, k: String, p: Vector2) -> String:
	var d: Dictionary = GameData.BUILDINGS[k]
	if bool(d.get("campaign", false)) and not (t == GameData.PLAYER and k in buildable_extra):
		return "No se puede construir"
	if k == "arca":
		for ob in buildings:
			if ob.team == t and ob.kind == "arca" and not ob.dead:
				return "Solo puede existir un Arca"
	if int(d["epoch"]) > epoch(t):
		return "Necesitas la %s" % GameData.epoch_name(int(d["epoch"]))
	if not can_afford(t, d["cost"]):
		return "Recursos insuficientes"
	if not can_place(k, p):
		return "No se puede construir ahí"
	if t == GameData.PLAYER and fog != null and not fog.is_explored_at(p):
		return "No puedes construir en una zona sin explorar"
	return ""


func can_place(k: String, p: Vector2) -> bool:
	var r := float(GameData.BUILDINGS[k]["radius"])
	if p.x < r + 20 or p.y < r + 20 or p.x > MAP_SIZE.x - r - 20 or p.y > MAP_SIZE.y - r - 20:
		return false
	for b in buildings:
		var bp: Vector2 = b.position
		var br: float = b.radius
		if p.distance_to(bp) < r + br + 8.0:
			return false
	for res_node in resources:
		var rp: Vector2 = res_node.position
		var rr: float = res_node.radius
		if p.distance_to(rp) < r + rr - 4.0:
			return false
	return true


func place_building(t: int, k: String, p: Vector2) -> Building:
	if check_place(t, k, p) != "":
		return null
	spend(t, GameData.BUILDINGS[k]["cost"])
	return spawn_building(t, k, p, false)


# ---------------------------------------------------------------- Consultas

func clamp_pos(p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, 10.0, MAP_SIZE.x - 10.0), clampf(p.y, 10.0, MAP_SIZE.y - 10.0))


func _rebuild_grid() -> void:
	grid.clear()
	for u in units:
		var key := Vector2i(int(u.position.x / CELL), int(u.position.y / CELL))
		if grid.has(key):
			grid[key].append(u)
		else:
			grid[key] = [u]


func units_near(p: Vector2) -> Array:
	var out: Array = []
	var cx := int(p.x / CELL)
	var cy := int(p.y / CELL)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var k := Vector2i(cx + dx, cy + dy)
			if grid.has(k):
				out.append_array(grid[k])
	return out


## Desvía una dirección para rodear edificios que estén delante.
## skip_pos/skip_r: los árboles a menos de skip_r de skip_pos no se esquivan (el árbol que se tala y sus vecinos).
func avoid_buildings(u, dir: Vector2, ignore, skip_pos: Vector2 = Vector2.ZERO, skip_r: float = 0.0) -> Vector2:
	var upos: Vector2 = u.position
	var urad: float = u.radius
	var out := dir
	for b in buildings:
		if b == ignore:
			continue
		var to_b: Vector2 = b.position - upos
		var br: float = b.radius
		var reach := br + urad + 26.0
		var dist := to_b.length()
		if dist > reach or dist < 0.01:
			continue
		if dir.dot(to_b) <= 0.0:
			continue
		var tangent := Vector2(-to_b.y, to_b.x) / dist
		if tangent.dot(dir) < 0.0:
			tangent = -tangent
		var strength := 1.0 - (dist - br - urad) / 26.0
		out += tangent * clampf(strength, 0.2, 1.5) * 1.6
	# Troncos cercanos (solo celdas vecinas de la rejilla; alcance de anticipación corto)
	var cx := int(upos.x / CELL)
	var cy := int(upos.y / CELL)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var k := Vector2i(cx + dx, cy + dy)
			if not tree_grid.has(k):
				continue
			for t in tree_grid[k]:
				var to_t: Vector2 = t.position - upos
				var treach := TRUNK_R + urad + 14.0
				var td := to_t.length()
				if td > treach or td < 0.01 or dir.dot(to_t) <= 0.0:
					continue
				if skip_r > 0.0 and t.position.distance_to(skip_pos) < skip_r:
					continue
				var tt := Vector2(-to_t.y, to_t.x) / td
				if tt.dot(dir) < 0.0:
					tt = -tt
				var ts := 1.0 - (td - TRUNK_R - urad) / 14.0
				out += tt * clampf(ts, 0.2, 1.5) * 1.2
	return out.normalized()


## Empuja a la unidad fuera de los troncos que solapa (desliza). Devuelve la posición corregida.
func push_out_of_trees(p: Vector2, urad: float, skip_pos: Vector2 = Vector2.ZERO, skip_r: float = 0.0) -> Vector2:
	var md := TRUNK_R + urad
	var cx := int(p.x / CELL)
	var cy := int(p.y / CELL)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var k := Vector2i(cx + dx, cy + dy)
			if not tree_grid.has(k):
				continue
			for t in tree_grid[k]:
				var tp: Vector2 = t.position
				var diff := p - tp
				if diff.length_squared() >= md * md:
					continue
				if skip_r > 0.0 and tp.distance_to(skip_pos) < skip_r:
					continue
				var dd := diff.length()
				if dd < 0.01:
					diff = Vector2.DOWN
					dd = 1.0
				p = tp + diff / dd * md
	return p


## Saca un punto de destino fuera de troncos y edificios (una unidad de radio urad podría quedarse
## para siempre empujada contra ellos sin llegar). Los edificios solo se tocan si el punto cae dentro.
func reachable_point(p: Vector2, urad: float) -> Vector2:
	p = clamp_pos(p)
	for it in 3:
		p = push_out_of_trees(p, urad + 1.0)
		for b in buildings:
			var diff: Vector2 = p - b.position
			var md: float = b.radius + urad + 2.0
			if diff.length_squared() < md * md:
				var dd := diff.length()
				if dd < 0.01:
					diff = Vector2.DOWN
					dd = 1.0
				p = b.position + diff / dd * md
	return clamp_pos(p)


## Posición del tronco con el que la unidad está en contacto y hacia el que apunta dir (INF si ninguno).
func tree_in_contact(p: Vector2, urad: float, dir: Vector2) -> Vector2:
	var md := TRUNK_R + urad + 4.0
	var best := Vector2(INF, INF)
	var bd := INF
	var cx := int(p.x / CELL)
	var cy := int(p.y / CELL)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var k := Vector2i(cx + dx, cy + dy)
			if not tree_grid.has(k):
				continue
			for t in tree_grid[k]:
				var to_t: Vector2 = t.position - p
				var td := to_t.length()
				if td < md and td < bd and to_t.dot(dir) > 0.0:
					bd = td
					best = t.position
	return best


func find_resource(type: String, near: Vector2, max_d: float, t: int = -1):
	var best = null
	var bd := max_d * max_d
	for r in resources:
		if r.dead or r.res_type != type:
			continue
		if r.is_farm and r.team != t:
			continue
		var rp: Vector2 = r.position
		var d := near.distance_squared_to(rp)
		if d < bd:
			bd = d
			best = r
	return best


func nearest_dropoff(t: int, p: Vector2):
	var best = null
	var bd := INF
	for b in buildings:
		if b.team != t or not b.is_dropoff():
			continue
		var bp: Vector2 = b.position
		var d := p.distance_squared_to(bp)
		if d < bd:
			bd = d
			best = b
	return best


func find_construction(t: int, p: Vector2, max_d: float):
	var best = null
	var bd := max_d * max_d
	for b in buildings:
		if b.team != t or b.complete:
			continue
		var bp: Vector2 = b.position
		var d := p.distance_squared_to(bp)
		if d < bd:
			bd = d
			best = b
	return best


## Enemigo más cercano dentro del radio: primero unidades, luego edificios.
func find_enemy_near(t: int, p: Vector2, r: float, units_only: bool = false):
	var best = null
	var bd := INF
	for u in units:
		if u.team == t or u.dead:
			continue
		var up: Vector2 = u.position
		var ur: float = u.radius
		var d := p.distance_to(up) - ur
		if d <= r and d < bd:
			bd = d
			best = u
	if best != null or units_only:
		return best
	for b in buildings:
		if b.team == t or b.dead or b.team == GameData.NEUTRAL:
			continue
		var bp: Vector2 = b.position
		var br: float = b.radius
		var d2 := p.distance_to(bp) - br
		if d2 <= r and d2 < bd:
			bd = d2
			best = b
	return best


## Entidad bajo un punto (para tocar/clic). tol amplía el área de toque.
func pick(p: Vector2, tol: float):
	var best = null
	var bd := INF
	for u in units:
		if not u.visible:
			continue
		var up: Vector2 = u.position + Vector2(0, -12)
		var ur: float = u.radius
		var d := p.distance_to(up)
		if d <= ur + tol and d < bd:
			bd = d
			best = u
	if best != null:
		return best
	for b in buildings:
		if not b.visible:
			continue
		var bp: Vector2 = b.position
		var br: float = b.radius
		var d2 := p.distance_to(bp)
		if d2 <= br + tol * 0.5 and d2 < bd:
			bd = d2
			best = b
	if best != null:
		return best
	return pick_resource(p, tol)


func pick_resource(p: Vector2, tol: float):
	var best = null
	var bd := INF
	for r in resources:
		var rp: Vector2 = r.position
		var rr: float = r.radius
		var d := p.distance_to(rp)
		if d <= rr + tol * 0.5 and d < bd:
			bd = d
			best = r
	return best


func units_in_rect(rect: Rect2, t: int) -> Array:
	var out: Array = []
	for u in units:
		if u.team == t and rect.has_point(u.position):
			out.append(u)
	return out


func team_units(t: int) -> Array:
	var out: Array = []
	for u in units:
		if u.team == t:
			out.append(u)
	return out


func team_buildings(t: int, k: String = "") -> Array:
	var out: Array = []
	for b in buildings:
		if b.team == t and (k == "" or b.kind == k):
			out.append(b)
	return out


func get_tc(t: int):
	for b in buildings:
		if b.team == t and b.kind == "centro" and not b.dead:
			return b
	return null
