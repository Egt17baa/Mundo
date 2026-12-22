class_name World
extends Node2D
## Mundo de juego: mapa, listas de entidades, economía por equipo, épocas y consultas espaciales.

signal message(text: String)
signal game_finished(victory: bool)
signal epoch_changed(team: int, epoch: int)
## Un equipo ha sido eliminado (partida libre y multijugador: se queda sin Centro Urbano).
signal team_eliminated(team: int)
## Campaña: un edificio ha sido destruido / completado.
signal building_destroyed(kind: String, team: int, b)
signal building_completed(b)
## Se emite al crear cualquier entidad (unidad, edificio, recurso, proyectil o marcador).
signal entity_spawned(e)

const MAP_SIZE := Vector2(3840, 3840)
## Distancia (px) de cada Centro Urbano inicial a los dos bordes del mapa más cercanos (partidas de 2 equipos).
const BASE_IN := 840.0
## Mar jugable: anchura media (px) de la franja de agua que rodea la isla de Aldar.
const SEA_W := 300.0
const CELL := 64.0
## Radio del tronco de un árbol para el movimiento (px): las unidades se cuelan entre árboles pero no los atraviesan.
const TRUNK_R := 9.0
## Máscara de agua: celdas de 32 px, 120 x 120 (ver «Agua y guerra naval» en docs/ARQUITECTURA.md).
const WATER_CELL := 32.0
const WATER_N := 120
## Distancia a la que un barco, torre o puerto detecta un submarino enemigo (px).
const DETECT_R := 160.0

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
## Rejilla de los barcos: solo es libre el agua (profunda y vado). Ignora árboles y edificios.
var nav_sea: Pathfinder
## Máscara de agua: 0 tierra, 1 vado, 2 agua profunda (índice cy * WATER_N + cx).
var water := PackedByteArray()
var water_cells := 0
## 1 en las celdas de agua unidas al mar (las lagunas y el foso no): solo ahí se puede construir un Puerto.
var open_sea := PackedByteArray()
## Agua del capítulo (vacío = mapa normal: mar, río con bahías). Se fija antes de `start`. Claves opcionales:
##   sea: px extra que el mar gana a la tierra · river: factor de anchura del río · dry: río somero (todo vado) y sin bahías
##   lakes: [[dx, dy, radio, profundidad 1|2], ...] respecto al centro del mapa; cada laguna se repite en el lado opuesto
##   moat: radio (px) del foso alrededor de la base del jugador, con tres pasos de tierra
var water_layout := {}
## Centros de los islotes del mar (solo en mapas de 2 equipos): norte, este, oeste y sur.
var islets: Array = []
## Distancia (px) de cada celda al agua más cercana, y celdas con agua profunda / tierra en el entorno inmediato.
var shore_d := PackedFloat32Array()
var deep_near := PackedByteArray()
var land_near := PackedByteArray()
var notified := {}
## Campaña: la partida la gestiona el gestor de campaña (la destrucción del CU enemigo no termina sola).
var campaign_mode := false
## Última época (índice) a la que se puede avanzar (campaña); 99 = sin límite.
var max_epoch := 99
## Edificios de campaña construibles por el jugador además de BUILD_ORDER (p. ej. "arca" en el capítulo 10).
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
## Partida libre y multijugador: número de equipos (2 a 4, todos contra todos). La campaña siempre usa 2.
var team_count := 2
## Equipos que lleva la IA (la creación de los nodos `EnemyAI` es cosa de main.gd; aquí solo sirve para el balance).
var ai_teams: Array = []
## Equipos eliminados (sin Centro Urbano). Un equipo eliminado puede seguir mirando la partida (niebla abierta).
var eliminated: Array = [false, false]
## Equipo ganador al terminar la partida (-1 = nadie / la partida sigue).
var winner_team := -1
## Modo observador (pruebas con todo IA): el equipo local no cuenta como humano para terminar la partida.
var watch_mode := false
var _wipe_pending: Array = []
## Multijugador (ver scripts/net/ y docs/ARQUITECTURA.md §8b).
## Modo réplica (invitado): el mundo no ejecuta lógica; solo aplica lo que llega por la red.
var replica := false
## Equipo del jugador de esta máquina (0 en solitario y anfitrión; 1 en el invitado).
var local_team := 0
## Equipos controlados por invitados remotos (solo en el anfitrión de una partida en red).
var remote_teams: Array = []
## Niebla de cada equipo remoto (solo cálculo, sin textura): el anfitrión filtra con ella lo que envía a cada invitado.
var fogs := {}
## Sesión de red (NetSession) cuando hay partida en red; null en solitario.
var net = null
## Entidades por identificador de red (los asigna el mundo del anfitrión; el invitado los recibe).
var by_net_id := {}
var next_net_id := 0


## p_team_count: 2 a 4 equipos (todos contra todos); p_ai_teams: los equipos que lleva la IA.
func start(diff: int, seed_value: int = 0, era: int = 0, lock_era: bool = false, p_team_count: int = 2, p_ai_teams: Array = []) -> void:
	team_count = clampi(p_team_count, 2, GameData.MAX_TEAMS)
	ai_teams = p_ai_teams.duplicate()
	_init_team_arrays()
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
	teams = []
	for i in team_count:
		var t := {"epoch": start_epoch, "advancing": false, "advance_timer": 0.0}
		for r in GameData.RES_TYPES:
			t[r] = float(GameData.START_RES[r]) + float(GameData.ERA_BONUS_RES[r]) * start_epoch
		teams.append(t)
	nav = Pathfinder.new()
	nav.setup(MAP_SIZE, 13.0)
	nav_big = Pathfinder.new()
	nav_big.setup(MAP_SIZE, 19.0)
	nav_sea = Pathfinder.new()
	nav_sea.setup(MAP_SIZE, 16.0)
	_generate_map()
	nav.label_now()
	nav_big.label_now()
	nav_sea.label_now()
	_recompute_caps()
	fog = Fog.new()
	fog.name = "Fog"
	add_child(fog)
	fog.setup(self, local_team)
	started = true


## Invitado: mundo réplica. Genera solo el agua (determinista) y la niebla del equipo local; las entidades
## llegan por la red (ver scripts/net/replica.gd).
func start_replica(era: int, lock_era: bool, p_team_count: int = 2) -> void:
	replica = true
	team_count = clampi(p_team_count, 2, GameData.MAX_TEAMS)
	_init_team_arrays()
	difficulty = 1
	start_epoch = clampi(era, 0, GameData.EPOCHS.size() - 1)
	epoch_locked = lock_era
	objects = Node2D.new()
	objects.name = "Objects"
	add_child(objects)
	fx = Node2D.new()
	fx.name = "FX"
	add_child(fx)
	teams = []
	for i in team_count:
		var t := {"epoch": start_epoch, "advancing": false, "advance_timer": 0.0}
		for r in GameData.RES_TYPES:
			t[r] = float(GameData.START_RES[r]) + float(GameData.ERA_BONUS_RES[r]) * start_epoch
		teams.append(t)
	_generate_water()
	_flood_open_sea()
	fog = Fog.new()
	fog.name = "Fog"
	add_child(fog)
	fog.setup(self, local_team)
	started = true


## Arrays por equipo del tamaño de la partida (tower_mult solo crece: la campaña lo fija antes de `start`).
func _init_team_arrays() -> void:
	var n := team_count
	gathered_res = []
	pop_count = []
	cap_cache = []
	stats = []
	eliminated = []
	warships_built = []
	ships_lost = []
	warships_lost = []
	for i in n:
		gathered_res.append({})
		pop_count.append(0)
		cap_cache.append(0)
		stats.append({"trained": 0, "lost": 0, "kills": 0, "gathered": 0.0})
		eliminated.append(false)
		warships_built.append(0)
		ships_lost.append(0)
		warships_lost.append(0)
	while tower_mult.size() < n:
		tower_mult.append(1.0)


