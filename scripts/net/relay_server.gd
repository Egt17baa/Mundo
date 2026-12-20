class_name RelayServer
extends Node
## Relevo local de partidas por WebSocket (mismo protocolo que el Worker de Cloudflare: docs/RELEVO_PROTOCOLO.md).
## Sirve para las pruebas automáticas y para alojarlo en un PC propio. No interpreta nunca la carga de los DATA, no usa nada
## de lo recibido como ruta, método o script y no deserializa Variants.
## Arranque: `godot --headless --path . -s res://scripts/net/relay_main.gd -- [--port=7780] [--max-seconds=N]`.

# --- Límites (los mismos que el Worker)
const MAX_ROOMS := 500            ## salas abiertas en total
const MAX_PEERS := 200            ## conexiones en total
const MAX_CONNS_PER_IP := 8       ## conexiones simultáneas por IP
const MAX_ROOMS_PER_IP := 3       ## salas abiertas por IP
const MAX_JOINS_PER_MIN := 20     ## HELLO_JOIN por IP y minuto
const MAX_BAD_CODES := 10         ## códigos de sala erróneos antes de bloquear la IP
const BLOCK_MS := 600000          ## duración del bloqueo de IP (10 min)
const HELLO_TIMEOUT_MS := 5000    ## tiempo para enviar el HELLO
const MAX_CONTROL := 256          ## bytes máximos de un mensaje de control
const MAX_FAULTS := 5             ## faltas antes de desconectar
const MAX_DATA_UP := 65536        ## bytes máximos de un DATA invitado -> anfitrión
const MAX_DATA_DOWN := 524288     ## bytes máximos de un DATA anfitrión -> invitado
const BUCKET_RATE := 300.0 * 1024.0   ## bytes/s por conexión (cubeta de fichas)
const BUCKET_BURST := 1024.0 * 1024.0 ## ráfaga máxima de la cubeta
const MODE_RELIABLE := 2          ## modo de transferencia fiable de MultiplayerPeer
const STATS_MS := 60000
const CLOSE_GRACE_MS := 3000
const WS_BUF := 640 * 1024        ## búfer de cada WebSocket (cabe un DATA de 512 KB)

class Ip extends RefCounted:
	var conns := 0
	var rooms := 0
	var joins: Array = []
	var bad := 0
	var block_until := 0
	var last := 0


class Conn extends RefCounted:
	var id := 0
	var tcp: StreamPeerTCP
	var ws: WebSocketPeer
	var ip := ""
	var born := 0
	var ready := false        ## handshake HTTP completado y ruta leída
	var route := 0            ## 1 = /host, 2 = /join/<sala>
	var route_room := ""
	var kind := 0             ## 0 sin HELLO, 1 anfitrión, 2 invitado
	var room = null           ## Room
	var peer_id := 0
	var faults := 0
	var bucket := RelayServer.BUCKET_BURST   # el del anfitrión se amplía al crear la sala (por nº de invitados)
	var bucket_mult := 1.0
	var bucket_t := 0
	var closing := false
	var close_code := 1000
	var close_sent := false   ## el cierre se envía en el fotograma siguiente, cuando ya se ha volcado lo encolado (ERROR)
	var close_at := 0
	var detached := false
	var deny := ""            ## ERROR pendiente de enviar al abrirse (IP bloqueada)


class Room extends RefCounted:
	var code := ""
	var host: Conn
	var version := ""
	var max_guests := 1
	var guests := {}          ## id -> Conn
	var locked := false


var _tcp := TCPServer.new()
var conns: Dictionary = {}    ## id -> Conn
var rooms: Dictionary = {}    ## código -> Room
var _ips: Dictionary = {}     ## ip -> Ip
var _secret := PackedByteArray()
var _next_id := 1
var _stats_t := 0
var _house_t := 0
var port := 0
var max_conns_per_ip := MAX_CONNS_PER_IP   ## ajustable (las pruebas abren muchas conexiones desde 127.0.0.1)

# Estadísticas
var fwd_bytes := 0
var _fwd_mark := 0
var dropped_msgs := 0
var blocks := 0
var total_conns := 0


