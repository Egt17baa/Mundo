class_name BuildingModel
extends RefCounted
## Modelo 3D PROVISIONAL de los edificios: caja del tamaño del radio con tejado en prisma.
## API estable (la fase B puede sustituir el interior):
##   BuildingModel.build(building) -> Node3D   con el método  refresh(building)  en el nodo devuelto.
##   BuildingModel.build_kind(kind, team, epoch) -> Node3D   modelo terminado (vista previa al colocar).
##   BuildingModel.height_of(kind) -> float   altura en metros (barras de vida).
## `refresh` se llama cuando cambian progress, complete o la época del equipo.

const HEIGHTS := {
	"centro": 5.2, "casa": 3.0, "granja": 1.0, "almacen": 2.8, "cuartel": 4.2,
	"templo": 5.0, "fabrica": 6.0, "torre": 7.5, "establo": 3.6, "taller": 3.8,
}


static func height_of(kind: String) -> float:
	return float(HEIGHTS.get(kind, 3.0))


static func build(b) -> Node3D:
	var rig := Rig.new()
	rig.setup(b.kind, b.team, b.world.epoch(b.team) if b.world != null else 0, b.radius)
	rig.refresh(b)
	return rig


static func build_kind(kind: String, team: int, epoch: int) -> Node3D:
	var rig := Rig.new()
	rig.setup(kind, team, epoch, float(GameData.BUILDINGS[kind]["radius"]))
	rig.set_progress(1.0, true)
	return rig


## Colores de pared y tejado según la época.
static func palette(epoch: int) -> Array:
	if epoch >= 6:
		return [Color(0.74, 0.74, 0.72), Color(0.3, 0.32, 0.35)]
	if epoch == 5:
		return [Color(0.64, 0.32, 0.24), Color(0.26, 0.27, 0.3)]
	if epoch == 4:
		return [Color(0.86, 0.8, 0.66), Color(0.66, 0.28, 0.18)]
	if epoch >= 2:
		return [Color(0.72, 0.72, 0.7), Color(0.35, 0.35, 0.45)]
	return [Color(0.78, 0.68, 0.5), Color(0.55, 0.3, 0.2)]


