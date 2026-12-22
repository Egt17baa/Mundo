class_name AirModel
extends RefCounted
## Modelos 3D de la aviación de las épocas Digital (helicóptero, caza, bombardero) e Inteligencia Artificial (halcón
## autónomo, espectro y nave nodriza). Procedurales, con color por vértice y cacheados como los vehículos (claves
## "utka:..." = dominio 3 de `MeshUtil`). Grafito y titanio oscuros, sin blancos, con el color del equipo en zonas
## grandes visibles desde arriba.
## API:  AirModel.build(unit) -> Node3D (con animate(unit, delta));  height_of(kind);  dims(kind) -> Vector2
## (semiancho, semilargo en m). El modelo mira a +Z, está a tamaño real y su origen es el centro de la aeronave
## (la altura de vuelo la pone la vista). Como mucho 4 nodos de dibujo por aeronave, sin luces ni partículas.

## Por encima de esta distancia a la cámara (m) no se anima.
const FAR_DIST := 120.0

## [alto sobre el origen, semiancho, semilargo]
const SPECS := {
	"helicoptero": [1.0, 1.7, 2.0],
	"caza": [0.9, 1.6, 1.95],
	"bombardero": [1.3, 3.25, 2.85],
	"halcon": [0.65, 1.85, 1.85],
	"espectro": [0.35, 3.25, 1.7],
	"nodriza": [2.0, 3.5, 4.5],
}

# Edad Digital: gris azulado y grafito
const BLUE := Color(0.29, 0.36, 0.47)
const BLUE_D := Color(0.21, 0.26, 0.35)
const GRAF := Color(0.18, 0.2, 0.25)
const EDGE := Color(0.43, 0.5, 0.61)
# Edad de la IA: titanio oscuro
const TI := Color(0.27, 0.31, 0.4)
const TI_D := Color(0.17, 0.2, 0.27)
const TI_HI := Color(0.39, 0.44, 0.54)

const DARK := Color(0.07, 0.08, 0.1)
const GLASS := Color(0.08, 0.3, 0.46)
const AMBER := Color(0.95, 0.68, 0.12)
const CYAN := Color(0.2, 0.88, 1.0)
const FIRE := Color(1.0, 0.5, 0.14)

## Turbinas de la nave nodriza (centro de cada una).
const TURBINES := [Vector3(-2.55, 0.0, 1.55), Vector3(2.55, 0.0, 1.55), Vector3(-2.55, 0.0, -2.45), Vector3(2.55, 0.0, -2.45)]


static func height_of(kind: String) -> float:
	return float((SPECS.get(kind, SPECS["caza"]) as Array)[0])


static func dims(kind: String) -> Vector2:
	var s: Array = SPECS.get(kind, SPECS["caza"])
	return Vector2(float(s[1]), float(s[2]))


static func build(u) -> Node3D:
	var rig := Rig.new()
	rig.setup(u)
	return rig


# ---------------------------------------------------------------- Geometría

## Triángulo con la cara hacia `outward`, con el mismo reparto de capas que `MeshUtil.part`.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, outward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-10:
		return
	if n.dot(outward) > 0.0:
		var t := b
		b = c
		c = t
		n = -n
	var nn := (-n).normalized()
	var is_glow := absf(col.a - MeshUtil.GLOW_A) < 0.01
	var vc := col
	if is_glow:
		vc.a = 1.0
	var layer := MeshUtil.L_NINGUNA if is_glow else MeshUtil.classify(vc)
	var uv2 := Vector2(-1.0, 0.0) if is_glow else Vector2(0.0, 0.5 if vc.s > 0.16 else 1.0)
	for p in [a, b, c]:
		st.set_color(vc.srgb_to_linear())
		st.set_normal(nn)
		st.set_uv(Vector2(float(layer + 1), 1.3))
		st.set_uv2(uv2)
		st.add_vertex(p)


## Placa extruida: polígono 2D (puede ser cóncavo) llevado a 3D por `map`, con grosor `off`.
static func _extrude(st: SurfaceTool, poly: PackedVector2Array, map: Callable, off: Vector3, col: Color) -> void:
	var idx := Geometry2D.triangulate_polygon(poly)
	var pts := PackedVector3Array()
	for p in poly:
		pts.append(map.call(p))
	var h := off * 0.5
	for i in range(0, idx.size(), 3):
		_tri(st, pts[idx[i]] + h, pts[idx[i + 1]] + h, pts[idx[i + 2]] + h, col, off)
		_tri(st, pts[idx[i]] - h, pts[idx[i + 1]] - h, pts[idx[i + 2]] - h, col, -off)
	var n := pts.size()
	var newell := Vector3.ZERO
	for i in n:
		newell += pts[i].cross(pts[(i + 1) % n])
	var sgn := 1.0 if newell.dot(off) > 0.0 else -1.0
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var out := (b - a).cross(off) * sgn
		_tri(st, a - h, b - h, a + h, col, out)
		_tri(st, a + h, b - h, b + h, col, out)


