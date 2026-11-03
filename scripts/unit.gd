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
	if is_religious() and not (e is Unit):
		order_move(e.position)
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
	queue_redraw()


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
		best.queue_redraw()
		heal_fx_pos = best.position
		heal_fx_t = 0.6


func _strike(e) -> void:
	cd_timer = cooldown
	attack_anim = 0.25
	var tcls: String = e.cls
	var dmg: float = atk * GameData.damage_mult(cls, tcls)
	if attack_range > 40.0:
		world.spawn_projectile(self, e, dmg, cls == "siege")
		var snd := "bow"
		if cls == "siege":
			snd = "cannon" if epoch_tier >= 4 else "catapult"
		elif epoch_tier >= 4:
			snd = "cannon" if cls == "cavalry" or cls == "spear" else "shot"
		world.sound_at(snd, position)
	else:
		world.sound_at("hit", position)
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


# ---------------------------------------------------------------- Dibujo
# Las figuras se dibujan mirando a la derecha, a escala 1 (unos 30 px de alto),
# y se voltean y escalan con draw_set_transform según facing y el radio.

const SKIN_TONES := [Color(0.96, 0.8, 0.66), Color(0.86, 0.66, 0.5), Color(0.7, 0.5, 0.36), Color(0.55, 0.38, 0.26)]
const HAIR_TONES := [Color(0.18, 0.12, 0.08), Color(0.35, 0.22, 0.12), Color(0.12, 0.1, 0.1), Color(0.55, 0.4, 0.2)]
const OUTLINE := Color(0.08, 0.06, 0.05, 0.85)


func _look_seed() -> int:
	return get_instance_id() % 997


