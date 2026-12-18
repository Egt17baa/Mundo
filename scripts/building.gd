class_name Building
extends Entity
## Edificio: construcción por aldeanos, cola de entrenamiento y defensa (torres y centro urbano).

const MAX_QUEUE := 5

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
		if ue2 >= ep - 1 or ue2 == newest:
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
	queue_redraw()


func _process(delta: float) -> void:
	if dead:
		return
	if hit_flash > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta)
		queue_redraw()
	elif kind == "fabrica" and visible and complete:
		queue_redraw()  # humo de las chimeneas
	elif kind == "templo" and visible and world.epoch(team) == 0:
		queue_redraw()  # hoguera animada
	if not complete:
		return
	if not queue.is_empty():
		_train(delta)
	if atk > 0.0:
		_defend(delta)


func _train(delta: float) -> void:
	if world.pop(team) >= world.pop_cap(team):
		if team == GameData.PLAYER:
			world.notify_once("pop", "Población al máximo: construye casas", 10.0)
		return
	var k: String = queue[0]
	train_timer += delta * world.train_mult(team)
	queue_redraw()
	if train_timer >= float(GameData.UNITS[k]["time"]):
		train_timer = 0.0
		queue.pop_front()
		var spawn := position + Vector2(randf_range(-radius, radius) * 0.6, radius + 14.0)
		var u = world.spawn_unit(team, k, spawn)
		if team == GameData.PLAYER:
			world.sound("ready")
		if has_rally:
			var r = world.pick_resource(rally, 20.0)
			if r != null and u.is_villager():
				u.order_gather(r)
			else:
				u.order_move(rally)
		queue_redraw()


func _defend(delta: float) -> void:
	cd_timer -= delta
	scan_timer -= delta
	if Entity.alive(attack_target) and attack_target.team == team:
		attack_target = null
	if Entity.alive(attack_target):
		var tpos: Vector2 = attack_target.position
		var trad: float = attack_target.radius
		if position.distance_to(tpos) - trad > attack_range + radius:
			attack_target = null
	else:
		attack_target = null
	if attack_target == null and scan_timer <= 0.0:
		scan_timer = 0.5
		attack_target = world.find_enemy_near(team, position, attack_range + radius, true)
	if attack_target != null and cd_timer <= 0.0:
		cd_timer = cooldown
		var tcls: String = attack_target.cls
		world.spawn_projectile(self, attack_target, atk * GameData.damage_mult("building", tcls), false)
		world.sound_at("rifle" if world.epoch(team) >= 4 else "bow", position)


# ---------------------------------------------------------------- Dibujo

