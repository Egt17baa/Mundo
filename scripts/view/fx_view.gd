class_name FxView
extends Node3D
## Vista 3D de un marcador de órdenes o de una explosión: anillo en el suelo que se expande y se desvanece.
## Además es la fábrica de efectos de partículas (humo, fuego, chispas, polvo, explosiones y ruinas) que
## usan los edificios, los proyectiles y las muertes. Todos comparten mallas, curvas y degradados;
## las partículas son `CPUParticles3D` moderadas (compatibles con móvil).
##   FxView.smoke(parent, pos, size)  humo continuo      FxView.fire(parent, pos, size)  fuego continuo
##   FxView.explosion(parent, pos, size)  destello + fuego + humo + chispas (un solo disparo)
##   FxView.sparks / FxView.dust(parent, pos, size)  impactos (un solo disparo)
##   FxView.ruin(parent, pos, radius_m)  escombros que humean y se hunden con el tiempo

var marker
var _mat: StandardMaterial3D
var _col := Color.WHITE
var _ring: MeshInstance3D

static var _torus: TorusMesh
## Niebla del jugador (la asigna `View3D`): los efectos fuera de la vista no se crean.
static var fog
static var _quads := {}
static var _gradients := {}
static var _curves := {}
static var _rubble_meshes := {}
## Multiplicador del número de partículas (lo fija `GraphicsSettings.apply`).
static var particle_mult := 1.0


static func release() -> void:
	_torus = null
	fog = null
	_quads.clear()
	_gradients.clear()
	_curves.clear()
	_rubble_meshes.clear()


func bind(m) -> void:
	marker = m
	_col = m.color
	if _torus == null:
		_torus = TorusMesh.new()
		_torus.inner_radius = 0.92
		_torus.outer_radius = 1.0
		_torus.rings = 28
		_torus.ring_segments = 4
	var p: Vector2 = m.position
	position = Coords.to3(p, Coords.surface_height(p) + 0.12)
	# Una muerte (anillo naranja de 0,6 s): explosión pequeña o derrumbe de edificio.
	var is_death: bool = absf(m.duration - 0.6) < 0.01 and _col.is_equal_approx(Color(1, 0.5, 0.2))
	if is_death:
		var big: bool = m.max_r >= 27.0
		var seen: bool = fog == null or fog.is_explored_at(p)
		if seen:
			var host := get_parent()
			var gp := Coords.to3(p, Coords.surface_height(p))
			if big:
				var rm: float = (m.max_r - 10.0) / Coords.PX_PER_M
				FxView.explosion(host, gp + Vector3(0, 1.5, 0), clampf(rm * 0.55, 1.2, 3.0))
				FxView.ruin(host, gp, rm)
			else:
				FxView.explosion(host, gp + Vector3(0, 0.8, 0), 0.45)
		_col = Color(1, 0.5, 0.2, 0.0)   # no se dibuja el anillo
		queue_free()
		return
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = _col
	_ring = MeshInstance3D.new()
	_ring.mesh = _torus
	_ring.material_override = _mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	_update()


func _process(_delta: float) -> void:
	if marker == null or not is_instance_valid(marker):
		queue_free()
		return
	_update()


func _update() -> void:
	if _ring == null:
		return
	var k: float = clampf(marker.t / marker.duration, 0.0, 1.0)
	var r: float = marker.max_r / Coords.PX_PER_M * (0.3 + k)
	_ring.scale = Vector3(r, 1.0, r)
	var c := _col
	c.a = (1.0 - k) * 0.9
	_mat.albedo_color = c


# ---------------------------------------------------------------- Recursos compartidos de partículas

static func _quad(additive: bool) -> QuadMesh:
	var key := "q%s" % additive
	if _quads.has(key):
		return _quads[key]
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	q.material = Materials.particle(additive)
	_quads[key] = q
	return q