## Placa horizontal (ala) a la altura `y`; los puntos del polígono son (x, z).
static func _slab(st: SurfaceTool, poly: Array, y: float, th: float, col: Color) -> void:
	_extrude(st, PackedVector2Array(poly), func(p: Vector2) -> Vector3: return Vector3(p.x, y, p.y), Vector3(0, th, 0), col)


## Placa en un lado y su simétrica (los puntos se dan para x > 0).
static func _slabs(st: SurfaceTool, poly: Array, y: float, th: float, col: Color) -> void:
	_slab(st, poly, y, th, col)
	_slab(st, poly.map(func(p: Vector2) -> Vector2: return Vector2(-p.x, p.y)), y, th, col)


## Contorno completo de un ala simétrica a partir de su mitad derecha, de morro a cola (los puntos con x = 0 no se repiten).
static func _sym(half: Array) -> Array:
	var out: Array = half.duplicate()
	for i in range(half.size() - 1, -1, -1):
		var p: Vector2 = half[i]
		if absf(p.x) > 0.001:
			out.append(Vector2(-p.x, p.y))
	return out


## Deriva vertical: puntos (z, y), pie en x, inclinada `cant` rad hacia fuera.
static func _fin(st: SurfaceTool, poly: Array, x: float, y0: float, cant: float, th: float, col: Color) -> void:
	var sx := signf(x) if x != 0.0 else 1.0
	var k := tan(cant) * sx
	_extrude(st, PackedVector2Array(poly), func(p: Vector2) -> Vector3: return Vector3(x + (p.y - y0) * k, p.y, p.x),
		Vector3(th, 0, 0), col)


## Fuselaje facetado: secciones [z, semiancho, semialto, y] de proa a popa, con 8 caras y tapas.
static func _hull(st: SurfaceTool, secs: Array, top: Color, side: Color, bottom: Color) -> void:
	var rings: Array = []
	for s in secs:
		var r := PackedVector3Array()
		for j in 8:
			var a := TAU * (float(j) + 0.5) / 8.0
			r.append(Vector3(cos(a) * float(s[1]) * 1.082, float(s[3]) + sin(a) * float(s[2]) * 1.082, float(s[0])))
		rings.append(r)
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		var cy := (float(secs[i][3]) + float(secs[i + 1][3])) * 0.5
		for j in 8:
			var j2 := (j + 1) % 8
			var c := (a[j] + a[j2] + b[j] + b[j2]) * 0.25
			var out := Vector3(c.x, c.y - cy, 0.0)
			var col := side
			if j >= 0 and j <= 2:
				col = top
			elif j >= 4 and j <= 6:
				col = bottom
			_tri(st, a[j], b[j], a[j2], col, out)
			_tri(st, a[j2], b[j], b[j2], col, out)
	var first: PackedVector3Array = rings[0]
	var last: PackedVector3Array = rings[rings.size() - 1]
	for j in range(1, 7):
		_tri(st, first[0], first[j], first[j + 1], side, Vector3(0, 0, float(secs[0][0]) - float(secs[1][0])))
		_tri(st, last[0], last[j], last[j + 1], bottom, Vector3(0, 0, float(secs[-1][0]) - float(secs[-2][0])))


