class_name MpTest
extends Node
## Prueba automática del multijugador (`-- --autotest-mp[=N]`, N = 2 a 4 jugadores): el anfitrión lanza N - 1 procesos más
## como invitados (`--autotest-mp-client`) en 127.0.0.1. Todas las IA juegan (las de los invitados solo por Commands y por
## la red).
## Al terminar el tiempo de juego, el anfitrión congela su mundo, pide al invitado su recuento de entidades y compara
## (el invitado solo conoce lo que su niebla le deja ver: el anfitrión calcula el recuento esperado).
## Casos negativos de seguridad: PIN incorrecto rechazado, un segundo cliente no puede entrar con la partida empezada,
## órdenes sobre entidades del otro equipo ignoradas, órdenes sobre objetivos que el equipo no conoce (unidad oculta,
## granja ajena) ignoradas, órdenes mal formadas descartadas, límite de ritmo, filtro de IPs, cambio de PIN tras 20 fallos y
## que el invitado NO reciba edificios ajenos que nunca ha visto (ni su cola o punto de reunión) ni unidades que no ve.
const DURATION := 300.0   ## segundos de juego
const SETTLE := 3.5       ## segundos reales de espera antes de comparar (las instantáneas llegan solas)
const MAX_KBS := 80.0
const WATCHDOG_MS := 480000

var main
var net: NetSession
var world
var is_client := false
var start_ms := 0
var combat_done := false
var phase := 0   # 0 jugando, 1 congelado esperando, 2 pidiendo informe, 3 terminado
var settle_t := 0.0
var report_wait := 0.0
var intruder_done := false
var reports := {}   # equipo del invitado -> informe
var probe_id := 0
var probe_pos := Vector2.ZERO
var probe_check_at := -1.0
var ever_seen := {}   # equipo -> {net_id: true}: edificios y granjas ajenos que su niebla ha visto alguna vez (medido por separado)
var leak_candidates := 0
var house_at := -1.0
var extra_fails: Array = []
var scouts: Array = []
var scouts_done := false


func setup(m, client: bool) -> void:
	main = m
	net = m.net
	net.allow_app = true
	is_client = client
	process_mode = Node.PROCESS_MODE_ALWAYS
	start_ms = Time.get_ticks_msec()
	net.app_message.connect(_on_app)
	net.peer_joined.connect(func(_i, _t): joins += 1)
	if not client:
		net.test_probe = _probe_guest
		_self_tests()


## Pruebas directas (sin red) del filtro de IPs y del cambio de PIN por fallos repetidos.
func _self_tests() -> void:
	for ip in ["127.0.0.1", "10.8.0.5", "172.16.0.1", "172.31.255.1", "192.168.1.20", "100.64.0.1", "100.127.1.1", "169.254.3.4",
			"::1", "fd12:3456::1", "fe80::1", "::ffff:192.168.0.7"]:
		if not NetSession.ip_allowed(ip):
			extra_fails.append("IP privada rechazada: " + ip)
	for ip in ["8.8.8.8", "172.32.0.1", "172.15.0.1", "100.128.0.1", "100.63.0.1", "193.168.1.1", "11.0.0.1", "2001:db8::1",
			"2a00:1450::1", "::ffff:8.8.8.8", "", "abc", "300.1.1.1"]:
		if NetSession.ip_allowed(ip):
			extra_fails.append("IP pública aceptada: " + ip)
	var old_pin := net.pin
	var old_fails := net.auth_failures
	var got: Array = []
	var cb := func(p): got.append(p)
	net.pin_changed.connect(cb)
	for i in NetSession.MAX_ROOM_FAILS:
		net._register_failure("10.99.99.%d" % i)
	net.pin_changed.disconnect(cb)
	if got.size() != 1 or got[0] != net.pin or net.pin.length() != old_pin.length():
		extra_fails.append("el PIN no cambió tras %d fallos" % NetSession.MAX_ROOM_FAILS)
	if net.peer != null:
		net.peer.refuse_new_connections = false
	net.pin = old_pin
	net.auth_failures = old_fails
	net._ip_fails.clear()
	net._room_fails = 0
	print("AUTOTEST MP: filtro de IPs y cambio de PIN comprobados (%d fallos)" % extra_fails.size())


