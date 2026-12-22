class_name EntityView3D
extends Node3D
## Vista 3D de una entidad lógica (Unit, Building o ResourceNode).
## Lee el estado de la entidad en cada fotograma (posición, rumbo, visibilidad, selección, destello)
## y nunca lo modifica. Cuando la entidad desaparece, se hunde durante 1 s y se libera.

const DEATH_TIME := 1.0
## Escala visual de las unidades (solo la vista: la simulación no cambia). Las hace legibles a la distancia RTS.
const UNIT_VIS_SCALE := 1.35

var entity
var model: Node3D
var is_unit := false
var is_building := false
var is_resource := false

var _team := -1
var _kind := ""
var _epoch := -1
var _progress := -1.0
var _complete := false
var _yaw := 0.0
var _prev2 := Vector2.ZERO
var _last_pos := Vector3.ZERO
var _dying := false
var _death_t := 0.0
var _flash_on := false
var _flash_meshes: Array = []
var _ring: MeshInstance3D
var _ring_r := 1.0
var _disc: MeshInstance3D
var _disc_sel := false
var _disc_team := -1
var _last_p := Vector2(-1e9, -1e9)
var _is_ship := false
var _is_air := false
var _hover := false
var _is_machine := false
var _air_y := 0.0        # altura absoluta de vuelo, suavizada para no copiar cada bache del terreno
var _on_water := false   # barcos y bancos de peces: a la altura de la superficie del agua
var _ripple: MeshInstance3D   # ondas al vadear (solo unidades de tierra)

static var _ring_mesh: TorusMesh
static var _disc_mesh: QuadMesh
static var _ripple_mesh: PlaneMesh


## Altura aproximada (m) de la parte superior de una entidad lógica; la usa el overlay de barras de vida.
static func top_height(e) -> float:
	if e is Unit:
		return e.alt + UnitModel.height_of(e) * (1.0 if e.is_ship or e.is_air else UNIT_VIS_SCALE)
	if e is Building:
		return BuildingModel.height_of(e.kind)
	if e is ResourceNode:
		return ResourceModel.height_of(e)
	return 2.0


static func release() -> void:
	_ring_mesh = null
	_disc_mesh = null
	_ripple_mesh = null


func bind(e) -> void:
	entity = e
	_kind = String(e.kind) if "kind" in e else ""
	is_unit = e is Unit
	is_building = e is Building
	is_resource = e is ResourceNode
	_prev2 = e.position
	_is_ship = is_unit and e.is_ship
	_is_air = is_unit and e.is_air
	_hover = _is_air and e.hover
	_is_machine = is_unit and (_is_air or _is_ship or e.cls == "siege" or (e.cls == "cavalry" and e.epoch_tier >= 6))
	_on_water = _is_ship or (is_resource and e.is_fish)
	if is_unit and not _is_ship and not _is_air:
		scale = Vector3.ONE * UNIT_VIS_SCALE
	_build_model()
	_sync_transform(0.0, true)
	if is_resource:
		set_process(false)   # los recursos se actualizan con poll() desde View3D
		poll()


func _build_model() -> void:
	if model != null:
		model.queue_free()
		model = null
	_flash_meshes.clear()
	_flash_on = false
	var e = entity
	if is_unit:
		model = UnitModel.build(e)
		_team = e.team
	elif is_building:
		model = BuildingModel.build(e)
		_team = e.team
		_epoch = e.world.epoch(e.team) if e.world != null else 0
		_progress = e.progress
		_complete = e.complete
	else:
		model = ResourceModel.build(e)
	add_child(model)
	if is_unit and not _is_air:   # las aeronaves ya tienen sombra propia
		_update_disc()


func _valid() -> bool:
	return entity != null and is_instance_valid(entity) and not entity.dead