static func _line(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	UnitParts.rod(st, a, b, w, MeshUtil.glow(col))


## Línea simétrica a ambos lados.
static func _lines(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	_line(st, a, b, w, col)
	_line(st, a * Vector3(-1, 1, 1), b * Vector3(-1, 1, 1), w, col)


# ---------------------------------------------------------------- Mallas

static func body_mesh(kind: String, team: int) -> ArrayMesh:
	return MeshUtil.cached("utka:%s:%d" % [kind, team], func(st: SurfaceTool): _body(st, kind, Materials.team_color(team)))


static func _body(st: SurfaceTool, kind: String, tc: Color) -> void:
	match kind:
		"helicoptero":
			_heli(st, tc)
		"caza":
			_fighter(st, tc)
		"bombardero":
			_bomber(st, tc)
		"halcon":
			_hawk(st, tc)
		"espectro":
			_ghost(st, tc)
		_:
			_mother(st, tc)


static func _heli(st: SurfaceTool, tc: Color) -> void:
	_hull(st, [[1.6, 0.06, 0.06, -0.14], [1.2, 0.25, 0.23, -0.1], [0.6, 0.35, 0.37, -0.02], [-0.2, 0.35, 0.39, 0.0],
		[-0.65, 0.18, 0.2, 0.1]], BLUE, BLUE_D, GRAF)
	_hull(st, [[1.42, 0.09, 0.05, 0.06], [1.05, 0.22, 0.13, 0.19], [0.6, 0.23, 0.14, 0.3], [0.32, 0.13, 0.07, 0.36]], GLASS, GLASS, GLASS)
	_hull(st, [[-0.55, 0.15, 0.17, 0.12], [-2.1, 0.06, 0.07, 0.2]], BLUE, BLUE_D, GRAF)
	# Motor y mástil del rotor
	MeshUtil.box(st, Vector3(0, 0.44, -0.2), Vector3(0.52, 0.2, 0.85), GRAF)
	MeshUtil.box(st, Vector3(0, 0.555, -0.25), Vector3(0.44, 0.05, 0.7), tc)
	MeshUtil.cyl(st, Vector3(0, 0.66, -0.05), 0.07, 0.24, DARK)
	# Cola: franja, estabilizador y deriva del equipo
	MeshUtil.box(st, Vector3(0, 0.3, -1.2), Vector3(0.2, 0.06, 0.8), tc, 0.0, Vector3(0.035, 0, 0))
	_slab(st, _sym([Vector2(0, -1.55), Vector2(0.62, -1.7), Vector2(0.62, -2.0), Vector2(0, -1.9)]), 0.2, 0.06, tc)
	_fin(st, [Vector2(-1.7, 0.2), Vector2(-2.15, 0.85), Vector2(-2.38, 0.85), Vector2(-2.12, 0.1)], 0.0, 0.0, 0.0, 0.09, tc)
	# Alas cortas con cohetes
	_slabs(st, [Vector2(0.25, 0.3), Vector2(1.15, 0.12), Vector2(1.15, -0.32), Vector2(0.25, -0.4)], -0.02, 0.09, GRAF)
	_slabs(st, [Vector2(0.42, 0.21), Vector2(1.12, 0.07), Vector2(1.12, -0.27), Vector2(0.42, -0.33)], 0.035, 0.03, tc)
	for sx in [-1.0, 1.0]:
		var x: float = sx * 0.88
		UnitParts.tube(st, Vector3(x, -0.2, -0.45), Vector3(x, -0.2, 0.4), 0.14, EDGE)
		UnitParts.tube(st, Vector3(x, -0.2, 0.4), Vector3(x, -0.2, 0.45), 0.145, AMBER)
		UnitParts.tube(st, Vector3(x, -0.2, 0.45), Vector3(x, -0.2, 0.47), 0.1, DARK)
		# Patines
		var s: float = sx * 0.45
		UnitParts.tube(st, Vector3(s, -0.66, -0.6), Vector3(s, -0.66, 0.95), 0.045, DARK)
		UnitParts.tube(st, Vector3(s, -0.66, 0.95), Vector3(s, -0.54, 1.18), 0.045, DARK)
		for z in [-0.3, 0.6]:
			UnitParts.rod(st, Vector3(sx * 0.22, -0.3, z), Vector3(s, -0.66, z), 0.06, DARK)
	# Cañón de morro y sensor
	MeshUtil.sph(st, Vector3(0, -0.36, 1.05), Vector3(0.13, 0.11, 0.13), DARK)
	UnitParts.tube(st, Vector3(0, -0.4, 1.05), Vector3(0, -0.4, 1.7), 0.04, DARK)


## Rotor principal (origen en el buje). Puntas del color del equipo para que se vea girar desde arriba.
static func rotor_mesh(team: int) -> ArrayMesh:
	return MeshUtil.cached("utka:rotor:%d" % team, func(st: SurfaceTool):
		var tc := Materials.team_color(team)
		MeshUtil.cyl(st, Vector3.ZERO, 0.13, 0.1, DARK)
		for i in 4:
			var a := TAU * float(i) / 4.0
			var d := Vector3(sin(a), 0, cos(a))
			MeshUtil.box(st, d * 0.64, Vector3(0.22, 0.025, 1.08), EDGE, a)
			MeshUtil.box(st, d * 1.45, Vector3(0.25, 0.03, 0.55), tc, a))


## Rotor de cola (gira alrededor de X).
static func tail_rotor_mesh() -> ArrayMesh:
	return MeshUtil.cached("utka:tail", func(st: SurfaceTool):
		MeshUtil.cyl(st, Vector3.ZERO, 0.07, 0.08, DARK, Vector3(0, 0, PI * 0.5))
		MeshUtil.box(st, Vector3.ZERO, Vector3(0.025, 0.76, 0.09), EDGE)
		MeshUtil.box(st, Vector3.ZERO, Vector3(0.025, 0.09, 0.76), EDGE))


static func _fighter(st: SurfaceTool, tc: Color) -> void:
	_hull(st, [[2.05, 0.015, 0.015, 0.0], [1.4, 0.16, 0.13, 0.0], [0.6, 0.29, 0.22, 0.02], [-0.6, 0.42, 0.23, 0.02],
		[-1.55, 0.37, 0.19, 0.0]], BLUE, BLUE_D, GRAF)
	_hull(st, [[1.4, 0.04, 0.02, 0.13], [0.98, 0.16, 0.12, 0.24], [0.42, 0.15, 0.11, 0.27], [0.02, 0.08, 0.04, 0.25]], GLASS, GLASS, GLASS)
	# Ala en delta con borde claro y grandes paños del equipo
	_slab(st, _sym([Vector2(0, 0.95), Vector2(1.55, -0.85), Vector2(1.55, -1.18), Vector2(0.4, -1.35)]), -0.03, 0.09, BLUE)
	_slabs(st, [Vector2(0.42, 0.22), Vector2(1.42, -0.95), Vector2(0.45, -1.15)], 0.03, 0.035, tc)
	_slabs(st, [Vector2(0.32, 0.6), Vector2(1.55, -0.85), Vector2(1.52, -0.95), Vector2(0.32, 0.45)], 0.035, 0.03, EDGE)
	for sx in [-1.0, 1.0]:
		# Dos derivas inclinadas
		_fin(st, [Vector2(-0.65, 0.12), Vector2(-1.4, 0.9), Vector2(-1.76, 0.9), Vector2(-1.6, 0.12)], sx * 0.34, 0.12, 0.38, 0.07, tc)
		# Tomas de aire, misiles y toberas
		MeshUtil.box(st, Vector3(sx * 0.37, -0.08, 0.45), Vector3(0.2, 0.2, 0.7), GRAF)
		MeshUtil.box(st, Vector3(sx * 0.37, -0.08, 0.81), Vector3(0.14, 0.14, 0.02), DARK)
		for m in [Vector2(1.58, -0.75), Vector2(0.92, -0.35)]:
			var x: float = sx * m.x
			UnitParts.tube(st, Vector3(x, -0.13, m.y - 0.45), Vector3(x, -0.13, m.y + 0.4), 0.065, GRAF)
			UnitParts.spike(st, Vector3(x, -0.13, m.y + 0.4), Vector3(x, -0.13, m.y + 0.68), 0.065, AMBER)
			MeshUtil.box(st, Vector3(x, -0.13, m.y - 0.38), Vector3(0.24, 0.02, 0.12), EDGE)
		UnitParts.tube(st, Vector3(sx * 0.19, 0, -1.45), Vector3(sx * 0.19, 0, -1.82), 0.16, DARK)
		MeshUtil.cyl(st, Vector3(sx * 0.19, 0, -1.83), 0.11, 0.04, MeshUtil.glow(FIRE), Vector3(PI * 0.5, 0, 0))
	MeshUtil.box(st, Vector3(0, 0.25, -0.75), Vector3(0.16, 0.05, 1.2), GRAF)


static func _bomber(st: SurfaceTool, tc: Color) -> void:
	_hull(st, [[2.85, 0.07, 0.07, -0.02], [2.35, 0.32, 0.32, 0.0], [1.5, 0.44, 0.44, 0.0], [-1.2, 0.42, 0.44, 0.0],
		[-2.85, 0.09, 0.13, 0.18]], BLUE_D, GRAF, GRAF)
	_hull(st, [[2.52, 0.1, 0.05, 0.22], [2.12, 0.28, 0.1, 0.38], [1.68, 0.19, 0.06, 0.45]], GLASS, GLASS, GLASS)
	_slab(st, _sym([Vector2(0, 0.95), Vector2(3.25, -0.55), Vector2(3.25, -1.08), Vector2(1.2, -0.62), Vector2(0, -0.72)]),
		0.12, 0.14, BLUE_D)
	# Franjas anchas del equipo: dos en cada ala, siguiendo la flecha
	var le := func(x: float) -> float: return 0.95 - x * 0.4615
	var te := func(x: float) -> float: return lerpf(-0.72, -0.62, x / 1.2) if x < 1.2 else lerpf(-0.62, -1.08, (x - 1.2) / 2.05)
	for band in [Vector2(0.55, 0.88), Vector2(2.28, 3.2)]:
		_slabs(st, [Vector2(band.x, le.call(band.x) - 0.06), Vector2(band.y, le.call(band.y) - 0.06),
			Vector2(band.y, te.call(band.y) + 0.05), Vector2(band.x, te.call(band.x) + 0.05)], 0.2, 0.035, tc)
	# Cuatro motores adelantados
	for x in [-2.0, -1.2, 1.2, 2.0]:
		var z: float = le.call(absf(x))
		UnitParts.tube(st, Vector3(x, -0.04, z - 0.75), Vector3(x, -0.04, z + 0.48), 0.21, EDGE)
		UnitParts.tube(st, Vector3(x, -0.04, z + 0.48), Vector3(x, -0.04, z + 0.56), 0.22, GRAF)
		MeshUtil.cyl(st, Vector3(x, -0.04, z + 0.57), 0.15, 0.03, DARK, Vector3(PI * 0.5, 0, 0))
		UnitParts.tube(st, Vector3(x, -0.04, z - 0.9), Vector3(x, -0.04, z - 0.75), 0.15, DARK)
		MeshUtil.cyl(st, Vector3(x, -0.04, z - 0.91), 0.11, 0.03, MeshUtil.glow(FIRE), Vector3(PI * 0.5, 0, 0))
	# Cola
	_slab(st, _sym([Vector2(0, -1.75), Vector2(1.45, -2.42), Vector2(1.45, -2.8), Vector2(0, -2.6)]), 0.22, 0.1, BLUE_D)
	_slabs(st, [Vector2(0.5, -2.08), Vector2(1.4, -2.48), Vector2(1.4, -2.73), Vector2(0.5, -2.6)], 0.28, 0.03, tc)
	_fin(st, [Vector2(-1.55, 0.35), Vector2(-2.45, 1.35), Vector2(-2.92, 1.35), Vector2(-2.75, 0.25)], 0.0, 0.0, 0.0, 0.13, tc)
	# Lomo y juntas de las compuertas de bombas (abajo)
	MeshUtil.box(st, Vector3(0, 0.47, -0.2), Vector3(0.2, 0.06, 2.2), EDGE)
	for sx in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(sx * 0.17, -0.47, 0.2), Vector3(0.3, 0.03, 1.5), DARK)


## Compuertas abiertas con la bomba asomando (visibles al atacar).
static func bay_mesh() -> ArrayMesh:
	return MeshUtil.cached("utka:bay", func(st: SurfaceTool):
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.42, -0.66, 0.2), Vector3(0.05, 0.42, 1.5), EDGE, 0.0, Vector3(0, 0, 0.35 * sx))
		UnitParts.tube(st, Vector3(0, -0.66, -0.3), Vector3(0, -0.66, 0.55), 0.17, GRAF)
		UnitParts.spike(st, Vector3(0, -0.66, 0.55), Vector3(0, -0.66, 0.92), 0.17, AMBER)
		MeshUtil.box(st, Vector3(0, -0.5, 0.2), Vector3(0.55, 0.04, 1.5), MeshUtil.glow(Color(0.85, 0.2, 0.08))))


