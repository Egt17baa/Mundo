class_name LobbyUi
extends CanvasLayer
## Interfaz del multijugador por internet (servidor de relevo), en red local o por VPN (ver docs/ARQUITECTURA.md §8b):
## pantalla «Multijugador» (con el selector «¿Dónde jugáis?»), «Crear partida» (código, direcciones, sala y ajustes),
## «Unirse» (partidas encontradas, dirección y código; por internet, un único código) y sala de espera del invitado. Durante la partida muestra un indicador de conexión y los nombres de los jugadores.
## Solo presentación: usa `NetSession` (creado por main.gd) y `LanDiscovery`; no toca la simulación.
##
## Parámetros que entrega a `NetSession.begin_game(params)`:
##   {era: int, lock_era: bool, seed: int, team_count: int (2-4), ai_teams: Array[int], difficulty: int}

signal back_to_menu

const TEAM_NAMES := ["azul", "rojo", "verde", "amarillo"]
const TEAM_COLORS := GameData.TEAM_COLORS   # los mismos colores que el juego
const GOLD := Color(1, 0.85, 0.4)
const SOFT := Color(0.95, 0.85, 0.6)
const ERROR_COLOR := Color(1.0, 0.58, 0.48)
const CONNECT_TIMEOUT := 10.0
const ONLINE_TIMEOUT := 15.0   ## por internet hay que pasar por el servidor: más margen
const MSG_SERVER := "No se ha podido conectar con el servidor. Comprueba tu conexión a internet."
const MSG_CODE := "El código tiene 6 letras o números, un guion y 6 cifras (por ejemplo K7P4QX-123456)."
const MSG_NO_SERVER := "Juego por internet: servidor aún no configurado"
const CFG_PATH := "user://ajustes.cfg"

var net: NetSession
var hud
var sfx
var disco: LanDiscovery
var root: Control
var screens := {}
var screen := ""
var test_addresses: Array = []   ## pruebas: direcciones falsas [{ip, vpn}]
var test_online_ok := false      ## pruebas: finge que hay servidor configurado
var h_fake_code := ""            ## pruebas: código de sala falso (sin conectar de verdad)
var use_online := false          ## «Por internet» (true) o «En la misma WiFi / VPN» (false)
var _closing := false

# Ajustes guardados
var player_name := ""
var last_ip := ""
var port := NetSession.DEFAULT_PORT

# Pantalla de inicio
var name_edit: LineEdit
var adv_box: Control
var m_net_btn: Button
var m_lan_btn: Button
var m_note: Label
var port_edit: LineEdit

# Crear partida
var h_count := 2
var h_era := 0
var h_lock := false
var h_fill_ai := true
var h_diff := 1
var h_count_btns: Array = []
var h_diff_btns: Array = []
var h_era_label: Label
var h_lock_btn: Button
var h_ai_btn: Button
var h_diff_row: Control
var h_code: Label
var h_addr_box: VBoxContainer
var h_room: VBoxContainer
var h_start: Button
var h_hint: Label
var h_share: Label
var h_wait := 0.0
var h_error: Label

# Unirse
var j_lan_box: VBoxContainer
var j_net_box: VBoxContainer
var j_net_code: LineEdit
var j_list: VBoxContainer
var j_empty: Label
var j_addr: LineEdit
var j_code: LineEdit
var j_status: Label
var j_enter: Button
var j_group: ButtonGroup
var j_sel := {}
var j_connecting := false
var j_wait := 0.0
var w_title: Label
var w_room: VBoxContainer

# En partida
var ind_panel: PanelContainer
var ind_box: VBoxContainer
var _ind_t := 0.0
var _last_roster: Array = []
var _seen_human := {}
var _ind_rows: Array = []
var _ind_dot: Label
var _ind_conn: Label
var test_mode := false
var test_params := {}


func _ready() -> void:
	layer = 15
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.name = "LobbyRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	disco = LanDiscovery.new()
	disco.name = "Discovery"
	add_child(disco)
	disco.games_changed.connect(_rebuild_games)
	_load_cfg()
	use_online = RelayConfig.available()
	_build_home()
	_build_host()
	_build_join()
	_build_wait()
	_build_indicator()
	_show("")


func setup(n: NetSession, h, s) -> void:
	net = n
	hud = h
	sfx = s
	if hud != null and hud.root != null:
		root.theme = hud.root.theme   # mismo estilo que el menú principal
	net.peer_joined.connect(_on_peer_joined)
	net.peer_left.connect(_on_peer_left)
	net.connected.connect(_on_connected)
	net.disconnected.connect(_on_disconnected)
	net.roster_changed.connect(_on_roster_changed)
	net.pin_changed.connect(_on_pin_changed)
	net.online_room_ready.connect(_on_room_ready)
	net.start_game.connect(_on_start_game)


func is_open() -> bool:
	return screen != ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and is_open():
		_back()


# ---------------------------------------------------------------- Utilidades de interfaz

func _click() -> void:
	if sfx != null:
		sfx.play("click")


