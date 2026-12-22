class_name Hud
extends CanvasLayer
## Interfaz: barra de recursos, panel de selección con acciones, minimapa, botones rápidos y menús.

signal start_requested(difficulty: int)
signal campaign_requested
signal multiplayer_requested

const STATE_NAMES := ["Ocioso", "Moviéndose", "Atacando", "Recogiendo", "Llevando recursos", "Construyendo"]

var world
var controller
var sfx
var cam: RtsCamera
var root: Control
var blocking: Array = []
var game_ui: Array = []
var res_labels := {}
var pop_label: Label
var epoch_label: Label
var sel_panel: PanelContainer
var sel_title: Label
var sel_info: Label
var action_grid: GridContainer
var cost_buttons: Array = []
var sel_signature := "#"
const BATCHES := [1, 5, 10, 25, 50]
var train_batch := 1   ## unidades que encola cada toque en un botón de entrenar
var info_timer := 0.0
var msg_label: Label
var msg_timer := 0.0
var place_panel: PanelContainer
var place_label: Label
var minimap: Control
var minimap_timer := 0.0
var box_btn: Button
var menu_panel: Control
var end_panel: Control
## Aviso al jugador eliminado en una partida de varios equipos (seguir mirando o salir).
var elim_panel: Control
var end_title: Label
var end_stats: Label
var pause_panel: Control
var sound_btn: Button
var selected_era := 0
var lock_era := false
var lock_btn: Button
var music_btn: Button
## Controles de otras capas (p. ej. el panel de objetivos) que también deben bloquear los toques al mapa.
var extra_blocking: Array = []
## Si es true, el botón Atrás de Android no pausa (diapositivas y cinemática de la campaña).
var input_locked := false
var home_box: Control
var side_box: Control
## Suprime los controles de partida (botones laterales, minimapa, selección) mientras hay diapositivas.
var ui_suppressed := false
var quality_btns: Array = []
var fps_btns: Array = []
var vibration_btns: Array = []
var free_box: Control
var pause_btn: Button
## Partida libre: rivales de la IA (1 a 3). La fila solo se muestra si main.gd activa `rivals_available`
## (cuando el mundo admite más de 2 equipos); mientras tanto la partida libre es de 1 contra 1.
var rivals := 1
var rivals_row: Control


func setup(w, c, camera: RtsCamera) -> void:
	world = w
	controller = c
	cam = camera
	controller.selection_changed.connect(func(): _refresh_selection())
	world.message.connect(show_message)


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.name = "HudRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = _make_theme()
	_build_top_bar()
	_build_side_buttons()
	_build_selection_panel()
	_build_minimap()
	_build_messages()
	_build_place_hint()
	_build_menu()
	_build_end_panel()
	_build_pause_panel()
	_set_game_ui_visible(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if world == null or not world.started or world.game_over or input_locked:
			return
		if not get_tree().paused and controller.place_kind != "":
			controller.cancel_place()
		elif not get_tree().paused and not controller.selection.is_empty():
			controller.clear_selection()
		else:
			_set_paused(not get_tree().paused)


# ---------------------------------------------------------------- Construcción de la UI

func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 20
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.1, 0.08, 0.06, 0.88)
	panel.border_color = Color(0.62, 0.5, 0.26)
	panel.set_border_width_all(2)
	panel.set_corner_radius_all(10)
	panel.set_content_margin_all(10)
	th.set_stylebox("panel", "PanelContainer", panel)
	var btn := StyleBoxFlat.new()
	btn.bg_color = Color(0.33, 0.25, 0.14)
	btn.border_color = Color(0.7, 0.56, 0.3)
	btn.set_border_width_all(2)
	btn.set_corner_radius_all(8)
	btn.set_content_margin_all(6)
	var hover: StyleBoxFlat = btn.duplicate()
	hover.bg_color = Color(0.42, 0.32, 0.18)
	var pressed: StyleBoxFlat = btn.duplicate()
	pressed.bg_color = Color(0.22, 0.4, 0.2)
	th.set_stylebox("normal", "Button", btn)
	th.set_stylebox("hover", "Button", hover)
	th.set_stylebox("pressed", "Button", pressed)
	th.set_stylebox("hover_pressed", "Button", pressed)
	th.set_stylebox("disabled", "Button", btn)
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", Color(1, 0.95, 0.85))
	th.set_color("font_pressed_color", "Button", Color(1, 1, 0.8))
	th.set_color("font_color", "Label", Color(1, 0.96, 0.88))
	return th


func _button(text: String, cb: Callable, min_size: Vector2 = Vector2(128, 56), font_size: int = 18) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	b.pressed.connect(_click)
	b.pressed.connect(cb)
	return b


func _click() -> void:
	if sfx != null:
		sfx.play("click")


