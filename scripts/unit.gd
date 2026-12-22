class_name Unit
extends Entity
## Unidad móvil: aldeanos (recolectan y construyen), militares (combaten)
## y religiosos (curan a los aliados y convierten enemigos).

enum State { IDLE, MOVE, ATTACK, GATHER, RETURN, BUILD }

var state: int = State.IDLE
var speed := 70.0
var atk := 5.0
var attack_range := 6.0
var cooldown := 1.0
var cd_timer := 0.0
var sight := 180.0
var epoch_tier := 0

var move_target := Vector2.ZERO
var attack_move := false
var target = null
var carry_type := ""
var carry := 0.0
var gather_type := ""
var last_res_pos := Vector2.ZERO

var scan_timer := 0.0
var anim := 0.0
var work_anim := 0.0
var attack_anim := 0.0
var facing := 1.0
var sfx_timer := 0.0
var is_walking := false
# Religiosos
var heal_rate := 0.0
var convert_time := 0.0
var convert_progress := 0.0
var auto_convert := false
var heal_timer := 0.0
var heal_fx_pos := Vector2.ZERO
var heal_fx_t := 0.0
# Rutas (ver pathfinder.gd)
var nav_path := PackedVector2Array()
var nav_i := 0
var nav_dest := Vector2.ZERO
var nav_pending := false
var nav_req_id := 0
var nav_timer := 0.0
var nav_force := false
var nav_stuck_t := 0.0
var nav_stuck_ref := Vector2.ZERO
var nav_last_t := -10.0
## Hasta este instante de juego ignora los troncos (salir de un bosque donde se ha atascado).
var nav_ghost_until := -1.0
var nav_ghost_pos := Vector2.ZERO
## Destino (celda de 32 px) sin ruta posible: no se vuelve a pedir hasta nav_fail_until.
var nav_fail_cell := Vector2i(-9999, -9999)
var nav_fail_until := -1.0
## Seguro de llegada: la unidad cerca del destino sin avanzar da la orden por cumplida.
var near_t := 0.0
var near_ref := Vector2.ZERO
## La IA ignora esta unidad (pruebas dirigidas del autotest).
var ai_ignore := false
## Barco (cls "naval" o "fishing"): se mueve por el agua con world.nav_sea y nunca pisa tierra.
var is_ship := false
## Aeronave (cls "air"): vuela en línea recta sobre tierra, mar, árboles y edificios.
var is_air := false
## Aeronaves: se queda quieta en el aire (helicóptero, nodriza); las demás no paran nunca y atacan dando pasadas.
var hover := false
## Altura de vuelo en metros (solo la usa la vista).
var alt := 0.0
var fly_dir := Vector2.RIGHT
## Punto alrededor del que espera dando vueltas (INF = donde esté).
var fly_home := Vector2.INF
## Aviones: ya ha pasado sobre el objetivo y se aleja para dar la vuelta.
var fly_out := false
## Suspendidas: menor distancia al destino alcanzada en este viaje.
var fly_best := INF
var repair_t := 0.0
## Los barcos con papel de bombardeo (galeón, fragata, crucero) hacen daño de asedio contra todo.
var bombard := false
## Objetivo abandonado (inalcanzable) y hasta cuándo no se vuelve a elegir.
var bad_target = null
var bad_until := -1.0
## Barcos: punto de agua más cercano al objetivo de tierra (se recalcula de vez en cuando).
var sea_goal := Vector2.INF
var sea_goal_ref = null
var sea_goal_t := -10.0
## Comida entregada en total (pesca; lo usa el autotest).
var delivered := 0.0