func _draw() -> void:
	var col: Color = GameData.TEAM_COLORS[team]
	var alpha := 1.0 if complete else 0.55
	var wall := Color(0.78, 0.68, 0.5, alpha)
	var roof := Color(0.55, 0.3, 0.2, alpha)
	var bep: int = world.epoch(team) if world != null else 0
	if bep >= 6:
		wall = Color(0.74, 0.74, 0.72, alpha)  # hormigón
		roof = Color(0.3, 0.32, 0.35, alpha)
	elif bep == 5:
		wall = Color(0.64, 0.32, 0.24, alpha)  # ladrillo
		roof = Color(0.26, 0.27, 0.3, alpha)
	elif bep == 4:
		wall = Color(0.86, 0.8, 0.66, alpha)  # estuco
		roof = Color(0.66, 0.28, 0.18, alpha)
	elif bep >= 2:
		wall = Color(0.72, 0.72, 0.7, alpha)
		roof = Color(0.35, 0.35, 0.45, alpha)
	if hit_flash > 0.0:
		wall = wall.lerp(Color.WHITE, 0.5)
	var r := radius
	# Sombra y anillo
	draw_set_transform(Vector2(4, r * 0.35), 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, r * 1.05, Color(0, 0, 0, 0.25))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_selection_ring()
	match kind:
		"centro":
			_box(Rect2(-r * 0.8, -r * 0.55, r * 1.6, r * 0.95), wall, roof, r * 0.6)
			draw_rect(Rect2(-8, r * 0.1, 16, r * 0.3), Color(0.25, 0.15, 0.08, alpha))
			_flag(Vector2(r * 0.55, -r * 1.15), col)
		"casa":
			_box(Rect2(-r * 0.75, -r * 0.4, r * 1.5, r * 0.85), wall, roof, r * 0.6)
			draw_rect(Rect2(-3, r * 0.15, 6, r * 0.3), Color(0.25, 0.15, 0.08, alpha))
		"granja":
			draw_rect(Rect2(-r, -r * 0.7, r * 2, r * 1.4), Color(0.45, 0.32, 0.17, alpha))
			draw_rect(Rect2(-r, -r * 0.7, r * 2, r * 1.4), col, false, 2.0)
		"almacen":
			_box(Rect2(-r * 0.8, -r * 0.5, r * 1.6, r * 0.9), wall, roof, r * 0.4)
			for i in 3:
				draw_rect(Rect2(-r * 0.7 + i * 9, r * 0.45, 7, 7), Color(0.55, 0.38, 0.2, alpha))
		"cuartel":
			_box(Rect2(-r * 0.85, -r * 0.5, r * 1.7, r * 0.9), wall, roof, r * 0.45)
			draw_line(Vector2(-10, -r * 0.1), Vector2(10, r * 0.3), Color(0.3, 0.3, 0.3, alpha), 3.0)
			draw_line(Vector2(10, -r * 0.1), Vector2(-10, r * 0.3), Color(0.3, 0.3, 0.3, alpha), 3.0)
			_flag(Vector2(-r * 0.7, -r * 1.0), col)
		"establo":
			_box(Rect2(-r * 0.85, -r * 0.45, r * 1.7, r * 0.85), wall, roof, r * 0.4)
			draw_arc(Vector2(0, r * 0.05), 8.0, PI * 0.1, PI * 0.9, 10, Color(0.3, 0.3, 0.3, alpha), 3.0)
			_flag(Vector2(r * 0.7, -r * 0.95), col)
		"taller":
			_box(Rect2(-r * 0.85, -r * 0.45, r * 1.7, r * 0.85), wall, roof, r * 0.35)
			draw_arc(Vector2(0, r * 0.1), 9.0, 0.0, TAU, 14, Color(0.35, 0.25, 0.12, alpha), 3.0)
			_flag(Vector2(-r * 0.7, -r * 0.9), col)
		"templo":
			_draw_temple(r, alpha, col)
		"fabrica":
			_draw_factory(r, wall, roof, alpha, col)
		"torre":
			draw_rect(Rect2(-r * 0.6, -r * 2.2, r * 1.2, r * 2.6), wall)
			for i in 3:
				draw_rect(Rect2(-r * 0.6 + i * r * 0.45, -r * 2.5, r * 0.3, r * 0.35), wall)
			draw_rect(Rect2(-3, -r * 1.6, 6, 8), Color(0.15, 0.1, 0.05, alpha))
			_flag(Vector2(0, -r * 3.2), col)
	# Franja de color del equipo en la base
	draw_rect(Rect2(-r * 0.8, r * 0.38, r * 1.6, 3), col)
	if not complete:
		# Andamios y barra de construcción
		var sc := Color(0.4, 0.28, 0.12)
		draw_line(Vector2(-r * 0.85, r * 0.4), Vector2(-r * 0.85, -r * 0.9), sc, 2.0)
		draw_line(Vector2(r * 0.85, r * 0.4), Vector2(r * 0.85, -r * 0.9), sc, 2.0)
		draw_line(Vector2(-r * 0.85, -r * 0.2), Vector2(r * 0.85, -r * 0.2), sc, 2.0)
		var w := r * 1.6
		draw_rect(Rect2(-w * 0.5, r * 0.55, w, 5), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-w * 0.5, r * 0.55, w * clampf(progress / build_time, 0.0, 1.0), 5), Color(1.0, 0.8, 0.2))
	elif not queue.is_empty():
		var w2 := r * 1.6
		draw_rect(Rect2(-w2 * 0.5, r * 0.55, w2, 5), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(-w2 * 0.5, r * 0.55, w2 * train_progress(), 5), Color(0.4, 0.8, 1.0))
	_draw_health(-r * (2.6 if kind == "torre" else 1.3) - 8.0, r * 1.6)