static func _body_mesh(kind: String, team: int, epoch: int, r_px: float) -> ArrayMesh:
	var key := "b:%s:%d:%d" % [kind, team, epoch]
	return MeshUtil.cached(key, func(st: SurfaceTool):
		var pal := palette(epoch)
		var wall: Color = pal[0]
		var roof: Color = pal[1]
		var tc := Materials.team_color(team)
		var w := r_px / Coords.PX_PER_M * 0.8   # semilado en metros
		var door := Color(0.25, 0.15, 0.08)
		var base_h := 0.8   # cimiento bajo el suelo (el terreno no es del todo llano)
		match kind:
			"centro":
				MeshUtil.box(st, Vector3(0, (3.2 - base_h) * 0.5, 0), Vector3(w * 2.0, 3.2 + base_h, w * 1.7), wall)
				MeshUtil.prism(st, Vector3(0, 3.2 + 0.9, 0), Vector3(w * 2.3, 1.8, w * 1.9), roof)
				for sx in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						MeshUtil.cyl(st, Vector3(sx * w, 2.2, sz * w * 0.85), w * 0.18, 4.4, wall.darkened(0.1))
						MeshUtil.cone(st, Vector3(sx * w, 5.0, sz * w * 0.85), w * 0.24, 1.2, roof.darkened(0.1))
				MeshUtil.box(st, Vector3(0, 0.9, w * 0.86), Vector3(w * 0.45, 1.8, 0.2), door)
				MeshUtil.box(st, Vector3(0, 3.5, w * 0.87), Vector3(w * 1.4, 0.3, 0.12), tc)
			"casa":
				MeshUtil.box(st, Vector3(0, (2.0 - base_h) * 0.5, 0), Vector3(w * 1.9, 2.0 + base_h, w * 1.7), wall)
				MeshUtil.prism(st, Vector3(0, 2.0 + 0.55, 0), Vector3(w * 2.2, 1.1, w * 1.9), roof)
				MeshUtil.box(st, Vector3(0, 0.6, w * 0.86), Vector3(0.5, 1.2, 0.1), door)
				MeshUtil.box(st, Vector3(w * 0.55, 1.3, w * 0.86), Vector3(0.4, 0.4, 0.1), Color(0.3, 0.4, 0.5))
			"granja":
				MeshUtil.box(st, Vector3(0, 0.05, 0), Vector3(w * 2.1, 0.3, w * 1.7), Color(0.45, 0.32, 0.17))
				MeshUtil.box(st, Vector3(0, 0.25, 0), Vector3(w * 1.9, 0.08, w * 0.3), Color(0.55, 0.7, 0.2))
			"almacen":
				MeshUtil.box(st, Vector3(0, (1.9 - base_h) * 0.5, 0), Vector3(w * 2.0, 1.9 + base_h, w * 1.6), wall)
				MeshUtil.box(st, Vector3(0, 2.0, 0), Vector3(w * 2.2, 0.25, w * 1.8), roof)
				MeshUtil.prism(st, Vector3(0, 2.5, 0), Vector3(w * 2.2, 0.8, w * 1.8), roof.lightened(0.05))
				MeshUtil.box(st, Vector3(w * 0.7, 0.4, w * 1.0), Vector3(0.6, 0.6, 0.6), Color(0.55, 0.4, 0.22))
				MeshUtil.box(st, Vector3(-w * 0.5, 0.3, w * 1.05), Vector3(0.5, 0.5, 0.5), Color(0.5, 0.36, 0.2))
				MeshUtil.box(st, Vector3(0, 0.9, w * 0.81), Vector3(w * 0.8, 1.6, 0.1), door)
			"cuartel":
				MeshUtil.box(st, Vector3(0, (2.6 - base_h) * 0.5, 0), Vector3(w * 2.0, 2.6 + base_h, w * 1.6), wall)
				MeshUtil.prism(st, Vector3(0, 2.6 + 0.7, 0), Vector3(w * 2.2, 1.4, w * 1.8), roof)
				MeshUtil.box(st, Vector3(0, 0.9, w * 0.81), Vector3(0.9, 1.8, 0.1), door)
				MeshUtil.box(st, Vector3(-w * 0.55, 1.8, w * 0.82), Vector3(0.5, 0.9, 0.06), tc)
				MeshUtil.box(st, Vector3(w * 0.55, 1.8, w * 0.82), Vector3(0.5, 0.9, 0.06), tc)
				MeshUtil.box(st, Vector3(w * 1.25, 0.9, 0.3), Vector3(0.1, 1.2, 0.1), Color(0.4, 0.28, 0.15))
				MeshUtil.box(st, Vector3(w * 1.25, 1.3, 0.3), Vector3(0.1, 0.1, 0.9), Color(0.4, 0.28, 0.15))
			"templo":
				MeshUtil.box(st, Vector3(0, (0.5 - base_h) * 0.5, 0), Vector3(w * 2.2, 0.5 + base_h, w * 1.9), wall.darkened(0.1))
				MeshUtil.box(st, Vector3(0, 0.55, 0), Vector3(w * 2.0, 0.2, w * 1.7), wall.lightened(0.1))
				MeshUtil.box(st, Vector3(0, 1.9, 0), Vector3(w * 1.4, 2.4, w * 1.1), wall)
				for i in 5:
					var x := (float(i) - 2.0) * w * 0.42
					MeshUtil.cyl(st, Vector3(x, 1.9, w * 0.8), 0.22, 2.4, wall.lightened(0.15))
					MeshUtil.cyl(st, Vector3(x, 1.9, -w * 0.8), 0.22, 2.4, wall.lightened(0.15))
				MeshUtil.prism(st, Vector3(0, 3.6 + 0.5, 0), Vector3(w * 2.1, 1.1, w * 1.8), roof)
				MeshUtil.sph(st, Vector3(0, 4.9, 0), Vector3(0.3, 0.3, 0.3), Color(1.0, 0.85, 0.3))
				MeshUtil.box(st, Vector3(0, 0.9, w * 0.58), Vector3(w * 0.4, 1.7, 0.1), door)
			"fabrica":
				MeshUtil.box(st, Vector3(0, (3.6 - base_h) * 0.5, 0), Vector3(w * 2.2, 3.6 + base_h, w * 1.8), wall.darkened(0.08))
				MeshUtil.prism(st, Vector3(-w * 0.5, 3.6 + 0.6, 0), Vector3(w * 1.1, 1.2, w * 1.9), roof, 0.0)
				MeshUtil.prism(st, Vector3(w * 0.5, 3.6 + 0.6, 0), Vector3(w * 1.1, 1.2, w * 1.9), roof, 0.0)
				MeshUtil.cyl(st, Vector3(w * 0.8, 5.2, -w * 0.5), 0.35, 4.0, Color(0.35, 0.3, 0.28))
				MeshUtil.cyl(st, Vector3(w * 0.2, 5.0, -w * 0.5), 0.3, 3.6, Color(0.35, 0.3, 0.28))
				MeshUtil.box(st, Vector3(0, 1.1, w * 0.91), Vector3(w * 0.9, 2.2, 0.1), door)
				MeshUtil.box(st, Vector3(0, 3.0, w * 0.91), Vector3(w * 1.6, 0.25, 0.1), tc)
			"torre":
				MeshUtil.cyl(st, Vector3(0, (5.2 - base_h) * 0.5, 0), w * 1.1, 5.2 + base_h, wall)
				MeshUtil.cyl(st, Vector3(0, 5.5, 0), w * 1.35, 0.7, wall.darkened(0.12))
				MeshUtil.cone(st, Vector3(0, 6.7, 0), w * 1.4, 1.7, roof)
				MeshUtil.box(st, Vector3(0, 2.0, w * 1.05), Vector3(0.4, 0.9, 0.1), door)
			"establo":
				MeshUtil.box(st, Vector3(0, (2.4 - base_h) * 0.5, 0), Vector3(w * 2.1, 2.4 + base_h, w * 1.5), wall.darkened(0.05))
				MeshUtil.prism(st, Vector3(0, 2.4 + 0.65, 0), Vector3(w * 2.3, 1.3, w * 1.7), roof)
				MeshUtil.box(st, Vector3(0, 0.9, w * 0.76), Vector3(w * 0.8, 1.8, 0.1), door)
				for i in 5:
					MeshUtil.box(st, Vector3((float(i) - 2.0) * w * 0.45, 0.5, w * 1.2), Vector3(0.1, 1.0, 0.1), Color(0.4, 0.28, 0.15))
				MeshUtil.box(st, Vector3(0, 0.8, w * 1.2), Vector3(w * 2.0, 0.08, 0.08), Color(0.4, 0.28, 0.15))
			"taller":
				MeshUtil.box(st, Vector3(0, (2.4 - base_h) * 0.5, -w * 0.3), Vector3(w * 2.0, 2.4 + base_h, w * 1.2), wall)
				MeshUtil.prism(st, Vector3(0, 2.4 + 0.6, -w * 0.3), Vector3(w * 2.2, 1.2, w * 1.4), roof)
				for sx in [-1.0, 1.0]:
					MeshUtil.box(st, Vector3(sx * w * 0.9, 1.4, w * 0.6), Vector3(0.2, 2.8, 0.2), Color(0.4, 0.28, 0.15))
				MeshUtil.box(st, Vector3(0, 2.9, w * 0.6), Vector3(w * 1.9, 0.2, 0.2), Color(0.4, 0.28, 0.15))
				MeshUtil.box(st, Vector3(0, 1.0, w * 0.5), Vector3(0.2, 0.2, 1.4), Color(0.45, 0.3, 0.16), 0.0, Vector3(-0.5, 0, 0))
				MeshUtil.cyl(st, Vector3(-w * 0.4, 0.4, w * 0.5), 0.4, 0.15, Color(0.3, 0.2, 0.12), Vector3(0, 0, PI * 0.5))
			_:
				MeshUtil.box(st, Vector3(0, (2.4 - base_h) * 0.5, 0), Vector3(w * 2.0, 2.4 + base_h, w * 1.8), wall)
				MeshUtil.prism(st, Vector3(0, 2.4 + 0.6, 0), Vector3(w * 2.2, 1.2, w * 2.0), roof)
	)