func _btn(text: String, cb: Callable, size := Vector2(200, 56), fs := 20, toggle := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = toggle
	b.add_theme_font_size_override("font_size", fs)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	return b


func _lbl(text: String, fs := 18, col := Color(1, 0.96, 0.88), align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	return l


func _edit(placeholder: String, maxlen: int, kb: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.max_length = maxlen
	e.virtual_keyboard_type = kb
	e.custom_minimum_size = Vector2(0, 56)
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.add_theme_font_size_override("font_size", 26)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.04, 0.95)
	sb.border_color = Color(0.7, 0.56, 0.3)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(8)
	e.add_theme_stylebox_override("normal", sb)
	var sf: StyleBoxFlat = sb.duplicate()
	sf.border_color = Color(1, 0.85, 0.4)
	e.add_theme_stylebox_override("focus", sf)
	e.add_theme_color_override("font_color", Color(1, 0.96, 0.88))
	e.add_theme_color_override("font_placeholder_color", Color(0.6, 0.55, 0.45))
	return e


## Pantalla a pantalla completa con un panel central. Devuelve [raíz, VBox del panel].
func _make_screen(key: String, title: String, subtitle := "") -> Array:
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.025, 0.02, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	dim.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	cc.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	panel.add_child(vb)
	vb.add_child(_lbl(title, 36, GOLD))
	if subtitle != "":
		vb.add_child(_lbl(subtitle, 17, Color(0.85, 0.9, 1.0)))
	dim.visible = false
	screens[key] = dim
	return [dim, vb]


func _show(key: String) -> void:
	screen = key
	for k in screens:
		screens[k].visible = (k == key)
	if root != null:
		root.visible = key != ""
	if key == "join" and not use_online:
		disco.start_listening()
		_rebuild_games()
	else:
		disco.stop_listening()


## Botones de la fila de la sala: [cuadro de color, etiqueta] por hueco.
func _room_rows(box: VBoxContainer, n: int) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	for i in n:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 12)
		var sw := ColorRect.new()
		sw.custom_minimum_size = Vector2(26, 26)
		sw.color = TEAM_COLORS[i]
		var cc := CenterContainer.new()
		cc.add_child(sw)
		hb.add_child(cc)
		var l := _lbl("", 24, Color(1, 0.96, 0.88), HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(l)
		box.add_child(hb)


func _fill_room(box: VBoxContainer, names: Array, n: int, you: int, ai_fill: bool) -> void:
	if box.get_child_count() != n:
		_room_rows(box, n)
	for i in n:
		var hb: HBoxContainer = box.get_child(i)
		var l: Label = hb.get_child(1)
		var nm := String(names[i]) if i < names.size() else ""
		var sw: ColorRect = hb.get_child(0).get_child(0)
		if nm != "":
			l.text = nm + ("  (tú)" if i == you else "") + "   · " + String(TEAM_NAMES[i])
			l.add_theme_color_override("font_color", Color(1, 0.96, 0.88))
			sw.color = TEAM_COLORS[i]
		else:
			l.text = ("Jugador de la IA" if ai_fill else "Esperando jugador…") + "   · " + String(TEAM_NAMES[i])
			l.add_theme_color_override("font_color", Color(0.65, 0.62, 0.55))
			sw.color = TEAM_COLORS[i].darkened(0.55)


# ---------------------------------------------------------------- Ajustes guardados

func _load_cfg() -> void:
	var cf := ConfigFile.new()
	if cf.load(CFG_PATH) == OK:
		player_name = NetSession.clean_name(String(cf.get_value("red", "nombre", "")))
		last_ip = String(cf.get_value("red", "direccion", ""))
		if not last_ip.is_valid_ip_address():
			last_ip = ""
		port = clampi(int(cf.get_value("red", "puerto", NetSession.DEFAULT_PORT)), 1024, 65535)


func _save_cfg() -> void:
	if test_mode:
		return
	var cf := ConfigFile.new()
	cf.load(CFG_PATH)
	cf.set_value("red", "nombre", player_name)
	cf.set_value("red", "direccion", last_ip)
	cf.set_value("red", "puerto", port)
	cf.save(CFG_PATH)


func _digits(e: LineEdit, allow_dot := false) -> void:
	var out := ""
	for ch in e.text:
		if (ch >= "0" and ch <= "9") or (allow_dot and ch == "."):
			out += ch
	if out != e.text:
		var pos := e.caret_column
		e.text = out
		e.caret_column = mini(pos, out.length())


# ---------------------------------------------------------------- Inicio

func _build_home() -> void:
	var p := _make_screen("home", "Multijugador", "Juega con tus amigos por internet, en tu WiFi o en tu VPN")
	var vb: VBoxContainer = p[1]
	vb.custom_minimum_size = Vector2(520, 0)
	vb.add_theme_constant_override("separation", 14)
	var nrow := VBoxContainer.new()
	nrow.add_theme_constant_override("separation", 4)
	nrow.add_child(_lbl("Tu nombre (opcional)", 17, SOFT))
	name_edit = _edit("Jugador", 16, LineEdit.KEYBOARD_TYPE_DEFAULT)
	name_edit.text = player_name
	name_edit.text_changed.connect(func(_t): _name_changed())
	nrow.add_child(name_edit)
	vb.add_child(nrow)
	var mrow := VBoxContainer.new()
	mrow.add_theme_constant_override("separation", 6)
	mrow.add_child(_lbl("¿Dónde jugáis?", 17, SOFT))
	var mb := HBoxContainer.new()
	mb.alignment = BoxContainer.ALIGNMENT_CENTER
	mb.add_theme_constant_override("separation", 10)
	var mgrp := ButtonGroup.new()
	m_net_btn = _btn("Por internet", func(): _set_mode(true), Vector2(240, 60), 20, true)
	m_net_btn.button_group = mgrp
	m_lan_btn = _btn("En la misma WiFi / VPN", func(): _set_mode(false), Vector2(270, 60), 20, true)
	m_lan_btn.button_group = mgrp
	mb.add_child(m_net_btn)
	mb.add_child(m_lan_btn)
	mrow.add_child(mb)
	m_note = _lbl("", 16, Color(0.85, 0.9, 1.0))
	m_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mrow.add_child(m_note)
	vb.add_child(mrow)
	var r1 := CenterContainer.new()
	r1.add_child(_btn("Crear partida", _open_host, Vector2(380, 76), 30))
	vb.add_child(r1)
	var r2 := CenterContainer.new()
	r2.add_child(_btn("Unirse", _open_join, Vector2(380, 76), 30))
	vb.add_child(r2)
	vb.add_child(_lbl("Crea una partida y dile el código a tus amigos, o únete a la suya.", 16, Color(0.85, 0.85, 0.8)))
	_refresh_mode()
	# Opciones avanzadas
	var adv := _btn("Opciones avanzadas", func(): adv_box.visible = not adv_box.visible, Vector2(240, 40), 15)
	var ar := CenterContainer.new()
	ar.add_child(adv)
	vb.add_child(ar)
	adv_box = VBoxContainer.new()
	adv_box.add_theme_constant_override("separation", 4)
	adv_box.add_child(_lbl("Puerto de conexión (UDP). Solo cámbialo si tus amigos usan otro.", 15, SOFT))
	port_edit = _edit("7777", 5, LineEdit.KEYBOARD_TYPE_NUMBER)
	port_edit.text = str(port)
	port_edit.text_changed.connect(func(_t): _digits(port_edit); _port_changed())
	port_edit.custom_minimum_size = Vector2(0, 44)
	adv_box.add_child(port_edit)
	adv_box.visible = false
	vb.add_child(adv_box)
	var br := CenterContainer.new()
	br.add_child(_btn("Volver", _back, Vector2(200, 48), 20))
	vb.add_child(br)


func _online_ok() -> bool:
	return test_online_ok or RelayConfig.available()


func _set_mode(on: bool) -> void:
	use_online = on and _online_ok()
	_refresh_mode()


func _refresh_mode() -> void:
	if not _online_ok():
		use_online = false
	m_net_btn.disabled = not _online_ok()
	m_net_btn.set_pressed_no_signal(use_online)
	m_lan_btn.set_pressed_no_signal(not use_online)
	if not _online_ok():
		m_note.text = MSG_NO_SERVER
		m_note.add_theme_color_override("font_color", ERROR_COLOR)
	else:
		m_note.text = "Con un código, desde cualquier sitio, también con datos móviles." if use_online \
			else "Solo para amigos que estén en tu misma WiFi o en tu misma VPN."
		m_note.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))


