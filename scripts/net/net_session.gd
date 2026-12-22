class_name NetSession
extends Node
## Sesión de red de una partida de 2 a 4 jugadores (ver docs/ARQUITECTURA.md §8b): el anfitrión (equipo 0) ejecuta la
## única simulación; cada invitado (equipos 1..3, por orden de llegada) dibuja una réplica y envía órdenes (`Commands`).
##
## API para el menú:
##   host(port := 7777, max_players := 2) -> Error   crea la sala (2 a 4 jugadores); genera `pin` (4 dígitos)
##   join(ip, pin, port := 7777) -> Error           se conecta (señal connected al lograrlo; disconnected(reason) si
##                                                  el anfitrión lo rechaza: PIN, versión, partida llena...)
##   begin_game(params)                             solo anfitrión, con al menos un invitado (sala de espera: el
##                                                  anfitrión decide cuándo empezar; `all_joined()` si está completa)
##   host_online(players) -> Error                  como host(), pero por internet a través del relevo (WebSocket,
##                                                  docs/RELEVO_PROTOCOLO.md); señal online_room_ready(code); `share_code()`
##                                                  = "SALA-PIN" para pasárselo a los invitados
##   join_online(code) -> Error                     se une con "SALA-PIN" (mismas señales que join)
##   close()                                        cierra la conexión y el puerto
##   local_ips() -> Array                           IPs IPv4 locales (la de la VPN incluida)
##   guest_teams() -> Array                         equipos de los invitados conectados (sala de espera)
## Señales: online_room_ready, connected, peer_joined(id, team), peer_left(team), disconnected(reason), start_game(params),
## initial_state_applied. `start_game(params)` se emite en todos; quien la recibe (main.gd) crea el mundo y llama a
## `host_world_ready(world)` o `guest_world_ready(world)`.
## params: {"era": int, "lock_era": bool, "seed": int, "time_scale": float (solo pruebas)}; en cada máquina llega además
## "team" (su equipo).
##
## SEGURIDAD (docs/ARQUITECTURA.md §8b):
##  - Autenticación en la capa de SceneMultiplayer (`auth_callback`) con reto-respuesta: el anfitrión envía un nonce
##    aleatorio y el invitado responde HMAC-SHA256(PIN, nonce) en 5 s (el PIN nunca viaja); hasta validarlo no se procesa
##    ninguna RPC de ese peer. En LAN solo se aceptan IPs de LAN/VPN (privadas, CGNAT, enlace local, loopback). 5 fallos desde
##    una IP la bloquean; 20 fallos en la sala generan un PIN nuevo (`pin_changed`).
##  - Por internet (`online`): el relevo solo reenvía; el anfitrión no conoce la IP del invitado, sino un token del relevo
##    ("relay:<token>", HMAC de la IP) con el que cuenta los fallos por origen; no se aplica el filtro de IP privada. El
##    código de la sala (6 caracteres aleatorios) no es secreto: lo que autentica es el PIN (reto-respuesta).
##  - Con la sala llena o la partida empezada se rechazan nuevas conexiones. No se deserializan objetos.
##  - Todas las RPC comprueban el remitente; las órdenes se saneian (`Commands.clean`), se limitan a ~30/s por peer y
##    solo actúan sobre entidades del equipo del remitente. Paquetes malformados repetidos desconectan al peer.
##  - El anfitrión solo envía a cada invitado lo que su equipo ve ahora (niebla propia); los edificios y recursos ajenos
##    que dejó de ver quedan «recordados» tal como estaban (sin cola ni punto de reunión, nunca) hasta que vuelve a verlos.
##
## Tráfico (anfitrión -> invitado): canal 0 fiable, eventos (nacer/morir al entrar o salir de la visión, proyectiles,
## mensajes, sonidos, conversiones, fin) en un paquete por tick; canal 1 ordenado sin fiabilidad, a 10 Hz, instantáneas
## (equipos, edificios, unidades, recursos). Solo se envía lo que cambia (repetido 3 veces por si se pierde) y cada
## entidad se refresca entera cada 2 s (recursos, 5 s).

signal connected
signal peer_joined(id: int, team: int)
signal peer_left(team: int)
signal disconnected(reason: String)
signal start_game(params: Dictionary)
signal initial_state_applied
## La lista de jugadores de la sala ha cambiado (nombres por equipo; "" = hueco libre).
signal roster_changed
## El anfitrión ha generado un PIN nuevo (demasiados intentos fallidos).
signal pin_changed(new_pin: String)
## Un invitado se ha ido con la partida en marcha (ya no está en `world.remote_teams`): main.gd pone a la IA en su pueblo.
signal guest_dropped(team: int, pname: String)
## Por internet: el relevo ha creado la sala (código de 6 caracteres; `share_code()` añade el PIN).
signal online_room_ready(code: String)
## Mensajes de aplicación entre las partes (los usa la prueba automática).
signal app_message(kind: String, data)

const DEFAULT_PORT := 7777
const TICK_MS := 100
## Posiciones cuantizadas a 1/16 px (el mapa mide 3840 px: 61440 cabe en 16 bits).
const POS_SCALE := 16.0
const STYLES := ["arrow", "stone", "bullet", "shell", "missile"]
const OVERHEAD := 50   ## estimación de bytes de cabecera (UDP, ENet y RPC) por paquete
const AUTH_TIMEOUT := 5.0
const MAX_IP_FAILS := 5
const ONLINE_AUTH_TIMEOUT := 3.0   ## por internet, un intruso que no responde al reto ocupa menos tiempo la plaza
const ONLINE_CHALLENGE_BURST := 5.0   ## por internet: retos de autenticación de golpe (los invitados legítimos llegan juntos)
const ONLINE_CHALLENGE_EVERY := 2.0   ## ...y luego, como mucho uno cada 2 s
const LOCK_FAILS := 5        ## por internet: fallos seguidos que cierran la sala un rato
const LOCK_SECONDS := 60.0
const MAX_ROOM_FAILS := 20   ## fallos de autenticación en la sala antes de cambiar el PIN
const SPECTATOR_EVERY := 5   ## el eliminado recibe instantáneas a 2 Hz (cada 5 ticks)
const MAX_STRIKES := 5
const CMD_RATE := 30.0    ## órdenes por segundo y peer
const CMD_BURST := 100.0
const MAX_CMDS_PER_PACKET := 64
const MAX_PACKET := 400000
const HIDE_TICKS := 20    ## una unidad que deja de verse se mantiene 2 s en el invitado (evita parpadeos de nacer/morir)
const PROTO := "MDI2"

const EV_SPAWN_UNIT := 1
const EV_SPAWN_BUILDING := 2
const EV_SPAWN_RES := 3
const EV_DESPAWN := 4
const EV_PROJ := 5
const EV_MSG := 6
const EV_SOUND := 7
const EV_CONVERT := 8
const EV_END := 9
const EV_ELIM := 10

const PK_TEAMS := 1
const PK_BUILDINGS := 2
const PK_UNITS := 3
const PK_RES := 4

static var instance: NetSession = null
static var _unit_kinds: Array = []
static var _unit_index := {}
static var _bld_kinds: Array = []
static var _bld_index := {}