## Templo: círculo de menhires (Piedra), templo de columnas (Bronce/Hierro) o templo con cúpula (Media).
func _draw_temple(r: float, alpha: float, col: Color) -> void:
	var ep: int = world.epoch(team) if world != null else 0
	var stone := Color(0.62, 0.6, 0.56, alpha)
	var light := Color(0.9, 0.88, 0.82, alpha)
	if ep == 0:
		draw_set_transform(Vector2(0, 0), 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2.ZERO, r * 0.95, Color(0.45, 0.4, 0.3, alpha * 0.6))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		# Menhires alrededor (los de atrás primero)
		var n := 8
		var order: Array = []
		for i in n:
			order.append(i)
		order.sort_custom(func(a, b): return sin(float(a) * TAU / n) < sin(float(b) * TAU / n))
		for i in order:
			var ang := float(i) * TAU / float(n)
			var p := Vector2(cos(ang) * r * 0.8, sin(ang) * r * 0.42)
			var hgt := 16.0 + float(i % 3) * 3.0
			draw_rect(Rect2(p + Vector2(-3.5, -hgt), Vector2(7, hgt)), stone.darkened(0.05 * float(i % 2)))
			draw_rect(Rect2(p + Vector2(-3.5, -hgt), Vector2(7, hgt)), Color(0.2, 0.18, 0.15, alpha), false, 1.0)
		# Hoguera central
		var flick := sin(Time.get_ticks_msec() * 0.012) * 1.5
		draw_colored_polygon(PackedVector2Array([Vector2(-5, 0), Vector2(0, -14 + flick), Vector2(5, 0)]), Color(1.0, 0.5, 0.1, alpha))
		draw_colored_polygon(PackedVector2Array([Vector2(-2.5, 0), Vector2(0, -8 - flick), Vector2(2.5, 0)]), Color(1.0, 0.9, 0.3, alpha))
		draw_line(Vector2(-6, 1), Vector2(6, 1), Color(0.35, 0.22, 0.1, alpha), 2.0)
	elif ep <= 2:
		# Escalinata, columnas y frontón
		draw_rect(Rect2(-r, r * 0.05, r * 2.0, r * 0.3), stone)
		draw_rect(Rect2(-r * 0.9, -r * 0.05, r * 1.8, r * 0.15), light)
		var cols := 5
		for i in cols:
			var x := -r * 0.75 + float(i) * (r * 1.5 / float(cols - 1))
			draw_rect(Rect2(x - 2.5, -r * 0.95, 5, r * 0.92), light)
			draw_line(Vector2(x - 2.5, -r * 0.95), Vector2(x - 2.5, -r * 0.03), Color(0.55, 0.53, 0.5, alpha), 1.0)
		draw_rect(Rect2(-r * 0.95, -r * 1.12, r * 1.9, r * 0.18), light)
		draw_colored_polygon(PackedVector2Array([
			Vector2(-r, -r * 1.12), Vector2(0, -r * 1.6), Vector2(r, -r * 1.12)]),
			Color(0.8, 0.6, 0.35, alpha) if ep == 1 else Color(0.7, 0.68, 0.64, alpha))
		draw_circle(Vector2(0, -r * 1.3), 3.0, col)
	else:
		# Templo con cúpula y torre
		draw_rect(Rect2(-r * 0.85, -r * 0.6, r * 1.7, r * 0.95), light)
		draw_rect(Rect2(-r * 0.85, -r * 0.6, r * 1.7, r * 0.95), Color(0.4, 0.38, 0.35, alpha), false, 1.2)
		draw_circle(Vector2(0, -r * 0.6), r * 0.5, Color(0.55, 0.62, 0.7, alpha))
		draw_rect(Rect2(-r * 0.5, -r * 0.6, r, r * 0.5), light)
		draw_rect(Rect2(r * 0.45, -r * 1.5, r * 0.32, r * 1.0), light)
		draw_colored_polygon(PackedVector2Array([
			Vector2(r * 0.42, -r * 1.5), Vector2(r * 0.61, -r * 1.95), Vector2(r * 0.8, -r * 1.5)]), Color(0.45, 0.3, 0.25, alpha))
		draw_arc(Vector2(0, r * 0.12), 6.0, PI, TAU, 10, Color(0.3, 0.2, 0.12, alpha), 4.0)
		draw_rect(Rect2(-6, r * 0.12, 12, r * 0.22), Color(0.3, 0.2, 0.12, alpha))
		for wx in [-r * 0.6, r * 0.25]:
			var wxx: float = wx
			draw_rect(Rect2(wxx, -r * 0.35, 6, 9), Color(0.35, 0.55, 0.85, alpha))
		_flag(Vector2(r * 0.61, -r * 2.5), col)


