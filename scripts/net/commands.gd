class_name Commands
extends RefCounted
## Capa de órdenes del jugador (ver docs/ARQUITECTURA.md §8b).
##
## Toda acción del jugador (humano o IA que juega por red) es un Dictionary con la clave "t" (tipo) y se ejecuta con
## `Commands.issue(cmd)`:
##  - en solitario y en el anfitrión, en el acto (`execute`), con el comportamiento de siempre;
##  - en el invitado, por RPC fiable al anfitrión, que valida que las entidades sean del equipo y la ejecuta.
## Las entidades viajan como net_id (`Commands.ids(...)`). "q": 1 silencia el mensaje de error (órdenes de la IA).
##
## Tipos (todos con "ids" = unidades propias salvo indicación):
##   order    {ids, pos, target}   clic derecho: atacar / recoger / construir / mover en formación según el objetivo (0 = suelo)
##   move     {ids, pos, aggr}     mover (aggr: atacando por el camino), sin formación
##   attack   {ids, target}        atacar
##   gather   {ids, target}        recoger un recurso
##   build    {ids, target}        construir o reparar un edificio
##   stop     {ids}                detener
##   place    {kind, pos, ids}     colocar un edificio; ids = constructores (sin ellos, el aldeano más cercano)
##   train    {id, kind, n}        encolar n unidades en un edificio
##   cancel_last {id} / cancel_all {id}   cancelar la cola
##   rally    {id, pos}            punto de reunión
##   advance  {}                   avanzar de época
## `issue` devuelve el motivo del fallo ("" si va bien); en el invitado solo conoce los fallos locales (el resto
## llega después como mensaje del anfitrión).

const MAX_IDS := 400
const MAP := Vector2(3200, 3200)

static var world = null
static var team := 0
## Sesión de red del invitado (null en solitario y en el anfitrión).
static var net = null


static func bind(w, t: int, session = null) -> void:
	world = w
	team = t
	net = session


## Net_ids de una lista de entidades.
static func ids(entities: Array) -> Array:
	var out: Array = []
	for e in entities:
		if e != null and is_instance_valid(e):
			out.append(e.net_id)
	return out


## Punto de entrada de las órdenes del jugador local.
static func issue(cmd: Dictionary) -> String:
	if world == null or not is_instance_valid(world):
		return ""
	if net != null and world.replica:
		_predict(cmd)
		net.send_command(cmd)
		return ""
	return execute(world, team, cmd)


## El invitado anota en sus réplicas lo que ha ordenado (no hay más información hasta la siguiente instantánea):
## la IA y la línea de órdenes del overlay lo leen.
static func _predict(cmd: Dictionary) -> void:
	if String(cmd.get("t", "")) != "move":
		return
	var p: Vector2 = cmd.get("pos", Vector2.ZERO)
	for id in cmd.get("ids", []):
		var u = world.entity_by_id(int(id))
		if u is Unit:
			u.move_target = p
			u.attack_move = bool(cmd.get("aggr", false))


# ---------------------------------------------------------------- Ejecución (anfitrión o solitario)

## Ejecuta cmd en nombre del equipo t. Valida la propiedad de las entidades y los argumentos.
static func execute(w, t: int, raw: Dictionary) -> String:
	var cmd := clean(raw)
	if cmd.is_empty():
		return "Orden no válida"
	if w.is_eliminated(t):
		return "Tu equipo ha sido eliminado"
	var kind := String(cmd["t"])
	match kind:
		"order":
			return _order(w, t, cmd)
		"move":
			var p := _pos(cmd)
			if p.x < 0.0:
				return ""
			var aggr := bool(cmd.get("aggr", false))
			for u in _units(w, t, cmd):
				u.order_move(p, aggr)
		"attack":
			var e = w.entity_by_id(int(cmd.get("target", 0)))
			if e != null and not (e is ResourceNode) and (e.team == t or _knows(w, t, e)):
				for u in _units(w, t, cmd):
					u.order_attack(e)
		"gather":
			var r = w.entity_by_id(int(cmd.get("target", 0)))
			if r is ResourceNode and (not r.is_farm or r.team == t) and _knows(w, t, r):
				for u in _units(w, t, cmd):
					u.order_gather(r)
		"build":
			var b = w.entity_by_id(int(cmd.get("target", 0)))
			if b is Building and b.team == t:
				for u in _units(w, t, cmd):
					u.order_build(b)
		"stop":
			for u in _units(w, t, cmd):
				u.stop()
		"place":
			return _place(w, t, cmd)
		"train":
			return _train(w, t, cmd)
		"cancel_last":
			var b2 = _own_building(w, t, cmd)
			if b2 != null:
				b2.cancel_last()
		"cancel_all":
			var b3 = _own_building(w, t, cmd)
			if b3 != null:
				while not b3.queue.is_empty():
					b3.cancel_last()
		"rally":
			var b4 = _own_building(w, t, cmd)
			var rp := _pos(cmd)
			if b4 != null and rp.x >= 0.0 and b4.complete and not b4.def.get("trains", []).is_empty():
				b4.rally = rp
				b4.has_rally = true
		"advance":
			return w.start_advance(t)
	return ""


const TYPES := ["order", "move", "attack", "gather", "build", "stop", "place", "train", "cancel_last", "cancel_all", "rally", "advance"]