## Estado que el anfitrión lleva de cada invitado.
class GuestInfo extends RefCounted:
	var id := 0
	var team := 0
	var ip := ""
	var pname := ""
	var first := true
	var strikes := 0
	var tokens := 60.0
	var token_t := 0
	var known := {}       # net_id -> 0 unidad, 1 edificio, 2 recurso
	var kpos := {}        # net_id -> posición del edificio/recurso recordado
	var kown := {}        # net_id -> true si es del propio equipo (se despawnea siempre)
	var pend := {}        # net_id -> true: destruido sin que el invitado lo viera (desaparece en silencio al volver a verlo)
	var hidden := {}      # net_id -> ticks sin verse (unidades)
	var last_u := {}
	var rep_u := {}
	var last_b := {}
	var rep_b := {}
	var last_r := {}
	var ev := StreamPeerBuffer.new()
	var snd_keys := {}
	var snd_n := 0
	var fog = null

	func forget(nid: int) -> void:
		last_u.erase(nid)
		rep_u.erase(nid)
		last_b.erase(nid)
		rep_b.erase(nid)
		last_r.erase(nid)


var peer: MultiplayerPeer
var is_host := false
var is_guest := false
var active := false
var in_game := false
## PIN de la sala (4 dígitos en LAN, 6 por internet; lo genera el anfitrión). En el invitado, el que se usa para conectar.
var pin := ""
## Partida por internet (relevo) y código de la sala (el anfitrión lo recibe del relevo; el invitado, de quien lo invita).
var online := false
var room_code := ""
## Nombre del jugador local (se envía en el saludo; ver `clean_name`).
var player_name := ""
## Invitado: nombres de la sala por equipo, tal y como los envía el anfitrión.
var roster: Array = []
var _auth_names := {}
var max_players := 2
var guests := {}   # peer id -> GuestInfo
var world
var replica: Replica
var ended := false
var link_up := false
var allow_app := false
var auth_reason := ""
## Contadores de seguridad (los comprueba la prueba automática).
var auth_failures := 0
var refused_full := 0
var dropped_cmds := 0
var _ip_fails := {}
var _room_fails := 0
var _streak_fails := 0       ## fallos de autenticación seguidos (se anula con una entrada correcta)
var _lock_until := 0         ## ms: la sala está cerrada por exceso de fallos (por internet)
var _challenge_tokens := 0.0
var _challenge_t := 0
var _rejected := {}
var _challenges := {}   # peer id -> nonce enviado
## Solo pruebas: se llama con cada GuestInfo al empezar su tick (recuento independiente de lo que cada invitado ha visto).
var test_probe := Callable()

var rtt_ms := 0.0
var rtt_n := 0
var rtt_sum := 0.0
var rtt_max := 0.0
var _next_ping := 0

var bytes_out := 0
var bytes_in := 0
var bw_t0 := 0
var _bw_mark_t := 0
var _bw_mark_out := 0
var _bw_mark_in := 0
var peak_out_kbs := 0.0
var peak_in_kbs := 0.0

var tick := 0
var _next_tick := 0
var _tmp := StreamPeerBuffer.new()
var _enc_cache := {}
var _silent_ids := {}
var _outbox: Array = []
var _end_ms := 0


static func unit_kinds() -> Array:
	if _unit_kinds.is_empty():
		_unit_kinds = GameData.UNITS.keys()
		for i in _unit_kinds.size():
			_unit_index[_unit_kinds[i]] = i
	return _unit_kinds


static func building_kinds() -> Array:
	if _bld_kinds.is_empty():
		_bld_kinds = GameData.BUILDINGS.keys()
		for i in _bld_kinds.size():
			_bld_index[_bld_kinds[i]] = i
	return _bld_kinds


## Nombre saneado: solo caracteres imprimibles (sin controles ni marcas de dirección de texto ni «|»), recortado y
## con un máximo de 16 caracteres.
static func clean_name(s: String) -> String:
	var out := ""
	for i in s.length():
		var c := s.unicode_at(i)
		if c < 32 or (c >= 0x7F and c <= 0x9F) or (c >= 0x200B and c <= 0x200F) or (c >= 0x2028 and c <= 0x202E) \
				or (c >= 0x2066 and c <= 0x2069) or c == 0xFEFF or c == 124 or (c >= 0xD800 and c <= 0xDFFF):
			continue
		out += char(c)
		if out.length() >= 16:
			break
	return out.strip_edges()


static func local_ips() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		var s := String(a)
		if s.count(".") == 3 and not s.begins_with("127.") and not s.begins_with("169.254."):
			out.append(s)
	return out


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	instance = self
	unit_kinds()
	building_kinds()
	var smp := multiplayer as SceneMultiplayer
	smp.allow_object_decoding = false
	smp.server_relay = false   # los invitados no pueden hablar entre sí a través del anfitrión
	smp.auth_timeout = AUTH_TIMEOUT
	smp.auth_callback = _auth_cb
	smp.peer_authenticating.connect(_on_authenticating)
	smp.peer_authentication_failed.connect(_on_auth_failed)
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _exit_tree() -> void:
	close()
	if instance == self:
		instance = null


func _version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "?"))


func _n_teams() -> int:
	return world.teams.size() if world != null else 2


# ---------------------------------------------------------------- Conexión

## PIN aleatorio de `digits` cifras (4 en LAN, 6 por internet; Crypto del sistema).
static func make_pin(digits: int = 4) -> String:
	var b := Crypto.new().generate_random_bytes(8)
	var n := 0
	for i in 8:
		n = (n << 7) ^ int(b[i])   # mezcla de 8 bytes; el sesgo del módulo es despreciable
	var m := 1
	for i in digits:
		m *= 10
	return ("%0" + str(digits) + "d") % (absi(n) % m)


func host(port: int = DEFAULT_PORT, players: int = 2) -> int:
	close()
	max_players = clampi(players, 2, 4)
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, max_players - 1)
	if err != OK:
		return err
	peer = p
	pin = make_pin()
	_reset_auth_state()
	(multiplayer as SceneMultiplayer).auth_timeout = AUTH_TIMEOUT
	multiplayer.multiplayer_peer = peer
	is_host = true
	active = true
	return OK


func join(ip: String, join_pin: String, port: int = DEFAULT_PORT) -> int:
	close()
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(ip, port)
	if err != OK:
		return err
	peer = p
	pin = join_pin.substr(0, 8)
	auth_reason = ""
	multiplayer.multiplayer_peer = peer
	is_guest = true
	active = true
	return OK


## Anfitrión por internet: crea la sala en el relevo (`players` de 2 a 4). La sala llega con `online_room_ready`.
func host_online(players: int = 2) -> int:
	if not RelayConfig.available():
		return ERR_UNCONFIGURED
	close()
	max_players = clampi(players, 2, 4)
	var p := RelayPeer.new()
	var err := p.start_host(RelayConfig.url(), _version(), max_players - 1)
	if err != OK:
		return err
	p.room_ready.connect(_on_room_ready)
	p.lost.connect(_on_relay_lost)
	peer = p
	pin = make_pin(RelayProtocol.PIN_LEN)
	_reset_auth_state()
	(multiplayer as SceneMultiplayer).auth_timeout = minf(AUTH_TIMEOUT, ONLINE_AUTH_TIMEOUT)
	room_code = ""
	auth_reason = ""
	multiplayer.multiplayer_peer = peer
	is_host = true
	active = true
	online = true
	return OK