func _process(delta: float) -> void:
	if _dying:
		_do_death(delta)
		return
	if not _valid():
		_start_death()
		return
	var e = entity
	visible = e.visible
	if is_unit:
		if e.team != _team:
			_build_model()   # conversión: recolorear el modelo
		_sync_transform(delta, false)
		if visible:
			model.animate(e, delta)
	elif is_building:
		var ep: int = e.world.epoch(e.team) if e.world != null else 0
		if ep != _epoch or e.complete != _complete or absf(e.progress - _progress) > 0.01:
			_epoch = ep
			_complete = e.complete
			_progress = e.progress
			model.refresh(e)
	_update_selection(e.selected)
	# Las máquinas no se tiñen al recibir golpes (parecían de otro color): ya saltan chispas y explosiones.
	_update_flash(e.hit_flash > 0.0 and not _is_machine)


## Actualización lenta de los recursos (varias veces por segundo en lugar de cada fotograma).
func poll() -> void:
	if _dying:
		return
	if not _valid():
		_start_death()
		set_process(true)
		return
	var r = entity
	var vis := true
	var fog = r.world.fog if r.world != null else null
	if fog != null and not (r.is_farm and r.team == r.world.local_team):
		vis = fog.is_explored_at(r.position)
	visible = vis
	model.refresh(r)
	_update_selection(r.selected)


func _sync_transform(delta: float, first: bool) -> void:
	var p: Vector2 = entity.position
	if _is_air:
		var floor_y := Coords.surface_height(p)
		var want_y: float = floor_y + entity.alt
		_air_y = want_y if first else lerpf(_air_y, want_y, 1.0 - exp(-2.5 * delta))
		position = Coords.to3(p, _air_y)
		_last_pos = position
	elif first or p != _last_p:
		_last_p = p
		# El relieve es estático: solo se recalcula al moverse. Los barcos flotan en la superficie del agua.
		position = Coords.to3(p, Coords.WATER_Y if _on_water else Coords.ground_height(p))
		_last_pos = position
		if is_unit and not _is_ship:
			_update_ripple(p)
	if is_unit:
		var e = entity
		var mv: Vector2 = p - _prev2
		_prev2 = p
		var want := _yaw
		if e.state == Unit.State.ATTACK and Entity.alive(e.target) and not e.is_walking and not (_is_air and not e.hover):
			var to: Vector2 = e.target.position - p
			if to.length_squared() > 1.0:
				want = atan2(to.x, to.y)
		elif mv.length_squared() > 0.0004:
			want = atan2(mv.x, mv.y)
		if first:
			_yaw = want
		else:
			_yaw = lerp_angle(_yaw, want, 1.0 - exp(-12.0 * delta))
		rotation.y = _yaw


# ---------------------------------------------------------------- Selección y destello

func _update_selection(sel: bool) -> void:
	if sel and _ring == null:
		_make_ring()
	if _ring != null:
		_ring.visible = sel
	if _disc != null and sel != _disc_sel:
		_disc_sel = sel
		_disc.material_override = Materials.team_disc(_disc_team, sel)


## Disco del equipo en el suelo bajo las unidades que no son aldeanos (malla compartida; un material por equipo).
func _update_disc() -> void:
	if entity.cls == "villager":
		return
	if _disc == null:
		if _disc_mesh == null:
			_disc_mesh = QuadMesh.new()
			_disc_mesh.orientation = PlaneMesh.FACE_Y
			_disc_mesh.size = Vector2(2.0, 2.0)
		_disc = MeshInstance3D.new()
		_disc.mesh = _disc_mesh
		_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var r := _unit_radius() * 0.9
		_disc.scale = Vector3(r, 1.0, r)
		if _is_ship:
			var dm := ShipModel.dims(_kind)
			_disc.scale = Vector3(dm.x + 0.45, 1.0, dm.y + 0.55)
		_disc.position = Vector3(0, 0.07, 0)
		add_child(_disc)
	_disc_team = entity.team
	_disc.material_override = Materials.team_disc(_disc_team, _disc_sel)