func _process(delta: float) -> void:
	if not started or game_over:
		return
	elapsed += delta
	if replica:
		return   # el invitado solo dibuja: el anfitrión simula
	_rebuild_grid()
	nav.process(delta)
	nav_big.process(delta)
	nav_sea.process(delta)
	if not _wipe_pending.is_empty():
		_wipe_eliminated()
	for t in teams.size():
		var td: Dictionary = teams[t]
		if td["advancing"]:
			td["advance_timer"] = float(td["advance_timer"]) + delta * train_mult(t)
			if float(td["advance_timer"]) >= GameData.EPOCH_TIME:
				td["advancing"] = false
				td["advance_timer"] = 0.0
				td["epoch"] = int(td["epoch"]) + 1
				var ename := GameData.epoch_name(int(td["epoch"]))
				notify_team(t, "¡Has entrado en la %s!" % ename)
				sound_team(t, "fanfare%d" % int(td["epoch"]))
				for o in teams.size():
					if o != t:
						notify_team(o, ("El enemigo ha avanzado a la %s" % ename) if teams.size() == 2 \
							else ("El equipo %s ha avanzado a la %s" % [GameData.team_color_name(t), ename]))
				epoch_changed.emit(t, int(td["epoch"]))
				for tb in team_buildings(t, "arbol_madre"):
					tb.refresh_tree_stats()


# ---------------------------------------------------------------- Generación del mapa

func _generate_map() -> void:
	_generate_water()
	_flood_open_sea()
	nav.set_terrain(self, 1)
	nav_big.set_terrain(self, 1)
	nav_sea.set_terrain(self, 2)
	if team_count > 2:
		_generate_map_ffa()
		return
	var bases := [base_pos(0), base_pos(1)]
	for t in 2:
		_spawn_base(t, bases[t])
	# Oro y piedra en la isla central (antes que los bosques; a la misma distancia de las dos bases)
	var center := MAP_SIZE * 0.5
	_cluster("gold", center + Vector2(-55, -55), 4, 26.0, 500.0)
	_cluster("stone", center + Vector2(55, 55), 4, 26.0, 450.0)
	# Bosques repartidos por el mapa
	var placed := 0
	var tries := 0
	while placed < 16 and tries < 400:
		tries += 1
		var c := Vector2(randf_range(SEA_W + 150, MAP_SIZE.x - SEA_W - 150), randf_range(SEA_W + 150, MAP_SIZE.y - SEA_W - 150))
		if c.distance_to(bases[0]) < 480.0 or c.distance_to(bases[1]) < 480.0:
			continue
		_forest(c, randi_range(10, 24), randf_range(70.0, 150.0))
		placed += 1
	# Zonas intermedias (simétricas)
	for k in 3:
		var p := _land_pick(Rect2(1020, 1820, 600, 1000), 70.0)
		var mirrored := MAP_SIZE - p
		var rt := "gold" if k % 2 == 0 else "stone"
		_cluster(rt, p, 3, 26.0, 400.0)
		_cluster(rt, mirrored, 3, 26.0, 400.0)
	for k in 4:
		var p3 := _land_pick(Rect2(720, 1920, 1100, 1200), 70.0)
		_cluster("food", p3, 5, 45.0, 150.0)
		_cluster("food", MAP_SIZE - p3, 5, 45.0, 150.0)
	_spawn_fish()


## Punto aleatorio del rectángulo con tierra firme alrededor (el simétrico también, por la simetría de la máscara).
func _land_pick(rect: Rect2, clear: float) -> Vector2:
	var p := rect.position
	for i in 40:
		p = Vector2(randf_range(rect.position.x, rect.end.x), randf_range(rect.position.y, rect.end.y))
		if _land_clear(p, clear):
			return p
	return p


## true si el punto y cuatro puntos a distancia r son tierra.
func _land_clear(p: Vector2, r: float) -> bool:
	return water_at(p) == 0 and water_at(p + Vector2(r, 0)) == 0 and water_at(p - Vector2(r, 0)) == 0 \
		and water_at(p + Vector2(0, r)) == 0 and water_at(p - Vector2(0, r)) == 0


## Bancos de peces (300 de comida) en agua profunda, simétricos: en el mar, en cada bahía y en el río.
func _spawn_fish() -> void:
	var base_a := base_pos(0)
	var dir_a := (MAP_SIZE * 0.5 - base_a).normalized()
	# En el mar: frente a cada base (dos costas) y junto a los islotes.
	var spots: Array = [base_a + Vector2(-690, 60), base_a + Vector2(-60, 690), Vector2(150, MAP_SIZE.y * 0.5 + 190),
		Vector2(MAP_SIZE.x * 0.5 - 190, MAP_SIZE.y - 150)]
	for d in [560.0, 760.0, 980.0]:
		spots.append(base_a + dir_a * d)
	for t in [0.2, 0.4]:
		spots.append(river_center(t))
	for p in spots:
		var q: Vector2 = MAP_SIZE - p
		if is_deep(p) and is_deep(q):
			spawn_resource("food", p, 300.0, false, -1, true)
			spawn_resource("food", q, 300.0, false, -1, true)


# ---------------------------------------------------------------- Mapa de 3 y 4 equipos (todos contra todos)
# Bases en un círculo alrededor del centro (equipo 0 al sudoeste, como en el mapa de 2 equipos; los demás siguen en el sentido
# de las agujas del reloj de la pantalla). El río Aldar sale de la isla central en un brazo por cada par de bases vecinas
# (hacia el mar exterior) y una bahía llega desde el centro hasta cada base. Todo es simétrico por giro de orden N.

## Vado en cada brazo del río (distancia al centro, px, y semianchura a cada lado).
const FFA_FORD := 900.0
const FFA_FORD_HALF := 150.0


## Radio (px) del círculo de bases.
func ffa_ring() -> float:
	return 1130.0 if team_count == 3 else 1400.0


func ffa_base_angle(i: int) -> float:
	return 0.75 * PI + float(i) * TAU / float(team_count)


## Posición del Centro Urbano de la base i en el mapa de 3 y 4 equipos.
func ffa_base(i: int) -> Vector2:
	return MAP_SIZE * 0.5 + Vector2.from_angle(ffa_base_angle(i)) * ffa_ring()


## Dirección del brazo del río entre la base k y la k + 1.
func _ffa_arm_dir(k: int) -> Vector2:
	return Vector2.from_angle(ffa_base_angle(k) + PI / float(team_count))


## Meandros del eje del brazo (px, perpendicular) a la distancia sd del centro. Vale 0 en el centro.
func _arm_off(sd: float) -> float:
	return 80.0 * sin(sd / 1700.0 * TAU * 0.75) + 30.0 * sin(sd / 1700.0 * TAU * 1.5)


## Semianchura (px) del brazo a la distancia sd del centro: se ensancha en la isla.
func _arm_half(sd: float) -> float:
	return 140.0 + 20.0 * cos(sd * 0.0045) + 130.0 * smoothstep(420.0, 0.0, sd)


## Punto p girado k sectores alrededor del centro del mapa.
func _ffa_rot(p: Vector2, k: int) -> Vector2:
	var c := MAP_SIZE * 0.5
	return c + (p - c).rotated(float(k) * TAU / float(team_count))