func _name_changed() -> void:
	player_name = NetSession.clean_name(name_edit.text)
	_save_cfg()


func _port_changed() -> void:
	port = clampi(int(port_edit.text) if port_edit.text != "" else NetSession.DEFAULT_PORT, 1024, 65535)
	_save_cfg()


func open() -> void:
	_show("home")


func _back() -> void:
	match screen:
		"home":
			_show("")
			back_to_menu.emit()
		"host", "join":
			_close_session()
			_show("home")
		"wait":
			_close_session()
			_show("join")
		_:
			pass


func _close_session() -> void:
	j_connecting = false
	disco.stop_announcing()
	if net != null:
		_closing = true
		net.close()
		_closing = false


func _my_name() -> String:
	return player_name if player_name != "" else "Jugador"


# ---------------------------------------------------------------- Crear partida

func _build_host() -> void:
	var p := _make_screen("host", "Crear partida")
	var vb: VBoxContainer = p[1]
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	vb.add_child(cols)
	# Columna izquierda: ajustes
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(430, 0)
	left.add_theme_constant_override("separation", 8)
	cols.add_child(left)
	left.add_child(_lbl("Jugadores", 17, SOFT))
	var cr := HBoxContainer.new()
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	cr.add_theme_constant_override("separation", 10)
	var grp := ButtonGroup.new()
	for n in [2, 3, 4]:
		var nn: int = n
		var b := _btn(str(n), func(): _set_count(nn), Vector2(100, 52), 24, true)
		b.button_group = grp
		cr.add_child(b)
		h_count_btns.append(b)
	left.add_child(cr)
	left.add_child(_lbl("Época inicial", 17, SOFT))
	var er := HBoxContainer.new()
	er.alignment = BoxContainer.ALIGNMENT_CENTER
	er.add_theme_constant_override("separation", 8)
	er.add_child(_btn("<", func(): _step_era(-1), Vector2(64, 52), 26))
	h_era_label = _lbl("", 21, Color(1, 0.96, 0.88))
	h_era_label.custom_minimum_size = Vector2(240, 0)
	h_era_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	er.add_child(h_era_label)
	er.add_child(_btn(">", func(): _step_era(1), Vector2(64, 52), 26))
	left.add_child(er)
	h_lock_btn = _btn("", func(): h_lock = not h_lock; _refresh_host_settings(), Vector2(0, 46), 17)
	left.add_child(h_lock_btn)
	h_ai_btn = _btn("", func(): h_fill_ai = not h_fill_ai; _refresh_host_settings(), Vector2(0, 46), 17)
	left.add_child(h_ai_btn)
	var dr := VBoxContainer.new()
	dr.add_theme_constant_override("separation", 4)
	dr.add_child(_lbl("Dificultad de la IA", 17, SOFT))
	var dh := HBoxContainer.new()
	dh.alignment = BoxContainer.ALIGNMENT_CENTER
	dh.add_theme_constant_override("separation", 8)
	var dgrp := ButtonGroup.new()
	for d in 3:
		var dd: int = d
		var b2 := _btn(GameData.DIFFICULTY_NAMES[d], func(): h_diff = dd; _refresh_host_settings(), Vector2(126, 48), 19, true)
		b2.button_group = dgrp
		dh.add_child(b2)
		h_diff_btns.append(b2)
	dr.add_child(dh)
	left.add_child(dr)
	h_diff_row = dr
	# Columna derecha: código, direcciones y sala
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(430, 0)
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	h_code = _lbl("Código: ----", 54, GOLD)
	right.add_child(h_code)
	h_share = _lbl("Pásaselo a tus amigos: con él entran desde cualquier sitio, también con datos móviles.", 17, Color(0.85, 0.9, 1.0))
	h_share.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(h_share)
	h_addr_box = VBoxContainer.new()
	h_addr_box.add_theme_constant_override("separation", 0)
	right.add_child(h_addr_box)
	var sep := HSeparator.new()
	right.add_child(sep)
	right.add_child(_lbl("Sala", 17, SOFT))
	h_room = VBoxContainer.new()
	h_room.add_theme_constant_override("separation", 4)
	right.add_child(h_room)
	h_hint = _lbl("", 16, Color(0.85, 0.9, 1.0))
	h_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(h_hint)
	h_error = _lbl("", 16, ERROR_COLOR)
	h_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(h_error)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 16)
	h_start = _btn("Empezar", _on_start, Vector2(260, 68), 30)
	btns.add_child(h_start)
	btns.add_child(_btn("Cancelar", _back, Vector2(160, 68), 20))
	vb.add_child(btns)


func _open_host() -> void:
	_show("host")
	h_error.text = ""
	_start_hosting()


func _start_hosting() -> void:
	net.player_name = _my_name()
	h_wait = 0.0
	if use_online:
		if test_mode and (h_fake_code != "" or test_online_ok):
			_refresh_host_settings()   # pruebas: sin servidor
			return
		if net.is_host:
			_closing = true
			net.close()   # nueva sala con el aforo elegido
			_closing = false
		var oerr := net.host_online(h_count)
		if oerr != OK:
			_host_online_failed()
			return
		h_error.text = ""
		_refresh_host_settings()
		return
	var err := net.host(port, h_count)
	if err != OK:
		net.close()
		h_code.text = "Código: ----"
		h_error.text = "No se ha podido crear la partida. Puede que ya haya otra abierta en este dispositivo."
		_refresh_host_settings()
		return
	h_error.text = ""
	disco.start_announcing(_announce_info())
	_refresh_host_settings()