func setup(w, t: int, k: String) -> void:
	world = w
	team = t
	kind = k
	def = GameData.UNITS[k]
	max_hp = float(def["hp"])
	hp = max_hp
	speed = float(def["speed"])
	atk = float(def["atk"])
	attack_range = float(def["range"])
	cooldown = float(def["cd"])
	armor = float(def["armor"])
	radius = float(def["radius"])
	sight = float(def["sight"])
	cls = String(def["cls"])
	epoch_tier = int(def["epoch"])
	is_ship = cls == "naval" or cls == "fishing"
	is_air = cls == "air"
	hover = bool(def.get("hover", false))
	alt = float(def.get("alt", 0.0))
	fly_dir = Vector2.from_angle(randf() * TAU)
	bombard = bool(def.get("bombard", false))
	heal_rate = float(def.get("heal", 0.0))
	convert_time = float(def.get("convert", 0.0))
	auto_convert = not w.is_human(t)
	scan_timer = randf() * 0.5


func is_villager() -> bool:
	return cls == "villager"


func is_idle() -> bool:
	return state == State.IDLE


func is_religious() -> bool:
	return cls == "religious"


func is_fishing() -> bool:
	return cls == "fishing"


## ¿Puede esta unidad estar en p? Los barcos solo en agua; las de tierra, en todo menos agua profunda.
func _can_stand(p: Vector2) -> bool:
	if is_air:
		return true
	var w: int = world.water_at(p)
	return w > 0 if is_ship else w != 2


## Saca a la unidad de un medio que no es el suyo (nacimiento, empujones, conversión).
func _fix_position() -> void:
	if not _can_stand(position):
		position = world.nearest_water(position) if is_ship else world.nearest_land(position)


# ---------------------------------------------------------------- Órdenes

func order_move(p: Vector2, aggressive: bool = false) -> void:
	_nav_clear()
	state = State.MOVE
	move_target = world.clamp_pos(p) if is_air else world.reachable_point(p, radius, is_ship)
	fly_home = move_target
	fly_best = INF
	fly_out = false
	near_t = 0.0
	target = null
	attack_move = aggressive


func order_attack(e) -> void:
	if not Entity.alive(e):
		return
	if not world.can_attack(self, e):
		# Otro medio o sigilo: se acerca hasta donde llegue (un submarino sin detectar no se puede ordenar)
		if not (e is Unit and e.kind == "submarino"):
			order_move(e.position)
		return
	if (is_religious() and not (e is Unit)) or (e is Building and bool(e.def.get("invulnerable", false))):
		# No se puede atacar: acercarse hasta el borde del objetivo (no contra su centro) y quedarse quieto.
		var away: Vector2 = position - e.position
		var dir := away.normalized() if away.length() > 0.01 else Vector2.RIGHT
		order_move(e.position + dir * (float(e.radius) + radius + 10.0))
		return
	_nav_clear()
	convert_progress = 0.0
	state = State.ATTACK
	target = e
	attack_move = false
	fly_out = false
	fly_home = e.position   # los aviones esperan donde han combatido


func order_gather(r) -> void:
	if r == null or r.dead:
		return
	if not ((is_villager() and not r.is_fish) or (is_fishing() and r.is_fish)):
		order_move(r.position)
		return
	if carry > 0.0 and carry_type != r.res_type:
		carry = 0.0
	_nav_clear()
	gather_type = r.res_type
	target = r
	last_res_pos = r.position
	state = State.GATHER


func order_build(b) -> void:
	if not Entity.alive(b):
		return
	if not is_villager():
		order_move(b.position)
		return
	_nav_clear()
	target = b
	state = State.BUILD


func stop() -> void:
	_nav_clear()
	fly_home = position
	state = State.IDLE
	target = null
	attack_move = false


# ---------------------------------------------------------------- Bucle

