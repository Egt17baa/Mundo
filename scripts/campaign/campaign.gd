extends Node
## Gestor de la campaña «La Crónica del Árbol Madre»: arranque del capítulo, entidades especiales,
## parámetros de la IA, objetivos por fases, temporizadores, interludios, momentos de guion,
## derrota y progreso guardado. No dibuja nada: la interfaz (campaign_ui.gd) lee su estado.
## Los datos de los capítulos están en chapters.gd (se cargan con load para no depender de class_name).

signal chapter_won
signal chapter_lost(reason: String)
signal objective_completed(text: String)
## Un interludio pide pausar la partida y mostrar sus diapositivas; la interfaz debe llamar a interlude_closed().
signal interlude_requested(slides: Array)
## Momento de guion (capítulo final): texto y efecto.
signal beat_fired(text: String, fx: String)
signal warning(text: String)

const SAVE_PATH := "user://campana.cfg"
## Versión del progreso guardado (2 = campaña de 10 capítulos).
const SAVE_VERSION := 2
const TICK := 0.25

static var chapters_script = load("res://scripts/campaign/chapters.gd")

var world
var ai
var sfx
var chapter: Dictionary = {}
var chapter_index := 0
var objs: Array = []
var phase := 0
var time := 0.0
var ended := false
var blocked_by_ui := false
var save_path := SAVE_PATH
var save_enabled := true
var destroyed := {}
var trained := {}
var armed := {}
var interludes_done := {}
var beats_fired := {}
var raid_done := false
var counter_done := false
var capture_blocked := false
var big_countdown_on := false
var lost_reason := ""
## Convoy del capítulo 8: cargueros en ruta, hundidos y llegados.
var cargos: Array = []
var escorts: Array = []
var convoy_t := 0.0
var convoy_n := 0
var convoy_sunk := 0
var convoy_arrived := 0
var convoy_goal := Vector2.ZERO
var _tick_acc := 0.0
var _warn_cd := 0.0
var _pending_win := false


static func chapter_count() -> int:
	return chapters_script.LIST.size()


static func get_chapter(i: int) -> Dictionary:
	return chapters_script.get_chapter(i)


# ---------------------------------------------------------------- Progreso guardado

## Devuelve {"unlocked": índice del último capítulo accesible (desde 0), "done": [ids completados]}.
static func read_progress(path: String = SAVE_PATH) -> Dictionary:
	var cfg := ConfigFile.new()
	var out := {"unlocked": 0, "done": []}
	if cfg.load(path) == OK:
		out["unlocked"] = clampi(int(cfg.get_value("campana", "desbloqueado", 0)), 0, chapter_count() - 1)
		out["done"] = cfg.get_value("campana", "completados", [])
		# Progreso de la campaña antigua (8 capítulos): su capítulo final es ahora el 10 y quien lo terminó lo conserva todo abierto.
		if int(cfg.get_value("campana", "version", 1)) < SAVE_VERSION and (out["done"] as Array).has(8):
			out["done"].erase(8)
			out["done"].append(10)
			out["unlocked"] = chapter_count() - 1
	return out


static func write_progress(path: String, completed_index: int) -> void:
	var cur := read_progress(path)
	var done: Array = cur["done"]
	var id := completed_index + 1
	if not done.has(id):
		done.append(id)
	var cfg := ConfigFile.new()
	cfg.set_value("campana", "version", SAVE_VERSION)
	cfg.set_value("campana", "desbloqueado", clampi(maxi(int(cur["unlocked"]), completed_index + 1), 0, chapter_count() - 1))
	cfg.set_value("campana", "completados", done)
	cfg.save(path)


# ---------------------------------------------------------------- Arranque

func setup(w, a, s, idx: int) -> void:
	world = w
	ai = a
	sfx = s
	chapter_index = idx
	chapter = get_chapter(idx)
	world.building_destroyed.connect(_on_building_destroyed)
	world.building_completed.connect(_on_building_completed)
	world.entity_spawned.connect(_on_entity_spawned)
	world.epoch_changed.connect(_on_epoch_changed)
	for d in chapter.get("objectives", []):
		var o := {"d": d, "type": String(d["type"]), "phase": int(d.get("phase", 0)), "text": String(d.get("text", "")),
			"done": false, "t": 0.0, "p": 0.0, "info": "", "blocked": false}
		objs.append(o)
	phase = current_phase()