static func _scaffold_mesh(r_px: float, h: float) -> ArrayMesh:
	return MeshUtil.cached("bs:%d:%d" % [int(r_px), int(h * 10.0)], func(st: SurfaceTool):
		var w := r_px / Coords.PX_PER_M * 0.9
		var wood := Color(0.55, 0.4, 0.22)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(sx * w, h * 0.5, sz * w * 0.85), Vector3(0.14, h, 0.14), wood)
		for i in 3:
			var y := h * (float(i) + 1.0) / 4.0
			MeshUtil.box(st, Vector3(0, y, w * 0.85), Vector3(w * 2.0, 0.1, 0.1), wood)
			MeshUtil.box(st, Vector3(0, y, -w * 0.85), Vector3(w * 2.0, 0.1, 0.1), wood)
			MeshUtil.box(st, Vector3(w, y, 0), Vector3(0.1, 0.1, w * 1.7), wood)
			MeshUtil.box(st, Vector3(-w, y, 0), Vector3(0.1, 0.1, w * 1.7), wood)
	)


static func _flag_mesh(team: int, h: float) -> ArrayMesh:
	return MeshUtil.cached("bf:%d:%d" % [team, int(h * 10.0)], func(st: SurfaceTool):
		MeshUtil.box(st, Vector3(0, h * 0.5, 0), Vector3(0.1, h, 0.1), Color(0.8, 0.8, 0.78))
		MeshUtil.box(st, Vector3(0.55, h - 0.4, 0), Vector3(1.1, 0.7, 0.05), Materials.team_color(team))
	)


