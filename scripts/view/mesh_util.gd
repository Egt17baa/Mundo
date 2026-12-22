class_name MeshUtil
extends RefCounted
## Utilidades para fusionar primitivas con color por vértice en una sola malla y cachearla.
## Todos los modelos usan este módulo para que las unidades del mismo tipo compartan malla.

static var _prims := {}
static var _meshes := {}

## Capas de textura PBR (orden fijo, coincide con `Materials` y `pbr_object.gdshader`).
const L_MADERA := 0
const L_PIEDRA := 1
const L_LADRILLO := 2
const L_ESTUCO := 3
const L_TEJAS := 4
const L_HORMIGON := 5
const L_METAL := 6
const L_TELA := 7
const L_CUERO := 8
const L_CORTEZA := 9
const L_ROCA := 10
const L_NINGUNA := -1

## Dominio de la malla que se está construyendo: 0 edificio, 1 unidad, 2 recurso/proyectil. Lo fija `cached()` según la clave.
static var domain := 0
## Pistas de material por color (las registra `BuildingModel.palette`): lista de [Color, capa].
static var _hints: Array = []
## Alfa que marca un color como luminoso (líneas, visores, vetas): el shader lo dibuja emisivo (UV2.x = -1).
const GLOW_A := 0.5
## Si no es -2, todas las piezas usan esta capa de textura (edificios de las épocas Digital e IA: vidrio, cerámica...).
static var force_layer := -2


static func _prim(name: String) -> PrimitiveMesh:
	if _prims.has(name):
		return _prims[name]
	var m: PrimitiveMesh
	match name:
		"box":
			var b := BoxMesh.new()
			b.size = Vector3.ONE
			m = b
		"cyl":
			var c := CylinderMesh.new()
			c.top_radius = 0.5
			c.bottom_radius = 0.5
			c.height = 1.0
			c.radial_segments = 10
			c.rings = 1
			m = c
		"cone":
			var c2 := CylinderMesh.new()
			c2.top_radius = 0.0
			c2.bottom_radius = 0.5
			c2.height = 1.0
			c2.radial_segments = 10
			c2.rings = 1
			m = c2
		"sph":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 10
			s.rings = 6
			m = s
		"lowsph":
			var ls := SphereMesh.new()
			ls.radius = 0.5
			ls.height = 1.0
			ls.radial_segments = 6
			ls.rings = 3
			m = ls
		"pyr":
			var py := CylinderMesh.new()
			py.top_radius = 0.0
			py.bottom_radius = 0.5
			py.height = 1.0
			py.radial_segments = 4
			py.rings = 1
			m = py
		"hex":
			var hx := CylinderMesh.new()
			hx.top_radius = 0.5
			hx.bottom_radius = 0.5
			hx.height = 1.0
			hx.radial_segments = 6
			hx.rings = 1
			m = hx
		"cone6":
			var c6 := CylinderMesh.new()
			c6.top_radius = 0.0
			c6.bottom_radius = 0.5
			c6.height = 1.0
			c6.radial_segments = 7
			c6.rings = 1
			m = c6
		"taper":   # tronco: más ancho abajo que arriba
			var tp := CylinderMesh.new()
			tp.top_radius = 0.32
			tp.bottom_radius = 0.5
			tp.height = 1.0
			tp.radial_segments = 8
			tp.rings = 1
			m = tp
		_:
			var p := PrismMesh.new()
			p.size = Vector3.ONE
			p.left_to_right = 0.5
			m = p
	_prims[name] = m
	return m


## Libera las cachés estáticas (se llama antes de salir para no dejar recursos vivos tras el cierre del renderizador).
static func glow(c: Color) -> Color:
	return Color(c.r, c.g, c.b, GLOW_A)


static func release_caches() -> void:
	_prims.clear()
	_meshes.clear()
	_hints.clear()


static func builder() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Añade una primitiva unitaria (caja, cilindro, cono, esfera o prisma) con transformación y color.
static func part(st: SurfaceTool, shape: String, xf: Transform3D, col: Color) -> void:
	var arr := _prim(shape).get_mesh_arrays()
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var nb := xf.basis.inverse().transposed()
	var is_glow := absf(col.a - GLOW_A) < 0.01
	if is_glow:
		col.a = 1.0
	st.set_color(col.srgb_to_linear())   # los colores de vértice se interpretan como lineales
	var layer := L_NINGUNA if is_glow else (classify(col) if force_layer == -2 else force_layer)
	var uv := Vector2(float(layer + 1), (2.4 if domain == 1 else (1.3 if domain == 3 else 1.0)))
	var uv2 := Vector2(1.0 if layer == L_NINGUNA and _is_foliage(col) and domain != 1 and domain != 3 and domain != 4 else 0.0, 1.0)
	if domain == 3 and col.s > 0.16:
		uv2.y = 0.5   # chapa pintada: metálico reducido
	if is_glow:
		uv2 = Vector2(-1.0, 0.0)
	for i in idx:
		st.set_normal((nb * ns[i]).normalized())
		st.set_uv(uv)
		st.set_uv2(uv2)
		st.add_vertex(xf * vs[i])


## Registra que los colores parecidos a `col` son del material `layer` (p. ej. paredes y tejados de una época).
static func hint(col: Color, layer: int) -> void:
	for h in _hints:
		if (h[0] as Color).is_equal_approx(col):
			h[1] = layer
			return
	_hints.append([col, layer])


static func _is_foliage(c: Color) -> bool:
	return c.h > 0.15 and c.h < 0.5 and c.s > 0.2 and c.v > 0.2