func _error(text: String) -> void:
	show_message(text)
	if sfx != null:
		sfx.play("error")


func _build_top_bar() -> void:
	var bar := PanelContainer.new()
	root.add_child(bar)
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 8
	bar.offset_right = -8
	bar.offset_top = 6
	bar.offset_bottom = 54
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 22)
	bar.add_child(hb)
	for r in GameData.RES_TYPES:
		var l := Label.new()
		l.add_theme_color_override("font_color", GameData.RES_COLORS[r])
		l.text = GameData.RES_NAMES[r]
		hb.add_child(l)
		res_labels[r] = l
	pop_label = Label.new()
	hb.add_child(pop_label)
	epoch_label = Label.new()
	epoch_label.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
	hb.add_child(epoch_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)
	pause_btn = _button("Pausa", func(): _set_paused(true), Vector2(100, 36), 18)
	hb.add_child(pause_btn)
	blocking.append(bar)
	game_ui.append(bar)


func _build_side_buttons() -> void:
	var vb := VBoxContainer.new()
	root.add_child(vb)
	vb.anchor_left = 1.0
	vb.anchor_right = 1.0
	vb.anchor_top = 0.5
	vb.anchor_bottom = 0.5
	vb.offset_left = -140
	vb.offset_right = -8
	vb.offset_top = -200
	vb.offset_bottom = 140
	vb.add_theme_constant_override("separation", 8)
	box_btn = _button("Área: No", func(): pass)
	box_btn.toggle_mode = true
	box_btn.toggled.connect(_on_box_toggled)
	vb.add_child(box_btn)
	vb.add_child(_button("Ociosos", func(): controller.select_idle_villager()))
	vb.add_child(_button("Ejército", func(): controller.select_army()))
	vb.add_child(_button("Centro", func(): controller.select_town_center()))
	vb.add_child(_button("Alerta", func(): controller.focus(world.last_alert_pos)))
	vb.add_child(_button("Deseleccionar", func(): controller.clear_selection(), Vector2(128, 56), 16))
	side_box = vb
	blocking.append(vb)
	game_ui.append(vb)


func _on_box_toggled(on: bool) -> void:
	controller.box_mode = on
	box_btn.text = "Área: Sí" if on else "Área: No"


func _build_selection_panel() -> void:
	sel_panel = PanelContainer.new()
	root.add_child(sel_panel)
	sel_panel.anchor_left = 0.5
	sel_panel.anchor_right = 0.5
	sel_panel.anchor_top = 1.0
	sel_panel.anchor_bottom = 1.0
	sel_panel.offset_left = -345
	sel_panel.offset_right = 345
	sel_panel.offset_top = -150
	sel_panel.offset_bottom = -8
	sel_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	sel_panel.add_child(vb)
	var title_row := HBoxContainer.new()
	vb.add_child(title_row)
	sel_title = Label.new()
	sel_title.add_theme_font_size_override("font_size", 22)
	sel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(sel_title)
	title_row.add_child(_button("X", func(): controller.clear_selection(), Vector2(52, 40), 22))
	sel_info = Label.new()
	sel_info.add_theme_font_size_override("font_size", 16)
	sel_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(sel_info)
	action_grid = GridContainer.new()
	action_grid.columns = 5
	action_grid.add_theme_constant_override("h_separation", 6)
	action_grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(action_grid)
	sel_panel.visible = false
	blocking.append(sel_panel)


func _build_minimap() -> void:
	minimap = Control.new()
	root.add_child(minimap)
	minimap.anchor_top = 1.0
	minimap.anchor_bottom = 1.0
	minimap.offset_left = 8
	minimap.offset_right = 208
	minimap.offset_top = -208
	minimap.offset_bottom = -8
	minimap.mouse_filter = Control.MOUSE_FILTER_STOP
	minimap.draw.connect(_draw_minimap)
	minimap.gui_input.connect(_on_minimap_input)
	blocking.append(minimap)
	game_ui.append(minimap)


func _build_messages() -> void:
	msg_label = Label.new()
	root.add_child(msg_label)
	msg_label.anchor_left = 0.5
	msg_label.anchor_right = 0.5
	msg_label.offset_left = -420
	msg_label.offset_right = 420
	msg_label.offset_top = 64
	msg_label.offset_bottom = 100
	msg_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	msg_label.add_theme_font_size_override("font_size", 24)
	msg_label.add_theme_color_override("font_color", Color(1, 0.92, 0.6))
	msg_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	msg_label.add_theme_constant_override("outline_size", 6)