## Coloca las entidades especiales y aplica los parámetros del enemigo (después de world.start).
func begin() -> void:
	var enemy: Dictionary = chapter.get("enemy", {})
	world.tower_mult[GameData.ENEMY] = float(enemy.get("tower_range_mult", 1.0))
	_place_specials()
	_spawn_army(enemy.get("starting_army", []), 0)
	_spawn_fleet(enemy.get("starting_fleet", []), false)
	_spawn_fleet(enemy.get("sentries", []), true)
	_spawn_guards(enemy.get("islet_guards", []))
	convoy_t = float((enemy.get("convoy", {}) as Dictionary).get("first", 240.0))
	if ai != null:
		ai.apply_campaign(enemy)
	for k in chapter.get("defeat_if_lost", []):
		armed[k] = false
	# El Árbol Madre está desde el principio: su pérdida es derrota inmediata.
	if not world.team_buildings(GameData.PLAYER, "arbol_madre").is_empty():
		armed["arbol_madre"] = true


func _on_entity_spawned(e) -> void:
	if e is Unit and e.team == GameData.PLAYER:
		trained[e.kind] = int(trained.get(e.kind, 0)) + 1


func _on_epoch_changed(t: int, _e: int) -> void:
	if t == GameData.PLAYER:
		for b in world.team_buildings(t, "arbol_madre"):
			b.refresh_tree_stats()


# ---------------------------------------------------------------- Entidades especiales

func _place_specials() -> void:
	var counts := {}
	for sp in chapter.get("special", []):
		counts[sp["kind"]] = int(counts.get(sp["kind"], 0)) + 1
	var seen := {}
	for sp in chapter.get("special", []):
		var kind: String = sp["kind"]
		var i := int(seen.get(kind, 0))
		seen[kind] = i + 1
		var def: Dictionary = GameData.BUILDINGS[kind]
		var team := GameData.ENEMY if bool(sp.get("enemy", false)) else int(def.get("team", GameData.PLAYER))
		var want := _symbolic_pos(String(sp.get("pos", "map_center")), kind, i, int(counts[kind]), sp)
		if kind == "santuario":
			world.clear_resources(want, float(def["radius"]) + 6.0)   # siempre en la isla del centro del río
		var p := find_spot(world, kind, want)
		var sb = world.spawn_building(team, kind, p, true)
		sb.set_meta("campaign_special", true)


## Posición simbólica → punto del mapa (en píxeles lógicos).
func _symbolic_pos(sym: String, kind: String, idx: int, n: int, sp: Dictionary = {}) -> Vector2:
	var center := World.MAP_SIZE * 0.5
	var ptc = world.get_tc(GameData.PLAYER)
	var etc = world.get_tc(GameData.ENEMY)
	match sym:
		"near_player_tc":
			var base: Vector2 = ptc.position if ptc != null else World.base_pos(0)
			return base + (center - base).normalized() * 135.0
		"enemy_side":
			var base2: Vector2 = etc.position if etc != null else World.base_pos(1)
			var dir := (center - base2).normalized()
			var spread := (float(idx) - float(n - 1) * 0.5) * 0.62
			var dist := 320.0
			match kind:
				"torre":
					dist = 330.0
				"fabrica", "silo", "antena":
					dist = 300.0
				"campamento_kharo":
					dist = 560.0
					spread = 0.75
			return base2 + dir.rotated(spread) * dist
		"enemy_shore":
			# Orilla kharo del río a la altura `t` (0 noroeste, 1 sudeste): del eje del río hacia el nordeste hasta tierra firme.
			var p: Vector2 = world.river_center(float(sp.get("t", 0.5)))
			var out := Vector2(0.70710678, -0.70710678)
			for i in 40:
				if world.is_land(p) and world.can_place(kind, p):
					break
				p += out * 16.0
			return p
		"islet":
			# Islote del mar número `i` (World.islets: norte, este, oeste, sur): solo se llega por mar o por aire.
			return world.islets[clampi(int(sp.get("i", 0)), 0, world.islets.size() - 1)] if not world.islets.is_empty() else center
		_:
			return center