## Elige la capa de textura de un color de diseño (sRGB) según el dominio de la malla.
static func classify(c: Color) -> int:
	if domain == 0:
		var best := -2
		var bd := 0.16
		for h in _hints:
			var hc: Color = h[0]
			var d := absf(c.h - hc.h) * 0.8 + absf(c.s - hc.s) * 0.6 + absf(c.v - hc.v) * 0.9
			if d < bd:
				bd = d
				best = h[1]
		if best != -2:
			return best
	var hh := c.h
	var ss := c.s
	var vv := c.v
	if vv < 0.1 or c.a < 0.99:
		return L_NINGUNA
	if domain != 1 and domain != 3 and _is_foliage(c) and ss > 0.22:
		return L_NINGUNA
	if domain == 3:   # vehículos y máquinas de asedio
		if hh < 0.12 and ss > 0.3 and vv < 0.6:
			return L_MADERA
		return L_METAL
	if domain == 4:   # barcos de madera: casco y cubierta de madera, el resto (pintura, bronce) de color liso
		return L_MADERA if (hh < 0.13 and ss > 0.3 and vv < 0.7) else L_NINGUNA
	var skin := hh < 0.12 and ss > 0.2 and ss < 0.62 and vv > 0.55
	if domain == 1:
		if skin:
			return L_NINGUNA
		if ss < 0.16:
			return L_TELA if vv > 0.85 else L_METAL
		if hh < 0.12 and vv < 0.6:
			return L_CUERO
		return L_TELA
	if domain == 2:
		if vv > 0.78:
			return L_NINGUNA
		if ss < 0.45:
			return L_ROCA
		return L_CORTEZA if hh < 0.13 else L_NINGUNA
	# Edificios sin pista: por tono.
	if ss < 0.14:
		if vv < 0.3:
			return L_METAL
		return L_HORMIGON if vv > 0.74 else L_PIEDRA
	if hh < 0.045 or hh > 0.93:
		return L_LADRILLO if vv < 0.8 else L_TEJAS
	if hh < 0.13:
		if vv < 0.58:
			return L_MADERA
		return L_ESTUCO if ss < 0.35 else L_TEJAS
	return L_PIEDRA


static func _xf(pos: Vector3, size: Vector3, yaw: float, tilt: Vector3) -> Transform3D:
	var b := Basis.from_euler(tilt) if tilt != Vector3.ZERO else Basis.IDENTITY
	return Transform3D(Basis(Vector3.UP, yaw) * b * Basis.from_scale(size), pos)


static func box(st: SurfaceTool, pos: Vector3, size: Vector3, col: Color, yaw: float = 0.0, tilt: Vector3 = Vector3.ZERO) -> void:
	part(st, "box", _xf(pos, size, yaw, tilt), col)


## Cilindro centrado en `pos`.
static func cyl(st: SurfaceTool, pos: Vector3, radius: float, height: float, col: Color, tilt: Vector3 = Vector3.ZERO) -> void:
	part(st, "cyl", _xf(pos, Vector3(radius * 2.0, height, radius * 2.0), 0.0, tilt), col)


static func cone(st: SurfaceTool, pos: Vector3, radius: float, height: float, col: Color, tilt: Vector3 = Vector3.ZERO) -> void:
	part(st, "cone", _xf(pos, Vector3(radius * 2.0, height, radius * 2.0), 0.0, tilt), col)


static func sph(st: SurfaceTool, pos: Vector3, radii: Vector3, col: Color) -> void:
	part(st, "sph", _xf(pos, radii * 2.0, 0.0, Vector3.ZERO), col)


## Prisma triangular (tejado a dos aguas): el vértice superior recorre el eje Z.
static func prism(st: SurfaceTool, pos: Vector3, size: Vector3, col: Color, yaw: float = 0.0) -> void:
	part(st, "prism", _xf(pos, size, yaw, Vector3.ZERO), col)


## Forma extra con tamaño (x, y, z) centrada en `pos`: "lowsph" (esfera facetada), "pyr" (pirámide de 4 caras),
## "hex" (prisma hexagonal), "cone6" (cono de 7 caras) y "taper" (tronco cónico), además de las básicas.
static func shape(st: SurfaceTool, name: String, pos: Vector3, size: Vector3, col: Color, yaw: float = 0.0, tilt: Vector3 = Vector3.ZERO) -> void:
	part(st, name, _xf(pos, size, yaw, tilt), col)


## Dominio por la clave de la malla: "u..." unidades (vehículos = 3, barcos de madera = 4), "r..." recursos, "pj:" proyectiles,
## "atree" árbol madre; el resto, edificios.
static func domain_of(key: String) -> int:
	if key.begins_with("ushw:"):
		return 4
	if key.begins_with("ushm:"):
		return 3
	for pre in ["utk", "ucp:", "uca", "ucc:", "ucb:", "uhc:", "uhbar", "ulb:", "ulr:", "uwh:"]:
		if key.begins_with(pre):
			return 3
	if key.begins_with("u"):
		return 1
	if key.begins_with("r") or key.begins_with("pj:") or key.begins_with("atree") or key.begins_with("ruin"):
		return 2
	return 0


## Cierra el constructor y devuelve la malla.
static func finish(st: SurfaceTool) -> ArrayMesh:
	return st.commit()


## Devuelve la malla cacheada bajo `key`; si no existe, la construye con `build` (recibe un SurfaceTool).
static func cached(key: String, build: Callable) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var st := builder()
	domain = domain_of(key)
	build.call(st)
	domain = 0
	var mesh := finish(st)
	_meshes[key] = mesh
	return mesh


## Instancia una malla con el material de color por vértice, con o sin sombra.
static func instance(mesh: Mesh, shadows: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = Materials.vertex()
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
