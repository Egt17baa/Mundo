class_name Pathfinder
extends RefCounted
## Búsqueda de rutas barata para el móvil: rejilla gruesa (CELL_PX px) con AStarGrid2D nativo.
## Una celda está bloqueada si su centro cae dentro del radio de un tronco o de un edificio
## (más el radio típico de una unidad). Los bloqueos se cuentan por celda, así que al nacer/morir
## un árbol o edificio solo se tocan las celdas de su círculo. El mapa es un cuadrado sin agua:
## fuera de la rejilla no se puede ir (igual que clamp_pos).
## Las unidades piden ruta con request(); process() resuelve como mucho MAX_PER_FRAME por frame.

const CELL_PX := 16.0
## Radio de unidad a partir del cual se usa la rejilla "grande" (asedio, caballería).
const BIG_RADIUS := 11.0
## Celdas que se etiquetan (componentes conexos) por frame.
const LABEL_PER_FRAME := 1500
## Tiempo mínimo entre dos etiquetados completos.
const LABEL_EVERY := 1.0
const MAX_PER_FRAME := 6
## Contador de bloqueo que aporta el terreno (agua o tierra) a una celda.
const TERRAIN_BLOCK := 1000000
## Presupuesto de tiempo por frame (µs); se resuelve al menos una petición por frame.
const BUDGET_USEC := 4000
const CACHE_TTL := 1.0
## Cuántos puntos hacia delante prueba el suavizado de ruta.
const SMOOTH_LOOK := 14

var cols := 0
var rows := 0
var astar := AStarGrid2D.new()
var block := PackedInt32Array()
var queue: Array = []
var cache := {}
var now := 0.0
## Margen sobre el radio del obstáculo: radio de las unidades de esta rejilla + holgura (13: normales; 19: grandes).
var margin := 13.0
## Bloqueo estático de terreno: 0 = ninguno, 1 = agua profunda (tierra), 2 = tierra (barcos).
var terrain_mode := 0
## Los barcos no ven árboles ni edificios: esta rejilla los ignora.
var use_obstacles := true
## Componente conexo de cada celda libre (0 = bloqueada). Se recalcula de forma perezosa y repartida en frames.
var comp := PackedInt32Array()
var comp_dirty := false
var _lab := PackedInt32Array()
var _lab_stack: Array[int] = []
var _lab_scan := 0
var _lab_id := 0
var _labeling := false
var _lab_started := -10.0

# Estadísticas (autotest)
var stat_usec := 0
var stat_astar := 0
var stat_frames := 0
var stat_line_usec := 0
var stat_line_calls := 0
var stat_cache_hits := 0
var stat_fail := 0
var stat_max_usec := 0
var stat_label_usec := 0
var stat_label_runs := 0
var stat_label_max := 0


func setup(map_size: Vector2, unit_margin: float = 13.0) -> void:
	margin = unit_margin
	cols = int(ceil(map_size.x / CELL_PX))
	rows = int(ceil(map_size.y / CELL_PX))
	block.resize(cols * rows)
	block.fill(0)
	comp.resize(cols * rows)
	comp.fill(1)
	astar.region = Rect2i(0, 0, cols, rows)
	astar.cell_size = Vector2.ONE
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()


# ---------------------------------------------------------------- Rejilla

func to_cell(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / CELL_PX), 0, cols - 1), clampi(int(p.y / CELL_PX), 0, rows - 1))


func cell_center(c: Vector2i) -> Vector2:
	return (Vector2(c) + Vector2(0.5, 0.5)) * CELL_PX