func _host_online_failed() -> void:
	_closing = true
	net.close()
	_closing = false
	h_error.text = MSG_SERVER
	_refresh_host_settings()


## El servidor ya ha dado la sala: aparece el código para compartir.
func _on_room_ready(_code: String) -> void:
	if screen == "host" and use_online:
		h_error.text = ""
		_refresh_host_settings()


func _share_code() -> String:
	return h_fake_code if h_fake_code != "" else net.share_code()


func _announce_info() -> Dictionary:
	return {"name": "Partida de %s" % _my_name(), "count": 1 + net.guests.size(), "max": net.max_players,
		"version": String(ProjectSettings.get_setting("application/config/version", "?")), "port": port}


func _set_count(n: int) -> void:
	if (n == h_count and net.is_host) or not net.guests.is_empty():
		_refresh_host_settings()   # con amigos ya en la sala el aforo no cambia
		return
	h_count = n
	_start_hosting()   # nueva sala con el aforo elegido (y nuevo código)


func _step_era(d: int) -> void:
	h_era = posmod(h_era + d, GameData.EPOCHS.size())
	_refresh_host_settings()


## Direcciones útiles del equipo, [{ip, vpn}]: sin bucle local; la VPN (tun/tap, OpenVPN, WireGuard, 10.8.x.x) marcada.
static func addresses() -> Array:
	var out: Array = []
	var seen := {}
	for itf in IP.get_local_interfaces():
		var nm := String(itf.get("name", "")).to_lower()
		var fr := String(itf.get("friendly", "")).to_lower()
		if nm == "lo" or nm.begins_with("docker") or nm.begins_with("veth") or nm.begins_with("br-") or nm.begins_with("virbr"):
			continue
		var vpn := nm.begins_with("tun") or nm.begins_with("tap") or nm.begins_with("wg") or nm.begins_with("ovpn") \
			or nm.begins_with("utun") or nm.begins_with("ppp") or fr.contains("openvpn") or fr.contains("vpn") \
			or fr.contains("wintun") or fr.contains("wireguard") or fr.contains("tap-") \
			or nm.begins_with("tailscale") or nm.begins_with("zt") or fr.contains("tailscale") or fr.contains("zerotier")
		# Datos móviles de Android (rmnet, ccmni, clat…): la operadora da una dirección interna inalcanzable desde fuera.
		var mobile := nm.begins_with("rmnet") or nm.begins_with("ccmni") or nm.begins_with("pdp") or nm.begins_with("clat") \
			or nm.begins_with("v4-") or nm.begins_with("seth") or nm.begins_with("rev_rmnet")
		for a in itf.get("addresses", []):
			var s := String(a)
			if s.count(".") == 3 and not s.begins_with("127.") and not s.begins_with("169.254.") and not seen.has(s):
				seen[s] = true
				var is_vpn: bool = vpn or s.begins_with("10.8.") or _is_cgnat_vpn(s, mobile)
				out.append({"ip": s, "vpn": is_vpn, "mobile": mobile and not is_vpn})
	if out.is_empty():
		for s in NetSession.local_ips():
			out.append({"ip": s, "vpn": String(s).begins_with("10.8."), "mobile": false})
	# Primero la VPN (la que sirve para amigos de lejos), después Wi-Fi y al final los datos móviles.
	out.sort_custom(func(a, b): return _addr_rank(a) < _addr_rank(b))
	return out


## Tailscale da direcciones 100.64.0.0/10 en su propia interfaz (no en la de datos móviles).
static func _is_cgnat_vpn(ip: String, mobile: bool) -> bool:
	var o := ip.split(".")
	return not mobile and int(o[0]) == 100 and int(o[1]) >= 64 and int(o[1]) <= 127


static func _addr_rank(a: Dictionary) -> int:
	return 0 if a.get("vpn", false) else (2 if a.get("mobile", false) else 1)


func _refresh_host_settings() -> void:
	for i in h_count_btns.size():
		(h_count_btns[i] as Button).set_pressed_no_signal(i + 2 == h_count)
	for i in h_diff_btns.size():
		(h_diff_btns[i] as Button).set_pressed_no_signal(i == h_diff)
	h_era_label.text = GameData.epoch_name(h_era)
	h_lock_btn.text = "Avance de épocas: " + ("solo esta época" if h_lock else "libre")
	h_ai_btn.text = "Huecos vacíos: " + ("los ocupa la IA" if h_fill_ai else "se quedan vacíos")
	h_diff_row.visible = h_fill_ai
	for c in h_addr_box.get_children():
		h_addr_box.remove_child(c)
		c.queue_free()
	h_share.visible = false
	if use_online:
		# Por internet no se muestran direcciones: solo el código que da el servidor.
		var code := _share_code()
		if code != "":
			h_code.text = "Código: " + code
			h_code.add_theme_font_size_override("font_size", 38)
			h_share.visible = true
		elif h_error.text != "":
			h_code.text = "Código: ----"
			h_code.add_theme_font_size_override("font_size", 38)
		else:
			h_code.text = "Conectando con el servidor…"
			h_code.add_theme_font_size_override("font_size", 28)
		_refresh_room()
		return
	h_code.add_theme_font_size_override("font_size", 54)
	h_code.text = "Código: %s" % (net.pin if net.is_host else "----")
	var addrs: Array = test_addresses if not test_addresses.is_empty() else addresses()
	if addrs.is_empty():
		h_addr_box.add_child(_lbl("Sin conexión a ninguna red", 22, ERROR_COLOR))
	var any_vpn := false
	var any_mobile := false
	for a in addrs.slice(0, 4):
		var txt := "Dirección VPN: %s" if a["vpn"] else ("Datos móviles: %s" if a.get("mobile", false) else "Dirección WiFi: %s")
		var col := Color(0.7, 1.0, 0.75) if a["vpn"] else (ERROR_COLOR if a.get("mobile", false) else Color(0.8, 0.95, 1.0))
		h_addr_box.add_child(_lbl(txt % a["ip"], 28, col))
		any_vpn = any_vpn or a["vpn"]
		any_mobile = any_mobile or a.get("mobile", false)
	if not any_vpn:
		var tip := "Sin VPN: solo pueden unirse amigos de tu misma WiFi." if not any_mobile \
			else "Con datos móviles nadie puede unirse. Para jugar con amigos de lejos, elige «Por internet»."
		var tl := _lbl(tip, 16, ERROR_COLOR if any_mobile else Color(0.85, 0.85, 0.75))
		tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		h_addr_box.add_child(tl)
	_refresh_room()


