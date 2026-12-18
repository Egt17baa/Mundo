class_name ProjectileView
extends Node3D
## Vista 3D de un proyectil (flecha, piedra, bala, obús o misil). Lee el estado del Projectile lógico.

var proj
var _d0 := 1.0
var _arc := 0.0
var _last := Vector3.ZERO
var _mi: MeshInstance3D


func bind(p) -> void:
	proj = p
	var style: String = p.style
	var tgt_d: float = 40.0
	if Entity.alive(p.target):
		tgt_d = p.position.distance_to(p.target.position)
	_d0 = maxf(tgt_d, 1.0)
	_arc = 0.0
	_mi = MeshInstance3D.new()
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match style:
		"bullet":
			_mi.mesh = MeshUtil.cached("pj:bullet", func(st: SurfaceTool):
				MeshUtil.box(st, Vector3(0, 0, -0.2), Vector3(0.05, 0.05, 0.5), Color(1.0, 0.95, 0.6)))
			_mi.material_override = Materials.unlit(Color(1.0, 0.95, 0.6))
		"shell":
			_mi.mesh = MeshUtil.cached("pj:shell", func(st: SurfaceTool):
				MeshUtil.sph(st, Vector3.ZERO, Vector3(0.25, 0.25, 0.25), Color(0.2, 0.2, 0.2)))
			_mi.material_override = Materials.vertex()
			_arc = 0.18
		"missile":
			_mi.mesh = MeshUtil.cached("pj:missile", func(st: SurfaceTool):
				MeshUtil.cyl(st, Vector3.ZERO, 0.1, 1.0, Color(0.9, 0.9, 0.88), Vector3(PI * 0.5, 0, 0))
				MeshUtil.cone(st, Vector3(0, 0, 0.6), 0.1, 0.25, Color(1.0, 0.45, 0.1), Vector3(PI * 0.5, 0, 0))
				MeshUtil.box(st, Vector3(0, 0, -0.6), Vector3(0.05, 0.35, 0.3), Color(0.9, 0.4, 0.1)))
			_mi.material_override = Materials.vertex()
			_arc = 0.12
		"stone":
			_mi.mesh = MeshUtil.cached("pj:stone", func(st: SurfaceTool):
				MeshUtil.sph(st, Vector3.ZERO, Vector3(0.35, 0.35, 0.35), Color(0.4, 0.36, 0.32)))
			_mi.material_override = Materials.vertex()
			_arc = 0.3
		_:
			_mi.mesh = MeshUtil.cached("pj:arrow", func(st: SurfaceTool):
				MeshUtil.box(st, Vector3(0, 0, -0.25), Vector3(0.04, 0.04, 0.9), Color(0.95, 0.9, 0.7))
				MeshUtil.cone(st, Vector3(0, 0, 0.3), 0.06, 0.16, Color(0.75, 0.75, 0.78), Vector3(PI * 0.5, 0, 0)))
			_mi.material_override = Materials.vertex()
			_arc = 0.1
	add_child(_mi)
	_update()


func _process(_delta: float) -> void:
	if proj == null or not is_instance_valid(proj):
		queue_free()
		return
	_update()


func _update() -> void:
	var p: Vector2 = proj.position
	var ground := Coords.ground_height(p)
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