func _draw() -> void:
	var team_col: Color = GameData.TEAM_COLORS[team]
	var k := radius / 10.0
	# Sombra (sin voltear)
	draw_set_transform(Vector2(0, 3), 0.0, Vector2(1.0, 0.4))
	draw_circle(Vector2.ZERO, radius * (1.3 if cls == "cavalry" or cls == "siege" else 0.9), Color(0, 0, 0, 0.3))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_selection_ring()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(facing * k, k))
	if cls == "siege":
		if epoch_tier >= 4:
			_draw_artillery(team_col)
		else:
			_draw_catapult(team_col)
	elif cls == "religious":
		_draw_priest(team_col)
	elif cls == "cavalry" and epoch_tier >= 6:
		_draw_tank(team_col)
	elif cls == "cavalry":
		_draw_horse()
		_draw_person(team_col, Vector2(-1, -15), true)
	else:
		_draw_person(team_col, Vector2.ZERO, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if hit_flash > 0.0:
		draw_circle(Vector2(0, -12), radius * 1.1, Color(1, 1, 1, 0.35))
	if cls == "religious":
		_draw_religious_fx(team_col)
	var bar_y := -radius * 3.4 if cls != "cavalry" else -radius * 3.6
	_draw_health(bar_y, maxf(22.0, radius * 2.4))


## Persona: piernas, torso, brazos y cabeza con animación de caminar, trabajar y atacar.
func _draw_person(team_col: Color, origin: Vector2, mounted: bool) -> void:
	var seed_v := _look_seed()
	var skin: Color = SKIN_TONES[seed_v % SKIN_TONES.size()]
	var hair: Color = HAIR_TONES[(seed_v / 4) % HAIR_TONES.size()]
	var walk := sin(anim * 11.0) if is_walking and not mounted else 0.0
	var bob := absf(walk) * -0.8
	var o := origin + Vector2(0, bob)

	# Ropa según la época
	var tunic := team_col
	var pants := Color(0.36, 0.26, 0.16)
	var boots := Color(0.2, 0.14, 0.09)
	if cls == "villager":
		tunic = team_col.lerp(Color(0.75, 0.65, 0.45), 0.35)
		if epoch_tier >= 5:
			pants = Color(0.3, 0.3, 0.34)
	elif epoch_tier == 0:
		pants = Color(0.45, 0.32, 0.18)
		boots = skin.darkened(0.25)
	elif epoch_tier >= 6:
		# Uniforme de campaña con el color del equipo mezclado
		tunic = Color(0.36, 0.4, 0.26).lerp(team_col, 0.45)
		pants = Color(0.34, 0.37, 0.24)
		boots = Color(0.12, 0.1, 0.08)
	elif epoch_tier == 5:
		pants = Color(0.9, 0.88, 0.82)
		boots = Color(0.08, 0.08, 0.08)
	elif epoch_tier >= 2:
		pants = Color(0.3, 0.28, 0.3)

	# Piernas
	if not mounted:
		var hip_b := o + Vector2(-1.2, -9)
		var hip_f := o + Vector2(1.2, -9)
		var foot_b := o + Vector2(-1.5 - walk * 3.5, 0)
		var foot_f := o + Vector2(1.5 + walk * 3.5, 0)
		draw_line(hip_b, foot_b, pants.darkened(0.25), 3.2)
		draw_line(foot_b, foot_b + Vector2(2.4, 0), boots, 2.4)
		draw_line(hip_f, foot_f, pants, 3.2)
		draw_line(foot_f, foot_f + Vector2(2.4, 0), boots, 2.4)
	else:
		draw_line(o + Vector2(0, -9), o + Vector2(3, -3), pants, 3.2)
		draw_line(o + Vector2(3, -3), o + Vector2(2, 2), boots, 2.6)

	# Brazo trasero
	var sh_b := o + Vector2(-2.6, -17)
	var hand_b := o + Vector2(-3.5 + walk * 2.5, -10)
	if cls == "ranged":
		hand_b = o + Vector2(2.5, -15.5)
	draw_line(sh_b, hand_b, tunic.darkened(0.3), 2.6)
	draw_circle(hand_b, 1.3, skin.darkened(0.1))

	# Torso (túnica) con sombreado y cinturón
	var torso := PackedVector2Array([
		o + Vector2(-3.8, -18.5), o + Vector2(3.6, -18.5), o + Vector2(4.4, -8.0), o + Vector2(-4.6, -8.0)])
	draw_colored_polygon(torso, tunic)
	draw_colored_polygon(PackedVector2Array([
		o + Vector2(-3.8, -18.5), o + Vector2(-1.2, -18.5), o + Vector2(-1.6, -8.0), o + Vector2(-4.6, -8.0)]),
		tunic.darkened(0.2))
	if epoch_tier >= 2 and epoch_tier <= 4 and cls != "villager" and cls != "ranged":
		# Coraza metálica
		draw_colored_polygon(PackedVector2Array([
			o + Vector2(-3.2, -18), o + Vector2(3.2, -18), o + Vector2(3.6, -11), o + Vector2(-3.8, -11)]),
			Color(0.62, 0.64, 0.68) if epoch_tier == 2 else Color(0.78, 0.8, 0.84))
		draw_line(o + Vector2(0, -18), o + Vector2(0, -11), Color(0.45, 0.46, 0.5), 1.0)
	elif epoch_tier == 1 and cls != "villager":
		draw_line(o + Vector2(-3.6, -17), o + Vector2(3.8, -10), Color(0.7, 0.5, 0.25), 1.6)
	elif epoch_tier == 5 and cls != "villager":
		# Correajes blancos cruzados
		draw_line(o + Vector2(-3.4, -18), o + Vector2(3.8, -9.5), Color(0.95, 0.95, 0.92), 1.3)
		draw_line(o + Vector2(3.2, -18), o + Vector2(-4.0, -9.5), Color(0.95, 0.95, 0.92), 1.3)
	elif epoch_tier == 7 and cls != "villager":
		# Chaleco antibalas con parche del equipo
		draw_colored_polygon(PackedVector2Array([
			o + Vector2(-3.4, -18), o + Vector2(3.3, -18), o + Vector2(3.8, -10.5), o + Vector2(-3.9, -10.5)]),
			Color(0.22, 0.24, 0.2))
		draw_rect(Rect2(o + Vector2(0.6, -16.5), Vector2(2.4, 2.0)), team_col)
	draw_line(o + Vector2(-4.4, -9.2), o + Vector2(4.2, -9.2), Color(0.3, 0.2, 0.1), 1.6)
	var outline_pts := torso
	outline_pts.append(torso[0])
	draw_polyline(outline_pts, OUTLINE, 0.8)

	# Cuello y cabeza
	var head := o + Vector2(0.3, -22.5)
	draw_line(o + Vector2(0, -18.5), head + Vector2(0, 2.5), skin.darkened(0.1), 2.2)
	draw_circle(head, 3.9, skin)
	draw_arc(head, 3.9, 0.0, TAU, 16, OUTLINE, 0.7)
	# Pelo (por detrás y arriba)
	draw_colored_polygon(PackedVector2Array([
		head + Vector2(-4.0, 0.5), head + Vector2(-3.6, -2.6), head + Vector2(-1.0, -4.3),
		head + Vector2(2.4, -3.9), head + Vector2(3.6, -2.0), head + Vector2(0.5, -2.2), head + Vector2(-1.6, 1.5)]), hair)
	# Ojo, nariz y (si es de la Edad de Piedra) barba
	draw_circle(head + Vector2(2.2, -0.6), 0.55, Color(0.1, 0.08, 0.06))
	draw_line(head + Vector2(3.7, -0.2), head + Vector2(4.3, 0.9), skin.darkened(0.25), 0.9)
	if seed_v % 3 == 0 and cls != "villager":
		draw_arc(head + Vector2(0.8, 1.2), 2.6, 0.2, PI - 0.2, 8, hair, 1.4)
	_draw_headgear(head, team_col, hair)

	# Escudo (infantería pesada y lanceros) detrás del brazo delantero
	if (cls == "infantry" and epoch_tier >= 1 and epoch_tier <= 4) or (cls == "spear" and epoch_tier <= 3):
		var sc := o + Vector2(4.5, -12.5)
		draw_circle(sc, 4.6, Color(0.5, 0.33, 0.16) if epoch_tier < 2 else Color(0.55, 0.56, 0.6))
		draw_arc(sc, 4.6, 0.0, TAU, 16, team_col, 1.6)
		draw_circle(sc, 1.1, Color(0.8, 0.75, 0.5))

	# Brazo delantero con arma o herramienta
	_draw_front_arm(o, skin, tunic, team_col, walk)


func _draw_front_arm(o: Vector2, skin: Color, tunic: Color, team_col: Color, walk: float) -> void:
	var sh := o + Vector2(2.4, -17)
	var swing := attack_anim > 0.0
	var working := state == State.GATHER or state == State.BUILD
	var wood := Color(0.48, 0.32, 0.16)
	var metal := Color(0.78, 0.8, 0.84)
	if epoch_tier >= 4 and (cls == "ranged" or (cls == "infantry" and epoch_tier >= 5) or (cls == "spear" and epoch_tier >= 6)):
		_draw_firearm(o, sh, skin, tunic)
		return
	if cls == "cavalry" and epoch_tier >= 4:
		# Sable
		var hand5 := sh + Vector2(4, -1) if not swing else sh + Vector2(5, 2)
		draw_line(sh, hand5, tunic.darkened(0.1), 2.6)
		draw_circle(hand5, 1.4, skin)
		var blade_dir := Vector2(0.35, -1).normalized() if not swing else Vector2(1, 0.25).normalized()
		var tipb := hand5 + blade_dir * 12.0
		draw_line(hand5, hand5 + (tipb - hand5) * 0.5 + blade_dir.orthogonal() * -0.8, metal, 1.5)
		draw_line(hand5 + (tipb - hand5) * 0.5 + blade_dir.orthogonal() * -0.8, tipb, metal, 1.3)
		draw_line(hand5 + blade_dir.orthogonal() * 1.6, hand5 - blade_dir.orthogonal() * 1.6, Color(0.85, 0.7, 0.3), 1.4)
		return
	if cls == "spear" and epoch_tier == 4:
		# Pica muy larga
		var hand6 := sh + Vector2(4, 3)
		draw_line(sh, hand6, tunic.darkened(0.1), 2.6)
		draw_circle(hand6, 1.4, skin)
		var pdir := Vector2(1, -0.8).normalized() if not swing else Vector2(1, -0.15).normalized()
		draw_line(hand6 - pdir * 10.0, hand6 + pdir * 22.0, wood, 1.6)
		draw_colored_polygon(PackedVector2Array([hand6 + pdir * 22.0 + pdir.orthogonal() * 1.3, hand6 + pdir * 26.0,
			hand6 + pdir * 22.0 - pdir.orthogonal() * 1.3]), metal)
		return
	match cls:
		"villager":
			var a := sin(work_anim * 9.0) * 1.1 if working else 0.3 - walk * 0.4
			var hand := sh + Vector2(5.5, 0).rotated(0.9 - a)
			draw_line(sh, hand, tunic.darkened(0.1), 2.6)
			draw_circle(hand, 1.4, skin)
			if working or carry <= 0.0:
				var tip := hand + Vector2(0, -8).rotated(-a * 0.8 + 0.4)
				draw_line(hand, tip, wood, 1.6)
				if gather_type == "wood" or state == State.BUILD:
					draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(3, 0.5), tip + Vector2(2.4, 3)]), metal)
				else:
					draw_line(tip + Vector2(-2.5, 1), tip + Vector2(2.8, -0.5), metal, 1.4)
			if carry > 0.0:
				var rc: Color = GameData.RES_COLORS.get(carry_type, Color.WHITE)
				draw_rect(Rect2(o + Vector2(-8, -17), Vector2(4.5, 6)), rc)
				draw_rect(Rect2(o + Vector2(-8, -17), Vector2(4.5, 6)), OUTLINE, false, 0.6)
		"infantry":
			var ang := -1.6 if not swing else 0.2
			var hand2 := sh + Vector2(5, 0).rotated(0.8 + (0.0 if not swing else -0.6))
			draw_line(sh, hand2, tunic.darkened(0.1), 2.6)
			draw_circle(hand2, 1.4, skin)
			if epoch_tier == 0:
				# Garrote
				var tip2 := hand2 + Vector2(9, 0).rotated(ang)
				draw_line(hand2, tip2, wood, 2.4)
				draw_circle(tip2, 2.0, wood.darkened(0.15))
			else:
				var tip3 := hand2 + Vector2(11, 0).rotated(ang)
				draw_line(hand2, tip3, metal, 1.8)
				draw_line(hand2 + Vector2(-1.5, 1.5).rotated(ang + 1.6), hand2 + Vector2(1.5, -1.5).rotated(ang + 1.6), Color(0.6, 0.5, 0.2), 1.6)
		"spear":
			var push := 4.0 if swing else 0.0
			var hand3 := sh + Vector2(4 + push * 0.5, 3)
			draw_line(sh, hand3, tunic.darkened(0.1), 2.6)
			draw_circle(hand3, 1.4, skin)
			var dir := Vector2(1, -0.55).normalized() if not swing else Vector2(1, -0.1).normalized()
			draw_line(hand3 - dir * 9.0, hand3 + dir * 14.0, wood, 1.6)
			var head_p := hand3 + dir * 14.0
			draw_colored_polygon(PackedVector2Array([head_p + dir.orthogonal() * 1.5, head_p + dir * 4.0, head_p - dir.orthogonal() * 1.5]), metal)
		"ranged":
			var bow_c := o + Vector2(6.5, -15.5)
			draw_line(sh, bow_c, tunic.darkened(0.1), 2.6)
			draw_circle(bow_c, 1.4, skin)
			if kind == "hondero":
				var spin := anim * 4.0 + attack_anim * 30.0
				draw_line(bow_c, bow_c + Vector2(4, 0).rotated(spin), Color(0.4, 0.3, 0.2), 1.0)
				draw_circle(bow_c + Vector2(4, 0).rotated(spin), 1.2, Color(0.5, 0.5, 0.5))
			elif kind == "ballestero":
				draw_line(bow_c + Vector2(-4, 0), bow_c + Vector2(6, 0), wood, 2.0)
				draw_arc(bow_c + Vector2(4, 0), 5.0, -PI * 0.5, PI * 0.5, 8, metal, 1.4)
			else:
				draw_arc(bow_c, 8.0, -PI * 0.42, PI * 0.42, 12, wood, 1.6)
				var pull := -3.0 if not swing else 0.0
				draw_line(bow_c + Vector2(8, 0).rotated(-PI * 0.42), bow_c + Vector2(pull, 0), Color(0.9, 0.9, 0.85), 0.6)
				draw_line(bow_c + Vector2(8, 0).rotated(PI * 0.42), bow_c + Vector2(pull, 0), Color(0.9, 0.9, 0.85), 0.6)
			# Carcaj a la espalda
			draw_line(o + Vector2(-4, -19), o + Vector2(-2, -11), Color(0.45, 0.28, 0.12), 2.2)
		"cavalry":
			var lance_dir := Vector2(1, -0.7).normalized() if not swing else Vector2(1, 0.05).normalized()
			var hand4 := sh + Vector2(4, 2)
			draw_line(sh, hand4, tunic.darkened(0.1), 2.6)
			draw_circle(hand4, 1.4, skin)
			draw_line(hand4 - lance_dir * 6.0, hand4 + lance_dir * 18.0, wood, 1.8)
			draw_colored_polygon(PackedVector2Array([
				hand4 + lance_dir * 18.0 + lance_dir.orthogonal() * 1.4, hand4 + lance_dir * 22.0,
				hand4 + lance_dir * 18.0 - lance_dir.orthogonal() * 1.4]), metal)
			if epoch_tier >= 3:
				draw_colored_polygon(PackedVector2Array([
					hand4 + lance_dir * 12.0, hand4 + lance_dir * 16.0, hand4 + lance_dir * 13.0 + Vector2(0, 4)]), team_col)