class Rig extends Node3D:
	var kind := ""
	var team := 0
	var epoch := 0
	var r_px := 20.0
	var body: MeshInstance3D
	var scaffold: MeshInstance3D
	var flag: MeshInstance3D
	var _complete := true
	var _progress := 1.0

	func setup(k: String, t: int, e: int, r: float) -> void:
		kind = k
		team = t
		epoch = e
		r_px = r
		body = MeshUtil.instance(BuildingModel._body_mesh(kind, team, epoch, r_px))
		add_child(body)
		var h := BuildingModel.height_of(kind)
		scaffold = MeshUtil.instance(BuildingModel._scaffold_mesh(r_px, h * 0.8), false)
		add_child(scaffold)
		var w := r_px / Coords.PX_PER_M * 0.8
		flag = MeshUtil.instance(BuildingModel._flag_mesh(team, 2.2 + h * 0.35), false)
		flag.position = Vector3(w * 0.95, h * 0.62, w * 0.75) if kind != "torre" else Vector3(0, h, 0)
		if kind == "granja":
			flag.position = Vector3(w * 0.9, 0.0, w * 0.7)
		add_child(flag)

	## Estado de obra: altura del cuerpo según el progreso y andamios mientras no está terminado.
	func set_progress(frac: float, complete: bool) -> void:
		_complete = complete
		_progress = frac
		scaffold.visible = not complete
		body.scale = Vector3(1.0, 1.0 if complete else lerpf(0.12, 1.0, clampf(frac, 0.0, 1.0)), 1.0)
		flag.visible = complete or frac > 0.15

	func refresh(b) -> void:
		var ep: int = b.world.epoch(b.team) if b.world != null else 0
		if ep != epoch:
			epoch = ep
			body.mesh = BuildingModel._body_mesh(kind, team, epoch, r_px)
		set_progress(b.progress / maxf(b.build_time, 0.001), b.complete)