static func _hawk(st: SurfaceTool, tc: Color) -> void:
	_hull(st, [[1.95, 0.02, 0.02, -0.02], [1.2, 0.2, 0.1, 0.0], [0.2, 0.33, 0.19, 0.02], [-1.1, 0.4, 0.17, 0.0],
		[-1.6, 0.22, 0.1, 0.0]], TI, TI_D, TI_D)
	# Alas en flecha invertida (puntas adelantadas)
	var wing := [Vector2(0.28, 0.05), Vector2(1.72, 1.0), Vector2(1.9, 0.62), Vector2(1.18, -0.78), Vector2(0.3, -1.28)]
	_slabs(st, wing, -0.02, 0.085, TI)
	_slabs(st, [Vector2(0.42, -0.22), Vector2(1.66, 0.62), Vector2(1.1, -0.6), Vector2(0.45, -1.02)], 0.035, 0.035, tc)
	# Canards
	_slabs(st, [Vector2(0.14, 1.2), Vector2(0.75, 0.85), Vector2(0.75, 0.66), Vector2(0.18, 0.76)], 0.0, 0.05, TI_HI)
	_lines(st, Vector3(0.3, 0.045, 0.05), Vector3(1.72, 0.045, 1.0), 0.06, CYAN)
	_lines(st, Vector3(1.9, 0.045, 0.62), Vector3(1.18, 0.045, -0.78), 0.035, CYAN)
	_line(st, Vector3(0, 0.23, 0.2), Vector3(0, 0.2, -1.1), 0.06, CYAN)
	# Ojo sensor (sin cabina) y cola en V
	MeshUtil.box(st, Vector3(0, 0.12, 1.25), Vector3(0.26, 0.1, 0.34), DARK)
	MeshUtil.box(st, Vector3(0, 0.18, 1.33), Vector3(0.17, 0.05, 0.1), MeshUtil.glow(CYAN))
	for sx in [-1.0, 1.0]:
		_fin(st, [Vector2(-0.95, 0.1), Vector2(-1.5, 0.65), Vector2(-1.85, 0.65), Vector2(-1.55, 0.05)], sx * 0.22, 0.1, 0.75, 0.06, tc)
		MeshUtil.box(st, Vector3(sx * 0.14, 0, -1.63), Vector3(0.18, 0.1, 0.07), MeshUtil.glow(CYAN))