func start(p_port: int, bind_addr: String = "127.0.0.1") -> Error:
	port = p_port
	_secret = Crypto.new().generate_random_bytes(32)
	var err := _tcp.listen(p_port, bind_addr)
	_stats_t = Time.get_ticks_msec()
	_house_t = _stats_t
	return err


func stop() -> void:
	for c in conns.values():
		c.ws.close(1001)
	_tcp.stop()
	conns.clear()
	rooms.clear()


func _process(_d: float) -> void:
	if not _tcp.is_listening():
		return
	var now := Time.get_ticks_msec()
	var n := 0
	while _tcp.is_connection_available() and n < 100:
		n += 1
		_accept(_tcp.take_connection(), now)
	for c in conns.values():
		_service(c, now)
	if now - _house_t >= 1000:
		_house_t = now
		_housekeeping(now)
	if now - _stats_t >= STATS_MS:
		var dt := float(now - _stats_t) / 1000.0
		print("RELAY: salas %d, conexiones %d (total %d), reenviado %.1f KB/s, descartes %d, bloqueos %d" % [
			rooms.size(), conns.size(), total_conns, float(fwd_bytes - _fwd_mark) / 1024.0 / dt, dropped_msgs, blocks])
		_fwd_mark = fwd_bytes
		_stats_t = now


func _ip_info(ip: String) -> Ip:
	var i: Ip = _ips.get(ip)
	if i == null:
		i = Ip.new()
		_ips[ip] = i
	i.last = Time.get_ticks_msec()
	return i


func _accept(tcp: StreamPeerTCP, now: int) -> void:
	var ip := tcp.get_connected_host()
	var info := _ip_info(ip)
	if conns.size() >= MAX_PEERS or info.conns >= max_conns_per_ip:
		tcp.disconnect_from_host()
		return
	var c := Conn.new()
	c.id = _next_id
	_next_id += 1
	c.tcp = tcp
	c.ip = ip
	c.born = now
	c.bucket_t = now
	c.ws = WebSocketPeer.new()
	c.ws.inbound_buffer_size = WS_BUF
	c.ws.outbound_buffer_size = WS_BUF
	c.ws.max_queued_packets = 2048
	if c.ws.accept_stream(tcp) != OK:
		tcp.disconnect_from_host()
		return
	if info.block_until > now:
		c.deny = RelayProtocol.E_BLOCKED
	info.conns += 1
	total_conns += 1
	conns[c.id] = c


func _service(c: Conn, now: int) -> void:
	c.ws.poll()
	var st := c.ws.get_ready_state()
	if st == WebSocketPeer.STATE_CLOSED or (c.closing and now >= c.close_at):
		_remove(c)
		return
	if c.closing:
		if not c.close_sent and st == WebSocketPeer.STATE_OPEN:
			c.close_sent = true
			c.ws.close(c.close_code)
		return
	if st == WebSocketPeer.STATE_CONNECTING:
		if now - c.born > HELLO_TIMEOUT_MS:
			_remove(c)
		return
	if st != WebSocketPeer.STATE_OPEN:
		return
	if not c.ready:
		c.ready = true
		c.born = now   # el plazo del HELLO cuenta desde que se abre el WebSocket
		_read_route(c)
		if c.closing:
			return
		if c.deny != "":
			_deny(c, c.deny)
			return
	var n := 0
	while c.ws.get_available_packet_count() > 0 and n < 200 and not c.closing:
		n += 1
		var pkt := c.ws.get_packet()
		if c.ws.was_string_packet():
			_fault(c)
			continue
		_on_message(c, pkt, now)


## Ruta pedida: "/host" o "/join/<SALA>" (con o sin esquema y servidor delante). Otra cosa: se cierra.
func _read_route(c: Conn) -> void:
	var u := c.ws.get_requested_url()
	var i := u.find("://")
	if i >= 0:
		u = u.substr(i + 3)
		var j := u.find("/")
		u = u.substr(j) if j >= 0 else "/"
	u = u.split("?")[0]
	if u == "/host":
		c.route = 1
	elif u.begins_with("/join/"):
		var room := RelayProtocol.normalize_room(u.substr(6))
		if RelayProtocol.valid_room(room):
			c.route = 2
			c.route_room = room
	if c.route == 0:
		_close(c, 1008)