func _draw_headgear(head: Vector2, team_col: Color, hair: Color) -> void:
	if cls == "villager":
		# Gorro de tela
		draw_colored_polygon(PackedVector2Array([
			head + Vector2(-4.2, -1.2), head + Vector2(-2.5, -4.6), head + Vector2(2.6, -4.6), head + Vector2(4.2, -1.6)]),
			Color(0.62, 0.5, 0.3))
		return
	match epoch_tier:
		0:
			# Cinta de cuero con pluma
			draw_line(head + Vector2(-4, -1.8), head + Vector2(3.9, -1.8), team_col, 1.4)
			if cls == "ranged":
				draw_line(head + Vector2(-3.5, -2), head + Vector2(-6, -7), Color(0.95, 0.95, 0.9), 1.2)
		1:
			# Casco de bronce con cresta
			draw_arc(head + Vector2(0, -0.4), 4.3, PI, TAU, 12, Color(0.78, 0.55, 0.25), 2.6)
			draw_line(head + Vector2(-3.5, -4.8), head + Vector2(3, -4.8), team_col, 2.0)
		2:
			# Casco cónico de hierro con nasal
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-4.3, -1.0), head + Vector2(0, -7.0), head + Vector2(4.3, -1.0)]), Color(0.6, 0.62, 0.66))
			draw_line(head + Vector2(3.0, -1.2), head + Vector2(3.0, 1.6), Color(0.6, 0.62, 0.66), 1.2)
		4:
			# Morrión con cresta y ala curva
			var steel := Color(0.74, 0.76, 0.8)
			draw_arc(head + Vector2(0, -1.0), 3.8, PI, TAU, 12, steel, 3.2)
			draw_line(head + Vector2(-6.0, -0.4), head + Vector2(6.0, -0.4), steel, 1.4)
			draw_line(head + Vector2(-2.5, -5.6), head + Vector2(2.5, -5.6), steel, 1.8)
			draw_line(head + Vector2(-4.5, -6.5), head + Vector2(-6.5, -9.0), team_col, 1.4)
		5:
			# Chacó alto con penacho
			draw_rect(Rect2(head + Vector2(-3.4, -10.0), Vector2(6.8, 8.2)), Color(0.1, 0.1, 0.14))
			draw_line(head + Vector2(-3.4, -3.0), head + Vector2(3.4, -3.0), team_col, 1.4)
			draw_line(head + Vector2(0.5, -1.8), head + Vector2(5.0, -1.4), Color(0.1, 0.1, 0.12), 1.2)
			draw_circle(head + Vector2(0, -11.0), 1.6, Color(0.95, 0.95, 0.92))
		6:
			# Casco de acero de campaña
			var olive := Color(0.33, 0.37, 0.24)
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-5.2, -0.6), head + Vector2(-3.8, -4.4), head + Vector2(0, -5.6),
				head + Vector2(3.8, -4.4), head + Vector2(5.2, -0.6)]), olive)
			draw_line(head + Vector2(2.2, -0.2), head + Vector2(1.6, 3.2), Color(0.2, 0.18, 0.12), 0.8)
		7:
			# Casco moderno con gafas
			var dk := Color(0.24, 0.26, 0.2)
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-4.6, 0.2), head + Vector2(-4.0, -4.2), head + Vector2(0, -5.4),
				head + Vector2(4.2, -4.0), head + Vector2(4.6, -1.0)]), dk)
			draw_line(head + Vector2(0.6, -2.4), head + Vector2(4.4, -2.4), Color(0.2, 0.55, 0.65), 1.6)
			draw_line(head + Vector2(-3.8, -3.6), head + Vector2(-2.0, -8.0), Color(0.1, 0.1, 0.1), 0.6)
		_:
			# Yelmo con penacho
			draw_rect(Rect2(head + Vector2(-4.3, -4.8), Vector2(8.6, 6.2)), Color(0.8, 0.82, 0.86))
			draw_line(head + Vector2(0.5, -0.8), head + Vector2(4.3, -0.8), Color(0.15, 0.15, 0.18), 1.2)
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-1, -4.8), head + Vector2(-6, -9), head + Vector2(-2, -6.5), head + Vector2(1, -4.8)]), team_col)


