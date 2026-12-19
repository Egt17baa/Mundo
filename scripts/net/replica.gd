class_name Replica
extends RefCounted
## Lado invitado: aplica al mundo réplica lo que envía el anfitrión (eventos fiables e instantáneas).
## Formatos: ver `NetSession` (constantes EV_*, PK_* y los codificadores del anfitrión).

var world
## Intervalo medio (s reales) entre instantáneas de unidades: duración de la interpolación.
var interval := 0.1
var _last_units_ms := 0
var snaps_applied := 0
var events_applied := 0


func _init(w) -> void:
	world = w


# ---------------------------------------------------------------- Eventos fiables

func apply_events(data: PackedByteArray) -> void:
	var sb := StreamPeerBuffer.new()
	sb.data_array = data
	var size := data.size()
	while sb.get_position() < size:
		var ev := sb.get_u8()
		events_applied += 1
		match ev:
			NetSession.EV_SPAWN_UNIT:
				var id := sb.get_u16()
				var k := sb.get_u8()
				var t := sb.get_u8()
				var p := _pos(sb)
				_spawn_unit(id, k, t, p)
			NetSession.EV_SPAWN_BUILDING:
				var id2 := sb.get_u16()
				var k2 := sb.get_u8()
				var t2 := sb.get_u8()
				var p2 := _pos(sb)
				var built := sb.get_u8() == 1
				_spawn_building(id2, k2, t2, p2, built)
			NetSession.EV_SPAWN_RES:
				var id3 := sb.get_u16()
				var ty := sb.get_u8()
				var fl := sb.get_u8()
				var owner := sb.get_u8() - 1
				var variant := sb.get_u8()
				var p3 := _pos(sb)
				var amount := sb.get_float()
				var max_amount := sb.get_float()
				_spawn_resource(id3, ty, fl, owner, variant, p3, amount, max_amount)
			NetSession.EV_DESPAWN:
				var id4 := sb.get_u16()
				_despawn(id4, sb.get_u8() == 1)
			NetSession.EV_PROJ:
				var src := sb.get_u16()
				var tgt := sb.get_u16()
				_projectile(src, tgt, sb.get_u8())
			NetSession.EV_MSG:
				var fl2 := sb.get_u8()
				var mp := Vector2.INF
				if fl2 & 1:
					mp = _pos(sb)
				var text := sb.get_utf8_string().substr(0, 160)
				if mp != Vector2.INF:
					world.last_alert_pos = mp
				if fl2 & 2:
					world.sound("alert")
				if fl2 & 4:
					world.sound("error")
				if text != "":
					world.message.emit(text)
			NetSession.EV_SOUND:
				var name := sb.get_utf8_string().substr(0, 32)
				var has_pos := sb.get_u8() == 1
				if has_pos:
					world.sound_at(name, _pos(sb))
				else:
					world.sound(name)
			NetSession.EV_CONVERT:
				var cid := sb.get_u16()
				var nt := sb.get_u8()
				var cu = world.by_net_id.get(cid)
				if cu is Unit and is_instance_valid(cu) and nt < world.teams.size():
					cu.team = nt
					cu.set_selected(false)
					world.spawn_marker(cu.position, Color(1, 0.95, 0.6), 26.0, 0.9)
			NetSession.EV_ELIM:
				world.mark_eliminated(sb.get_u8())
			NetSession.EV_END:
				var winner := sb.get_u8()
				if winner == 255 or winner >= world.teams.size():
					winner = -1
				world.elapsed = sb.get_float()
				var nst := sb.get_u8()
				for t3 in nst:
					var vals := [sb.get_32(), sb.get_32(), sb.get_32(), sb.get_float()]
					if t3 < world.stats.size():
						var st: Dictionary = world.stats[t3]
						st["trained"] = vals[0]
						st["lost"] = vals[1]
						st["kills"] = vals[2]
						st["gathered"] = vals[3]
				if not world.game_over:
					world.game_over = true
					world.winner_team = winner
					world.game_finished.emit(winner >= 0 and winner == world.local_team)
			_:
				push_error("Replica: evento desconocido %d" % ev)
				return


func _pos(sb: StreamPeerBuffer) -> Vector2:
	var x := sb.get_u16()
	var y := sb.get_u16()
	return Vector2(float(x), float(y)) / NetSession.POS_SCALE