func _refresh_room() -> void:
	if not net.is_host and not test_mode:
		return
	var names: Array = net.get_roster() if net.is_host else [_my_name()]
	_last_roster = names.duplicate()
	_fill_room(h_room, names, h_count, 0, h_fill_ai)
	var guests := net.guests.size()
	h_start.disabled = guests < 1
	var hint := "Tus amigos deben estar en tu misma WiFi o en tu VPN."
	if use_online:
		hint = "Pasa el código a tus amigos para que entren."
	h_hint.text = hint if guests < 1 else "Cuando estéis todos, pulsa «Empezar»."
	if guests < 1:
		h_hint.text += "\nPara empezar necesitas al menos un amigo en la sala."
	if not use_online and net.is_host:
		disco.update_info(_announce_info())


func _on_peer_joined(_id: int, _team: int) -> void:
	if net.is_host:
		net.send_roster()
		if screen == "host":
			_refresh_host_settings()
		if sfx != null:
			sfx.play("click")


## Demasiados intentos con códigos erróneos: el anfitrión recibe un PIN nuevo y se le avisa.
func _on_pin_changed(new_pin: String) -> void:
	var shown := (net.room_code + "-" + new_pin) if use_online and net.room_code != "" else new_pin
	var msg := "Alguien ha intentado entrar con códigos erróneos; código nuevo: %s" % shown
	if screen == "host":
		h_error.text = msg
		_refresh_host_settings()
	elif hud != null:
		hud.show_message(msg)
	if sfx != null:
		sfx.play("error")


func _on_peer_left(team: int) -> void:
	if not net.is_host:
		return
	net.send_roster()
	if net.in_game:
		# El aviso («X se ha desconectado; la IA toma su pueblo») lo da main.gd; aquí solo se actualiza el indicador.
		if not (net.world != null and is_instance_valid(net.world) and net.world.is_eliminated(team)):
			_seen_human.erase(team)   # ahora lo lleva la IA
		_last_roster = net.get_roster()
	elif screen == "host":
		_refresh_host_settings()


func _on_start() -> void:
	if net == null or not net.is_host or net.guests.is_empty():
		return
	net.compact_teams()   # equipos humanos consecutivos: los huecos vacíos se quedan al final
	var occupied: Array = [0]
	occupied.append_array(net.guest_teams())
	var top := 1
	for t in occupied:
		top = maxi(top, int(t) + 1)
	var team_count := h_count if h_fill_ai else maxi(top, 2)
	var ai: Array[int] = []
	for t in team_count:
		if not (t in occupied):
			ai.append(t)
	var params := {"era": h_era, "lock_era": h_lock, "seed": randi() & 0x7FFFFFFF, "team_count": team_count,
		"ai_teams": ai, "difficulty": h_diff}
	_last_roster = net.get_roster()
	net.send_roster()
	net.begin_game(params)


# ---------------------------------------------------------------- Unirse

func _build_join() -> void:
	var p := _make_screen("join", "Unirse a una partida")
	var vb: VBoxContainer = p[1]
	vb.custom_minimum_size = Vector2(760, 0)
	# Por internet: un único campo con el código de la partida.
	j_net_box = VBoxContainer.new()
	j_net_box.add_theme_constant_override("separation", 8)
	j_net_box.add_child(_lbl("Código de la partida", 17, SOFT))
	j_net_code = _edit("K7P4QX-123456", 13, LineEdit.KEYBOARD_TYPE_DEFAULT)
	j_net_code.text_changed.connect(func(_t): _clean_net_code(); _join_changed())
	j_net_code.text_submitted.connect(func(_t): _on_enter())
	j_net_box.add_child(j_net_code)
	var nh := _lbl("Te lo da el anfitrión. Da igual si escribes mayúsculas o minúsculas.", 16, Color(0.85, 0.85, 0.8))
	nh.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	j_net_box.add_child(nh)
	vb.add_child(j_net_box)
	# En la misma WiFi / VPN: lista de partidas, dirección y código.
	j_lan_box = VBoxContainer.new()
	j_lan_box.add_theme_constant_override("separation", 10)
	vb.add_child(j_lan_box)
	j_lan_box.add_child(_lbl("Partidas encontradas en tu red", 17, SOFT))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 180)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	j_lan_box.add_child(sc)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 6)
	sc.add_child(inner)
	j_empty = _lbl("Buscando partidas…\nSi no aparece la de tu amigo, escribe su dirección abajo.", 17, Color(0.75, 0.75, 0.7))
	inner.add_child(j_empty)
	j_list = VBoxContainer.new()
	j_list.add_theme_constant_override("separation", 6)
	j_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_child(j_list)
	j_group = ButtonGroup.new()
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 20)
	var a := VBoxContainer.new()
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a.add_child(_lbl("Dirección del anfitrión", 17, SOFT))
	j_addr = _edit("192.168.1.20", 15, LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL)
	j_addr.text_changed.connect(func(_t): _digits(j_addr, true); _join_changed())
	a.add_child(j_addr)
	fr.add_child(a)
	var c := VBoxContainer.new()
	c.custom_minimum_size = Vector2(220, 0)
	c.add_child(_lbl("Código", 17, SOFT))
	j_code = _edit("1234", 4, LineEdit.KEYBOARD_TYPE_NUMBER)
	j_code.text_changed.connect(func(_t): _digits(j_code); _join_changed())
	c.add_child(j_code)
	fr.add_child(c)
	j_lan_box.add_child(fr)
	j_status = _lbl("", 17, ERROR_COLOR)
	j_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	j_status.custom_minimum_size = Vector2(0, 46)
	vb.add_child(j_status)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 16)
	j_enter = _btn("Entrar", _on_enter, Vector2(260, 68), 30)
	btns.add_child(j_enter)
	btns.add_child(_btn("Volver", _back, Vector2(160, 68), 20))
	vb.add_child(btns)


