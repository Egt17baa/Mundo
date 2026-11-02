class_name Unit
extends Entity
## Unidad móvil: aldeanos (recolectan y construyen) y militares (combaten).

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
	scan_timer = randf() * 0.5


func is_villager() -> bool:
	return cls == "villager"


func is_idle() -> bool:
	return state == State.IDLE


# ---------------------------------------------------------------- Órdenes

func order_move(p: Vector2, aggressive: bool = false) -> void:
	state = State.MOVE
	move_target = p
	target = null
	attack_move = aggressive


func order_attack(e) -> void:
	if not Entity.alive(e):
		return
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
			_do_attack(delta)
		State.GATHER:
			_do_gather(delta)
		State.RETURN:
			_do_return(delta)
		State.BUILD:
			_do_build(delta)
	_separate(delta)
	var moved := position - before
	if moved.length_squared() > 0.04:
		anim += delta
		if absf(moved.x) > 0.05:
			facing = signf(moved.x)
	queue_redraw()


func _on_damaged(attacker) -> void:
	if not Entity.alive(attacker):
		return
	if is_villager():
		return
	if state == State.IDLE or (state == State.MOVE and attack_move):
		order_attack(attacker)


func _scan_for_enemy() -> bool:
	if scan_timer > 0.0:
		return false
	scan_timer = 0.4
	var e = world.find_enemy_near(team, position, sight)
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


func _strike(e) -> void:
	cd_timer = cooldown
	attack_anim = 0.25
	var tcls: String = e.cls
	var dmg: float = atk * GameData.damage_mult(cls, tcls)
	if attack_range > 40.0:
		world.spawn_projectile(self, e, dmg, cls == "siege")
		world.sound_at("catapult" if cls == "siege" else "bow", position)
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

func _draw() -> void:
	var col: Color = GameData.TEAM_COLORS[team]
	if hit_flash > 0.0:
		col = col.lerp(Color.WHITE, 0.6)
	var dark := col.darkened(0.35)
	var skin := Color(0.93, 0.76, 0.6)
	var bob := sin(anim * 14.0) * 1.2
	# Sombra
	draw_set_transform(Vector2(0, 4), 0.0, Vector2(1.0, 0.45))
	draw_circle(Vector2.ZERO, radius, Color(0, 0, 0, 0.28))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_selection_ring()
	var f := facing
	match cls:
		"cavalry":
			_draw_horse(f, bob)
			draw_circle(Vector2(0, -16 + bob), 6.0, col)
			draw_circle(Vector2(0, -24 + bob), 3.8, skin)
			_draw_helmet(Vector2(0, -24 + bob))
			var lance := Vector2(14 * f, -26 + bob) if attack_anim <= 0.0 else Vector2(20 * f, -16 + bob)
			draw_line(Vector2(2 * f, -16 + bob), lance, Color(0.55, 0.4, 0.2), 2.0)
		"siege":
			_draw_catapult(f, col)
		_:
			# Cuerpo y cabeza
			draw_line(Vector2(-3, 0), Vector2(-3, 5 + bob * 0.5), dark, 2.5)
			draw_line(Vector2(3, 0), Vector2(3, 5 - bob * 0.5), dark, 2.5)
			draw_circle(Vector2(0, -6), radius * 0.62, col)
			draw_circle(Vector2(0, -15), 4.2, skin)
			_draw_helmet(Vector2(0, -15))
			_draw_weapon(f, dark)
	if carry > 0.0:
		var rc: Color = GameData.RES_COLORS.get(carry_type, Color.WHITE)
		draw_rect(Rect2(Vector2(-10 * f - 3, -10), Vector2(6, 6)), rc)
	_draw_health(-radius - 22.0, maxf(20.0, radius * 2.2))