## Efectos del religioso: rayo de conversión pulsante y "+" verde al curar.
func _draw_religious_fx(team_col: Color) -> void:
	var frac := convert_fraction()
	if frac > 0.0 and Entity.alive(target):
		var tp: Vector2 = target.position - position + Vector2(0, -14)
		var src := Vector2(6 * facing, -26) * (radius / 10.0)
		var pulse := 0.5 + 0.5 * sin(anim * 10.0 + frac * 20.0)
		var c := Color(1.0, 0.95, 0.6).lerp(team_col, frac)
		c.a = 0.35 + 0.4 * pulse
		draw_line(src, tp, c, 2.0 + 2.0 * frac)
		draw_arc(tp, 10.0 + 4.0 * pulse, 0.0, TAU * frac, 24, c, 2.0)
	if heal_fx_t > 0.0:
		var hp_pos := heal_fx_pos - position + Vector2(0, -34 - (0.6 - heal_fx_t) * 20.0)
		var gc := Color(0.4, 1.0, 0.4, heal_fx_t / 0.6)
		draw_line(hp_pos + Vector2(-4, 0), hp_pos + Vector2(4, 0), gc, 2.5)
		draw_line(hp_pos + Vector2(0, -4), hp_pos + Vector2(0, 4), gc, 2.5)