func _build_place_hint() -> void:
	place_panel = PanelContainer.new()
	root.add_child(place_panel)
	place_panel.anchor_left = 0.5
	place_panel.anchor_right = 0.5
	place_panel.offset_left = -260
	place_panel.offset_right = 260
	place_panel.offset_top = 104
	place_panel.offset_bottom = 164
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	place_panel.add_child(hb)
	place_label = Label.new()
	place_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	place_label.add_theme_font_size_override("font_size", 18)
	hb.add_child(place_label)
	hb.add_child(_button("Cancelar", func(): controller.cancel_place(), Vector2(110, 44)))
	place_panel.visible = false
	blocking.append(place_panel)


func _centered_overlay() -> Array:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	dim.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	cc.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vb)
	return [dim, vb]


func _build_menu() -> void:
	var parts := _centered_overlay()
	menu_panel = parts[0]
	var vb: VBoxContainer = parts[1]
	var title := Label.new()
	title.text = "Raíces de Aldar"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	vb.add_child(title)
	var ver := Label.new()
	ver.text = "versión %s" % String(ProjectSettings.get_setting("application/config/version", "?"))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 16)
	ver.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	vb.add_child(ver)
	vb.add_theme_constant_override("separation", 8)
	# Pantalla de inicio: campaña o partida libre.
	var home := VBoxContainer.new()
	home.add_theme_constant_override("separation", 14)
	vb.add_child(home)
	home_box = home
	var story := Label.new()
	story.text = "La Crónica del Árbol Madre: 10 capítulos, una época cada uno."
	story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	story.add_theme_font_size_override("font_size", 17)
	home.add_child(story)
	var camp_row := CenterContainer.new()
	camp_row.add_child(_button("Campaña", func(): campaign_requested.emit(), Vector2(380, 76), 30))
	home.add_child(camp_row)
	var free_row := CenterContainer.new()
	free_row.add_child(_button("Partida libre", func(): _show_free_menu(true), Vector2(380, 66), 26))
	home.add_child(free_row)
	var mp_row := CenterContainer.new()
	mp_row.add_child(_button("Multijugador", func(): multiplayer_requested.emit(), Vector2(380, 66), 26))
	home.add_child(mp_row)
	home.add_child(_settings_row())
	# Partida libre (el menú de siempre)
	var fvb := VBoxContainer.new()
	fvb.add_theme_constant_override("separation", 8)
	vb.add_child(fvb)
	free_box = fvb
	var sub := Label.new()
	sub.text = "De la Edad de Piedra a la Inteligencia Artificial: destruye el Centro Urbano enemigo."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	fvb.add_child(sub)
	# Época inicial
	fvb.add_child(_menu_label("Época en la que quieres jugar:"))
	var era_grid := GridContainer.new()
	era_grid.columns = 5
	era_grid.add_theme_constant_override("h_separation", 10)
	era_grid.add_theme_constant_override("v_separation", 8)
	var era_center := CenterContainer.new()
	era_center.add_child(era_grid)
	fvb.add_child(era_center)
	var group := ButtonGroup.new()
	var era_names: Array = GameData.EPOCH_SHORT
	for e in era_names.size():
		var era: int = e
		var eb := _button(era_names[e], func(): selected_era = era, Vector2(150, 46), 19)
		eb.toggle_mode = true
		eb.button_group = group
		eb.button_pressed = e == 0
		era_grid.add_child(eb)
	lock_btn = _button("Avance de épocas: Libre", func(): _toggle_lock(), Vector2(380, 48), 18)
	var lock_row := HBoxContainer.new()
	lock_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lock_row.add_child(lock_btn)
	fvb.add_child(lock_row)
	# Rivales de la IA (oculto hasta que el mundo admita más de 2 equipos)
	var rv := VBoxContainer.new()
	rv.add_child(_menu_label("Rivales de la IA:"))
	var rvh := HBoxContainer.new()
	rvh.alignment = BoxContainer.ALIGNMENT_CENTER
	rvh.add_theme_constant_override("separation", 10)
	var rgroup := ButtonGroup.new()
	for n in [1, 2, 3]:
		var nn: int = n
		var rb := _button(str(n), func(): rivals = nn, Vector2(90, 44), 20)
		rb.toggle_mode = true
		rb.button_group = rgroup
		rb.button_pressed = n == 1
		rvh.add_child(rb)
	rv.add_child(rvh)
	rv.visible = false
	fvb.add_child(rv)
	rivals_row = rv
	# Dificultad: al tocarla empieza la partida
	fvb.add_child(_menu_label("Dificultad (toca para empezar):"))
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	fvb.add_child(hb)
	for d in 3:
		var diff: int = d
		hb.add_child(_button(GameData.DIFFICULTY_NAMES[d], func(): _on_start(diff), Vector2(170, 62), 24))
	fvb.add_child(_settings_row())
	var back_row := CenterContainer.new()
	back_row.add_child(_button("Volver", func(): _show_free_menu(false), Vector2(200, 44), 18))
	fvb.add_child(back_row)
	var help := Label.new()
	help.add_theme_font_size_override("font_size", 13)
	help.text = "Toca para seleccionar y toca el suelo, un recurso o un enemigo para dar órdenes · arrastra = cámara · pellizca = zoom\n" \
		+ "Doble toque = todas las unidades iguales · «Área» = seleccionar arrastrando · X o mantener pulsado = deseleccionar\n" \
		+ "Religiosos (Templo): curan a los tuyos y, si tocas un enemigo, lo convierten a tu bando"
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help.add_theme_color_override("font_color", Color(0.85, 0.85, 0.8))
	fvb.add_child(help)
	fvb.visible = false
	menu_panel.visible = false