func _reset_auth_state() -> void:
	_ip_fails.clear()
	_room_fails = 0
	_streak_fails = 0
	_lock_until = 0
	_challenge_tokens = ONLINE_CHALLENGE_BURST
	_challenge_t = Time.get_ticks_msec()


## Invitado por internet: `code` = "SALA-PIN" (se admiten espacios, minúsculas o sin guion).
func join_online(code: String) -> int:
	if not RelayConfig.available():
		return ERR_UNCONFIGURED
	var pc := RelayProtocol.parse_join_code(code)
	if pc.is_empty():
		return ERR_INVALID_PARAMETER
	close()
	var p := RelayPeer.new()
	var err := p.start_join(RelayConfig.url(), _version(), String(pc["room"]))
	if err != OK:
		return err
	p.lost.connect(_on_relay_lost)
	peer = p
	pin = String(pc["pin"])
	room_code = String(pc["room"])
	auth_reason = ""
	multiplayer.multiplayer_peer = peer
	is_guest = true
	active = true
	online = true
	return OK


## "SALA-PIN" para compartir (vacío mientras el relevo no ha creado la sala).
func share_code() -> String:
	return "" if room_code == "" else room_code + "-" + pin


func _on_room_ready(code: String) -> void:
	room_code = code
	online_room_ready.emit(code)


## El relevo se ha caído o ha rechazado la conexión. El invitado siempre se da por perdido; el anfitrión solo si aún no ha
## empezado (con la partida en marcha, la caída de cada invitado la gestiona `_on_peer_disconnected`). Diferido: se llama
## desde la emisión de una señal de `poll`.
func _on_relay_lost(reason: String) -> void:
	if is_guest or (is_host and not in_game):
		_lost.call_deferred(_fail_reason(reason if reason != "" else "Se ha perdido la conexión con el servidor"))


## Motivo de una desconexión: el rechazo del anfitrión, si lo hubo; si no, el error del relevo; si no, `fallback`.
func _fail_reason(fallback: String) -> String:
	if auth_reason != "":
		return auth_reason
	if online and peer is RelayPeer and (peer as RelayPeer).last_error != "":
		return (peer as RelayPeer).last_error
	return fallback


func close() -> void:
	online = false
	room_code = ""
	if peer != null:
		peer.close()
		peer = null
		if multiplayer != null:
			multiplayer.multiplayer_peer = null
	if world != null and is_instance_valid(world) and world.net == self:
		world.net = null
	active = false
	in_game = false
	is_host = false
	is_guest = false
	guests.clear()
	_auth_names.clear()
	_challenges.clear()
	roster = []
	link_up = false
	world = null
	replica = null


func guest_teams() -> Array:
	var out: Array = []
	for g in guests.values():
		out.append(g.team)
	out.sort()
	return out


## Nombres de la sala por equipo (anfitrión: la lista real; invitado: la última recibida). "" = hueco libre.
func get_roster() -> Array:
	if not is_host:
		return roster
	var out: Array = []
	out.resize(max_players)
	out.fill("")
	out[0] = clean_name(player_name) if clean_name(player_name) != "" else "Jugador 1"
	for g in guests.values():
		if g.team >= 0 and g.team < max_players:
			out[g.team] = g.pname
	return out


## Anfitrión: envía a los invitados la lista de nombres (al entrar o salir alguien y antes de empezar).
func send_roster() -> void:
	if not is_host:
		return
	var r := get_roster()
	for id in guests:
		rpc_roster.rpc_id(id, r)


@rpc("authority", "call_remote", "reliable")
func rpc_roster(names: Array) -> void:
	if not is_guest or multiplayer.get_remote_sender_id() != 1 or names.size() > 4:
		return
	var out: Array = []
	for n in names:
		out.append(clean_name(n) if n is String else "")
	roster = out
	roster_changed.emit()


func all_joined() -> bool:
	return guests.size() >= max_players - 1


func _free_team() -> int:
	var used := guest_teams()
	for t in range(1, max_players):
		if not (t in used):
			return t
	return -1


func _ip_of(id: int) -> String:
	if peer == null:
		return ""
	if online:
		return ("relay:" + (peer as RelayPeer).peer_token(id)) if peer is RelayPeer else ""
	var pp = (peer as ENetMultiplayerPeer).get_peer(id) if peer is ENetMultiplayerPeer else null
	return String(pp.get_remote_address()) if pp != null else ""


## ¿IP de una red privada (LAN o VPN)? Loopback, 10/8, 172.16/12, 192.168/16, CGNAT 100.64/10 (algunas VPN), enlace
## local (169.254/16, fe80::/10) y ULA IPv6 (fc00::/7). Cualquier otra (IP pública o IPv6 global) se rechaza.
static func ip_allowed(ip: String) -> bool:
	var s := ip.strip_edges().to_lower()
	if s.begins_with("::ffff:") and s.count(".") == 3:
		s = s.substr(7)   # IPv4 mapeada en IPv6
	if s.count(".") == 3:
		var o := s.split(".")
		var n: Array = []
		for x in o:
			if not x.is_valid_int():
				return false
			n.append(int(x))
		for v in n:
			if v < 0 or v > 255:
				return false
		return n[0] == 127 or n[0] == 10 or (n[0] == 172 and n[1] >= 16 and n[1] <= 31) \
			or (n[0] == 192 and n[1] == 168) or (n[0] == 100 and n[1] >= 64 and n[1] <= 127) \
			or (n[0] == 169 and n[1] == 254)
	if s.contains(":"):
		if s == "::1":
			return true
		var first := s.split(":")[0]
		if first == "" or not first.is_valid_hex_number():
			return false
		var h := first.hex_to_int()
		return (h >= 0xfc00 and h <= 0xfdff) or (h >= 0xfe80 and h <= 0xfebf)
	return false


static func auth_mac(key: String, nonce: String) -> String:
	var h := HMACContext.new()
	h.start(HashingContext.HASH_SHA256, (key if key != "" else "-").to_utf8_buffer())
	h.update(nonce.to_utf8_buffer())
	return h.finish().hex_encode()


static func _same(a: String, b: String) -> bool:
	if a.length() != b.length():
		return false
	var d := 0
	for i in a.length():
		d |= a.unicode_at(i) ^ b.unicode_at(i)
	return d == 0


## Autenticación (SceneMultiplayer, reto-respuesta): el anfitrión envía un nonce; el invitado responde
## "MDI2|versión|nombre|HMAC-SHA256(PIN, nonce)"; el anfitrión valida y completa o rechaza. El PIN no viaja.
func _on_authenticating(id: int) -> void:
	var smp := multiplayer as SceneMultiplayer
	if is_guest or not is_host:
		return   # el invitado responde cuando llega el reto (`_auth_cb`)
	var ip := _ip_of(id)
	if not online and not ip_allowed(ip):
		_reject(id, "Red no permitida (solo LAN o VPN)", false)
	elif int(_ip_fails.get(ip, 0)) >= MAX_IP_FAILS:
		_reject(id, "IP bloqueada", false)
	elif in_game:
		_reject(id, "La partida ya ha empezado", false)
		refused_full += 1
	elif all_joined():
		_reject(id, "La partida está llena", false)
		refused_full += 1
	elif online and not _take_challenge_token():
		_reject(id, RelayProtocol.E_BLOCKED, false)
	else:
		var nonce := Crypto.new().generate_random_bytes(16).hex_encode()
		_challenges[id] = nonce
		smp.send_auth(id, ("ch:" + nonce).to_utf8_buffer())