func _process(delta: float) -> void:
	if dead:
		return
	if world.replica:
		_replica_process(delta)
		return
	var before := position
	cd_timer = maxf(0.0, cd_timer - delta)
	hit_flash = maxf(0.0, hit_flash - delta)
	attack_anim = maxf(0.0, attack_anim - delta)
	scan_timer -= delta
	match state:
		State.IDLE:
			_do_idle()
			if is_air:
				_fly_idle(delta)
		State.MOVE:
			_do_move(delta)
		State.ATTACK:
			if is_religious():
				_do_convert(delta)
			else:
				_do_attack(delta)
		State.GATHER:
			_do_gather(delta)
		State.RETURN:
			_do_return(delta)
		State.BUILD:
			_do_build(delta)
	if is_religious():
		_heal_nearby(delta)
	_separate(delta)
	_fix_position()
	var moved := position - before
	is_walking = moved.length_squared() > 0.04 * delta * 60.0
	if is_walking:
		anim += delta
		if absf(moved.x) > 0.05:
			facing = signf(moved.x)


## Réplica (invitado): interpola entre las posiciones recibidas y anima como la unidad original.
## rp_from/rp_to/rp_t/rp_dur los fija `Replica.apply_unit` en cada instantánea.
var rp_from := Vector2.ZERO
var rp_to := Vector2.ZERO
var rp_t := 1.0
var rp_dur := 0.1


func _replica_process(delta: float) -> void:
	cd_timer = 0.0
	hit_flash = maxf(0.0, hit_flash - delta)
	attack_anim = maxf(0.0, attack_anim - delta)
	heal_fx_t = maxf(0.0, heal_fx_t - delta)
	var before := position
	if rp_t < 1.0:
		rp_t = minf(1.0, rp_t + delta / rp_dur)
		position = rp_from.lerp(rp_to, rp_t)
	if is_walking:
		anim += delta
		var mx := position.x - before.x
		if absf(mx) > 0.02:
			facing = signf(mx)
	elif state == State.GATHER or state == State.BUILD:
		work_anim += delta


func _on_damaged(attacker) -> void:
	if not Entity.alive(attacker):
		return
	if is_villager() or is_fishing():
		return
	if is_religious() and (not auto_convert or not (attacker is Unit)):
		return
	if not world.can_attack(self, attacker):
		return
	if state == State.IDLE or (state == State.MOVE and attack_move):
		# A las aeronaves solo se les responde si están a tiro: perseguirlas detendría la marcha.
		if attacker is Unit and attacker.is_air and not is_air and not _in_reach(attacker, attack_range):
			return
		var marching := state == State.MOVE
		var post := fly_home
		order_attack(attacker)
		attack_move = marching   # al acabar, sigue hacia donde iba
		fly_home = post


func _scan_for_enemy() -> bool:
	if scan_timer > 0.0:
		return false
	scan_timer = 0.4
	if is_religious() and not auto_convert:
		return false
	var e = world.find_enemy_near(team, position, sight, is_religious(), self)
	if e != null:
		target = e
		state = State.ATTACK
		return true
	return false


func _do_idle() -> void:
	if not is_villager() and not is_fishing():
		_scan_for_enemy()


func _do_move(delta: float) -> void:
	if attack_move and _scan_for_enemy():
		return
	if is_air:
		# El margen de los aviones supera su radio de giro: con menos podrían dar vueltas al destino sin llegar.
		var arrived := _fly_to(move_target, delta, 6.0 if hover else maxf(70.0, _turn_radius() * 1.3))
		if hover and not arrived:
			# En grupo se empujan y no caben todas en el punto: si deja de acercarse durante 1 s, ha llegado.
			var left := position.distance_to(move_target)
			if left < fly_best - 1.0:
				fly_best = left
				near_t = 0.0
			else:
				near_t += delta
				arrived = near_t >= 1.0
		if arrived:
			state = State.IDLE
			near_t = 0.0
		return
	if _step_to(move_target, delta, 6.0):
		state = State.IDLE
		return
	# Seguro: junto al destino (empujada por un tronco o un edificio) y sin avanzar ~1 s -> orden cumplida
	if position.distance_to(move_target) < radius + World.TRUNK_R + 10.0:
		if near_t <= 0.0:
			near_ref = position
		near_t += delta
		if near_t >= 1.0:
			if position.distance_to(near_ref) < 8.0:
				state = State.IDLE
			near_t = 0.0
	else:
		near_t = 0.0


