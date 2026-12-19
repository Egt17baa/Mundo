class_name RelayPeer
extends MultiplayerPeerExtension
## Transporte de SceneMultiplayer a través del relevo por WebSocket (docs/RELEVO_PROTOCOLO.md). El anfitrión es el id 1;
## cada invitado recibe su id del relevo. Todo viaja fiable y ordenado (TCP); el modo se conserva en el mensaje solo para
## que SceneMultiplayer reciba el que se usó al enviar.
##
## Nunca cierra la conexión dentro de las señales que emite desde `_poll` (Godot se cae si se libera el peer ahí):
## `lost` avisa y quien la recibe cierra después (NetSession lo difiere).

## El anfitrión ya tiene sala.
signal room_ready(code: String)
## La conexión con el relevo se ha perdido o ha sido rechazada (reason puede ser ""; ver `last_error`).
signal lost(reason: String)

const CONNECT_TIMEOUT_MS := 12000
const MAX_PAYLOAD_HOST := 524288 - RelayProtocol.DATA_HEADER   ## lo que admite el relevo de anfitrión a invitado
const MAX_PAYLOAD_GUEST := 65536 - RelayProtocol.DATA_HEADER    ## lo que admite el relevo de invitado a anfitrión
const BUF := 1024 * 1024
const OUT_BUF_HOST := 4 * 1024 * 1024   ## el anfitrión envía a hasta 3 invitados: cada envío se copia por destinatario
const IDLE_MS := 15000        ## sin recibir nada durante este tiempo, el otro extremo se da por perdido
const KEEPALIVE_MS := 5000    ## cada cuánto se envía una señal de vida (DATA de 1 byte en el canal reservado)

var room_code := ""
var last_error := ""
var is_host_side := false

var _ws := WebSocketPeer.new()
var _status := MultiplayerPeer.CONNECTION_CONNECTING
var _unique_id := 0
var _peers := {}      # id -> token (solo los invitados presentes; el anfitrión no figura)
var _in: Array = []   # paquetes recibidos: {from, ch, mode, data}
var _target := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _chan := 0
var _refuse := false
var _lock_sent := false
var _hello: PackedByteArray
var _hello_sent := false
var _t0 := 0
var _finished := false
var _opened := false
var _last_rx := 0               ## invitado: última recepción del relevo
var _peer_rx := {}              ## anfitrión: id -> última recepción de ese invitado
var _next_ka := 0
## Solo pruebas: congela el peer (no recibe ni envía), como una red que se cae sin cerrar el WebSocket.
var test_freeze := false


func start_host(url: String, version: String, max_guests: int) -> Error:
	is_host_side = true
	_unique_id = 1
	_hello = RelayProtocol.hello_host(version, max_guests)
	return _start(url.trim_suffix("/") + "/host")


func start_join(url: String, version: String, room: String) -> Error:
	is_host_side = false
	room_code = RelayProtocol.normalize_room(room)
	if not RelayProtocol.valid_room(room_code):
		return ERR_INVALID_PARAMETER
	_unique_id = 2 + (randi() % 1000000)   # provisional hasta recibir JOINED
	_hello = RelayProtocol.hello_join(version, room_code)
	return _start(url.trim_suffix("/") + "/join/" + room_code)


func _start(full_url: String) -> Error:
	if not RelayConfig.url_allowed(full_url):
		return ERR_INVALID_PARAMETER
	_ws.inbound_buffer_size = BUF
	_ws.outbound_buffer_size = OUT_BUF_HOST if is_host_side else BUF
	_ws.max_queued_packets = 4096
	_t0 = Time.get_ticks_msec()
	var tls: TLSOptions = TLSOptions.client() if full_url.begins_with("wss://") else null
	return _ws.connect_to_url(full_url, tls)


## Token del origen de un invitado (solo el anfitrión), para contar fallos por origen sin conocer su IP.
func peer_token(id: int) -> String:
	return String(_peers.get(id, ""))


func lock(on: bool) -> void:
	_refuse = on
	_send_lock()


func _send_lock() -> void:
	if not is_host_side or _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if _lock_sent == _refuse:
		return
	_lock_sent = _refuse
	_ws.send(RelayProtocol.simple(RelayProtocol.LOCK if _refuse else RelayProtocol.UNLOCK))