func is_free(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < cols and c.y < rows and block[c.y * cols + c.x] == 0


## Suma (+1) o resta (-1) un obstáculo circular a las celdas cuyo centro cae dentro de r + margen.
func _add_circle(p: Vector2, r: float, delta: int) -> void:
	var rr := r + margin
	cache.clear()
	comp_dirty = true
	var x0 := maxi(0, int(floor((p.x - rr) / CELL_PX)))
	var x1 := mini(cols - 1, int(floor((p.x + rr) / CELL_PX)))
	var y0 := maxi(0, int(floor((p.y - rr) / CELL_PX)))
	var y1 := mini(rows - 1, int(floor((p.y + rr) / CELL_PX)))
	var r2 := rr * rr
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var c := Vector2((float(cx) + 0.5) * CELL_PX, (float(cy) + 0.5) * CELL_PX)
			if c.distance_squared_to(p) <= r2:
				var i := cy * cols + cx
				block[i] = maxi(0, block[i] + delta)
				astar.set_point_solid(Vector2i(cx, cy), block[i] > 0)


func add_tree(p: Vector2) -> void:
	if use_obstacles:
		_add_circle(p, World.TRUNK_R, 1)


func remove_tree(p: Vector2) -> void:
	if use_obstacles:
		_add_circle(p, World.TRUNK_R, -1)


func add_building(p: Vector2, r: float) -> void:
	if use_obstacles:
		_add_circle(p, r, 1)


func remove_building(p: Vector2, r: float) -> void:
	if use_obstacles:
		_add_circle(p, r, -1)


## Bloqueo estático por la máscara de agua del mundo. mode 1: agua profunda (rejillas de tierra);
## mode 2: tierra (rejilla de barcos; no se ven árboles ni edificios). Una celda se bloquea si su centro
## o cualquier punto a `pad` px cae en el medio prohibido. Se suma TERRAIN_BLOCK al contador de la celda,
## así que los obstáculos que nacen o mueren no lo deshacen.
func set_terrain(w, mode: int) -> void:
	terrain_mode = mode
	use_obstacles = mode != 2
	var pad := margin if mode == 2 else margin * 0.6
	var d := pad * 0.7071
	var offs: Array[Vector2] = [Vector2.ZERO, Vector2(pad, 0), Vector2(-pad, 0), Vector2(0, pad), Vector2(0, -pad),
		Vector2(d, d), Vector2(-d, d), Vector2(d, -d), Vector2(-d, -d)]
	var wn: int = World.WATER_N
	var flags: PackedByteArray = w.deep_near if mode == 1 else w.land_near
	for cy in rows:
		for cx in cols:
			var c := cell_center(Vector2i(cx, cy))
			var mi := clampi(int(c.y / World.WATER_CELL), 0, wn - 1) * wn + clampi(int(c.x / World.WATER_CELL), 0, wn - 1)
			if flags[mi] == 0:
				continue
			for o in offs:
				var v: int = w.water_at(c + o)
				if (mode == 1 and v == 2) or (mode == 2 and v == 0):
					var i := cy * cols + cx
					block[i] += TERRAIN_BLOCK
					astar.set_point_solid(Vector2i(cx, cy), true)
					break
	comp_dirty = true


## Celda libre más cercana a c (búsqueda en anillos). Si prefer_from es válido, entre las
## candidatas a distancia parecida se elige la más cercana a esa celda (el lado por el que se llega).
## need_comp >= 0: solo celdas de ese componente conexo. Si no hay ninguna, devuelve (-1, -1).
func nearest_free(c: Vector2i, prefer_from: Vector2i = Vector2i(-1, -1), need_comp: int = -1, max_ring: int = 24) -> Vector2i:
	if _ok(c, need_comp):
		return c
	var best_ring := -1
	for ring in range(1, max_ring + 1):
		for dx in range(-ring, ring + 1):
			for dy in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dy)) != ring:
					continue
				if _ok(Vector2i(c.x + dx, c.y + dy), need_comp):
					best_ring = ring
					break
			if best_ring >= 0:
				break
		if best_ring >= 0:
			break
	if best_ring < 0:
		return Vector2i(-1, -1)
	var best := c
	var bd := INF
	var scan := best_ring + 2
	for dx in range(-scan, scan + 1):
		for dy in range(-scan, scan + 1):
			var cc := Vector2i(c.x + dx, c.y + dy)
			if not _ok(cc, need_comp):
				continue
			var dd := Vector2(dx, dy).length()
			if dd > float(best_ring) + 1.5:
				continue
			var score := dd
			if prefer_from.x >= 0:
				score = Vector2(cc - prefer_from).length() + dd * 0.5
			if score < bd:
				bd = score
				best = cc
	return best