func _open_join() -> void:
	j_connecting = false
	j_sel = {}
	j_status.text = ""
	j_status.add_theme_color_override("font_color", ERROR_COLOR)
	j_addr.text = last_ip
	j_code.text = ""
	j_net_code.text = ""
	j_lan_box.visible = not use_online
	j_net_box.visible = use_online
	_show("join")
	_join_changed()


func _rebuild_games() -> void:
	if j_list == null or screen != "join":
		return
	for c in j_list.get_children():
		j_list.remove_child(c)
		c.queue_free()
	var ver := String(ProjectSettings.get_setting("application/config/version", "?"))
	for g in disco.games:
		var gg: Dictionary = g
		var ok_ver: bool = gg["version"] == ver
		var full: bool = gg["count"] >= gg["max"]
		var t := "%s  ·  %s  ·  %d/%d jugadores" % [gg["name"], gg["ip"], gg["count"], gg["max"]]
		if not ok_ver:
			t += "  (versión distinta)"
		elif full:
			t += "  (llena)"
		var b := _btn(t, func(): _pick_game(gg), Vector2(0, 52), 21, true)
		b.button_group = j_group
		b.disabled = (not ok_ver) or full
		b.set_pressed_no_signal(not j_sel.is_empty() and j_sel.get("ip") == gg["ip"] and j_sel.get("port") == gg["port"])
		j_list.add_child(b)
	j_empty.visible = disco.games.is_empty()
	if disco.bind_error != OK and disco.games.is_empty():
		j_empty.text = "No se puede buscar partidas en este momento.\nEscribe la dirección del anfitrión abajo."


func _pick_game(g: Dictionary) -> void:
	j_sel = g
	j_addr.text = String(g["ip"])
	j_status.text = ""
	_join_changed()
	if j_code.text.length() < 4:
		j_code.grab_focus()


func _join_port() -> int:
	if not j_sel.is_empty() and j_addr.text == String(j_sel["ip"]):
		return int(j_sel["port"])
	return port


func _join_changed() -> void:
	if not j_sel.is_empty() and j_addr.text != String(j_sel["ip"]):
		j_sel = {}
		for b in j_list.get_children():
			(b as Button).set_pressed_no_signal(false)
	if use_online:
		j_enter.disabled = j_connecting or j_net_code.text.length() < 12
		return
	j_enter.disabled = j_connecting or not j_addr.text.is_valid_ip_address() or j_code.text.length() != 4


## Deja solo letras, cifras y guion, en mayúsculas.
func _clean_net_code() -> void:
	var out := ""
	for ch in j_net_code.text.to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "-":
			out += ch
	if out != j_net_code.text:
		var pos := j_net_code.caret_column
		j_net_code.text = out
		j_net_code.caret_column = mini(pos, out.length())


func _on_enter_online() -> void:
	if j_connecting:
		return
	if RelayProtocol.parse_join_code(j_net_code.text).is_empty():
		_join_failed(MSG_CODE)
		return
	net.player_name = _my_name()
	var err := net.join_online(j_net_code.text)
	if err == ERR_INVALID_PARAMETER:
		_join_failed(MSG_CODE)
		return
	if err != OK:
		_join_failed(MSG_SERVER)
		return
	j_connecting = true
	j_wait = 0.0
	j_status.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	j_status.text = "Conectando…"
	_join_changed()


func _on_enter() -> void:
	if use_online:
		_on_enter_online()
		return
	if j_connecting or not j_addr.text.is_valid_ip_address() or j_code.text.length() != 4:
		return
	net.player_name = _my_name()
	var ip := j_addr.text
	var err := net.join(ip, j_code.text, _join_port())
	if err != OK:
		_join_failed("No se encuentra la partida. Comprueba la dirección y que estáis en la misma WiFi o en la misma VPN (si tu amigo está lejos, los dos necesitáis la misma VPN, por ejemplo Tailscale).")
		return
	last_ip = ip
	_save_cfg()
	j_connecting = true
	j_wait = 0.0
	j_status.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
	j_status.text = "Conectando…"
	_join_changed()


func _join_failed(msg: String) -> void:
	j_connecting = false
	j_status.add_theme_color_override("font_color", ERROR_COLOR)
	j_status.text = msg
	_join_changed()


## Traduce el motivo técnico del núcleo a un mensaje claro.
static func friendly_reason(reason: String) -> String:
	if reason.contains("PIN"):
		return "El código no es correcto. Pídeselo de nuevo al anfitrión."
	if reason.contains("llena"):
		return "La partida está llena."
	if reason.contains("ya ha empezado"):
		return "La partida ya ha empezado."
	if reason.contains("Sala no encontrada"):
		return "No hay ninguna partida con ese código. Revisa que esté bien escrito y que el anfitrión siga con la partida abierta."
	if reason.contains("anfitrión ha cerrado"):
		return "El anfitrión ha cerrado la partida."
	if reason.contains("Versiones"):
		return "Tu juego y el del anfitrión son de versiones distintas. Los dos debéis tener la misma versión."
	if reason.contains("Red no permitida"):
		return "El anfitrión solo acepta jugadores de su WiFi o su VPN."
	if reason.contains("bloqueada"):
		return "Demasiados intentos fallidos. Espera a que el anfitrión cree otra sala."
	if reason.contains("No se ha podido conectar"):
		return "No se encuentra la partida. Comprueba la dirección y que estáis en la misma WiFi o en la misma VPN (si tu amigo está lejos, los dos necesitáis la misma VPN, por ejemplo Tailscale)."
	if reason.contains("Se ha perdido"):
		return "Se ha perdido la conexión con el anfitrión."
	return reason


func _on_connected() -> void:
	if screen != "join" or not j_connecting:
		return
	j_connecting = false
	_open_wait()


func _on_disconnected(reason: String) -> void:
	if not is_open() or _closing:
		return
	if screen == "host" and use_online:
		# El servidor ha fallado o se ha cortado la conexión: se queda en la pantalla, con el aviso.
		_closing = true
		net.close()
		_closing = false
		h_error.text = MSG_SERVER
		_refresh_host_settings()
		return
	var msg := friendly_reason(reason)
	if screen == "wait":
		_show("join")
		j_status.add_theme_color_override("font_color", ERROR_COLOR)
		j_status.text = "El anfitrión ha cerrado la sala." if reason.contains("Se ha perdido") else msg
		_join_changed()
	elif screen == "join":
		_join_failed(msg)
	elif screen == "host":
		h_error.text = msg
		_show("home")


