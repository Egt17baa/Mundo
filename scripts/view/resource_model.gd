class_name ResourceModel
extends RefCounted
## Modelo 3D de los recursos: árboles (pino, roble, abedul y árbol otoñal), arbusto de bayas con frutos,
## rocas de piedra, vetas de oro con brillo metálico y granjas con surcos y cultivo que crece.
## API estable:
##   ResourceModel.build(res) -> Node3D   con el método  refresh(res)  en el nodo devuelto.
##   ResourceModel.height_of(res) -> float
## `refresh` se llama cuando cambia la cantidad restante: el recurso se encoge según lo que queda.
## Las mallas están cacheadas y compartidas entre todas las instancias del mismo tipo.

const TRUNK := Color(0.48, 0.33, 0.18)
const VARIANTS := 4


static func build(res) -> Node3D:
	var rig := Rig.new()
	rig.setup(res)
	rig.refresh(res)
	return rig


static var _fish_spot: PlaneMesh


static func _fish_spot_mesh() -> PlaneMesh:
	if _fish_spot == null:
		_fish_spot = PlaneMesh.new()
		_fish_spot.size = Vector2(1.0, 1.0)
	return _fish_spot


## Un pez pequeño (cuerpo, cola y aleta) mirando a +Z.
static func _fish_parts(st: SurfaceTool, off: Vector3, sc: float, col: Color) -> void:
	MeshUtil.shape(st, "lowsph", off + Vector3(0, 0, 0) * sc, Vector3(0.1, 0.12, 0.34) * sc, col)
	MeshUtil.shape(st, "pyr", off + Vector3(0, 0, -0.26 * sc), Vector3(0.02, 0.16, 0.16) * sc, col.darkened(0.15), 0.0, Vector3(-PI * 0.5, 0, 0))
	MeshUtil.shape(st, "pyr", off + Vector3(0, 0.1 * sc, 0.0), Vector3(0.02, 0.08, 0.12) * sc, col.darkened(0.2))


static func _fish_mesh() -> ArrayMesh:
	return MeshUtil.cached("rfish:one", func(st: SurfaceTool):
		_fish_parts(st, Vector3.ZERO, 1.3, Color(0.62, 0.7, 0.78)))


static func _fish_school_mesh() -> ArrayMesh:
	return MeshUtil.cached("rfish:school", func(st: SurfaceTool):
		for i in 7:
			var a := float(i) * TAU / 7.0
			var rr := 0.9 + 0.5 * float(i % 3)
			var tilt := Vector3(0, 0, 0)
			MeshUtil.shape(st, "lowsph", Vector3(cos(a) * rr, 0.05 * float(i % 2), sin(a) * rr), Vector3(0.12, 0.14, 0.4), Color(0.12, 0.2, 0.26), -a, tilt)
			MeshUtil.shape(st, "pyr", Vector3(cos(a) * rr - sin(a) * 0.0, 0.05 * float(i % 2), sin(a) * rr), Vector3(0.02, 0.18, 0.18), Color(0.1, 0.16, 0.2), -a, Vector3(-PI * 0.5, 0, 0)))


static func release() -> void:
	_fish_spot = null


static func height_of(res) -> float:
	match res.res_type:
		"wood":
			return 5.0
		"food":
			return 1.2
	return 2.0