func _do_attack(delta: float) -> void:
	if Entity.alive(target) and target.team == team:
		target = null
	if not Entity.alive(target):
		target = null
		state = State.MOVE if attack_move else State.IDLE
		return
	if not world.can_attack(self, target):
		_drop_target()
		return
	if is_air and not hover:
		_do_pass(delta)
		return
	if _in_reach(target, attack_range):
		var tx: float = target.position.x
		if absf(tx - position.x) > 1.0:
			facing = signf(tx - position.x)
		if cd_timer <= 0.0:
			_strike(target)
	elif is_air:
		_fly_to(target.position, delta, 0.0)
	elif target is Unit and target.is_air and (not target.hover or world.water_at(target.position) == 2):
		_drop_target()   # nadie alcanza corriendo a un avión: solo se le dispara si pasa cerca
	elif is_ship:
		_chase_by_sea(delta)
	elif target is Unit and target.is_ship:
		_drop_target()   # tierra no persigue barcos: solo dispara a los que están al alcance
	elif world.on_islet(target.position):
		_approach_islet(delta)
	else:
		_step_to(target.position, delta, 0.0, target)


# ---------------------------------------------------------------- Vuelo

## Radio de giro (px) de los aviones.
func _turn_radius() -> float:
	return speed / float(def.get("turn", 2.0))


## Avanza hacia dest sin obstáculos. Las aeronaves que no se quedan quietas giran poco a poco (turn, rad/s).
## Devuelve true al llegar (a tolerance o menos).
func _fly_to(dest: Vector2, delta: float, tolerance: float) -> bool:
	var to := dest - position
	var d := to.length()
	if d <= tolerance + 0.5:
		return true
	if hover:
		position += to / d * minf(speed * delta, d)
	else:
		fly_dir = fly_dir.rotated(clampf(fly_dir.angle_to(to), -1.0, 1.0) * float(def.get("turn", 2.0)) * delta)
		position += fly_dir * speed * delta
	position = world.clamp_pos(position)
	return false


## Espera: los aviones dan vueltas alrededor de su punto; cerca de un Aeródromo propio, todas se reparan.
func _fly_idle(delta: float) -> void:
	if state != State.IDLE:
		return   # acaba de encontrar un enemigo
	if fly_home.x == INF:
		fly_home = position
	if not hover:   # las suspendidas se quedan donde están
		var rel := position - fly_home
		var ring: float = _turn_radius() * 1.25
		var ahead := rel.normalized().rotated(0.7) if rel.length() > 1.0 else fly_dir
		_fly_to(fly_home + ahead * ring, delta, 0.0)
	repair_t -= delta
	if repair_t <= 0.0:
		repair_t = 1.0
		if hp < max_hp and world.near_aerodrome(team, position):
			hp = minf(max_hp, hp + world.AIR_REPAIR)


## Ataque en pasadas: se lanza hacia el objetivo, dispara cuando lo tiene delante, lo sobrevuela, se aleja y vuelve.
func _do_pass(delta: float) -> void:
	var to: Vector2 = target.position - position
	var d := to.length()
	var away: float = _turn_radius() * 2.2
	if fly_out:
		_fly_to(position + fly_dir * 100.0, delta, 0.0)
		# En el borde del mapa no hay sitio para alejarse más: da la vuelta ya.
		if d > away or world.clamp_pos(position + fly_dir * 20.0).distance_to(position) < 12.0:
			fly_out = false
	else:
		_fly_to(target.position, delta, 0.0)
		# Demasiado cerca y de lado no puede encararlo (daría vueltas sin fin): se aleja y vuelve.
		if d < 26.0 or (d < away and absf(fly_dir.angle_to(to)) > 1.0):
			fly_out = true
	if cd_timer <= 0.0 and _in_reach(target, attack_range) and (bombard or absf(fly_dir.angle_to(to)) < 0.7):
		_strike(target)


