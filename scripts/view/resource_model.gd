class_name ResourceModel
extends RefCounted
## Modelo 3D PROVISIONAL de los recursos: árbol, arbusto de bayas, roca, oro y granja plana.
## API estable (la fase B puede sustituir el interior):
##   ResourceModel.build(res) -> Node3D   con el método  refresh(res)  en el nodo devuelto.
## `refresh` se llama cuando cambia la cantidad restante.

const GREENS := [Color(0.16, 0.45, 0.18), Color(0.2, 0.52, 0.22), Color(0.12, 0.38, 0.17)]
const TRUNK := Color(0.4, 0.26, 0.12)


static func build(res) -> Node3D:
	var rig := Rig.new()
	rig.setup(res)
	rig.refresh(res)
	return rig


static func height_of(res) -> float:
	match res.res_type:
		"wood":
			return 4.5
		"food":
			return 1.2
	return 2.0


static func _tree_mesh(variant: int) -> ArrayMesh:
	return MeshUtil.cached("rt:%d" % variant, func(st: SurfaceTool):
		var g: Color = GREENS[variant]
		MeshUtil.cyl(st, Vector3(0, 0.9, 0), 0.2, 1.8, TRUNK)
		if variant == 2:
			MeshUtil.cone(st, Vector3(0, 2.0, 0), 1.15, 2.0, g)
			MeshUtil.cone(st, Vector3(0, 3.1, 0), 0.9, 1.7, g.lightened(0.06))
			MeshUtil.cone(st, Vector3(0, 4.1, 0), 0.6, 1.4, g.lightened(0.12))
		else:
			MeshUtil.sph(st, Vector3(0, 2.6, 0), Vector3(1.3, 1.15, 1.3), g)
			MeshUtil.sph(st, Vector3(-0.5, 3.2, 0.2), Vector3(0.85, 0.75, 0.85), g.lightened(0.12))
			MeshUtil.sph(st, Vector3(0.55, 2.3, -0.3), Vector3(0.8, 0.7, 0.8), g.darkened(0.08))
	)


static func _bush_mesh(berries: int) -> ArrayMesh:
	return MeshUtil.cached("rb:%d" % berries, func(st: SurfaceTool):
		MeshUtil.sph(st, Vector3(0, 0.4, 0), Vector3(0.8, 0.5, 0.8), Color(0.2, 0.45, 0.18))
		MeshUtil.sph(st, Vector3(-0.3, 0.6, 0.1), Vector3(0.5, 0.4, 0.5), Color(0.25, 0.55, 0.22))
		for i in berries:
			var a := float(i) * 1.1
			MeshUtil.sph(st, Vector3(cos(a) * 0.6, 0.55 + 0.1 * float(i % 2), sin(a) * 0.6), Vector3(0.1, 0.1, 0.1), Color(0.85, 0.12, 0.2))
	)


static func _rock_mesh(gold: bool) -> ArrayMesh:
	return MeshUtil.cached("rr:%s" % gold, func(st: SurfaceTool):
		var base := Color(0.55, 0.55, 0.58) if not gold else Color(0.55, 0.47, 0.25)
		var shine := Color(0.74, 0.74, 0.78) if not gold else Color(1.0, 0.82, 0.22)
		MeshUtil.sph(st, Vector3(0, 0.55, 0), Vector3(1.0, 0.8, 0.9), base)
		MeshUtil.sph(st, Vector3(0.6, 0.35, 0.3), Vector3(0.6, 0.45, 0.55), base.darkened(0.1))
		MeshUtil.sph(st, Vector3(-0.35, 1.0, -0.1), Vector3(0.5, 0.4, 0.5), shine)
		if gold:
			MeshUtil.sph(st, Vector3(0.3, 0.95, 0.4), Vector3(0.3, 0.25, 0.3), shine)
			MeshUtil.sph(st, Vector3(-0.7, 0.4, 0.5), Vector3(0.28, 0.22, 0.28), shine)
	)


static func _farm_mesh(step: int, team: int) -> ArrayMesh:
	return MeshUtil.cached("rf:%d:%d" % [step, team], func(st: SurfaceTool):
		var growth := 1.0 - float(step) / 3.0
		var crop := Color(0.55, 0.7, 0.2).lerp(Color(0.85, 0.75, 0.25), 1.0 - growth)
		MeshUtil.box(st, Vector3(0, 0.0, 0), Vector3(3.3, 0.3, 2.6), Color(0.45, 0.32, 0.17))
		for i in 6:
			var z := -1.0 + float(i) * 0.4
			MeshUtil.box(st, Vector3(0, 0.2 + 0.1 * growth, z), Vector3(3.0, 0.1 + 0.35 * growth, 0.16), crop)
		var border := Materials.team_color(team).darkened(0.2) if team >= 0 else Color(0.3, 0.2, 0.1)
		MeshUtil.box(st, Vector3(0, 0.1, 1.3), Vector3(3.3, 0.2, 0.1), border)
		MeshUtil.box(st, Vector3(0, 0.1, -1.3), Vector3(3.3, 0.2, 0.1), border)
		MeshUtil.box(st, Vector3(1.65, 0.1, 0), Vector3(0.1, 0.2, 2.6), border)
		MeshUtil.box(st, Vector3(-1.65, 0.1, 0), Vector3(0.1, 0.2, 2.6), border)
	)


class Rig extends Node3D:
	var mi: MeshInstance3D
	var res_type := ""
	var is_farm := false
	var variant := 0
	var _step := -1
	var _team := -1

	func setup(r) -> void:
		res_type = r.res_type
		is_farm = r.is_farm
		variant = r.variant
		_team = r.team
		mi = MeshUtil.instance(null)
		add_child(mi)
		rotation.y = float(int(r.get_instance_id()) % 628) / 100.0
		if is_farm:
			rotation.y = 0.0

	func refresh(r) -> void:
		var frac := clampf(r.amount / maxf(r.max_amount, 1.0), 0.0, 1.0)
		if is_farm:
			var step := clampi(int((1.0 - frac) * 3.99), 0, 3)
			if step != _step:
				_step = step
				mi.mesh = ResourceModel._farm_mesh(step, _team)
			return
		match res_type:
			"wood":
				if _step < 0:
					_step = 0
					mi.mesh = ResourceModel._tree_mesh(variant)
				var s := 0.6 + 0.4 * frac
				scale = Vector3(s, s, s)
			"food":
				var berries := int(ceil(6.0 * frac))
				if berries != _step:
					_step = berries
					mi.mesh = ResourceModel._bush_mesh(berries)
			_:
				if _step < 0:
					_step = 0
					mi.mesh = ResourceModel._rock_mesh(res_type == "gold")
				var s2 := 0.6 + 0.4 * frac
				scale = Vector3(s2, s2, s2)