## Copa irregular: `n` masas facetadas repartidas en un casquete (las de arriba, más claras; las de abajo, más oscuras).
static func _canopy(st: SurfaceTool, c: Vector3, rx: float, ry: float, n: int, col: Color, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in n:
		var a := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * rx * 0.62
		var up := rng.randf()
		var p := c + Vector3(cos(a) * rr, (up - 0.35) * ry * 0.9, sin(a) * rr)
		var k := rng.randf_range(0.5, 0.78)
		var sz := Vector3(rx * k, ry * k * 0.86, rx * k)
		var shade := col.lightened(0.2 * (up - 0.4)) if up > 0.4 else col.darkened(0.2 * (0.4 - up))
		MeshUtil.shape(st, "lowsph", p, sz, shade.lerp(Color(0.75, 0.8, 0.3), rng.randf() * 0.1), rng.randf() * TAU)


## Rama que sale del tronco hacia `ang` con inclinación `tilt`.
static func _branch(st: SurfaceTool, base: Vector3, ang: float, tilt: float, length: float, r: float, col: Color) -> Vector3:
	var bs := Basis(Vector3.UP, ang) * Basis(Vector3.BACK, tilt)
	var center := base + bs * Vector3(0, length * 0.5, 0)
	MeshUtil.part(st, "taper", Transform3D(bs * Basis.from_scale(Vector3(r * 2.0, length, r * 2.0)), center), col)
	return base + bs * Vector3(0, length, 0)


static func _tree_mesh(variant: int) -> ArrayMesh:
	return MeshUtil.cached("rt:%d" % variant, func(st: SurfaceTool):
		match variant:
			0:   # pino: tronco alto y cinco pisos de ramas que caen, cada uno algo distinto
				var g := Color(0.16, 0.38, 0.24)
				MeshUtil.shape(st, "taper", Vector3(0, 1.3, 0), Vector3(0.42, 2.6, 0.42), TRUNK.darkened(0.15))
				MeshUtil.shape(st, "taper", Vector3(0, 0.25, 0), Vector3(0.7, 0.5, 0.7), TRUNK.darkened(0.2))   # raíz ensanchada
				for i in 6:
					var f := float(i) / 5.0
					var rr := lerpf(1.55, 0.35, f) * (1.0 + 0.08 * sin(float(i) * 2.3))
					var y := 1.5 + float(i) * 0.82
					MeshUtil.shape(st, "cone6", Vector3(0, y, 0), Vector3(rr * 2.0, 1.25 - 0.1 * f, rr * 2.0), g.lightened(0.14 * f).darkened(0.06 * float(i % 2)), float(i) * 0.9)
				MeshUtil.shape(st, "cone6", Vector3(0, 6.5, 0), Vector3(0.35, 1.0, 0.35), g.lightened(0.2))
			1:   # roble: tronco con raíces, dos ramas gruesas y copa de masas irregulares
				MeshUtil.shape(st, "taper", Vector3(0, 0.9, 0), Vector3(0.62, 1.8, 0.62), TRUNK)
				MeshUtil.shape(st, "taper", Vector3(0, 0.22, 0), Vector3(1.0, 0.45, 1.0), TRUNK.darkened(0.12))
				for i in 3:
					var ra := float(i) * 2.1 + 0.4
					_branch(st, Vector3(cos(ra) * 0.32, 0.18, sin(ra) * 0.32), ra, 1.2, 0.7, 0.1, TRUNK.darkened(0.1))
				var e1 := _branch(st, Vector3(0, 1.6, 0), 0.5, 0.75, 1.5, 0.2, TRUNK)
				var e2 := _branch(st, Vector3(0, 1.4, 0), 3.4, 0.9, 1.3, 0.17, TRUNK)
				var g1 := Color(0.3, 0.48, 0.2)
				_canopy(st, Vector3(0, 3.5, 0), 2.1, 1.9, 9, g1, 11)
				_canopy(st, e1 + Vector3(0, 0.5, 0), 1.1, 1.0, 3, g1.lightened(0.05), 12)
				_canopy(st, e2 + Vector3(0, 0.5, 0), 1.0, 0.9, 3, g1.darkened(0.04), 13)
			2:   # abedul: tronco claro y fino con marcas, copa alta y ligera
				var g2 := Color(0.46, 0.6, 0.28)
				MeshUtil.shape(st, "taper", Vector3(0, 1.7, 0), Vector3(0.3, 3.4, 0.3), Color(0.86, 0.84, 0.76))
				for i in 6:
					MeshUtil.box(st, Vector3(0, 0.5 + float(i) * 0.55, 0.0), Vector3(0.32, 0.06, 0.32), Color(0.22, 0.2, 0.18), float(i) * 0.7)
				var e3 := _branch(st, Vector3(0, 2.4, 0), 1.0, 0.55, 1.2, 0.08, Color(0.8, 0.78, 0.7))
				_canopy(st, Vector3(0, 4.3, 0), 1.5, 2.6, 8, g2, 21)
				_canopy(st, e3 + Vector3(0, 0.4, 0), 0.8, 0.9, 2, g2.lightened(0.06), 22)
			_:   # árbol otoñal: copa ocre y dorada
				var g3 := Color(0.72, 0.52, 0.18)
				MeshUtil.shape(st, "taper", Vector3(0, 1.0, 0), Vector3(0.55, 2.0, 0.55), TRUNK.darkened(0.12))
				MeshUtil.shape(st, "taper", Vector3(0, 0.2, 0), Vector3(0.9, 0.4, 0.9), TRUNK.darkened(0.2))
				var e4 := _branch(st, Vector3(0, 1.7, 0), 2.0, 0.8, 1.4, 0.16, TRUNK.darkened(0.1))
				_canopy(st, Vector3(0, 3.3, 0), 2.0, 1.8, 8, g3, 31)
				_canopy(st, Vector3(-0.6, 3.6, 0.3), 1.4, 1.3, 3, Color(0.78, 0.36, 0.14), 32)
				_canopy(st, e4 + Vector3(0, 0.4, 0), 0.9, 0.8, 2, g3.lightened(0.1), 33)
	)


static func _bush_mesh(berries: int) -> ArrayMesh:
	return MeshUtil.cached("rb:%d" % berries, func(st: SurfaceTool):
		var g := Color(0.28, 0.46, 0.2)
		MeshUtil.shape(st, "lowsph", Vector3(0, 0.42, 0), Vector3(1.6, 0.95, 1.5), g)
		MeshUtil.shape(st, "lowsph", Vector3(-0.5, 0.55, 0.2), Vector3(1.0, 0.8, 1.0), g.lightened(0.12))
		MeshUtil.shape(st, "lowsph", Vector3(0.5, 0.5, -0.2), Vector3(0.95, 0.75, 0.95), g.darkened(0.08))
		for i in berries:
			var a := float(i) * 1.05 + 0.3
			var rr := 0.45 + 0.12 * float(i % 2)
			MeshUtil.sph(st, Vector3(cos(a) * rr, 0.62 + 0.14 * float(i % 3), sin(a) * rr), Vector3(0.13, 0.13, 0.13), Color(0.82, 0.1, 0.22))
		for i in mini(berries, 3):   # bayas más claras en la parte alta
			var a2 := float(i) * 2.1 + 1.0
			MeshUtil.sph(st, Vector3(cos(a2) * 0.25, 0.98, sin(a2) * 0.25), Vector3(0.11, 0.11, 0.11), Color(0.92, 0.28, 0.35))
	)


static func _rock_mesh(gold: bool) -> ArrayMesh:
	return MeshUtil.cached("rr:%s" % gold, func(st: SurfaceTool):
		var base := Color(0.56, 0.55, 0.53) if not gold else Color(0.5, 0.44, 0.34)
		MeshUtil.shape(st, "lowsph", Vector3(0, 0.6, 0), Vector3(2.2, 1.6, 2.0), base, 0.4)
		MeshUtil.shape(st, "lowsph", Vector3(0.95, 0.4, 0.5), Vector3(1.4, 1.0, 1.3), base.darkened(0.12), 1.1)
		MeshUtil.shape(st, "lowsph", Vector3(-0.8, 0.5, -0.4), Vector3(1.3, 1.1, 1.2), base.lightened(0.08), 2.0)
		MeshUtil.shape(st, "hex", Vector3(-0.2, 1.3, 0.1), Vector3(0.9, 0.8, 0.8), base.lightened(0.16), 0.3, Vector3(0.15, 0, 0.2))
		if not gold:
			MeshUtil.shape(st, "lowsph", Vector3(0.2, 1.05, 0.7), Vector3(0.7, 0.35, 0.6), Color(0.38, 0.5, 0.28))   # musgo
	)


## Pepitas y vetas de oro (se dibujan con material metálico).
static func _nugget_mesh() -> ArrayMesh:
	return MeshUtil.cached("rg:nug", func(st: SurfaceTool):
		var gold := Color(1.0, 0.82, 0.25)
		MeshUtil.shape(st, "pyr", Vector3(-0.2, 1.55, 0.1), Vector3(0.55, 0.7, 0.55), gold.lightened(0.1), 0.5, Vector3(0.1, 0, 0.1))
		MeshUtil.shape(st, "lowsph", Vector3(0.45, 1.1, 0.65), Vector3(0.7, 0.5, 0.6), gold, 0.8)
		MeshUtil.shape(st, "lowsph", Vector3(-0.9, 0.7, 0.35), Vector3(0.55, 0.45, 0.5), gold.darkened(0.06), 1.4)
		MeshUtil.shape(st, "pyr", Vector3(1.0, 0.6, 0.0), Vector3(0.5, 0.6, 0.5), gold.lightened(0.05), 0.2, Vector3(0, 0, -0.5))
		MeshUtil.shape(st, "lowsph", Vector3(0.1, 0.45, 0.95), Vector3(0.45, 0.35, 0.4), gold.lightened(0.15), 0.0)
	)


static func _farm_mesh(step: int, team: int) -> ArrayMesh:
	return MeshUtil.cached("rf:%d:%d" % [step, team], func(st: SurfaceTool):
		var growth := 1.0 - float(step) / 3.0   # 1 = cultivo pleno, 0 = agotado
		var soil := Color(0.42, 0.3, 0.17)
		var soil2 := Color(0.34, 0.24, 0.13)
		MeshUtil.box(st, Vector3(0, 0.0, 0), Vector3(3.5, 0.3, 2.8), soil)
		var crop := Color(0.45, 0.62, 0.2).lerp(Color(0.86, 0.72, 0.28), 1.0 - growth * 0.6)
		var rows := 6
		for i in rows:
			var z := -1.05 + float(i) * 0.42
			# Surco (tierra removida) y caballón con las plantas.
			MeshUtil.box(st, Vector3(0, 0.17, z + 0.2), Vector3(3.1, 0.06, 0.16), soil2)
			MeshUtil.box(st, Vector3(0, 0.19, z), Vector3(3.1, 0.1, 0.22), soil.lightened(0.1))
			if growth > 0.05:
				for j in 9:
					var x := -1.4 + float(j) * 0.35
					var hh := 0.12 + 0.55 * growth * (0.85 + 0.15 * float((i * 3 + j) % 3))
					MeshUtil.shape(st, "pyr", Vector3(x, 0.22 + hh * 0.5, z), Vector3(0.2, hh, 0.2), crop.lightened(0.05 * float((i + j) % 3)))
					if growth > 0.7 and (i + j) % 2 == 0:   # espigas maduras
						MeshUtil.sph(st, Vector3(x, 0.26 + hh, z), Vector3(0.07, 0.12, 0.07), Color(0.95, 0.8, 0.3))
		var border := Materials.team_color(team).darkened(0.2) if team >= 0 else Color(0.35, 0.24, 0.12)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				MeshUtil.box(st, Vector3(sx * 1.72, 0.35, sz * 1.37), Vector3(0.12, 0.7, 0.12), Color(0.45, 0.32, 0.18))
				MeshUtil.box(st, Vector3(sx * 1.72, 0.7, sz * 1.37), Vector3(0.16, 0.06, 0.16), border)
		MeshUtil.box(st, Vector3(0, 0.45, 1.37), Vector3(3.4, 0.06, 0.07), Color(0.45, 0.32, 0.18))
		MeshUtil.box(st, Vector3(0, 0.45, -1.37), Vector3(3.4, 0.06, 0.07), Color(0.45, 0.32, 0.18))
		MeshUtil.box(st, Vector3(1.72, 0.45, 0), Vector3(0.07, 0.06, 2.7), Color(0.45, 0.32, 0.18))
		MeshUtil.box(st, Vector3(-1.72, 0.45, 0), Vector3(0.07, 0.06, 2.7), Color(0.45, 0.32, 0.18))
	)


class Rig extends Node3D:
	var mi: MeshInstance3D
	var mi2: MeshInstance3D   # pepitas de oro
	var res_type := ""
	var is_farm := false
	var variant := 0
	var _step := -1
	var _team := -1
	var _base := 1.0

	var is_fish := false
	var spot: MeshInstance3D     # mancha con burbujas
	var school: Node3D           # peces bajo la superficie, dando vueltas
	var jumper: MeshInstance3D   # pez que salta de vez en cuando
	var _ft := 0.0
	var _jump_t := -1.0
	var _next_jump := 2.0

	func _setup_fish(h: int) -> void:
		is_fish = true
		rotation.y = 0.0
		_ft = float(h % 100) * 0.1
		_next_jump = 1.0 + float(h % 7)
		spot = MeshInstance3D.new()
		spot.mesh = ResourceModel._fish_spot_mesh()
		spot.material_override = Materials.water_fx(2)
		spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spot.position.y = 0.04
		add_child(spot)
		school = Node3D.new()
		school.position.y = -0.3
		school.add_child(MeshUtil.instance(ResourceModel._fish_school_mesh(), false))
		add_child(school)
		jumper = MeshUtil.instance(ResourceModel._fish_mesh(), false)
		jumper.visible = false
		add_child(jumper)
		set_process(true)

	func _process(delta: float) -> void:
		if not is_fish or not is_visible_in_tree():
			return
		_ft += delta
		school.rotation.y = _ft * 0.35
		school.position.y = -0.3 + sin(_ft * 0.8) * 0.05
		if _jump_t < 0.0:
			_next_jump -= delta
			if _next_jump <= 0.0:
				_jump_t = 0.0
				var a := fmod(_ft * 7.31, TAU)
				jumper.position = Vector3(cos(a) * 1.4, -0.1, sin(a) * 1.4)
				jumper.rotation.y = a + PI * 0.5
		else:
			_jump_t += delta
			var k := _jump_t / 0.7
			if k >= 1.0:
				_jump_t = -1.0
				_next_jump = 3.0 + fmod(_ft * 3.7, 6.0)
				jumper.visible = false
			else:
				jumper.visible = true
				jumper.position.y = -0.1 + 1.0 * sin(PI * k)
				jumper.rotation.x = lerpf(-0.9, 0.9, k)

	func setup(r) -> void:
		res_type = r.res_type
		is_farm = r.is_farm
		if r.is_fish:
			_setup_fish(int(r.get_instance_id()))
			return
		var h := int(r.get_instance_id())
		variant = (r.variant + (h >> 4)) % ResourceModel.VARIANTS
		_team = r.team
		mi = MeshUtil.instance(null)
		add_child(mi)
		rotation.y = float(h % 628) / 100.0
		_base = 0.88 + 0.04 * float((h >> 2) % 7)
		if is_farm:
			rotation.y = 0.0
			_base = 1.0
		elif res_type == "gold":
			mi2 = MeshInstance3D.new()
			mi2.mesh = ResourceModel._nugget_mesh()
			mi2.material_override = Materials.metal(Color(1.0, 0.8, 0.22), 0.45)
			add_child(mi2)

	func refresh(r) -> void:
		var frac := clampf(r.amount / maxf(r.max_amount, 1.0), 0.0, 1.0)
		if is_fish:
			var sf := 0.7 + 0.3 * frac
			if spot != null:
				spot.scale = Vector3(6.0 * sf, 1.0, 6.0 * sf)
			return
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
				var s := _base * (0.55 + 0.45 * frac)
				scale = Vector3(s, s, s)
			"food":
				var berries := int(ceil(6.0 * frac))
				if berries != _step:
					_step = berries
					mi.mesh = ResourceModel._bush_mesh(berries)
				var sb := _base * (0.7 + 0.3 * frac)
				scale = Vector3(sb, sb, sb)
			_:
				if _step < 0:
					_step = 0
					mi.mesh = ResourceModel._rock_mesh(res_type == "gold")
				var s2 := _base * (0.5 + 0.5 * frac)
				scale = Vector3(s2, s2, s2)
