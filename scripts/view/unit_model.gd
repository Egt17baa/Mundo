class_name UnitModel
extends RefCounted
## Modelo 3D PROVISIONAL de las unidades, hecho con primitivas.
## API estable (la fase B puede sustituir el interior sin tocar nada más):
##   UnitModel.build(unit) -> Node3D   con el método  animate(unit, delta)  en el nodo devuelto.
##   UnitModel.height_of(unit) -> float  altura aproximada en metros (para barras de vida).
## El modelo mira hacia +Z; EntityView3D gira el nodo con el rumbo de la unidad.

const SKIN_TONES := [Color(0.96, 0.8, 0.66), Color(0.86, 0.66, 0.5), Color(0.7, 0.5, 0.36), Color(0.55, 0.38, 0.26)]
const PANTS := Color(0.28, 0.24, 0.2)
const IRON := Color(0.6, 0.62, 0.66)
const WOOD := Color(0.45, 0.3, 0.16)
const DARK := Color(0.18, 0.18, 0.2)


## Factor de escala visual según el radio lógico de la unidad.
static func scale_of(u) -> float:
	return u.radius / 10.0 * 1.2


static func height_of(u) -> float:
	var h := 2.1
	if u.cls == "cavalry":
		h = 3.0 if u.epoch_tier < 6 else 2.4
	elif u.cls == "siege":
		h = 2.2
	return h * scale_of(u)


static func build(u) -> Node3D:
	var rig := Rig.new()
	rig.setup(u)
	var s := scale_of(u)
	rig.scale = Vector3(s, s, s)
	return rig


# ---------------------------------------------------------------- Mallas por tipo

static func _skin(u) -> Color:
	return SKIN_TONES[int(u.get_instance_id()) % SKIN_TONES.size()]


## Torso, cabeza y tocado de un humanoide. `y0` desplaza el cuerpo (a caballo).
static func _torso_mesh(u, y0: float, skin: Color) -> ArrayMesh:
	var key := "ut:%s:%d:%d:%d" % [u.kind, u.team, int(y0 * 10.0), SKIN_TONES.find(skin)]
	return MeshUtil.cached(key, func(st: SurfaceTool):
		var team_col := Materials.team_color(u.team)
		var tier: int = u.epoch_tier
		if u.cls == "religious":
			# Túnica larga con capucha.
			var robe := Color(0.92, 0.9, 0.84) if tier < 6 else Color(0.85, 0.85, 0.88)
			MeshUtil.cone(st, Vector3(0, y0 + 0.65, 0), 0.42, 1.3, robe)
			MeshUtil.cyl(st, Vector3(0, y0 + 1.15, 0), 0.26, 0.4, team_col)
			MeshUtil.sph(st, Vector3(0, y0 + 1.58, 0), Vector3(0.22, 0.22, 0.22), skin)
			MeshUtil.sph(st, Vector3(0, y0 + 1.62, -0.03), Vector3(0.25, 0.24, 0.25), robe)
			return
		MeshUtil.box(st, Vector3(0, y0 + 1.05, 0), Vector3(0.5, 0.7, 0.3), team_col)
		MeshUtil.box(st, Vector3(0, y0 + 0.74, 0), Vector3(0.52, 0.1, 0.32), DARK)
		MeshUtil.sph(st, Vector3(0, y0 + 1.6, 0), Vector3(0.19, 0.2, 0.19), skin)
		match u.cls:
			"villager":
				MeshUtil.cyl(st, Vector3(0, y0 + 1.76, 0), 0.34, 0.05, Color(0.82, 0.7, 0.4))
				MeshUtil.cyl(st, Vector3(0, y0 + 1.82, 0), 0.17, 0.12, Color(0.82, 0.7, 0.4))
			"infantry", "spear":
				var hc := IRON if tier < 5 else Color(0.35, 0.4, 0.3)
				MeshUtil.sph(st, Vector3(0, y0 + 1.66, 0), Vector3(0.23, 0.17, 0.23), hc)
				if u.cls == "spear" and tier < 4:
					MeshUtil.cone(st, Vector3(0, y0 + 1.86, 0), 0.07, 0.2, hc)
			"ranged":
				if tier >= 4 and tier < 6:
					MeshUtil.prism(st, Vector3(0, y0 + 1.78, 0), Vector3(0.5, 0.14, 0.34), DARK)
				elif tier >= 6:
					MeshUtil.sph(st, Vector3(0, y0 + 1.66, 0), Vector3(0.23, 0.17, 0.23), Color(0.3, 0.36, 0.28))
				else:
					MeshUtil.sph(st, Vector3(0, y0 + 1.66, 0), Vector3(0.21, 0.14, 0.21), Color(0.4, 0.28, 0.16))
			_:
				MeshUtil.sph(st, Vector3(0, y0 + 1.66, 0), Vector3(0.22, 0.14, 0.22), Color(0.3, 0.2, 0.12))
	)