static func _ghost(st: SurfaceTool, tc: Color) -> void:
	# Ala volante con borde de salida en W, muy fina
	_slab(st, _sym([Vector2(0, 1.7), Vector2(3.25, -0.55), Vector2(3.0, -0.98), Vector2(1.85, -0.55), Vector2(1.0, -1.5),
		Vector2(0, -0.85)]), 0.0, 0.1, TI_D)
	_hull(st, [[1.55, 0.05, 0.02, 0.04], [0.7, 0.45, 0.17, 0.07], [-0.35, 0.52, 0.17, 0.07], [-1.0, 0.16, 0.05, 0.04]], TI, TI, TI_D)
	_slabs(st, [Vector2(0.85, 0.72), Vector2(2.75, -0.6), Vector2(1.9, -0.32), Vector2(1.05, -1.02), Vector2(0.75, -0.4)], 0.065, 0.035, tc)
	_slabs(st, [Vector2(0.0, 1.68), Vector2(3.22, -0.55), Vector2(3.15, -0.68), Vector2(0.0, 1.45)], 0.055, 0.025, TI_HI)
	_lines(st, Vector3(0.0, 0.08, 1.7), Vector3(3.25, 0.08, -0.55), 0.05, CYAN)
	_lines(st, Vector3(1.85, 0.07, -0.55), Vector3(1.0, 0.07, -1.48), 0.035, CYAN)
	for sx in [-1.0, 1.0]:
		# Tomas rasantes y salidas luminosas
		MeshUtil.box(st, Vector3(sx * 0.4, 0.23, 0.35), Vector3(0.3, 0.06, 0.34), DARK, 0.25 * sx)
		MeshUtil.box(st, Vector3(sx * 0.36, 0.16, -0.82), Vector3(0.28, 0.05, 0.14), MeshUtil.glow(CYAN))
	MeshUtil.box(st, Vector3(0, 0.26, -0.1), Vector3(0.09, 0.03, 0.8), MeshUtil.glow(CYAN))