## Primer punto libre (cerca de `want`) donde se puede colocar `kind`.
static func find_spot(w, kind: String, want: Vector2) -> Vector2:
	for ring in 14:
		var r := float(ring) * 36.0
		var steps := 1 if ring == 0 else 10
		for a in steps:
			var p: Vector2 = want + Vector2.from_angle(float(a) * TAU / float(steps) + float(ring) * 0.5) * r
			if w.can_place(kind, p):
				return p
	return want


## Genera un ejército del enemigo ([[tipo, n], ...]) junto a su Centro Urbano o a `anchor`.
func _spawn_army(list: Array, _unused: int, anchor: Vector2 = Vector2.INF) -> Array:
	var out: Array = []
	var etc = world.get_tc(GameData.ENEMY)
	if etc == null and anchor == Vector2.INF:
		return out
	var base: Vector2 = anchor if anchor != Vector2.INF else etc.position
	var dir := (World.MAP_SIZE * 0.5 - base).normalized()
	var perp := Vector2(-dir.y, dir.x)
	var i := 0
	for entry in list:
		for k in int(entry[1]):
			var row := i / 6
			var col := i % 6
			var p: Vector2 = base + dir * (130.0 + 32.0 * float(row)) + perp * (float(col) - 2.5) * 30.0
			var u = world.spawn_unit(GameData.ENEMY, String(entry[0]), p)
			out.append(u)
			i += 1
	return out


## Flota inicial del enemigo en su bahía (junto al Centro Urbano) o, con sentry, vigilando el río junto a la isla central.
func _spawn_fleet(list: Array, sentry: bool) -> void:
	if list.is_empty() or not world.has_water():
		return
	var center := World.MAP_SIZE * 0.5
	var etc = world.get_tc(GameData.ENEMY)
	var home: Vector2 = etc.position if etc != null else World.base_pos(1)
	var anchor: Vector2 = world.nearest_water(home + (center - home).normalized() * 470.0, true)
	var axis := Vector2(0.70710678, 0.70710678)
	var i := 0
	for entry in list:
		for k in int(entry[1]):
			var p: Vector2
			if sentry:
				p = world.nearest_water(center + axis * (270.0 if i % 2 == 0 else -270.0) + Vector2(-axis.y, axis.x) * 40.0 * float(i / 2), true)
			else:
				p = anchor + Vector2(-axis.y, axis.x) * (float(i % 4) - 1.5) * 36.0 + axis * 40.0 * float(i / 4)
			var u = world.spawn_unit(GameData.ENEMY, String(entry[0]), p)
			if sentry:
				u.ai_ignore = true   # centinelas: no salen con las oleadas
			i += 1


## Barcos fijos que vigilan islotes: [[tipo, n, islote], ...]. La IA no los usa.
func _spawn_guards(list: Array) -> void:
	for e in list:
		if world.islets.is_empty():
			return
		var c: Vector2 = world.islets[clampi(int(e[2]), 0, world.islets.size() - 1)]
		var inward: Vector2 = (World.MAP_SIZE * 0.5 - c).normalized()
		for k in int(e[1]):
			var side := (float(k) - float(int(e[1]) - 1) * 0.5) * 80.0
			var u = world.spawn_unit(GameData.ENEMY, String(e[0]), world.nearest_water(c + inward * 160.0 + inward.orthogonal() * side, true))
			u.ai_ignore = true