## Por internet, límite de retos de autenticación: ráfaga corta y luego uno cada 2 s (frena la fuerza bruta del PIN).
func _take_challenge_token() -> bool:
	var now := Time.get_ticks_msec()
	_challenge_tokens = minf(ONLINE_CHALLENGE_BURST, _challenge_tokens + float(now - _challenge_t) / 1000.0 / ONLINE_CHALLENGE_EVERY)
	_challenge_t = now
	if _challenge_tokens < 1.0:
		return false
	_challenge_tokens -= 1.0
	return true


func _auth_cb(id: int, data: PackedByteArray) -> void:
	var smp := multiplayer as SceneMultiplayer
	if is_guest:
		if data.size() <= 200:
			var s := data.get_string_from_utf8()
			if s.begins_with("no:"):
				auth_reason = s.substr(3)
			elif s.begins_with("ch:") and s.length() <= 64:
				var mac := auth_mac(pin, s.substr(3))
				smp.send_auth(1, ("%s|%s|%s|%s" % [PROTO, _version(), clean_name(player_name), mac]).to_utf8_buffer())
			elif s == "ok":
				smp.complete_auth(1)
		return
	if not is_host or _rejected.has(id):
		return
	var nonce := String(_challenges.get(id, ""))
	_challenges.erase(id)   # el reto vale una sola vez
	if data.size() > 200 or nonce == "":
		_reject(id, "Saludo no válido", true)
		return
	var parts := data.get_string_from_utf8().split("|")
	if parts.size() != 4 or parts[0] != PROTO:
		_reject(id, "Saludo no válido", true)
	elif parts[1] != _version():
		_reject(id, "Versiones distintas del juego (anfitrión %s, invitado %s)" % [_version(), parts[1].substr(0, 16)], true)
	elif not _same(parts[3], auth_mac(pin, nonce)):
		_reject(id, "PIN incorrecto", true)
	elif in_game:
		_reject(id, "La partida ya ha empezado", false)
		refused_full += 1
	elif all_joined():
		_reject(id, "La partida está llena", false)
		refused_full += 1
	else:
		_auth_names[id] = clean_name(parts[2])
		_streak_fails = 0
		smp.send_auth(id, "ok".to_utf8_buffer())
		smp.complete_auth(id)


func _reject(id: int, reason: String, is_failure: bool) -> void:
	if _rejected.has(id):
		return
	_rejected[id] = true
	_challenges.erase(id)
	if is_failure:
		_note_failure(id)
	print("MP: conexión rechazada (%s)" % reason)
	(multiplayer as SceneMultiplayer).send_auth(id, ("no:" + reason).to_utf8_buffer())
	await get_tree().create_timer(0.3, true, false, true).timeout
	if peer != null:
		peer.disconnect_peer(id)


func _note_failure(id: int) -> void:
	_register_failure(_ip_of(id))


func _register_failure(ip: String) -> void:
	auth_failures += 1
	_ip_fails[ip] = int(_ip_fails.get(ip, 0)) + 1
	_room_fails += 1
	_streak_fails += 1
	if online and _streak_fails >= LOCK_FAILS and peer != null and not in_game:
		# Fuerza bruta por internet: la sala se cierra a nuevas conexiones durante un minuto.
		_streak_fails = 0
		_lock_until = Time.get_ticks_msec() + int(LOCK_SECONDS * 1000.0)
		peer.refuse_new_connections = true
		print("MP: %d fallos seguidos; sala cerrada %d s" % [LOCK_FAILS, int(LOCK_SECONDS)])
	if _room_fails >= MAX_ROOM_FAILS:
		# Fuerza bruta repartida entre IPs: el PIN cambia (los ya conectados no se ven afectados).
		_room_fails = 0
		pin = make_pin(pin.length())
		print("MP: demasiados intentos fallidos; PIN nuevo")
		pin_changed.emit(pin)


func _on_auth_failed(id: int) -> void:
	_challenges.erase(id)
	if is_host:
		if not _rejected.has(id):
			_rejected[id] = true
			_note_failure(id)   # tiempo agotado u otro fallo
	elif is_guest:
		_lost.call_deferred(_fail_reason("No se ha podido conectar con el anfitrión"))


func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	var g := GuestInfo.new()
	g.id = id
	g.team = _free_team()
	g.ip = _ip_of(id)
	g.pname = String(_auth_names.get(id, ""))
	_auth_names.erase(id)
	if g.pname == "":
		g.pname = "Jugador %d" % (g.team + 1)
	if g.team < 0 or in_game:
		peer.disconnect_peer(id)
		return
	guests[id] = g
	link_up = true
	if all_joined():
		peer.refuse_new_connections = true
	peer_joined.emit(id, g.team)


func _on_peer_disconnected(id: int) -> void:
	if not is_host or not guests.has(id):
		return
	var g: GuestInfo = guests[id]
	var t: int = g.team
	guests.erase(id)
	peer_left.emit(t)
	if in_game:
		# La partida sigue para los demás: su equipo lo toma la IA (main.gd) y se retira su niebla remota.
		if world != null and is_instance_valid(world):
			world.remote_teams.erase(t)
			world.fogs.erase(t)
		if g.fog != null and is_instance_valid(g.fog):
			g.fog.queue_free()
		guest_dropped.emit(t, g.pname)
		if guests.is_empty():
			_alone.call_deferred()
	elif peer != null and Time.get_ticks_msec() >= _lock_until:
		peer.refuse_new_connections = false


## Ya no queda ningún invitado con la partida en marcha. Si el anfitrión sigue jugando, continúa en local (contra la IA) y
## se cierra el puerto; si también estaba eliminado, no queda nadie con quien jugar y la partida termina.
func _alone() -> void:
	if not is_host or not in_game or not guests.is_empty() or world == null or not is_instance_valid(world):
		return
	if world.is_eliminated(world.local_team) and not world.game_over:
		_lost("Ya no queda nadie con quien jugar")
	else:
		close()


func _on_connected_to_server() -> void:
	link_up = true
	connected.emit()


# Las señales de la red llegan dentro de multiplayer.poll(): cerrar el peer ahí mismo libera el objeto que está
# emitiendo y Godot puede caerse. El cierre se hace al final del fotograma.
func _on_connection_failed() -> void:
	_lost.call_deferred(_fail_reason("No se ha podido conectar con el anfitrión"))


func _on_server_disconnected() -> void:
	_lost.call_deferred(_fail_reason("Se ha perdido la conexión con el anfitrión"))


func _lost(reason: String) -> void:
	var was_active := active
	var was_ended: bool = ended or (world != null and is_instance_valid(world) and world.game_over)
	close()
	if was_active and not was_ended:
		disconnected.emit(reason)


# ---------------------------------------------------------------- Inicio de partida

