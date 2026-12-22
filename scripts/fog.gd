class_name Fog
extends Node
## Niebla de guerra del jugador.
## Negro = sin explorar · oscurecido = explorado pero sin visión · transparente = a la vista.
## No se dibuja por sí misma: expone `tex` (canal alfa = oscuridad) al shader del terreno en 3D.
## Las unidades enemigas solo se ven dentro del área visible; los edificios enemigos,
## una vez descubiertos.

const CELL := 32.0
const UPDATE_EVERY := 0.2
const ALPHA_UNEXPLORED := 255
const ALPHA_EXPLORED := 150

var world
var team := 0
var w := 0
var h := 0
var explored := PackedByteArray()
var seen := PackedByteArray()
var img: Image
var tex: ImageTexture
var timer := 0.0
## Solo cálculo (niebla de un equipo remoto en el anfitrión): sin textura ni cambios de visibilidad.
var compute_only := false
## Equipo eliminado que sigue mirando la partida: la niebla queda congelada (lo explorado se ve en directo, lo no
## explorado sigue oculto).
var spectator := false
## Solo capturas de prueba: con `spectator`, abre todo el mapa.
var reveal_all := false
var _last_seen := PackedByteArray()
var _last_explored := PackedByteArray()


func setup(wd, t: int) -> void:
	world = wd
	team = t
	w = int(ceil(World.MAP_SIZE.x / CELL))
	h = int(ceil(World.MAP_SIZE.y / CELL))
	explored.resize(w * h)
	explored.fill(0)
	seen.resize(w * h)
	seen.fill(0)
	if not compute_only:
		img = Image.create(w, h, false, Image.FORMAT_LA8)
		img.fill(Color(0, 0, 0, 1))
		tex = ImageTexture.create_from_image(img)
	update_now()


func _process(delta: float) -> void:
	timer -= delta
	if timer <= 0.0:
		timer = UPDATE_EVERY
		update_now()


func update_now() -> void:
	seen.fill(0)
	if spectator:
		if reveal_all:
			explored.fill(1)
		seen = explored.duplicate()
	else:
		for u in world.units:
			if u.team == team:
				_reveal(u.position, u.sight)
		for b in world.buildings:
			if b.team == team:
				_reveal(b.position, b.radius + (230.0 if b.complete else 110.0))
	if compute_only:
		return
	# Sin cambios a la vista no se regenera la textura (es el paso caro en el móvil).
	if seen == _last_seen and explored == _last_explored:
		_apply_to_enemies()
		return
	_last_seen = seen.duplicate()
	_last_explored = explored.duplicate()
	var data := PackedByteArray()
	data.resize(w * h * 2)
	for i in w * h:
		if seen[i] == 0:
			data[i * 2 + 1] = ALPHA_EXPLORED if explored[i] == 1 else ALPHA_UNEXPLORED
	img.set_data(w, h, false, Image.FORMAT_LA8, data)
	tex.update(img)
	_apply_to_enemies()


func _reveal(p: Vector2, r: float) -> void:
	var cx := int(p.x / CELL)
	var cy := int(p.y / CELL)
	var rc := r / CELL
	var cr := int(ceil(rc))
	var r2 := rc * rc
	for y in range(maxi(0, cy - cr), mini(h - 1, cy + cr) + 1):
		var dy := float(y - cy)
		for x in range(maxi(0, cx - cr), mini(w - 1, cx + cr) + 1):
			var dx := float(x - cx)
			if dx * dx + dy * dy <= r2:
				var i := y * w + x
				seen[i] = 1
				explored[i] = 1


func _index(p: Vector2) -> int:
	var x := clampi(int(p.x / CELL), 0, w - 1)
	var y := clampi(int(p.y / CELL), 0, h - 1)
	return y * w + x


func is_visible_at(p: Vector2) -> bool:
	return seen[_index(p)] == 1


func is_explored_at(p: Vector2) -> bool:
	return explored[_index(p)] == 1


func _apply_to_enemies() -> void:
	for u in world.units:
		if u.team != team:
			# Un submarino enemigo solo se ve si un barco, torre o puerto propio está a 160 px o menos.
			u.visible = is_visible_at(u.position) and world.is_detected(u, team)
	for b in world.buildings:
		if b.team != team:
			b.visible = is_explored_at(b.position)
