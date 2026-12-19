extends SceneTree
## Arranque del relevo local: godot --headless --path . -s res://scripts/net/relay_main.gd -- [--port=7780] [--bind=127.0.0.1] [--max-seconds=N]

var server: RelayServer
var deadline_ms := 0


func _initialize() -> void:
	var port := RelayConfig.LOCAL_PORT
	var max_s := 0.0
	var bind_addr := "127.0.0.1"
	var conns_ip := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = int(a.substr(7))
		elif a.begins_with("--max-conns-ip="):
			conns_ip = int(a.substr(15))
		elif a.begins_with("--bind="):
			bind_addr = a.substr(7)
		elif a.begins_with("--max-seconds="):
			max_s = float(a.substr(14))
	Engine.max_fps = 100
	server = RelayServer.new()
	if conns_ip > 0:
		server.max_conns_per_ip = conns_ip
	root.add_child(server)
	var err := server.start(port, bind_addr)
	if err != OK:
		print("RELAY: no se pudo abrir el puerto TCP %d (%s)" % [port, error_string(err)])
		quit(1)
		return
	print("RELAY: escuchando en %s:%d (WebSocket sin cifrar). El juego solo admite ws:// hacia 127.0.0.1/localhost; " % [bind_addr, port]
		+ "desde otro equipo exige wss://, p. ej. detrás de un proxy TLS (con --bind=0.0.0.0 solo si lo protege uno).")
	if max_s > 0.0:
		deadline_ms = Time.get_ticks_msec() + int(max_s * 1000.0)


func _process(_delta: float) -> bool:
	if deadline_ms > 0 and Time.get_ticks_msec() >= deadline_ms:
		print("RELAY: tiempo máximo alcanzado; cerrando")
		quit(0)
	return false