## Alterna entre la pantalla de inicio (Campaña / Partida libre) y el menú de partida libre.
func _show_free_menu(free: bool) -> void:
	free_box.visible = free
	home_box.visible = not free


func set_rivals_available(on: bool) -> void:
	rivals_row.visible = on
	if not on:
		rivals = 1


func _menu_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
	return l


func _toggle_lock() -> void:
	lock_era = not lock_era
	lock_btn.text = "Avance de épocas: Solo esta época" if lock_era else "Avance de épocas: Libre"


func _build_end_panel() -> void:
	var parts := _centered_overlay()
	end_panel = parts[0]
	var vb: VBoxContainer = parts[1]
	end_title = Label.new()
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title.add_theme_font_size_override("font_size", 48)
	vb.add_child(end_title)
	end_stats = Label.new()
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(end_stats)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	hb.add_child(_button("Jugar otra vez", func(): _restart(), Vector2(220, 64), 22))
	end_panel.visible = false


func _build_pause_panel() -> void:
	var parts := _centered_overlay()
	pause_panel = parts[0]
	var vb: VBoxContainer = parts[1]
	var t := Label.new()
	t.text = "Pausa  (v%s)" % String(ProjectSettings.get_setting("application/config/version", "?"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 40)
	vb.add_child(t)
	vb.add_child(_button("Continuar", func(): _set_paused(false), Vector2(240, 60), 22))
	sound_btn = _button("Sonido: Sí", func(): _toggle_sound(), Vector2(240, 60), 22)
	vb.add_child(sound_btn)
	music_btn = _button("Música: Sí", func(): _toggle_music(), Vector2(240, 60), 22)
	vb.add_child(music_btn)
	vb.add_child(_settings_row())
	vb.add_child(_button("Reiniciar partida", func(): _restart(), Vector2(240, 60), 22))
	vb.add_child(_button("Salir del juego", func(): get_tree().quit(), Vector2(240, 60), 22))
	pause_panel.visible = false


# ---------------------------------------------------------------- Estados de pantalla

func show_menu() -> void:
	_show_free_menu(false)
	menu_panel.visible = true
	_set_game_ui_visible(false)


func on_game_started() -> void:
	menu_panel.visible = false
	_set_game_ui_visible(true)
	if pause_btn != null:
		pause_btn.visible = not (world != null and (world.net != null or world.replica))


## El equipo local ha sido eliminado pero la partida sigue: puede seguir mirando (con todo el mapa a la vista) o salir.
func show_eliminated() -> void:
	if elim_panel == null:
		var parts := _centered_overlay()
		elim_panel = parts[0]
		var vb: VBoxContainer = parts[1]
		var t := Label.new()
		t.text = "Tu equipo ha sido eliminado"
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_font_size_override("font_size", 40)
		t.add_theme_color_override("font_color", Color(1, 0.4, 0.35))
		vb.add_child(t)
		var sub := Label.new()
		sub.text = "Puedes seguir mirando la partida (solo ves lo que ya habías explorado)."
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vb.add_child(sub)
		var hb := HBoxContainer.new()
		hb.alignment = BoxContainer.ALIGNMENT_CENTER
		hb.add_theme_constant_override("separation", 14)
		vb.add_child(hb)
		hb.add_child(_button("Seguir mirando", func(): elim_panel.visible = false, Vector2(240, 64), 22))
		# El anfitrión lleva la simulación: si se va con otros jugadores en la sala, la partida termina para todos.
		var ends_all: bool = world != null and world.net != null and world.net.is_host and not world.remote_teams.is_empty()
		var exit_btn: Button = _button("Salir (la partida terminará para todos)" if ends_all else "Salir", func(): pass, Vector2(200, 64), 22)
		exit_btn.pressed.connect(func():
			if ends_all and not exit_btn.has_meta("confirm"):
				exit_btn.set_meta("confirm", true)
				exit_btn.text = "¿Seguro? Pulsa otra vez para salir"
			else:
				_restart())
		hb.add_child(exit_btn)
	elim_panel.visible = true
	if pause_panel != null:
		pause_panel.visible = false


func show_end(victory: bool) -> void:
	if elim_panel != null:
		elim_panel.visible = false
	end_title.text = "¡Victoria!" if victory else "Derrota"
	end_title.add_theme_color_override("font_color", Color(1, 0.85, 0.3) if victory else Color(1, 0.4, 0.35))
	var s: Dictionary = world.stats[world.local_team]
	var mins := int(world.elapsed / 60.0)
	var secs := int(world.elapsed) % 60
	end_stats.text = "Duración: %d:%02d\nUnidades creadas: %d · Perdidas: %d · Enemigos destruidos: %d\nRecursos recogidos: %d · Época alcanzada: %s" % [
		mins, secs, int(s["trained"]), int(s["lost"]), int(s["kills"]), int(s["gathered"]),
		GameData.epoch_name(world.epoch(world.local_team))]
	if world.team_count > 2 and world.winner_team >= 0:
		end_stats.text = "Ha ganado el equipo %s\n%s" % [GameData.team_color_name(world.winner_team), end_stats.text]
	end_panel.visible = true
	pause_panel.visible = false


func _on_start(diff: int) -> void:
	start_requested.emit(diff)


func _set_game_ui_visible(v: bool) -> void:
	for c in game_ui:
		c.visible = v and not (ui_suppressed and (c == side_box or c == minimap))
	if not v:
		sel_panel.visible = false
		place_panel.visible = false


func _set_paused(p: bool) -> void:
	if world != null and (world.net != null or world.replica):
		return   # en multijugador no hay pausa
	get_tree().paused = p
	pause_panel.visible = p
	_update_audio_buttons()


func _update_audio_buttons() -> void:
	if sfx == null:
		return
	sound_btn.text = "Sonido: Sí" if sfx.sound_on else "Sonido: No"
	music_btn.text = "Música: Sí" if sfx.music_on else "Música: No"


func _toggle_sound() -> void:
	if sfx != null:
		sfx.set_sound(not sfx.sound_on)
		_update_audio_buttons()


func _toggle_music() -> void:
	if sfx != null:
		sfx.set_music(not sfx.music_on)
		_update_audio_buttons()


func _restart() -> void:
	get_tree().paused = false
	# En campaña se repite el mismo capítulo con el mecanismo de recarga de `main.gd` (como «Reintentar»).
	var m := get_parent()
	if world != null and world.campaign_mode and m != null and m.get("chapter_idx") != null and int(m.get("chapter_idx")) >= 0 \
			and m.has_method("_reload_scene"):
		Engine.set_meta("start_chapter", int(m.get("chapter_idx")))
		m.call("_reload_scene")
		return
	get_tree().reload_current_scene()


# ---------------------------------------------------------------- Ajustes (calidad y vibración)

## Fila con los botones «Calidad» y «Vibración» (menú principal y de pausa).
func _settings_row() -> Control:
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 12)
	var q := _button("", func(): _cycle_quality(), Vector2(240, 52), 20)
	var f := _button("", func(): _toggle_fps(), Vector2(240, 52), 20)
	var v := _button("", func(): _toggle_vibration(), Vector2(240, 52), 20)
	hb.add_child(q)
	hb.add_child(f)
	hb.add_child(v)
	quality_btns.append(q)
	fps_btns.append(f)
	vibration_btns.append(v)
	_update_settings_buttons()
	return hb