## Degradado de color por nombre (se crea una sola vez).
static func _ramp(name: String) -> Gradient:
	if _gradients.has(name):
		return _gradients[name]
	var offs: Array = [0.0, 1.0]
	var cols: Array = [Color(1, 1, 1, 1), Color(1, 1, 1, 0)]
	match name:
		"smoke":
			offs = [0.0, 0.15, 0.6, 1.0]
			cols = [Color(0.38, 0.37, 0.36, 0.0), Color(0.38, 0.37, 0.36, 0.55), Color(0.55, 0.54, 0.53, 0.35), Color(0.7, 0.7, 0.7, 0.0)]
		"soot":
			offs = [0.0, 0.15, 1.0]
			cols = [Color(0.12, 0.11, 0.1, 0.0), Color(0.14, 0.13, 0.12, 0.7), Color(0.3, 0.3, 0.3, 0.0)]
		"dust":
			cols = [Color(0.7, 0.62, 0.48, 0.6), Color(0.7, 0.64, 0.5, 0.0)]
		"fire":
			offs = [0.0, 0.35, 1.0]
			cols = [Color(1.0, 0.95, 0.6, 0.9), Color(1.0, 0.55, 0.12, 0.8), Color(0.6, 0.1, 0.05, 0.0)]
		"spark":
			cols = [Color(1.0, 0.95, 0.6, 1.0), Color(1.0, 0.4, 0.1, 0.0)]
		"flash":
			cols = [Color(1.0, 0.95, 0.75, 0.95), Color(1.0, 0.6, 0.2, 0.0)]
		"blue":
			offs = [0.0, 0.4, 1.0]
			cols = [Color(0.8, 0.95, 1.0, 0.9), Color(0.3, 0.6, 1.0, 0.7), Color(0.2, 0.3, 0.9, 0.0)]
		"cyan":
			offs = [0.0, 0.3, 1.0]
			cols = [Color(0.9, 1.0, 1.0, 0.95), Color(0.3, 0.95, 1.0, 0.75), Color(0.1, 0.5, 0.9, 0.0)]
		"rose":
			cols = [Color(1.0, 0.8, 0.88, 0.9), Color(1.0, 0.7, 0.8, 0.0)]
		"leaf":
			cols = [Color(0.9, 0.7, 0.2, 0.9), Color(0.7, 0.4, 0.1, 0.0)]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	_gradients[name] = g
	return g


## Curva de escala: "grow" crece, "shrink" encoge, "puff" crece rápido y se mantiene.
static func _curve(name: String) -> Curve:
	if _curves.has(name):
		return _curves[name]
	var c := Curve.new()
	match name:
		"grow":
			c.add_point(Vector2(0, 0.35))
			c.add_point(Vector2(1, 1.0))
		"shrink":
			c.add_point(Vector2(0, 1.0))
			c.add_point(Vector2(1, 0.15))
		_:
			c.add_point(Vector2(0, 0.3))
			c.add_point(Vector2(0.3, 0.9))
			c.add_point(Vector2(1, 1.0))
	_curves[name] = c
	return c


