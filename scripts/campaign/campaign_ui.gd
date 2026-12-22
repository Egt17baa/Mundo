extends CanvasLayer
## Interfaz de la campaña (encima del HUD): lista de capítulos con candados, diapositivas de historia
## con máquina de escribir y cámara orbitando, panel de objetivos plegable, avisos, cuenta atrás grande
## y panel de fin de capítulo. Solo presentación: lee el estado del gestor de campaña.

signal chapter_selected(index: int)
signal menu_back
signal end_action(action: String)

const TYPE_CPS := 42.0
const OBJ_REFRESH := 0.25

var hud
var cam: RtsCamera
var controller
var sfx
var campaign

var root: Control
var menu_root: Control
var chapters_box: GridContainer
var slides_root: Control
var slide_title: Label
var slide_text: Label
var slide_hint: Label
var slide_btn: Button
var end_root: Control
var end_title: Label
var end_text: Label
var end_buttons: HBoxContainer
var obj_panel: PanelContainer
var obj_rows: VBoxContainer
var obj_toggle: Button
var obj_collapsed := false
var banner: Label
var warn_label: Label
var countdown_label: Label
var _obj_sig := ""
var _obj_refs: Array = []
var _obj_timer := 0.0
var _banner_t := 0.0
var _warn_t := 0.0
var _last_count := -1

# Diapositivas
var slides_active := false
var _slides: Array = []
var _slide_i := 0
var _typed := 0.0
var _typing := false
var _slides_cb: Callable
var _prev_cam := {}
var _controller_was_active := false
var _orbit_enabled := true
# Narración
const AUTO_WAIT := 1.2
var narrator: Narrator
var voice_btn: Button
var auto_btn: Button
var _slide_prefix := "cap0_intro"
var _chapter_no := 0
var _inter_n := 0
var _narr_done := false
var _auto_t := -1.0
var _cps := TYPE_CPS


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.name = "CampaignRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func setup(h, c: RtsCamera, ctrl, s) -> void:
	hud = h
	cam = c
	controller = ctrl
	sfx = s
	root.theme = hud._make_theme()
	narrator = Narrator.new()
	narrator.name = "Narrator"
	add_child(narrator)
	narrator.finished.connect(_on_narration_finished)
	_build_menu()
	_build_slides()
	_build_end()
	_build_objectives()
	_build_overlays()


func attach_campaign(cp) -> void:
	campaign = cp
	campaign.objective_completed.connect(_on_objective_completed)
	campaign.warning.connect(show_warning)
	_obj_sig = ""
	obj_panel.visible = true


# ---------------------------------------------------------------- Construcción

func _full_rect(c: Control) -> void:
	root.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _button(text: String, cb: Callable, min_size: Vector2, font_size: int = 20) -> Button:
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


func _build_menu() -> void:
	menu_root = ColorRect.new()
	(menu_root as ColorRect).color = Color(0, 0, 0, 0.7)
	menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_rect(menu_root)
	var cc := CenterContainer.new()
	menu_root.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	cc.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	var t := Label.new()
	t.text = "Campaña · La Crónica del Árbol Madre"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	vb.add_child(t)
	chapters_box = GridContainer.new()
	chapters_box.columns = 2
	chapters_box.add_theme_constant_override("h_separation", 12)
	chapters_box.add_theme_constant_override("v_separation", 10)
	vb.add_child(chapters_box)
	var back_row := CenterContainer.new()
	back_row.add_child(_button("Volver", func(): menu_back.emit(), Vector2(200, 46), 20))
	vb.add_child(back_row)
	menu_root.visible = false


## Muestra la lista de capítulos; los que aún no están desbloqueados aparecen con candado.
func show_campaign_menu(progress: Dictionary) -> void:
	for c in chapters_box.get_children():
		chapters_box.remove_child(c)
		c.queue_free()
	var unlocked := int(progress.get("unlocked", 0))
	var done: Array = progress.get("done", [])
	var cmp = load("res://scripts/campaign/campaign.gd")
	for i in cmp.chapter_count():
		var ch: Dictionary = cmp.get_chapter(i)
		var idx: int = i
		var locked: bool = i > unlocked
		var label := "%d · %s  —  %s" % [i + 1, String(ch["title"]), String(GameData.EPOCH_SHORT[int(ch["era"])])]
		if locked:
			label += "   [bloqueado]"
		elif done.has(i + 1):
			label += "   (completado)"
		var b := _button(label, func(): chapter_selected.emit(idx), Vector2(560, 60), 20)
		b.disabled = locked
		if locked:
			b.modulate = Color(0.6, 0.6, 0.6)
		chapters_box.add_child(b)
	menu_root.visible = true


