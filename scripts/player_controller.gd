class_name PlayerController
extends Node
## Controles del jugador.
## Móvil: tocar = seleccionar/ordenar, arrastrar = mover cámara, pellizcar = zoom,
##        modo "Área" para seleccionar arrastrando, doble toque = todas las unidades iguales en pantalla.
## PC: clic izq. = seleccionar (arrastrar = recuadro), clic der. = ordenar, rueda = zoom,
##     WASD/flechas o botón central = mover cámara, Esc = cancelar.

signal selection_changed

const ZOOM_MIN := 0.35
const ZOOM_MAX := 2.2
const TAP_SLOP := 14.0
const DOUBLE_TAP_MS := 350
const LONG_PRESS_MS := 550

var world
var cam: Camera2D
var hud
var active := false
var selection: Array = []
var place_kind := ""
var box_mode := false
var overlay: Node2D

var touches := {}
var touch_start := Vector2.ZERO
var touch_moved := false
var touch_start_ms := 0
var long_press_done := false
var multi_touch := false
var pinch_dist := 1.0
var pinch_zoom := 1.0
var box_active := false
var box_from := Vector2.ZERO
var box_to := Vector2.ZERO
var last_tap_ms := 0
var last_tap_kind := ""
var mouse_left := false
var mouse_mid := false
var using_mouse := false
var hover_world := Vector2.ZERO


func setup(w, c: Camera2D, h) -> void:
	world = w
	cam = c
	hud = h
	overlay = Node2D.new()
	overlay.name = "PlayerOverlay"
	overlay.z_index = 50
	world.add_child(overlay)
	overlay.draw.connect(_draw_world_overlay)


func screen_to_world(p: Vector2) -> Vector2:
	var vs := get_viewport().get_visible_rect().size
	return cam.position + (p - vs * 0.5) / cam.zoom.x


func _process(delta: float) -> void:
	if not active:
		return
	_clean_selection()
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		pan.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		pan.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		pan.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		pan.y += 1
	if pan != Vector2.ZERO:
		cam.position += pan.normalized() * 700.0 * delta / cam.zoom.x
		_clamp_cam()
	_check_long_press()
	if mouse_left and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		mouse_left = false
		box_active = false
	overlay.queue_redraw()


## Mantener pulsado sobre el mapa (sin mover el dedo) quita la selección.
func _check_long_press() -> void:
	if touches.size() != 1 or touch_moved or multi_touch or long_press_done:
		return
	if Time.get_ticks_msec() - touch_start_ms < LONG_PRESS_MS:
		return
	long_press_done = true
	box_active = false
	if place_kind != "":
		cancel_place()
	if not selection.is_empty():
		clear_selection()
		Input.vibrate_handheld(40)
		world.sound("click")


func _clean_selection() -> void:
	var changed := false
	var keep: Array = []
	for s in selection:
		if is_instance_valid(s) and not s.dead and s.visible:
			keep.append(s)
		else:
			changed = true
	if changed:
		selection = keep
		selection_changed.emit()


# ---------------------------------------------------------------- Selección

func select(arr: Array) -> void:
	for s in selection:
		if is_instance_valid(s):
			s.set_selected(false)
	selection = []
	for s in arr:
		if is_instance_valid(s) and not s.dead:
			selection.append(s)
			s.set_selected(true)
	if not selection.is_empty():
		world.sound("select")
	selection_changed.emit()


func clear_selection() -> void:
	select([])


func my_units() -> Array:
	var out: Array = []
	for s in selection:
		if s is Unit and s.team == GameData.PLAYER and not s.dead:
			out.append(s)
	return out


func has_villagers() -> bool:
	for u in my_units():
		if u.is_villager():
			return true
	return false


func selected_building():
	if selection.size() == 1 and selection[0] is Building and selection[0].team == GameData.PLAYER:
		return selection[0]
	return null


func select_idle_villager() -> void:
	var idle: Array = []
	for u in world.team_units(GameData.PLAYER):
		if u.is_villager() and u.is_idle():
			idle.append(u)
	if idle.is_empty():
		world.notify("No hay aldeanos ociosos")
		return
	var idx := 0
	if selection.size() == 1 and selection[0] in idle:
		idx = (idle.find(selection[0]) + 1) % idle.size()
	select([idle[idx]])
	focus(idle[idx].position)