static func _leg_mesh(u) -> ArrayMesh:
	return MeshUtil.cached("ul:%d" % int(u.epoch_tier >= 5), func(st: SurfaceTool):
		var c := PANTS if u.epoch_tier < 5 else Color(0.3, 0.34, 0.26)
		MeshUtil.box(st, Vector3(0, -0.34, 0), Vector3(0.2, 0.68, 0.22), c)
		MeshUtil.box(st, Vector3(0, -0.7, 0.06), Vector3(0.22, 0.1, 0.34), DARK)
	)


## Brazo que cuelga del hombro (pivote en el origen), con el arma o la herramienta en la mano.
static func _arm_mesh(u, right: bool, skin: Color) -> ArrayMesh:
	var key := "ua:%s:%d:%s:%d" % [u.kind, u.team, right, SKIN_TONES.find(skin)]
	return MeshUtil.cached(key, func(st: SurfaceTool):
		var sleeve := Materials.team_color(u.team) if u.cls != "religious" else Color(0.92, 0.9, 0.84)
		MeshUtil.box(st, Vector3(0, -0.3, 0), Vector3(0.14, 0.6, 0.14), sleeve)
		MeshUtil.sph(st, Vector3(0, -0.64, 0), Vector3(0.09, 0.09, 0.09), skin)
		var tier: int = u.epoch_tier
		var hand := Vector3(0, -0.64, 0.05)
		if not right:
			if (u.cls == "infantry" and tier >= 2 and tier < 6) or (u.cls == "spear" and tier >= 4 and tier < 6):
				MeshUtil.box(st, Vector3(-0.1, -0.5, 0.12), Vector3(0.07, 0.5, 0.42), Materials.team_color(u.team).darkened(0.1))
				MeshUtil.box(st, Vector3(-0.14, -0.5, 0.12), Vector3(0.04, 0.12, 0.12), IRON)
			return
		match u.cls:
			"villager":
				MeshUtil.box(st, hand + Vector3(0, 0.1, 0.15), Vector3(0.05, 0.05, 0.9), WOOD)
				MeshUtil.box(st, hand + Vector3(0, 0.1, 0.62), Vector3(0.05, 0.22, 0.16), IRON)
			"infantry":
				if tier >= 5:
					MeshUtil.box(st, hand + Vector3(0, 0.0, 0.5), Vector3(0.07, 0.1, 1.0), DARK)
					MeshUtil.box(st, hand + Vector3(0, 0.0, 0.95), Vector3(0.03, 0.03, 0.2), IRON)
				elif tier >= 2:
					MeshUtil.box(st, hand + Vector3(0, 0.05, 0.4), Vector3(0.05, 0.1, 0.8), IRON)
					MeshUtil.box(st, hand + Vector3(0, 0.05, 0.02), Vector3(0.05, 0.28, 0.06), Color(0.7, 0.6, 0.2))
				else:
					MeshUtil.box(st, hand + Vector3(0, 0.1, 0.3), Vector3(0.12, 0.12, 0.7), WOOD)
			"spear":
				MeshUtil.box(st, hand + Vector3(0, 0.0, 0.5), Vector3(0.05, 0.05, 2.1), WOOD)
				MeshUtil.cone(st, hand + Vector3(0, 0.0, 1.62), 0.07, 0.3, IRON, Vector3(PI * 0.5, 0, 0))
			"ranged":
				if tier >= 4:
					MeshUtil.box(st, hand + Vector3(0, 0.1, 0.45), Vector3(0.07, 0.1, 1.15), DARK)
					MeshUtil.box(st, hand + Vector3(0, 0.1, 0.0), Vector3(0.08, 0.12, 0.3), WOOD)
				else:
					MeshUtil.box(st, hand + Vector3(0.05, 0.1, 0.25), Vector3(0.05, 0.95, 0.07), WOOD)
			"religious":
				MeshUtil.box(st, hand + Vector3(0, 0.55, 0.05), Vector3(0.06, 1.7, 0.06), WOOD)
				MeshUtil.sph(st, hand + Vector3(0, 1.45, 0.05), Vector3(0.13, 0.13, 0.13), Color(1.0, 0.85, 0.35))
	)