## Objetivo en un islote: a pie no se llega. Va a la orilla si desde allí lo alcanza; si no, lo deja.
func _approach_islet(delta: float) -> void:
	var shore: Vector2 = world.mainland_near(target.position)
	if shore.distance_to(target.position) - float(target.radius) > attack_range - 4.0 or position.distance_to(shore) < 20.0:
		if team == world.local_team:
			world.notify_once("islote", "A pie no se llega al islote: usa barcos, aviones o artillería de largo alcance.", 8.0)
		_drop_target()
		return
	_step_to(shore, delta, 0.0)


## Abandona el objetivo (inalcanzable) y no lo vuelve a elegir durante unos segundos.
func _drop_target() -> void:
	bad_target = target
	bad_until = world.elapsed + 6.0
	target = null
	state = State.MOVE if attack_move else State.IDLE


## Barcos: persigue solo por agua. Si el objetivo está en tierra va al agua más cercana y, si desde allí
## no lo alcanza, lo abandona.
func _chase_by_sea(delta: float) -> void:
	var goal: Vector2 = target.position
	if world.water_at(goal) == 0:
		goal = _sea_goal_for(target)
		if goal.x == INF or world.land_to_water(target.position) - float(target.radius) > attack_range + 8.0:
			_drop_target()
			return
		if position.distance_to(goal) < 14.0:
			_drop_target()   # ya está lo más cerca posible y no llega
			return
	_step_to(goal, delta, 0.0)


## Punto de agua más cercano al objetivo (cacheado 1 s).
func _sea_goal_for(e) -> Vector2:
	if sea_goal_ref != e or world.elapsed - sea_goal_t > 1.0:
		sea_goal_ref = e
		sea_goal_t = world.elapsed
		sea_goal = world.nearest_water(e.position)
	return sea_goal


## Conversión: el religioso "predica" junto al enemigo; al completarse, cambia de bando.
func _do_convert(delta: float) -> void:
	if not Entity.alive(target) or target.team == team or not (target is Unit):
		target = null
		convert_progress = 0.0
		state = State.MOVE if attack_move else State.IDLE
		return
	if _in_reach(target, attack_range):
		var tx: float = target.position.x
		if absf(tx - position.x) > 1.0:
			facing = signf(tx - position.x)
		convert_progress += delta
		attack_anim = 0.3
		var resist: float = float(GameData.CONVERT_RESIST.get(target.cls, 1.0))
		if convert_progress >= convert_time * resist:
			world.convert_unit(target, team)
			convert_progress = 0.0
			target = null
			state = State.IDLE
	else:
		convert_progress = maxf(0.0, convert_progress - delta * 0.5)
		_step_to(target.position, delta, 0.0, target)


func convert_fraction() -> float:
	if state != State.ATTACK or not Entity.alive(target) or convert_time <= 0.0:
		return 0.0
	var resist: float = float(GameData.CONVERT_RESIST.get(target.cls, 1.0))
	return clampf(convert_progress / (convert_time * resist), 0.0, 1.0)


## Curación pasiva: cada segundo cura al aliado herido más cercano dentro del alcance.
func _heal_nearby(delta: float) -> void:
	heal_fx_t = maxf(0.0, heal_fx_t - delta)
	heal_timer -= delta
	if heal_timer > 0.0 or (state == State.ATTACK and convert_progress > 0.0):
		return
	heal_timer = 1.0
	var best = null
	var bd := INF
	for u in world.units:
		if u.team != team or u.dead or u == self or u.hp >= u.max_hp:
			continue
		var up: Vector2 = u.position
		var d := position.distance_to(up)
		if d <= attack_range and d < bd:
			bd = d
			best = u
	if best != null:
		best.hp = minf(best.max_hp, best.hp + heal_rate)
		heal_fx_pos = best.position
		heal_fx_t = 0.6