## Copia saneada de una orden recibida (de la red o no): solo claves conocidas, con su tipo y sus rangos.
## Devuelve {} si es inválida. Nunca se usa nada que no esté aquí (ni rutas, ni nombres de métodos).
static func clean(cmd) -> Dictionary:
	if not (cmd is Dictionary) or cmd.size() > 12:
		return {}
	var t = cmd.get("t")
	if not (t is String) or not (t in TYPES):
		return {}
	var out := {"t": t}
	if cmd.has("ids"):
		var a = cmd["ids"]
		if not (a is Array) or a.size() > MAX_IDS:
			return {}
		for v in a:
			if not (v is int):
				return {}
		out["ids"] = a.duplicate()
	for key in ["target", "id", "n"]:
		if cmd.has(key):
			var v = cmd[key]
			if not (v is int) or v < 0 or v > 1000000:
				return {}
			out[key] = v
	if cmd.has("pos"):
		var p = cmd["pos"]
		if not (p is Vector2) or not is_finite(p.x) or not is_finite(p.y):
			return {}
		out["pos"] = p
	if cmd.has("kind"):
		var k = cmd["kind"]
		if not (k is String) or k.length() > 32:
			return {}
		out["kind"] = k
	for key2 in ["aggr", "q"]:
		if cmd.has(key2):
			var b = cmd[key2]
			if not (b is bool) and not (b is int):
				return {}
			out[key2] = bool(b)
	return out


## Posición válida de la orden (dentro del mapa); x < 0 si falta o es inválida.
static func _pos(cmd: Dictionary) -> Vector2:
	var p = cmd.get("pos")
	if not (p is Vector2) or not is_finite(p.x) or not is_finite(p.y):
		return Vector2(-1.0, -1.0)
	return Vector2(clampf(p.x, 0.0, MAP.x), clampf(p.y, 0.0, MAP.y))


## Unidades vivas del equipo t entre cmd["ids"] (en el orden dado).
static func _units(w, t: int, cmd: Dictionary) -> Array:
	var out: Array = []
	var arr = cmd.get("ids", [])
	if not (arr is Array):
		return out
	for id in arr:
		if out.size() >= MAX_IDS:
			break
		if not (id is int):
			continue
		var u = w.entity_by_id(id)
		if u is Unit and u.team == t:
			out.append(u)
	return out


## En el anfitrión, ¿conoce el equipo remoto t la entidad e (unidad vista, edificio o recurso recordado)? Evita que un
## invitado ordene sobre ids que su niebla no le ha mostrado. Para el jugador local, la IA y las entidades propias, siempre sí.
static func _knows(w, t: int, e) -> bool:
	if w.net == null or not (t in w.remote_teams):
		return true
	if e is Entity and e.team == t:
		return true
	return w.net.guest_knows(t, e.net_id)


static func _own_building(w, t: int, cmd: Dictionary):
	var b = w.entity_by_id(int(cmd.get("id", 0)))
	if b is Building and b.team == t:
		return b
	return null


static func formation_offset(i: int, n: int) -> Vector2:
	if n <= 1:
		return Vector2.ZERO
	var cols := int(ceil(sqrt(float(n))))
	var rows := int(ceil(float(n) / float(cols)))
	var cx := i % cols
	var cy := floori(float(i) / float(cols))
	return Vector2(float(cx) - float(cols - 1) * 0.5, float(cy) - float(rows - 1) * 0.5) * 26.0


## Clic derecho de un jugador: lo que se hace depende de lo que haya bajo el cursor.
static func _order(w, t: int, cmd: Dictionary) -> String:
	var us := _units(w, t, cmd)
	var wp := _pos(cmd)
	if us.is_empty() or wp.x < 0.0:
		return ""
	var e = w.entity_by_id(int(cmd.get("target", 0)))
	if e != null and not _knows(w, t, e):
		return ""   # objetivo que el equipo no conoce (en red): se ignora
	if e is Entity and e.team != t:
		for u in us:
			u.order_attack(e)
	elif e is ResourceNode and (not e.is_farm or e.team == t):
		for u in us:
			if u.is_villager() or u.is_fishing():
				u.order_gather(e)
			else:
				u.order_move(wp)
	elif e is Building and e.team == t and not e.complete:
		var n := 0
		for u in us:
			if u.is_villager():
				u.order_build(e)
			else:
				u.order_move(wp + formation_offset(n, us.size()))
			n += 1
	else:
		var i := 0
		for u in us:
			u.order_move(wp + formation_offset(i, us.size()))
			i += 1
	return ""


static func _place(w, t: int, cmd: Dictionary) -> String:
	var k := String(cmd.get("kind", ""))
	var p := _pos(cmd)
	if not GameData.BUILDINGS.has(k) or p.x < 0.0:
		return "Orden no válida"
	var reason: String = w.check_place(t, k, p)
	if reason != "":
		return reason
	var b = w.place_building(t, k, p)
	if b == null:
		return "No se puede construir ahí"
	var builders: Array = []
	for u in _units(w, t, cmd):
		if u.is_villager():
			builders.append(u)
	if builders.is_empty():
		var best = null
		var bd := INF
		for u in w.team_units(t):
			if u.is_villager():
				var d: float = u.position.distance_to(p)
				if d < bd:
					bd = d
					best = u
		if best != null:
			builders.append(best)
	for u in builders:
		u.order_build(b)
	return ""


static func _train(w, t: int, cmd: Dictionary) -> String:
	var b = _own_building(w, t, cmd)
	var k := String(cmd.get("kind", ""))
	if b == null or not GameData.UNITS.has(k) or not (k in b.trainable_units()):
		return "Orden no válida"
	var n := clampi(int(cmd.get("n", 1)), 1, Building.MAX_QUEUE)
	var done := 0
	var err := ""
	for i in n:
		err = b.enqueue(k)
		if err != "":
			break
		done += 1
	if done == 0:
		return err
	if done < n:
		return "Encoladas %d de %d: %s" % [done, n, err.to_lower()]
	return ""