## Ondas alrededor de las piernas de las unidades de tierra que vadean (un quad compartido, creado la primera vez).
func _update_ripple(p: Vector2) -> void:
	var in_ford: bool = entity.world != null and entity.world.water_at(p) == 1
	if not in_ford:
		if _ripple != null:
			_ripple.visible = false
		return
	if _ripple == null:
		if _ripple_mesh == null:
			_ripple_mesh = PlaneMesh.new()
			_ripple_mesh.size = Vector2(1.0, 1.0)
		_ripple = MeshInstance3D.new()
		_ripple.mesh = _ripple_mesh
		_ripple.material_override = Materials.water_fx(0)
		_ripple.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ripple.set_meta("noflash", true)
		var r := (_unit_radius() + 0.5) * 2.0 if entity.cls != "cavalry" else 3.5
		_ripple.scale = Vector3(r, 1.0, r)
		add_child(_ripple)
	_ripple.visible = true
	_ripple.position.y = (Coords.WATER_Y - position.y + 0.04) / UNIT_VIS_SCALE


## Radio (m, sin la escala visual) del anillo de selección y del disco de una unidad.
func _unit_radius() -> float:
	var f := 0.75
	if entity.cls == "cavalry":
		f = 1.5 if entity.epoch_tier >= 6 else 0.9
	elif entity.cls == "siege":
		f = 0.9
	return UnitModel.scale_of(entity) * f + 0.25


func _make_ring() -> void:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.93
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 32
		_ring_mesh.ring_segments = 4
	_ring = MeshInstance3D.new()
	_ring.mesh = _ring_mesh
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var col := Color(0.35, 1.0, 0.35)
	if is_resource:
		col = Color(1.0, 1.0, 0.4)
	elif entity.world != null and entity.team != entity.world.local_team:
		col = Color(1.0, 0.4, 0.3)
	_ring.material_override = Materials.unlit(col)
	var r: float = _unit_radius() if is_unit else entity.radius / Coords.PX_PER_M + 0.5
	_ring.scale = Vector3(r, 1.0, r)
	if _is_ship or _is_air:
		var dm := ShipModel.dims(_kind) if _is_ship else AirModel.dims(_kind)
		_ring.scale = Vector3(dm.x + 0.5, 1.0, dm.y + 0.6)
	_ring.position = Vector3(0, -0.5 if _is_air else 0.1, 0)
	add_child(_ring)


func _update_flash(on: bool) -> void:
	if on == _flash_on:
		return
	_flash_on = on
	if _flash_meshes.is_empty():
		_collect_meshes(model)
	for m in _flash_meshes:
		if is_instance_valid(m):
			m.material_overlay = Materials.flash() if on else null


func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D and not n.has_meta("noflash"):
		_flash_meshes.append(n)
	for c in n.get_children():
		_collect_meshes(c)


# ---------------------------------------------------------------- Muerte

func _start_death() -> void:
	if is_unit and entity != null and is_instance_valid(entity) and entity.withdrawn:
		queue_free()
		return
	if is_building and _kind == "granja":
		queue_free()   # la obra se transforma en cultivo: no hay derrumbe
		return
	_dying = true
	_death_t = 0.0
	if _ring != null:
		_ring.visible = false
	if _disc != null:
		_disc.visible = false
	_update_flash(false)
	entity = null
	if not visible:
		queue_free()


func _do_death(delta: float) -> void:
	_death_t += delta
	var k := clampf(_death_t / DEATH_TIME, 0.0, 1.0)
	var sink := 1.2 if not is_building else 3.5
	if _is_ship:
		sink = 2.6
		rotation.z = k * 0.45
	if _is_air:
		# Cae girando, con el impulso que llevaba, y estalla contra el suelo.
		var fwd := Vector3(sin(_yaw), 0.0, cos(_yaw))
		var here := _last_pos + fwd * k * (1.5 if _hover else 5.0)
		var floor_y := Coords.surface_height(Coords.to2(here))
		position = Vector3(here.x, lerpf(_last_pos.y, floor_y, k * k), here.z)
		rotation = Vector3(0.7 * k, _yaw + (4.0 * k if _hover else 0.0), 0.9 * k)
		if k >= 1.0:
			if visible:
				FxView.explosion(get_parent(), position, 1.5)
			queue_free()
		return
	if is_resource:
		sink = 1.0
	position.y = _last_pos.y - sink * k * k
	var s := 1.0 - 0.35 * k
	var base := UNIT_VIS_SCALE if (is_unit and not _is_ship) else 1.0
	scale = Vector3(s, 1.0 - 0.5 * k, s) * base
	if k >= 1.0:
		queue_free()