## Se llama al empezar el tick de cada invitado: anota (con su propia comprobación de visibilidad) qué edificios y granjas
## ajenos ha visto ya ese equipo, y cuántos están explorados pero no a la vista (candidatos a filtración).
func _probe_guest(g) -> void:
	if g.fog == null or world == null:
		return
	var ev: Dictionary = ever_seen.get(g.team, {})
	ever_seen[g.team] = ev
	for b in world.buildings:
		if b.dead or b.team == g.team:
			continue
		if g.fog.is_visible_at(b.position):
			ev[b.net_id] = true
		elif g.fog.is_explored_at(b.position) and not ev.has(b.net_id):
			leak_candidates += 1
	for r in world.resources:
		if r.is_farm and not r.dead and r.team != g.team and g.fog.is_visible_at(r.position):
			ev[r.net_id] = true


## Anfitrión: lanza otro proceso del juego (`--autotest-mp-client` o `--autotest-mp-intruder`).
static func spawn_process(port: int, pin: String, mode: String) -> int:
	var args := PackedStringArray()
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	args.append_array(["--path", ProjectSettings.globalize_path("res://"), "--", mode,
		"--join=127.0.0.1", "--port=%d" % port, "--pin=%s" % pin])
	return OS.create_process(OS.get_executable_path(), args)


func _process(delta: float) -> void:
	if Time.get_ticks_msec() - start_ms > WATCHDOG_MS:
		_fail("tiempo límite")
		return
	world = main.world
	if is_client or world == null or not world.started:
		return
	match phase:
		0:
			if not combat_done and world.elapsed >= 40.0:
				combat_done = true
				_inject_combat()
			if not intruder_done and world.elapsed >= 20.0:
				# Con la partida empezada y llena, ni siquiera con el PIN correcto se puede entrar.
				intruder_done = true
				MpTest.spawn_process(main.net_port, net.pin, "--autotest-mp-intruder")
			if scouts.is_empty() and world.elapsed >= 100.0 and not scouts_done:
				_spawn_scouts()
			if not scouts.is_empty() and world.elapsed >= 130.0:
				_remove_scouts()
			if house_at > 0.0 and world.elapsed >= house_at:
				_place_probe_house()
			if probe_id == 0 and world.elapsed >= 60.0:
				_start_probe()
			if probe_check_at > 0.0 and world.elapsed >= probe_check_at:
				probe_check_at = -1.0
				_check_probe()
			if world.elapsed >= DURATION or world.game_over:
				phase = 1
				print("AUTOTEST MP: fin de la partida a t=%ds, congelando el anfitrión" % int(world.elapsed))
				main.get_tree().paused = true
		1:
			settle_t += delta / maxf(Engine.time_scale, 0.01)
			if settle_t >= SETTLE:
				phase = 2
				net.send_app("check", null)
		2:
			report_wait += delta / maxf(Engine.time_scale, 0.01)
			if report_wait > 20.0:
				_fail("el invitado no respondió al recuento")


## Aldeano propio e inmóvil del anfitrión: el invitado intentará darle órdenes (deben ignorarse).
func _start_probe() -> void:
	var tc = world.get_tc(0)
	if tc == null:
		return
	probe_pos = tc.position + Vector2(0, 150)
	var u = world.spawn_unit(0, "aldeano", probe_pos)
	u.ai_ignore = true
	probe_id = u.net_id
	probe_pos = u.position
	probe_check_at = world.elapsed + 12.0
	net.send_app("probe", {"id": probe_id, "tc": tc.net_id})


var joins := 0
var probe_ok := true
var probe_detail := ""


func _check_probe() -> void:
	_check_unknown_targets()
	var u = world.entity_by_id(probe_id)
	if u == null:
		probe_ok = false
		probe_detail = "el aldeano de prueba ya no existe"
		return
	# Los aldeanos que pasan al lado lo empujan unos píxeles (separación); una orden hostil (ir a (100, 100)) lo
	# habría llevado cientos de píxeles en 12 s o lo tendría aún en marcha.
	if u.position.distance_to(probe_pos) > 48.0 or u.state != Unit.State.IDLE:
		probe_ok = false
		probe_detail = "el invitado movió una unidad del anfitrión (pos %s, estado %d)" % [str(u.position), u.state]
	else:
		probe_detail = "la unidad ajena ignoró las órdenes"