## Anfitrión: empieza la partida con los invitados que haya (sala de espera). Cierra la sala a nuevas conexiones.
func begin_game(params: Dictionary) -> void:
	if not is_host or guests.is_empty():
		return
	peer.refuse_new_connections = true
	compact_teams()
	send_roster()
	var full := normalize_params(params, guest_teams())
	for id in guests:
		var pg := full.duplicate()
		pg["team"] = guests[id].team
		rpc_start.rpc_id(id, pg)
	var ph := full.duplicate()
	ph["team"] = 0
	start_game.emit(ph)


## Anfitrión (sala de espera): los equipos humanos pasan a ser consecutivos (anfitrión 0, invitados 1..n-1 por orden de
## equipo), de modo que los huecos vacíos de la sala no dejan equipos sueltos entre los humanos.
func compact_teams() -> void:
	if not is_host or in_game:
		return
	var list: Array = guests.values()
	list.sort_custom(func(a, b): return a.team < b.team)
	var t := 1
	for g in list:
		g.team = t
		t += 1


## Parámetros de partida completos y coherentes: team_count (2 a 4, al menos los equipos con humanos), ai_teams (todos los
## equipos sin humano: los huecos de la sala, estén o no en `ai_teams`, los lleva la IA) y difficulty.
static func normalize_params(params: Dictionary, guest_team_list: Array) -> Dictionary:
	var p := params.duplicate()
	var humans: Array = [0]
	for t in guest_team_list:
		if not (t in humans):
			humans.append(t)
	var top := 0
	for t in humans:
		top = maxi(top, int(t))
	var n := clampi(maxi(int(p.get("team_count", 2)), top + 1), 2, GameData.MAX_TEAMS)
	var ai: Array = []
	for t in n:
		if not (t in humans):
			ai.append(t)   # los huecos sin humano (los pida o no `ai_teams`) los lleva la IA
	p["team_count"] = n
	p["ai_teams"] = ai
	p["difficulty"] = clampi(int(p.get("difficulty", 1)), 0, 2)
	return p


@rpc("authority", "call_remote", "reliable")
func rpc_start(params: Dictionary) -> void:
	if not is_guest or multiplayer.get_remote_sender_id() != 1:
		return
	# Solo claves conocidas y con rangos válidos
	var tc: int = clampi(int(params["team_count"]) if params.get("team_count") is int else 2, 2, GameData.MAX_TEAMS)
	var p := {
		"era": clampi(int(params.get("era", 0)) if params.get("era") is int else 0, 0, GameData.EPOCHS.size() - 1),
		"lock_era": params.get("lock_era", false) is bool and params["lock_era"],
		"seed": int(params["seed"]) if params.get("seed") is int else 0,
		"team": clampi(int(params["team"]) if params.get("team") is int else 1, 0, tc - 1),
		"team_count": tc,
		"difficulty": clampi(int(params["difficulty"]) if params.get("difficulty") is int else 1, 0, 2),
	}
	var ai: Array = []
	if params.get("ai_teams") is Array:
		for t in params["ai_teams"]:
			if t is int and t >= 0 and t < int(p["team_count"]) and not (t in ai) and ai.size() < GameData.MAX_TEAMS:
				ai.append(int(t))
	p["ai_teams"] = ai
	if params.get("time_scale") is float or params.get("time_scale") is int:
		p["time_scale"] = clampf(float(params["time_scale"]), 0.1, 8.0)
	start_game.emit(p)


## Anfitrión: el mundo ya está creado. Calcula la niebla de cada equipo remoto y enlaza los proyectiles.
func host_world_ready(w) -> void:
	world = w
	w.net = self
	w.remote_teams = guest_teams()
	for g in guests.values():
		var f := Fog.new()
		f.compute_only = true
		f.name = "FogRemote%d" % g.team
		w.add_child(f)
		f.setup(w, g.team)
		g.fog = f
		w.fogs[g.team] = f
	w.entity_spawned.connect(_on_entity_spawned)
	in_game = true
	bw_t0 = Time.get_ticks_msec()
	_bw_mark_t = bw_t0
	_next_tick = bw_t0 + TICK_MS


## Invitado: el mundo réplica ya está creado.
func guest_world_ready(w) -> void:
	world = w
	w.net = self
	replica = Replica.new(w)
	in_game = true
	bw_t0 = Time.get_ticks_msec()
	_bw_mark_t = bw_t0


# ---------------------------------------------------------------- Bucle

func _process(_delta: float) -> void:
	if _lock_until > 0 and Time.get_ticks_msec() >= _lock_until:
		_lock_until = 0
		if peer != null and is_host and not in_game and not all_joined():
			peer.refuse_new_connections = false
	if not active:
		return
	var now := Time.get_ticks_msec()
	if world != null and is_instance_valid(world) and world.game_over:
		if _end_ms == 0:
			_end_ms = now
		elif now - _end_ms > 6000:
			ended = true
			close()   # la partida ha terminado: se cierra el puerto
			return
	if not link_up:
		return
	if not _outbox.is_empty() and is_guest:
		var all := _outbox
		_outbox = []
		var i := 0
		while i < all.size():
			var arr := all.slice(i, i + MAX_CMDS_PER_PACKET)
			i += MAX_CMDS_PER_PACKET
			_count_out(64 * arr.size())
			rpc_commands.rpc_id(1, arr)
	if now >= _next_ping:
		_next_ping = now + 1000
		if is_guest:
			rpc_ping.rpc_id(1, now)
		else:
			for id in guests:
				rpc_ping.rpc_id(id, now)
	if in_game and is_host and now >= _next_tick:
		_next_tick = now + TICK_MS
		_host_tick()
	if in_game and now - _bw_mark_t >= 1000:
		var dt := float(now - _bw_mark_t) / 1000.0
		peak_out_kbs = maxf(peak_out_kbs, float(bytes_out - _bw_mark_out) / 1024.0 / dt)
		peak_in_kbs = maxf(peak_in_kbs, float(bytes_in - _bw_mark_in) / 1024.0 / dt)
		_bw_mark_t = now
		_bw_mark_out = bytes_out
		_bw_mark_in = bytes_in


func _count_out(n: int) -> void:
	bytes_out += n + OVERHEAD


func _count_in(n: int) -> void:
	bytes_in += n + OVERHEAD


## KB/s medios (enviados, recibidos) desde que empezó la partida (el anfitrión, sumando todos los invitados).
func bandwidth_kbs() -> Vector2:
	var secs := maxf(float(Time.get_ticks_msec() - bw_t0) / 1000.0, 0.001)
	return Vector2(float(bytes_out), float(bytes_in)) / 1024.0 / secs


func _from_host() -> bool:
	return is_guest and multiplayer.get_remote_sender_id() == 1


func _from_guest() -> bool:
	return is_host and guests.has(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "unreliable")
func rpc_ping(t: int) -> void:
	if _from_host() or _from_guest():
		rpc_pong.rpc_id(multiplayer.get_remote_sender_id(), t)


@rpc("any_peer", "call_remote", "unreliable")
func rpc_pong(t: int) -> void:
	if not (_from_host() or _from_guest()):
		return
	var rtt := float(Time.get_ticks_msec() - t)
	if rtt < 0.0 or rtt > 60000.0:
		return
	rtt_ms = rtt if rtt_n == 0 else lerpf(rtt_ms, rtt, 0.2)
	rtt_n += 1
	rtt_sum += rtt
	rtt_max = maxf(rtt_max, rtt)