## Convoy del capítulo 8: cada `every` s zarpa un carguero (con escolta) del sudeste o del noroeste hacia el puerto kharo.
## Si llega, descarga: el enemigo recibe `cargo` y el carguero se retira. Se detiene al hundir los que pide el objetivo.
func _tick_convoy(dt: float) -> void:
	var cv: Dictionary = chapter.get("enemy", {}).get("convoy", {})
	if cv.is_empty() or not world.has_water():
		return
	for c in cargos.duplicate():
		if not is_instance_valid(c) or c.dead:
			cargos.erase(c)
			convoy_sunk += 1
			continue
		if c.position.distance_to(convoy_goal) < 90.0:
			cargos.erase(c)
			convoy_arrived += 1
			world.withdraw_unit(c)
			_spawn_army(cv.get("cargo", []), 0)
			world.notify_once("convoy_in", "Un carguero kharo ha descargado sus misiles.", 5.0)
			world.sound("alert")
		elif c.state == Unit.State.IDLE:
			c.order_move(convoy_goal)
	if _convoy_done():
		return
	convoy_t -= dt
	if convoy_t > 0.0:
		return
	convoy_t = float(cv.get("every", 80.0))
	var etc = world.get_tc(GameData.ENEMY)
	var home: Vector2 = etc.position if etc != null else World.base_pos(1)
	# Bordea el sur y descarga en la costa este, o bordea el oeste y descarga en la norte: unos 90 s de travesía.
	var south := convoy_n % 2 == 0
	var start: Vector2 = Vector2(World.MAP_SIZE.x * 0.5 + 260.0, World.MAP_SIZE.y - 90.0) if south else Vector2(90.0, World.MAP_SIZE.y * 0.5 - 260.0)
	convoy_goal = world.nearest_water(Vector2(World.MAP_SIZE.x - 170.0, home.y) if south else Vector2(home.x, 170.0), true)
	convoy_n += 1
	var ship = world.spawn_unit(GameData.ENEMY, "carguero", world.nearest_water(start, true))
	ship.ai_ignore = true
	ship.order_move(convoy_goal)
	cargos.append(ship)
	# Las escoltas que sobreviven se quedan vigilando la costa: como mucho cuatro a la vez.
	escorts = escorts.filter(func(e): return is_instance_valid(e) and not e.dead)
	for esc in (cv.get("escort", []) if escorts.size() < 4 else []):
		for k in int(esc[1]):
			var g = world.spawn_unit(GameData.ENEMY, String(esc[0]), world.nearest_water(start + Vector2(50.0 + 40.0 * float(k), 40.0), true))
			g.ai_ignore = true
			g.order_move(convoy_goal, true)
			escorts.append(g)
	world.notify_once("convoy", "Un carguero kharo navega por el mar del %s." % ("este" if south else "norte"), 5.0, ship.position)


func _convoy_done() -> bool:
	for o in objs:
		if o["type"] == "sink_convoy" and not o["done"]:
			return false
	return true


# ---------------------------------------------------------------- Bucle

func _process(delta: float) -> void:
	if ended or world == null or not world.started:
		return
	_warn_cd = maxf(0.0, _warn_cd - delta)
	_tick_acc += delta
	if _tick_acc >= TICK:
		var dt := _tick_acc
		_tick_acc = 0.0
		_tick(dt)


func _tick(dt: float) -> void:
	if blocked_by_ui or ended:
		return
	time += dt
	_scripted_events()
	_tick_convoy(dt)
	var cur := current_phase()
	for o in objs:
		if o["done"] or o["type"] == "keep_tc":
			continue
		if int(o["phase"]) > cur:
			continue
		if _eval(o, dt):
			o["done"] = true
			o["p"] = 1.0
			objective_completed.emit(String(o["text"]))
	var newp := current_phase()
	if newp != phase:
		phase = newp
		_on_phase_changed()
	_check_interludes()
	if _all_done() and not _pending_win and not blocked_by_ui:
		_win()


## Fase actual: la MENOR con objetivos incompletos (los recordatorios keep_tc no cuentan).
func current_phase() -> int:
	var best := 9999
	for o in objs:
		if not o["done"] and o["type"] != "keep_tc":
			best = mini(best, int(o["phase"]))
	return best