func select_army() -> void:
	var army: Array = []
	for u in world.team_units(GameData.PLAYER):
		if not u.is_villager():
			army.append(u)
	if army.is_empty():
		world.notify("No tienes ejército")
		return
	select(army)


func select_town_center() -> void:
	var tc = world.get_tc(GameData.PLAYER)
	if tc != null:
		select([tc])
		focus(tc.position)


func focus(p: Vector2) -> void:
	cam.position = p
	_clamp_cam()


func stop_selected() -> void:
	for u in my_units():
		u.stop()


func _select_same_kind_on_screen(k: String) -> void:
	var vs := get_viewport().get_visible_rect().size
	var rect := Rect2(screen_to_world(Vector2.ZERO), vs / cam.zoom.x)
	var out: Array = []
	for u in world.units_in_rect(rect, GameData.PLAYER):
		if u.kind == k:
			out.append(u)
	select(out)


func _box_select(a: Vector2, b: Vector2, additive: bool) -> void:
	var wa := screen_to_world(a)
	var wb := screen_to_world(b)
	var rect := Rect2(wa, Vector2.ZERO).expand(wb)
	var found: Array = world.units_in_rect(rect, GameData.PLAYER)
	if additive:
		for s in selection:
			if not found.has(s):
				found.append(s)
	if not found.is_empty():
		select(found)


# ---------------------------------------------------------------- Construcción

func begin_place(k: String) -> void:
	place_kind = k
	hud.show_place_hint(k)


func cancel_place() -> void:
	place_kind = ""
	hud.hide_place_hint()


func _try_place(wp: Vector2) -> void:
	var reason: String = world.check_place(GameData.PLAYER, place_kind, wp)
	if reason != "":
		world.notify(reason)
		world.sound("error")
		world.spawn_marker(wp, Color(1, 0.2, 0.2), 30.0)
		return
	var b = world.place_building(GameData.PLAYER, place_kind, wp)
	var builders: Array = []
	for u in my_units():
		if u.is_villager():
			builders.append(u)
	if builders.is_empty():
		var best = null
		var bd := INF
		for u in world.team_units(GameData.PLAYER):
			if u.is_villager():
				var d: float = u.position.distance_to(wp)
				if d < bd:
					bd = d
					best = u
		if best != null:
			builders.append(best)
	for u in builders:
		u.order_build(b)
	world.spawn_marker(wp, Color(1, 0.85, 0.3), 30.0)
	if not Input.is_key_pressed(KEY_SHIFT):
		cancel_place()


# ---------------------------------------------------------------- Órdenes

func _command(e, wp: Vector2) -> void:
	var us := my_units()
	if us.is_empty():
		var b = selected_building()
		if b != null and b.complete and not b.def.get("trains", []).is_empty():
			b.rally = wp
			b.has_rally = true
			world.spawn_marker(wp, Color(0.4, 0.8, 1.0))
			world.sound("ack")
		return
	world.sound("ack")
	if e is Entity and e.team != GameData.PLAYER:
		for u in us:
			u.order_attack(e)
		world.spawn_marker(e.position, Color(1, 0.25, 0.2), e.radius + 8.0)
	elif e is ResourceNode and (not e.is_farm or e.team == GameData.PLAYER):
		for u in us:
			if u.is_villager():
				u.order_gather(e)
			else:
				u.order_move(wp)
		world.spawn_marker(e.position, Color(1, 0.9, 0.3), e.radius + 6.0)
	elif e is Building and e.team == GameData.PLAYER and not e.complete:
		var n := 0
		for u in us:
			if u.is_villager():
				u.order_build(e)
			else:
				u.order_move(wp + _formation_offset(n, us.size()))
			n += 1
		world.spawn_marker(e.position, Color(1, 0.85, 0.3), e.radius + 6.0)
	else:
		var i := 0
		for u in us:
			u.order_move(wp + _formation_offset(i, us.size()))
			i += 1
		world.spawn_marker(wp, Color(0.4, 1, 0.4))


