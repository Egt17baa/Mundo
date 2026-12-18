class_name MeshUtil
extends RefCounted
## Utilidades para fusionar primitivas con color por vértice en una sola malla y cachearla.
## Todos los modelos usan este módulo para que las unidades del mismo tipo compartan malla.

static var _prims := {}
static var _meshes := {}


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
		_:
			var p := PrismMesh.new()
			p.size = Vector3.ONE
			p.left_to_right = 0.5
			m = p
	_prims[name] = m
	return m


## Libera las cachés estáticas (se llama antes de salir para no dejar recursos vivos tras el cierre del renderizador).
static func release_caches() -> void:
	_prims.clear()
	_meshes.clear()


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
	st.set_color(col.srgb_to_linear())   # los colores de vértice se interpretan como lineales
	for i in idx:
		st.set_normal((nb * ns[i]).normalized())
		st.add_vertex(xf * vs[i])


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


## Cierra el constructor y devuelve la malla.
static func finish(st: SurfaceTool) -> ArrayMesh:
	return st.commit()


## Devuelve la malla cacheada bajo `key`; si no existe, la construye con `build` (recibe un SurfaceTool).
static func cached(key: String, build: Callable) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var st := builder()
	build.call(st)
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