## Religiosos: túnica larga y báculo; vestimenta distinta en cada época.
func _draw_priest(team_col: Color) -> void:
	var seed_v := _look_seed()
	var skin: Color = SKIN_TONES[seed_v % SKIN_TONES.size()]
	var hair: Color = HAIR_TONES[(seed_v / 4) % HAIR_TONES.size()]
	var walk := sin(anim * 9.0) if is_walking else 0.0
	var preaching := attack_anim > 0.0
	var robe := Color(0.5, 0.36, 0.2)
	var trim := team_col
	match epoch_tier:
		1:
			robe = Color(0.93, 0.91, 0.85)
		2:
			robe = Color(0.45, 0.27, 0.52)
		3:
			robe = Color(0.4, 0.28, 0.18)
		4:
			robe = Color(0.14, 0.14, 0.17)
		5:
			robe = Color(0.78, 0.7, 0.52)
		6:
			robe = Color(0.36, 0.4, 0.27)
		7:
			robe = Color(0.95, 0.95, 0.97)
	var o := Vector2(0, absf(walk) * -0.6)
	# Pies bajo la túnica
	draw_line(o + Vector2(-1.5 - walk * 2.0, 0), o + Vector2(1.0 - walk * 2.0, 0), Color(0.2, 0.14, 0.09), 2.2)
	draw_line(o + Vector2(1.5 + walk * 2.0, 0), o + Vector2(4.0 + walk * 2.0, 0), Color(0.25, 0.18, 0.1), 2.2)
	# Brazo trasero (manga)
	var sh_b := o + Vector2(-2.6, -17)
	var hand_b := o + Vector2(-4.0 + walk * 2.0, -10) if not preaching else o + Vector2(-5.5, -22)
	draw_line(sh_b, hand_b, robe.darkened(0.3), 3.0)
	draw_circle(hand_b, 1.3, skin.darkened(0.1))
	# Túnica hasta los pies
	var sway := walk * 1.2
	var body := PackedVector2Array([
		o + Vector2(-3.8, -18.5), o + Vector2(3.6, -18.5), o + Vector2(5.6 + sway, -0.5), o + Vector2(-5.6 + sway, -0.5)])
	draw_colored_polygon(body, robe)
	draw_colored_polygon(PackedVector2Array([
		o + Vector2(-3.8, -18.5), o + Vector2(-1.4, -18.5), o + Vector2(-2.2 + sway, -0.5), o + Vector2(-5.6 + sway, -0.5)]),
		robe.darkened(0.18))
	# Adornos con el color del equipo: franja central y bajo
	draw_line(o + Vector2(0.8, -18), o + Vector2(1.4 + sway, -0.8), trim, 1.8)
	draw_line(o + Vector2(-5.4 + sway, -1.4), o + Vector2(5.4 + sway, -1.4), trim, 1.6)
	if epoch_tier == 3:
		draw_line(o + Vector2(-4.3, -10), o + Vector2(4.4, -10), Color(0.85, 0.78, 0.55), 1.4)
	elif epoch_tier == 4 or epoch_tier == 6:
		# Cuello blanco
		draw_line(o + Vector2(-1.6, -18.2), o + Vector2(2.2, -18.2), Color(0.98, 0.98, 0.98), 1.6)
	elif epoch_tier == 0:
		# Collar de huesos/dientes
		for i in 4:
			draw_circle(o + Vector2(-2.2 + float(i) * 1.5, -17.2 + absf(float(i) - 1.5) * 0.4), 0.7, Color(0.95, 0.93, 0.85))
	var outline_pts := body
	outline_pts.append(body[0])
	draw_polyline(outline_pts, OUTLINE, 0.8)
	# Cabeza
	var head := o + Vector2(0.3, -22.5)
	draw_line(o + Vector2(0, -18.5), head + Vector2(0, 2.5), skin.darkened(0.1), 2.2)
	draw_circle(head, 3.9, skin)
	draw_arc(head, 3.9, 0.0, TAU, 16, OUTLINE, 0.7)
	draw_circle(head + Vector2(2.2, -0.6), 0.55, Color(0.1, 0.08, 0.06))
	draw_line(head + Vector2(3.7, -0.2), head + Vector2(4.3, 0.9), skin.darkened(0.25), 0.9)
	match epoch_tier:
		0:
			# Pintura facial y tocado de plumas
			draw_line(head + Vector2(1.0, 0.8), head + Vector2(3.4, 0.8), Color(0.85, 0.2, 0.15), 0.9)
			draw_line(head + Vector2(-4, -1.6), head + Vector2(3.9, -1.6), Color(0.45, 0.3, 0.15), 1.6)
			for j in 4:
				var base := head + Vector2(-3.0 + float(j) * 1.6, -2.4)
				draw_line(base, base + Vector2(-1.5 + float(j) * 0.6, -6.0), Color(0.95, 0.9, 0.8) if j % 2 == 0 else trim, 1.3)
		1:
			# Tocado alto blanco con franja del equipo
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-3.6, -2.4), head + Vector2(-2.4, -9.5), head + Vector2(2.4, -9.5), head + Vector2(3.6, -2.4)]),
				Color(0.97, 0.96, 0.92))
			draw_line(head + Vector2(-3.2, -4.0), head + Vector2(3.2, -4.0), trim, 1.4)
			draw_arc(head + Vector2(0.8, 1.4), 2.4, 0.2, PI - 0.2, 8, Color(0.85, 0.85, 0.85), 1.4)
		2:
			# Capucha y barba larga
			draw_arc(head, 4.6, PI * 0.75, PI * 2.1, 14, robe.darkened(0.15), 2.6)
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(0.0, 1.0), head + Vector2(3.8, 1.2), head + Vector2(1.6, 6.5)]), Color(0.85, 0.85, 0.85))
		3:
			# Hábito con capucha y tonsura
			draw_arc(head + Vector2(-0.2, 0.3), 4.6, PI * 0.6, PI * 1.45, 12, robe.darkened(0.15), 2.8)
			draw_arc(head, 3.6, PI * 1.15, PI * 1.85, 8, hair, 1.4)
		4:
			# Sombrero negro de ala
			draw_rect(Rect2(head + Vector2(-3.2, -7.5), Vector2(6.4, 4.0)), Color(0.1, 0.1, 0.12))
			draw_line(head + Vector2(-5.8, -3.4), head + Vector2(5.8, -3.4), Color(0.1, 0.1, 0.12), 1.6)
		5:
			# Sombrero de ala ancha de viajero
			draw_arc(head + Vector2(0, -2.6), 3.6, PI, TAU, 10, Color(0.45, 0.33, 0.2), 2.4)
			draw_line(head + Vector2(-7.0, -2.4), head + Vector2(7.0, -2.4), Color(0.45, 0.33, 0.2), 1.6)
		6:
			# Gorra de campaña
			draw_colored_polygon(PackedVector2Array([
				head + Vector2(-4.2, -2.0), head + Vector2(-3.4, -5.0), head + Vector2(3.4, -5.0), head + Vector2(4.4, -2.0)]),
				Color(0.32, 0.36, 0.24))
			draw_line(head + Vector2(3.0, -2.2), head + Vector2(6.0, -1.8), Color(0.2, 0.22, 0.15), 1.2)
		_:
			# Pelo corto y fajín del equipo
			draw_arc(head, 3.8, PI * 1.05, PI * 1.95, 10, hair, 1.8)
			draw_line(o + Vector2(-3.6, -17.5), o + Vector2(4.0, -9.0), team_col, 1.8)
	# Brazo delantero con báculo (levantado al predicar)
	var sh := o + Vector2(2.4, -17)
	var hand := o + Vector2(5.5, -13) if not preaching else o + Vector2(6.0, -21)
	draw_line(sh, hand, robe.darkened(0.08), 3.0)
	draw_circle(hand, 1.4, skin)
	var staff_top := hand + Vector2(0.6, -12)
	var staff_bot := hand + Vector2(-0.4, 12) if not preaching else hand + Vector2(-0.2, 6)
	var staff_col := Color(0.45, 0.3, 0.15)
	if epoch_tier == 1:
		staff_col = Color(0.85, 0.7, 0.3)
	if epoch_tier <= 3:
		draw_line(staff_bot, staff_top, staff_col, 1.6)
	match epoch_tier:
		0:
			draw_circle(staff_top, 2.0, Color(0.95, 0.93, 0.85))
			draw_circle(staff_top + Vector2(0.6, -0.3), 0.6, Color(0.1, 0.1, 0.1))
		1:
			draw_arc(staff_top + Vector2(0, -1.5), 2.2, 0.0, TAU, 10, Color(0.95, 0.8, 0.3), 1.3)
		2:
			var glow := 0.6 + 0.4 * sin(anim * 6.0 + float(seed_v))
			draw_circle(staff_top, 2.6, Color(0.6, 0.85, 1.0, glow))
		3:
			draw_line(staff_top + Vector2(-2.5, 2.0), staff_top + Vector2(2.5, 2.0), staff_col, 1.4)
			draw_rect(Rect2(staff_top + Vector2(-1.5, 2.6), Vector2(3, 3.4)), Color(1.0, 0.85, 0.4))
		_:
			# Épocas modernas: libro en la mano
			draw_rect(Rect2(hand + Vector2(-0.5, -3.5), Vector2(4.5, 5.5)), Color(0.35, 0.15, 0.12))
			draw_line(hand + Vector2(0.4, -3.0), hand + Vector2(0.4, 1.5), Color(0.95, 0.9, 0.8), 0.8)
	if preaching:
		draw_arc(staff_top, 5.0 + sin(anim * 12.0) * 1.5, 0.0, TAU, 14, Color(1, 0.95, 0.6, 0.6), 1.2)


