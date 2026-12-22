class_name UnitModel
extends RefCounted
## Modelos 3D de las unidades. Las personas (fase G) son personajes CC0 de MakeHuman con esqueleto y animaciones (retargeteadas del Quaternius UAL)
## (scripts/view/characters/: CharacterLibrary, CharacterActor, HorseActor); los vehículos y el asedio siguen siendo
## figuras procedurales articuladas con animación por código (y también las personas si faltara algún modelo).
## API estable:
##   UnitModel.build(unit) -> Node3D   con el método  animate(unit, delta)  en el nodo devuelto.
##   UnitModel.height_of(unit) -> float  altura aproximada en metros (para barras de vida).
##   UnitModel.scale_of(unit) -> float  escala visual según el radio lógico.
## Las aeronaves (cls "air") las dibuja `AirModel`, a tamaño real (sin `scale_of`).
## El modelo mira hacia +Z; EntityView3D gira el nodo con el rumbo de la unidad.
## Las mallas viven en unit_parts.gd y se comparten entre instancias (MeshUtil.cached); los materiales, en Materials.

## Por encima de esta distancia a la cámara (m) no se animan las extremidades.
const FAR_DIST := 85.0

## Estilo de combate / trabajo de cada unidad (decide la pose y el efecto).
const STYLES := {
	"aldeano": "tool", "garrotero": "club", "hondero": "sling", "lancero": "thrust", "arquero": "bow",
	"espadachin": "sword", "jinete": "lance", "caballero": "lance", "ballestero": "gun", "rodelero": "sword",
	"piquero": "thrust", "arcabucero": "gun", "coracero": "sword", "granadero": "throw", "fusilero": "gun",
	"husar": "sword", "soldado": "gun", "ametrallador": "gun", "antitanque": "gun", "comando": "gun",
	"bazuca": "gun", "operador": "gun", "androide": "gun", "dron": "control",
}
const SWARM_N := 13


const VEHICLE_SCALE := 0.5


## Factor de escala visual según el radio lógico de la unidad. Los vehículos (asedio y blindados) se reducen
## para que guarden proporción con los edificios que los fabrican y con las personas.
static func scale_of(u) -> float:
	var s: float = u.radius / 10.0 * 1.2
	if u.cls == "siege" or (u.cls == "cavalry" and u.epoch_tier >= 6):
		s *= VEHICLE_SCALE
	if u.kind == "coloso":
		s *= 0.8   # las patas abiertas ya ocupan mucho
	return s


static func height_of(u) -> float:
	if u.cls == "air":
		return AirModel.height_of(u.kind)
	if u.is_ship:
		return ShipModel.height_of(u.kind)
	return UnitParts.base_height(u) * scale_of(u)


static func style_of(u) -> String:
	if u.cls == "religious":
		return "staff"
	return String(STYLES.get(u.kind, "club"))


static func build(u) -> Node3D:
	if u.cls == "air":
		return AirModel.build(u)
	if u.is_ship:
		return ShipModel.build(u)
	var rig := Rig.new()
	rig.setup(u)
	var s := scale_of(u)
	rig.scale = Vector3(s, s, s)
	return rig


# ---------------------------------------------------------------- Nodo animado