func rtt_avg() -> float:
	return rtt_sum / float(maxi(rtt_n, 1))


## Mensaje de aplicación (fiable): solo se usa en las pruebas (`allow_app`).
func send_app(kind: String, data = null) -> void:
	if not link_up:
		return
	if is_guest:
		rpc_app.rpc_id(1, kind, data)
	else:
		for id in guests:
			rpc_app.rpc_id(id, kind, data)


@rpc("any_peer", "call_remote", "reliable")
func rpc_app(kind: String, data) -> void:
	if not allow_app or not (_from_host() or _from_guest()) or kind.length() > 32:
		return
	if not (data == null or data is Dictionary or data is int or data is float or data is String):
		return
	app_message.emit(kind, data)


# ---------------------------------------------------------------- Órdenes (invitado -> anfitrión)

func send_command(cmd: Dictionary) -> void:
	_outbox.append(cmd)


## Anota una falta del invitado; a las MAX_STRIKES lo desconecta. Devuelve true si lo ha desconectado.
func _strike(g: GuestInfo, why: String) -> bool:
	g.strikes += 1
	print("MP: paquete inválido de %s (%s) %d/%d" % [g.ip, why, g.strikes, MAX_STRIKES])
	if g.strikes >= MAX_STRIKES and peer != null:
		peer.disconnect_peer(g.id)
		return true
	return false


@rpc("any_peer", "call_remote", "reliable")
func rpc_commands(cmds: Array) -> void:
	if not _from_guest() or not in_game:
		return
	var g: GuestInfo = guests[multiplayer.get_remote_sender_id()]
	if cmds.size() > MAX_CMDS_PER_PACKET:
		if _strike(g, "demasiadas órdenes"):
			return
		return
	_count_in(64 * cmds.size())
	var now := Time.get_ticks_msec()
	g.tokens = minf(CMD_BURST, g.tokens + CMD_RATE * float(now - g.token_t) / 1000.0)
	g.token_t = now
	for c in cmds:
		var cc := Commands.clean(c)
		if cc.is_empty():
			if _strike(g, "orden mal formada"):
				return
			continue
		if g.tokens < 1.0:
			dropped_cmds += 1
			continue
		g.tokens -= 1.0
		var err: String = Commands.execute(world, g.team, cc)
		if err != "" and not bool(cc.get("q", false)):
			send_message(g.team, err, Vector2.INF, false, true)


# ---------------------------------------------------------------- Anfitrión: eventos por invitado

func _guest_of_team(team: int) -> GuestInfo:
	for g in guests.values():
		if g.team == team:
			return g
	return null


func _on_entity_spawned(e) -> void:
	if not in_game or not (e is Projectile):
		return
	if not (Entity.alive(e.source) and Entity.alive(e.target)) or e.source.net_id == 0 or e.target.net_id == 0:
		return
	for g in guests.values():
		# Solo si el invitado conoce a los dos y ve ahora el origen o el destino (sin ver combates «recordados»)
		if g.known.has(e.source.net_id) and g.known.has(e.target.net_id) and g.fog != null \
				and (g.fog.is_visible_at(e.source.position) or g.fog.is_visible_at(e.target.position)):
			g.ev.put_u8(EV_PROJ)
			g.ev.put_u16(e.source.net_id)
			g.ev.put_u16(e.target.net_id)
			g.ev.put_u8(maxi(STYLES.find(e.style), 0))


func _put_pos(sb: StreamPeerBuffer, p: Vector2) -> void:
	sb.put_u16(clampi(roundi(p.x * POS_SCALE), 0, 65535))
	sb.put_u16(clampi(roundi(p.y * POS_SCALE), 0, 65535))


func _write_spawn_unit(sb: StreamPeerBuffer, u) -> void:
	sb.put_u8(EV_SPAWN_UNIT)
	sb.put_u16(u.net_id)
	sb.put_u8(int(_unit_index[u.kind]))
	sb.put_u8(u.team)
	_put_pos(sb, u.position)


func _write_spawn_building(sb: StreamPeerBuffer, b) -> void:
	sb.put_u8(EV_SPAWN_BUILDING)
	sb.put_u16(b.net_id)
	sb.put_u8(int(_bld_index[b.kind]))
	sb.put_u8(b.team)
	_put_pos(sb, b.position)
	sb.put_u8(1 if b.complete else 0)


func _write_spawn_res(sb: StreamPeerBuffer, r) -> void:
	sb.put_u8(EV_SPAWN_RES)
	sb.put_u16(r.net_id)
	sb.put_u8(GameData.RES_TYPES.find(r.res_type))
	sb.put_u8((1 if r.is_farm else 0) | (2 if r.is_fish else 0))
	sb.put_u8(r.team + 1)
	sb.put_u8(r.variant)
	_put_pos(sb, r.position)
	sb.put_float(r.amount)
	sb.put_float(r.max_amount)


## Llamado por el World al retirar una entidad (silent: ya no existe pero sin explosión, p. ej. una granja terminada).
func on_despawn(id: int, silent: bool) -> void:
	if silent:
		_silent_ids[id] = true


func on_convert(u) -> void:
	if not in_game:
		return
	for g in guests.values():
		if g.known.has(u.net_id) and g.fog != null and g.fog.is_visible_at(u.position):
			g.ev.put_u8(EV_CONVERT)
			g.ev.put_u16(u.net_id)
			g.ev.put_u8(u.team)


## Mensaje para el invitado del equipo `team`. pos fija el punto de la «Alerta»; alert hace sonar la alarma.
func send_message(team: int, text: String, pos: Vector2, alert: bool, error: bool = false) -> void:
	var g := _guest_of_team(team)
	if g == null or not in_game:
		return
	var has_pos := pos != Vector2.INF
	g.ev.put_u8(EV_MSG)
	g.ev.put_u8((1 if has_pos else 0) | (2 if alert else 0) | (4 if error else 0))
	if has_pos:
		_put_pos(g.ev, pos)
	g.ev.put_utf8_string(text.substr(0, 160))


## Sonido para los invitados (global o con posición; team = -1: todos, filtrado por la niebla de cada uno).
func queue_sound(sound_name: String, pos: Vector2, team: int = -1) -> void:
	if not in_game or not is_host:
		return
	var has_pos := pos != Vector2.INF
	for g in guests.values():
		if team >= 0 and g.team != team:
			continue
		if g.snd_n >= 24 or (has_pos and g.fog != null and not g.fog.is_visible_at(pos)):
			continue
		var key := sound_name if not has_pos else "%s:%d:%d" % [sound_name, int(pos.x / 48.0), int(pos.y / 48.0)]
		if g.snd_keys.has(key):
			continue
		g.snd_keys[key] = true
		g.snd_n += 1
		g.ev.put_u8(EV_SOUND)
		g.ev.put_utf8_string(sound_name)
		g.ev.put_u8(1 if has_pos else 0)
		if has_pos:
			_put_pos(g.ev, pos)


## Aviso a todos los invitados de que el equipo t ha sido eliminado (la partida sigue).
func send_eliminated(t: int) -> void:
	if not in_game or not is_host:
		return
	for g in guests.values():
		g.ev.put_u8(EV_ELIM)
		g.ev.put_u8(clampi(t, 0, 255))