static func _horse_mesh(u) -> ArrayMesh:
	return MeshUtil.cached("uh:%d:%d" % [u.team, int(u.epoch_tier >= 4)], func(st: SurfaceTool):
		var coat := Color(0.45, 0.3, 0.18) if u.epoch_tier < 4 else Color(0.32, 0.22, 0.14)
		MeshUtil.box(st, Vector3(0, 1.0, 0), Vector3(0.56, 0.6, 1.5), coat)
		MeshUtil.box(st, Vector3(0, 1.33, 0.05), Vector3(0.6, 0.06, 0.7), Materials.team_color(u.team))
		MeshUtil.box(st, Vector3(0, 1.45, 0.82), Vector3(0.24, 0.7, 0.3), coat, 0.0, Vector3(-0.5, 0, 0))
		MeshUtil.box(st, Vector3(0, 1.72, 1.08), Vector3(0.22, 0.26, 0.5), coat, 0.0, Vector3(0.35, 0, 0))
		MeshUtil.box(st, Vector3(0, 1.0, -0.85), Vector3(0.1, 0.5, 0.1), Color(0.15, 0.1, 0.07), 0.0, Vector3(0.4, 0, 0))
		if u.epoch_tier >= 3:
			MeshUtil.box(st, Vector3(0, 1.0, 0.0), Vector3(0.62, 0.5, 0.9), IRON.darkened(0.2))
	)


static func _horse_legs(pair_front: bool) -> ArrayMesh:
	return MeshUtil.cached("uhl:%s" % pair_front, func(st: SurfaceTool):
		var c := Color(0.38, 0.25, 0.15)
		MeshUtil.box(st, Vector3(-0.2, -0.35, 0), Vector3(0.14, 0.7, 0.16), c)
		MeshUtil.box(st, Vector3(0.2, -0.35, 0), Vector3(0.14, 0.7, 0.16), c)
	)


static func _tank_mesh(u) -> ArrayMesh:
	return MeshUtil.cached("utk:%d:%d" % [u.team, u.epoch_tier], func(st: SurfaceTool):
		var hull := Color(0.34, 0.4, 0.28) if u.epoch_tier == 6 else Color(0.3, 0.33, 0.38)
		var team_col := Materials.team_color(u.team)
		MeshUtil.box(st, Vector3(0, 0.62, 0), Vector3(1.5, 0.5, 2.6), hull)
		MeshUtil.box(st, Vector3(-0.85, 0.42, 0), Vector3(0.36, 0.55, 2.8), DARK)
		MeshUtil.box(st, Vector3(0.85, 0.42, 0), Vector3(0.36, 0.55, 2.8), DARK)
		MeshUtil.box(st, Vector3(0, 0.89, -0.9), Vector3(1.1, 0.06, 0.7), team_col)
		MeshUtil.box(st, Vector3(0, 1.15, -0.1), Vector3(1.0, 0.45, 1.2), hull.lightened(0.05))
		MeshUtil.box(st, Vector3(0, 1.4, -0.1), Vector3(0.6, 0.06, 0.6), team_col)
	)


static func _barrel_mesh(length: float, thick: float, col: Color) -> ArrayMesh:
	return MeshUtil.cached("ub:%d:%d" % [int(length * 10.0), int(thick * 100.0)], func(st: SurfaceTool):
		MeshUtil.cyl(st, Vector3(0, 0, length * 0.5), thick, length, col, Vector3(PI * 0.5, 0, 0))
	)