## Metros de mar (px) en el punto p: negativo en tierra, 0 en la costa. La costa ondula con armónicos pares (2 equipos)
## o múltiplos de N, así que el mapa sigue siendo simétrico y la réplica de red calcula exactamente la misma.
func _sea_depth(p: Vector2) -> float:
	var rel := p - MAP_SIZE * 0.5
	var ang := rel.angle()
	var extra := float(water_layout.get("sea", 0.0))
	if team_count > 2:
		var k := float(team_count)
		return rel.length() + 24.0 * sin(k * 2.0 * ang + 0.8) + 14.0 * sin(k * 4.0 * ang + 2.1) - (MAP_SIZE.x * 0.5 - 190.0 - extra)
	# Rectángulo redondeado
	var r := 560.0
	var h := MAP_SIZE.x * 0.5 - SEA_W - extra - r
	var q := Vector2(absf(rel.x) - h, absf(rel.y) - h)
	var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - r
	d += 24.0 * sin(6.0 * ang + 1.0) + 16.0 * sin(10.0 * ang + 2.3) + 9.0 * sin(18.0 * ang)
	# Ensenadas en el centro de cada costa: ahí están los islotes.
	for i in islets:
		d = maxf(d, 330.0 - p.distance_to(i))
	return d


## Agua del mar en p, sobre la que ya había (w).
func _sea_at(p: Vector2, w: int) -> int:
	# Descarte rápido de las celdas claramente interiores (la ondulación de la costa no pasa de 50 px).
	var rel := p - MAP_SIZE * 0.5
	var half := MAP_SIZE.x * 0.5
	var extra := float(water_layout.get("sea", 0.0))
	if team_count > 2:
		if rel.length() < half - 240.0 - extra:
			return w
	else:
		var m := maxf(absf(rel.x), absf(rel.y))
		if m < half - 860.0 - extra or (m < half - 540.0 and absf(rel.x) + absf(rel.y) < half * 2.0 - 1080.0 - extra * 2.0):
			return w
	var d := _sea_depth(p)
	if d <= 0.0:
		return w
	for i in islets:
		var di := p.distance_to(i) + 9.0 * sin(4.0 * (p - i).angle())
		if di < 70.0:
			return 0
		if di < 105.0:
			return 1
	return maxi(w, 2 if d > 42.0 else 1)


## ¿Está p en un islote del mar (o en su orilla)? Las tropas de tierra no pueden llegar.
func on_islet(p: Vector2) -> bool:
	for i in islets:
		if p.distance_squared_to(i) < 115.0 * 115.0:
			return true
	return false


## Orilla de la isla principal más cercana a un islote (o p, si ya está en la isla principal).
func mainland_near(p: Vector2) -> Vector2:
	var out := (MAP_SIZE * 0.5 - p).normalized() * 16.0
	for i in 80:
		if not on_islet(p) and water_at(p) == 0:
			return p
		p += out
	return p


func _place_islets() -> void:
	islets = []
	if team_count == 2 and not bool(water_layout.get("no_sea", false)):
		var c := MAP_SIZE * 0.5
		islets = [Vector2(c.x, 200.0), Vector2(MAP_SIZE.x - 200.0, c.y), Vector2(200.0, c.y), Vector2(c.x, MAP_SIZE.y - 200.0)]


## Lagunas y foso del capítulo en p, sobre el agua que ya había (w).
func _inner_water_at(p: Vector2, w: int) -> int:
	var c := MAP_SIZE * 0.5
	for l in water_layout.get("lakes", []):
		var o := Vector2(float(l[0]), float(l[1]))
		for s in [1.0, -1.0]:
			var v: Vector2 = (p - c) * s - o
			if v.length_squared() > 1.3 * float(l[2]) * float(l[2]):
				continue
			var d := v.length() + 0.12 * float(l[2]) * sin(3.0 * v.angle() + o.x)
			if d < float(l[2]):
				w = maxi(w, int(l[3]) if d < float(l[2]) - 36.0 else 1)
	if _moat_at(p):
		w = 2
	return w


## ¿Está p en el foso del capítulo (fuera de sus pasos de tierra)?
func _moat_at(p: Vector2) -> bool:
	var moat := float(water_layout.get("moat", 0.0))
	if moat <= 0.0:
		return false
	var b := base_pos(0)
	var rel := p - b
	if absf(rel.length() - moat) >= 40.0:
		return false
	var dir := (MAP_SIZE * 0.5 - b).angle()
	for a in MOAT_PASSES:
		var u := Vector2.from_angle(dir + float(a))
		if rel.dot(u) > 0.0 and absf(rel.dot(Vector2(-u.y, u.x))) < 62.0:
			return false
	return true


## Ángulos (rad, desde la dirección al centro del mapa) de los pasos de tierra del foso.
const MOAT_PASSES := [0.0, 1.95, -1.95]


## Centro Urbano inicial del equipo t en el mapa de 2 equipos (0 al sudoeste, 1 al nordeste).
static func base_pos(t: int) -> Vector2:
	return Vector2(BASE_IN, MAP_SIZE.y - BASE_IN) if t == 0 else Vector2(MAP_SIZE.x - BASE_IN, BASE_IN)


func _generate_water_ffa() -> void:
	var n := WATER_N
	water.resize(n * n)
	water.fill(0)
	var center := MAP_SIZE * 0.5
	var tips: Array = []
	var arms: Array = []
	for i in team_count:
		var b := ffa_base(i)
		tips.append(b + (center - b).normalized() * 540.0)
		arms.append(_ffa_arm_dir(i))
	for cy in n:
		for cx in n:
			var p := Vector2((float(cx) + 0.5) * WATER_CELL, (float(cy) + 0.5) * WATER_CELL)
			var rel := p - center
			var dc := rel.length()
			var w := 0
			for u in arms:
				var sd: float = rel.dot(u)
				if sd < -40.0:
					continue
				var perp: float = rel.dot(Vector2(-u.y, u.x))
				var dd := absf(perp - _arm_off(sd))
				var half := _arm_half(sd)
				if dd < half:
					var ww := 2 if dd < half - 45.0 else 1
					# Vado a un tercio del recorrido de cada brazo
					if ww == 2 and absf(sd - FFA_FORD) < FFA_FORD_HALF:
						ww = 1
					w = maxi(w, ww)
			if w == 0:
				# Bahías: desde el centro hacia cada base
				for tip in tips:
					var q := Geometry2D.get_closest_point_to_segment(p, center, tip)
					var bd := p.distance_to(q)
					if bd < 105.0:
						w = maxi(w, 2 if bd < 70.0 else 1)
			# Isla central rodeada de vado
			if dc < 130.0:
				w = 0
			elif dc < 260.0 and w == 2:
				w = 1
			water[cy * n + cx] = _sea_at(p, w)
	_build_water_derived()
	Coords.set_water(water, WATER_CELL, n)


## Punto del sector de la base 0 (radio r0..r1 desde el centro, ±ang_span rad respecto a la base) cuyas N copias giradas
## caen en tierra firme con `clear` px de margen y que está a más de min_base px de la base 0.
func _ffa_pick(r0: float, r1: float, ang_span: float, clear: float, min_base: float) -> Vector2:
	var center := MAP_SIZE * 0.5
	var a0 := ffa_base_angle(0)
	var p := center + Vector2.from_angle(a0) * (r0 + r1) * 0.5
	for i in 80:
		var q := center + Vector2.from_angle(a0 + randf_range(-ang_span, ang_span)) * randf_range(r0, r1)
		if q.distance_to(ffa_base(0)) < min_base:
			continue
		var ok := true
		for k in team_count:
			if not _land_clear(_ffa_rot(q, k), clear):
				ok = false
				break
		if ok:
			return q
		p = q
	return p