## Un hondero de cada invitado se asoma 30 s a la base del anfitrión (sus edificios quedan explorados y «recordados»); al
## retirarlo, el anfitrión construye una casa en esa zona: explorada pero fuera de la vista, no debe llegar al invitado.
func _spawn_scouts() -> void:
	var tc = world.get_tc(0)
	if tc == null:
		return
	for g in net.guests.values():
		var u = world.spawn_unit(g.team, "hondero", tc.position + Vector2(170 + 12 * g.team, 12 * g.team))
		u.ai_ignore = true
		u.max_hp = 99999.0   # que la defensa del anfitrión no lo mate antes de que el invitado vea la base
		u.hp = 99999.0
		scouts.append(u)
	scouts_done = scouts.is_empty()
	print("AUTOTEST MP: exploradores de los invitados en la base del anfitrión")


func _remove_scouts() -> void:
	scouts_done = true
	for u in scouts:
		if Entity.alive(u):
			u.killer_team = -2
			u.die()
	scouts.clear()
	# La niebla de los invitados se recalcula por intervalos: si la casa se pusiera ya, su niebla aún «vería» la zona
	# de los exploradores muertos y la contaría como vista. Se coloca unos segundos después.
	house_at = world.elapsed + 3.0
	print("AUTOTEST MP: exploradores retirados")


## Coloca la casa de control en zona explorada y no vista por ningún invitado (tras recalcularse su niebla).
func _place_probe_house() -> void:
	house_at = -1.0
	var tc = world.get_tc(0)
	if tc == null:
		return
	# Busca el sitio que más invitados tengan explorado sin verlo ahora (sin los exploradores, otras unidades suyas
	# pueden seguir mirando parte de la base). Basta con uno: la filtración se comprueba por invitado. Si no hay
	# ninguno, cae al primer sitio libre.
	var chosen := Vector2.INF
	var best := 0
	for i in 72:
		var p: Vector2 = tc.position + Vector2.from_angle(float(i) * 0.61) * (150.0 + float(i) * 6.0)
		if not world.can_place("casa", p):
			continue
		if chosen == Vector2.INF:
			chosen = p
		var score := 0
		for g in net.guests.values():
			if g.fog != null and g.fog.is_explored_at(p) and not g.fog.is_visible_at(p):
				score += 1
		if score > best:
			best = score
			chosen = p
			if best == net.guests.size():
				break
	var found := best > 0
	if chosen != Vector2.INF:
		world.spawn_building(0, "casa", chosen, true)
	print("AUTOTEST MP: casa nueva en zona explorada%s" % ("" if found else " (sitio de reserva: ninguno sin ver)"))


## Órdenes de un invitado sobre un objetivo que su equipo no conoce o sobre una granja ajena: `Commands` debe ignorarlas.
func _check_unknown_targets() -> void:
	var tc = world.get_tc(0)
	if tc == null:
		return
	var farm = world.spawn_resource("food", tc.position + Vector2(-150, 150), 450.0, true, 0)
	for g in net.guests.values():
		var gu = null
		for u in world.team_units(g.team):
			if u.is_villager():
				gu = u
				break
		if gu == null:
			continue
		var far := Vector2(15, 15)
		if not net.guest_knows(g.team, probe_id):
			Commands.execute(world, g.team, {"t": "attack", "ids": [gu.net_id], "target": probe_id, "q": true})
			if gu.target != null and gu.target.net_id == probe_id:
				extra_fails.append("el equipo %d atacó una unidad que no conoce" % g.team)
			gu.stop()
			Commands.execute(world, g.team, {"t": "order", "ids": [gu.net_id], "pos": far, "target": probe_id, "q": true})
			if gu.move_target.distance_to(far) < 5.0:
				extra_fails.append("el equipo %d dio una orden sobre una unidad que no conoce" % g.team)
			gu.stop()
		Commands.execute(world, g.team, {"t": "gather", "ids": [gu.net_id], "target": farm.net_id, "q": true})
		if gu.target == farm:
			extra_fails.append("el equipo %d recogió de una granja ajena" % g.team)
		gu.stop()
	print("AUTOTEST MP: órdenes sobre objetivos desconocidos comprobadas")