static func _mother(st: SurfaceTool, tc: Color) -> void:
	# Casco y cubiertas escalonadas
	_hull(st, [[4.5, 0.14, 0.1, 0.0], [3.3, 0.85, 0.42, 0.0], [1.1, 1.6, 0.58, 0.0], [-2.7, 1.6, 0.58, 0.0],
		[-4.3, 1.05, 0.42, 0.0]], TI, TI_D, TI_D)
	_hull(st, [[3.0, 0.2, 0.08, 0.55], [1.2, 0.95, 0.2, 0.68], [-2.2, 0.95, 0.2, 0.68], [-3.3, 0.65, 0.12, 0.62]], TI_HI, TI, TI)
	# Puente de mando
	_hull(st, [[-1.55, 0.25, 0.12, 1.02], [-2.1, 0.55, 0.32, 1.14], [-2.75, 0.55, 0.32, 1.14], [-3.1, 0.3, 0.14, 1.04]], TI_HI, TI, TI)
	MeshUtil.box(st, Vector3(0, 1.3, -1.82), Vector3(0.62, 0.09, 0.08), MeshUtil.glow(CYAN), 0.0, Vector3(-0.5, 0, 0))
	MeshUtil.box(st, Vector3(0, 1.49, -2.45), Vector3(0.7, 0.05, 0.6), tc)
	UnitParts.tube(st, Vector3(0, 1.45, -2.9), Vector3(0, 1.95, -3.05), 0.035, DARK)
	# Grandes paños del equipo en las bandas y en la proa
	_slabs(st, [Vector2(1.02, 1.0), Vector2(1.48, 0.8), Vector2(1.48, -2.6), Vector2(1.02, -2.6)], 0.6, 0.07, tc)
	_slabs(st, [Vector2(0.0, 4.1), Vector2(0.75, 2.95), Vector2(0.75, 2.4), Vector2(0.0, 3.4)], 0.49, 0.07, tc)
	_lines(st, Vector3(0.14, 0.12, 4.5), Vector3(0.95, 0.46, 3.25), 0.09, CYAN)
	_lines(st, Vector3(0.95, 0.46, 3.25), Vector3(1.66, 0.54, 1.1), 0.09, CYAN)
	_lines(st, Vector3(1.66, 0.54, 1.1), Vector3(1.66, 0.54, -2.7), 0.09, CYAN)
	for sx in [-1.0, 1.0]:
		for i in 8:   # ventanas
			MeshUtil.box(st, Vector3(sx * 1.75, 0.05, 0.9 - 0.45 * float(i)), Vector3(0.05, 0.1, 0.2), MeshUtil.glow(AMBER))
		# Motores de popa
		UnitParts.tube(st, Vector3(sx * 0.55, 0, -4.1), Vector3(sx * 0.55, 0, -4.5), 0.3, DARK)
		MeshUtil.cyl(st, Vector3(sx * 0.55, 0, -4.51), 0.22, 0.04, MeshUtil.glow(CYAN), Vector3(PI * 0.5, 0, 0))
	# Torretas
	for t in [Vector3(0, 0.9, 1.75), Vector3(0, 0.9, 0.35), Vector3(0, 0.9, -0.95)]:
		MeshUtil.cyl(st, t, 0.36, 0.14, DARK)
		MeshUtil.shape(st, "hex", t + Vector3(0, 0.18, 0), Vector3(0.6, 0.24, 0.6), TI_HI)
		MeshUtil.box(st, t + Vector3(0, 0.31, -0.05), Vector3(0.28, 0.04, 0.28), tc)
		for sx in [-1.0, 1.0]:
			UnitParts.tube(st, t + Vector3(sx * 0.12, 0.19, 0.15), t + Vector3(sx * 0.12, 0.19, 0.85), 0.05, DARK)
			MeshUtil.sph(st, t + Vector3(sx * 0.12, 0.19, 0.86), Vector3(0.05, 0.05, 0.05), MeshUtil.glow(CYAN))
	# Cuatro toberas anulares con sus brazos
	for c in TURBINES:
		var sx := signf(c.x)
		UnitParts.rod(st, Vector3(sx * 1.4, 0.0, c.z), Vector3(c.x - sx * 0.85, 0.0, c.z), 0.5, TI, 0.22)
		for i in 16:
			var a := TAU * float(i) / 16.0
			var d := Vector3(cos(a), 0, sin(a))
			MeshUtil.box(st, c + d * 0.86, Vector3(0.2, 0.42, 0.36), TI_D, -a)
			MeshUtil.box(st, c + d * 0.89 + Vector3(0, 0.23, 0), Vector3(0.22, 0.06, 0.38), tc, -a)
			MeshUtil.box(st, c + d * 0.75 + Vector3(0, 0.16, 0), Vector3(0.04, 0.06, 0.31), MeshUtil.glow(CYAN), -a)
		for i in 3:   # soportes del eje
			var a := TAU * float(i) / 3.0 + 0.5
			UnitParts.rod(st, c + Vector3(0, -0.18, 0), c + Vector3(cos(a) * 0.8, -0.18, sin(a) * 0.8), 0.08, DARK)