static func _catapult_base(u) -> ArrayMesh:
	return MeshUtil.cached("ucp:%d" % u.team, func(st: SurfaceTool):
		MeshUtil.box(st, Vector3(0, 0.55, 0), Vector3(1.3, 0.25, 2.0), WOOD)
		MeshUtil.box(st, Vector3(-0.6, 0.95, 0.0), Vector3(0.12, 0.7, 0.12), WOOD.darkened(0.2))
		MeshUtil.box(st, Vector3(0.6, 0.95, 0.0), Vector3(0.12, 0.7, 0.12), WOOD.darkened(0.2))
		for sx in [-0.75, 0.75]:
			for sz in [-0.7, 0.7]:
				MeshUtil.cyl(st, Vector3(sx, 0.42, sz), 0.42, 0.14, WOOD.darkened(0.3), Vector3(0, 0, PI * 0.5))
		MeshUtil.box(st, Vector3(0, 1.45, -0.9), Vector3(0.04, 0.8, 0.04), Color(0.85, 0.85, 0.85))
		MeshUtil.box(st, Vector3(0, 1.65, -0.9), Vector3(0.04, 0.3, 0.5), Materials.team_color(u.team))
	)


static func _catapult_arm() -> ArrayMesh:
	return MeshUtil.cached("uca", func(st: SurfaceTool):
		MeshUtil.box(st, Vector3(0, 0.0, -0.5), Vector3(0.14, 0.14, 1.5), WOOD.lightened(0.1))
		MeshUtil.sph(st, Vector3(0, 0.1, -1.25), Vector3(0.28, 0.2, 0.28), Color(0.5, 0.45, 0.4))
	)


static func _cannon_carriage(u) -> ArrayMesh:
	return MeshUtil.cached("ucc:%d" % u.team, func(st: SurfaceTool):
		MeshUtil.box(st, Vector3(0, 0.55, -0.1), Vector3(0.8, 0.22, 1.7), WOOD)
		for sx in [-0.5, 0.5]:
			MeshUtil.cyl(st, Vector3(sx, 0.5, 0.1), 0.5, 0.12, WOOD.darkened(0.25), Vector3(0, 0, PI * 0.5))
		MeshUtil.box(st, Vector3(0, 0.8, -0.9), Vector3(0.4, 0.05, 0.4), Materials.team_color(u.team))
	)


# ---------------------------------------------------------------- Nodo animado