## Reparte la misma disposición (misma semilla y giro de los desplazamientos) en los N sectores.
func _ffa_spread(kind: String, p0: Vector2, n: int, spread: float, amount: float) -> void:
	var sd := randi()
	for k in team_count:
		seed(sd)
		_gen_rot = float(k) * TAU / float(team_count)
		if kind == "forest":
			_forest(_ffa_rot(p0, k), n, spread)
		else:
			_cluster(kind, _ffa_rot(p0, k), n, spread, amount)
	_gen_rot = 0.0


func _generate_map_ffa() -> void:
	var center := MAP_SIZE * 0.5
	var sector := PI / float(team_count)
	# Bases: la misma disposición de recursos en cada una (mismas semillas, desplazamientos girados)
	var base_seed := randi()
	for i in team_count:
		seed(base_seed)
		_gen_rot = float(i) * TAU / float(team_count)
		_spawn_base(i, ffa_base(i))
	_gen_rot = 0.0
	seed(base_seed + 7919)
	# Oro y piedra en la isla central
	_cluster("gold", center + Vector2(-55, -55), 4, 26.0, 500.0)
	_cluster("stone", center + Vector2(55, 55), 4, 26.0, 450.0)
	# Bosques entre las bases (los de la base 0, girados a cada sector)
	var per_sector := 5 if team_count == 3 else 4
	for k in per_sector:
		var f0 := _ffa_pick(450.0, 1500.0, sector * 0.85, 90.0, 520.0)
		_ffa_spread("forest", f0, randi_range(10, 24), randf_range(70.0, 150.0), 0.0)
	# Zonas intermedias simétricas
	for k in 3:
		var p := _ffa_pick(520.0, 950.0, sector * 0.6, 70.0, 480.0)
		_ffa_spread("gold" if k % 2 == 0 else "stone", p, 3, 26.0, 400.0)
	for k in 4:
		var p3 := _ffa_pick(650.0, 1300.0, sector * 0.8, 70.0, 420.0)
		_ffa_spread("food", p3, 5, 45.0, 150.0)
	_spawn_fish_ffa()


## Bancos de peces simétricos: uno en el mar y tres en la bahía de cada base, y dos en cada brazo del río.
func _spawn_fish_ffa() -> void:
	var center := MAP_SIZE * 0.5
	var base0 := ffa_base(0)
	var dir0 := (center - base0).normalized()
	var spots: Array = [center - dir0 * 1830.0]
	for d in [560.0, 760.0, 980.0]:
		spots.append(base0 + dir0 * d)
	var u := _ffa_arm_dir(0)
	for sd in [480.0, 1250.0]:
		spots.append(center + u * sd + Vector2(-u.y, u.x) * _arm_off(sd))
	for p in spots:
		var ok := true
		for k in team_count:
			if not is_deep(_ffa_rot(p, k)):
				ok = false
				break
		if ok:
			for k in team_count:
				spawn_resource("food", _ffa_rot(p, k), 300.0, false, -1, true)


# ---------------------------------------------------------------- Agua

## Desplazamiento (px) del eje del río respecto a la diagonal, en función de s = t - 0,5 (impar en s: simetría central).
func _river_off(s: float) -> float:
	return 105.0 * sin(s * TAU * 1.5) + 45.0 * sin(s * TAU * 3.0)


## Semianchura del río (px), par en s. Se ensancha en el centro, alrededor de la isla.
func _river_half(s: float) -> float:
	return 150.0 + 25.0 * cos(s * TAU * 2.0) + 140.0 * smoothstep(0.08, 0.0, absf(s))


## Punto del eje del río; t = 0 es la esquina noroeste y t = 1 la sudeste.
func river_center(t: float) -> Vector2:
	if team_count > 2:
		# 3 y 4 equipos: un punto del eje del brazo del río entre la base 0 y la 1 (t = 0 junto a la isla, t = 1 en el borde).
		var sd := lerpf(300.0, 1700.0, t)
		var u := _ffa_arm_dir(0)
		return clamp_pos(MAP_SIZE * 0.5 + u * sd + Vector2(-u.y, u.x) * _arm_off(sd))
	var v := _river_off(t - 0.5)
	return Vector2(MAP_SIZE.x * t + v * 0.70710678, MAP_SIZE.y * t - v * 0.70710678)


## Genera la máscara de agua: el mar que rodea la isla (con islotes), el río Aldar en diagonal con meandros, una isla central rodeada de vado,
## dos vados que cruzan el río y una bahía por base. Simétrica respecto al centro del mapa.
func _generate_water() -> void:
	_place_islets()
	if team_count > 2:
		_generate_water_ffa()
		return
	var n := WATER_N
	water.resize(n * n)
	water.fill(0)
	var center := MAP_SIZE * 0.5
	var base_a := base_pos(0)
	var dry := bool(water_layout.get("dry", false))
	var river_k := float(water_layout.get("river", 1.0))
	var tip_a := base_a + (center - base_a).normalized() * 540.0
	var tip_b := MAP_SIZE - tip_a
	var inv_sum := 1.0 / (MAP_SIZE.x + MAP_SIZE.y)
	for cy in n:
		for cx in n:
			var p := Vector2((float(cx) + 0.5) * WATER_CELL, (float(cy) + 0.5) * WATER_CELL)
			var s := (p.x + p.y) * inv_sum - 0.5
			var v := (p.x - p.y) * 0.70710678
			var dd := absf(v - _river_off(s))
			var half := _river_half(s) * river_k
			var w := 0
			if dd < half:
				w = 2 if dd < half - 45.0 else 1
				# Vados: el agua profunda se hace somera a un tercio y a dos tercios del recorrido
				# y alrededor de la isla central (todo el ensanchamiento es vado).
				if w == 2 and (dry or absf(s + 1.0 / 6.0) < 0.035 or absf(s - 1.0 / 6.0) < 0.035 or absf(s) < 0.052):
					w = 1
			elif not dry:
				# Bahías: desde el río hacia cada base (dentro del río manda el río)
				for tip in [tip_a, tip_b]:
					var q := Geometry2D.get_closest_point_to_segment(p, center, tip)
					var bd := p.distance_to(q)
					if bd < 105.0:
						w = maxi(w, 2 if bd < 70.0 else 1)
			# Isla central rodeada de vado
			var dc := p.distance_to(center)
			if dc < 130.0:
				w = 0
			elif dc < 175.0 and w == 2:
				w = 1
			if dc >= 175.0:
				w = _sea_at(p, _inner_water_at(p, w))
			water[cy * n + cx] = w
	_build_water_derived()
	Coords.set_water(water, WATER_CELL, n)