func _update_settings_buttons() -> void:
	for b in quality_btns:
		b.text = "Calidad: %s" % GraphicsSettings.quality_name(GraphicsSettings.get_quality())
	for b in fps_btns:
		b.text = "FPS: 30 (ahorro)" if GraphicsSettings.get_fps() < 60 else "FPS: 60"
	for b in vibration_btns:
		b.text = "Vibración: %s" % ("Sí" if GraphicsSettings.is_vibration() else "No")


## La vista 3D se obtiene del controlador (que ya la recibe en `setup`); sin ella solo se guarda el ajuste.
func _view3d() -> Node:
	if controller != null and controller.get("view") != null and is_instance_valid(controller.get("view")):
		return controller.get("view")
	return null


func _cycle_quality() -> void:
	GraphicsSettings.set_quality((GraphicsSettings.get_quality() + 1) % 3, _view3d())
	_update_settings_buttons()


func _toggle_fps() -> void:
	GraphicsSettings.set_fps(30 if GraphicsSettings.get_fps() >= 60 else 60)
	_update_settings_buttons()


func _toggle_vibration() -> void:
	GraphicsSettings.set_vibration(not GraphicsSettings.is_vibration())
	_update_settings_buttons()
	if GraphicsSettings.is_vibration():
		GraphicsSettings.vibrate(40)