func _fail(reason: String) -> void:
	if _finished:
		return
	_finished = true
	if last_error == "":
		last_error = reason
	var was := _status
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	var ids := _peers.keys()
	_peers.clear()
	_peer_rx.clear()
	if is_host_side:
		for id in ids:
			peer_disconnected.emit(id)
	elif was == MultiplayerPeer.CONNECTION_CONNECTED:
		peer_disconnected.emit(1)
	lost.emit(last_error)


func _poll() -> void:
	if _finished or test_freeze:
		return
	_ws.poll()
	var st := _ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN and not _hello_sent:
		_hello_sent = true
		_opened = true
		_ws.send(_hello)
	var n := 0
	while not _finished and _ws.get_available_packet_count() > 0 and n < 500:
		n += 1
		var pkt := _ws.get_packet()
		if _ws.was_string_packet():
			continue
		_handle(pkt)
	if _finished:
		return
	if _status == MultiplayerPeer.CONNECTION_CONNECTED and st == WebSocketPeer.STATE_OPEN:
		_watchdog()
		if _finished:
			return
	if st == WebSocketPeer.STATE_CLOSED:
		_fail("Se ha perdido la conexión con el servidor" if _opened else "No se ha podido conectar con el servidor")
	elif _status == MultiplayerPeer.CONNECTION_CONNECTING and Time.get_ticks_msec() - _t0 > CONNECT_TIMEOUT_MS:
		_fail("No se ha podido conectar con el servidor")


## Vigilante de inactividad y señal de vida. Las señales (`peer_disconnected`, `lost`) salen de aquí, dentro de `poll`:
## quien las recibe no debe cerrar el peer en el acto (NetSession difiere el cierre).
func _watchdog() -> void:
	var now := Time.get_ticks_msec()
	if now >= _next_ka:
		_next_ka = now + KEEPALIVE_MS
		var ka := RelayProtocol.data_msg(1, RelayProtocol.KEEPALIVE_CH, 0, PackedByteArray([0]))
		if is_host_side:
			for id in _peers:
				ka.encode_u32(1, id)
				_ws.send(ka)
		else:
			_ws.send(ka)
	if is_host_side:
		for id in _peers.keys():
			if now - int(_peer_rx.get(id, now)) > IDLE_MS:
				_peers.erase(id)
				_peer_rx.erase(id)
				_ws.send(RelayProtocol.kick(id))
				peer_disconnected.emit(id)
	elif now - _last_rx > IDLE_MS:
		last_error = "Se ha perdido la conexión con el anfitrión"
		_fail(last_error)


func _handle(pkt: PackedByteArray) -> void:
	if pkt.is_empty():
		return
	_last_rx = Time.get_ticks_msec()
	var t := int(pkt[0])
	if t == RelayProtocol.DATA:
		_handle_data(pkt)
		return
	var r := RelayProtocol.Reader.new(pkt)
	r.u8()
	match t:
		RelayProtocol.ERROR:
			var why := r.str(RelayProtocol.MAX_ERR)
			if r.ok:
				last_error = why
				_fail(why)
		RelayProtocol.ROOM:
			var code := r.str()
			if is_host_side and r.done() and _status == MultiplayerPeer.CONNECTION_CONNECTING:
				room_code = code
				_status = MultiplayerPeer.CONNECTION_CONNECTED
				_next_ka = Time.get_ticks_msec() + KEEPALIVE_MS
				_send_lock()
				room_ready.emit(code)
		RelayProtocol.JOINED:
			var id := r.u32()
			if not is_host_side and r.done() and _status == MultiplayerPeer.CONNECTION_CONNECTING and id >= 2:
				_unique_id = id
				_status = MultiplayerPeer.CONNECTION_CONNECTED
				_last_rx = Time.get_ticks_msec()
				_next_ka = _last_rx + KEEPALIVE_MS
				peer_connected.emit(1)
		RelayProtocol.PEER_JOINED:
			var id2 := r.u32()
			var tok := r.str()
			if is_host_side and r.done() and id2 >= 2 and not _peers.has(id2) and _status == MultiplayerPeer.CONNECTION_CONNECTED:
				_peers[id2] = tok
				_peer_rx[id2] = Time.get_ticks_msec()
				peer_connected.emit(id2)
		RelayProtocol.PEER_LEFT:
			var id3 := r.u32()
			if is_host_side and r.done() and _peers.has(id3):
				_peers.erase(id3)
				_peer_rx.erase(id3)
				peer_disconnected.emit(id3)