## Armas de fuego: arcabuz, fusil, fusil con bayoneta, ametralladora, lanzagranadas y fusil de asalto.
func _draw_firearm(o: Vector2, sh: Vector2, skin: Color, tunic: Color) -> void:
	var firing := attack_anim > 0.12
	var recoil := -1.2 if firing else 0.0
	var wood := Color(0.42, 0.27, 0.13)
	var steel := Color(0.25, 0.25, 0.27)
	var hand := o + Vector2(6.5 + recoil, -14.8)
	draw_line(sh, hand, tunic.darkened(0.1), 2.6)
	draw_circle(hand, 1.4, skin)
	var muzzle := Vector2.ZERO
	if cls == "spear":
		# Lanzagranadas / bazuca al hombro
		var back := o + Vector2(-6 + recoil, -18.5)
		muzzle = o + Vector2(12 + recoil, -18.5)
		draw_line(back, muzzle, Color(0.3, 0.34, 0.24) if epoch_tier == 6 else Color(0.2, 0.22, 0.2), 3.4)
		if not firing:
			draw_colored_polygon(PackedVector2Array([muzzle + Vector2(0, -2.2), muzzle + Vector2(4, 0), muzzle + Vector2(0, 2.2)]),
				Color(0.4, 0.42, 0.3))
		draw_line(o + Vector2(2 + recoil, -18), o + Vector2(2 + recoil, -15), steel, 1.2)
	elif kind == "ametrallador":
		muzzle = o + Vector2(15 + recoil, -14.5)
		draw_line(o + Vector2(-2 + recoil, -14.0), muzzle, steel, 2.6)
		draw_rect(Rect2(o + Vector2(2 + recoil, -14.0), Vector2(3.5, 3.5)), Color(0.3, 0.3, 0.25))
		draw_line(o + Vector2(11 + recoil, -14.0), o + Vector2(9 + recoil, -9.5), steel, 0.8)
		draw_line(o + Vector2(11 + recoil, -14.0), o + Vector2(13 + recoil, -9.5), steel, 0.8)
	elif epoch_tier >= 7:
		# Fusil de asalto corto
		muzzle = o + Vector2(12 + recoil, -15.2)
		draw_line(o + Vector2(-1 + recoil, -15.0), muzzle, Color(0.12, 0.12, 0.12), 2.2)
		draw_line(o + Vector2(4 + recoil, -14.5), o + Vector2(4.6 + recoil, -12.0), Color(0.12, 0.12, 0.12), 1.6)
		draw_line(o + Vector2(2 + recoil, -16.6), o + Vector2(6 + recoil, -16.6), Color(0.15, 0.15, 0.15), 1.0)
	else:
		# Arcabuz / fusil (con bayoneta si es granadero)
		var length := 15.0 if epoch_tier == 4 else 14.0
		muzzle = o + Vector2(-1 + length + recoil, -15.4)
		draw_line(o + Vector2(-2 + recoil, -14.6), o + Vector2(4 + recoil, -15.0), wood, 2.6)
		draw_line(o + Vector2(4 + recoil, -15.0), muzzle, steel if epoch_tier >= 5 else Color(0.45, 0.4, 0.3), 1.6)
		if cls == "infantry":
			var stab := Vector2(4, 0) if attack_anim > 0.0 else Vector2.ZERO
			draw_line(muzzle + stab, muzzle + stab + Vector2(6, -0.3), Color(0.85, 0.86, 0.9), 1.1)
	if firing and cls != "infantry":
		var fl := Color(1.0, 0.85, 0.3)
		draw_colored_polygon(PackedVector2Array([muzzle + Vector2(0, -1.8), muzzle + Vector2(5, 0), muzzle + Vector2(0, 1.8)]), fl)
		draw_circle(muzzle + Vector2(1, 0), 1.6, Color(1, 1, 0.8))


