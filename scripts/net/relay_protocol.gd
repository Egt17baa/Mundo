class_name RelayProtocol
extends RefCounted
## Protocolo binario del relevo (WebSocket). Especificación exacta: docs/RELEVO_PROTOCOLO.md.

const PROTO := "RDA-RELAY1"
const MAX_STR := 32
const MAX_ERR := 64
const ALPHABET := "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
const ROOM_LEN := 6
const PIN_LEN := 6          ## cifras del PIN por internet (LAN usa 4)
const KEEPALIVE_CH := 5     ## canal reservado: DATA de 1 byte que RelayPeer descarta (señal de vida; el relevo lo reenvía como cualquier DATA)
const GAME_CHANNELS := 6   ## canales de MultiplayerPeer admitidos (0..5)
const DATA_HEADER := 7     ## tipo, u32 peer, canal, modo

const HELLO_HOST := 1
const HELLO_JOIN := 2
const ROOM := 3
const JOINED := 4
const ERROR := 5
const PEER_JOINED := 6
const PEER_LEFT := 7
const LOCK := 8
const UNLOCK := 9
const KICK := 10
const DATA := 11

const E_NO_ROOM := "Sala no encontrada"
const E_FULL := "La sala está llena"
const E_STARTED := "La partida ya ha empezado"
const E_VERSION := "Versiones distintas del juego"
const E_BLOCKED := "Demasiados intentos; espera unos minutos"
const E_RATE := "Demasiado tráfico; conexión cerrada"
const E_SERVER_FULL := "Servidor lleno"
const E_TOO_MANY_ROOMS := "Demasiadas salas abiertas"
const E_HOST_LEFT := "El anfitrión ha cerrado la partida"


## Lectura defensiva: cualquier fallo deja `ok` en false.
class Reader extends RefCounted:
	var d: PackedByteArray
	var p := 0
	var ok := true

	func _init(data: PackedByteArray) -> void:
		d = data

	func u8() -> int:
		if p + 1 > d.size():
			ok = false
			return 0
		p += 1
		return d[p - 1]

	func u32() -> int:
		if p + 4 > d.size():
			ok = false
			return 0
		p += 4
		return d.decode_u32(p - 4)

	func str(limit: int = 32) -> String:
		var n := u8()
		if not ok or n > limit or p + n > d.size():
			ok = false
			return ""
		var s := d.slice(p, p + n).get_string_from_utf8()
		p += n
		return s

	## Todo leído y sin errores ni bytes sobrantes.
	func done() -> bool:
		return ok and p == d.size()


static func _put_str(sb: StreamPeerBuffer, s: String, limit: int = MAX_STR) -> void:
	var b := s.to_utf8_buffer()
	if b.size() > limit:
		b = b.slice(0, limit)
	sb.put_u8(b.size())
	sb.put_data(b)


static func _new_buf(type: int) -> StreamPeerBuffer:
	var sb := StreamPeerBuffer.new()
	sb.big_endian = false
	sb.put_u8(type)
	return sb


static func hello_host(version: String, max_guests: int) -> PackedByteArray:
	var sb := _new_buf(HELLO_HOST)
	_put_str(sb, PROTO)
	_put_str(sb, version)
	sb.put_u8(clampi(max_guests, 1, 3))
	return sb.data_array


static func hello_join(version: String, room: String) -> PackedByteArray:
	var sb := _new_buf(HELLO_JOIN)
	_put_str(sb, PROTO)
	_put_str(sb, version)
	_put_str(sb, room)
	return sb.data_array


static func room_msg(room: String) -> PackedByteArray:
	var sb := _new_buf(ROOM)
	_put_str(sb, room)
	return sb.data_array


static func joined(id: int) -> PackedByteArray:
	var sb := _new_buf(JOINED)
	sb.put_u32(id)
	return sb.data_array


static func error_msg(reason: String) -> PackedByteArray:
	var sb := _new_buf(ERROR)
	_put_str(sb, reason, MAX_ERR)
	return sb.data_array


static func peer_joined(id: int, token: String) -> PackedByteArray:
	var sb := _new_buf(PEER_JOINED)
	sb.put_u32(id)
	_put_str(sb, token)
	return sb.data_array


static func peer_left(id: int) -> PackedByteArray:
	var sb := _new_buf(PEER_LEFT)
	sb.put_u32(id)
	return sb.data_array


static func simple(type: int) -> PackedByteArray:
	return PackedByteArray([type])


static func kick(id: int) -> PackedByteArray:
	var sb := _new_buf(KICK)
	sb.put_u32(id)
	return sb.data_array


## Mensaje DATA completo (C→S: peer = destino; S→C: peer = origen).
static func data_msg(peer: int, channel: int, mode: int, payload: PackedByteArray) -> PackedByteArray:
	var h := PackedByteArray([DATA, 0, 0, 0, 0, channel, mode])
	h.encode_u32(1, peer)
	h.append_array(payload)
	return h


# ---------------------------------------------------------------- Códigos de sala

static func make_room_code() -> String:
	var b := Crypto.new().generate_random_bytes(ROOM_LEN)
	var s := ""
	for i in ROOM_LEN:
		s += ALPHABET[int(b[i]) % ALPHABET.length()]
	return s


## Mayúsculas, sin espacios, guiones ni guiones bajos.
static func normalize_room(s: String) -> String:
	var out := ""
	for c in s.to_upper():
		if c == " " or c == "-" or c == "_" or c == "\t" or c == "\n":
			continue
		out += c
	return out


static func valid_room(s: String) -> bool:
	if s.length() != ROOM_LEN:
		return false
	for c in s:
		if ALPHABET.find(c) < 0:
			return false
	return true


## "K7P4QX-123456", "k7p4qx 123456" o "K7P4QX123456" -> {room, pin}; {} si no es válido.
static func parse_join_code(s: String) -> Dictionary:
	var n := normalize_room(s)
	if n.length() != ROOM_LEN + PIN_LEN:
		return {}
	var room := n.substr(0, ROOM_LEN)
	var pin := n.substr(ROOM_LEN)
	if not valid_room(room) or not pin.is_valid_int() or pin.length() != PIN_LEN:
		return {}
	for c in pin:
		if c < "0" or c > "9":
			return {}
	return {"room": room, "pin": pin}