func _all_done() -> bool:
	for o in objs:
		if not o["done"] and o["type"] != "keep_tc":
			return false
	return true


func is_visible_objective(o: Dictionary) -> bool:
	return int(o["phase"]) <= phase or o["done"]


func _on_phase_changed() -> void:
	for o in objs:
		if o["type"] == "sink_ships" and int(o["phase"]) <= phase and not o.has("base"):
			o["base"] = int(world.ships_lost[GameData.ENEMY])
	var cp: Variant = chapter.get("enemy", {}).get("counterattack_on_phase", null)
	if cp != null and not counter_done and phase >= int(cp) and phase < 9999:
		counter_done = true
		_counterattack()


func _counterattack() -> void:
	# Contraataque «con todo»: refuerzos y salida inmediata de todo el ejército.
	var enemy: Dictionary = chapter.get("enemy", {})
	# Ancla: CU enemigo, si no cualquier edificio enemigo vivo y si no el borde del mapa del lado enemigo.
	var anchor := Vector2.INF
	var etc = world.get_tc(GameData.ENEMY)
	if etc != null:
		anchor = etc.position
	else:
		for eb in world.team_buildings(GameData.ENEMY):
			if not eb.dead:
				anchor = eb.position
				break
	if anchor == Vector2.INF:
		anchor = Vector2(World.MAP_SIZE.x - 160.0, 160.0)
	_spawn_army(enemy.get("starting_army", []), 0, anchor)
	if ai != null:
		ai.send_all()
	world.notify_once("counter", "¡Los Kharos contraatacan con todo!", 10.0)
	world.sound("alert")


func _scripted_events() -> void:
	var enemy: Dictionary = chapter.get("enemy", {})
	# Incursión del capítulo 1: la partida de saqueo NACE junto al campamento kharo.
	if not raid_done and enemy.has("raid_at") and time >= float(enemy["raid_at"]):
		raid_done = true
		var camp_pos := Vector2.INF
		for b in world.team_buildings(GameData.ENEMY, "campamento_kharo"):
			camp_pos = b.position
		var raiders := _spawn_army(enemy.get("raid", []), 0, camp_pos)
		var ptc = world.get_tc(GameData.PLAYER)
		if ptc != null:
			for u in raiders:
				u.order_move(ptc.position, true)
		world.notify_once("wave", "¡Una partida de saqueo kharo se acerca!", 10.0)
		world.sound("alert")


# ---------------------------------------------------------------- Evaluación de objetivos

func _count_player_buildings(kind: String, only_complete: bool) -> int:
	var n := 0
	for b in world.team_buildings(GameData.PLAYER, kind):
		if not only_complete or b.complete:
			n += 1
	return n


func _army_count() -> int:
	var n := 0
	for u in world.team_units(GameData.PLAYER):
		if not u.is_villager() and not u.is_religious():
			n += 1
	return n


func _find_building(kind: String):
	for b in world.buildings:
		if b.kind == kind and not b.dead:
			return b
	return null