## Combate dirigido en la isla central para ejercitar proyectiles, daño y muertes por la red.
func _inject_combat() -> void:
	var c := World.MAP_SIZE * 0.5
	for i in 6:
		var a = world.spawn_unit(0, "hondero", c + Vector2(-70, -50 + i * 20))
		var b = world.spawn_unit(1, "hondero", c + Vector2(70, -50 + i * 20))
		a.order_move(c + Vector2(60, 0), true)
		b.order_move(c + Vector2(-60, 0), true)


func _on_app(kind: String, data) -> void:
	if kind == "probe" and is_client and data is Dictionary:
		# Órdenes sobre entidades del otro equipo (deben ignorarse), una orden mal formada y una ráfaga de órdenes.
		var id := int(data["id"])
		var tc := int(data["tc"])
		net.send_command({"t": "move", "ids": [id], "pos": Vector2(100, 100)})
		net.send_command({"t": "stop", "ids": [id]})
		net.send_command({"t": "attack", "ids": [id], "target": tc})
		net.send_command({"t": "train", "id": tc, "kind": "aldeano", "n": 5})
		net.send_command({"t": "cancel_all", "id": tc})
		net.send_command({"t": "rally", "id": tc, "pos": Vector2(50, 50)})
		net.send_command({"t": "move", "ids": ["x"], "pos": "no"})
		for i in 200:
			net.send_command({"t": "stop", "ids": []})
		print("AUTOTEST MP CLIENTE: órdenes hostiles enviadas")
	elif kind == "check" and is_client:
		var counts := net.world_counts()
		var kb := net.bandwidth_kbs()
		var w = main.world
		var fu: Array = []
		var fb: Array = []
		var fr: Array = []
		var q := 0
		for u in w.units:
			if u.team != w.local_team:
				fu.append(u.net_id)
		for b in w.buildings:
			if b.team != w.local_team:
				fb.append(b.net_id)
				q += b.queue.size() + (1 if b.has_rally else 0)
		for r in w.resources:
			if r.is_farm and r.team != w.local_team:
				fr.append(r.net_id)
		net.send_app("report", {"team": w.local_team, "counts": counts, "rtt": net.rtt_avg(), "rtt_n": net.rtt_n,
			"kb_in": kb.y, "kb_out": kb.x, "fu": fu, "fb": fb, "fr": fr, "fq": q})
		print("AUTOTEST MP CLIENTE: recuento enviado %s" % str(counts))
		net.ended = true
		await get_tree().create_timer(1.0, true, false, true).timeout
		main._quit(0)
	elif kind == "report" and not is_client and phase == 2 and data is Dictionary:
		reports[int(data.get("team", -1))] = data
		if reports.size() >= main.mp_players - 1:
			phase = 3
			_compare(reports)