# ---------------------------------------------------------------- Sala de espera del invitado

func _build_wait() -> void:
	var p := _make_screen("wait", "Sala de espera")
	var vb: VBoxContainer = p[1]
	vb.custom_minimum_size = Vector2(560, 0)
	vb.add_theme_constant_override("separation", 14)
	w_title = _lbl("", 20, Color(0.85, 0.95, 1.0))
	vb.add_child(w_title)
	w_room = VBoxContainer.new()
	w_room.add_theme_constant_override("separation", 6)
	vb.add_child(w_room)
	vb.add_child(_lbl("Esperando a que el anfitrión empiece la partida…", 18, SOFT))
	var br := CenterContainer.new()
	br.add_child(_btn("Salir", _back, Vector2(200, 60), 22))
	vb.add_child(br)


func _open_wait() -> void:
	_show("wait")
	w_title.text = "Te has unido a la partida" if use_online else "Te has unido a la partida de %s" % String(j_addr.text)
	_on_roster_changed()


func _on_roster_changed() -> void:
	var r: Array = net.get_roster()
	if screen == "wait":
		_fill_room(w_room, r, maxi(r.size(), 2), -1, false)
		if r.size() > 0 and String(r[0]) != "":
			w_title.text = "Sala de %s" % String(r[0])
	elif net.in_game and net.is_guest:
		# Alguien se ha ido durante la partida (el aviso llega del anfitrión): su pueblo pasa a la IA
		for i in r.size():
			if String(r[i]) == "" and i < _last_roster.size() and String(_last_roster[i]) != "" \
					and not (net.world != null and is_instance_valid(net.world) and net.world.is_eliminated(i)):
				_seen_human.erase(i)
	_last_roster = r.duplicate()


func _on_start_game(_params: Dictionary) -> void:
	_last_roster = net.get_roster() if net.is_host else net.roster.duplicate()
	for i in _last_roster.size():
		if String(_last_roster[i]) != "":
			_seen_human[i] = true
	disco.stop()
	_show("")


# ---------------------------------------------------------------- Indicador en partida

func _build_indicator() -> void:
	ind_panel = PanelContainer.new()
	ind_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ind_panel)
	ind_panel.offset_left = 8
	ind_panel.offset_top = 60
	ind_box = VBoxContainer.new()
	ind_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ind_box.add_theme_constant_override("separation", 2)
	ind_panel.add_child(ind_box)
	ind_panel.visible = false


static func rtt_color(ms: float, known: bool) -> Color:
	if not known:
		return Color(0.6, 0.6, 0.6)
	if ms < 90.0:
		return Color(0.35, 0.9, 0.4)
	if ms < 220.0:
		return Color(0.98, 0.82, 0.25)
	return Color(0.95, 0.3, 0.25)


func _ind_label(text: String, fs: int, col: Color) -> Label:
	var l := _lbl(text, fs, col, HORIZONTAL_ALIGNMENT_LEFT)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Crea una sola vez las filas del indicador (conexión + un renglón por equipo); después solo se cambia texto y color.
func _build_ind_rows(teams: int) -> void:
	for c in ind_box.get_children():
		ind_box.remove_child(c)
		c.queue_free()
	_ind_rows.clear()
	var conn := HBoxContainer.new()
	conn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	conn.add_theme_constant_override("separation", 6)
	_ind_dot = _ind_label("●", 18, Color(0.6, 0.6, 0.6))
	_ind_conn = _ind_label("Conectando…", 15, Color(0.9, 0.9, 0.85))
	conn.add_child(_ind_dot)
	conn.add_child(_ind_conn)
	ind_box.add_child(conn)
	for t in teams:
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", 8)
		var sw := ColorRect.new()
		sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.custom_minimum_size = Vector2(14, 14)
		var sc := CenterContainer.new()
		sc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sc.add_child(sw)
		hb.add_child(sc)
		var lb := _ind_label("", 15, Color(1, 0.96, 0.88))
		hb.add_child(lb)
		ind_box.add_child(hb)
		_ind_rows.append({"sw": sw, "lbl": lb})


func _update_indicator() -> void:
	var show := net != null and net.in_game and net.active and net.world != null and is_instance_valid(net.world)
	ind_panel.visible = show and not (hud != null and hud.menu_panel.visible)
	if not show:
		return
	root.visible = true
	var roster: Array = net.get_roster()
	var teams: int = net.world.teams.size()
	if _ind_rows.size() != teams:
		_build_ind_rows(teams)
	var me: int = net.world.local_team
	_ind_dot.add_theme_color_override("font_color", rtt_color(net.rtt_ms, net.rtt_n > 0))
	_ind_conn.text = ("Conexión %d ms" % int(net.rtt_ms)) if net.rtt_n > 0 else "Conectando…"
	for t in teams:
		var nm := String(roster[t]) if t < roster.size() else ""
		var col: Color = TEAM_COLORS[mini(t, 3)]
		var txt := nm
		if nm == "":
			txt = "(desconectado)" if _seen_human.has(t) else "IA"
			col = col.darkened(0.45)
		else:
			_seen_human[t] = true
		if t == me:
			txt += " (tú)"
		var row: Dictionary = _ind_rows[t]
		(row["sw"] as ColorRect).color = col
		var lb: Label = row["lbl"]
		lb.text = txt
		lb.add_theme_color_override("font_color", Color(1, 0.96, 0.88) if nm != "" else Color(0.7, 0.68, 0.62))


func _process(delta: float) -> void:
	if j_connecting:
		j_wait += delta
		if j_wait > (ONLINE_TIMEOUT if use_online else CONNECT_TIMEOUT):
			net.close()
			_join_failed(MSG_SERVER if use_online else friendly_reason("No se ha podido conectar con el anfitrión"))
	if screen == "host" and use_online and not test_mode and net != null and _share_code() == "" and h_error.text == "":
		h_wait += delta
		if h_wait > ONLINE_TIMEOUT:
			_host_online_failed()
	_ind_t -= delta
	if _ind_t <= 0.0:
		_ind_t = 0.5
		if net != null:
			_update_indicator()