## Fin de la partida para los invitados. winner: equipo ganador (-1 = nadie).
func send_game_end(winner: int) -> void:
	if not in_game or not is_host:
		return
	for g in guests.values():
		g.ev.put_u8(EV_END)
		g.ev.put_u8(255 if winner < 0 else clampi(winner, 0, 254))
		g.ev.put_float(world.elapsed)
		g.ev.put_u8(world.stats.size())
		for t in world.stats.size():
			var st: Dictionary = world.stats[t]
			g.ev.put_32(int(st["trained"]))
			g.ev.put_32(int(st["lost"]))
			g.ev.put_32(int(st["kills"]))
			g.ev.put_float(float(st["gathered"]))


@rpc("authority", "call_remote", "reliable")
func rpc_events(data: PackedByteArray, first: bool) -> void:
	if replica == null or not _from_host() or data.size() > MAX_PACKET:
		return
	_count_in(data.size())
	replica.apply_events(data)
	if first:
		initial_state_applied.emit()


# ---------------------------------------------------------------- Anfitrión: qué ve cada invitado

func _unit_wanted(team: int, fg, u) -> bool:
	return u.team == team or (fg != null and fg.is_visible_at(u.position) and world.is_detected(u, team))


## Nacimiento de un edificio ajeno: solo cuando el equipo lo ve ahora (no basta con haber explorado la zona).
func _bld_spawn_ok(team: int, fg, b) -> bool:
	return b.team == team or fg == null or fg.is_visible_at(b.position)


## Nacimiento de un recurso: los del mapa (árboles, minas, peces) los conoce todo el mundo; las granjas, el dueño o quien las ve.
func _res_spawn_ok(team: int, fg, r) -> bool:
	return not r.is_farm or r.team == team or fg == null or fg.is_visible_at(r.position)


## ¿Se sincroniza ahora el estado del recurso? Solo si el equipo lo ve (o es su propia granja); si no, queda «congelado».
func _res_sync(team: int, fg, r) -> bool:
	return (r.is_farm and r.team == team) or fg == null or fg.is_visible_at(r.position)


## ¿Conoce el invitado del equipo `team` esa entidad (la tiene en su réplica)? Lo usa `Commands` para validar objetivos.
func guest_knows(team: int, id: int) -> bool:
	var g := _guest_of_team(team)
	return g != null and g.known.has(id)


## ¿Algún invitado recuerda ese net_id? (el World no lo reutiliza mientras alguien lo recuerde)
func is_remembered(id: int) -> bool:
	for g in guests.values():
		if g.known.has(id):
			return true
	return false


func _host_tick() -> void:
	tick += 1
	_enc_cache.clear()
	for g in guests.values():
		# El eliminado solo mira: instantáneas a 2 Hz (los eventos se acumulan hasta el siguiente envío).
		if tick % SPECTATOR_EVERY == 0 or not world.is_eliminated(g.team):
			_tick_guest(g)
		g.snd_keys.clear()
		g.snd_n = 0
	_silent_ids.clear()


func _tick_guest(g: GuestInfo) -> void:
	var out := StreamPeerBuffer.new()
	var want := {}
	var fg = g.fog
	if test_probe.is_valid():
		test_probe.call(g)
	# Nacimientos: entidades que el invitado puede ver y aún no conoce. Un edificio o recurso conocido se «recuerda»
	# (sigue en la réplica tal como se vio) aunque deje de verse.
	for r in world.resources:
		if r.dead or r.net_id == 0:
			continue
		if g.known.has(r.net_id):
			want[r.net_id] = 2
		elif _res_spawn_ok(g.team, fg, r):
			want[r.net_id] = 2
			g.known[r.net_id] = 2
			g.forget(r.net_id)
			g.kpos[r.net_id] = r.position
			g.kown[r.net_id] = r.is_farm and r.team == g.team
			_write_spawn_res(out, r)
	for b in world.buildings:
		if b.dead or b.net_id == 0:
			continue
		if g.known.has(b.net_id):
			want[b.net_id] = 1
		elif _bld_spawn_ok(g.team, fg, b):
			want[b.net_id] = 1
			g.known[b.net_id] = 1
			g.forget(b.net_id)
			g.kpos[b.net_id] = b.position
			g.kown[b.net_id] = b.team == g.team
			_write_spawn_building(out, b)
	for u in world.units:
		if u.dead or u.net_id == 0 or not _unit_wanted(g.team, fg, u):
			continue
		want[u.net_id] = 0
		g.hidden.erase(u.net_id)
		if not g.known.has(u.net_id):
			g.known[u.net_id] = 0
			g.forget(u.net_id)
			_write_spawn_unit(out, u)
	# Muertes y salidas de la visión
	for id in g.known.keys():
		if want.has(id):
			continue
		var kd: int = g.known[id]
		var e = world.by_net_id.get(id)
		var alive: bool = e != null and is_instance_valid(e) and not e.dead
		var silent: bool = alive or _silent_ids.has(id)
		if kd == 0:
			if alive:
				g.hidden[id] = int(g.hidden.get(id, 0)) + 1
				if int(g.hidden[id]) < HIDE_TICKS:
					continue
		else:
			# Edificio o recurso ajeno que ya no existe: solo se comunica cuando el invitado vuelve a ver ese sitio.
			if not bool(g.kown.get(id, false)) and fg != null and not fg.is_visible_at(g.kpos.get(id, Vector2.ZERO)):
				g.pend[id] = true
				continue
			if g.pend.has(id):
				silent = true
		out.put_u8(EV_DESPAWN)
		out.put_u16(id)
		out.put_u8(1 if silent else 0)
		g.known.erase(id)
		g.kpos.erase(id)
		g.kown.erase(id)
		g.pend.erase(id)
		g.hidden.erase(id)
		g.forget(id)
	out.put_data(g.ev.data_array)
	g.ev.clear()
	if out.get_size() > 0 or g.first:
		var data := out.data_array
		_count_out(data.size())
		rpc_events.rpc_id(g.id, data, g.first)
	g.first = false
	_send_snapshots(g, want)


func _send_snap(g: GuestInfo, data: PackedByteArray) -> void:
	_count_out(data.size())
	rpc_snapshot.rpc_id(g.id, data)