## Álabes de una turbina de la nodriza (una sola malla repetida con MultiMesh).
static func turbine_mesh() -> ArrayMesh:
	return MeshUtil.cached("utka:turb", func(st: SurfaceTool):
		MeshUtil.cyl(st, Vector3.ZERO, 0.2, 0.18, TI_HI)
		MeshUtil.sph(st, Vector3(0, 0.1, 0), Vector3(0.11, 0.07, 0.11), MeshUtil.glow(CYAN))
		for i in 5:
			var a := TAU * float(i) / 5.0
			MeshUtil.box(st, Vector3(sin(a) * 0.44, 0, cos(a) * 0.44), Vector3(0.24, 0.035, 0.54), EDGE, a, Vector3(0, 0, 0.3)))


## Luces de navegación: roja a babor (+X), verde a estribor y una ámbar en la cola.
static func lights_mesh(kind: String) -> ArrayMesh:
	return MeshUtil.cached("utka:nav:%s" % kind, func(st: SurfaceTool):
		var tip := Vector3(1.2, 0.02, -0.1)
		var tail := Vector3(0, 0.9, -2.3)
		match kind:
			"caza":
				tip = Vector3(1.58, 0.0, -1.2)
				tail = Vector3(0, 0.3, -1.5)
			"bombardero":
				tip = Vector3(3.27, 0.2, -0.8)
				tail = Vector3(0, 1.4, -2.7)
			"halcon":
				tip = Vector3(1.86, 0.06, 0.72)
				tail = Vector3(0, 0.24, -1.4)
			"espectro":
				tip = Vector3(3.22, 0.08, -0.68)
				tail = Vector3(0, 0.29, -0.6)
			"nodriza":
				tip = Vector3(3.5, 0.3, 1.55)
				tail = Vector3(0, 2.0, -3.05)
		var s := 0.15 if kind == "nodriza" else 0.1
		MeshUtil.sph(st, tip, Vector3(s, s, s), MeshUtil.glow(Color(1.0, 0.16, 0.12)))
		MeshUtil.sph(st, tip * Vector3(-1, 1, 1), Vector3(s, s, s), MeshUtil.glow(Color(0.2, 1.0, 0.35)))
		MeshUtil.sph(st, tail, Vector3(s, s, s), MeshUtil.glow(AMBER)))


## Destellos de disparo en las bocas (apuntan a +Z).
static func flash_mesh(kind: String) -> ArrayMesh:
	return MeshUtil.cached("utka:flash:%s" % kind, func(st: SurfaceTool):
		var muzzles: Array = []
		var col := Color(1.0, 0.78, 0.25)
		var k := 1.0
		match kind:
			"helicoptero":
				muzzles = [Vector3(0, -0.4, 1.72), Vector3(-0.88, -0.2, 0.5), Vector3(0.88, -0.2, 0.5)]
			"caza":
				muzzles = [Vector3(-0.45, -0.05, 1.05), Vector3(0.45, -0.05, 1.05)]
			"halcon":
				muzzles = [Vector3(-0.42, 0.0, 0.95), Vector3(0.42, 0.0, 0.95)]
				col = Color(0.35, 0.95, 1.0)
			"nodriza":
				for t in [Vector3(0, 0.9, 1.75), Vector3(0, 0.9, 0.35), Vector3(0, 0.9, -0.95)]:
					muzzles.append(t + Vector3(-0.12, 0.19, 0.92))
					muzzles.append(t + Vector3(0.12, 0.19, 0.92))
				col = Color(0.35, 0.95, 1.0)
				k = 1.2
		for m in muzzles:
			MeshUtil.sph(st, m, Vector3(0.09, 0.09, 0.09) * k, MeshUtil.glow(col))
			UnitParts.spike(st, m, m + Vector3(0, 0, 0.55 * k), 0.11 * k, MeshUtil.glow(col)))