func _eval(o: Dictionary, dt: float) -> bool:
	var d: Dictionary = o["d"]
	match String(o["type"]):
		"gather":
			var got := float(world.gathered_res[GameData.PLAYER].get(String(d["res"]), 0.0))
			var need := float(d["amount"])
			o["info"] = "%d/%d" % [int(minf(got, need)), int(need)]
			o["p"] = clampf(got / need, 0.0, 1.0)
			return got >= need
		"build_count":
			var have := _count_player_buildings(String(d["kind"]), true)
			var need2 := int(d["n"])
			o["info"] = "%d/%d" % [mini(have, need2), need2]
			return have >= need2
		"train_count":
			var have2 := int(trained.get(String(d["kind"]), 0))
			var need3 := int(d["n"])
			o["info"] = "%d/%d" % [mini(have2, need3), need3]
			return have2 >= need3
		"pop":
			var pp: int = world.pop(GameData.PLAYER)
			o["info"] = "%d/%d" % [mini(pp, int(d["n"])), int(d["n"])]
			return pp >= int(d["n"])
		"reach_epoch":
			return world.epoch(GameData.PLAYER) >= int(d["era"])
		"survive":
			o["t"] = float(o["t"]) + dt
			var left := maxf(0.0, float(d["seconds"]) - float(o["t"]))
			o["info"] = "%d:%02d" % [int(left) / 60, int(left) % 60]
			o["p"] = clampf(float(o["t"]) / float(d["seconds"]), 0.0, 1.0)
			return float(o["t"]) >= float(d["seconds"])
		"destroy_kind":
			var dk := int(destroyed.get(String(d["kind"]), 0))
			var need4 := int(d.get("n", 1))
			o["info"] = "%d/%d" % [mini(dk, need4), need4]
			return dk >= need4
		"sink_ships":
			# Barcos enemigos hundidos desde que se activó la fase.
			if not o.has("base"):
				o["base"] = int(world.ships_lost[GameData.ENEMY])
			var sunk := int(world.ships_lost[GameData.ENEMY]) - int(o["base"])
			var need5 := int(d.get("n", 1))
			o["info"] = "%d/%d" % [mini(sunk, need5), need5]
			return sunk >= need5
		"sink_convoy":
			var need6 := int(d.get("n", 1))
			o["info"] = "%d/%d" % [mini(convoy_sunk, need6), need6]
			return convoy_sunk >= need6
		"destroy_tc":
			return int(destroyed.get("centro", 0)) >= 1
		"army_count":
			var ac := _army_count()
			o["info"] = "%d/%d" % [mini(ac, int(d["n"])), int(d["n"])]
			return ac >= int(d["n"])
		"discover":
			return _eval_discover(String(d["kind"]))
		"capture":
			return _eval_capture(o, dt)
		"build_wonder_countdown":
			return _eval_countdown(o, dt)
	return false


## discover: la posición de la entidad `kind` está a la vista (sin niebla) para el jugador.
func _eval_discover(kind: String) -> bool:
	var b = _find_building(kind)
	if b == null or world.fog == null:
		return false
	return world.fog.is_visible_at(b.position)


## capture: un religioso propio a `radius` px o menos durante `seconds`; se pausa si hay enemigos a `clear_radius`.
func _eval_capture(o: Dictionary, dt: float) -> bool:
	var d: Dictionary = o["d"]
	var s = _find_building(String(d["kind"]))
	if s == null:
		return false
	var radius := float(d.get("radius", 160.0))
	var clear_r := float(d.get("clear_radius", 220.0))
	var need := float(d.get("seconds", 20.0))
	var near_rel := false
	var enemies := false
	for u in world.units:
		if u.dead:
			continue
		var dist: float = u.position.distance_to(s.position)
		if u.team == GameData.PLAYER and u.is_religious() and dist <= radius:
			near_rel = true
		elif u.team == GameData.ENEMY and dist <= clear_r:
			enemies = true
	o["blocked"] = false
	if near_rel:
		if enemies:
			o["blocked"] = true
			if _warn_cd <= 0.0:
				_warn_cd = 3.0
				warning.emit("¡Despeja la zona!")
		else:
			o["t"] = float(o["t"]) + dt
	capture_blocked = bool(o["blocked"])
	o["p"] = clampf(float(o["t"]) / need, 0.0, 1.0)
	o["info"] = "%d%%" % int(float(o["p"]) * 100.0)
	if float(o["t"]) >= need:
		s.set_meta("captured", true)
		return true
	return false


## build_wonder_countdown: cuenta atrás con el Arca en pie (la fase se activa al terminar de construirla).
func _eval_countdown(o: Dictionary, dt: float) -> bool:
	var d: Dictionary = o["d"]
	o["t"] = float(o["t"]) + dt
	var total := float(d["seconds"])
	var remaining := maxf(0.0, total - float(o["t"]))
	o["info"] = "%d:%02d" % [int(remaining) / 60, int(remaining) % 60]
	o["p"] = clampf(float(o["t"]) / total, 0.0, 1.0)
	var beats: Array = chapter.get("beats", [])
	for i in beats.size():
		var bt: Dictionary = beats[i]
		if not beats_fired.has(i) and remaining <= float(bt["at_remaining"]):
			beats_fired[i] = true
			var fx := String(bt.get("fx", ""))
			if fx == "big_countdown":
				big_countdown_on = true
			beat_fired.emit(String(bt.get("text", "")), fx)
	return float(o["t"]) >= total