func _formation_offset(i: int, n: int) -> Vector2:
	if n <= 1:
		return Vector2.ZERO
	var cols := int(ceil(sqrt(float(n))))
	var rows := int(ceil(float(n) / float(cols)))
	var cx := i % cols
	var cy := floori(float(i) / float(cols))
	return Vector2(float(cx) - float(cols - 1) * 0.5, float(cy) - float(rows - 1) * 0.5) * 26.0


## Toque en pantalla táctil: selecciona lo propio y ordena sobre lo demás.
func _tap(screen_pos: Vector2) -> void:
	var wp := screen_to_world(screen_pos)
	if place_kind != "":
		_try_place(wp)
		return
	var e = world.pick(wp, 26.0 / cam.zoom.x)
	if e is Entity and e.team == GameData.PLAYER:
		if e is Building and not e.complete and has_villagers():
			_command(e, wp)
			return
		var now := Time.get_ticks_msec()
		if e is Unit and now - last_tap_ms < DOUBLE_TAP_MS and last_tap_kind == e.kind:
			_select_same_kind_on_screen(e.kind)
		elif selection.size() == 1 and selection[0] == e:
			# Tocar otra vez lo seleccionado lo deselecciona
			clear_selection()
			now = 0
		else:
			select([e])
		last_tap_ms = now
		last_tap_kind = e.kind
		return
	if not my_units().is_empty() or selected_building() != null:
		_command(e, wp)
		return
	if e != null:
		select([e])
	else:
		clear_selection()


## Clic izquierdo con ratón: solo selecciona.
func _left_click(wp: Vector2, additive: bool) -> void:
	var e = world.pick(wp, 8.0 / cam.zoom.x)
	if e == null:
		if not additive:
			clear_selection()
		return
	if e is Unit and e.team == GameData.PLAYER:
		var now := Time.get_ticks_msec()
		if now - last_tap_ms < DOUBLE_TAP_MS and last_tap_kind == e.kind:
			_select_same_kind_on_screen(e.kind)
			return
		last_tap_ms = now
		last_tap_kind = e.kind
		if additive:
			var arr := selection.duplicate()
			if e in arr:
				arr.erase(e)
			else:
				arr.append(e)
			select(arr)
			return
	select([e])


# ---------------------------------------------------------------- Entrada

func _unhandled_input(event) -> void:
	if not active:
		return
	if event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMouseButton:
		if event.device == -1:
			return
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		if event.device == -1:
			return
		_on_mouse_motion(event)
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		_on_key(event)


func _on_touch(e: InputEventScreenTouch) -> void:
	using_mouse = false
	if e.pressed:
		if touches.is_empty() and hud.is_over_ui(e.position):
			return
		touches[e.index] = e.position
		if touches.size() == 1:
			touch_start = e.position
			touch_start_ms = Time.get_ticks_msec()
			long_press_done = false
			touch_moved = false
			multi_touch = false
			if box_mode:
				box_active = true
				box_from = e.position
				box_to = e.position
		elif touches.size() == 2:
			multi_touch = true
			box_active = false
			var pts: Array = touches.values()
			var a: Vector2 = pts[0]
			var b: Vector2 = pts[1]
			pinch_dist = maxf(1.0, a.distance_to(b))
			pinch_zoom = cam.zoom.x
	else:
		if not touches.has(e.index):
			return
		touches.erase(e.index)
		if touches.is_empty():
			if long_press_done:
				pass
			elif box_active:
				box_active = false
				if touch_moved:
					_box_select(box_from, box_to, false)
				else:
					_tap(e.position)
			elif not touch_moved and not multi_touch:
				_tap(e.position)
		elif touches.size() == 1:
			pinch_zoom = cam.zoom.x
	hud.queue_overlay_redraw()


func _on_drag(e: InputEventScreenDrag) -> void:
	if not touches.has(e.index):
		return
	touches[e.index] = e.position
	if e.position.distance_to(touch_start) > TAP_SLOP:
		touch_moved = true
	if touches.size() == 1 and not multi_touch:
		if box_active:
			box_to = e.position
			hud.queue_overlay_redraw()
		elif touch_moved:
			_pan(e.relative)
	elif touches.size() >= 2:
		var pts: Array = touches.values()
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[1]
		var d := a.distance_to(b)
		_set_zoom(pinch_zoom * d / pinch_dist, (a + b) * 0.5)
		_pan(e.relative * 0.5)


