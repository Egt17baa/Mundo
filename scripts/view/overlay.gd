class_name Overlay
extends CanvasLayer
## Elementos 2D en espacio de pantalla encima de la escena 3D: barras de vida, recuadro de selección,
## banderín de reunión y líneas de movimiento de las unidades seleccionadas.

var world
var cam: RtsCamera
var controller
var _canvas: Control


func _init() -> void:
	layer = 1


func _ready() -> void:
	_canvas = Control.new()
	_canvas.name = "OverlayCanvas"
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_all)


func setup(w, c: RtsCamera, ctrl) -> void:
	world = w
	cam = c
	controller = ctrl


func _process(_delta: float) -> void:
	if world == null or not world.started or cam == null:
		return
	_canvas.queue_redraw()


func _draw_all() -> void:
	if world == null or not world.started or cam == null:
		return
	var vs := _canvas.get_viewport_rect().size
	var screen := Rect2(Vector2(-40, -40), vs + Vector2(80, 80))
	# Píxeles de pantalla por píxel lógico en el centro de la vista.
	var c0 := cam.focus
	var ppu := cam.world_to_screen(c0 + Vector2(16, 0)).distance_to(cam.world_to_screen(c0)) / 16.0
	# Unidades: barra fina y corta (en una refriega hay decenas; con la barra grande se tapaban entre sí y a las tropas).
	for u in world.units:
		if u.visible and (u.selected or u.hp < u.max_hp):
			_unit_bar(u, screen, ppu)
	for b in world.buildings:
		if b.visible and (b.selected or b.hp < b.max_hp):
			_bar(b, screen, ppu, clampf(b.radius * 1.7 * ppu, 34.0, 140.0))
	_draw_orders()
	_draw_box()


func _bar(e, screen: Rect2, _ppu: float, width: float) -> void:
	var s := cam.world_to_screen(e.position, EntityView3D.top_height(e) + 0.5)
	if not screen.has_point(s):
		return
	width = maxf(width, 34.0)
	var frac := clampf(e.hp / e.max_hp, 0.0, 1.0)
	var p := s - Vector2(width * 0.5, 0.0)
	# Marco oscuro con borde claro y relleno que pasa de verde a amarillo y rojo según la vida: se lee sobre cualquier fondo.
	_canvas.draw_rect(Rect2(p - Vector2(2, 2), Vector2(width + 4, 12)), Color(0, 0, 0, 0.9))
	_canvas.draw_rect(Rect2(p - Vector2(1, 1), Vector2(width + 2, 10)), Color(0.12, 0.12, 0.12, 1.0))
	var col := Color(0.3, 0.95, 0.3) if frac > 0.6 else (Color(1.0, 0.85, 0.2) if frac > 0.3 else Color(1.0, 0.28, 0.2))
	if e.team != world.local_team:
		col = Color(1.0, 0.35, 0.28) if frac > 0.3 else Color(1.0, 0.15, 0.15)
	_canvas.draw_rect(Rect2(p, Vector2(width * frac, 8)), col)
	_canvas.draw_rect(Rect2(p, Vector2(width * frac, 3)), col.lightened(0.35))


func _unit_bar(u, screen: Rect2, ppu: float) -> void:
	var s := cam.world_to_screen(u.position, EntityView3D.top_height(u) + 0.35)
	if not screen.has_point(s):
		return
	var width := clampf(u.radius * 1.8 * ppu, 16.0, 30.0)
	var h := 5.0 if u.selected else 4.0
	var frac := clampf(u.hp / u.max_hp, 0.0, 1.0)
	var p := s - Vector2(width * 0.5, 0.0)
	var col := Color(0.35, 0.95, 0.35) if frac > 0.6 else (Color(1.0, 0.85, 0.2) if frac > 0.3 else Color(1.0, 0.3, 0.2))
	if u.team != world.local_team:
		col = Color(1.0, 0.36, 0.3)
	_canvas.draw_rect(Rect2(p - Vector2(1, 1), Vector2(width + 2, h + 2)), Color(0, 0, 0, 0.75))
	_canvas.draw_rect(Rect2(p, Vector2(width * frac, h)), col)


func _draw_orders() -> void:
	if controller == null:
		return
	var b = controller.selected_building()
	if b != null and b.has_rally:
		var rp: Vector2 = b.rally
		var a := cam.world_to_screen(b.position)
		var r := cam.world_to_screen(rp)
		_canvas.draw_line(a, r, Color(1, 1, 1, 0.45), 2.0)
		_canvas.draw_line(r, r + Vector2(0, -24), Color(0.9, 0.9, 0.9), 2.0)
		_canvas.draw_colored_polygon(PackedVector2Array([r + Vector2(0, -24), r + Vector2(14, -19), r + Vector2(0, -14)]),
			GameData.TEAM_COLORS[world.local_team])
	for u in controller.my_units():
		if u.state == Unit.State.MOVE:
			_canvas.draw_line(cam.world_to_screen(u.position), cam.world_to_screen(u.move_target), Color(1, 1, 1, 0.2), 1.5)


func _draw_box() -> void:
	if controller == null or not controller.box_active:
		return
	var a: Vector2 = controller.box_from
	var b: Vector2 = controller.box_to
	if a.distance_to(b) < 6.0:
		return
	var r := Rect2(a, Vector2.ZERO).expand(b)
	_canvas.draw_rect(r, Color(0.4, 1, 0.4, 0.15))
	_canvas.draw_rect(r, Color(0.4, 1, 0.4, 0.9), false, 2.0)