## Artillería: cañón de bronce (Pólvora), cañón de campaña (Industrial), obús (Moderna)
## y camión lanzamisiles (Atómica).
func _draw_artillery(col: Color) -> void:
	var firing := attack_anim > 0.0
	var recoil := -2.5 if firing else 0.0
	var wheel_rot := anim * 6.0
	if epoch_tier >= 7:
		var body := Color(0.32, 0.35, 0.26)
		draw_rect(Rect2(-17, -10, 34, 6), body.darkened(0.2))
		draw_rect(Rect2(8, -17, 9, 8), body)
		draw_rect(Rect2(10, -16, 5, 3), Color(0.5, 0.7, 0.8))
		for wx in [-12.0, -5.0, 11.0]:
			var wxf: float = wx
			draw_circle(Vector2(wxf, -3), 3.4, Color(0.12, 0.12, 0.12))
			draw_circle(Vector2(wxf, -3), 1.2, Color(0.4, 0.4, 0.4))
		var ang := -0.55
		var base := Vector2(-6, -11)
		draw_set_transform(Vector2(base.x * facing * radius / 10.0, base.y * radius / 10.0), ang * facing,
			Vector2(facing * radius / 10.0, radius / 10.0))
		draw_rect(Rect2(-6, -6, 18, 7), body.lightened(0.1))
		for m in 3:
			var my := -5.0 + float(m) * 2.2
			if not (firing and m == 0):
				draw_line(Vector2(-4, my), Vector2(14, my), Color(0.9, 0.9, 0.88), 1.6)
				draw_line(Vector2(14, my), Vector2(16, my), col, 1.6)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(facing * radius / 10.0, radius / 10.0))
		draw_rect(Rect2(-17, -10, 34, 1.5), col)
		return
	var carriage := Color(0.45, 0.3, 0.15) if epoch_tier == 4 else (Color(0.3, 0.32, 0.3) if epoch_tier == 5 else Color(0.33, 0.37, 0.24))
	var barrel := Color(0.72, 0.52, 0.22) if epoch_tier == 4 else Color(0.22, 0.22, 0.24)
	var lift := -0.15 if epoch_tier < 6 else -0.5
	var pivot := Vector2(0, -9)
	var bdir := Vector2(1, 0).rotated(lift)
	var blen := 16.0 if epoch_tier < 6 else 20.0
	var start := pivot + bdir * (-6.0 + recoil)
	draw_line(Vector2(-14, -2), pivot, carriage, 2.6)
	draw_line(start, start + bdir * blen, barrel, 4.2 if epoch_tier == 4 else 3.4)
	draw_circle(start, 2.6, barrel.darkened(0.15))
	if epoch_tier == 6:
		draw_rect(Rect2(0, -15, 3, 10), carriage.darkened(0.1))
	var wr := 6.0 if epoch_tier == 4 else 5.0
	draw_circle(Vector2(-1, -3), wr, carriage.darkened(0.35))
	draw_arc(Vector2(-1, -3), wr, 0.0, TAU, 14, OUTLINE, 0.9)
	for sp in 3:
		var a := wheel_rot + float(sp) * PI / 3.0
		draw_line(Vector2(-1, -3) + Vector2(wr, 0).rotated(a), Vector2(-1, -3) - Vector2(wr, 0).rotated(a), carriage, 0.9)
	draw_line(Vector2(-14, -2), Vector2(-9, -2), col, 2.0)
	if firing:
		var mz := start + bdir * blen
		draw_circle(mz + bdir * 3.0, 3.5, Color(1.0, 0.85, 0.35, 0.9))
		draw_circle(mz + bdir * 7.0, 4.5, Color(0.7, 0.7, 0.7, 0.5))