func _build_water_derived() -> void:
	var n := WATER_N
	water_cells = 0
	deep_near.resize(n * n)
	land_near.resize(n * n)
	shore_d.resize(n * n)
	for cy in n:
		for cx in n:
			var i := cy * n + cx
			if water[i] > 0:
				water_cells += 1
			var dn := 0
			var ln := 0
			for dy in range(maxi(0, cy - 1), mini(n - 1, cy + 1) + 1):
				for dx in range(maxi(0, cx - 1), mini(n - 1, cx + 1) + 1):
					var v := water[dy * n + dx]
					if v == 2:
						dn = 1
					elif v == 0:
						ln = 1
			deep_near[i] = dn
			land_near[i] = ln
			shore_d[i] = 0.0 if water[i] > 0 else 1.0e6
	# Transformada de distancia (chaflán): px hasta el centro de la celda de agua más cercana
	var c2 := WATER_CELL * 1.41421
	for cy in n:
		for cx in n:
			var i := cy * n + cx
			var best := shore_d[i]
			if cx > 0:
				best = minf(best, shore_d[i - 1] + WATER_CELL)
			if cy > 0:
				best = minf(best, shore_d[i - n] + WATER_CELL)
				if cx > 0:
					best = minf(best, shore_d[i - n - 1] + c2)
				if cx < n - 1:
					best = minf(best, shore_d[i - n + 1] + c2)
			shore_d[i] = best
	for cy in range(n - 1, -1, -1):
		for cx in range(n - 1, -1, -1):
			var i := cy * n + cx
			var best := shore_d[i]
			if cx < n - 1:
				best = minf(best, shore_d[i + 1] + WATER_CELL)
			if cy < n - 1:
				best = minf(best, shore_d[i + n] + WATER_CELL)
				if cx < n - 1:
					best = minf(best, shore_d[i + n + 1] + c2)
				if cx > 0:
					best = minf(best, shore_d[i + n - 1] + c2)
			shore_d[i] = best


func has_water() -> bool:
	return water_cells > 0


## 0 tierra, 1 vado (agua somera) o 2 agua profunda en un punto. O(1).
func water_at(p: Vector2) -> int:
	if water.is_empty():
		return 0
	var cx := clampi(int(p.x / WATER_CELL), 0, WATER_N - 1)
	var cy := clampi(int(p.y / WATER_CELL), 0, WATER_N - 1)
	return water[cy * WATER_N + cx]


func is_land(p: Vector2) -> bool:
	return water_at(p) == 0


func is_deep(p: Vector2) -> bool:
	return water_at(p) == 2


## Distancia aproximada (px) de un punto de tierra al agua más cercana (0 en el agua). O(1).
func land_to_water(p: Vector2) -> float:
	if shore_d.is_empty():
		return 1.0e6
	var cx := clampi(int(p.x / WATER_CELL), 0, WATER_N - 1)
	var cy := clampi(int(p.y / WATER_CELL), 0, WATER_N - 1)
	return maxf(0.0, shore_d[cy * WATER_N + cx] - WATER_CELL * 0.5)


## Centro de la celda de tierra más cercana (p si ya es tierra).
func nearest_land(p: Vector2) -> Vector2:
	return _nearest_cell(p, 0)


## Centro de la celda de agua más cercana (p si ya es agua). deep: solo agua profunda.
func nearest_water(p: Vector2, deep: bool = false) -> Vector2:
	return _nearest_cell(p, 2 if deep else 1)


## want: 0 tierra, 1 cualquier agua, 2 agua profunda.
func _nearest_cell(p: Vector2, want: int) -> Vector2:
	if water.is_empty():
		return p
	var n := WATER_N
	var cx := clampi(int(p.x / WATER_CELL), 0, n - 1)
	var cy := clampi(int(p.y / WATER_CELL), 0, n - 1)
	# Las lagunas y el foso no valen para barcos: solo agua unida al mar.
	var sea := want > 0 and not open_sea.is_empty()
	if _cell_is(water[cy * n + cx], want) and (not sea or open_sea[cy * n + cx] == 1):
		return p
	var best := p
	var bd := INF
	var found_ring := -1
	for ring in range(1, n):
		if found_ring >= 0 and ring > found_ring + 1:
			break
		for dy in range(-ring, ring + 1):
			var edge := absi(dy) == ring
			var step := 1 if edge else 2 * ring
			var dx := -ring
			while dx <= ring:
				var x := cx + dx
				var y := cy + dy
				if x >= 0 and y >= 0 and x < n and y < n and _cell_is(water[y * n + x], want) and (not sea or open_sea[y * n + x] == 1):
					var c := Vector2((float(x) + 0.5) * WATER_CELL, (float(y) + 0.5) * WATER_CELL)
					var d := c.distance_squared_to(p)
					if d < bd:
						bd = d
						best = c
						if found_ring < 0:
							found_ring = ring
				dx += step
	return best


func _cell_is(v: int, want: int) -> bool:
	if want == 0:
		return v == 0
	if want == 1:
		return v > 0
	return v == 2


## Alguna celda de agua del círculo (p, r).
func _water_in_circle(p: Vector2, r: float) -> bool:
	var x0 := clampi(int((p.x - r) / WATER_CELL), 0, WATER_N - 1)
	var x1 := clampi(int((p.x + r) / WATER_CELL), 0, WATER_N - 1)
	var y0 := clampi(int((p.y - r) / WATER_CELL), 0, WATER_N - 1)
	var y1 := clampi(int((p.y + r) / WATER_CELL), 0, WATER_N - 1)
	var half := WATER_CELL * 0.5
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			if water[cy * WATER_N + cx] == 0:
				continue
			var dx := maxf(absf((float(cx) + 0.5) * WATER_CELL - p.x) - half, 0.0)
			var dy := maxf(absf((float(cy) + 0.5) * WATER_CELL - p.y) - half, 0.0)
			if dx * dx + dy * dy < r * r:
				return true
	return false


## Hay una celda de agua profunda con el centro a menos de rad (+ media celda) de p.
func _deep_within(p: Vector2, rad: float) -> bool:
	var lim := rad + WATER_CELL * 0.5
	var x0 := clampi(int((p.x - lim) / WATER_CELL), 0, WATER_N - 1)
	var x1 := clampi(int((p.x + lim) / WATER_CELL), 0, WATER_N - 1)
	var y0 := clampi(int((p.y - lim) / WATER_CELL), 0, WATER_N - 1)
	var y1 := clampi(int((p.y + lim) / WATER_CELL), 0, WATER_N - 1)
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			if water[cy * WATER_N + cx] != 2 or (not open_sea.is_empty() and open_sea[cy * WATER_N + cx] == 0):
				continue
			var c := Vector2((float(cx) + 0.5) * WATER_CELL, (float(cy) + 0.5) * WATER_CELL)
			if c.distance_to(p) <= lim:
				return true
	return false


## Marca el agua unida al mar, partiendo de la esquina del mapa (siempre es mar).
func _flood_open_sea() -> void:
	var n := WATER_N
	open_sea.resize(n * n)
	open_sea.fill(0)
	if water.is_empty() or water[0] == 0:
		return
	var stack := PackedInt32Array([0])
	open_sea[0] = 1
	while not stack.is_empty():
		var c := stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		var x := c % n
		for k in [c - 1 if x > 0 else -1, c + 1 if x < n - 1 else -1, c - n, c + n]:
			if k >= 0 and k < n * n and water[k] != 0 and open_sea[k] == 0 \
					and not _moat_at(Vector2(float(k % n) + 0.5, float(k / n) + 0.5) * WATER_CELL):
				open_sea[k] = 1
				stack.append(k)


## Punto de la orilla más cercano a near donde se puede construir un Puerto (Vector2.INF si no hay).
## No mira la niebla: check_place lo exige al colocarlo de verdad (t se reserva para reglas por equipo).
func find_dock_spot(_t: int, near: Vector2) -> Vector2:
	if not has_water():
		return Vector2.INF
	for ring in 42:
		var rr := float(ring) * 24.0
		var steps := 1 if ring == 0 else maxi(8, int(TAU * rr / 24.0))
		for a in steps:
			var p := clamp_pos(near + Vector2.from_angle(float(a) * TAU / float(steps)) * rr)
			if water_at(p) != 0 or not _deep_within(p, float(GameData.BUILDINGS["puerto"]["radius"]) + 24.0):
				continue
			if can_place("puerto", p):
				return p
	return Vector2.INF