func _strike(e) -> void:
	cd_timer = cooldown
	attack_anim = 0.25
	var tcls: String = e.cls
	var dmg: float = atk * GameData.damage_mult("siege" if bombard else cls, tcls)
	if e is Unit and e.is_air:
		dmg *= float(def.get("anti_air", 1.0))
	if def.has("vs"):
		dmg *= float(def["vs"].get(e.kind, 1.0))
	if attack_range > 40.0:
		world.spawn_projectile(self, e, dmg, cls == "siege" or bombard)
		world.sound_at(Sfx.attack_sound(kind, cls, epoch_tier, true), position)
	else:
		world.sound_at(Sfx.attack_sound(kind, cls, epoch_tier, false), position)
		e.take_damage(dmg, self)


func _do_gather(delta: float) -> void:
	if target == null or not is_instance_valid(target) or target.dead:
		target = world.find_resource(gather_type, last_res_pos, 500.0, team, is_fishing())
		if target == null:
			state = State.RETURN if carry > 0.0 else State.IDLE
		return
	if carry >= GameData.CARRY_MAX:
		state = State.RETURN
		return
	var rpos: Vector2 = target.position
	var rrad: float = target.radius
	if position.distance_to(rpos) <= rrad + radius + 4.0:
		last_res_pos = rpos
		carry_type = gather_type
		var rate: float = float(GameData.GATHER_RATE[gather_type]) * world.gather_mult(team)
		carry += target.take(rate * delta)
		work_anim += delta
		_work_sound(delta, "chop" if gather_type == "wood" else ("gather" if gather_type == "food" else "mine"), 0.9)
		facing = signf(rpos.x - position.x) if absf(rpos.x - position.x) > 1.0 else facing
	else:
		_step_to(rpos, delta, rrad + radius + 2.0)


func _do_return(delta: float) -> void:
	if carry <= 0.0:
		_resume_gathering()
		return
	var d = world.nearest_dropoff(team, position, carry_type, is_fishing())
	if d == null:
		state = State.IDLE
		return
	var goal: Vector2 = d.position
	var arrived := _in_reach(d, 4.0)
	if is_ship:
		# El puerto está en la orilla: el barco entrega desde el agua más cercana.
		goal = _sea_goal_for(d)
		arrived = _in_reach(d, 26.0) or position.distance_to(goal) < 20.0
	if arrived:
		world.add_res(team, carry_type, carry)
		delivered += carry
		carry = 0.0
		_resume_gathering()
	else:
		_step_to(goal, delta, 0.0, null if is_ship else d)


func _resume_gathering() -> void:
	if gather_type != "":
		state = State.GATHER
	else:
		state = State.IDLE


func _do_build(delta: float) -> void:
	if not Entity.alive(target) or target.complete:
		var next = world.find_construction(team, position, 320.0)
		if next != null:
			target = next
		else:
			target = null
			if gather_type != "":
				state = State.GATHER
			else:
				state = State.IDLE
		return
	if _in_reach(target, 5.0):
		target.add_progress(delta * world.build_mult(team))
		work_anim += delta
		_work_sound(delta, "hammer", 0.6)
	else:
		_step_to(target.position, delta, 0.0, target)


func _work_sound(delta: float, sound_name: String, every: float) -> void:
	sfx_timer += delta
	if sfx_timer >= every:
		sfx_timer = randf() * 0.2
		world.sound_at(sound_name, position)


# ---------------------------------------------------------------- Movimiento

func _in_reach(e, r: float) -> bool:
	var epos: Vector2 = e.position
	var erad: float = e.radius
	return position.distance_to(epos) - erad - radius <= r + 2.0