func _close(c: Conn, code: int) -> void:
	if c.closing:
		return
	c.closing = true
	c.close_at = Time.get_ticks_msec() + CLOSE_GRACE_MS
	c.close_code = code
	_detach(c)


func _deny(c: Conn, reason: String) -> void:
	_send(c, RelayProtocol.error_msg(reason))
	_close(c, 1000)


func _fault(c: Conn) -> void:
	c.faults += 1
	if c.faults >= MAX_FAULTS:
		_close(c, 1008)


func _send(c: Conn, pkt: PackedByteArray) -> void:
	if c != null and not c.closing and c.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		c.ws.send(pkt)


func _token(ip: String) -> String:
	var h := HMACContext.new()
	h.start(HashingContext.HASH_SHA256, _secret)
	h.update(ip.to_utf8_buffer())
	return h.finish().hex_encode().substr(0, 16)


func _on_message(c: Conn, pkt: PackedByteArray, now: int) -> void:
	if pkt.is_empty():
		_fault(c)
		return
	if int(pkt[0]) == RelayProtocol.DATA:
		_on_data(c, pkt, now)
		return
	if pkt.size() > MAX_CONTROL:
		_fault(c)
		return
	var r := RelayProtocol.Reader.new(pkt)
	var t := r.u8()
	match t:
		RelayProtocol.HELLO_HOST:
			var proto := r.str()
			var ver := r.str()
			var mg := r.u8()
			if not r.done() or c.kind != 0 or c.route != 1 or mg < 1 or mg > 3:
				_fault(c)
			elif proto != RelayProtocol.PROTO:
				_deny(c, RelayProtocol.E_VERSION)
			else:
				_hello_host(c, ver, mg)
		RelayProtocol.HELLO_JOIN:
			var proto2 := r.str()
			var ver2 := r.str()
			var room := r.str()
			if not r.done() or c.kind != 0 or c.route != 2:
				_fault(c)
			elif proto2 != RelayProtocol.PROTO:
				_deny(c, RelayProtocol.E_VERSION)
			else:
				_hello_join(c, ver2, RelayProtocol.normalize_room(room), now)
		RelayProtocol.LOCK, RelayProtocol.UNLOCK:
			if not r.done() or c.kind != 1:
				_fault(c)
			else:
				c.room.locked = (t == RelayProtocol.LOCK)
		RelayProtocol.KICK:
			var id := r.u32()
			if not r.done() or c.kind != 1:
				_fault(c)
			elif c.room.guests.has(id):
				var g: Conn = c.room.guests[id]
				_close(g, 1000)   # _detach avisa con PEER_LEFT al anfitrión
		_:
			_fault(c)


func _hello_host(c: Conn, version: String, max_guests: int) -> void:
	var info := _ip_info(c.ip)
	if rooms.size() >= MAX_ROOMS:
		_deny(c, RelayProtocol.E_SERVER_FULL)
		return
	if info.rooms >= MAX_ROOMS_PER_IP:
		_deny(c, RelayProtocol.E_TOO_MANY_ROOMS)
		return
	var room := Room.new()
	room.code = RelayProtocol.make_room_code()
	while rooms.has(room.code):
		room.code = RelayProtocol.make_room_code()
	room.host = c
	room.version = version
	room.max_guests = max_guests
	rooms[room.code] = room
	info.rooms += 1
	c.kind = 1
	c.room = room
	c.peer_id = 1
	c.bucket_mult = float(max_guests)   # el anfitrión envía a todos los invitados
	c.bucket = BUCKET_BURST * c.bucket_mult
	_send(c, RelayProtocol.room_msg(room.code))


