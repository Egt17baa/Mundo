class_name MpTest
extends Node
## Prueba automática del multijugador (`-- --autotest-mp[=N]`, N = 2 a 4 jugadores): el anfitrión lanza N - 1 procesos más
## como invitados (`--autotest-mp-client`) en 127.0.0.1. Todas las IA juegan (las de los invitados solo por Commands y por
## la red).
## Al terminar el tiempo de juego, el anfitrión congela su mundo, pide al invitado su recuento de entidades y compara
## (el invitado solo conoce lo que su niebla le deja ver: el anfitrión calcula el recuento esperado).
## Casos negativos de seguridad: PIN incorrecto rechazado, un segundo cliente no puede entrar con la partida empezada,
## órdenes sobre entidades del otro equipo ignoradas, órdenes mal formadas descartadas y límite de ritmo.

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


func setup(m, client: bool) -> void:
	main = m
	net = m.net
	net.allow_app = true
	is_client = client
	process_mode = Node.PROCESS_MODE_ALWAYS
	start_ms = Time.get_ticks_msec()
	net.app_message.connect(_on_app)
	net.peer_joined.connect(func(_i, _t): joins += 1)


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
	var u = world.entity_by_id(probe_id)
	if u == null:
		probe_ok = false
		probe_detail = "el aldeano de prueba ya no existe"
		return
	if u.position.distance_to(probe_pos) > 12.0 or u.state != Unit.State.IDLE:
		probe_ok = false
		probe_detail = "el invitado movió una unidad del anfitrión (pos %s, estado %d)" % [str(u.position), u.state]
	else:
		probe_detail = "la unidad ajena ignoró las órdenes"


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
		net.send_app("report", {"team": main.world.local_team, "counts": counts, "rtt": net.rtt_avg(), "rtt_n": net.rtt_n,
			"kb_in": kb.y, "kb_out": kb.x})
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


func _fail(reason: String) -> void:
	print("AUTOTEST MP FALLO: %s" % reason)
	main._quit(1)