## ¿Está el submarino u detectado por el equipo by_team? Solo lo ven los barcos, torres y puertos
## completos de ese equipo a DETECT_R px o menos. El resto de unidades siempre se detectan.
func is_detected(u, by_team: int) -> bool:
	if u.kind != "submarino" or u.team == by_team:
		return true
	var up: Vector2 = u.position
	var r2 := DETECT_R * DETECT_R
	for o in units:
		if o.team == by_team and o.is_ship and not o.dead and o.position.distance_squared_to(up) <= r2:
			return true
	for b in buildings:
		if b.team == by_team and b.complete and not b.dead and (b.kind == "torre" or b.kind == "puerto") \
				and b.position.distance_to(up) - b.radius <= DETECT_R:
			return true
	return false


## Reglas de medio y sigilo (no mira distancias): ¿puede att (Unit o Building) atacar a e?
## - Las unidades cuerpo a cuerpo de tierra no atacan barcos; las de distancia, torres y Centros sí (si llegan).
## - El submarino solo ataca barcos y solo lo atacan barcos (y si está detectado).
## - Los religiosos no convierten barcos. Los pesqueros no atacan.
func can_attack(att, e) -> bool:
	var ship_att: bool = att is Unit and att.is_ship
	var ship_e: bool = e is Unit and e.is_ship
	if att is Unit:
		if att.cls == "fishing" or att.kind == "carguero":
			return false
		if att.kind == "submarino" and not ship_e:
			return false
		if ship_e and att.is_religious():
			return false
	# Aviación: la alcanzan otras aeronaves, torres, barcos e infantería con armas de alcance. Ni el asedio, ni los
	# carros, ni el cuerpo a cuerpo, ni los religiosos. Los bombarderos solo atacan lo que está en tierra o en el mar.
	if e is Unit and e.is_air:
		if not att is Unit:
			return true
		if att.is_air:
			return not bool(att.def.get("ground_only", false))
		return att.kind != "submarino" and att.cls in ["ranged", "spear", "naval"] and att.attack_range > 40.0
	if ship_e:
		if e.kind == "submarino":
			return ship_att and is_detected(e, att.team)
		if not ship_att and att is Unit and att.attack_range <= 40.0:
			return false
	return true


# El mapa generado (o el de la campaña) puede pedir una posición en el otro medio: la unidad nace en el suyo.
func _own_medium_pos(u: Unit, p: Vector2) -> Vector2:
	if not has_water() or u.is_air:
		return p
	var w := water_at(p)
	if u.is_ship:
		return nearest_water(p) if w == 0 else p
	return nearest_land(p) if w == 2 else p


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


## Si el centro de un grupo de recursos cae en el agua (el río o una bahía), lo desplaza a la tierra firme
## más cercana con sitio para el grupo, para que ninguna base se quede sin piedra, oro, comida o madera.
func _land_center(c: Vector2, spread: float) -> Vector2:
	if _land_clear(c, spread + 20.0):
		return c
	for ring in range(1, 13):
		var rr := float(ring) * 40.0
		for k in 16:
			var p := clamp_pos(c + Vector2.from_angle(float(k) * TAU / 16.0) * rr)
			if _land_clear(p, spread + 20.0):
				return p
	return c


## Giro (rad) que se aplica a los desplazamientos aleatorios al repartir recursos en el mapa de 3 y 4 equipos:
## con la misma semilla y este giro, cada base recibe la disposición de la base 0 girada.
var _gen_rot := 0.0


func _cluster(type: String, center: Vector2, n: int, spread: float, amount: float) -> void:
	if type != "fish":
		center = _land_center(center, spread)
	for i in n:
		for attempt in 6:
			var p := clamp_pos(center + Vector2(randf_range(-spread, spread), randf_range(-spread, spread)).rotated(_gen_rot))
			if _free_spot(p, 26.0):
				spawn_resource(type, p, amount)
				break


func _forest(center: Vector2, n: int, spread: float) -> void:
	center = _land_center(center, spread * 0.6)
	for i in n:
		for attempt in 6:
			var p := clamp_pos(center + Vector2.from_angle(randf() * TAU + _gen_rot) * sqrt(randf()) * spread)
			if _free_spot(p, 20.0):
				spawn_resource("wood", p, 100.0)
				break


func _free_spot(p: Vector2, r: float) -> bool:
	if p.x < 40 or p.y < 40 or p.x > MAP_SIZE.x - 40 or p.y > MAP_SIZE.y - 40:
		return false
	if not _land_clear(p, 14.0):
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
	u.position = _own_medium_pos(u, clamp_pos(p))
	if fog != null and t != local_team:
		u.visible = fog.is_visible_at(u.position)
	_register(u)
	objects.add_child(u)
	units.append(u)
	pop_count[t] += 1
	stats[t]["trained"] += 1
	if u.cls == "naval":
		warships_built[t] += 1
	entity_spawned.emit(u)
	return u


func spawn_building(t: int, k: String, p: Vector2, built: bool) -> Building:
	var b := Building.new()
	b.setup(self, t, k, built)
	b.position = p
	if fog != null and t != local_team:
		b.visible = fog.is_explored_at(p)
	_register(b)
	objects.add_child(b)
	buildings.append(b)
	nav.add_building(p, b.radius)
	nav_big.add_building(p, b.radius)
	entity_spawned.emit(b)
	return b


func spawn_resource(type: String, p: Vector2, amount: float, farm: bool = false, owner_team: int = -1, fish: bool = false) -> ResourceNode:
	var r := ResourceNode.new()
	r.setup(self, type, amount, farm, owner_team)
	if fish:
		r.is_fish = true
		r.radius = 14.0
	r.position = p
	_register(r)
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


# ---------------------------------------------------------------- Red (identificadores y avisos por equipo)

## Asigna a la entidad un net_id libre (1..65535, cíclico: los snapshots usan 16 bits).
func _register(e) -> void:
	if replica:
		return
	for i in 65535:
		next_net_id = next_net_id % 65535 + 1
		if not by_net_id.has(next_net_id) and not (net != null and net.is_remembered(next_net_id)):
			break
	e.net_id = next_net_id
	by_net_id[next_net_id] = e


## La entidad deja el mundo (muerte, agotamiento, granja terminada): libera el identificador y avisa a la red.
## Retira una unidad del mapa sin contarla como baja (el carguero que llega a puerto).
func withdraw_unit(u) -> void:
	if u.dead:
		return
	u.dead = true
	u.withdrawn = true
	units.erase(u)
	pop_count[u.team] -= 1
	_unregister(u, true)
	u.queue_free()


func _unregister(e, silent: bool = false) -> void:
	if e.net_id == 0 or replica:
		return
	by_net_id.erase(e.net_id)
	if net != null:
		net.on_despawn(e.net_id, silent)


## Entidad viva por net_id (null si no existe o ha muerto).
func entity_by_id(id: int):
	var e = by_net_id.get(id)
	if e != null and is_instance_valid(e) and not e.dead:
		return e
	return null


## ¿Equipo controlado por una persona (en esta máquina o en la red)?
func is_human(t: int) -> bool:
	return t == local_team or t in remote_teams


## Mensaje para la persona que lleva el equipo t (local o remota).
func notify_team(t: int, text: String) -> void:
	if t == local_team:
		message.emit(text)
	elif t in remote_teams and net != null:
		net.send_message(t, text, Vector2.INF, false)


## Sonido global para la persona que lleva el equipo t.
func sound_team(t: int, sound_name: String) -> void:
	if t == local_team:
		sound(sound_name)
	elif t in remote_teams and net != null:
		net.queue_sound(sound_name, Vector2.INF, t)


# ---------------------------------------------------------------- Eventos

