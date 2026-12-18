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
	heal_rate = float(def.get("heal", 0.0))
	convert_time = float(def.get("convert", 0.0))
	auto_convert = t != GameData.PLAYER
	scan_timer = randf() * 0.5


func is_villager() -> bool:
	return cls == "villager"


func is_idle() -> bool:
	return state == State.IDLE


func is_religious() -> bool:
	return cls == "religious"


# ---------------------------------------------------------------- Órdenes

func order_move(p: Vector2, aggressive: bool = false) -> void:
	state = State.MOVE
	move_target = p
	target = null
	attack_move = aggressive


func order_attack(e) -> void:
	if not Entity.alive(e):
		return
	if (is_religious() and not (e is Unit)) or (e is Building and bool(e.def.get("invulnerable", false))):
		# No se puede atacar: acercarse hasta el borde del objetivo (no contra su centro) y quedarse quieto.
		var away: Vector2 = position - e.position
		var dir := away.normalized() if away.length() > 0.01 else Vector2.RIGHT
		order_move(e.position + dir * (float(e.radius) + radius + 10.0))
		return
	convert_progress = 0.0
	state = State.ATTACK
	target = e
	attack_move = false


func order_gather(r) -> void:
	if r == null or r.dead:
		return
	if not is_villager():
		order_move(r.position)
		return
	if carry > 0.0 and carry_type != r.res_type:
		carry = 0.0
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
	target = b
	state = State.BUILD


func stop() -> void:
	state = State.IDLE
	target = null
	attack_move = false


# ---------------------------------------------------------------- Bucle

func _process(delta: float) -> void:
	if dead:
		return
	var before := position
	cd_timer = maxf(0.0, cd_timer - delta)
	hit_flash = maxf(0.0, hit_flash - delta)
	attack_anim = maxf(0.0, attack_anim - delta)
	scan_timer -= delta
	match state:
		State.IDLE:
			_do_idle()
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
	var moved := position - before
	is_walking = moved.length_squared() > 0.04 * delta * 60.0
	if is_walking:
		anim += delta
		if absf(moved.x) > 0.05:
			facing = signf(moved.x)


func _on_damaged(attacker) -> void:
	if not Entity.alive(attacker):
		return
	if is_villager():
		return
	if is_religious() and (not auto_convert or not (attacker is Unit)):
		return
	if state == State.IDLE or (state == State.MOVE and attack_move):
		order_attack(attacker)


func _scan_for_enemy() -> bool:
	if scan_timer > 0.0:
		return false
	scan_timer = 0.4
	if is_religious() and not auto_convert:
		return false
	var e = world.find_enemy_near(team, position, sight, is_religious())
	if e != null:
		target = e
		state = State.ATTACK
		return true
	return false


func _do_idle() -> void:
	if not is_villager():
		_scan_for_enemy()


func _do_move(delta: float) -> void:
	if attack_move and _scan_for_enemy():
		return
	if _step_to(move_target, delta, 6.0):
		state = State.IDLE


func _do_attack(delta: float) -> void:
	if Entity.alive(target) and target.team == team:
		target = null
	if not Entity.alive(target):
		target = null
		state = State.MOVE if attack_move else State.IDLE
		return
	if _in_reach(target, attack_range):
		var tx: float = target.position.x
		if absf(tx - position.x) > 1.0:
			facing = signf(tx - position.x)
		if cd_timer <= 0.0:
			_strike(target)
	else:
		_step_to(target.position, delta, 0.0, target)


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
	var dmg: float = atk * GameData.damage_mult(cls, tcls)
	if attack_range > 40.0:
		world.spawn_projectile(self, e, dmg, cls == "siege")
		world.sound_at(Sfx.attack_sound(kind, cls, epoch_tier, true), position)
	else:
		world.sound_at(Sfx.attack_sound(kind, cls, epoch_tier, false), position)
		e.take_damage(dmg, self)


func _do_gather(delta: float) -> void:
	if target == null or not is_instance_valid(target) or target.dead:
		target = world.find_resource(gather_type, last_res_pos, 500.0, team)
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
	var d = world.nearest_dropoff(team, position)
	if d == null:
		state = State.IDLE
		return
	if _in_reach(d, 4.0):
		world.add_res(team, carry_type, carry)
		carry = 0.0
		_resume_gathering()
	else:
		_step_to(d.position, delta, 0.0, d)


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
func _step_to(dest: Vector2, delta: float, tolerance: float, ignore = null) -> bool:
	var to := dest - position
	var d := to.length()
	if d <= tolerance + 0.5:
		return true
	var dir := to / d
	dir = world.avoid_buildings(self, dir, ignore)
	position += dir * minf(speed * delta, d - tolerance)
	position = world.clamp_pos(position)
	return false


func _separate(delta: float) -> void:
	var push := Vector2.ZERO
	for o in world.units_near(position):
		if o == self or o.dead:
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