func _ok(c: Vector2i, need_comp: int) -> bool:
	if not is_free(c):
		return false
	return need_comp < 0 or comp[c.y * cols + c.x] == need_comp


# ---------------------------------------------------------------- Componentes conexos

## Etiquetado completo y síncrono (al generar el mapa).
func label_now() -> void:
	_start_label()
	while _labeling:
		_label_step(1 << 30)


func _start_label() -> void:
	_lab.resize(cols * rows)
	_lab.fill(0)
	_lab_stack.clear()
	_lab_scan = 0
	_lab_id = 0
	_labeling = true
	comp_dirty = false
	_lab_started = now


## Relleno por inundación (4 vecinos: equivale a la conectividad de A* sin cortar esquinas).
func _label_step(budget: int) -> void:
	var n := cols * rows
	var done := 0
	while done < budget:
		if _lab_stack.is_empty():
			while _lab_scan < n and (_lab[_lab_scan] != 0 or block[_lab_scan] > 0):
				_lab_scan += 1
			if _lab_scan >= n:
				comp = _lab.duplicate()
				_labeling = false
				return
			_lab_id += 1
			_lab[_lab_scan] = _lab_id
			_lab_stack.append(_lab_scan)
		var i: int = _lab_stack.pop_back()
		done += 1
		var x := i % cols
		var y := i / cols
		if x > 0 and _lab[i - 1] == 0 and block[i - 1] == 0:
			_lab[i - 1] = _lab_id
			_lab_stack.append(i - 1)
		if x < cols - 1 and _lab[i + 1] == 0 and block[i + 1] == 0:
			_lab[i + 1] = _lab_id
			_lab_stack.append(i + 1)
		if y > 0 and _lab[i - cols] == 0 and block[i - cols] == 0:
			_lab[i - cols] = _lab_id
			_lab_stack.append(i - cols)
		if y < rows - 1 and _lab[i + cols] == 0 and block[i + cols] == 0:
			_lab[i + cols] = _lab_id
			_lab_stack.append(i + cols)


## Posición libre más cercana a p (para colocar unidades de prueba).
func nearest_free_pos(p: Vector2) -> Vector2:
	var c := nearest_free(to_cell(p))
	return cell_center(c) if c.x >= 0 else p


## true si el segmento a-b no cruza celdas bloqueadas. Se ignoran las muestras a menos de
## 24 px de a (la unidad puede estar pegada a un tronco) y a menos de skip_b px de b
## (destino dentro de un obstáculo: árbol a talar, edificio). Solo mira los primeros 400 px.
func line_clear(a: Vector2, b: Vector2, skip_b: float = 40.0) -> bool:
	var t0 := Time.get_ticks_usec()
	var res := _line_clear(a, b, skip_b)
	stat_line_usec += Time.get_ticks_usec() - t0
	stat_line_calls += 1
	return res


func _line_clear(a: Vector2, b: Vector2, skip_b: float) -> bool:
	var to := b - a
	var len := to.length()
	if len < 1.0:
		return true
	if len > 400.0:
		to = to / len * 400.0
		len = 400.0
		skip_b = 0.0
	var step := 6.0
	var n := int(len / step)
	var dir := to / len
	for i in range(1, n + 1):
		var s := float(i) * step
		if s < 24.0:
			continue
		if len - s < skip_b:
			break
		var p := a + dir * s
		var cx := int(p.x / CELL_PX)
		var cy := int(p.y / CELL_PX)
		if cx < 0 or cy < 0 or cx >= cols or cy >= rows or block[cy * cols + cx] > 0:
			return false
	return true