func hide_campaign_menu() -> void:
	menu_root.visible = false


func _build_slides() -> void:
	slides_root = Control.new()
	slides_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_rect(slides_root)
	slides_root.gui_input.connect(_on_slides_input)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.22)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slides_root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slide_title = Label.new()
	slide_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slide_title.add_theme_font_size_override("font_size", 38)
	slide_title.add_theme_color_override("font_color", Color(1, 0.88, 0.5))
	slide_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	slide_title.add_theme_constant_override("outline_size", 8)
	slide_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slides_root.add_child(slide_title)
	slide_title.anchor_right = 1.0
	slide_title.offset_top = 74
	slide_title.offset_bottom = 130
	var panel := PanelContainer.new()
	slides_root.add_child(panel)
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 56
	panel.offset_right = -56
	panel.offset_top = -270
	panel.offset_bottom = -28
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Fondo semitransparente con degradado vertical (oscuro abajo) y filo dorado.
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([Color(0.1, 0.09, 0.07, 0.72), Color(0.03, 0.025, 0.02, 0.93)])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0.5, 0.0)
	gtex.fill_to = Vector2(0.5, 1.0)
	gtex.width = 4
	gtex.height = 128
	var sb := StyleBoxTexture.new()
	sb.texture = gtex
	sb.content_margin_left = 30
	sb.content_margin_right = 30
	sb.content_margin_top = 18
	sb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", sb)
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fsb := StyleBoxFlat.new()
	fsb.bg_color = Color(0, 0, 0, 0)
	fsb.border_color = Color(0.78, 0.62, 0.3, 0.85)
	fsb.set_border_width_all(2)
	frame.add_theme_stylebox_override("panel", fsb)
	slides_root.add_child(frame)
	frame.anchor_left = 0.0
	frame.anchor_right = 1.0
	frame.anchor_top = 1.0
	frame.anchor_bottom = 1.0
	frame.offset_left = 56
	frame.offset_right = -56
	frame.offset_top = -270
	frame.offset_bottom = -28
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	panel.add_child(vb)
	var who := Label.new()
	who.text = "ILEN  ·  la Cronista"
	who.add_theme_font_size_override("font_size", 18)
	who.add_theme_color_override("font_color", Color(0.96, 0.8, 0.45))
	vb.add_child(who)
	var sep := ColorRect.new()
	sep.color = Color(0.78, 0.62, 0.3, 0.45)
	sep.custom_minimum_size = Vector2(0, 1)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(sep)
	slide_text = Label.new()
	slide_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	slide_text.custom_minimum_size = Vector2(0, 112)
	slide_text.add_theme_font_size_override("font_size", 26)
	slide_text.add_theme_color_override("font_color", Color(0.97, 0.94, 0.86))
	slide_text.add_theme_constant_override("line_spacing", 6)
	slide_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_child(slide_text)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	slide_hint = Label.new()
	slide_hint.add_theme_font_size_override("font_size", 14)
	slide_hint.add_theme_color_override("font_color", Color(0.7, 0.68, 0.6))
	slide_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slide_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(slide_hint)
	voice_btn = _small_button("", func(): _toggle_voice())
	hb.add_child(voice_btn)
	auto_btn = _small_button("", func(): _toggle_auto())
	hb.add_child(auto_btn)
	_refresh_narr_buttons()
	slide_btn = _button("Continuar", func(): _advance(), Vector2(170, 48), 22)
	hb.add_child(slide_btn)
	slides_root.visible = false


func _small_button(text: String, cb: Callable) -> Button:
	var b := _button(text, cb, Vector2(104, 30), 14)
	b.modulate = Color(1, 1, 1, 0.65)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return b


func _refresh_narr_buttons() -> void:
	voice_btn.text = "Voz: %s" % ("Sí" if narrator.voice_on else "No")
	auto_btn.text = "Auto: %s" % ("Sí" if narrator.auto_on else "No")


func _toggle_voice() -> void:
	narrator.voice_on = not narrator.voice_on
	narrator.save_prefs()
	_refresh_narr_buttons()
	if slides_active and not _narr_done:
		_narrate_current()


func _toggle_auto() -> void:
	narrator.auto_on = not narrator.auto_on
	narrator.save_prefs()
	_refresh_narr_buttons()
	_auto_t = -1.0