## Fábrica: nave con tejado en dientes de sierra y chimeneas humeantes.
func _draw_factory(r: float, wall: Color, roof: Color, alpha: float, col: Color) -> void:
	draw_rect(Rect2(-r * 0.95, -r * 0.55, r * 1.9, r * 0.9), wall)
	draw_rect(Rect2(-r * 0.95, -r * 0.55, r * 1.9, r * 0.9), Color(0.2, 0.2, 0.2, alpha), false, 1.2)
	for i in 4:
		var x0 := -r * 0.95 + float(i) * r * 0.475
		draw_colored_polygon(PackedVector2Array([
			Vector2(x0, -r * 0.55), Vector2(x0 + r * 0.475, -r * 0.55), Vector2(x0 + r * 0.475, -r * 0.85)]), roof)
		draw_line(Vector2(x0 + r * 0.475, -r * 0.55), Vector2(x0 + r * 0.475, -r * 0.85), Color(0.6, 0.75, 0.85, alpha), 2.0)
	for cx in [-r * 0.6, -r * 0.3]:
		var chx: float = cx
		draw_rect(Rect2(chx, -r * 1.45, 7, r * 0.9), Color(0.5, 0.28, 0.22, alpha))
		if complete:
			var t := Time.get_ticks_msec() * 0.001
			for j in 3:
				var ph := fmod(t * 0.6 + float(j) * 0.33 + chx * 0.01, 1.0)
				draw_circle(Vector2(chx + 3.5 + ph * 10.0, -r * 1.5 - ph * 22.0), 3.0 + ph * 5.0, Color(0.55, 0.55, 0.55, 0.6 * (1.0 - ph)))
	draw_rect(Rect2(r * 0.25, -r * 0.1, r * 0.5, r * 0.45), Color(0.25, 0.25, 0.28, alpha))
	for k in 3:
		draw_line(Vector2(r * 0.25, -r * 0.1 + k * r * 0.15), Vector2(r * 0.75, -r * 0.1 + k * r * 0.15), Color(0.4, 0.4, 0.42, alpha), 1.0)
	draw_rect(Rect2(-r * 0.8, -r * 0.3, r * 0.8, 6), col)


func _box(rect: Rect2, wall: Color, roof: Color, roof_h: float) -> void:
	draw_rect(rect, wall)
	draw_rect(rect, wall.darkened(0.4), false, 1.5)
	var pts := PackedVector2Array([
		rect.position + Vector2(-4, 0),
		Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y - roof_h),
		rect.position + Vector2(rect.size.x + 4, 0),
	])
	draw_colored_polygon(pts, roof)


func _flag(top: Vector2, col: Color) -> void:
	draw_line(top, top + Vector2(0, 22), Color(0.3, 0.2, 0.1), 2.0)
	draw_colored_polygon(PackedVector2Array([top, top + Vector2(12, 4), top + Vector2(0, 8)]), col)