## Oculta (true) o restaura (false) los controles de partida que se solaparían con las diapositivas.
func set_ui_suppressed(on: bool) -> void:
	ui_suppressed = on
	if side_box != null:
		side_box.visible = (not on) and world != null and world.started and not menu_panel.visible
	if minimap != null:
		minimap.visible = (not on) and world != null and world.started and not menu_panel.visible
	if on:
		sel_panel.visible = false


func is_over_ui(p: Vector2) -> bool:
	if menu_panel.visible or end_panel.visible or pause_panel.visible or (elim_panel != null and elim_panel.visible):
		return true
	for c in blocking:
		if c.is_visible_in_tree() and c.get_global_rect().has_point(p):
			return true
	for c2 in extra_blocking:
		if is_instance_valid(c2) and c2.is_visible_in_tree() and c2.get_global_rect().has_point(p):
			return true
	return false


func show_place_hint(k: String) -> void:
	var d: Dictionary = GameData.BUILDINGS[k]
	place_label.text = "Toca el mapa para colocar: %s (%s)" % [d["name"], GameData.cost_text(d["cost"])]
	place_panel.visible = true


func hide_place_hint() -> void:
	place_panel.visible = false


func show_message(text: String) -> void:
	msg_label.text = text
	msg_label.modulate.a = 1.0
	msg_timer = 3.5


# ---------------------------------------------------------------- Actualización

func _process(delta: float) -> void:
	if world == null or not world.started:
		return
	for r in GameData.RES_TYPES:
		res_labels[r].text = "%s %d" % [GameData.RES_NAMES[r], int(world.res(world.local_team, r))]
	pop_label.text = "Población %d/%d" % [world.pop(world.local_team), world.pop_cap(world.local_team)]
	var ep: int = world.epoch(world.local_team)
	var et := GameData.epoch_name(ep)
	if world.is_advancing(world.local_team):
		et += "  (avanzando %d%%)" % int(world.advance_progress(world.local_team) * 100.0)
	epoch_label.text = et
	if msg_timer > 0.0:
		msg_timer -= delta
		msg_label.modulate.a = clampf(msg_timer, 0.0, 1.0)
	info_timer -= delta
	if info_timer <= 0.0:
		info_timer = 0.2
		_refresh_selection()
	minimap_timer -= delta
	if minimap_timer <= 0.0:
		minimap_timer = 0.2
		minimap.queue_redraw()


func _kind_of(s) -> String:
	if s is ResourceNode:
		return "res:" + String(s.res_type)
	return String(s.kind)


func _signature(sel: Array) -> String:
	var parts: Array = []
	if sel.size() == 1:
		parts.append(str(sel[0].get_instance_id()))
		if sel[0] is Building:
			parts.append(str(sel[0].complete))
			parts.append(str(mini(sel[0].queue.size(), 2)))
	var kinds := {}
	for s in sel:
		kinds[_kind_of(s)] = true
	var keys: Array = kinds.keys()
	keys.sort()
	parts.append_array(keys)
	parts.append(str(world.epoch(world.local_team)))
	parts.append(str(world.is_advancing(world.local_team)))
	return "|".join(PackedStringArray(parts))


func _refresh_selection() -> void:
	if world == null or not world.started:
		return
	var sel: Array = controller.selection
	sel_panel.visible = not sel.is_empty() and not menu_panel.visible and not ui_suppressed
	if sel.is_empty():
		sel_signature = ""
		return
	var sig := _signature(sel)
	if sig != sel_signature:
		sel_signature = sig
		_rebuild_actions()
	_update_info(sel)
	for pair in cost_buttons:
		var btn = pair[0]
		if is_instance_valid(btn):
			var ok: bool = world.can_afford(world.local_team, pair[1])
			btn.modulate = Color(1, 1, 1) if ok else Color(1, 0.55, 0.55, 0.8)