# ---------------------------------------------------------------- Nodo animado

class Rig extends Node3D:
	var kind := ""
	var body: Node3D          # alabeo, cabeceo y balanceo
	var rotor: MeshInstance3D
	var tail_rotor: MeshInstance3D
	var turbines: MultiMesh
	var bay: MeshInstance3D
	var lights: MeshInstance3D
	var flash: MeshInstance3D
	var _t := 0.0
	var _spin := 0.0
	var _yaw := INF
	var _roll := 0.0
	var _pitch := 0.0

	func setup(u) -> void:
		kind = u.kind
		_t = fmod(float(get_instance_id() % 997) * 0.37, TAU)
		body = Node3D.new()
		add_child(body)
		body.add_child(MeshUtil.instance(AirModel.body_mesh(kind, u.team)))
		lights = _extra(AirModel.lights_mesh(kind), Vector3.ZERO)
		match kind:
			"helicoptero":
				rotor = _extra(AirModel.rotor_mesh(u.team), Vector3(0, 0.79, -0.05))
				tail_rotor = _extra(AirModel.tail_rotor_mesh(), Vector3(0.15, 0.48, -2.12))
			"bombardero":
				bay = _extra(AirModel.bay_mesh(), Vector3.ZERO)
				bay.visible = false
			"nodriza":
				turbines = MultiMesh.new()
				turbines.transform_format = MultiMesh.TRANSFORM_3D
				turbines.mesh = AirModel.turbine_mesh()
				turbines.instance_count = AirModel.TURBINES.size()
				var mm := MultiMeshInstance3D.new()
				mm.multimesh = turbines
				mm.material_override = Materials.vertex()
				mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				body.add_child(mm)
				_spin_turbines()
		if kind in ["helicoptero", "caza", "halcon", "nodriza"]:
			flash = _extra(AirModel.flash_mesh(kind), Vector3.ZERO)
			flash.visible = false

	func _extra(mesh: Mesh, pos: Vector3) -> MeshInstance3D:
		var mi := MeshUtil.instance(mesh, false)
		mi.position = pos
		mi.set_meta("noflash", true)
		body.add_child(mi)
		return mi

	func _spin_turbines() -> void:
		for i in AirModel.TURBINES.size():
			var dir := 1.0 if (i == 0 or i == 3) else -1.0
			turbines.set_instance_transform(i, Transform3D(Basis(Vector3.UP, _spin * dir), AirModel.TURBINES[i]))

	func animate(u, delta: float) -> void:
		var attacking: bool = u.attack_anim > 0.0
		var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null and cam.global_position.distance_squared_to(global_position) > AirModel.FAR_DIST * AirModel.FAR_DIST:
			if flash != null:
				flash.visible = false
			_yaw = INF
			return
		_t += delta
		# Alabeo según el cambio de rumbo del nodo que nos lleva.
		var parent := get_parent_node_3d()
		var yaw: float = parent.rotation.y if parent != null else rotation.y
		var rate := 0.0
		if _yaw != INF and delta > 0.0:
			rate = wrapf(yaw - _yaw, -PI, PI) / delta
		_yaw = yaw
		var k := 0.3
		var limit := 0.6
		match kind:
			"helicoptero":
				k = 0.12
				limit = 0.25
			"bombardero", "espectro":
				k = 0.25
				limit = 0.38
			"nodriza":
				k = 0.05
				limit = 0.07
		var s := 1.0 - exp(-5.0 * delta)
		_roll = lerpf(_roll, clampf(-rate * k, -limit, limit), s)
		var hover := kind == "helicoptero" or kind == "nodriza"
		var lean := 0.0
		if hover and u.is_walking:
			lean = 0.15 if kind == "helicoptero" else 0.035
		_pitch = lerpf(_pitch, lean, 1.0 - exp(-3.0 * delta))
		body.rotation = Vector3(_pitch, 0.0, _roll + sin(_t * 1.3) * 0.025)
		body.position.y = sin(_t * (1.9 if hover else 1.1)) * (0.09 if hover else 0.04)
		match kind:
			"helicoptero":
				_spin = fmod(_spin + delta * 23.0, TAU)
				rotor.rotation.y = _spin
				tail_rotor.rotation.x = fmod(_spin * 2.0, TAU)
			"nodriza":
				_spin = fmod(_spin + delta * 7.0, TAU)
				_spin_turbines()
		if bay != null:
			bay.visible = attacking
		if flash != null:
			flash.visible = attacking and fmod(_t, 0.12) < 0.075
		lights.visible = fmod(_t, 1.2) < 0.75
