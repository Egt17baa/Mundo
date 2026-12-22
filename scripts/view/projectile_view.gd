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
var _h0 := 1.5               # alturas de salida y de llegada sobre el suelo (las aeronaves van altas)
var _h1 := 1.5
var _from := Vector3.ZERO     # punto de salida (rayo de riel)

const CYAN := Color(0.4, 0.97, 1.0)


func bind(p) -> void:
	proj = p
	_style = p.style
	if p.look != "":
		_style = p.look
	var tgt_d: float = 40.0
	if Entity.alive(p.target):
		tgt_d = p.position.distance_to(p.target.position)
	_d0 = maxf(tgt_d, 1.0)
	if Entity.alive(p.source) and p.source is Unit and p.source.is_air:
		_h0 = p.source.alt - 0.4
	if Entity.alive(p.target) and p.target is Unit and p.target.is_air:
		_h1 = p.target.alt + 0.2
	_arc = 0.0
	_mi = MeshInstance3D.new()
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match _style:
		"laser":
			_mi.mesh = MeshUtil.cached("pj:laser", func(st: SurfaceTool):
				MeshUtil.box(st, Vector3(0, 0, -0.4), Vector3(0.09, 0.09, 1.3), Color.WHITE)
				MeshUtil.sph(st, Vector3(0, 0, 0.28), Vector3(0.09, 0.09, 0.16), Color.WHITE))
			_mi.material_override = Materials.unlit(CYAN)
		"bomb":
			_h1 = 0.4
			_mi.mesh = MeshUtil.cached("pj:bomb", func(st: SurfaceTool):
				MeshUtil.sph(st, Vector3.ZERO, Vector3(0.24, 0.24, 0.6), Color(0.2, 0.23, 0.2))
				MeshUtil.box(st, Vector3(0, 0, -0.6), Vector3(0.05, 0.5, 0.3), Color(0.3, 0.32, 0.3))
				MeshUtil.box(st, Vector3(0, 0, -0.6), Vector3(0.5, 0.05, 0.3), Color(0.3, 0.32, 0.3))
				MeshUtil.cyl(st, Vector3(0, 0, 0.3), 0.23, 0.08, Color(0.85, 0.65, 0.15), Vector3(PI * 0.5, 0, 0)))
			_mi.material_override = Materials.vertex(0.5)
		"plasma":
			_mi.mesh = MeshUtil.cached("pj:plasma", func(st: SurfaceTool):
				MeshUtil.sph(st, Vector3.ZERO, Vector3(0.2, 0.2, 0.32), Color.WHITE)
				MeshUtil.cone(st, Vector3(0, 0, -0.62), 0.14, 0.85, Color.WHITE, Vector3(-PI * 0.5, 0, 0)))
			_mi.material_override = Materials.unlit(Color(0.55, 1.0, 0.95))
			_add_glow(0.42)
			_trails.append(FxView.plasma_trail(self, Vector3(0, 0, -0.4), 0.8))
			_trails.append(FxView.ribbon(self, Vector3(0, 0, -0.3), 0.4, 0.22, Color(0.6, 1.0, 1.0, 0.9), Color(0.1, 0.5, 1.0), true))
		"rail":
			_mi.mesh = MeshUtil.cached("pj:rail", func(st: SurfaceTool):
				MeshUtil.box(st, Vector3(0, 0, -0.6), Vector3(0.14, 0.14, 1.8), Color.WHITE))
			_mi.material_override = Materials.unlit(Color(0.85, 1.0, 1.0))
			_add_glow(0.34)
		"guided":
			_mi.mesh = MeshUtil.cached("pj:guided", func(st: SurfaceTool):
				MeshUtil.cyl(st, Vector3.ZERO, 0.11, 1.0, Color(0.82, 0.86, 0.9), Vector3(PI * 0.5, 0, 0))
				MeshUtil.cone(st, Vector3(0, 0, 0.62), 0.11, 0.3, Color(0.2, 0.24, 0.3), Vector3(PI * 0.5, 0, 0))
				MeshUtil.sph(st, Vector3(0, 0, 0.76), Vector3(0.07, 0.07, 0.07), MeshUtil.glow(Color(0.3, 0.95, 1.0)))
				for i in 2:
					MeshUtil.box(st, Vector3(0, 0, -0.4), Vector3(0.04, 0.42, 0.24), Color(0.25, 0.3, 0.36), 0.0, Vector3(0, 0, float(i) * PI * 0.5))
				MeshUtil.cyl(st, Vector3(0, 0, -0.53), 0.09, 0.07, MeshUtil.glow(Color(0.5, 0.95, 1.0)), Vector3(PI * 0.5, 0, 0)))
			_mi.material_override = Materials.vertex(0.4)
			_arc = 0.2
			_add_trail(0.7, false)
			_trails.append(FxView.plasma_trail(self, Vector3(0, 0, -0.55), 0.55))
			_trails.append(FxView.ribbon(self, Vector3(0, 0, -0.55), 0.3, 0.45, Color(0.5, 0.95, 1.0, 0.85), Color(0.2, 0.45, 1.0), true))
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
			_trails.append(FxView.ribbon(self, Vector3(0, 0, -0.55), 0.34, 0.4, Color(1.0, 0.75, 0.35, 0.9), Color(0.9, 0.25, 0.1), true))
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


## Halo aditivo alrededor de un proyectil de energía.
func _add_glow(radius: float) -> void:
	var halo := MeshInstance3D.new()
	halo.mesh = MeshUtil.cached("pj:halo", func(st: SurfaceTool): MeshUtil.sph(st, Vector3.ZERO, Vector3.ONE, Color.WHITE))
	halo.material_override = Materials.unlit(Color(0.3, 0.9, 1.0, 0.35))
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.scale = Vector3(radius, radius, radius * 1.4)
	_mi.add_child(halo)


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
	if _style == "bomb":
		t = proj.fall
	var h := lerpf(_h0, _h1, t * t if _style == "bomb" else t) + 4.0 * t * (1.0 - t) * _d0 / Coords.PX_PER_M * _arc
	var pos := Coords.to3(p, ground + h)
	if _from == Vector3.ZERO:
		_from = pos
	if _style == "guided" and Entity.alive(proj.target):
		# Corrige el rumbo con un leve serpenteo.
		var lat := Vector3(-sin(proj.rotation), 0.0, cos(proj.rotation))
		pos += lat * sin(t * PI * 3.0) * 0.5 * (1.0 - t)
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
		"laser":
			FxView.zap(host, _last, 0.7)
		"plasma":
			FxView.zap(host, _last, 1.6)
			FxView.dust(host, gp, 0.8)
		"rail":
			FxView.beam(host, _from, _last)
			FxView.zap(host, _last, 2.2)
			FxView.explosion(host, gp, 0.7)
		"bomb":
			FxView.explosion(host, gp, 1.9)
			FxView.dust(host, gp, 1.4)
		"guided":
			FxView.explosion(host, gp, 1.2)
			FxView.zap(host, gp + Vector3(0, 0.6, 0), 1.0)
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