class Rig extends Node3D:
	var cls := ""
	var kind := ""
	var style := ""
	var tier := 0
	var body: Node3D
	var torso: Node3D
	var head: Node3D
	var arm_r: Node3D
	var arm_l: Node3D
	var hand_r: Node3D
	var legs: Array = []          # piernas de la persona
	var horse_legs: Array = []    # patas del caballo
	var horse_tail: Node3D
	var wheels: Array = []
	var turret: Node3D
	var barrel: Node3D
	var swing_arm: Node3D
	var rack: Node3D
	var flash: MeshInstance3D
	var tool_mi: MeshInstance3D
	var bundle: MeshInstance3D
	var aura: Node3D
	var aura_ring: MeshInstance3D
	var aura_sparks: MeshInstance3D
	var rider := false
	var tank := false
	var cannon := false
	var guns_two_hand := false
	var actor: CharacterActor      # persona con esqueleto (fase G); si es null se usa la figura procedural
	var _unit = null
	var _dying := false
	var _t := 0.0
	var _tool_key := ""
	var _bundle_key := ""
	var _aura_mode := 0
	var _phase := 0.0
	var _barrel_rest := Vector3.ZERO
	var _turret_yaw := 0.0
	var walker_legs: Array = []   # coloso: [nodo de la pata, posición de reposo, fase]
	var sensor: Node3D            # blindado digital
	var drones: Array = []        # escuadra de drones: [nodo, fase]
	var swarm: MultiMesh          # enjambre
	var swarm_core: Node3D
	var _lunge := 0.0

	func setup(u) -> void:
		cls = u.cls
		kind = u.kind
		tier = u.epoch_tier
		style = UnitModel.style_of(u)
		_phase = float(UnitParts.look_hash(u) % 628) * 0.01
		_t = _phase
		body = Node3D.new()
		add_child(body)
		if cls == "siege":
			_build_siege(u)
		elif kind == "coloso":
			_build_walker(u)
		elif kind == "enjambre":
			_build_swarm(u)
		elif cls == "cavalry" and tier >= 6:
			_build_tank(u)
		elif CharacterLibrary.is_supported(u) and CharacterLibrary.available(u):
			_build_character(u)
		else:
			rider = cls == "cavalry"
			if rider:
				body.scale = Vector3(0.85, 0.85, 0.85)
				_build_horse(u)
			_build_person(u, 1.3 if rider else 0.8)
		if kind == "dron":
			_build_drones(u)
		elif kind == "mediador":
			_build_halo(u)
		if cls == "religious":
			_build_aura()
		set_process(actor != null)

	# ------------------------------------------------------------ Personaje con esqueleto

	func _build_character(u) -> void:
		_unit = u
		rider = cls == "cavalry"
		actor = CharacterActor.new()
		actor.build(u, body, rider)
		flash = actor.flash

	## Muerte: la vista suelta la unidad lógica; aquí se reproduce la animación de muerte mientras se hunde.
	func _process(delta: float) -> void:
		if actor == null:
			return
		if not _dying:
			if is_instance_valid(_unit) and not _unit.dead:
				return
			_dying = true
			actor.die()
		actor.advance_death(delta)

	func _animate_actor(u, attack_left: float) -> void:
		var dist := 0.0
		var vis := true
		if is_inside_tree():
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				dist = cam.global_position.distance_to(global_position)
				vis = cam.is_position_in_frustum(global_position + Vector3(0, 1.0, 0)) or cam.is_position_in_frustum(global_position)
		actor.update(u, _last_delta, dist, vis)
		if flash != null:
			var att := clampf(attack_left / 0.3, 0.0, 1.0)
			flash.visible = attack_left > 0.0 and (1.0 - att) < (0.45 if kind == "ametrallador" else 0.3)
			if flash.visible:
				var fs := 1.0 + 0.35 * sin(_t * 110.0)
				flash.scale = Vector3(fs, fs, fs)

	# ------------------------------------------------------------ Construcción

	func _mi(mesh: Mesh, parent: Node3D, pos: Vector3 = Vector3.ZERO, shadows: bool = true) -> MeshInstance3D:
		var m := MeshUtil.instance(mesh, shadows)
		m.position = pos
		parent.add_child(m)
		return m

	func _node(parent: Node3D, pos: Vector3) -> Node3D:
		var n := Node3D.new()
		n.position = pos
		parent.add_child(n)
		return n

	func _build_person(u, hip_y: float) -> void:
		var skin := UnitParts.SKINS[UnitParts.skin_idx(u)] as Color
		var hair := UnitParts.HAIRS[UnitParts.hair_idx(u)] as Color
		var sk := UnitParts.skin_idx(u)
		var hk := UnitParts.hair_idx(u)
		var beard := UnitParts.bearded(u)
		var team: int = u.team
		var robe := cls == "religious" and tier != 6
		# Piernas (a caballo no se animan)
		var foot_only := robe
		for i in 2:
			var sx := -1.0 if i == 0 else 1.0
			var hip := _node(body, Vector3(sx * (0.11 if not rider else 0.3), hip_y, 0))
			var key := "ul:%s:%d:%d" % [kind, team, sk]
			var m := MeshUtil.cached(key, func(st: SurfaceTool): UnitParts.leg(st, u, skin, foot_only))
			_mi(m, hip)
			if rider:
				hip.rotation = Vector3(-0.5, 0, sx * 0.08)
			legs.append(hip)
		# Torso, cabeza y bulto
		torso = _node(body, Vector3(0, hip_y, 0))
		var tkey := "uto:%s:%d:%d" % [kind, team, sk]
		_mi(MeshUtil.cached(tkey, func(st: SurfaceTool): UnitParts.torso(st, u, skin)), torso)
		head = _node(torso, Vector3(0, 0.79, 0.0))
		var hkey := "uhe:%s:%d:%d:%d:%d" % [kind, team, sk, hk, int(beard)]
		_mi(MeshUtil.cached(hkey, func(st: SurfaceTool): UnitParts.head(st, u, skin, hair, beard)), head)
		if cls == "villager":
			bundle = MeshInstance3D.new()
			bundle.material_override = Materials.vertex()
			bundle.position = Vector3(0, 0.33, -0.3)
			bundle.visible = false
			torso.add_child(bundle)
		# Brazos
		arm_r = _make_arm(u, true, skin, 0.3, 0.57)
		arm_l = _make_arm(u, false, skin, -0.3, 0.57)
		hand_r = _node(arm_r, UnitParts.HAND)
		if style == "tool":
			tool_mi = MeshInstance3D.new()
			tool_mi.material_override = Materials.vertex()
			tool_mi.visible = false
			hand_r.add_child(tool_mi)
		if style == "gun" and kind != "ballestero":
			flash = MeshInstance3D.new()
			flash.mesh = UnitParts.flash_mesh()
			flash.material_override = Materials.unlit(Color(1.0, 0.85, 0.4))
			flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flash.position = UnitParts.muzzle_of(kind)
			flash.visible = false
			arm_r.add_child(flash)
		guns_two_hand = style == "gun"

	func _make_arm(u, right: bool, skin: Color, x: float, y: float) -> Node3D:
		var pivot := _node(torso, Vector3(x, y, 0))
		var key := "uar:%s:%d:%d:%d" % [kind, u.team, int(right), UnitParts.skin_idx(u)]
		_mi(MeshUtil.cached(key, func(st: SurfaceTool): UnitParts.arm(st, u, right, skin)), pivot)
		return pivot

	func _build_horse(u) -> void:
		_mi(UnitParts.horse_body(u), body)
		horse_tail = _node(body, Vector3(0, 1.12, -0.74))
		_mi(UnitParts.horse_tail(u), horse_tail)
		for i in 4:
			var front := i < 2
			var leg := _node(body, Vector3(-0.19 if i % 2 == 0 else 0.19, 0.78, 0.52 if front else -0.5))
			_mi(UnitParts.horse_leg(u, front), leg)
			horse_legs.append(leg)

	func _build_tank(u) -> void:
		tank = true
		if kind == "blindado_digital":
			_mi(UnitFuture.digital_hull(u.team), body)
			turret = _node(body, Vector3(0, 1.1, -0.1))
			_mi(UnitFuture.digital_turret(u.team), turret)
			barrel = _node(turret, Vector3(0, 0.3, 0.6))
			_mi(UnitFuture.digital_barrel(), barrel)
			sensor = _node(turret, Vector3(-0.18, 0.55, -0.4))
			_mi(UnitFuture.sensor_mesh(u.team), sensor)
			_barrel_rest = barrel.position
			flash = _make_flash(barrel, Vector3(0, 0, 2.45), 1.6, true)
			return
		_mi(UnitParts.tank_hull(u), body)
		var modern: bool = tier >= 7
		turret = _node(body, Vector3(0, 1.05, 0.15 if not modern else 0.0))
		_mi(UnitParts.tank_turret(u), turret)
		barrel = _node(turret, Vector3(0, 0.25, 0.55) if not modern else Vector3(0, 0.28, 0.85))
		_mi(UnitParts.tank_barrel(u), barrel)
		_barrel_rest = barrel.position
		var ln := 2.1 if not modern else 2.7
		flash = _make_flash(barrel, Vector3(0, 0, ln + 0.1), 1.6)

	func _build_walker(u) -> void:
		tank = true
		_mi(UnitFuture.walker_body(u.team), body)
		var hips := UnitFuture.walker_hips()
		for h in hips:
			var p: Vector3 = h[0]
			var leg := _node(self, p)
			_mi(UnitFuture.walker_leg(u.team, signf(p.x), signf(p.z)), leg)
			walker_legs.append([leg, p, float(h[1])])
		turret = _node(body, Vector3(0, UnitFuture.HIP_Y + 0.6, 0.0))
		_mi(UnitFuture.walker_turret(u.team), turret)
		barrel = _node(turret, Vector3(0, 0.34, 0.45))
		_mi(UnitFuture.walker_barrel(), barrel)
		_barrel_rest = barrel.position
		flash = _make_flash(barrel, Vector3(0, 0, 2.05), 1.8, true)

	## Nube de microdrones: un MultiMesh (una sola llamada de dibujo) alrededor de un nodo central.
	func _build_swarm(u) -> void:
		swarm = MultiMesh.new()
		swarm.transform_format = MultiMesh.TRANSFORM_3D
		swarm.mesh = UnitFuture.micro_mesh(u.team)
		swarm.instance_count = UnitModel.SWARM_N
		var mm := MultiMeshInstance3D.new()
		mm.multimesh = swarm
		mm.material_override = Materials.vertex()
		mm.custom_aabb = AABB(Vector3(-2, 0, -2), Vector3(4, 3, 4))
		body.add_child(mm)
		swarm_core = _node(body, Vector3(0, 1.35, 0))
		_mi(UnitFuture.core_mesh(u.team), swarm_core)
		flash = _make_flash(swarm_core, Vector3(0, 0, 0.45), 1.2, true)
		_pose_swarm()

	func _pose_swarm() -> void:
		for i in UnitModel.SWARM_N:
			var f := float(i)
			var ang := f * 2.399 + _t * (1.1 + 0.35 * float(i % 3)) * (1.0 if i % 4 != 0 else -1.0)
			var r := 0.5 + 0.55 * float((i * 5) % 7) / 6.0
			var y := 0.85 + 1.1 * float((i * 3) % UnitModel.SWARM_N) / float(UnitModel.SWARM_N) + 0.14 * sin(_t * 3.0 + f)
			var p := Vector3(cos(ang) * r, y, sin(ang) * r + _lunge * (0.4 + 0.5 * float(i % 2)))
			var yaw := sin(_t * 1.7 + f) * 0.5
			swarm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(0, yaw, sin(_t * 2.3 + f) * 0.2)), p))

	func _animate_swarm(u, attack_left: float, far: bool) -> void:
		_lunge = move_toward(_lunge, 0.9 if attack_left > 0.0 else 0.0, _last_delta * 4.0)
		if flash != null:
			flash.visible = attack_left > 0.12
		if far:
			return
		swarm_core.position.y = 1.35 + 0.1 * sin(_t * 2.4)
		swarm_core.position.z = _lunge * 0.4
		swarm_core.rotation.y = sin(_t * 0.8) * 0.3
		_pose_swarm()

	## Escuadra de drones: tres cuadricópteros que orbitan sobre su piloto.
	func _build_drones(u) -> void:
		for i in 3:
			var n := _node(self, Vector3.ZERO)
			_mi(UnitFuture.drone_mesh(u.team), n, Vector3.ZERO, i == 0)
			drones.append([n, float(i) * TAU / 3.0])
		_pose_drones(0.0)

	func _pose_drones(att: float) -> void:
		for i in drones.size():
			var ph: float = drones[i][1]
			var a := ph + _t * 0.7
			var n: Node3D = drones[i][0]
			n.position = Vector3(cos(a) * 1.05, 2.15 + 0.22 * float(i) + 0.08 * sin(_t * 3.1 + ph), sin(a) * 0.8 + att * 0.9)
			n.rotation = Vector3(0.1 + att * 0.35, sin(_t * 0.9 + ph) * 0.3, -cos(a) * 0.14)

	## Halo holográfico discreto de la mediadora (anillo translúcido sobre la cabeza).
	func _build_halo(u) -> void:
		var halo := MeshInstance3D.new()
		halo.mesh = UnitParts.aura_ring_mesh()
		var col := Materials.team_color(u.team).lerp(Color(0.5, 0.95, 1.0), 0.65)
		col.a = 0.6
		halo.material_override = Materials.unlit(col)
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		halo.position = Vector3(0, 1.93, 0)
		halo.scale = Vector3(0.24, 0.5, 0.24)
		add_child(halo)
		sensor = halo

	func _make_flash(parent: Node3D, pos: Vector3, sc: float, cyan: bool = false) -> MeshInstance3D:
		var f := MeshInstance3D.new()
		f.mesh = UnitParts.flash_mesh()
		f.material_override = Materials.unlit(Color(0.45, 0.95, 1.0) if cyan else Color(1.0, 0.85, 0.4))
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.position = pos
		f.scale = Vector3(sc, sc, sc)
		f.visible = false
		parent.add_child(f)
		return f

	func _add_wheel(kind_w: String, pos: Vector3) -> void:
		var w := _node(body, pos)
		_mi(UnitParts.wheel_mesh(kind_w), w)
		wheels.append(w)

	func _build_siege(u) -> void:
		if kind == "lanzacohetes":
			cannon = true
			_mi(UnitFuture.truck_body(u.team), body)
			for sx in [-0.85, 0.85]:
				for sz in [1.2, -0.6, -1.55]:
					_add_wheel("rubber", Vector3(sx, 0.5, sz))
			rack = _node(body, Vector3(0, 1.15, -1.55))
			var box := _node(rack, Vector3(0, 0.12, 1.0))
			_mi(UnitFuture.truck_container(u.team), box)
			rack.rotation.x = -0.28
			flash = _make_flash(box, Vector3(0, 0.3, 1.8), 3.0, true)
		elif kind == "riel":
			cannon = true
			_mi(UnitFuture.rail_base(u.team), body)
			rack = _node(body, Vector3(0, 1.38, 0.05))
			barrel = _node(rack, Vector3.ZERO)
			_mi(UnitFuture.rail_gun(u.team), barrel)
			rack.rotation.x = -0.1
			_barrel_rest = barrel.position
			flash = _make_flash(barrel, Vector3(0, 0.08, 3.2), 3.0, true)
		elif tier == 3:
			_mi(UnitParts.catapult_base(u), body)
			for sx in [-0.7, 0.7]:
				for sz in [-0.85, 0.85]:
					_add_wheel("wood", Vector3(sx, 0.45, sz))
			swing_arm = _node(body, Vector3(0, 1.38, 0.0))
			_mi(UnitParts.catapult_arm(), swing_arm)
			swing_arm.rotation.x = -0.4
		elif tier == 4 or tier == 5:
			cannon = true
			_mi(UnitParts.cannon_carriage(u), body)
			var wk := "cannon" if tier == 4 else "field"
			var wr := 0.52 if tier == 4 else 0.6
			for sx in [-0.62, 0.62]:
				_add_wheel(wk, Vector3(sx, wr, 0.15))
			barrel = _node(body, Vector3(0, 1.0, 0.1))
			barrel.rotation.x = -0.12
			_mi(UnitParts.cannon_barrel(u), barrel)
			_barrel_rest = barrel.position
			flash = _make_flash(barrel, Vector3(0, 0, 1.05), 2.2)
		elif tier == 6:
			cannon = true
			_mi(UnitParts.howitzer_carriage(u), body)
			for sx in [-0.8, 0.8]:
				_add_wheel("rubber", Vector3(sx, 0.5, 0.0))
			barrel = _node(body, Vector3(0, 1.25, 0.15))
			barrel.rotation.x = -0.5
			_mi(UnitParts.howitzer_barrel(), barrel)
			_barrel_rest = barrel.position
			flash = _make_flash(barrel, Vector3(0, 0, 1.85), 2.8)
		else:
			_mi(UnitParts.launcher_body(u), body)
			for sx in [-0.88, 0.88]:
				for sz in [1.15, -0.3, -1.3]:
					_add_wheel("rubber", Vector3(sx, 0.5, sz))
			rack = _node(body, Vector3(0, 1.45, -0.5))
			rack.rotation.x = -0.18
			_mi(UnitParts.launcher_rack(u), rack)
			flash = _make_flash(rack, Vector3(0, 0.15, 1.7), 3.0)

	func _build_aura() -> void:
		aura = Node3D.new()
		aura.visible = false
		add_child(aura)
		aura_ring = MeshInstance3D.new()
		aura_ring.mesh = UnitParts.aura_ring_mesh()
		aura_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura_ring.position = Vector3(0, 0.1, 0)
		aura.add_child(aura_ring)
		aura_sparks = MeshInstance3D.new()
		aura_sparks.mesh = UnitParts.aura_sparks_mesh()
		aura_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		aura.add_child(aura_sparks)

	# ------------------------------------------------------------ Animación

	var _last_delta := 0.0

	func animate(u, delta: float) -> void:
		_t += delta
		_last_delta = delta
		var far := false
		if is_inside_tree():
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				far = cam.global_position.distance_to(global_position) > UnitModel.FAR_DIST
		var attack_left: float = u.attack_anim
		if cls == "siege":
			_animate_siege(u, attack_left, far)
		elif swarm != null:
			_animate_swarm(u, attack_left, far)
		elif not walker_legs.is_empty():
			_animate_walker(u, attack_left, far)
		elif tank:
			_animate_tank(u, attack_left, far)
		else:
			_animate_person(u, attack_left, far)
		if aura != null:
			_animate_aura(u)
		if not drones.is_empty() and not far:
			_pose_drones(clampf(attack_left / 0.25, 0.0, 1.0))
		if sensor != null and not far:
			sensor.rotation.y = _t * (0.8 if kind == "mediador" else 2.6)

	func _animate_siege(u, attack_left: float, far: bool) -> void:
		var att := clampf(attack_left / 0.3, 0.0, 1.0)
		var p := 1.0 - att
		if swing_arm != null:
			swing_arm.rotation.x = -0.4 + (2.6 * sin(p * PI) if attack_left > 0.0 else 0.0)
		if barrel != null:
			barrel.position.z = _barrel_rest.z - 0.35 * att * att
		if rack != null:
			var up := -0.18
			if u.state == Unit.State.ATTACK and not u.is_walking:
				up = -0.75
			if kind == "lanzacohetes":
				up = -0.6 if u.state == Unit.State.ATTACK and not u.is_walking else -0.28
			elif kind == "riel":
				up = -0.2 if u.state == Unit.State.ATTACK and not u.is_walking else -0.08
			rack.rotation.x = lerpf(rack.rotation.x, up, 0.1)
		if flash != null:
			flash.visible = attack_left > 0.2
			if flash.visible:
				var s := 1.0 + 0.3 * sin(_t * 90.0)
				flash.scale = Vector3(s, s, s) * (2.2 if tier < 6 else 3.0)
		if not far and u.is_walking:
			var a: float = u.anim * 5.0
			for w in wheels:
				w.rotation.x = a
		body.position.y = absf(sin(u.anim * 7.0)) * 0.03 if (u.is_walking and not far) else 0.0

	func _animate_tank(u, attack_left: float, far: bool) -> void:
		var att := clampf(attack_left / 0.3, 0.0, 1.0)
		barrel.position.z = _barrel_rest.z - 0.4 * att * att
		if flash != null:
			flash.visible = attack_left > 0.2
		# La torreta apunta al objetivo
		var want := 0.0
		if u.state == Unit.State.ATTACK and Entity.alive(u.target) and is_inside_tree():
			var d: Vector2 = u.target.position - u.position
			if d.length_squared() > 1.0:
				want = angle_difference(global_rotation.y, atan2(d.x, d.y))
		_turret_yaw = lerp_angle(_turret_yaw, want, 0.12)
		turret.rotation.y = _turret_yaw
		_aim_done(u, far)

	func _aim_done(u, far: bool) -> void:
		if u.is_walking and not far:
			body.position.y = sin(_t * 18.0) * 0.012
			body.rotation.x = sin(_t * 5.0) * 0.012
		else:
			body.position.y = 0.0

	## Coloso: patas en pares diagonales que se levantan y avanzan; la torreta apunta al objetivo.
	func _animate_walker(u, attack_left: float, far: bool) -> void:
		var att := clampf(attack_left / 0.3, 0.0, 1.0)
		barrel.position.z = _barrel_rest.z - 0.35 * att * att
		flash.visible = attack_left > 0.2
		var want := 0.0
		if u.state == Unit.State.ATTACK and Entity.alive(u.target) and is_inside_tree():
			var d: Vector2 = u.target.position - u.position
			if d.length_squared() > 1.0:
				want = angle_difference(global_rotation.y, atan2(d.x, d.y))
		_turret_yaw = lerp_angle(_turret_yaw, want, 0.12)
		turret.rotation.y = _turret_yaw
		if far:
			return
		var walking: bool = u.is_walking
		var g: float = u.anim * 5.5
		for l in walker_legs:
			var leg: Node3D = l[0]
			var rest: Vector3 = l[1]
			var s := sin(g + float(l[2]))
			var c := cos(g + float(l[2]))
			leg.position = rest + (Vector3(0, maxf(0.0, c) * 0.32, s * 0.28) if walking else Vector3.ZERO)
		body.position.y = (absf(sin(g)) * 0.09) if walking else sin(_t * 1.6) * 0.025

	func _animate_aura(u) -> void:
		var mode := 0
		if u.heal_fx_t > 0.0:
			mode = 1
		if u.state == Unit.State.ATTACK and u.convert_progress > 0.0:
			mode = 2
		aura.visible = mode != 0
		if mode == 0:
			return
		if mode != _aura_mode:
			_aura_mode = mode
			var m := Materials.unlit(Color(0.45, 1.0, 0.5, 0.6)) if mode == 1 else Materials.unlit(Color(1.0, 0.82, 0.3, 0.7))
			aura_ring.material_override = m
			aura_sparks.material_override = m
		var pulse := 1.0 + 0.12 * sin(_t * 6.0)
		var base := 0.9
		if mode == 2:
			base = 0.8 + 0.5 * u.convert_fraction()
		aura_ring.scale = Vector3(base * pulse, 1.0, base * pulse)
		aura_sparks.rotation.y = _t * 2.0
		aura_sparks.position.y = 0.3 + 0.25 * sin(_t * 3.0)
		aura_sparks.scale = Vector3(base, 1.0, base)

	func _set_tool(u) -> String:
		var want := ""
		if u.state == Unit.State.BUILD:
			want = "hammer"
		else:
			match String(u.gather_type):
				"wood": want = "axe"
				"stone", "gold": want = "pick"
				"food": want = "basket"
		if want != _tool_key:
			_tool_key = want
			if want == "":
				tool_mi.visible = false
			else:
				tool_mi.mesh = UnitParts.tool_mesh(want)
				tool_mi.visible = true
		return want

	func _animate_person(u, attack_left: float, far: bool) -> void:
		if actor != null:
			_animate_actor(u, attack_left)
			return
		var walking: bool = u.is_walking
		var att := clampf(attack_left / 0.3, 0.0, 1.0)
		var p := 1.0 - att
		var attacking := attack_left > 0.0
		var st: int = u.state
		var working := (st == Unit.State.GATHER or st == Unit.State.BUILD) and not walking
		var aiming := st == Unit.State.ATTACK and not walking
		var sw := 0.0
		var gait := 0.0
		if walking:
			gait = u.anim * (11.0 if not rider else 9.0)
			sw = sin(gait)
		# Efectos que se mantienen aunque la cámara esté lejos
		if flash != null:
			flash.visible = attacking and p < (0.45 if kind == "ametrallador" else 0.3)
			if flash.visible:
				var fs := 1.0 + 0.35 * sin(_t * 110.0)
				flash.scale = Vector3(fs, fs, fs)
		if far:
			body.position.y = absf(sw) * 0.05 if walking else 0.0
			if rider:
				body.position.y = absf(sw) * 0.06 if walking else 0.0
			return
		# --- Poses (rotaciones objetivo)
		var ar := Vector2(0.0, 0.0)   # x = giro adelante/atrás, y = giro lateral (z)
		var al := Vector2(0.0, 0.0)
		var tx := 0.0
		var ty := 0.0
		var bz := 0.0
		var by := 0.0
		var hx := 0.0
		var carry_on := false
		match style:
			"tool":
				if tool_mi != null:
					_set_tool(u)
				ar = Vector2(sw * 0.5, 0.0)
				al = Vector2(-sw * 0.5, 0.0)
				if working:
					var w: float = u.work_anim * 8.0
					var s := sin(w)
					if st == Unit.State.BUILD:
						ar.x = -1.9 + 1.5 * maxf(0.0, s)
						al.x = -0.7
						tx = 0.15 + 0.1 * s
					else:
						match String(u.gather_type):
							"food":
								tx = 0.6 + 0.12 * s
								ar = Vector2(-0.6 + 0.3 * s, 0.0)
								al = Vector2(-0.6 - 0.3 * s, 0.0)
								hx = -0.5
							"wood":
								ar.x = lerpf(-2.4, -0.4, smoothstep(-1.0, 1.0, s))
								al.x = ar.x * 0.5
								tx = 0.1 + 0.2 * s
								ty = 0.15
							_:
								w = u.work_anim * 6.0
								s = sin(w)
								ar.x = lerpf(-2.7, -0.2, smoothstep(-1.0, 1.0, s))
								al = Vector2(ar.x * 0.85, 0.35)
								tx = 0.2 + 0.25 * s
				elif attacking:
					ar.x = lerpf(-2.2, -0.3, p)
				carry_on = u.carry > 0.5
			"club", "sword":
				ar = Vector2(sw * 0.4, 0.0)
				al = Vector2(-sw * 0.5, 0.0)
				if kind == "garrotero":
					ar.x -= 0.3
				if attacking:
					ar.x = lerpf(-2.6, -0.2, smoothstep(0.0, 1.0, p))
					ty = lerpf(-0.45, 0.4, p)
					al = Vector2(-0.7 + 0.3 * p, 0.0)
					bz = 0.15 * sin(p * PI)
				elif aiming:
					ar.x = -1.0 + sin(_t * 3.0) * 0.1
					al.x = -0.6
			"thrust":
				ar = Vector2(-0.2 + sw * 0.15, -0.1)
				al = Vector2(-0.5 - sw * 0.15, 0.1)
				if attacking:
					var k := sin(p * PI)
					ar.x = -0.5 - 0.5 * k
					al.x = -0.9 * k - 0.4
					bz = 0.3 * k
					tx = 0.18 * k
				elif aiming:
					ar.x = -0.7
					al.x = -0.8
			"lance":
				ar = Vector2(-0.25, -0.1)
				al = Vector2(-0.4, 0.0)
				if attacking:
					var k2 := sin(p * PI)
					ar.x = -0.5 - 0.6 * k2
					bz = 0.25 * k2
					tx = 0.2 * k2
			"sling":
				ar = Vector2(sw * 0.4, 0.0)
				al = Vector2(-sw * 0.4, 0.0)
				if attacking or aiming:
					if attacking and p > 0.65:
						ar.x = -1.2
					else:
						ar.x = -2.3 + sin(_t * 22.0) * 0.5
						ar.y = sin(_t * 22.0 + 1.5) * 0.35
					al.x = -0.4
					ty = 0.2
			"bow":
				ar = Vector2(sw * 0.4, 0.0)
				al = Vector2(-0.2 - sw * 0.2, 0.0)
				if attacking or aiming:
					var draw := clampf(p / 0.7, 0.0, 1.0) if attacking else 0.8
					if attacking and p > 0.75:
						draw = 0.0
					al = Vector2(-1.45, 0.0)
					ar = Vector2(-1.3 - 0.1 * draw, -0.75 * draw)
					ty = 0.25
					hx = 0.0
			"throw":
				ar = Vector2(sw * 0.45, 0.0)
				al = Vector2(-sw * 0.5, 0.0)
				if attacking:
					ar.x = lerpf(-2.9, -0.5, smoothstep(0.0, 1.0, p))
					tx = lerpf(-0.2, 0.35, p)
					al.x = -0.5
			"gun":
				ar = Vector2(-0.55 + sw * 0.1, -0.12)
				al = Vector2(-0.5 - sw * 0.1, 0.45)
				if attacking or aiming:
					var rec := exp(-p * 9.0) if attacking else 0.0
					ar = Vector2(-1.3 - 0.25 * rec, -0.18)
					al = Vector2(-1.3 - 0.1 * rec, 0.6)
					tx = -0.14 * rec
					bz = -0.08 * rec
					ty = 0.1
			"staff":
				ar = Vector2(sw * 0.2 - 0.05, 0.0)
				al = Vector2(-sw * 0.25, 0.0)
				if kind == "predicador" or kind == "misionero" or kind == "capellan":
					al = Vector2(-0.9 + sw * 0.05, 0.3)
					if kind == "predicador":
						ar = Vector2(sw * 0.3, 0.0)
				if aiming:
					ar = Vector2(-2.4 + sin(_t * 4.0) * 0.25, -0.15)
					al = Vector2(-2.4 + sin(_t * 4.0 + 1.0) * 0.25, 0.15)
					tx = -0.12
					hx = -0.15
				elif u.heal_fx_t > 0.0:
					al = Vector2(-1.7 + sin(_t * 5.0) * 0.1, 0.3)
		if carry_on or (cls == "villager" and u.carry > 0.5):
			tx += 0.2
		# --- Aplicar
		var idle_bob := 0.012 * sin(_t * 2.0) if not walking else 0.0
		if rider:
			var g: float = u.anim * 9.0 if walking else 0.0
			var rs := sin(g) if walking else 0.0
			body.position.y = absf(rs) * 0.07 + idle_bob
			body.rotation.x = rs * 0.04
			if horse_legs.size() == 4:
				var offs := [0.0, 0.7, 3.2, 3.9]
				for i in 4:
					horse_legs[i].rotation.x = sin(g + offs[i]) * 0.85 if walking else 0.0
			if horse_tail != null:
				horse_tail.rotation.x = 0.25 + (sin(g * 0.5) * 0.35 if walking else sin(_t * 1.5) * 0.08)
				horse_tail.rotation.z = sin(_t * 1.3) * 0.12
		else:
			for i in legs.size():
				legs[i].rotation.x = sw * 0.75 * (1.0 if i == 0 else -1.0)
			body.position.y = absf(sw) * 0.05 + idle_bob
			body.rotation.x = 0.0
		body.position.z = bz
		torso.rotation = Vector3(tx, ty, 0.0)
		head.rotation.x = hx - tx * 0.5
		arm_r.rotation = Vector3(ar.x, 0.0, ar.y)
		arm_l.rotation = Vector3(al.x, 0.0, al.y)
		if bundle != null:
			var show: bool = u.carry > 0.5 and String(u.carry_type) != ""
			if show:
				var ck := String(u.carry_type)
				if ck != _bundle_key:
					_bundle_key = ck
					bundle.mesh = UnitParts.bundle_mesh(ck)
			bundle.visible = show