func _handle_data(pkt: PackedByteArray) -> void:
	if pkt.size() <= RelayProtocol.DATA_HEADER or _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	var from := pkt.decode_u32(1)
	var ch := int(pkt[5])
	var mode := int(pkt[6])
	if ch >= RelayProtocol.GAME_CHANNELS or mode > 2:
		return
	if is_host_side:
		if not _peers.has(from):
			return
		_peer_rx[from] = Time.get_ticks_msec()
	elif from != 1:
		return
	if ch == RelayProtocol.KEEPALIVE_CH:
		return   # señal de vida: solo sirve para el vigilante
	_in.append({"from": from, "ch": ch, "mode": mode, "data": pkt.slice(RelayProtocol.DATA_HEADER)})


# ---------------------------------------------------------------- Virtuales de MultiplayerPeerExtension

func _get_available_packet_count() -> int:
	return _in.size()


func _get_packet_script() -> PackedByteArray:
	if _in.is_empty():
		return PackedByteArray()
	var p: Dictionary = _in.pop_front()
	return p["data"]


func _put_packet_script(p_buffer: PackedByteArray) -> Error:
	if _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	if p_buffer.is_empty() or p_buffer.size() > _get_max_packet_size():
		return ERR_INVALID_PARAMETER
	if _chan < 0 or _chan >= RelayProtocol.KEEPALIVE_CH:
		return ERR_INVALID_PARAMETER
	var mode := clampi(int(_mode), 0, 2)
	var targets: Array = []
	if not is_host_side:
		if _target != 0 and _target != 1:
			return ERR_INVALID_PARAMETER
		targets.append(1)
	elif _target == 0:
		targets = _peers.keys()
	elif _target < 0:
		for id in _peers:
			if id != -_target:
				targets.append(id)
	else:
		if not _peers.has(_target):
			return ERR_INVALID_PARAMETER
		targets.append(_target)
	var err := OK
	for id in targets:
		var e := _ws.send(RelayProtocol.data_msg(id, _chan, mode, p_buffer))
		if e != OK:
			err = e
	return err


func _get_packet_peer() -> int:
	return int(_in[0]["from"]) if not _in.is_empty() else 0


func _get_packet_channel() -> int:
	return int(_in[0]["ch"]) if not _in.is_empty() else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return _in[0]["mode"] if not _in.is_empty() else MultiplayerPeer.TRANSFER_MODE_RELIABLE


func _set_target_peer(p_peer: int) -> void:
	_target = p_peer


func _get_unique_id() -> int:
	return _unique_id


func _is_server() -> bool:
	return is_host_side


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status


func _close() -> void:
	if _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.close(1000)
		_ws.poll()
	elif _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING:
		_ws.close(1000)
	_finished = true
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	_peers.clear()
	_peer_rx.clear()
	_in.clear()


func _disconnect_peer(p_peer: int, _p_force: bool) -> void:
	if is_host_side:
		if _peers.has(p_peer) and _status == MultiplayerPeer.CONNECTION_CONNECTED:
			_ws.send(RelayProtocol.kick(p_peer))
	elif p_peer == 1 and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.close(1000)


func _set_refuse_new_connections(p_enable: bool) -> void:
	lock(p_enable)


func _is_refusing_new_connections() -> bool:
	return _refuse


func _get_max_packet_size() -> int:
	return MAX_PAYLOAD_HOST if is_host_side else MAX_PAYLOAD_GUEST


func _set_transfer_channel(p_channel: int) -> void:
	_chan = p_channel


func _get_transfer_channel() -> int:
	return _chan


func _set_transfer_mode(p_mode: MultiplayerPeer.TransferMode) -> void:
	_mode = p_mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _is_server_relay_supported() -> bool:
	return false
