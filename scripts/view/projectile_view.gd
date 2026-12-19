class_name ProjectileView
extends Node3D
## Vista 3D de un proyectil (flecha, piedra, bala trazadora, obús o misil). Lee el estado del Projectile lógico.
## Los obuses y los misiles dejan estela de humo; al llegar, cada estilo crea su impacto (chispas, polvo o explosión).

var proj
var _d0 := 1.0
var _arc := 0.0
var _last := Vector3.ZERO
var _style := "arrow"
var _spin := 0.0
var _mi: MeshInstance3D
var _trails: Array = []


func bind(p) -> void:
	proj = p
	_style = p.style
	var tgt_d: float = 40.0
	if Entity.alive(p.target):
		tgt_d = p.position.distance_to(p.target.position)
	_d0 = maxf(tgt_d, 1.0)
	_arc = 0.0
	_mi = MeshInstance3D.new()
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match _style:
		"bullet":
			# Bala trazadora: línea fina brillante.
			_mi.mesh = MeshUtil.cached("pj:bullet", func(st: SurfaceTool):
				MeshUtil.box(st, Vector3(0, 0, -0.45), Vector3(0.05, 0.05, 1.1), Color(1.0, 0.8, 0.35))
				MeshUtil.box(st, Vector3(0, 0, 0.1), Vector3(0.07, 0.07, 0.18), Color(1.0, 1.0, 0.85)))
			_mi.material_override = Materials.unlit(Color(1.0, 0.9, 0.5))
		"shell":
			_mi.mesh = MeshUtil.cached("pj:shell", func(st: SurfaceTool):
				MeshUtil.cyl(st, Vector3.ZERO, 0.13, 0.55, Color(0.28, 0.27, 0.25), Vector3(PI * 0.5, 0, 0))
				MeshUtil.cone(st, Vector3(0, 0, 0.38), 0.13, 0.25, Color(0.5, 0.42, 0.2), Vector3(PI * 0.5, 0, 0))
				MeshUtil.cyl(st, Vector3(0, 0, -0.1), 0.14, 0.06, Color(0.7, 0.55, 0.2), Vector3(PI * 0.5, 0, 0)))
			_mi.material_override = Materials.vertex(0.5)
			_arc = 0.18
			_add_trail(0.8, false)
		"missile":
			_mi.mesh = MeshUtil.cached("pj:missile", func(st: SurfaceTool):
				MeshUtil.cyl(st, Vector3.ZERO, 0.11, 1.0, Color(0.88, 0.88, 0.86), Vector3(PI * 0.5, 0, 0))
				MeshUtil.cone(st, Vector3(0, 0, 0.6), 0.11, 0.3, Color(0.85, 0.2, 0.15), Vector3(PI * 0.5, 0, 0))
				MeshUtil.box(st, Vector3(0, 0, -0.4), Vector3(0.04, 0.4, 0.3), Color(0.3, 0.3, 0.32))
				MeshUtil.box(st, Vector3(0, 0, -0.4), Vector3(0.4, 0.04, 0.3), Color(0.3, 0.3, 0.32)))
			_mi.material_override = Materials.vertex(0.4)
			_arc = 0.12
			_add_trail(1.0, false)
			_add_trail(0.7, true)
		"stone":
			_mi.mesh = MeshUtil.cached("pj:stone", func(st: SurfaceTool):
				MeshUtil.sph(st, Vector3.ZERO, Vector3(0.38, 0.32, 0.36), Color(0.45, 0.41, 0.36))
				MeshUtil.sph(st, Vector3(0.12, 0.1, 0.1), Vector3(0.2, 0.18, 0.2), Color(0.55, 0.5, 0.44)))
			_mi.material_override = Materials.vertex()
			_arc = 0.3
		_:
			_mi.mesh = MeshUtil.cached("pj:arrow", func(st: SurfaceTool):
				MeshUtil.box(st, Vector3(0, 0, -0.25), Vector3(0.035, 0.035, 0.95), Color(0.7, 0.55, 0.32))
				MeshUtil.cone(st, Vector3(0, 0, 0.3), 0.06, 0.18, Color(0.72, 0.74, 0.78), Vector3(PI * 0.5, 0, 0))
				MeshUtil.box(st, Vector3(0, 0, -0.62), Vector3(0.14, 0.012, 0.2), Color(0.9, 0.88, 0.8))
				MeshUtil.box(st, Vector3(0, 0, -0.62), Vector3(0.012, 0.14, 0.2), Color(0.9, 0.88, 0.8)))
			_mi.material_override = Materials.vertex()
			_arc = 0.1
	add_child(_mi)
	_update()


func _add_trail(size: float, fiery: bool) -> void:
	var t := FxView.trail(self, Vector3(0, 0, -0.4), size, fiery)
	_trails.append(t)


func _process(delta: float) -> void:
	if proj == null or not is_instance_valid(proj):
		_impact()
		queue_free()
		return
	var fog = FxView.fog
	visible = fog == null or fog.is_visible_at(proj.position)
	if _style == "stone":
		_spin += delta * 9.0
	_update()


func _update() -> void:
	var p: Vector2 = proj.position
	var ground := Coords.surface_height(p)
	var t := 0.5
	if Entity.alive(proj.target):
		var d: float = p.distance_to(proj.target.position)
		t = clampf(1.0 - d / _d0, 0.0, 1.0)
	var h := 1.5 + 4.0 * t * (1.0 - t) * _d0 / Coords.PX_PER_M * _arc
	var pos := Coords.to3(p, ground + h)
	var dir := pos - _last if _last != Vector3.ZERO else Vector3(cos(proj.rotation), 0.0, sin(proj.rotation))
	if dir.length_squared() > 0.0001:
		dir = dir.normalized()
		var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
		# El modelo apunta hacia +Z.
		transform = Transform3D(Basis.looking_at(-dir, up), pos)
		_last = pos
	else:
		position = pos
	if _style == "stone":
		_mi.rotation.x = _spin


## Impacto al llegar: se crea en el padre (el proyectil se libera) y las estelas se quedan disipándose.
func _impact() -> void:
	var host := get_parent()
	if host == null or _last == Vector3.ZERO:
		return
	var fog = FxView.fog
	if fog != null and not fog.is_visible_at(Coords.to2(_last)):
		return
	var gp := Vector3(_last.x, maxf(_last.y - 0.8, Coords.surface_height(Coords.to2(_last))), _last.z)
	match _style:
		"bullet":
			FxView.sparks(host, _last, 0.7)
		"shell":
			FxView.explosion(host, gp, 0.8)
		"missile":
			FxView.explosion(host, gp, 1.2)
		"stone":
			FxView.dust(host, gp, 1.0)
			FxView.sparks(host, gp, 0.6)
		_:
			FxView.dust(host, gp, 0.35)
	# Las estelas se separan para terminar de desvanecerse.
	if not _trails.is_empty():
		var hold := Node3D.new()
		hold.position = _last
		host.add_child(hold)
		for t in _trails:
			if is_instance_valid(t):
				t.reparent(hold)
		var timer := hold.get_tree().create_timer(0.8)
		timer.timeout.connect(hold.queue_free)