## Tanques (Edad Moderna y Atómica).
func _draw_tank(col: Color) -> void:
	var firing := attack_anim > 0.0
	var recoil := -2.5 if firing else 0.0
	var modern := epoch_tier >= 7
	var hull := Color(0.35, 0.39, 0.25) if not modern else Color(0.45, 0.43, 0.33)
	var dark := hull.darkened(0.35)
	# Orugas
	draw_rect(Rect2(-17, -7, 34, 7), Color(0.14, 0.14, 0.14))
	for i in 6:
		var wx := -14.0 + float(i) * 5.6
		draw_circle(Vector2(wx, -3.5), 2.4, Color(0.3, 0.3, 0.3))
	var tread := fmod(anim * 30.0, 4.0)
	for j in 9:
		var tx := -17.0 + fmod(float(j) * 4.0 + tread, 34.0)
		draw_line(Vector2(tx, -7), Vector2(tx, -6), Color(0.35, 0.35, 0.35), 1.0)
	# Casco
	if modern:
		draw_colored_polygon(PackedVector2Array([Vector2(-18, -7), Vector2(-16, -13), Vector2(14, -13), Vector2(19, -8), Vector2(18, -7)]), hull)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-17, -7), Vector2(-15, -12), Vector2(13, -12), Vector2(17, -7)]), hull)
	draw_line(Vector2(-15, -10), Vector2(14, -10), col, 2.0)
	# Torreta y cañón
	var tur := Vector2(-1 + recoil * 0.3, -15)
	if modern:
		draw_colored_polygon(PackedVector2Array([tur + Vector2(-9, 2), tur + Vector2(-8, -3), tur + Vector2(6, -4), tur + Vector2(9, 0), tur + Vector2(7, 2)]), hull.lightened(0.08))
		draw_line(tur + Vector2(-6, -3), tur + Vector2(-8, -13), Color(0.1, 0.1, 0.1), 0.7)
	else:
		draw_circle(tur, 6.0, hull.lightened(0.08))
		draw_rect(Rect2(tur + Vector2(-6, 0), Vector2(12, 2)), hull)
	var gun_len := 18.0 if modern else 15.0
	draw_line(tur + Vector2(4 + recoil, -0.5), tur + Vector2(4 + gun_len + recoil, -0.5), dark, 2.6)
	draw_rect(Rect2(tur + Vector2(-2, -4.5), Vector2(3, 2)), dark)
	if firing:
		var mz := tur + Vector2(4 + gun_len + recoil, -0.5)
		draw_colored_polygon(PackedVector2Array([mz + Vector2(0, -3), mz + Vector2(7, 0), mz + Vector2(0, 3)]), Color(1.0, 0.85, 0.3))
		draw_circle(mz + Vector2(2, 0), 2.5, Color(1, 1, 0.8))


func _draw_horse() -> void:
	var gallop := anim * 13.0 if is_walking else 0.0
	var body := Color(0.45, 0.3, 0.17) if epoch_tier < 3 else Color(0.32, 0.3, 0.3)
	var dark := body.darkened(0.3)
	var bob := sin(gallop) * 0.8
	# Patas (dos traseras, dos delanteras) con galope
	var legs := [Vector2(-7, -8), Vector2(-5, -8), Vector2(6, -8), Vector2(8, -8)]
	for i in 4:
		var top: Vector2 = legs[i] + Vector2(0, bob)
		var sw := sin(gallop + float(i) * 1.7) * 2.5
		var knee := top + Vector2(sw * 0.5, 4)
		var hoof := knee + Vector2(sw, 4)
		var c := dark if i % 2 == 0 else body
		draw_line(top, knee, c, 2.2)
		draw_line(knee, hoof, c, 1.8)
		draw_line(hoof, hoof + Vector2(1.2, 0), Color(0.1, 0.08, 0.06), 1.8)
	# Cuerpo
	draw_set_transform(Vector2(0, -11 + bob) * Vector2(facing * radius / 10.0, radius / 10.0), 0.0,
		Vector2(facing * radius / 10.0 * 1.0, radius / 10.0 * 0.55))
	draw_circle(Vector2.ZERO, 10.0, body)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(facing * radius / 10.0, radius / 10.0))
	# Cola
	draw_line(Vector2(-9.5, -12 + bob), Vector2(-12.5, -6 + bob + sin(gallop * 0.5)), dark, 2.0)
	# Cuello y cabeza
	draw_colored_polygon(PackedVector2Array([
		Vector2(6, -14 + bob), Vector2(9, -21 + bob), Vector2(12, -20 + bob), Vector2(10, -11 + bob)]), body)
	draw_colored_polygon(PackedVector2Array([
		Vector2(9, -21 + bob), Vector2(15, -19 + bob), Vector2(15.5, -17 + bob), Vector2(11, -17 + bob)]), body)
	draw_line(Vector2(8.5, -21 + bob), Vector2(6, -14 + bob), dark, 1.6)
	draw_circle(Vector2(12.5, -19.5 + bob), 0.5, Color(0.05, 0.05, 0.05))
	# Silla con color del equipo (y gualdrapa en la Edad Media)
	draw_rect(Rect2(Vector2(-3, -16 + bob), Vector2(6, 3)), GameData.TEAM_COLORS[team])
	if epoch_tier >= 3:
		draw_rect(Rect2(Vector2(-8, -13 + bob), Vector2(16, 5)), GameData.TEAM_COLORS[team].darkened(0.2))


func _draw_catapult(col: Color) -> void:
	var wood := Color(0.5, 0.35, 0.18)
	var fire := attack_anim > 0.0
	draw_rect(Rect2(-14, -8, 28, 5), wood)
	draw_rect(Rect2(-14, -8, 28, 5), OUTLINE, false, 0.8)
	draw_line(Vector2(-2, -8), Vector2(2, -20), wood.darkened(0.2), 2.5)
	draw_line(Vector2(6, -8), Vector2(2, -20), wood.darkened(0.2), 2.5)
	for wx in [-9.0, 9.0]:
		var wheel_x: float = wx
		draw_circle(Vector2(wheel_x, -2), 4.0, wood.darkened(0.35))
		draw_arc(Vector2(wheel_x, -2), 4.0, 0.0, TAU, 12, OUTLINE, 0.8)
		draw_line(Vector2(wheel_x - 3, -2), Vector2(wheel_x + 3, -2), wood, 1.0)
	var ang := -0.5 if fire else -2.4
	var pivot := Vector2(2, -14)
	var arm_end := pivot + Vector2(15, 0).rotated(ang)
	draw_line(pivot - Vector2(6, 0).rotated(ang), arm_end, wood.lightened(0.15), 2.5)
	draw_arc(arm_end, 2.5, 0.0, PI, 6, Color(0.35, 0.25, 0.12), 1.4)
	if not fire:
		draw_circle(arm_end + Vector2(0, -1), 2.0, Color(0.45, 0.45, 0.45))
	draw_rect(Rect2(-14, -9.5, 28, 1.6), col)