## Variante estricta para el suavizado de rutas (sin zonas ignoradas, solo celdas libres).
func seg_free(a: Vector2, b: Vector2) -> bool:
	var to := b - a
	var len := to.length()
	var n := int(len / 6.0)
	var dir := to / maxf(len, 0.001)
	for i in range(1, n + 1):
		var p := a + dir * (float(i) * 6.0)
		var cx := int(p.x / CELL_PX)
		var cy := int(p.y / CELL_PX)
		if cx < 0 or cy < 0 or cx >= cols or cy >= rows or block[cy * cols + cx] > 0:
			return false
	return true


# ---------------------------------------------------------------- Rutas

## Ruta (puntos en px, sin el origen) de from a to. Vacía si no hay.
## Si el destino está bloqueado, termina en la celda libre más cercana (el último tramo es directo).
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var sc := nearest_free(to_cell(from))
	if sc.x < 0:
		return out
	var cid := comp[sc.y * cols + sc.x]
	var tc0 := to_cell(to)
	# Destino en la misma zona conexa que el origen; si no hay ninguna cercana, no se lanza A*.
	var tc := nearest_free(tc0, sc, cid)
	if tc.x < 0:
		return out
	if sc == tc:
		out.append(to if tc == tc0 else cell_center(tc))
		return out
	var ids: Array[Vector2i] = astar.get_id_path(sc, tc)
	if ids.size() < 2:
		return out
	# Suavizado: salta al punto más lejano visible dentro de la ventana
	var pts := PackedVector2Array()
	for c in ids:
		pts.append(cell_center(c))
	pts[0] = from if seg_free(from, pts[1]) else pts[0]
	var last := pts.size() - 1
	var i := 0
	while i < last:
		var j := mini(last, i + SMOOTH_LOOK)
		while j > i + 1 and not seg_free(pts[i], pts[j]):
			j -= 1
		out.append(pts[j])
		i = j
	if tc == tc0:
		out[out.size() - 1] = to
	return out


## Encola una petición. La unidad recibirá el resultado en u.nav_receive(id, dest, path).
func request(u, id: int, from: Vector2, dest: Vector2) -> void:
	queue.append([u, id, from, dest])


## Resuelve peticiones (máx. MAX_PER_FRAME y BUDGET_USEC). Llamar una vez por frame.
func process(delta: float) -> void:
	now += delta
	stat_frames += 1
	var tl := Time.get_ticks_usec()
	if _labeling:
		_label_step(LABEL_PER_FRAME)
	elif comp_dirty and now - _lab_started >= LABEL_EVERY:
		_start_label()
		_label_step(LABEL_PER_FRAME)
		stat_label_runs += 1
	var lu := Time.get_ticks_usec() - tl
	stat_label_usec += lu
	stat_label_max = maxi(stat_label_max, lu)
	if queue.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	var done := 0
	while not queue.is_empty() and done < MAX_PER_FRAME:
		if done > 0 and Time.get_ticks_usec() - t0 > BUDGET_USEC:
			break
		var rq: Array = queue.pop_front()
		var u = rq[0]
		if not is_instance_valid(u) or u.dead or u.nav_req_id != int(rq[1]):
			continue
		var from: Vector2 = rq[2]
		var dest: Vector2 = rq[3]
		var key := Vector4i(int(from.x / CELL_PX), int(from.y / CELL_PX), int(dest.x / 32.0), int(dest.y / 32.0))
		var path: PackedVector2Array
		var hit = cache.get(key)
		if hit != null and now - float(hit[0]) < CACHE_TTL:
			path = hit[1]
			stat_cache_hits += 1
		else:
			path = find_path(from, dest)
			stat_astar += 1
			if path.is_empty():
				stat_fail += 1
			cache[key] = [now, path]
		done += 1
		u.nav_receive(int(rq[1]), dest, path)
	if cache.size() > 64:
		for k in cache.keys():
			if now - float(cache[k][0]) >= CACHE_TTL:
				cache.erase(k)
	var du := Time.get_ticks_usec() - t0
	stat_usec += du
	stat_max_usec = maxi(stat_max_usec, du)