class Rig extends Node3D:
	var kind_cls := ""
	var tier := 0
	var legs: Array = []
	var arm_r: Node3D
	var arm_l: Node3D
	var body: Node3D
	var swing_arm: Node3D
	var barrel: Node3D
	var tracks := false
	var siege_cannon := false
	var rider := false
	var _t := 0.0
	var _walk := 0.0

	func setup(u) -> void:
		kind_cls = u.cls
		tier = u.epoch_tier
		var skin := UnitModel._skin(u)
		body = Node3D.new()
		add_child(body)
		if u.cls == "siege":
			_build_siege(u)
		elif u.cls == "cavalry" and tier >= 6:
			_build_tank(u)
		else:
			rider = u.cls == "cavalry"
			var y0 := 0.55 if rider else 0.0
			if rider:
				_build_horse(u)
			body.add_child(MeshUtil.instance(UnitModel._torso_mesh(u, y0, skin)))
			if not rider and u.cls != "religious":
				for sx in [-0.14, 0.14]:
					var hip := Node3D.new()
					hip.position = Vector3(sx, 0.72, 0)
					hip.add_child(MeshUtil.instance(UnitModel._leg_mesh(u)))
					body.add_child(hip)
					legs.append(hip)
			arm_r = _arm(u, true, skin, 0.33, y0)
			arm_l = _arm(u, false, skin, -0.33, y0)

	func _arm(u, right: bool, skin: Color, sx: float, y0: float) -> Node3D:
		var pivot := Node3D.new()
		pivot.position = Vector3(sx, y0 + 1.33, 0)
		pivot.add_child(MeshUtil.instance(UnitModel._arm_mesh(u, right, skin)))
		body.add_child(pivot)
		return pivot

	func _build_horse(u) -> void:
		body.add_child(MeshUtil.instance(UnitModel._horse_mesh(u)))
		for front in [true, false]:
			var hip := Node3D.new()
			hip.position = Vector3(0, 0.7, 0.55 if front else -0.55)
			hip.add_child(MeshUtil.instance(UnitModel._horse_legs(front)))
			body.add_child(hip)
			legs.append(hip)

	func _build_tank(u) -> void:
		tracks = true
		body.add_child(MeshUtil.instance(UnitModel._tank_mesh(u)))
		barrel = Node3D.new()
		barrel.position = Vector3(0, 1.2, 0.4)
		barrel.add_child(MeshUtil.instance(UnitModel._barrel_mesh(2.0, 0.09, UnitModel.DARK)))
		body.add_child(barrel)

	func _build_siege(u) -> void:
		if tier >= 4:
			siege_cannon = true
			body.add_child(MeshUtil.instance(UnitModel._cannon_carriage(u)))
			barrel = Node3D.new()
			barrel.position = Vector3(0, 0.95, -0.2)
			barrel.rotation.x = -0.18
			var col := Color(0.5, 0.36, 0.2) if tier < 5 else Color(0.28, 0.3, 0.32)
			barrel.add_child(MeshUtil.instance(UnitModel._barrel_mesh(1.7, 0.2 if tier < 7 else 0.15, col)))
			body.add_child(barrel)
		else:
			body.add_child(MeshUtil.instance(UnitModel._catapult_base(u)))
			swing_arm = Node3D.new()
			swing_arm.position = Vector3(0, 1.25, 0.0)
			swing_arm.rotation.x = 0.6
			swing_arm.add_child(MeshUtil.instance(UnitModel._catapult_arm()))
			body.add_child(swing_arm)

	func animate(u, delta: float) -> void:
		_t += delta
		var attacking: float = clampf(u.attack_anim / 0.3, 0.0, 1.0)
		if kind_cls == "siege":
			if swing_arm != null:
				swing_arm.rotation.x = lerpf(0.6, -1.0, sin(attacking * PI))
			if barrel != null:
				barrel.position.z = -0.2 - 0.3 * attacking
			return
		if tracks:
			if barrel != null:
				barrel.position.z = 0.4 - 0.35 * attacking
			body.position.y = sin(_t * 18.0) * 0.012 if u.is_walking else 0.0
			return
		var walking: bool = u.is_walking
		var sw := 0.0
		if walking:
			_walk = u.anim * (11.0 if not rider else 14.0)
			sw = sin(_walk)
		var working: bool = (u.state == Unit.State.GATHER or u.state == Unit.State.BUILD) and not walking
		if rider:
			for i in legs.size():
				legs[i].rotation.x = sw * 0.7 * (1.0 if i == 0 else -1.0)
			body.position.y = absf(sw) * 0.06
			arm_l.rotation.x = 0.4
			arm_r.rotation.x = -0.4 - attacking * 1.2
			return
		for i in legs.size():
			legs[i].rotation.x = sw * 0.7 * (1.0 if i == 0 else -1.0)
		body.position.y = absf(sw) * 0.05 + (sin(_t * 2.0) * 0.012 if not walking else 0.0)
		arm_l.rotation.x = -sw * 0.6
		arm_r.rotation.x = sw * 0.6
		if attacking > 0.0:
			arm_r.rotation.x = -2.2 + (1.0 - attacking) * 1.8
		elif working:
			arm_r.rotation.x = -0.9 + sin(_t * 9.0) * 0.8
			body.rotation.x = 0.1 + sin(_t * 9.0) * 0.04
		elif kind_cls == "religious" and u.state == Unit.State.ATTACK:
			arm_r.rotation.x = -2.6 + sin(_t * 4.0) * 0.2
			arm_l.rotation.x = -2.6 + sin(_t * 4.0 + 1.0) * 0.2
		if not working:
			body.rotation.x = 0.0