func _rebuild_actions() -> void:
	for c in action_grid.get_children():
		action_grid.remove_child(c)
		c.queue_free()
	cost_buttons.clear()
	var ep: int = world.epoch(world.local_team)
	var mine: Array = controller.my_units()
	var b = controller.selected_building()
	if controller.has_villagers():
		for k in build_options():
			var d: Dictionary = GameData.BUILDINGS[k]
			if int(d["epoch"]) > ep:
				continue
			var kk: String = k
			_add_action("%s\n%s" % [d["name"], GameData.cost_text(d["cost"])], func(): controller.begin_place(kk), d["cost"])
	if not mine.is_empty():
		_add_action("Detener", func(): controller.stop_selected())
	elif b != null and b.complete:
		var units: Array = b.trainable_units()
		if not units.is_empty():
			_add_action("Lote: ×%d\n(toca para cambiar)" % train_batch, func(): _next_batch())
		for k in units:
			var ud: Dictionary = GameData.UNITS[k]
			var uk: String = k
			var lbl: String = ud["name"] if train_batch == 1 else "%s ×%d" % [ud["name"], train_batch]
			_add_action("%s\n%s" % [lbl, GameData.cost_text(ud["cost"])], func(): _train(b, uk), ud["cost"])
		if b.kind == "centro" and world.can_advance(world.local_team):
			_add_action("Avanzar a\n%s" % GameData.epoch_name(ep + 1), func(): _advance(), world.advance_cost(world.local_team))
		if not b.queue.is_empty():
			_add_action("Cancelar\núltimo", func(): Commands.issue({"t": "cancel_last", "id": b.net_id}))
		if b.queue.size() > 1:
			_add_action("Cancelar\ntodo", func(): _cancel_all(b))


## Edificios que puede construir el aldeano: los de siempre y, en campaña, los especiales permitidos (el Arca).
func build_options() -> Array:
	var out: Array = GameData.BUILD_ORDER.duplicate()
	for k in world.buildable_extra:
		out.append(k)
	return out


func _add_action(text: String, cb: Callable, cost: Dictionary = {}) -> void:
	var btn := _button(text, cb, Vector2(126, 62), 16)
	action_grid.add_child(btn)
	if not cost.is_empty():
		cost_buttons.append([btn, cost])


## Encola un lote de `train_batch` unidades: tantas como quepan en la cola y se puedan pagar.
func _train(b, k: String) -> void:
	if not Entity.alive(b):
		return
	# El comando devuelve el motivo del fallo (en el invitado llega después, por mensaje del anfitrión).
	var err: String = Commands.issue({"t": "train", "id": b.net_id, "kind": k, "n": train_batch})
	if err != "":
		_error(err)


## Tamaños de lote: 1, 5, 10, 25 y 50 unidades por toque.
func _next_batch() -> void:
	var i := BATCHES.find(train_batch)
	train_batch = BATCHES[(i + 1) % BATCHES.size()]
	_rebuild_actions()


func _cancel_all(b) -> void:
	if not Entity.alive(b):
		return
	Commands.issue({"t": "cancel_all", "id": b.net_id})


func _advance() -> void:
	var err: String = Commands.issue({"t": "advance"})
	if err != "":
		_error(err)


func _update_info(sel: Array) -> void:
	if sel.size() > 1:
		var counts := {}
		for s in sel:
			var n: String = s.display_name()
			counts[n] = int(counts.get(n, 0)) + 1
		var parts: Array = []
		for n in counts:
			parts.append("%d %s" % [counts[n], n])
		sel_title.text = "%d unidades" % sel.size()
		sel_info.text = ", ".join(PackedStringArray(parts))
		return
	var s = sel[0]
	if s is ResourceNode:
		sel_title.text = s.display_name()
		sel_info.text = "Quedan %d de %s" % [int(s.amount), GameData.RES_NAMES[s.res_type]]
		return
	var enemy: bool = s.team != world.local_team and s.team != GameData.NEUTRAL
	var neutral: bool = s.team == GameData.NEUTRAL
	sel_title.text = s.display_name() + ("  (enemigo)" if enemy else ("  (neutral)" if neutral else ""))
	var lines: Array = []
	if s is Unit and s.is_religious():
		lines.append("Vida %d/%d · Cura %d por segundo · Convierte en %d s · Alcance %d" % [
			int(s.hp), int(s.max_hp), int(s.heal_rate), int(s.convert_time), int(s.attack_range)])
		if not enemy:
			if s.convert_fraction() > 0.0:
				lines.append("Convirtiendo: %d%%" % int(s.convert_fraction() * 100.0))
			else:
				lines.append("Toca una unidad enemiga para convertirla")
		lines.append(String(s.def.get("desc", "")))
	elif s is Unit:
		lines.append("Vida %d/%d · Ataque %d · Armadura %d · Alcance %d" % [
			int(s.hp), int(s.max_hp), int(s.atk), int(s.armor), int(s.attack_range)])
		if not enemy:
			var st: String = STATE_NAMES[s.state]
			if s.state == Unit.State.GATHER and s.gather_type != "":
				st = "Recogiendo %s" % String(GameData.RES_NAMES[s.gather_type]).to_lower()
			if s.carry > 0.0:
				st += " · lleva %d de %s" % [int(s.carry), String(GameData.RES_NAMES[s.carry_type]).to_lower()]
			lines.append(st)
		lines.append(String(s.def.get("desc", "")))
	elif s is Building:
		lines.append("Vida %d/%d" % [int(s.hp), int(s.max_hp)])
		if not s.complete:
			lines.append("En construcción: %d%%" % int(s.progress / s.build_time * 100.0))
		elif not enemy:
			if not s.queue.is_empty():
				var uname: String = GameData.UNITS[s.queue[0]]["name"]
				lines.append("Entrenando %s: %d%% (%d en cola)" % [uname, int(s.train_progress() * 100.0), s.queue.size()])
			if s.kind == "centro":
				if world.is_advancing(world.local_team):
					lines.append("Avanzando de época: %d%%" % int(world.advance_progress(world.local_team) * 100.0))
				elif world.can_advance(world.local_team):
					lines.append("Siguiente época (%s): %s" % [GameData.epoch_name(world.epoch(world.local_team) + 1),
						GameData.cost_text(world.advance_cost(world.local_team))])
			if s.def.get("trains", []).size() > 0:
				lines.append("Toca el suelo para fijar el punto de reunión")
		lines.append(String(s.def.get("desc", "")))
	sel_info.text = "\n".join(PackedStringArray(lines))