func _compare(all: Dictionary) -> void:
	var fails: Array = []
	var expected: int = main.mp_players - 1
	var rtt_ok := true
	for team in all:
		var rep: Dictionary = all[team]
		var host_c := net.world_counts(int(team))   # lo que ese equipo debe conocer
		var guest_c: Dictionary = rep["counts"]
		for k in host_c:
			if host_c[k] != guest_c.get(k, -1):
				fails.append("equipo %d, %s: anfitrión %d / invitado %s" % [team, k, int(host_c[k]), str(guest_c.get(k, "?"))])
		print("AUTOTEST MP: anfitrión (visto por el equipo %d) %s" % [team, str(host_c)])
		print("AUTOTEST MP: invitado %d  %s" % [team, str(guest_c)])
		_compare_visibility(int(team), rep, fails)
		print("AUTOTEST MP: invitado %d: RTT medio %.1f ms (%d pings)" % [team, float(rep["rtt"]), int(rep["rtt_n"])])
		if int(rep["rtt_n"]) == 0:
			rtt_ok = false
	var kb := net.bandwidth_kbs()
	var total_units := 0
	var all_c := net.world_counts()
	for t in main.world.teams.size():
		total_units += int(all_c.get("u%d" % t, 0))
	print("AUTOTEST MP: RTT medio anfitrión %.1f ms (%d pings)" % [net.rtt_avg(), net.rtt_n])
	print("AUTOTEST MP: ancho de banda anfitrión->invitados %.1f KB/s de media (pico %.1f), invitados->anfitrión %.1f KB/s" % [
		kb.x, net.peak_out_kbs, kb.y])
	if total_units < 10 * expected:
		fails.append("partida demasiado pobre (pocas unidades)")
	var sec := "intrusos: fallos de autenticación %d, rechazos de aforo %d (ENet rechaza antes en el transporte); órdenes descartadas por ritmo %d; %s" % [
		net.auth_failures, net.refused_full, net.dropped_cmds, probe_detail]
	print("AUTOTEST MP: seguridad: " + sec)
	if net.auth_failures < 1:
		fails.append("el cliente con PIN incorrecto no fue rechazado")
	if joins != expected:
		fails.append("se han conectado %d invitados en lugar de %d" % [joins, expected])
	if net.guests.size() != expected:
		fails.append("hay %d invitados conectados en lugar de %d" % [net.guests.size(), expected])
	if probe_id == 0 or not probe_ok or probe_detail == "":
		fails.append("prueba de órdenes hostiles: " + probe_detail)
	if net.dropped_cmds < 1:
		fails.append("el límite de ritmo de órdenes no descartó la ráfaga")
	for g in net.guests.values():
		if g.strikes < 1:
			fails.append("la orden mal formada no se contabilizó")
	print("AUTOTEST MP: edificios ajenos explorados y no vistos (candidatos a filtración, no enviados): %d tick-invitado" % leak_candidates)
	if leak_candidates == 0:
		fails.append("la prueba no generó ningún edificio explorado y no visible")
	fails.append_array(extra_fails)
	if not rtt_ok:
		fails.append("sin medidas de latencia")
	if kb.x > MAX_KBS * float(expected):
		fails.append("demasiado ancho de banda: %.1f KB/s" % kb.x)
	net.ended = true
	if fails.is_empty():
		print("AUTOTEST MP OK")
		main._quit(0)
	else:
		_fail("; ".join(PackedStringArray(fails)))


## El invitado NO debe tener entidades ajenas que no ha visto: unidades solo las que ve ahora; edificios y granjas ajenos solo
## los que su niebla ha visto alguna vez (recuerdos) y todos los que ve ahora; sin cola ni punto de reunión de edificios ajenos.
func _compare_visibility(team: int, rep: Dictionary, fails: Array) -> void:
	var fg = world.fogs.get(team)
	if fg == null:
		fails.append("equipo %d: sin niebla en el anfitrión" % team)
		return
	var ev: Dictionary = ever_seen.get(team, {})
	var want_u := {}
	for u in world.units:
		if not u.dead and u.team != team and fg.is_visible_at(u.position) and world.is_detected(u, team):
			want_u[u.net_id] = true
	var got_u := {}
	for id in rep.get("fu", []):
		got_u[int(id)] = true
	for id in want_u:
		if not got_u.has(id):
			fails.append("equipo %d: no recibe la unidad visible %d" % [team, id])
	for id in got_u:
		if not want_u.has(id):
			fails.append("equipo %d: recibe la unidad ajena %d que no ve" % [team, id])
	var got_b := {}
	for id in rep.get("fb", []):
		got_b[int(id)] = true
		if not ev.has(int(id)):
			fails.append("equipo %d: recibe el edificio ajeno %d que nunca ha visto" % [team, int(id)])
	for id in rep.get("fr", []):
		if not ev.has(int(id)):
			fails.append("equipo %d: recibe la granja ajena %d que nunca ha visto" % [team, int(id)])
	for b in world.buildings:
		if not b.dead and b.team != team and fg.is_visible_at(b.position) and not got_b.has(b.net_id):
			fails.append("equipo %d: no recibe el edificio visible %d" % [team, b.net_id])
	if int(rep.get("fq", 0)) != 0:
		fails.append("equipo %d: recibe cola o punto de reunión de edificios ajenos (%d)" % [team, int(rep["fq"])])
	if got_b.is_empty():
		fails.append("equipo %d: no recuerda ningún edificio del anfitrión (la prueba de exploración no se ejerció)" % team)
	print("AUTOTEST MP: invitado %d: %d unidades, %d edificios y %d granjas ajenos recibidos; %d vistos alguna vez" % [
		team, got_u.size(), got_b.size(), rep.get("fr", []).size(), ev.size()])


func _fail(reason: String) -> void:
	print("AUTOTEST MP FALLO: %s" % reason)
	main._quit(1)