## Segundos que faltan de la cuenta atrás del Arca (o -1 si no está activa).
func countdown_remaining() -> float:
	for o in objs:
		if o["type"] == "build_wonder_countdown" and int(o["phase"]) <= phase and not o["done"]:
			return maxf(0.0, float(o["d"]["seconds"]) - float(o["t"]))
	return -1.0


## Pruebas: fija los segundos restantes del objetivo de temporizador activo (survive o cuenta atrás).
func debug_set_remaining(seconds: float) -> void:
	for o in objs:
		if (o["type"] == "survive" or o["type"] == "build_wonder_countdown") and int(o["phase"]) <= phase and not o["done"]:
			o["t"] = maxf(0.0, float(o["d"]["seconds"]) - seconds)


# ---------------------------------------------------------------- Interludios y desenlace

func _check_interludes() -> void:
	for il in chapter.get("interludes", []):
		var p := int(il["after_phase"])
		if interludes_done.has(p):
			continue
		var ok := true
		for o in objs:
			if int(o["phase"]) <= p and not o["done"] and o["type"] != "keep_tc":
				ok = false
		if ok:
			interludes_done[p] = true
			blocked_by_ui = true
			interlude_requested.emit(il["slides"])
			return


func interlude_closed() -> void:
	blocked_by_ui = false


func _win() -> void:
	if ended:
		return
	ended = true
	# Guardado en el instante en que se cumplen los objetivos (antes del epílogo o la cinemática).
	if save_enabled:
		write_progress(save_path, chapter_index)
	chapter_won.emit()


func _lose(reason: String) -> void:
	if ended:
		return
	ended = true
	lost_reason = reason
	world.game_over = true
	chapter_lost.emit(reason)


func _on_building_completed(b) -> void:
	if b.team == GameData.PLAYER and chapter.get("defeat_if_lost", []).has(b.kind):
		armed[b.kind] = true


func _on_building_destroyed(kind: String, team: int, b = null) -> void:
	if team == GameData.ENEMY:
		# Si el capítulo coloca entidades especiales de este tipo, solo cuentan esas; si no, solo edificios terminados.
		var has_special := false
		for sp in chapter.get("special", []):
			if sp["kind"] == kind and bool(sp.get("enemy", false)):
				has_special = true
		var counts := false
		if b == null:
			counts = true
		elif has_special:
			counts = b.has_meta("campaign_special")
		else:
			counts = bool(b.complete)
		if counts:
			destroyed[kind] = int(destroyed.get(kind, 0)) + 1
		return
	if team != GameData.PLAYER or ended:
		return
	if kind == "centro" and world.get_tc(GameData.PLAYER) == null:
		_lose("Tu Centro Urbano ha caído.")
	elif kind == "arbol_madre":
		_lose("Sin raíces no hay pueblo.")
	elif bool(armed.get(kind, false)) and chapter.get("defeat_if_lost", []).has(kind) and (b == null or bool(b.complete)):
		# Si queda otro en pie (p. ej. un segundo Centro de datos), la partida sigue.
		for ob in world.team_buildings(GameData.PLAYER, kind):
			if ob != b and ob.complete and not ob.dead:
				return
		# Mientras dura la fase en la que se construye, perderlo no es derrota: hay que levantarlo otra vez.
		for o in objs:
			if o["type"] == "build_count" and String(o["d"]["kind"]) == kind and int(o["phase"]) >= phase:
				o["done"] = false
				armed[kind] = false
				world.notify("%s ha caído. Constrúyelo otra vez." % String(GameData.BUILDINGS[kind]["name"]))
				return
		_lose("%s ha caído." % String(GameData.BUILDINGS[kind]["name"]))