func _on_narration_finished(_id: String) -> void:
	_narr_done = true


func _build_end() -> void:
	end_root = ColorRect.new()
	(end_root as ColorRect).color = Color(0, 0, 0, 0.62)
	end_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_full_rect(end_root)
	var cc := CenterContainer.new()
	end_root.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	cc.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.custom_minimum_size = Vector2(520, 0)
	panel.add_child(vb)
	end_title = Label.new()
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title.add_theme_font_size_override("font_size", 44)
	vb.add_child(end_title)
	end_text = Label.new()
	end_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_text.add_theme_font_size_override("font_size", 20)
	vb.add_child(end_text)
	end_buttons = HBoxContainer.new()
	end_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	end_buttons.add_theme_constant_override("separation", 14)
	vb.add_child(end_buttons)
	end_root.visible = false


## Panel de fin de capítulo con botones [[texto, acción], ...].
func show_end(victory: bool, title: String, text: String, buttons: Array) -> void:
	end_title.text = title
	end_title.add_theme_color_override("font_color", Color(1, 0.85, 0.3) if victory else Color(1, 0.4, 0.35))
	end_text.text = text
	for c in end_buttons.get_children():
		end_buttons.remove_child(c)
		c.queue_free()
	for bt in buttons:
		var act: String = bt[1]
		end_buttons.add_child(_button(String(bt[0]), func(): _end_pressed(act), Vector2(220, 58), 22))
	end_root.visible = true


func _end_pressed(action: String) -> void:
	end_root.visible = false
	end_action.emit(action)


func hide_end() -> void:
	end_root.visible = false