## Avanza hacia dest. Devuelve true al llegar (dentro de tolerance).
## Si hay obstáculos de por medio, sigue los puntos de una ruta (ver _nav_goal).
func _step_to(dest: Vector2, delta: float, tolerance: float, ignore = null) -> bool:
	var to := dest - position
	var d := to.length()
	if d <= tolerance + 0.5:
		return true
	var goal := dest
	if world.nav != null:
		goal = _nav_goal(dest, d, tolerance, ignore, delta)
	var spd := speed
	if not is_ship and world.water_at(position) == 1:
		spd *= 0.6   # vadear cuesta
	var total := minf(spd * delta, d - tolerance) if goal == dest else minf(spd * delta, goal.distance_to(position))
	# Subpasos de como mucho 6 px (un frame lento no atraviesa un tronco)
	var n := clampi(int(ceil(total / 6.0)), 1, 12)
	var sub := total / float(n)
	for i in n:
		var gto := goal - position
		var gd := gto.length()
		if gd < 0.01:
			break
		var dir := gto / gd
		var sk := Vector3.ZERO
		if not is_ship:
			sk = _tree_skip()
			dir = world.avoid_buildings(self, dir, ignore, Vector2(sk.x, sk.y), sk.z)
		var np := position + dir * minf(sub, gd)
		if not _can_stand(np):
			# Orilla: desliza por un eje o se detiene
			var nx := Vector2(np.x, position.y)
			var ny := Vector2(position.x, np.y)
			if absf(np.x - position.x) > 0.05 and _can_stand(nx):
				np = nx
			elif absf(np.y - position.y) > 0.05 and _can_stand(ny):
				np = ny
			else:
				break
		position = np
		if n > 1 and not is_ship:
			var pre := position
			position = world.push_out_of_trees(position, radius, Vector2(sk.x, sk.y), sk.z)
			if not _can_stand(position):
				position = pre
	position = world.clamp_pos(position)
	return false


# ---------------------------------------------------------------- Rutas

func _nav() -> Pathfinder:
	if is_ship:
		return world.nav_sea
	return world.nav if radius <= Pathfinder.BIG_RADIUS else world.nav_big


func _nav_clear() -> void:
	nav_path = PackedVector2Array()
	nav_i = 0
	nav_pending = false
	nav_req_id += 1
	nav_force = false
	nav_timer = 0.0


## Devuelve el punto al que apuntar: dest si el camino está despejado, o el siguiente punto de la ruta.
func _nav_goal(dest: Vector2, d: float, tolerance: float, ignore, delta: float) -> Vector2:
	var nav: Pathfinder = _nav()
	var now: float = world.elapsed
	nav_timer -= delta
	# Atasco: casi sin avanzar durante ~1,5 s -> recalcular
	if now - nav_last_t > 0.4:
		nav_stuck_t = 0.0
		nav_stuck_ref = position
	nav_last_t = now
	nav_stuck_t += delta
	if nav_stuck_t >= 1.5:
		if position.distance_to(nav_stuck_ref) < speed * 0.4 and d > tolerance + 30.0:
			nav_force = true
			# Solo si el bloqueo es un tronco con el que está en contacto hacia donde va: ese tronco, 0,5 s
			var gp := nav_path[nav_i] if nav_i < nav_path.size() else dest
			var tp: Vector2 = world.tree_in_contact(position, radius, (gp - position).normalized())
			if tp.x < INF:
				nav_ghost_pos = tp
				nav_ghost_until = now + 0.5
		nav_stuck_t = 0.0
		nav_stuck_ref = position
	var has_path := nav_i < nav_path.size()
	if has_path and dest.distance_to(nav_dest) > 160.0:
		_nav_clear()
		has_path = false
	if d > 48.0 and not nav_pending and (nav_timer <= 0.0 or nav_force):
		var drift := has_path and dest.distance_to(nav_dest) > 32.0
		var need := nav_force or drift
		if not need and not has_path:
			nav_timer = 0.25 + randf() * 0.1
			var skip := maxf(50.0, tolerance + 30.0)
			if ignore != null and is_instance_valid(ignore):
				skip = maxf(skip, float(ignore.radius) + 36.0)
			need = not nav.line_clear(position, dest, skip)
		var fcell := Vector2i(int(dest.x / 32.0), int(dest.y / 32.0))
		if need and fcell == nav_fail_cell and now < nav_fail_until:
			need = false
			nav_force = false
		if need:
			nav_force = false
			nav_pending = true
			nav_req_id += 1
			nav_timer = 0.5
			nav.request(self, nav_req_id, position, dest)
	if has_path:
		var wp := nav_path[nav_i]
		while position.distance_to(wp) < 12.0:
			nav_i += 1
			if nav_i >= nav_path.size():
				nav_path = PackedVector2Array()
				nav_i = 0
				nav_timer = 2.0   # sin nuevas rutas un rato: el último tramo es directo
				return dest
			wp = nav_path[nav_i]
		return wp
	return dest