## Barcos hundidos por equipo (el índice es el dueño del barco perdido): todos y solo de guerra.
var warships_built := [0, 0]
var ships_lost := [0, 0]
var warships_lost := [0, 0]


func on_entity_died(e) -> void:
	spawn_marker(e.position, Color(1, 0.5, 0.2), e.radius + 10.0, 0.6)
	sound_at("collapse" if e is Building else "death", e.position)
	var t: int = e.team
	_unregister(e)
	if t < stats.size():
		stats[t]["lost"] += 1
	# Quien lo mató (último atacante); sin atacante conocido, en la partida de 2 equipos, el rival.
	var kt: int = e.killer_team
	if kt == -1 and teams.size() == 2 and t < 2:
		kt = 1 - t
	if kt >= 0 and kt != t and kt < stats.size():
		stats[kt]["kills"] += 1
	if e is Unit:
		units.erase(e)
		pop_count[t] -= 1
		if e.is_ship:
			ships_lost[t] += 1
			if e.cls == "naval":
				warships_lost[t] += 1
	elif e is Building:
		buildings.erase(e)
		nav.remove_building(e.position, e.radius)
		nav_big.remove_building(e.position, e.radius)
		_recompute_caps()
		building_destroyed.emit(e.kind, t, e)
		if e.kind == "centro" and get_tc(t) == null and not game_over:
			if campaign_mode:
				# En campaña solo la caída del CU del jugador termina la partida: el enemigo lo gestionan los objetivos.
				if t == GameData.PLAYER:
					game_over = true
					winner_team = -1
					game_finished.emit(t != local_team)
			else:
				_eliminate(t)


## Equipos que siguen en juego (no eliminados).
func alive_teams() -> Array:
	var out: Array = []
	for t in teams.size():
		if not bool(eliminated[t]):
			out.append(t)
	return out


func is_eliminated(t: int) -> bool:
	return t >= 0 and t < eliminated.size() and bool(eliminated[t])


## Partida libre y multijugador: el equipo t se ha quedado sin Centro Urbano. Gana el último en pie. En solitario, si cae
## el jugador la partida termina en derrota; en red (o en modo observador) sigue mientras queden dos equipos, y el
## eliminado puede seguir mirando o salir. Con 2 equipos equivale a la regla de siempre (cae un CU, la partida termina).
func _eliminate(t: int) -> void:
	if t < 0 or t >= teams.size() or bool(eliminated[t]) or game_over or replica:
		return
	eliminated[t] = true
	for r in GameData.RES_TYPES:
		teams[t][r] = 0.0   # un equipo eliminado ya no tiene recursos con los que actuar
	var alive := alive_teams()
	var finish := alive.size() <= 1
	var winner: int = alive[0] if alive.size() == 1 else -1
	if not finish and not watch_mode:
		if net == null:
			finish = t == local_team
		else:
			var human_left := false
			for a in alive:
				if is_human(a):
					human_left = true
			finish = not human_left
		if finish:
			winner = -1
	if finish:
		winner_team = winner
		game_over = true
		_wipe_pending.clear()
		team_eliminated.emit(t)
		if net != null:
			net.send_game_end(winner)
		game_finished.emit(winner == local_team and winner >= 0)
		return
	# La partida sigue: se avisa a todos, el eliminado queda como espectador y se retiran sus restos.
	var cname := GameData.team_color_name(t)
	for h in _human_teams():
		if h == t:
			notify_team(h, "¡Tu equipo ha sido eliminado! Puedes seguir mirando la partida o salir")
		else:
			notify_team(h, "El equipo %s ha sido eliminado" % cname)
		sound_team(h, "alert" if h == t else "defeat")
	set_spectator(t)
	if net != null:
		net.send_eliminated(t)
	_wipe_pending.append(t)
	team_eliminated.emit(t)


## Equipos llevados por una persona (local y remotos).
func _human_teams() -> Array:
	var out: Array = [local_team]
	for t in remote_teams:
		if not (t in out):
			out.append(t)
	return out


## Réplica: el anfitrión avisa de que el equipo t ha sido eliminado.
func mark_eliminated(t: int) -> void:
	if t < 0 or t >= teams.size() or bool(eliminated[t]):
		return
	eliminated[t] = true
	set_spectator(t)
	team_eliminated.emit(t)


## El equipo eliminado ve solo lo que ya tenía explorado (niebla congelada: no se abre el mapa; lo explorado se ve en
## directo). reveal_all (solo capturas de prueba) abre todo el mapa.
func set_spectator(t: int, reveal_all: bool = false) -> void:
	var f = fog if t == local_team else fogs.get(t)
	if f != null:
		f.spectator = true
		f.reveal_all = reveal_all
		f.update_now()


## Retira las unidades y edificios que quedan de los equipos eliminados (sin atribuir bajas a nadie).
func _wipe_eliminated() -> void:
	var pend := _wipe_pending.duplicate()
	_wipe_pending.clear()
	for t in pend:
		for u in units.duplicate():
			if u.team == t and not u.dead:
				u.killer_team = -2
				u.die()
		for b in buildings.duplicate():
			if b.team == t and not b.dead:
				b.killer_team = -2
				b.die()


## Un religioso ha convertido a la unidad u: pasa al equipo new_team.
func convert_unit(u, new_team: int) -> void:
	if not Entity.alive(u) or u.team == new_team:
		return
	var old: int = u.team
	pop_count[old] -= 1
	pop_count[new_team] += 1
	stats[new_team]["kills"] += 1
	u.team = new_team
	u.auto_convert = not is_human(new_team)
	u.stop()
	u.gather_type = ""
	u.carry = 0.0
	u.set_selected(false)
	u.visible = new_team == local_team or fog == null or fog.is_visible_at(u.position)
	spawn_marker(u.position, Color(1, 0.95, 0.6), 26.0, 0.9)
	if net != null:
		net.on_convert(u)
	if is_human(new_team):
		notify_team(new_team, "¡Has convertido a un %s enemigo!" % u.display_name())
		sound_team(new_team, "complete")
	if is_human(old):
		if old == local_team:
			last_alert_pos = u.position
		elif net != null:
			net.send_message(old, "", u.position, false)   # solo fija el punto de la Alerta
		notify_team(old, "¡El enemigo ha convertido a tu %s!" % u.display_name())
		sound_team(old, "alert")


## Vida por segundo que recupera una aeronave en espera junto a un Aeródromo propio, y distancia (px).
const AIR_REPAIR := 8.0
const AIR_REPAIR_R := 300.0


func near_aerodrome(t: int, p: Vector2) -> bool:
	for b in buildings:
		if b.team == t and b.kind == "aerodromo" and b.complete and not b.dead and b.position.distance_to(p) <= AIR_REPAIR_R:
			return true
	return false


## Onda de una bomba de aviación: la mitad del daño a las demás unidades enemigas de tierra y mar que estén cerca.
func bomb_splash(p: Vector2, dmg: float, t: int, src, main_target) -> void:
	for u in units.duplicate():
		if u.team == t or u.dead or u == main_target or u.is_air or u.kind == "submarino":
			continue
		if u.position.distance_to(p) <= 48.0 + u.radius:
			u.take_damage(dmg, src)


## Retira los recursos que tocan un círculo (para colocar ahí un edificio de la campaña).
func clear_resources(p: Vector2, rad: float) -> void:
	for r in resources.duplicate():
		if not r.is_fish and r.position.distance_to(p) < rad + r.radius:
			on_resource_depleted(r)
			r.queue_free()