func _draw_helmet(head: Vector2) -> void:
	match epoch_tier:
		1:
			draw_arc(head, 4.6, PI, TAU, 10, Color(0.8, 0.55, 0.25), 2.5)
		2:
			draw_arc(head, 4.6, PI, TAU, 10, Color(0.6, 0.62, 0.65), 3.0)
		3:
			draw_arc(head, 4.6, PI, TAU, 10, Color(0.85, 0.87, 0.9), 3.0)
			draw_line(head + Vector2(0, -4), head + Vector2(-3, -9), GameData.TEAM_COLORS[team], 2.0)


func _draw_weapon(f: float, dark: Color) -> void:
	var swing := attack_anim > 0.0
	var hand := Vector2(6 * f, -6)
	match cls:
		"villager":
			var a := sin(work_anim * 10.0) * 0.8 if (state == State.GATHER or state == State.BUILD) else 0.0
			var tip := hand + Vector2(7 * f, -7).rotated(a * f)
			draw_line(hand, tip, Color(0.5, 0.35, 0.18), 2.0)
			draw_line(tip, tip + Vector2(3 * f, 2), Color(0.7, 0.7, 0.72), 3.0)
		"infantry":
			var tip2 := hand + (Vector2(10 * f, 2) if swing else Vector2(5 * f, -10))
			var wcol := Color(0.45, 0.3, 0.15) if epoch_tier == 0 else Color(0.8, 0.82, 0.86)
			draw_line(hand, tip2, wcol, 3.0 if epoch_tier == 0 else 2.0)
			if epoch_tier >= 2:
				draw_circle(Vector2(-6 * f, -6), 4.5, dark)
		"spear":
			var off := Vector2(6 * f, 0) if swing else Vector2.ZERO
			draw_line(Vector2(-4 * f, 2) + off, Vector2(14 * f, -18) + off, Color(0.5, 0.35, 0.18), 2.0)
			draw_line(Vector2(14 * f, -18) + off, Vector2(17 * f, -22) + off, Color(0.85, 0.85, 0.85), 3.0)
		"ranged":
			var start_ang := -PI * 0.5 if f > 0.0 else PI * 0.5
			draw_arc(hand, 7.0, start_ang, start_ang + PI, 10, Color(0.5, 0.33, 0.15), 2.0)
			if swing:
				draw_line(hand, hand + Vector2(8 * f, 0), Color.WHITE, 1.0)


func _draw_horse(f: float, bob: float) -> void:
	var horse := Color(0.45, 0.3, 0.18) if epoch_tier < 3 else Color(0.3, 0.3, 0.32)
	draw_set_transform(Vector2(0, -6 + bob), 0.0, Vector2(1.0, 0.55))
	draw_circle(Vector2.ZERO, 12.0, horse)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	draw_line(Vector2(9 * f, -8 + bob), Vector2(15 * f, -16 + bob), horse, 5.0)
	draw_circle(Vector2(16 * f, -17 + bob), 3.5, horse)
	for x in [-8.0, -4.0, 5.0, 9.0]:
		var leg: float = x
		draw_line(Vector2(leg, -2), Vector2(leg + sin(anim * 14.0 + leg) * 2.0, 6), horse.darkened(0.3), 2.0)
	if epoch_tier >= 3:
		draw_line(Vector2(-10, -8 + bob), Vector2(10, -8 + bob), GameData.TEAM_COLORS[team], 3.0)


func _draw_catapult(f: float, col: Color) -> void:
	var wood := Color(0.5, 0.35, 0.18)
	draw_rect(Rect2(-14, -8, 28, 8), wood)
	draw_circle(Vector2(-9, 2), 4.0, wood.darkened(0.3))
	draw_circle(Vector2(9, 2), 4.0, wood.darkened(0.3))
	var ang := -0.4 if attack_anim > 0.0 else -1.2
	var arm_end := Vector2(-6 * f, -6) + Vector2(18 * f, 0).rotated(ang * f)
	draw_line(Vector2(-6 * f, -6), arm_end, wood.lightened(0.2), 3.0)
	draw_circle(arm_end, 3.0, Color(0.4, 0.4, 0.4))
	draw_rect(Rect2(-14, -10, 28, 3), col)
