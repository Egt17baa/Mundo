extends SceneTree
## Prueba de la aviación con el juego real (capítulo 9). Uso: godot --headless -s res://tools/air_test.gd
## Sale con código 0 y escribe «AIR OK» solo si se cumplen todas las comprobaciones.

var m
var fails := 0


func _initialize() -> void:
	_run()


func _ok(cond: bool, text: String) -> void:
	print("OK    " if cond else "FALLO ", text)
	if not cond:
		fails += 1


func _alive(e) -> bool:
	return e != null and is_instance_valid(e) and not e.dead


## Avanza hasta `secs` segundos de juego o hasta que `until` devuelva true. Devuelve el tiempo usado.
func _wait(secs: float, until: Callable = Callable()) -> float:
	var t := 0.0
	while t < secs:
		await process_frame
		t += m.get_process_delta_time()
		if until.is_valid() and until.call():
			break
	return t


func _run() -> void:
	m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 3:
		await process_frame
	seed(7)
	m._start_chapter(8)
	m.campaign.save_enabled = false
	for i in 3:
		await process_frame
	m.campaign_ui.force_close_slides()
	m.ai.process_mode = Node.PROCESS_MODE_DISABLED
	var w = m.world
	for u in w.units.duplicate():
		u.die()
	w.fog.spectator = true
	w.fog.reveal_all = true
	w.fog.update_now()
	Engine.time_scale = 6.0
	var home: Vector2 = w.get_tc(0).position
	for r in ["wood", "gold", "stone"]:
		w.add_res(0, r, 9000.0)

	# Aeródromo: solo ofrece las aeronaves de su edad y la unidad sale volando hacia el punto de reunión.
	var ad = w.spawn_building(0, "aerodromo", m.campaign.find_spot(w, "aerodromo", home + Vector2(220, 0)), true)
	_ok(ad.trainable_units() == ["helicoptero", "caza", "bombardero"], "Digital entrena %s" % [ad.trainable_units()])
	var isl: Vector2 = w.islets[0]
	# Los enemigos que aparecen más abajo le disparan: que aguante hasta la comprobación de la reparación.
	ad.max_hp = 1.0e6
	ad.hp = ad.max_hp
	ad.has_rally = true
	ad.rally = isl
	ad.queue.append("helicoptero")
	await _wait(60.0, func(): return w.team_units(0).size() > 0)
	_ok(w.team_units(0).size() == 1, "el Aeródromo fabrica")
	if w.team_units(0).is_empty():
		_finish()
		return
	var heli = w.team_units(0)[0]
	await _wait(60.0, func(): return heli.state == Unit.State.IDLE and heli.position.distance_to(isl) < 40.0)
	_ok(heli.position.distance_to(isl) < 40.0, "el helicóptero cruza el mar hasta el islote (a %.0f px)" % heli.position.distance_to(isl))

	# Los aviones no se paran nunca y esperan dando vueltas cerca de su punto.
	var caza = w.spawn_unit(0, "caza", home)
	caza.order_move(home + Vector2(400, 300))
	await _wait(12.0)
	var far := 0.0
	var still := 0
	for i in 60:
		var before: Vector2 = caza.position
		await process_frame
		far = maxf(far, caza.position.distance_to(home + Vector2(400, 300)))
		if caza.position.distance_to(before) < 0.01:
			still += 1
	_ok(caza.state == Unit.State.IDLE and still == 0 and far < 260.0, "el caza espera en círculo (radio %.0f, parado %d)" % [far, still])

	# Quién puede atacar a quién.
	var tank = w.spawn_unit(1, "blindado_digital", home + Vector2(900, 0))
	var inf = w.spawn_unit(1, "operador", home + Vector2(900, 60))
	var bomb = w.spawn_unit(0, "bombardero", home + Vector2(-200, 0))
	_ok(not w.can_attack(tank, caza), "un blindado no alcanza a un caza")
	_ok(w.can_attack(inf, caza), "un operador sí dispara al aire")
	_ok(not w.can_attack(bomb, caza) and w.can_attack(caza, bomb) == true, "el bombardero no ataca aeronaves; el caza sí")
	_ok(w.can_attack(bomb, tank), "el bombardero ataca blindados")

	# Bombardeo en pasadas: derriba una antena en un islote sin acabar atascado.
	var ant = null
	for b in w.team_buildings(1, "antena"):
		if b.position.distance_to(isl) < 90.0:
			ant = b
	heli.die()
	for u in w.team_units(1).duplicate():
		u.die()
	var ants: int = w.team_buildings(1, "antena").size()
	bomb.order_attack(ant)
	var tb: float = await _wait(120.0, func(): return w.team_buildings(1, "antena").size() < ants)
	_ok(not _alive(ant), "el bombardero destruye la antena del islote en %.0f s" % tb)
	_ok(_alive(bomb), "el bombardero sigue vivo")

	# El caza derriba al bombardero enemigo.
	var eb = w.spawn_unit(1, "bombardero", caza.position + Vector2(300, 0))
	caza.order_attack(eb)
	var tc: float = await _wait(60.0, func(): return w.team_units(1).is_empty())
	_ok(not _alive(eb) and _alive(caza), "el caza derriba al bombardero en %.0f s" % tc)

	# Objetivos cercanos y de lado: no deben quedarse dando vueltas sin disparar ni sin llegar.
	for case in [[86.0, 1.73], [70.0, -2.08], [120.0, 1.57], [40.0, 3.0]]:
		var f = w.spawn_unit(0, "caza", home + Vector2(300, 300))
		var prey = w.spawn_unit(1, "blindado_digital", f.position + f.fly_dir.rotated(case[1]) * case[0])
		prey.speed = 0.0
		f.order_attack(prey)
		await _wait(20.0)
		_ok(not _alive(prey) or prey.hp < prey.max_hp * 0.7, "caza contra blindado a %.0f px de lado (vida %.0f)" % [case[0], prey.hp if _alive(prey) else 0.0])
		if _alive(prey):
			prey.die()
		f.order_move(f.position + f.fly_dir.rotated(case[1]) * case[0])
		await _wait(15.0)
		_ok(f.state == Unit.State.IDLE, "el caza llega a un destino a %.0f px de lado" % case[0])
		f.die()
	var wing: Array = []
	for i in 4:
		wing.append(w.spawn_unit(0, "nodriza", home + Vector2(500.0 + 70.0 * float(i), 500.0)))
	for i in 4:
		wing[i].order_move(home + Vector2(300, 100) + Commands.formation_offset(i, 4))
	await _wait(25.0)
	var moving := 0
	for u in wing:
		if u.state != Unit.State.IDLE:
			moving += 1
		u.die()
	_ok(moving == 0, "cuatro nodrizas en formación acaban de llegar (%d en marcha)" % moving)

	# La infantería se defiende del aire y no persigue a los aviones por el mapa.
	var a = w.spawn_unit(0, "operador", home + Vector2(0, 260))
	var eh = w.spawn_unit(1, "helicoptero", home + Vector2(0, 400))
	eh.order_attack(a)
	await _wait(4.0)
	_ok(eh.hp < eh.max_hp, "el operador responde al helicóptero (%.0f de %.0f)" % [eh.hp, eh.max_hp])
	if _alive(eh):
		eh.die()
	var ec = w.spawn_unit(1, "caza", home + Vector2(1500, 0))
	a = w.spawn_unit(0, "operador", home + Vector2(0, 260))
	a.order_attack(ec)
	await _wait(3.0)
	_ok(not a.is_walking and a.position.distance_to(home + Vector2(0, 260)) < 80.0, "la infantería no persigue un caza lejano")
	if _alive(ec):
		ec.die()

	# Reparación junto al Aeródromo y órdenes en el borde del mapa.
	caza.hp = 100.0
	caza.order_move(ad.position)
	await _wait(12.0)
	_ok(caza.hp > 110.0, "el caza se repara junto al Aeródromo (%.0f)" % caza.hp)
	caza.order_move(Vector2(2, 2))
	await _wait(25.0)
	_ok(Rect2(Vector2.ZERO, w.MAP_SIZE).has_point(caza.position) and caza.state == Unit.State.IDLE, "en la esquina no sale del mapa: %s" % caza.position)
	_finish()


func _finish() -> void:
	print("AIR OK" if fails == 0 else "AIR FALLO: %d" % fails)
	quit(0 if fails == 0 else 1)