func _on_mouse_button(e: InputEventMouseButton) -> void:
	using_mouse = true
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed:
				_set_zoom(cam.zoom.x * 1.12, e.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed:
				_set_zoom(cam.zoom.x / 1.12, e.position)
		MOUSE_BUTTON_MIDDLE:
			mouse_mid = e.pressed
		MOUSE_BUTTON_LEFT:
			if e.pressed:
				if place_kind != "":
					_try_place(screen_to_world(e.position))
					return
				mouse_left = true
				box_active = true
				box_from = e.position
				box_to = e.position
			elif mouse_left:
				mouse_left = false
				box_active = false
				if box_from.distance_to(e.position) > 8.0:
					_box_select(box_from, e.position, e.shift_pressed)
				else:
					_left_click(screen_to_world(e.position), e.shift_pressed)
			hud.queue_overlay_redraw()
		MOUSE_BUTTON_RIGHT:
			if e.pressed:
				if place_kind != "":
					cancel_place()
					return
				var wp := screen_to_world(e.position)
				_command(world.pick(wp, 8.0 / cam.zoom.x), wp)


func _on_mouse_motion(e: InputEventMouseMotion) -> void:
	using_mouse = true
	hover_world = screen_to_world(e.position)
	if mouse_mid:
		_pan(e.relative)
	if mouse_left:
		box_to = e.position
		hud.queue_overlay_redraw()


func _on_key(e: InputEventKey) -> void:
	match e.keycode:
		KEY_ESCAPE:
			if place_kind != "":
				cancel_place()
			else:
				clear_selection()
		KEY_H:
			select_town_center()
		KEY_PERIOD:
			select_idle_villager()
		KEY_COMMA:
			select_army()
		KEY_SPACE:
			if not selection.is_empty():
				focus(selection[0].position)


# ---------------------------------------------------------------- Cámara

func _pan(rel: Vector2) -> void:
	cam.position -= rel / cam.zoom.x
	_clamp_cam()


func _set_zoom(z: float, focus_screen: Vector2) -> void:
	var before := screen_to_world(focus_screen)
	var nz := clampf(z, ZOOM_MIN, ZOOM_MAX)
	cam.zoom = Vector2(nz, nz)
	var after := screen_to_world(focus_screen)
	cam.position += before - after
	_clamp_cam()


func _clamp_cam() -> void:
	var ms: Vector2 = World.MAP_SIZE
	cam.position = Vector2(clampf(cam.position.x, 0.0, ms.x), clampf(cam.position.y, 0.0, ms.y))


# ---------------------------------------------------------------- Dibujo en el mundo

func _draw_world_overlay() -> void:
	var b = selected_building()
	if b != null and b.has_rally:
		var rp: Vector2 = b.rally
		overlay.draw_line(b.position, rp, Color(1, 1, 1, 0.45), 2.0)
		overlay.draw_line(rp, rp + Vector2(0, -20), Color(0.9, 0.9, 0.9), 2.0)
		overlay.draw_colored_polygon(PackedVector2Array([rp + Vector2(0, -20), rp + Vector2(12, -16), rp + Vector2(0, -12)]),
			GameData.TEAM_COLORS[GameData.PLAYER])
	if place_kind != "" and using_mouse:
		var r := float(GameData.BUILDINGS[place_kind]["radius"])
		var ok: bool = world.check_place(GameData.PLAYER, place_kind, hover_world) == ""
		var c := Color(0.3, 1, 0.3, 0.35) if ok else Color(1, 0.2, 0.2, 0.35)
		overlay.draw_circle(hover_world, r, c)
		overlay.draw_arc(hover_world, r, 0.0, TAU, 32, Color(c, 0.9), 2.0)
	for u in my_units():
		if u.state == Unit.State.MOVE:
			overlay.draw_line(u.position, u.move_target, Color(1, 1, 1, 0.12), 1.0)