func on_resource_depleted(r) -> void:
	_unregister(r)
	resources.erase(r)
	if r.res_type == "wood" and not r.is_farm:
		var tk := Vector2i(int(r.position.x / CELL), int(r.position.y / CELL))
		if tree_grid.has(tk):
			tree_grid[tk].erase(r)
		if nav != null:
			nav.remove_tree(r.position)
			nav_big.remove_tree(r.position)


func on_building_completed(b) -> void:
	if b.kind == "granja":
		var farm := spawn_resource("food", b.position, 450.0, true, b.team)
		for u in units:
			if u.target == b:
				u.order_gather(farm)
		_unregister(b, true)
		buildings.erase(b)
		nav.remove_building(b.position, b.radius)
		nav_big.remove_building(b.position, b.radius)
		b.dead = true
		b.queue_free()
		return
	_recompute_caps()
	building_completed.emit(b)
	notify_team(b.team, "%s terminado" % b.display_name())
	sound_team(b.team, "complete")


func _recompute_caps() -> void:
	cap_cache = []
	for t in team_count:
		cap_cache.append(0)
	for b in buildings:
		if b.team < team_count:
			cap_cache[b.team] += b.pop_provided()
	for t in team_count:
		cap_cache[t] = mini(cap_cache[t], GameData.MAX_POP)


func notify(text: String) -> void:
	message.emit(text)


## t: equipo al que va el aviso (por defecto, el local). Cada equipo tiene su propio enfriamiento.
func notify_once(key: String, text: String, cooldown: float, pos: Vector2 = Vector2.INF, t: int = -2) -> void:
	var tt := local_team if t == -2 else t
	var ck := key if tt == local_team else "%s@%d" % [key, tt]
	var last: float = float(notified.get(ck, -9999.0))
	if elapsed - last < cooldown:
		return
	notified[ck] = elapsed
	if tt == local_team:
		if pos != Vector2.INF:
			last_alert_pos = pos
		if key == "attacked" or key == "wave":
			sound("alert")
		message.emit(text)
	elif tt in remote_teams and net != null:
		net.send_message(tt, text, pos, key == "attacked" or key == "wave")


func sound(sound_name: String) -> void:
	if sfx != null:
		sfx.play(sound_name)


func sound_at(sound_name: String, pos: Vector2) -> void:
	if sfx != null:
		sfx.play_at(sound_name, pos)
	if net != null:
		net.queue_sound(sound_name, pos)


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
	return float(GameData.AI_ECO_BONUS[difficulty]) if t < teams.size() and (watch_mode or not is_human(t)) else 1.0


func gather_mult(t: int) -> float:
	return (1.0 + 0.12 * epoch(t)) * _ai_bonus(t) * data_mult(t)


func build_mult(t: int) -> float:
	return (1.0 + 0.1 * epoch(t)) * _ai_bonus(t)


func train_mult(t: int) -> float:
	return _ai_bonus(t) * data_mult(t)


## Bonificación del Centro de datos: basta uno terminado y no se acumula. La réplica de red también la calcula.
func data_mult(t: int) -> float:
	if epoch(t) < 8:
		return 1.0
	if data_frame != Engine.get_process_frames():
		data_frame = Engine.get_process_frames()
		data_teams = []
		for b in buildings:
			if b.kind == "centro_datos" and b.complete and not b.dead:
				data_teams.append(b.team)
	return GameData.DATA_BONUS if data_teams.has(t) else 1.0


## Equipos con un Centro de datos terminado (se recalcula como mucho una vez por fotograma).
var data_teams: Array = []
var data_frame := -1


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
	notify_team(t, "Avanzando a la %s..." % GameData.epoch_name(epoch(t) + 1))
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
	if on_islet(p):
		return "Al islote no llegan los constructores"
	var tf = fog if t == local_team else fogs.get(t)
	if tf != null and not tf.is_explored_at(p):
		return "No puedes construir en una zona sin explorar"
	return ""


func can_place(k: String, p: Vector2) -> bool:
	var r := float(GameData.BUILDINGS[k]["radius"])
	if p.x < r + 20 or p.y < r + 20 or p.x > MAP_SIZE.x - r - 20 or p.y > MAP_SIZE.y - r - 20:
		return false
	if k == "puerto":
		# El Puerto: centro en tierra y agua profunda a menos de radio + 24 px.
		if water_at(p) != 0 or not _deep_within(p, r + 24.0):
			return false
	elif _water_in_circle(p, r):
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
## ship: el destino se lleva al agua más cercana (y no hay troncos ni edificios que esquivar);
## si no, el agua profunda se sustituye por la tierra más cercana.
func reachable_point(p: Vector2, urad: float, ship: bool = false) -> Vector2:
	p = clamp_pos(p)
	if ship:
		return clamp_pos(nearest_water(p))   # solo agua unida al mar: ni lagunas ni foso
	if water_at(p) == 2:
		p = nearest_land(p)
	if on_islet(p):
		p = mainland_near(p)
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


## fish: solo bancos de peces (pesqueros); si no, nunca se devuelven peces.
func find_resource(type: String, near: Vector2, max_d: float, t: int = -1, fish: bool = false):
	var best = null
	var bd := max_d * max_d
	for r in resources:
		if r.dead or r.res_type != type or r.is_fish != fish:
			continue
		if r.is_farm and r.team != t:
			continue
		var rp: Vector2 = r.position
		var d := near.distance_squared_to(rp)
		if d < bd:
			bd = d
			best = r
	return best


## Punto de entrega más cercano. Los pesqueros (fishing) solo entregan en el Puerto; el Puerto solo
## recibe comida de los aldeanos (res = "food").
func nearest_dropoff(t: int, p: Vector2, res: String = "", fishing: bool = false):
	var best = null
	var bd := INF
	for b in buildings:
		if b.team != t or not b.is_dropoff():
			continue
		var port: bool = b.kind == "puerto"
		if fishing != port and (fishing or res != "food"):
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
## who (Unit o Building): quien busca. Aplica las reglas de medio y sigilo (can_attack), no elige barcos
## que no alcanzaría sin perseguirlos ni objetivos de tierra que no alcanzaría desde el agua, y no repite
## el objetivo que acaba de abandonar. Sin who nunca se devuelven barcos (código de tierra, como la IA).
func find_enemy_near(t: int, p: Vector2, r: float, units_only: bool = false, who = null):
	var best = null
	var bd := INF
	var chk := who != null
	var skip_bad = null
	var ship_who := false
	var rng := 0.0
	if chk:
		if who is Unit:
			ship_who = who.is_ship
			if who.bad_until > elapsed:
				skip_bad = who.bad_target
		rng = float(who.attack_range)
	for u in units:
		if u.team == t or u.dead:
			continue
		var up: Vector2 = u.position
		var ur: float = u.radius
		var d := p.distance_to(up) - ur
		if d > r or d >= bd:
			continue
		if chk:
			if u == skip_bad or not can_attack(who, u):
				continue
			if u.is_air:
				# Nadie en tierra o mar persigue aeronaves: solo las que están al alcance.
				if who is Unit and not who.is_air and d > rng + 2.0:
					continue
			elif u.is_ship:
				# Tierra, torres y Centro Urbano no persiguen barcos: solo los que están al alcance.
				if not ship_who and who is Unit and not who.is_air and d > rng + 2.0:
					continue
			elif ship_who and water_at(up) == 0 and land_to_water(up) - ur > rng:
				continue
		elif u.is_ship or u.is_air:
			continue   # sin `who` se buscan amenazas de tierra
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
		if d2 > r or d2 >= bd:
			continue
		if chk:
			if b == skip_bad or not can_attack(who, b):
				continue
			if ship_who and land_to_water(bp) - br > rng:
				continue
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