static func _emitter(parent: Node, pos: Vector3, amount: int, life: float, ramp: String, curve: String, additive: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _quad(additive)
	p.amount = maxi(1, int(round(float(amount) * particle_mult)))
	p.lifetime = life
	p.fixed_fps = 30   # la simulación de partículas a 30 Hz basta y ahorra CPU
	p.local_coords = false
	p.color_ramp = _ramp(ramp)
	p.scale_amount_curve = _curve(curve)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.preprocess = life
	p.direction = Vector3.UP
	p.position = pos
	parent.add_child(p)
	return p


# ---------------------------------------------------------------- Efectos continuos

## Columna de humo (chimeneas, motores apagados, escombros).
static func smoke(parent: Node, pos: Vector3, size: float = 1.0, dark: bool = false) -> CPUParticles3D:
	var p := _emitter(parent, pos, 9, 3.2, "soot" if dark else "smoke", "grow", false)
	p.spread = 14.0
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 1.5
	p.gravity = Vector3(0.5, 0.15, 0.2)
	p.scale_amount_min = 0.9 * size
	p.scale_amount_max = 1.7 * size
	p.angle_min = -90.0
	p.angle_max = 90.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.25 * size
	return p


## Llama (hogueras, antorchas, árbol ardiendo).
static func fire(parent: Node, pos: Vector3, size: float = 1.0) -> CPUParticles3D:
	var p := _emitter(parent, pos, 12, 0.8, "fire", "shrink", true)
	p.spread = 12.0
	p.initial_velocity_min = 0.8 * size
	p.initial_velocity_max = 1.6 * size
	p.gravity = Vector3(0, 1.2, 0)
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.1 * size
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35 * size
	return p


## Cola de humo de un misil o un obús (el emisor se mueve con el proyectil; las partículas se quedan en el mundo).
static func trail(parent: Node, pos: Vector3, size: float = 1.0, fiery: bool = false) -> CPUParticles3D:
	var p := _emitter(parent, pos, 14, 0.9, "fire" if fiery else "smoke", "grow", fiery)
	p.spread = 25.0
	p.direction = Vector3.UP
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.5
	p.gravity = Vector3(0, 0.3, 0)
	p.scale_amount_min = 0.35 * size
	p.scale_amount_max = 0.6 * size
	return p


## Cinta de estela continua (Trail3D, Godot 4.8) detrás de un proyectil: se afina y se apaga hacia la cola.
static func ribbon(parent: Node3D, pos: Vector3, width: float, life: float, head: Color, tail: Color, additive: bool) -> Trail3D:
	var t := Trail3D.new()
	t.position = pos
	t.lifetime = life
	t.width = width
	t.min_section_length = 0.35
	t.material_mode = LineBase3D.MATERIAL_MODE_ADD if additive else LineBase3D.MATERIAL_MODE_MIX
	t.tiling_mode = LineBase3D.TILING_MODE_STRETCH
	var g := Gradient.new()
	g.set_color(0, head)
	g.set_color(1, Color(tail.r, tail.g, tail.b, 0.0))
	t.color_gradient = g
	var c := Curve.new()
	c.add_point(Vector2(0.0, 1.0))
	c.add_point(Vector2(1.0, 0.15))
	t.width_curve = c
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(t)
	return t


## Estela de energía de los proyectiles de plasma y los guiados.
static func plasma_trail(parent: Node, pos: Vector3, size: float = 1.0) -> CPUParticles3D:
	var p := _emitter(parent, pos, 12, 0.35, "cyan", "shrink", true)
	p.preprocess = 0.0
	p.spread = 10.0
	p.initial_velocity_min = 0.0
	p.initial_velocity_max = 0.3
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.35 * size
	p.scale_amount_max = 0.55 * size
	return p


## Impacto de energía: destello cian y chispas.
static func zap(parent: Node, pos: Vector3, size: float = 1.0) -> void:
	var b := _burst(parent, pos, 0.9)
	var f := _emitter(b, Vector3.ZERO, 1, 0.22, "cyan", "shrink", true)
	f.initial_velocity_min = 0.0
	f.initial_velocity_max = 0.0
	f.gravity = Vector3.ZERO
	f.scale_amount_min = 1.5 * size
	f.scale_amount_max = 1.5 * size
	_oneshot(f, 1.0)
	var p := _emitter(b, Vector3.ZERO, 8, 0.35, "cyan", "shrink", true)
	p.spread = 180.0
	p.initial_velocity_min = 2.0 * size
	p.initial_velocity_max = 4.5 * size
	p.gravity = Vector3(0, -6, 0)
	p.scale_amount_min = 0.1 * size
	p.scale_amount_max = 0.18 * size
	_oneshot(p)


## Rayo del cañón de riel: haz recto que se estrecha hasta desaparecer.
static func beam(parent: Node, from: Vector3, to: Vector3) -> void:
	var d := to - from
	var ln := d.length()
	if ln < 0.5 or not parent.is_inside_tree():
		return
	var root := Node3D.new()
	parent.add_child(root)
	var up := Vector3.UP if absf(d.y / ln) < 0.98 else Vector3.RIGHT
	root.global_transform = Transform3D(Basis.looking_at(d / ln, up), (from + to) * 0.5)
	var mesh := MeshUtil.cached("pj:beam", func(st: SurfaceTool): MeshUtil.box(st, Vector3.ZERO, Vector3.ONE, Color.WHITE))
	for layer in [[0.09, Color(0.9, 1.0, 1.0)], [0.34, Color(0.3, 0.9, 1.0, 0.4)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = Materials.unlit(layer[1])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.scale = Vector3(layer[0], layer[0], ln)
		root.add_child(mi)
		mi.create_tween().tween_property(mi, "scale", Vector3(0.001, 0.001, ln), 0.45)
	root.get_tree().create_timer(0.5).timeout.connect(root.queue_free)


## Pétalos o hojas que caen (árbol en flor o con hojas secas).
static func petals(parent: Node, pos: Vector3, radius: float, ramp: String = "rose") -> CPUParticles3D:
	var p := _emitter(parent, pos, 18, 4.0, ramp, "shrink", false)
	p.direction = Vector3.DOWN
	p.spread = 25.0
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.8
	p.gravity = Vector3(0.6, -0.5, 0.2)
	p.scale_amount_min = 0.12
	p.scale_amount_max = 0.22
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	return p


# ---------------------------------------------------------------- Efectos de un solo disparo

class Burst extends Node3D:
	var life := 2.0

	func _ready() -> void:
		var t := get_tree().create_timer(life)
		t.timeout.connect(queue_free)


static func _burst(parent: Node, pos: Vector3, life: float) -> Burst:
	var b := Burst.new()
	b.life = life
	b.position = pos
	parent.add_child(b)
	return b


static func _oneshot(p: CPUParticles3D, explosiveness: float = 0.9) -> void:
	p.one_shot = true
	p.preprocess = 0.0
	p.explosiveness = explosiveness
	p.emitting = true


## Chispas de impacto (balas, flechas contra edificios, metal).
static func sparks(parent: Node, pos: Vector3, size: float = 1.0) -> void:
	var b := _burst(parent, pos, 1.0)
	var p := _emitter(b, Vector3.ZERO, 8, 0.4, "spark", "shrink", true)
	p.spread = 70.0
	p.initial_velocity_min = 2.5 * size
	p.initial_velocity_max = 5.5 * size
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.07 * size
	p.scale_amount_max = 0.13 * size
	_oneshot(p)


## Nube de polvo (piedras, flechas contra el suelo, muertes de unidades).
static func dust(parent: Node, pos: Vector3, size: float = 1.0) -> void:
	var b := _burst(parent, pos, 1.6)
	var p := _emitter(b, Vector3.ZERO, 6, 0.9, "dust", "grow", false)
	p.spread = 80.0
	p.initial_velocity_min = 0.8 * size
	p.initial_velocity_max = 1.8 * size
	p.gravity = Vector3(0, -0.5, 0)
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.1 * size
	p.angle_min = -90.0
	p.angle_max = 90.0
	_oneshot(p, 0.95)


## Vibración del móvil: más fuerte y larga cuanto más cerca de la cámara y mayor la explosión.
static func _explosion_haptics(parent: Node, pos: Vector3, size: float) -> void:
	# Acceso seguro: `GraphicsSettings` puede no estar cargado aún (o fallar) y la explosión no debe romperse por ello.
	var gs = load("res://scripts/settings/graphics.gd")
	if gs == null or not gs.has_method("is_vibration") or not gs.is_vibration():
		return
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var cam := parent.get_viewport().get_camera_3d()
	if cam == null:
		return
	var d := cam.global_position.distance_to(pos)
	var k := clampf(1.0 - d / 90.0, 0.0, 1.0)
	if k > 0.05:
		gs.vibrate(int(clampf((18.0 + 55.0 * k) * size, 15.0, 160.0)))


## Explosión: destello, bola de fuego, humo y chispas.
static func explosion(parent: Node, pos: Vector3, size: float = 1.0) -> void:
	_explosion_haptics(parent, pos, size)
	var b := _burst(parent, pos, 3.4)
	var f := _emitter(b, Vector3.ZERO, 1, 0.25, "flash", "shrink", true)
	f.direction = Vector3.UP
	f.initial_velocity_min = 0.0
	f.initial_velocity_max = 0.0
	f.scale_amount_min = 3.4 * size
	f.scale_amount_max = 3.4 * size
	_oneshot(f, 1.0)
	var p := _emitter(b, Vector3.ZERO, 10, 0.6, "fire", "puff", true)
	p.spread = 180.0
	p.initial_velocity_min = 1.0 * size
	p.initial_velocity_max = 3.2 * size
	p.gravity = Vector3(0, 1.0, 0)
	p.scale_amount_min = 1.0 * size
	p.scale_amount_max = 1.9 * size
	_oneshot(p, 0.95)
	var s := _emitter(b, Vector3(0, 0.4 * size, 0), 8, 2.4, "smoke", "grow", false)
	s.spread = 60.0
	s.initial_velocity_min = 0.8 * size
	s.initial_velocity_max = 2.0 * size
	s.gravity = Vector3(0.4, 0.3, 0.1)
	s.scale_amount_min = 1.4 * size
	s.scale_amount_max = 2.4 * size
	s.angle_min = -90.0
	s.angle_max = 90.0
	_oneshot(s, 0.85)
	var k := _emitter(b, Vector3.ZERO, 9, 0.7, "spark", "shrink", true)
	k.spread = 120.0
	k.initial_velocity_min = 3.0 * size
	k.initial_velocity_max = 7.0 * size
	k.gravity = Vector3(0, -12, 0)
	k.scale_amount_min = 0.08 * size
	k.scale_amount_max = 0.16 * size
	_oneshot(k, 1.0)


# ---------------------------------------------------------------- Ruinas

class Ruin extends Node3D:
	var t := 0.0
	var smoker: CPUParticles3D
	var embers: CPUParticles3D

	func _process(delta: float) -> void:
		t += delta
		# Los escombros emergen cuando el edificio acaba de hundirse y, al final, se hunden del todo.
		var rise := clampf((t - 0.3) / 0.5, 0.0, 1.0)
		var sink := clampf((t - 22.0) / 4.0, 0.0, 1.0)
		scale = Vector3(1, maxf(rise, 0.01) * (1.0 - sink * 0.9), 1)
		position.y = position.y - sink * delta * 0.4
		if t > 16.0 and smoker != null:
			smoker.queue_free()
			smoker = null
			if embers != null:
				embers.queue_free()
				embers = null
		if t >= 27.0:
			queue_free()


static func _rubble_mesh(radius_m: float) -> ArrayMesh:
	var r := clampf(radius_m, 1.0, 5.0)
	return MeshUtil.cached("ruin:%d" % int(r * 4.0), func(st: SurfaceTool):
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 + int(r * 10.0)
		var stone := [Color(0.5, 0.48, 0.45), Color(0.38, 0.36, 0.34), Color(0.58, 0.54, 0.48)]
		MeshUtil.cyl(st, Vector3(0, 0.12, 0), r * 0.95, 0.24, Color(0.2, 0.18, 0.16))
		for i in 16:
			var a := rng.randf() * TAU
			var d := rng.randf() * r * 0.8
			var s := Vector3(rng.randf_range(0.4, 1.1), rng.randf_range(0.25, 0.7), rng.randf_range(0.4, 1.0)) * (0.6 + r * 0.18)
			var c: Color = stone[i % 3]
			MeshUtil.box(st, Vector3(cos(a) * d, 0.3 + s.y * 0.35, sin(a) * d), s, c, rng.randf() * PI,
				Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)))
		for i in 7:
			var a2 := rng.randf() * TAU
			var d2 := rng.randf() * r * 0.7
			MeshUtil.box(st, Vector3(cos(a2) * d2, 0.5, sin(a2) * d2), Vector3(0.18, 0.18, 1.4 + r * 0.3), Color(0.14, 0.1, 0.07),
				rng.randf() * PI, Vector3(rng.randf_range(-0.4, 0.4), 0, rng.randf_range(-0.3, 0.3)))
	)


## Escombros humeantes en el lugar de un edificio destruido.
static func ruin(parent: Node, pos: Vector3, radius_m: float) -> void:
	var r := Ruin.new()
	r.position = pos
	parent.add_child(r)
	var mi := MeshUtil.instance(_rubble_mesh(radius_m), false)
	r.add_child(mi)
	r.smoker = smoke(r, Vector3(0, 1.0, 0), clampf(radius_m * 0.35, 0.6, 1.6), true)
	r.embers = fire(r, Vector3(radius_m * 0.15, 0.5, radius_m * 0.1), 0.45)
	r.embers.amount = 5


## Fuego de motor de cohete (hacia abajo, blanco azulado a naranja).
static func engine(parent: Node, pos: Vector3, size: float = 1.0) -> CPUParticles3D:
	var p := _emitter(parent, pos, 16, 0.55, "blue", "shrink", true)
	p.direction = Vector3.DOWN
	p.spread = 6.0
	p.initial_velocity_min = 7.0 * size
	p.initial_velocity_max = 10.0 * size
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 1.0 * size
	p.scale_amount_max = 1.6 * size
	return p


## Nube de humo de lanzamiento: se extiende por el suelo desde la base.
static func launch_smoke(parent: Node, pos: Vector3, size: float = 1.0) -> CPUParticles3D:
	var p := _emitter(parent, pos, 26, 3.0, "smoke", "grow", false)
	p.direction = Vector3(1, 0.15, 0)
	p.spread = 180.0
	p.initial_velocity_min = 2.5 * size
	p.initial_velocity_max = 5.0 * size
	p.gravity = Vector3(0, 0.4, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 2.0 * size
	p.scale_amount_max = 3.6 * size
	p.angle_min = -90.0
	p.angle_max = 90.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 1.5 * size
	return p