func _spawn_unit(id: int, k: int, t: int, p: Vector2) -> void:
	if world.by_net_id.has(id) or k >= NetSession.unit_kinds().size() or t >= world.teams.size():
		return
	var u := Unit.new()
	u.setup(world, t, NetSession.unit_kinds()[k])
	u.net_id = id
	u.position = p
	u.rp_from = p
	u.rp_to = p
	u.rp_t = 1.0
	if world.fog != null and t != world.local_team:
		u.visible = world.fog.is_visible_at(p) and world.is_detected(u, world.local_team)
	world.by_net_id[id] = u
	world.objects.add_child(u)
	world.units.append(u)
	world.entity_spawned.emit(u)


func _spawn_building(id: int, k: int, t: int, p: Vector2, built: bool) -> void:
	if world.by_net_id.has(id) or k >= NetSession.building_kinds().size() or t >= world.teams.size():
		return
	var b := Building.new()
	b.setup(world, t, NetSession.building_kinds()[k], built)
	b.net_id = id
	b.position = p
	if world.fog != null and t != world.local_team:
		b.visible = world.fog.is_explored_at(p)
	world.by_net_id[id] = b
	world.objects.add_child(b)
	world.buildings.append(b)
	world.entity_spawned.emit(b)


func _spawn_resource(id: int, ty: int, fl: int, owner: int, variant: int, p: Vector2, amount: float, max_amount: float) -> void:
	if world.by_net_id.has(id) or ty >= GameData.RES_TYPES.size() or owner >= world.teams.size():
		return
	var r := ResourceNode.new()
	r.setup(world, GameData.RES_TYPES[ty], amount, (fl & 1) != 0, owner)
	if fl & 2:
		r.is_fish = true
		r.radius = 14.0
	r.variant = variant
	r.max_amount = max_amount
	r.net_id = id
	r.position = p
	world.by_net_id[id] = r
	world.objects.add_child(r)
	world.resources.append(r)
	world.entity_spawned.emit(r)


func _despawn(id: int, silent: bool) -> void:
	var e = world.by_net_id.get(id)
	if e == null:
		return
	world.by_net_id.erase(id)
	if not is_instance_valid(e):
		return
	e.dead = true
	if e is Unit:
		world.units.erase(e)
	elif e is Building:
		world.buildings.erase(e)
	else:
		world.on_resource_depleted(e)
	if not silent and not (e is ResourceNode):
		world.spawn_marker(e.position, Color(1, 0.5, 0.2), e.radius + 10.0, 0.6)
	e.queue_free()


func _projectile(src_id: int, tgt_id: int, style_idx: int) -> void:
	var src = world.entity_by_id(src_id)
	var tgt = world.entity_by_id(tgt_id)
	if src == null or tgt == null or style_idx >= NetSession.STYLES.size():
		return
	var pr := Projectile.new()
	pr.world = world
	pr.setup(src, tgt, 0.0, false)
	pr.apply_style(NetSession.STYLES[style_idx])
	world.fx.add_child(pr)
	world.entity_spawned.emit(pr)


# ---------------------------------------------------------------- Instantáneas (no fiables, ordenadas)

func apply_snapshot(data: PackedByteArray) -> void:
	if not world.started or data.size() < 3:
		return
	var sb := StreamPeerBuffer.new()
	sb.data_array = data
	var type := sb.get_u8()
	sb.get_u16()   # tick
	snaps_applied += 1
	match type:
		NetSession.PK_TEAMS:
			_apply_teams(sb)
			_apply_buildings(sb)
		NetSession.PK_BUILDINGS:
			_apply_buildings(sb)
		NetSession.PK_UNITS:
			var now := Time.get_ticks_msec()
			if _last_units_ms > 0:
				interval = clampf(lerpf(interval, float(now - _last_units_ms) / 1000.0, 0.2), 0.05, 0.6)
			_last_units_ms = now
			_apply_units(sb)
		NetSession.PK_RES:
			_apply_resources(sb)