func _build_objectives() -> void:
	obj_panel = PanelContainer.new()
	root.add_child(obj_panel)
	obj_panel.position = Vector2(8, 60)
	obj_panel.custom_minimum_size = Vector2(330, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	obj_panel.add_child(vb)
	var head := HBoxContainer.new()
	vb.add_child(head)
	var t := Label.new()
	t.text = "Objetivos"
	t.add_theme_font_size_override("font_size", 20)
	t.add_theme_color_override("font_color", Color(1, 0.88, 0.5))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	obj_toggle = _button("−", func(): _toggle_objectives(), Vector2(40, 30), 20)
	head.add_child(obj_toggle)
	obj_rows = VBoxContainer.new()
	obj_rows.add_theme_constant_override("separation", 4)
	vb.add_child(obj_rows)
	obj_panel.visible = false
	hud.extra_blocking.append(obj_panel)


func _toggle_objectives() -> void:
	obj_collapsed = not obj_collapsed
	obj_rows.visible = not obj_collapsed
	obj_toggle.text = "+" if obj_collapsed else "−"
	obj_panel.reset_size()


func _build_overlays() -> void:
	banner = Label.new()
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(banner)
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.offset_left = -480
	banner.offset_right = 480
	banner.offset_top = 112
	banner.offset_bottom = 170
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.add_theme_font_size_override("font_size", 30)
	banner.add_theme_color_override("font_color", Color(1, 0.8, 0.5))
	banner.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	banner.add_theme_constant_override("outline_size", 8)
	banner.modulate.a = 0.0
	warn_label = Label.new()
	warn_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(warn_label)
	warn_label.anchor_left = 0.5
	warn_label.anchor_right = 0.5
	warn_label.offset_left = -300
	warn_label.offset_right = 300
	warn_label.offset_top = 180
	warn_label.offset_bottom = 230
	warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warn_label.add_theme_font_size_override("font_size", 34)
	warn_label.add_theme_color_override("font_color", Color(1, 0.35, 0.3))
	warn_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	warn_label.add_theme_constant_override("outline_size", 8)
	warn_label.modulate.a = 0.0
	countdown_label = Label.new()
	countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(countdown_label)
	countdown_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	countdown_label.offset_left = -200
	countdown_label.offset_right = 200
	countdown_label.offset_top = -150
	countdown_label.offset_bottom = 150
	countdown_label.pivot_offset = Vector2(200, 150)
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	countdown_label.add_theme_font_size_override("font_size", 190)
	countdown_label.add_theme_color_override("font_color", Color(1, 0.55, 0.3))
	countdown_label.add_theme_color_override("font_outline_color", Color(0.1, 0, 0))
	countdown_label.add_theme_constant_override("outline_size", 18)
	countdown_label.visible = false


# ---------------------------------------------------------------- Avisos

func show_banner(text: String, seconds: float = 5.0) -> void:
	if text == "":
		return
	banner.text = text
	_banner_t = seconds
	banner.modulate.a = 1.0


func show_warning(text: String) -> void:
	warn_label.text = text
	_warn_t = 2.5
	warn_label.modulate.a = 1.0
	if sfx != null:
		sfx.play("error")


func _on_objective_completed(text: String) -> void:
	if sfx != null:
		sfx.play("complete")
	if hud != null:
		hud.show_message("Objetivo cumplido: " + text)


# ---------------------------------------------------------------- Diapositivas

## Muestra diapositivas modales con máquina de escribir. `focus` es el punto que la cámara 3D orbita.
## Al terminar llama a `cb`. La partida debe estar pausada por quien llama.
func show_slides(slides: Array, header: String, focus: Vector2, cb: Callable) -> void:
	if slides.is_empty():
		cb.call()
		return
	_slides = slides
	_slide_i = 0
	_slides_cb = cb
	slides_active = true
	slide_title.text = header
	_set_slide_prefix(header)
	_prev_cam = {"focus": cam.focus, "zoom": cam.zoom, "yaw": cam.yaw}
	cam.focus = focus
	cam.zoom = 0.8
	_controller_was_active = controller.active
	controller.active = false
	hud.input_locked = true
	_set_chrome_hidden(true)
	slides_root.visible = true
	_show_slide()


## Deduce el prefijo de los ids de voz a partir del encabezado que pasa main.gd.
func _set_slide_prefix(header: String) -> void:
	if header.begins_with("Capítulo "):
		var parts := header.split(" ")
		if parts.size() > 1:
			_chapter_no = int(parts[1])
		if header.contains("completado"):
			_slide_prefix = "cap%d_outro" % _chapter_no
		else:
			_inter_n = 0
			_slide_prefix = "cap%d_intro" % _chapter_no
	elif header == "":
		_slide_prefix = "cap%d_inter%d" % [_chapter_no, _inter_n]
		_inter_n += 1
	else:
		_slide_prefix = "cap%d_x" % _chapter_no


func _narrate_current() -> void:
	var s: Dictionary = _slides[_slide_i]
	_narr_done = false
	_auto_t = -1.0
	narrator.speak("%s_%d" % [_slide_prefix, _slide_i], String(s.get("text", "")))


## Oculta (y luego restaura) lo que se solaparía con el panel de diapositivas: botones laterales, minimapa,
## selección, objetivos y avisos.
var _chrome_prev := {}

func _set_chrome_hidden(on: bool) -> void:
	hud.set_ui_suppressed(on)
	var items: Array = [obj_panel, banner, warn_label, countdown_label]
	for c in items:
		if c == null:
			continue
		if on:
			_chrome_prev[c] = c.visible
			c.visible = false
		elif _chrome_prev.has(c):
			c.visible = bool(_chrome_prev[c])
	if not on:
		_chrome_prev.clear()


func _show_slide() -> void:
	var s: Dictionary = _slides[_slide_i]
	slide_text.text = String(s.get("text", ""))
	slide_text.visible_characters = 0
	_typed = 0.0
	_typing = true
	_cps = clampf(float(slide_text.text.length()) / maxf(Narrator.estimate(slide_text.text) - 0.6, 1.0), 12.0, TYPE_CPS * 1.5)
	_narrate_current()
	slide_hint.text = "Toca o pulsa Intro para continuar  ·  %d/%d" % [_slide_i + 1, _slides.size()]
	slide_btn.text = "Continuar" if _slide_i < _slides.size() - 1 else "Seguir"


func _advance() -> void:
	if not slides_active:
		return
	if _typing:
		slide_text.visible_characters = -1
		_typing = false
		return
	narrator.stop()
	_slide_i += 1
	if _slide_i >= _slides.size():
		_close_slides()
	else:
		_show_slide()


func _close_slides() -> void:
	narrator.stop()
	slides_active = false
	slides_root.visible = false
	_set_chrome_hidden(false)
	hud.input_locked = false
	controller.active = _controller_was_active
	if not _prev_cam.is_empty():
		cam.focus = _prev_cam["focus"]
		cam.zoom = _prev_cam["zoom"]
		cam.yaw = 0.0
	var cb := _slides_cb
	_slides_cb = Callable()
	if cb.is_valid():
		cb.call()


## Pruebas: cierra todas las diapositivas sin esperar al jugador.
func force_close_slides() -> void:
	if not slides_active:
		return
	_typing = false
	_slide_i = _slides.size()
	_close_slides()


func _on_slides_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_advance()
	elif ev is InputEventScreenTouch and ev.pressed:
		_advance()


func _input(ev: InputEvent) -> void:
	if slides_active and ev is InputEventKey and ev.pressed and not ev.is_echo():
		if ev.keycode == KEY_ENTER or ev.keycode == KEY_KP_ENTER or ev.keycode == KEY_SPACE:
			_advance()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- Actualización

func _process(delta: float) -> void:
	if slides_active:
		obj_panel.visible = false
		countdown_label.visible = false
		if _typing:
			_typed += delta * _cps
			var total := slide_text.text.length()
			slide_text.visible_characters = int(_typed)
			if int(_typed) >= total:
				slide_text.visible_characters = -1
				_typing = false
		if not _typing and narrator.auto_on and _narr_done:
			if _auto_t < 0.0:
				_auto_t = AUTO_WAIT
			else:
				_auto_t -= delta
				if _auto_t <= 0.0:
					_auto_t = -1.0
					_advance()
		if _orbit_enabled and cam != null and is_instance_valid(cam):
			cam.yaw = wrapf(cam.yaw + 0.075 * delta, -PI, PI)
	if _banner_t > 0.0:
		_banner_t -= delta
		banner.modulate.a = clampf(_banner_t, 0.0, 1.0)
	if _warn_t > 0.0:
		_warn_t -= delta
		warn_label.modulate.a = clampf(_warn_t, 0.0, 1.0)
	if campaign == null:
		return
	_obj_timer -= delta
	if _obj_timer <= 0.0:
		_obj_timer = OBJ_REFRESH
		_refresh_objectives()
	_update_countdown()


func _refresh_objectives() -> void:
	var sig_parts: Array = []
	for o in campaign.objs:
		if campaign.is_visible_objective(o):
			sig_parts.append("%s%d" % ["1" if o["done"] else "0", int(o["phase"])])
	var sig := ",".join(PackedStringArray(sig_parts)) + "|" + str(campaign.phase)
	if sig != _obj_sig:
		_obj_sig = sig
		_rebuild_objective_rows()
	for ref in _obj_refs:
		var o: Dictionary = ref["o"]
		var txt := String(o["text"])
		var info := String(o["info"])
		if info != "" and not o["done"]:
			txt += "  (%s)" % info
		ref["label"].text = txt
		var bar: ProgressBar = ref["bar"]
		if bar != null:
			bar.value = float(o["p"]) * 100.0
		ref["label"].add_theme_color_override("font_color", Color(0.6, 0.95, 0.6) if o["done"] else Color(1, 0.96, 0.88))


func _rebuild_objective_rows() -> void:
	for c in obj_rows.get_children():
		obj_rows.remove_child(c)
		c.queue_free()
	_obj_refs.clear()
	for o in campaign.objs:
		if not campaign.is_visible_objective(o):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		obj_rows.add_child(row)
		var cb := CheckBox.new()
		cb.disabled = true
		cb.button_pressed = bool(o["done"])
		cb.focus_mode = Control.FOCUS_NONE
		cb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN   # que no se estire con textos de varias líneas
		row.add_child(cb)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(col)
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(270, 0)
		lbl.add_theme_font_size_override("font_size", 16)
		col.add_child(lbl)
		var bar: ProgressBar = null
		var typ := String(o["type"])
		if typ == "capture" or typ == "build_wonder_countdown":
			bar = ProgressBar.new()
			bar.custom_minimum_size = Vector2(250, 14)
			bar.max_value = 100.0
			bar.show_percentage = false
			col.add_child(bar)
		_obj_refs.append({"o": o, "label": lbl, "bar": bar})
	obj_panel.reset_size()
	obj_panel.reset_size.call_deferred()   # el alto de los textos partidos solo se conoce tras colocarlos


func _update_countdown() -> void:
	if not campaign.big_countdown_on or campaign.ended:
		countdown_label.visible = false
		return
	var rem: float = campaign.countdown_remaining()
	if rem <= 0.0 or rem > 10.0:
		countdown_label.visible = false
		return
	var n := int(ceil(rem))
	countdown_label.visible = true
	if n != _last_count:
		_last_count = n
		countdown_label.text = str(n)
		countdown_label.scale = Vector2(1.5, 1.5)
		create_tween().tween_property(countdown_label, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if sfx != null:
			sfx.play("alert")