# ---------------------------------------------------------------- Minimapa

var _mm_water: ImageTexture
var _mm_water_for := PackedByteArray()


## Textura del río para el minimapa: agua profunda y vado en dos tonos (la tierra queda transparente).
func _make_water_tex() -> ImageTexture:
	var n := World.WATER_N
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var m: int = world.water[y * n + x]
			img.set_pixel(x, y, Color(0.1, 0.24, 0.5, 1.0) if m == 2 else (Color(0.36, 0.6, 0.72, 1.0) if m == 1 else Color(0, 0, 0, 0)))
	return ImageTexture.create_from_image(img)


func _draw_minimap() -> void:
	if world == null or not world.started or cam == null:
		return
	var sz := minimap.size
	var k: Vector2 = sz / World.MAP_SIZE
	minimap.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.2, 0.32, 0.16))
	if world.has_water():
		if _mm_water == null or _mm_water_for != world.water:
			_mm_water = _make_water_tex()
			_mm_water_for = world.water
		minimap.draw_texture_rect(_mm_water, Rect2(Vector2.ZERO, sz), false)
	for r in world.resources:
		var rp: Vector2 = r.position
		if r.is_fish:
			minimap.draw_rect(Rect2(rp * k - Vector2(1.5, 1.5), Vector2(3, 3)), Color(0.75, 0.95, 1.0, 0.9))
		else:
			minimap.draw_rect(Rect2(rp * k - Vector2(1, 1), Vector2(2, 2)), GameData.RES_COLORS[r.res_type])
	if world.fog != null:
		minimap.draw_texture_rect(world.fog.tex, Rect2(Vector2.ZERO, sz), false)
	for b in world.buildings:
		if not b.visible:
			continue
		var bp: Vector2 = b.position
		minimap.draw_rect(Rect2(bp * k - Vector2(3, 3), Vector2(6, 6)), GameData.team_color(b.team))
	for u in world.units:
		if not u.visible:
			continue
		var up: Vector2 = u.position
		var c: Color = GameData.team_color(u.team)
		if u.is_ship:
			# Barco: rombo con borde claro para distinguirlo de las tropas.
			var sp := up * k
			var dia := PackedVector2Array([sp + Vector2(0, -3.5), sp + Vector2(3.5, 0), sp + Vector2(0, 3.5), sp + Vector2(-3.5, 0)])
			minimap.draw_colored_polygon(dia, c.lightened(0.3))
			minimap.draw_polyline(PackedVector2Array([dia[0], dia[1], dia[2], dia[3], dia[0]]), Color(1, 1, 1, 0.85), 1.0)
		else:
			minimap.draw_rect(Rect2(up * k - Vector2(1.5, 1.5), Vector2(3, 3)), c.lightened(0.3))
	# Trapecio que ve la cámara 3D (se gira con ella).
	var poly := cam.visible_world_polygon()
	var pts := PackedVector2Array()
	for p in poly:
		pts.append(p * k)
	pts.append(pts[0])
	var frame := PackedVector2Array([Vector2.ZERO, Vector2(sz.x, 0), sz, Vector2(0, sz.y)])
	for line in Geometry2D.intersect_polyline_with_polygon(pts, frame):
		minimap.draw_polyline(line, Color(1, 1, 1, 0.9), 1.5)
	minimap.draw_rect(Rect2(Vector2.ZERO, sz), Color(0.62, 0.5, 0.26), false, 2.0)


func _on_minimap_input(ev) -> void:
	var go := false
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		go = true
	elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		go = true
	if go:
		var lp: Vector2 = ev.position
		controller.focus(lp / minimap.size * World.MAP_SIZE)
		minimap.queue_redraw()