func _send_snapshots(g: GuestInfo, want: Dictionary) -> void:
	var recs: Array = []
	for b in world.buildings:
		if want.get(b.net_id, -1) != 1:
			continue
		var own: bool = b.team == g.team
		if not own and g.fog != null and not g.fog.is_visible_at(b.position):
			continue   # edificio ajeno recordado: se queda como se vio
		var rb := _enc_building(b, own)
		if _changed(g.last_b, g.rep_b, b.net_id, rb, 20):
			recs.append(rb)
	var sb := StreamPeerBuffer.new()
	var i := 0
	var first := true
	while first or i < recs.size():
		sb.clear()
		sb.put_u8(PK_TEAMS if first else PK_BUILDINGS)
		sb.put_u16(tick & 0xFFFF)
		if first:
			_put_teams(sb, g.team)
		var cnt := mini(recs.size() - i, 30)
		sb.put_u8(cnt)
		for j in cnt:
			sb.put_data(recs[i + j])
		i += cnt
		first = false
		_send_snap(g, sb.data_array)
	var urecs: Array = []
	for u in world.units:
		if want.get(u.net_id, -1) != 0:
			continue
		var ru := _enc_unit(u)
		if _changed(g.last_u, g.rep_u, u.net_id, ru, 20):
			urecs.append(ru)
	i = 0
	while i < urecs.size():
		sb.clear()
		sb.put_u8(PK_UNITS)
		sb.put_u16(tick & 0xFFFF)
		var cnt2 := mini(urecs.size() - i, 80)
		sb.put_u8(cnt2)
		for j in cnt2:
			sb.put_data(urecs[i + j])
		i += cnt2
		_send_snap(g, sb.data_array)
	var rids: Array = []
	for r in world.resources:
		if want.get(r.net_id, -1) != 2 or not _res_sync(g.team, g.fog, r):
			continue
		var amt := clampi(int(r.amount), 0, 65535)
		if int(g.last_r.get(r.net_id, -1)) != amt or (tick + r.net_id) % 50 == 0:
			g.last_r[r.net_id] = amt
			rids.append([r.net_id, amt])
	i = 0
	while i < rids.size():
		sb.clear()
		sb.put_u8(PK_RES)
		sb.put_u16(tick & 0xFFFF)
		var cnt3 := mini(rids.size() - i, 250)
		sb.put_u16(cnt3)
		for j in cnt3:
			sb.put_u16(rids[i + j][0])
			sb.put_u16(rids[i + j][1])
		i += cnt3
		_send_snap(g, sb.data_array)


## Equipos: de los rivales solo se envía la época y el avance; los recursos y la población, solo de uno mismo.
func _put_teams(sb: StreamPeerBuffer, own: int) -> void:
	sb.put_u8(world.teams.size())
	for t in world.teams.size():
		var td: Dictionary = world.teams[t]
		for r in GameData.RES_TYPES:
			sb.put_32(int(float(td[r])) if t == own else 0)
		sb.put_u16(clampi(int(world.pop_count[t]), 0, 65535) if t == own else 0)
		sb.put_u16(clampi(int(world.cap_cache[t]), 0, 65535) if t == own else 0)
		sb.put_u8(int(td["epoch"]))
		sb.put_u8(1 if bool(td["advancing"]) else 0)
		sb.put_float(float(td["advance_timer"]))


## true si el registro hay que enviarlo: ha cambiado (se repite 3 veces) o toca el refresco periódico.
func _changed(cache: Dictionary, reps: Dictionary, id: int, rec: PackedByteArray, period: int) -> bool:
	var last = cache.get(id)
	if last == null or last != rec:
		cache[id] = rec
		reps[id] = 3
	var r: int = reps.get(id, 0)
	if r > 0:
		reps[id] = r - 1
		return true
	return (tick + id) % period == 0


func _res_idx(r: String) -> int:
	if r == "":
		return 0
	return GameData.RES_TYPES.find(r) + 1


func _enc_unit(u) -> PackedByteArray:
	var cached = _enc_cache.get(u.net_id)
	if cached != null:
		return cached
	var sb := _tmp
	sb.clear()
	sb.put_u16(u.net_id)
	_put_pos(sb, u.position)
	sb.put_u16(clampi(roundi(u.hp), 0, 65535))
	sb.put_u8(u.team)
	var b0: int = (u.state & 7) | ((1 if u.is_walking else 0) << 3) | ((1 if u.hit_flash > 0.0 else 0) << 4) \
		| ((1 if u.heal_fx_t > 0.0 else 0) << 5)
	var conv: bool = u.state == Unit.State.ATTACK and u.convert_progress > 0.0
	var b1: int = clampi(roundi(u.attack_anim / 0.3 * 127.0), 0, 127) | ((1 if conv else 0) << 7)
	var has_t: bool = u.state == Unit.State.ATTACK and Entity.alive(u.target) and u.target.net_id > 0
	var b2: int = _res_idx(u.gather_type) | (_res_idx(u.carry_type) << 3) | ((1 if u.attack_move else 0) << 6) | ((1 if has_t else 0) << 7)
	sb.put_u8(b0)
	sb.put_u8(b1)
	sb.put_u8(b2)
	sb.put_u8(clampi(roundi(u.carry / GameData.CARRY_MAX * 255.0), 0, 255))
	if has_t:
		sb.put_u16(u.target.net_id)
	var out := sb.data_array
	_enc_cache[u.net_id] = out
	return out


## Registro de un edificio. De los ajenos nunca se envía la cola, el entrenamiento ni el punto de reunión.
func _enc_building(b, own: bool) -> PackedByteArray:
	var key: int = b.net_id if own else b.net_id + 65536
	var cached = _enc_cache.get(key)
	if cached != null:
		return cached
	var sb := _tmp
	sb.clear()
	sb.put_u16(b.net_id)
	sb.put_float(b.hp)
	sb.put_float(b.progress)
	var rally: bool = own and b.has_rally
	sb.put_u8((1 if b.complete else 0) | (2 if rally else 0) | (4 if b.hit_flash > 0.0 else 0))
	var tp := 0
	if own and not b.queue.is_empty():
		tp = clampi(roundi(b.train_timer / float(GameData.UNITS[b.queue[0]]["time"]) * 255.0), 0, 255)
	sb.put_u8(tp)
	if own:
		sb.put_u8(mini(b.queue.size(), 255))
		for k in b.queue:
			sb.put_u8(int(_unit_index[k]))
	else:
		sb.put_u8(0)
	if rally:
		_put_pos(sb, b.rally)
	var out := sb.data_array
	_enc_cache[key] = out
	return out


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func rpc_snapshot(data: PackedByteArray) -> void:
	if replica == null or not _from_host() or data.size() > MAX_PACKET:
		return
	_count_in(data.size())
	replica.apply_snapshot(data)


# ---------------------------------------------------------------- Utilidades de prueba

## Recuento de entidades vivas por equipo. Con for_team >= 0, solo lo que ese invitado debe conocer con certeza: unidades
## que ve (o propias), edificios propios, época y población. (Los edificios y recursos ajenos «recordados» se comprueban
## por identificador en la prueba: ver `scripts/net/mp_test.gd`.)
func world_counts(for_team: int = -1) -> Dictionary:
	var c := {}
	if for_team < 0:
		c["res"] = 0
	if world == null:
		return c
	var n: int = world.teams.size()
	for t in n:
		c["u%d" % t] = 0
		if for_team < 0 or t == for_team:
			c["b%d" % t] = 0
		c["epoch%d" % t] = world.epoch(t)
	var fg = world.fogs.get(for_team) if for_team >= 0 else null
	for u in world.units:
		if not u.dead and u.team < n and (for_team < 0 or _unit_wanted(for_team, fg, u)):
			c["u%d" % u.team] += 1
	for b in world.buildings:
		if not b.dead and b.team < n and (for_team < 0 or b.team == for_team):
			c["b%d" % b.team] += 1
	if for_team < 0:
		for r in world.resources:
			if not r.dead:
				c["res"] += 1
	if for_team >= 0:
		c["pop"] = int(world.pop_count[for_team])
	elif world.local_team >= 0:
		c["pop"] = int(world.pop_count[world.local_team])
	return c