func _hello_join(c: Conn, version: String, room_code: String, now: int) -> void:
	var info := _ip_info(c.ip)
	info.joins = info.joins.filter(func(t): return now - int(t) < 60000)
	if info.joins.size() >= MAX_JOINS_PER_MIN:
		_deny(c, RelayProtocol.E_BLOCKED)
		return
	info.joins.append(now)
	var room: Room = rooms.get(room_code) if room_code == c.route_room else null
	if room == null:
		info.bad += 1
		if info.bad >= MAX_BAD_CODES:
			info.bad = 0
			info.block_until = now + BLOCK_MS
			blocks += 1
			_deny(c, RelayProtocol.E_BLOCKED)
		else:
			_deny(c, RelayProtocol.E_NO_ROOM)
		return
	if room.version != version:
		_deny(c, RelayProtocol.E_VERSION)
	elif room.guests.size() >= room.max_guests:
		_deny(c, RelayProtocol.E_FULL)
	elif room.locked:
		_deny(c, RelayProtocol.E_STARTED)
	else:
		var id := 2 + int(randi() % 2147483646)
		while room.guests.has(id):
			id = 2 + int(randi() % 2147483646)
		c.kind = 2
		c.room = room
		c.peer_id = id
		room.guests[id] = c
		_send(c, RelayProtocol.joined(id))
		_send(room.host, RelayProtocol.peer_joined(id, _token(c.ip)))


func _on_data(c: Conn, pkt: PackedByteArray, now: int) -> void:
	if c.kind == 0:
		_fault(c)
		return
	var limit := MAX_DATA_DOWN if c.kind == 1 else MAX_DATA_UP
	if pkt.size() > limit:
		_close(c, 1009)
		return
	if pkt.size() <= RelayProtocol.DATA_HEADER or int(pkt[5]) >= RelayProtocol.GAME_CHANNELS or int(pkt[6]) > 2:
		_fault(c)
		return
	var to := pkt.decode_u32(1)
	var dest: Conn = null
	if c.kind == 2:
		if to == 1:
			dest = c.room.host
	else:
		dest = c.room.guests.get(to)
	if dest == null:
		_fault(c)
		return
	c.bucket = minf(BUCKET_BURST * c.bucket_mult, c.bucket + BUCKET_RATE * c.bucket_mult * float(now - c.bucket_t) / 1000.0)
	c.bucket_t = now
	if c.bucket < float(pkt.size()):
		if int(pkt[6]) == MODE_RELIABLE:
			# Nunca se descarta en silencio un DATA fiable (el juego se desincronizaría): se corta la conexión.
			dropped_msgs += 1
			_deny(c, RelayProtocol.E_RATE)
			return
		dropped_msgs += 1
		return
	c.bucket -= float(pkt.size())
	var out := pkt
	out.encode_u32(1, c.peer_id)   # el destino pasa a ser el origen
	fwd_bytes += out.size()
	_send(dest, out)


## Saca la conexión de su sala (una sola vez): el anfitrión cierra la sala; un invitado avisa con PEER_LEFT.
func _detach(c: Conn) -> void:
	if c.detached:
		return
	c.detached = true
	var room: Room = c.room
	if room == null:
		return
	if c.kind == 1:
		rooms.erase(room.code)
		_ip_info(c.ip).rooms = maxi(_ip_info(c.ip).rooms - 1, 0)
		for g in room.guests.values():
			_send(g, RelayProtocol.error_msg(RelayProtocol.E_HOST_LEFT))
			_close(g, 1000)
		room.guests.clear()
	elif c.kind == 2 and room.guests.has(c.peer_id):
		room.guests.erase(c.peer_id)
		_send(room.host, RelayProtocol.peer_left(c.peer_id))
	c.room = null


func _remove(c: Conn) -> void:
	if not conns.has(c.id):
		return
	_detach(c)
	conns.erase(c.id)
	var info := _ip_info(c.ip)
	info.conns = maxi(info.conns - 1, 0)
	if c.ws.get_ready_state() != WebSocketPeer.STATE_CLOSED:
		c.ws.close(1001)
	c.tcp.disconnect_from_host()


func _housekeeping(now: int) -> void:
	for c in conns.values():
		# HELLO obligatorio en 5 s
		if c.ready and c.kind == 0 and not c.closing and now - c.born > HELLO_TIMEOUT_MS:
			_close(c, 1008)
	for ip in _ips.keys():
		var i: Ip = _ips[ip]
		if i.conns == 0 and i.rooms == 0 and i.block_until < now and now - i.last > 600000:
			_ips.erase(ip)