func _apply_teams(sb: StreamPeerBuffer) -> void:
	var n := sb.get_u8()
	for t in n:
		var vals := {}
		for r in GameData.RES_TYPES:
			vals[r] = float(sb.get_32())
		var pop := sb.get_u16()
		var cap := sb.get_u16()
		var ep := sb.get_u8()
		var adv := sb.get_u8() == 1
		var timer := sb.get_float()
		if t >= world.teams.size():
			continue
		var td: Dictionary = world.teams[t]
		if t == world.local_team:
			for r in GameData.RES_TYPES:
				td[r] = vals[r]
			world.pop_count[t] = pop
			world.cap_cache[t] = cap
		td["advancing"] = adv
		td["advance_timer"] = timer
		if ep != int(td["epoch"]):
			td["epoch"] = ep
			world.epoch_changed.emit(t, ep)


func _apply_buildings(sb: StreamPeerBuffer) -> void:
	var n := sb.get_u8()
	var kinds: Array = NetSession.unit_kinds()
	for i in n:
		var id := sb.get_u16()
		var hp := sb.get_float()
		var prog := sb.get_float()
		var fl := sb.get_u8()
		var train := sb.get_u8()
		var qn := sb.get_u8()
		var q: Array = []
		for j in qn:
			var ki := sb.get_u8()
			if ki < kinds.size():
				q.append(kinds[ki])
		var rally := Vector2.ZERO
		if fl & 2:
			rally = _pos(sb)
		var b = world.by_net_id.get(id)
		if not (b is Building) or not is_instance_valid(b):
			continue
		b.hp = hp
		b.progress = prog
		b.complete = (fl & 1) != 0
		b.has_rally = (fl & 2) != 0
		if b.has_rally:
			b.rally = rally
		if fl & 4:
			b.hit_flash = 0.12
		b.queue = q
		if not q.is_empty():
			b.train_timer = float(train) / 255.0 * float(GameData.UNITS[q[0]]["time"])
		else:
			b.train_timer = 0.0


func _apply_units(sb: StreamPeerBuffer) -> void:
	var n := sb.get_u8()
	var kinds_res: Array = GameData.RES_TYPES
	var dur: float = interval * maxf(Engine.time_scale, 0.01)
	for i in n:
		var id := sb.get_u16()
		var x := sb.get_u16()
		var y := sb.get_u16()
		var hp := sb.get_u16()
		var team := sb.get_u8()
		var b0 := sb.get_u8()
		var b1 := sb.get_u8()
		var b2 := sb.get_u8()
		var b3 := sb.get_u8()
		var tid := 0
		if b2 & 128:
			tid = sb.get_u16()
		var u = world.by_net_id.get(id)
		if not (u is Unit) or not is_instance_valid(u):
			continue
		var p := Vector2(float(x), float(y)) / NetSession.POS_SCALE
		u.hp = float(hp)
		u.state = mini(b0 & 7, 5)
		if team != u.team and team < world.teams.size():
			u.team = team
		u.is_walking = (b0 & 8) != 0
		if b0 & 16:
			u.hit_flash = 0.12
		if b0 & 32:
			u.heal_fx_t = 0.35
		u.attack_anim = maxf(u.attack_anim, float(b1 & 127) / 127.0 * 0.3)
		u.convert_progress = 0.01 if (b1 & 128) != 0 else 0.0
		var gi := b2 & 7
		var ci := (b2 >> 3) & 7
		u.gather_type = "" if gi == 0 or gi > kinds_res.size() else kinds_res[gi - 1]
		u.carry_type = "" if ci == 0 or ci > kinds_res.size() else kinds_res[ci - 1]
		u.attack_move = (b2 & 64) != 0
		u.carry = float(b3) / 255.0 * GameData.CARRY_MAX
		u.target = world.entity_by_id(tid) if tid > 0 else null
		if u.position.distance_to(p) > 250.0:
			u.position = p
			u.rp_from = p
			u.rp_to = p
			u.rp_t = 1.0
		else:
			u.rp_from = u.position
			u.rp_to = p
			u.rp_t = 0.0
			u.rp_dur = dur


func _apply_resources(sb: StreamPeerBuffer) -> void:
	var n := sb.get_u16()
	for i in n:
		var id := sb.get_u16()
		var amount := sb.get_u16()
		var r = world.by_net_id.get(id)
		if r is ResourceNode and is_instance_valid(r):
			r.amount = float(amount)