## Respuesta del pathfinder (path vacío = sin ruta: se va recto).
func nav_receive(id: int, dest: Vector2, path: PackedVector2Array) -> void:
	if id != nav_req_id:
		return
	nav_pending = false
	if path.is_empty():
		nav_timer = 1.5
		nav_fail_cell = Vector2i(int(dest.x / 32.0), int(dest.y / 32.0))
		nav_fail_until = world.elapsed + 5.0
		return
	nav_path = path
	nav_i = 0
	nav_dest = dest
	nav_timer = 0.5
	# Salta los primeros puntos si ya se ven desde aquí
	var nav: Pathfinder = _nav()
	var look := mini(nav_path.size() - 1, 6)
	while look > 0:
		if nav.seg_free(position, nav_path[look]):
			nav_i = look
			break
		look -= 1


## Zona sin colisión con troncos: el leñador (de ida o vuelta) puede acercarse a su árbol entre los vecinos.
## Devuelve (x, y, radio); radio 0 = sin excepción.
func _tree_skip() -> Vector3:
	if world.elapsed < nav_ghost_until:
		return Vector3(nav_ghost_pos.x, nav_ghost_pos.y, 6.0)
	if gather_type == "wood" and target != null and is_instance_valid(target) and target is ResourceNode and not target.dead:
		return Vector3(target.position.x, target.position.y, 40.0)
	return Vector3.ZERO


func _separate(delta: float) -> void:
	var p0 := position
	var push := Vector2.ZERO
	for o in world.units_near(position):
		if o == self or o.dead or o.is_ship != is_ship or o.is_air != is_air:
			continue
		var diff: Vector2 = position - o.position
		var min_d: float = radius + o.radius
		var d2 := diff.length_squared()
		if d2 < min_d * min_d:
			if d2 < 0.01:
				diff = Vector2(randf() - 0.5, randf() - 0.5)
				d2 = maxf(diff.length_squared(), 0.0001)
			var d := sqrt(d2)
			push += diff / d * (min_d - d) * 0.5
	position += push * minf(1.0, delta * 10.0)
	if is_air:
		position = world.clamp_pos(position)
		return
	if is_ship:
		position = world.clamp_pos(position)
		if not _can_stand(position):
			position = p0
		return
	# Troncos: se empuja fuera (los edificios, a continuación, tienen la última palabra)
	var sk := _tree_skip()
	position = world.push_out_of_trees(position, radius, Vector2(sk.x, sk.y), sk.z)
	for b in world.buildings:
		var diff2: Vector2 = position - b.position
		var md: float = b.radius + radius
		if diff2.length_squared() < md * md:
			var dd := diff2.length()
			if dd < 0.01:
				diff2 = Vector2.DOWN
				dd = 1.0
			var bpos: Vector2 = b.position
			position = bpos + diff2 / dd * md
	position = world.clamp_pos(position)
	if not _can_stand(position):
		position = p0