# ---------------------------------------------------------------- Prueba de interfaz (`-- --lobby-test`)
## Anfitrión (`--lobby-test [--screenshot=/ruta.png]`): recorre las pantallas con capturas (`/ruta_1_inicio.png`...),
## lanza un segundo proceso invitado (`--lobby-test-guest`, que entra por la propia interfaz), empieza la partida y
## comprueba que el invitado recibe equipo y nombres. Imprime `LOBBY TEST OK` o `LOBBY TEST FALLO: motivo`.

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _secs(t: float) -> void:
	await get_tree().create_timer(t, true, false, true).timeout


func _shot(base: String, tag: String) -> void:
	await _frames(4)
	await RenderingServer.frame_post_draw
	if base == "":
		return
	var path := base.get_basename() + "_" + tag + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	print("LOBBY TEST: captura %s (%s)" % [path, error_string(err)])


func _fail(msg: String) -> void:
	print("LOBBY TEST FALLO: ", msg)
	get_parent()._quit(1)


func run_test(guest: bool, ip: String, p: int, args: PackedStringArray, shot_path: String) -> void:
	test_mode = true
	port = p
	var pin := ""
	for a in args:
		if a.begins_with("--pin="):
			pin = a.substr(6)
	if guest:
		_test_guest(ip, pin)
	else:
		_test_host(shot_path)


func _test_guest(ip: String, pin: String) -> void:
	player_name = "Marta"
	await _frames(5)
	_open_join()
	j_addr.text = ip
	j_code.text = pin
	_join_changed()
	_on_enter()
	var t := 0.0
	while screen != "wait" and t < 20.0:
		await _secs(0.2)
		t += 0.2
	if screen != "wait":
		print("LOBBY TEST GUEST FALLO: no entró en la sala (%s)" % j_status.text)
		get_parent()._quit(1)
		return
	net.start_game.connect(func(prm): test_params = prm)
	t = 0.0
	while test_params.is_empty() and t < 60.0:
		await _secs(0.2)
		t += 0.2
	var r: Array = net.get_roster()
	if test_params.is_empty() or int(test_params.get("team", -1)) != 1 or r.size() < 2 or r[0] != "Ana" or r[1] != "Marta":
		print("LOBBY TEST GUEST FALLO: params=%s sala=%s" % [str(test_params), str(r)])
		get_parent()._quit(1)
		return
	print("LOBBY TEST GUEST OK: equipo %d, sala %s" % [int(test_params["team"]), str(r)])
	await _secs(12.0)
	get_parent()._quit(0)


## Pantallas por internet con datos falsos: no hace falta servidor ni conexión.
func _test_online_screens(base: String) -> void:
	test_online_ok = true
	_set_mode(true)
	open()
	await _shot(base, "8_internet_inicio")
	_open_join()
	j_net_code.text = "k7p4q-12"
	_clean_net_code()
	_join_changed()
	_join_failed(MSG_CODE)
	await _shot(base, "9_internet_unirse_error")
	_back()
	_open_host()   # sin sala todavía: «Conectando con el servidor…» (test_mode evita llamar al servidor)
	h_wait = 0.0
	await _shot(base, "10_internet_conectando")
	h_fake_code = "K7P4QX-123456"
	_refresh_host_settings()
	await _shot(base, "11_internet_codigo")
	h_fake_code = ""
	_back()
	_set_mode(false)
	test_online_ok = false
	_refresh_mode()


func _test_host(base: String) -> void:
	player_name = "Ana"
	await _frames(10)
	open()
	await _shot(base, "1_inicio")
	# Unirse, con dos partidas anunciadas por UDP (la segunda, llena)
	_open_join()
	var ver := String(ProjectSettings.get_setting("application/config/version", "?"))
	var anns: Array = []
	for g in [["Partida de Ana", 1, 3, 7777], ["Sala de Luis", 2, 2, 7790], ["Partida antigua", 1, 2, 7791]]:
		var an := LanDiscovery.new()
		add_child(an)
		an.loopback_only = true
		an.start_announcing({"name": g[0], "count": g[1], "max": g[2], "version": ver if g[3] != 7791 else "0.0.1", "port": g[3]})
		anns.append(an)
	await _secs(2.5)
	if disco.games.size() != 3:
		_fail("descubrimiento: se esperaban 3 partidas y hay %d" % disco.games.size())
		return
	_pick_game(disco.games[0])
	_rebuild_games()
	j_code.text = "4821"
	_join_changed()
	await _shot(base, "2_unirse")
	_join_failed(friendly_reason("PIN incorrecto"))
	await _shot(base, "3_error_codigo")
	_join_failed(friendly_reason("No se ha podido conectar con el anfitrión"))
	await _shot(base, "4_error_no_encontrada")
	for an in anns:
		an.queue_free()
	_back()
	await _test_online_screens(base)
	# Crear partida
	test_addresses = [{"ip": "100.101.7.12", "vpn": true, "mobile": false}, {"ip": "192.168.1.20", "vpn": false, "mobile": false}]
	_open_host()
	_set_count(3)
	h_era = 1
	_refresh_host_settings()
	await _shot(base, "5_crear_vacia")
	var args := PackedStringArray()
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	args.append_array(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--lobby-test-guest",
		"--join=127.0.0.1", "--port=%d" % port, "--pin=%s" % net.pin])
	var pid := OS.create_process(OS.get_executable_path(), args)
	var t := 0.0
	while net.guests.is_empty() and t < 40.0:
		await _secs(0.2)
		t += 0.2
	if net.guests.is_empty():
		OS.kill(pid)
		_fail("el invitado no entró en la sala")
		return
	await _secs(1.0)
	await _shot(base, "6_crear_sala")
	net.start_game.connect(func(prm): test_params = prm)
	_on_start()
	await _secs(6.0)
	if test_params.is_empty() or int(test_params.get("team_count", 0)) != 3 or test_params.get("ai_teams") != [2]:
		OS.kill(pid)
		_fail("parámetros de inicio inesperados: %s" % str(test_params))
		return
	await _shot(base, "7_partida")
	await _secs(4.0)
	OS.kill(pid)
	print("LOBBY TEST OK: partida iniciada con %s" % str(test_params))
	get_parent()._quit(0)
