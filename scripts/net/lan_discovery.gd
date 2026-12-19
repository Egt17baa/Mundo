class_name LanDiscovery
extends Node
## Descubrimiento de partidas en la red local (ver docs/ARQUITECTURA.md §8b).
## Anfitrión: `start_announcing(info)` emite cada segundo un paquete UDP por difusión (puerto 7778) con el nombre
## de la partida, jugadores conectados/máximo, versión y puerto del juego. NUNCA lleva el código de la sala.
## Cliente: `start_listening()` escucha y mantiene `games` (lista de partidas vistas en los últimos 4 s).
## Los paquetes recibidos se tratan como no fiables: tamaño acotado, solo JSON con tipos simples y textos saneados.

const PORT := 7778
const MAGIC := "MDI-LAN1"
const EXPIRE_MS := 4000
const MAX_PACKET := 300

signal games_changed

## Solo pruebas: anuncia únicamente al propio equipo (127.0.0.1).
var loopback_only := false
var announcing := false
var listening := false
var info := {}
## Cada partida: {ip, name, count, max, version, port, seen (ms)}.
var games: Array = []
var bind_error := OK
var _udp_out: PacketPeerUDP
var _udp_in: PacketPeerUDP
var _next_send := 0
var _sig := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func start_announcing(i: Dictionary) -> void:
	info = i
	announcing = true
	if _udp_out == null:
		_udp_out = PacketPeerUDP.new()
		_udp_out.set_broadcast_enabled(true)
	_next_send = 0


func update_info(i: Dictionary) -> void:
	info = i
	_next_send = 0   # avisa al momento de que ha cambiado el número de jugadores


func stop_announcing() -> void:
	announcing = false
	if _udp_out != null:
		_udp_out.close()
		_udp_out = null


func start_listening() -> void:
	if listening:
		return
	games.clear()
	_udp_in = PacketPeerUDP.new()
	_udp_in.set_broadcast_enabled(true)
	bind_error = _udp_in.bind(PORT)
	listening = bind_error == OK


func stop_listening() -> void:
	listening = false
	if _udp_in != null:
		_udp_in.close()
		_udp_in = null
	games.clear()


func stop() -> void:
	stop_announcing()
	stop_listening()


## Direcciones de difusión: la general y la de cada red /24 local.
func _targets() -> Array:
	if loopback_only:
		return ["127.0.0.1"]
	var out: Array = ["255.255.255.255"]
	for ip in NetSession.local_ips():
		var p := String(ip).split(".")
		if p.size() == 4:
			var b := "%s.%s.%s.255" % [p[0], p[1], p[2]]
			if not (b in out):
				out.append(b)
	return out


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if announcing and _udp_out != null and now >= _next_send:
		_next_send = now + 1000
		var d := {"m": MAGIC, "n": String(info.get("name", "")).substr(0, 24), "c": int(info.get("count", 1)),
			"x": int(info.get("max", 2)), "v": String(info.get("version", "")).substr(0, 16),
			"p": int(info.get("port", NetSession.DEFAULT_PORT))}
		var pkt := JSON.stringify(d).to_utf8_buffer()
		for t in _targets():
			_udp_out.set_dest_address(t, PORT)
			_udp_out.put_packet(pkt)
	if listening and _udp_in != null:
		var n := 0
		while _udp_in.get_available_packet_count() > 0 and n < 50:
			n += 1
			var pkt := _udp_in.get_packet()
			var ip := _udp_in.get_packet_ip()
			if pkt.size() > 0 and pkt.size() <= MAX_PACKET and ip != "":
				_accept(ip, pkt, now)
		var before := games.size()
		games = games.filter(func(g): return now - int(g["seen"]) <= EXPIRE_MS)
		_emit_if_changed(before)


func _accept(ip: String, pkt: PackedByteArray, now: int) -> void:
	var v = JSON.parse_string(pkt.get_string_from_utf8())
	if not (v is Dictionary) or v.get("m") != MAGIC:
		return
	if not (v.get("n") is String and v.get("v") is String) or not (v.get("c") is float or v.get("c") is int) \
			or not (v.get("x") is float or v.get("x") is int) or not (v.get("p") is float or v.get("p") is int):
		return
	var g := {"ip": ip, "name": NetSession.clean_name(String(v["n"])), "count": clampi(int(v["c"]), 1, 4),
		"max": clampi(int(v["x"]), 2, 4), "version": NetSession.clean_name(String(v["v"])),
		"port": clampi(int(v["p"]), 1024, 65535), "seen": now}
	if g["name"] == "":
		g["name"] = "Partida"
	var before := games.size()
	var found := false
	for i in games.size():
		if games[i]["ip"] == ip and games[i]["port"] == g["port"]:
			games[i] = g
			found = true
	if not found and games.size() < 20:
		games.append(g)
	_emit_if_changed(before if found else -1)


func _emit_if_changed(_before: int) -> void:
	var s := ""
	for g in games:
		s += "%s:%d:%s:%d/%d:%s;" % [g["ip"], g["port"], g["name"], g["count"], g["max"], g["version"]]
	if s != _sig:
		_sig = s
		games_changed.emit()
