class_name ShipModel
extends RefCounted
## Modelos 3D de los barcos (procedurales, color por vértice y tinte del equipo, cacheados con MeshUtil como los vehículos).
## Un modelo por `kind`, con la época visible: canoa (piragua), pesquero, trirreme, galera, galeón (velas y cañones),
## fragata de vapor, destructor, submarino (casi sumergido), crucero (lanzamisiles), portadrones (cubierta plana
## con drones), leviatán (casco furtivo sin puente y cañón de riel) y carguero (mercante kharo con contenedores y misiles). Cascos de madera: dominio 4 de MeshUtil
## (claves "ushw:"); cascos de acero: dominio 3 ("ushm:"); velas de tela: dominio 1 ("ushs:").
## API:  ShipModel.build(unit) -> Node3D (con animate(unit, delta));  height_of(kind);  dims(kind) -> Vector2 (semiancho, semilargo).
## El modelo mira a +Z y la línea de flotación es y = 0 (la vista pone el nodo en WATER_Y).

const SPECS := {
	"pesquero": {"L": 3.4, "W": 1.3, "D": 0.30, "F": 0.50, "stern": 0.85, "bow": 1.4, "sheer": 0.18, "H": 2.0},
	"piragua": {"L": 3.0, "W": 0.72, "D": 0.20, "F": 0.30, "stern": 0.2, "bow": 1.2, "sheer": 0.16, "H": 1.3},
	"trirreme": {"L": 5.0, "W": 1.15, "D": 0.34, "F": 0.55, "stern": 0.4, "bow": 1.5, "sheer": 0.5, "H": 3.4},
	"galera": {"L": 5.6, "W": 1.5, "D": 0.42, "F": 0.65, "stern": 0.7, "bow": 1.5, "sheer": 0.35, "H": 3.8},
	"galeon": {"L": 6.4, "W": 2.1, "D": 0.8, "F": 1.0, "stern": 0.75, "bow": 1.7, "sheer": 0.55, "H": 5.6},
	"fragata": {"L": 7.0, "W": 1.8, "D": 0.6, "F": 0.85, "stern": 0.8, "bow": 1.8, "sheer": 0.3, "H": 4.4},
	"destructor": {"L": 7.8, "W": 1.25, "D": 0.4, "F": 0.7, "stern": 0.78, "bow": 1.5, "sheer": 0.35, "H": 3.0},
	"submarino": {"L": 7.0, "W": 1.15, "D": 0.5, "F": 0.2, "H": 1.9},
	"crucero": {"L": 9.0, "W": 1.5, "D": 0.5, "F": 0.8, "stern": 0.8, "bow": 1.5, "sheer": 0.3, "H": 3.6},
	"portadrones": {"L": 9.6, "W": 1.9, "D": 0.55, "F": 0.85, "stern": 0.9, "bow": 1.8, "sheer": 0.12, "H": 3.6},
	"carguero": {"L": 9.4, "W": 2.5, "D": 0.7, "F": 0.95, "stern": 0.9, "bow": 2.6, "sheer": 0.22, "H": 4.3},
	"leviatan": {"L": 10.0, "W": 2.0, "D": 0.6, "F": 0.55, "stern": 0.85, "bow": 1.15, "sheer": 0.28, "H": 2.6},
}
const SEGS := 12
const WOOD_HI := Color(0.45, 0.3, 0.17)
const WOOD_LO := Color(0.27, 0.18, 0.11)
const DECK := Color(0.6, 0.45, 0.28)
const CLOTH := Color(0.92, 0.9, 0.82)
const STEEL := Color(0.55, 0.58, 0.62)
const STEEL_D := Color(0.34, 0.37, 0.41)
const DARK := Color(0.14, 0.14, 0.16)
const GOLD := Color(0.85, 0.68, 0.25)


static func spec(kind: String) -> Dictionary:
	return SPECS.get(kind, SPECS["pesquero"])


## Altura (m) del punto más alto del barco (barras de vida).
static func height_of(kind: String) -> float:
	return float(spec(kind)["H"])


## Semiancho y semilargo (m) del casco, para el disco y el anillo de selección.
static func dims(kind: String) -> Vector2:
	var s := spec(kind)
	return Vector2(float(s["W"]) * 0.5, float(s["L"]) * 0.5)


static func build(u) -> Node3D:
	var rig := Rig.new()
	rig.setup(u)
	return rig


# ---------------------------------------------------------------- Geometría base (casco por secciones)

## Vértice con el mismo reparto de capas de textura que `MeshUtil.part`.
static func _vtx(st: SurfaceTool, p: Vector3, n: Vector3, col: Color, layer: int) -> void:
	st.set_color(col.srgb_to_linear())
	var dom := MeshUtil.domain
	st.set_normal(n)
	st.set_uv(Vector2(float(layer + 1), 2.4 if dom == 1 else (1.3 if dom == 3 else 1.0)))
	st.set_uv2(Vector2(0.0, 0.5 if (dom == 3 and col.s > 0.16) else 1.0))
	st.add_vertex(p)


## Triángulo con la cara hacia `outward` (la orientación de los vértices se corrige sola).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, outward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-9:
		return
	if n.dot(outward) > 0.0:
		var t := b
		b = c
		c = t
		n = -n
	var nn := (-n).normalized()
	var layer := MeshUtil.classify(col)
	_vtx(st, a, nn, col, layer)
	_vtx(st, b, nn, col, layer)
	_vtx(st, c, nn, col, layer)


## Une anillos consecutivos (todos con los mismos K puntos). `cols`: un color por tramo. `cy`: altura del eje, para orientar.
static func _loft(st: SurfaceTool, rings: Array, cols: Array, cy: float, closed: bool) -> void:
	var k: int = (rings[0] as PackedVector3Array).size()
	var segs := k if closed else k - 1
	for i in rings.size() - 1:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		for j in segs:
			var j2 := (j + 1) % k
			var c := (a[j] + a[j2] + b[j] + b[j2]) * 0.25
			var out := Vector3(c.x, c.y - cy, 0.0)
			var col: Color = cols[j]
			_tri(st, a[j], b[j], a[j2], col, out)
			_tri(st, a[j2], b[j], b[j2], col, out)


static func _w_at(s: Dictionary, t: float) -> float:
	var bf := lerpf(float(s.get("stern", 0.75)), 1.0, smoothstep(0.0, 0.35, t))
	bf *= 1.0 - pow(maxf(0.0, (t - 0.55) / 0.45), float(s.get("bow", 1.6)))
	return maxf(float(s["W"]) * 0.5 * bf, 0.02)


static func _top_at(s: Dictionary, t: float) -> float:
	return float(s["F"]) + float(s.get("sheer", 0.0)) * (pow(t, 3.0) + 0.5 * pow(1.0 - t, 3.0))


static func _d_at(s: Dictionary, t: float) -> float:
	return float(s["D"]) * (1.0 - 0.45 * t * t) * (0.75 + 0.25 * smoothstep(0.0, 0.25, t))


## Cubierta (y) a la altura z del casco.
static func _deck_y(s: Dictionary, z: float) -> float:
	return _top_at(s, clampf(z / float(s["L"]) + 0.5, 0.0, 1.0))


static func _hull_ring(s: Dictionary, t: float) -> PackedVector3Array:
	var z := (t - 0.5) * float(s["L"])
	var w := _w_at(s, t)
	var top := _top_at(s, t)
	var d := _d_at(s, t)
	var sw := minf(0.16, top * 0.35)
	return PackedVector3Array([
		Vector3(-w, top, z), Vector3(-w, top - sw, z), Vector3(-w, 0.0, z), Vector3(-w * 0.8, -d * 0.55, z),
		Vector3(-w * 0.35, -d * 0.9, z), Vector3(0.0, -d, z), Vector3(w * 0.35, -d * 0.9, z),
		Vector3(w * 0.8, -d * 0.55, z), Vector3(w, 0.0, z), Vector3(w, top - sw, z), Vector3(w, top, z)])


## Casco abierto con cubierta y espejo de popa: colores de la obra muerta, la banda, la obra viva y la cubierta.
static func _hull(st: SurfaceTool, s: Dictionary, hi: Color, lo: Color, stripe: Color, deck: Color) -> void:
	var rings: Array = []
	for i in SEGS + 1:
		rings.append(_hull_ring(s, float(i) / float(SEGS)))
	_loft(st, rings, [stripe, hi, lo, lo, lo, lo, lo, lo, hi, stripe], 0.0, false)
	for i in SEGS:
		var a: PackedVector3Array = rings[i]
		var b: PackedVector3Array = rings[i + 1]
		_tri(st, a[0], b[0], a[10], deck, Vector3.UP)
		_tri(st, a[10], b[0], b[10], deck, Vector3.UP)
	var r0: PackedVector3Array = rings[0]
	for j in range(1, r0.size() - 1):
		_tri(st, r0[0], r0[j], r0[j + 1], hi, Vector3(0, 0, -1))


## Casco cerrado de sección redonda (submarino): radio r(t) por la forma de la nariz y la cola.
static func _tube(st: SurfaceTool, length: float, r_max: float, yc: float, col: Color) -> void:
	var rings: Array = []
	var n := 14
	for i in n + 1:
		var t := float(i) / float(n)
		var r := r_max * pow(sin(PI * clampf(t, 0.02, 0.98)), 0.55) * lerpf(0.45, 1.0, smoothstep(0.0, 0.55, t))
		var z := (t - 0.5) * length
		var ring := PackedVector3Array()
		for k in 12:
			var a := TAU * float(k) / 12.0
			ring.append(Vector3(cos(a) * r, yc + sin(a) * r * 0.95, z))
		rings.append(ring)
	var cols: Array = []
	for k in 12:
		cols.append(col if k < 7 else col.darkened(0.25))
	_loft(st, rings, cols, yc, true)


# ---------------------------------------------------------------- Piezas

static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	UnitParts.rod(st, a, b, w, col)


static func _mast(st: SurfaceTool, base: Vector3, h: float, r: float, col: Color) -> void:
	UnitParts.tube(st, base, base + Vector3(0, h, 0), r, col)


## Línea de portas de cañón a ambos lados (cajas oscuras y bocas de cañón) entre t0 y t1.
static func _gun_ports(st: SurfaceTool, s: Dictionary, n: int, t0: float, t1: float, y: float, port_col: Color, muzzle: bool) -> void:
	for i in n:
		var t := lerpf(t0, t1, (float(i) + 0.5) / float(n))
		var z := (t - 0.5) * float(s["L"])
		var w := _w_at(s, t)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * (w + 0.005), y, z), Vector3(0.06, 0.2, 0.26), port_col)
			if muzzle:
				UnitParts.tube(st, Vector3(sx * (w - 0.05), y, z), Vector3(sx * (w + 0.2), y, z), 0.05, DARK)


## Banda y proa de la bandera: asta con una tela pequeña del equipo.
static func _pennant(st: SurfaceTool, base: Vector3, h: float, team: Color) -> void:
	_rod(st, base, base + Vector3(0, h, 0), 0.04, Color(0.8, 0.78, 0.72))
	MeshUtil.box(st, base + Vector3(0, h - 0.12, -0.22), Vector3(0.03, 0.22, 0.42), team)


## Vela cuadrada: «almohada» de tela con el emblema del equipo en el centro.
static func _square_sail(st: SurfaceTool, pos: Vector3, w: float, h: float, team: Color, emblem: bool) -> void:
	MeshUtil.shape(st, "lowsph", pos, Vector3(w, h, 0.55), CLOTH)
	if emblem:
		MeshUtil.shape(st, "lowsph", pos + Vector3(0, 0, 0.02), Vector3(w * 0.45, h * 0.4, 0.6), team)


# ---------------------------------------------------------------- Mallas por tipo (cacheadas)

static func hull_mesh(kind: String, team: int) -> ArrayMesh:
	var wood := kind in ["pesquero", "piragua", "trirreme", "galera", "galeon"]
	var key := "%s:%s:%d" % ["ushw" if wood else "ushm", kind, team]
	return MeshUtil.cached(key, func(st: SurfaceTool):
		var s := spec(kind)
		var tc := Materials.team_color(team)
		match kind:
			"pesquero":
				_hull(st, s, Color(0.3, 0.5, 0.62), Color(0.32, 0.18, 0.13), Color(0.93, 0.9, 0.85), Color(0.55, 0.42, 0.27))
				MeshUtil.box(st, Vector3(0, 0.78, -0.95), Vector3(0.8, 0.56, 0.78), Color(0.88, 0.86, 0.8))   # caseta
				MeshUtil.box(st, Vector3(0, 1.1, -0.95), Vector3(0.95, 0.1, 0.92), tc)
				MeshUtil.box(st, Vector3(0.41, 0.82, -0.95), Vector3(0.03, 0.2, 0.3), Color(0.22, 0.3, 0.35))
				MeshUtil.box(st, Vector3(-0.41, 0.82, -0.95), Vector3(0.03, 0.2, 0.3), Color(0.22, 0.3, 0.35))
				_mast(st, Vector3(0, 0.5, 0.75), 1.5, 0.05, Color(0.5, 0.36, 0.2))
				_rod(st, Vector3(0, 1.75, 0.75), Vector3(0, 0.8, -0.1), 0.045, Color(0.5, 0.36, 0.2))   # pluma de la red
				MeshUtil.shape(st, "lowsph", Vector3(0.2, 0.62, 0.15), Vector3(0.62, 0.3, 0.7), Color(0.55, 0.62, 0.48))   # red recogida
				MeshUtil.box(st, Vector3(-0.66, 0.4, 0.3), Vector3(0.05, 0.72, 1.1), Color(0.5, 0.58, 0.46), 0.0, Vector3(0, 0, -0.25))   # red colgando
				for i in 3:
					MeshUtil.sph(st, Vector3(-0.62 - 0.03 * float(i), 0.2 + 0.2 * float(i), 0.7 - 0.35 * float(i)), Vector3(0.14, 0.14, 0.14), Color(0.95, 0.5, 0.15))   # flotadores
				MeshUtil.box(st, Vector3(0.28, 0.65, 0.5), Vector3(0.3, 0.2, 0.3), Color(0.5, 0.36, 0.2))
			"piragua":
				_hull(st, s, WOOD_HI.lightened(0.05), WOOD_HI.darkened(0.2), tc, Color(0.28, 0.19, 0.11))
				var skins := [Color(0.78, 0.6, 0.45), Color(0.62, 0.46, 0.33), Color(0.7, 0.52, 0.38)]
				for i in 3:
					var z := -0.75 + 0.75 * float(i)
					MeshUtil.box(st, Vector3(0, 0.46, z), Vector3(0.3, 0.34, 0.2), tc.lerp(Color(0.6, 0.5, 0.35), 0.25))
					MeshUtil.sph(st, Vector3(0, 0.74, z), Vector3(0.18, 0.2, 0.18), skins[i])
					MeshUtil.box(st, Vector3(0, 0.88, z), Vector3(0.2, 0.05, 0.2), Color(0.3, 0.2, 0.1))
				UnitParts.spike(st, Vector3(0, 0.5, 1.45), Vector3(0, 0.9, 1.75), 0.07, Color(0.82, 0.78, 0.6))   # punta decorada
			"trirreme":
				_hull(st, s, Color(0.62, 0.27, 0.2), WOOD_LO, Color(0.95, 0.9, 0.75), Color(0.68, 0.52, 0.33))
				UnitParts.spike(st, Vector3(0, -0.05, 2.45), Vector3(0, -0.12, 3.05), 0.14, Color(0.7, 0.5, 0.2))   # espolón de bronce
				MeshUtil.box(st, Vector3(0, 1.05, -2.5), Vector3(0.1, 0.9, 0.35), Color(0.6, 0.3, 0.2), 0.0, Vector3(0.45, 0, 0))   # aplustre
				MeshUtil.box(st, Vector3(0, 0.95, 2.4), Vector3(0.1, 0.7, 0.3), Color(0.6, 0.3, 0.2), 0.0, Vector3(-0.35, 0, 0))
				MeshUtil.sph(st, Vector3(0.0, 0.88, -2.7), Vector3(0.16, 0.16, 0.16), GOLD)
				_mast(st, Vector3(0, 0.6, 0.2), 2.85, 0.06, Color(0.5, 0.36, 0.2))
				_rod(st, Vector3(-1.2, 2.55, 0.2), Vector3(1.2, 2.55, 0.2), 0.06, Color(0.5, 0.36, 0.2))
				_pennant(st, Vector3(0, 3.4, 0.2), 0.0, tc)
				MeshUtil.box(st, Vector3(0, 0.75, -1.6), Vector3(0.7, 0.35, 0.8), Color(0.55, 0.4, 0.25))   # puesto del timonel
				MeshUtil.box(st, Vector3(0, 0.75, 1.2), Vector3(0.6, 0.25, 0.7), Color(0.55, 0.4, 0.25))
			"galera":
				_hull(st, s, WOOD_HI, WOOD_LO, tc, DECK)
				MeshUtil.box(st, Vector3(0, 0.98, 1.95), Vector3(1.0, 0.5, 1.0), WOOD_HI.darkened(0.1))   # castillo de proa
				MeshUtil.box(st, Vector3(0, 1.28, 1.95), Vector3(1.1, 0.08, 1.1), WOOD_LO)
				MeshUtil.box(st, Vector3(0, 1.1, -1.9), Vector3(1.2, 0.62, 1.15), WOOD_HI.darkened(0.1))   # castillo de popa
				MeshUtil.box(st, Vector3(0, 1.45, -1.9), Vector3(1.3, 0.08, 1.25), WOOD_LO)
				for sx in [-1.0, 1.0]:
					MeshUtil.box(st, Vector3(sx * 0.62, 1.7, -1.9), Vector3(0.05, 0.4, 1.2), WOOD_HI)
				_mast(st, Vector3(0, 0.65, 0.5), 3.1, 0.06, Color(0.5, 0.36, 0.2))
				_mast(st, Vector3(0, 0.65, -0.55), 2.4, 0.055, Color(0.5, 0.36, 0.2))
				_rod(st, Vector3(0, 3.6, 0.5), Vector3(0, 1.55, 1.6), 0.05, Color(0.5, 0.36, 0.2))
				_rod(st, Vector3(0, 2.9, -0.55), Vector3(0, 1.35, 0.35), 0.045, Color(0.5, 0.36, 0.2))
				_pennant(st, Vector3(0, 3.75, 0.5), 0.0, tc)
				UnitParts.spike(st, Vector3(0, 0.55, 2.7), Vector3(0, 0.45, 3.2), 0.1, Color(0.5, 0.45, 0.4))
				for sx in [-1.0, 1.0]:   # escudos del equipo
					for i in 5:
						MeshUtil.shape(st, "hex", Vector3(sx * (_w_at(s, 0.5) + 0.03), 0.62, -1.0 + 0.5 * float(i)), Vector3(0.28, 0.04, 0.28), tc if i % 2 == 0 else Color(0.9, 0.85, 0.7), 0.0, Vector3(0, 0, PI * 0.5))
			"galeon":
				_hull(st, s, Color(0.4, 0.26, 0.15), WOOD_LO, tc, Color(0.55, 0.4, 0.25))
				_gun_ports(st, s, 5, 0.28, 0.78, 0.55, Color(0.12, 0.09, 0.07), true)
				MeshUtil.box(st, Vector3(0, 1.4, -2.2), Vector3(1.7, 0.9, 1.5), Color(0.38, 0.25, 0.14))   # castillo de popa
				MeshUtil.box(st, Vector3(0, 1.98, -2.35), Vector3(1.5, 0.45, 1.0), Color(0.42, 0.28, 0.16))
				MeshUtil.box(st, Vector3(0, 2.25, -2.35), Vector3(1.6, 0.07, 1.1), WOOD_LO)
				MeshUtil.box(st, Vector3(0, 1.5, -2.96), Vector3(1.45, 0.45, 0.05), GOLD.darkened(0.2))   # ventanales de popa
				for i in 4:
					MeshUtil.box(st, Vector3(-0.5 + 0.33 * float(i), 1.5, -2.99), Vector3(0.18, 0.28, 0.03), Color(0.95, 0.85, 0.5))
				MeshUtil.box(st, Vector3(0, 1.1, 2.1), Vector3(1.2, 0.4, 0.9), Color(0.38, 0.25, 0.14))   # castillo de proa
				_rod(st, Vector3(0, 1.0, 2.9), Vector3(0, 1.5, 4.0), 0.1, Color(0.45, 0.32, 0.18))   # bauprés
				_mast(st, Vector3(0, 1.0, 1.5), 3.9, 0.08, Color(0.45, 0.32, 0.18))
				_mast(st, Vector3(0, 1.0, 0.2), 4.5, 0.09, Color(0.45, 0.32, 0.18))
				_mast(st, Vector3(0, 2.2, -1.9), 2.7, 0.07, Color(0.45, 0.32, 0.18))
				_rod(st, Vector3(-0.95, 2.3, 0.2), Vector3(0.95, 2.3, 0.2), 0.06, Color(0.45, 0.32, 0.18))
				_rod(st, Vector3(-0.75, 3.7, 0.2), Vector3(0.75, 3.7, 0.2), 0.05, Color(0.45, 0.32, 0.18))
				_rod(st, Vector3(-0.8, 2.1, 1.5), Vector3(0.8, 2.1, 1.5), 0.055, Color(0.45, 0.32, 0.18))
				_rod(st, Vector3(-0.6, 3.3, 1.5), Vector3(0.6, 3.3, 1.5), 0.05, Color(0.45, 0.32, 0.18))
				_pennant(st, Vector3(0, 5.5, 0.2), 0.0, tc)
				MeshUtil.sph(st, Vector3(0, 4.55, 0.2), Vector3(0.28, 0.1, 0.28), Color(0.4, 0.28, 0.16))   # cofa
				_pennant(st, Vector3(0, 4.9, -1.9), 0.0, tc)
			"fragata":
				_hull(st, s, Color(0.14, 0.15, 0.17), Color(0.28, 0.12, 0.1), Color(0.95, 0.93, 0.85), Color(0.45, 0.35, 0.22))
				_gun_ports(st, s, 4, 0.3, 0.72, 0.45, Color(0.93, 0.9, 0.82), false)
				MeshUtil.box(st, Vector3(0, 0.55, 0.2), Vector3(0.6, 0.06, 1.8), tc)   # franja del equipo sobre la cubierta
				MeshUtil.box(st, Vector3(0, 1.25, -0.05), Vector3(1.0, 0.7, 1.3), Color(0.5, 0.42, 0.3))   # caseta de máquinas
				MeshUtil.box(st, Vector3(0, 1.62, -0.05), Vector3(1.1, 0.06, 1.4), Color(0.3, 0.3, 0.32))
				UnitParts.tube(st, Vector3(0, 1.5, -0.25), Vector3(0, 3.0, -0.25), 0.3, Color(0.1, 0.1, 0.12))   # chimenea
				UnitParts.tube(st, Vector3(0, 2.7, -0.25), Vector3(0, 2.95, -0.25), 0.33, tc)
				UnitParts.tube(st, Vector3(0, 2.95, -0.25), Vector3(0, 3.1, -0.25), 0.32, Color(0.05, 0.05, 0.06))
				_mast(st, Vector3(0, 0.8, 1.9), 3.3, 0.06, Color(0.4, 0.3, 0.2))
				_mast(st, Vector3(0, 0.8, -2.0), 2.9, 0.055, Color(0.4, 0.3, 0.2))
				_rod(st, Vector3(-0.8, 3.0, 1.9), Vector3(0.8, 3.0, 1.9), 0.05, Color(0.4, 0.3, 0.2))
				_rod(st, Vector3(-0.7, 2.7, -2.0), Vector3(0.7, 2.7, -2.0), 0.05, Color(0.4, 0.3, 0.2))
				_pennant(st, Vector3(0, 4.1, 1.9), 0.0, tc)
				for sx in [-1.0, 1.0]:   # cañones en cubierta
					for zz in [1.0, 0.0, -1.0]:
						UnitParts.tube(st, Vector3(sx * 0.7, 0.85, zz * 1.1 + 0.9), Vector3(sx * 1.0, 0.9, zz * 1.1 + 0.9), 0.07, DARK)
			"destructor":
				_hull(st, s, STEEL, Color(0.36, 0.17, 0.15), tc, Color(0.4, 0.42, 0.45))
				MeshUtil.box(st, Vector3(0, 1.05, 0.8), Vector3(0.85, 0.7, 1.5), Color(0.6, 0.63, 0.67))   # puente
				MeshUtil.box(st, Vector3(0, 1.55, 0.85), Vector3(0.65, 0.45, 1.0), Color(0.58, 0.61, 0.65))
				MeshUtil.box(st, Vector3(0, 1.52, 1.36), Vector3(0.62, 0.16, 0.03), Color(0.2, 0.3, 0.38))
				_mast(st, Vector3(0, 1.75, 0.6), 1.2, 0.05, STEEL_D)
				MeshUtil.box(st, Vector3(0, 2.95, 0.6), Vector3(0.7, 0.04, 0.3), DARK)   # radar
				UnitParts.tube(st, Vector3(0, 1.0, -0.4), Vector3(0, 1.9, -0.65), 0.28, Color(0.5, 0.53, 0.57))   # chimenea inclinada
				MeshUtil.box(st, Vector3(0, 1.88, -0.65), Vector3(0.4, 0.12, 0.5), DARK)
				MeshUtil.box(st, Vector3(0, 0.82, -0.75), Vector3(0.75, 0.25, 1.1), Color(0.55, 0.58, 0.62))
				for sx in [-1.0, 1.0]:   # lanzatorpedos
					UnitParts.tube(st, Vector3(sx * 0.36, 0.95, -0.9), Vector3(sx * 0.36, 0.95, -0.2), 0.1, DARK)
				MeshUtil.sph(st, Vector3(0, 1.2, -1.5), Vector3(0.3, 0.3, 0.3), Color(0.8, 0.82, 0.84))   # CIWS
				MeshUtil.box(st, Vector3(0, 0.82, -3.3), Vector3(0.7, 0.15, 0.4), DARK)   # cargas de profundidad
				_pennant(st, Vector3(0, 2.95, 0.3), 0.0, tc)
			"submarino":
				_tube(st, float(s["L"]), 0.52, -0.3, Color(0.2, 0.23, 0.27))
				MeshUtil.box(st, Vector3(0, 0.12, 0.35), Vector3(0.36, 0.95, 1.1), Color(0.24, 0.27, 0.31))   # torreta (vela)
				MeshUtil.shape(st, "taper", Vector3(0, 0.62, 0.78), Vector3(0.3, 0.3, 0.4), Color(0.24, 0.27, 0.31), 0.0, Vector3(PI * 0.5, 0, 0))
				MeshUtil.box(st, Vector3(0, 0.28, 0.35), Vector3(0.38, 0.1, 1.0), tc)   # banda del equipo
				UnitParts.tube(st, Vector3(0, 0.55, 0.15), Vector3(0, 1.3, 0.15), 0.04, DARK)   # periscopio
				UnitParts.tube(st, Vector3(0, 1.3, 0.15), Vector3(0, 1.3, 0.35), 0.035, DARK)
				UnitParts.tube(st, Vector3(0, 0.55, -0.1), Vector3(0, 1.05, -0.1), 0.03, DARK)   # mástil de antenas
				MeshUtil.box(st, Vector3(0, 0.15, -3.1), Vector3(0.05, 0.8, 0.55), Color(0.2, 0.23, 0.27))   # timón vertical
				MeshUtil.box(st, Vector3(0, -0.3, -3.1), Vector3(1.4, 0.05, 0.5), Color(0.2, 0.23, 0.27))   # timones de profundidad
				MeshUtil.box(st, Vector3(0, -0.3, 1.6), Vector3(0.9, 0.04, 0.35), Color(0.2, 0.23, 0.27))
				MeshUtil.cyl(st, Vector3(0, -0.3, -3.5), 0.22, 0.05, DARK, Vector3(PI * 0.5, 0, 0))
			"crucero":
				_hull(st, s, Color(0.5, 0.54, 0.58), Color(0.32, 0.15, 0.14), tc, Color(0.38, 0.4, 0.43))
				MeshUtil.box(st, Vector3(0, 1.1, 1.3), Vector3(1.0, 0.8, 1.7), Color(0.6, 0.63, 0.67))   # superestructura
				MeshUtil.box(st, Vector3(0, 1.75, 1.2), Vector3(0.85, 0.6, 1.3), Color(0.58, 0.61, 0.65))
				MeshUtil.box(st, Vector3(0, 2.2, 1.0), Vector3(0.6, 0.35, 0.8), Color(0.56, 0.59, 0.63))
				MeshUtil.box(st, Vector3(0, 1.72, 1.88), Vector3(0.82, 0.16, 0.03), Color(0.2, 0.3, 0.38))
				_mast(st, Vector3(0, 2.35, 1.0), 1.1, 0.05, STEEL_D)
				MeshUtil.box(st, Vector3(0, 3.0, 1.0), Vector3(0.7, 0.35, 0.06), DARK)   # radar de matriz
				MeshUtil.box(st, Vector3(0, 2.7, 0.95), Vector3(0.06, 0.4, 0.6), DARK)
				for zz in [-0.2, -0.9]:   # chimeneas
					UnitParts.tube(st, Vector3(0, 0.9, zz), Vector3(0, 1.75, zz - 0.1), 0.24, Color(0.5, 0.53, 0.57))
					MeshUtil.box(st, Vector3(0, 1.78, zz - 0.1), Vector3(0.36, 0.1, 0.4), DARK)
				MeshUtil.box(st, Vector3(0, 0.84, 3.1), Vector3(0.8, 0.1, 1.1), Color(0.2, 0.21, 0.24))   # celdas de lanzamiento
				for i in 4:
					for j in 2:
						MeshUtil.box(st, Vector3(-0.2 + 0.4 * float(j), 0.91, 2.75 + 0.27 * float(i)), Vector3(0.28, 0.04, 0.2), Color(0.35, 0.36, 0.4))
				MeshUtil.box(st, Vector3(0, 0.84, -2.7), Vector3(0.9, 0.1, 1.5), Color(0.32, 0.34, 0.37))   # helipuerto
				MeshUtil.box(st, Vector3(0, 0.9, -2.7), Vector3(0.1, 0.02, 0.6), Color(0.95, 0.9, 0.3))
				MeshUtil.box(st, Vector3(0, 0.9, -2.7), Vector3(0.5, 0.02, 0.1), Color(0.95, 0.9, 0.3))
				MeshUtil.sph(st, Vector3(0, 1.4, 2.25), Vector3(0.3, 0.3, 0.3), Color(0.8, 0.82, 0.84))   # CIWS
				MeshUtil.sph(st, Vector3(0, 1.1, -1.7), Vector3(0.3, 0.3, 0.3), Color(0.8, 0.82, 0.84))
				_pennant(st, Vector3(0, 3.2, 1.0), 0.0, tc)
			"portadrones":
				_build_carrier(st, s, tc, team)
			"leviatan":
				_build_leviathan(st, s, tc)
			"carguero":
				_build_freighter(st, s, tc)
	)


## Portadrones: casco gris, cubierta de vuelo ancha con líneas luminosas, isla a estribor y drones aparcados.
static func _build_carrier(st: SurfaceTool, s: Dictionary, tc: Color, team: int) -> void:
	var grey := Color(0.6, 0.64, 0.7)
	var cyan := MeshUtil.glow(Color(0.3, 0.95, 1.0))
	_hull(st, s, grey, Color(0.3, 0.16, 0.16), tc, Color(0.4, 0.43, 0.47))
	var y := 1.18
	MeshUtil.box(st, Vector3(0, y - 0.2, -0.3), Vector3(1.9, 0.3, 7.6), grey.darkened(0.15))
	MeshUtil.box(st, Vector3(0, y, -0.3), Vector3(2.7, 0.14, 8.8), Color(0.22, 0.24, 0.29))
	for sx in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(sx * 1.36, y, -0.3), Vector3(0.05, 0.16, 8.6), tc)
		MeshUtil.box(st, Vector3(sx * 1.24, y + 0.08, -0.3), Vector3(0.04, 0.01, 8.4), cyan)
	for i in 9:
		MeshUtil.box(st, Vector3(-0.3, y + 0.08, -4.0 + 0.92 * float(i)), Vector3(0.09, 0.01, 0.5), cyan)
	MeshUtil.box(st, Vector3(0, y + 0.08, -4.35), Vector3(2.0, 0.01, 0.6), tc)   # popa con el color del equipo
	MeshUtil.box(st, Vector3(-0.3, y + 0.08, 3.4), Vector3(1.0, 0.01, 0.5), tc)
	# Isla
	MeshUtil.box(st, Vector3(0.93, y + 0.5, 0.2), Vector3(0.55, 0.85, 1.7), grey)
	MeshUtil.box(st, Vector3(0.93, y + 1.12, 0.35), Vector3(0.46, 0.4, 1.0), grey.lightened(0.08))
	MeshUtil.box(st, Vector3(0.93, y + 1.16, 0.86), Vector3(0.44, 0.13, 0.03), cyan)
	MeshUtil.box(st, Vector3(0.64, y + 1.16, 0.35), Vector3(0.03, 0.13, 0.9), cyan)
	MeshUtil.box(st, Vector3(0.93, y + 0.65, -0.68), Vector3(0.58, 0.3, 0.06), tc)
	_mast(st, Vector3(0.93, y + 1.3, 0.1), 0.95, 0.05, STEEL_D)
	MeshUtil.sph(st, Vector3(0.93, y + 1.55, -0.35), Vector3(0.24, 0.24, 0.24), Color(0.92, 0.93, 0.95))
	MeshUtil.box(st, Vector3(0.93, y + 2.1, 0.1), Vector3(0.6, 0.18, 0.05), DARK)
	MeshUtil.sph(st, Vector3(0.93, y + 2.28, 0.1), Vector3(0.07, 0.07, 0.07), MeshUtil.glow(Color(1.0, 0.4, 0.3)))
	_pennant(st, Vector3(0.93, y + 2.0, -0.2), 0.45, tc)
	# Drones aparcados en dos filas
	for i in 3:
		for k in 2:
			var c := Vector3(-0.85 + 1.0 * float(k), y + 0.2, -3.2 + 1.15 * float(i) + 0.3 * float(k))
			MeshUtil.box(st, c, Vector3(0.22, 0.1, 0.55), Color(0.82, 0.84, 0.87))
			MeshUtil.box(st, c + Vector3(0, 0.0, -0.05), Vector3(0.85, 0.035, 0.2), tc)
			MeshUtil.box(st, c + Vector3(0, 0.03, 0.29), Vector3(0.1, 0.05, 0.03), cyan)
			MeshUtil.box(st, c + Vector3(0, 0.1, -0.26), Vector3(0.04, 0.18, 0.12), Color(0.82, 0.84, 0.87))


## Leviatán: casco furtivo de facetas cerámicas, sin puente, con vetas luminosas; el cañón de riel va en torreta aparte.
static func _build_leviathan(st: SurfaceTool, s: Dictionary, tc: Color) -> void:
	var white := Color(0.84, 0.87, 0.9)
	var slate := Color(0.24, 0.28, 0.34)
	var cyan := MeshUtil.glow(Color(0.3, 0.95, 1.0))
	var leaf := MeshUtil.glow(Color(0.72, 0.95, 0.35))
	_hull(st, s, white, slate, tc, Color(0.66, 0.7, 0.75))
	# Carena superior de facetas: popa en cuña y flancos inclinados
	MeshUtil.box(st, Vector3(0, 0.72, -2.7), Vector3(1.5, 0.42, 2.6), white)
	MeshUtil.box(st, Vector3(0, 0.98, -2.9), Vector3(1.0, 0.22, 1.7), slate)
	MeshUtil.box(st, Vector3(0, 0.9, -1.35), Vector3(1.4, 0.14, 0.75), white, 0.0, Vector3(0.45, 0, 0))
	MeshUtil.box(st, Vector3(0, 0.88, -4.1), Vector3(1.4, 0.14, 0.75), white, 0.0, Vector3(-0.45, 0, 0))
	for sx in [-1.0, 1.0]:
		MeshUtil.box(st, Vector3(sx * 0.79, 0.74, -2.7), Vector3(0.12, 0.46, 2.5), white.darkened(0.08), 0.0, Vector3(0, 0, 0.55 * sx))
		MeshUtil.box(st, Vector3(sx * 0.9, 0.74, -2.7), Vector3(0.05, 0.14, 2.2), tc, 0.0, Vector3(0, 0, 0.55 * sx))
		MeshUtil.box(st, Vector3(sx * 0.62, 0.66, 0.4), Vector3(0.45, 0.2, 2.8), white, 0.0, Vector3(0, 0, 0.4 * sx))
		MeshUtil.box(st, Vector3(sx * 0.99, 0.4, -1.0), Vector3(0.03, 0.05, 5.4), cyan)
		# Raíz luminosa que recorre la cubierta
		UnitParts.rod(st, Vector3(sx * 0.3, 1.12, -3.6), Vector3(sx * 0.42, 1.11, -2.4), 0.05, leaf)
		UnitParts.rod(st, Vector3(sx * 0.42, 1.11, -2.4), Vector3(sx * 0.25, 0.7, -0.9), 0.045, leaf)
		UnitParts.rod(st, Vector3(sx * 0.25, 0.7, -0.9), Vector3(sx * 0.72, 0.76, 1.3), 0.035, leaf)
		UnitParts.rod(st, Vector3(sx * 0.72, 0.76, 1.3), Vector3(sx * 0.3, 0.72, 3.4), 0.03, leaf)
	MeshUtil.box(st, Vector3(0, 0.62, 0.5), Vector3(0.8, 0.1, 1.3), tc)
	MeshUtil.box(st, Vector3(0, 0.64, 2.9), Vector3(0.45, 0.06, 1.0), tc)
	MeshUtil.sph(st, Vector3(0, 1.14, -3.0), Vector3(0.26, 0.16, 0.26), MeshUtil.glow(Color(0.7, 1.0, 0.75)))


## Carguero kharo: mercante ancho con contenedores apilados, dos cápsulas de misil bajo lona, puente a popa y la
## bandera khara. Va desarmado.
static func _build_freighter(st: SurfaceTool, s: Dictionary, tc: Color) -> void:
	_hull(st, s, Color(0.2, 0.22, 0.26), Color(0.42, 0.15, 0.12), tc, Color(0.42, 0.36, 0.3))
	var y := 1.0
	# Contenedores apilados a proa
	var cols := [Color(0.62, 0.25, 0.18), Color(0.2, 0.38, 0.52), Color(0.72, 0.56, 0.2), Color(0.36, 0.42, 0.3), tc.darkened(0.1)]
	for row in 2:
		for i in 3:
			var x := -0.68 + 0.68 * float(i)
			var z := 1.5 + 1.16 * float(row)
			var n := 2 if row == 0 or i == 1 else 1
			for k in n:
				var c: Color = cols[(row * 3 + i + k * 2) % cols.size()]
				var p := Vector3(x, y + 0.27 + 0.5 * float(k), z)
				MeshUtil.box(st, p, Vector3(0.64, 0.47, 1.08), c)
				for r in 3:
					MeshUtil.box(st, p + Vector3(0, 0, -0.34 + 0.34 * float(r)), Vector3(0.66, 0.43, 0.05), c.darkened(0.3))
				MeshUtil.box(st, p + Vector3(0, 0, 0.545), Vector3(0.04, 0.4, 0.02), Color(0.15, 0.15, 0.16))
	# Dos cápsulas de misil en sus cunas, tapadas a medias con lona (asoman las ojivas)
	var tarp := Color(0.45, 0.43, 0.27)
	for sx in [-1.0, 1.0]:
		var x2: float = sx * 0.55
		for z2 in [-1.3, 0.0]:
			MeshUtil.box(st, Vector3(x2, y + 0.12, z2), Vector3(0.66, 0.22, 0.2), DARK)
		UnitParts.tube(st, Vector3(x2, y + 0.5, -1.8), Vector3(x2, y + 0.5, 0.45), 0.31, Color(0.82, 0.83, 0.8))
		UnitParts.spike(st, Vector3(x2, y + 0.5, 0.45), Vector3(x2, y + 0.5, 1.05), 0.31, Color(0.82, 0.14, 0.1))
		UnitParts.tube(st, Vector3(x2, y + 0.5, 0.27), Vector3(x2, y + 0.5, 0.42), 0.33, Color(0.95, 0.75, 0.1))
		MeshUtil.box(st, Vector3(x2, y + 0.82, -0.75), Vector3(0.62, 0.08, 1.55), tarp)
		for side in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(x2 + side * 0.36, y + 0.6, -0.75), Vector3(0.07, 0.5, 1.55), tarp.darkened(0.08), 0.0, Vector3(0, 0, side * 0.45))
		for z3 in [-1.35, -0.75, -0.15]:
			MeshUtil.box(st, Vector3(x2, y + 0.875, z3), Vector3(0.66, 0.025, 0.05), DARK)   # cinchas
	# Puente a popa
	var white := Color(0.85, 0.84, 0.78)
	MeshUtil.box(st, Vector3(0, y + 0.45, -3.15), Vector3(1.9, 0.9, 1.3), white)
	MeshUtil.box(st, Vector3(0, y + 1.2, -3.2), Vector3(1.6, 0.6, 1.0), white)
	MeshUtil.box(st, Vector3(0, y + 1.75, -3.15), Vector3(2.3, 0.5, 0.85), white)
	MeshUtil.box(st, Vector3(0, y + 1.8, -2.72), Vector3(2.15, 0.2, 0.03), Color(0.14, 0.24, 0.32))
	MeshUtil.box(st, Vector3(0, y + 1.25, -2.69), Vector3(1.4, 0.16, 0.03), Color(0.14, 0.24, 0.32))
	MeshUtil.box(st, Vector3(0, y + 2.04, -3.15), Vector3(2.4, 0.08, 0.95), tc)
	UnitParts.tube(st, Vector3(0, y + 0.9, -3.9), Vector3(0, y + 2.45, -3.98), 0.27, Color(0.16, 0.16, 0.18))
	UnitParts.tube(st, Vector3(0, y + 1.95, -3.955), Vector3(0, y + 2.2, -3.968), 0.3, tc)
	# Bandera khara: paño granate con franja negra y rombo del equipo
	_mast(st, Vector3(0, y + 2.05, -2.95), 1.45, 0.045, STEEL_D)
	MeshUtil.box(st, Vector3(0, y + 3.15, -3.5), Vector3(0.04, 0.66, 1.05), Color(0.34, 0.05, 0.06))
	MeshUtil.box(st, Vector3(0, y + 2.9, -3.5), Vector3(0.05, 0.14, 1.06), DARK)
	MeshUtil.box(st, Vector3(0, y + 3.22, -3.45), Vector3(0.06, 0.28, 0.28), tc, 0.0, Vector3(PI * 0.25, 0, 0))
	# Grúa de cubierta y mástil de proa
	_mast(st, Vector3(0, y, 3.75), 1.5, 0.06, Color(0.72, 0.56, 0.2))
	_rod(st, Vector3(0, y + 1.4, 3.75), Vector3(0, y + 1.0, 3.0), 0.05, Color(0.72, 0.56, 0.2))


## Torreta del cañón de riel (gira) y sus dos raíles (retroceden).
static func rail_turret_mesh(team: int) -> ArrayMesh:
	return MeshUtil.cached("ushm:rt:%d" % team, func(st: SurfaceTool):
		var tc := Materials.team_color(team)
		var white := Color(0.84, 0.87, 0.9)
		MeshUtil.cyl(st, Vector3(0, 0.04, 0), 0.72, 0.14, Color(0.24, 0.28, 0.34))
		MeshUtil.box(st, Vector3(0, 0.3, -0.2), Vector3(0.95, 0.42, 1.1), white)
		MeshUtil.box(st, Vector3(0, 0.54, -0.3), Vector3(0.66, 0.1, 0.8), tc)
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.52, 0.27, -0.2), Vector3(0.14, 0.36, 0.95), white.darkened(0.1), 0.0, Vector3(0, 0, 0.45 * sx))
			MeshUtil.box(st, Vector3(sx * 0.5, 0.3, 0.36), Vector3(0.05, 0.14, 0.05), MeshUtil.glow(Color(0.3, 0.95, 1.0))))


static func rail_barrel_mesh() -> ArrayMesh:
	return MeshUtil.cached("ushm:rb", func(st: SurfaceTool):
		var cyan := MeshUtil.glow(Color(0.3, 0.95, 1.0))
		for sx in [-1.0, 1.0]:
			MeshUtil.box(st, Vector3(sx * 0.17, 0.0, 1.45), Vector3(0.13, 0.2, 2.9), Color(0.84, 0.87, 0.9))
			MeshUtil.box(st, Vector3(sx * 0.095, 0.0, 1.45), Vector3(0.025, 0.08, 2.8), cyan)
			MeshUtil.box(st, Vector3(sx * 0.17, 0.11, 1.45), Vector3(0.05, 0.02, 2.7), cyan)
		for i in 4:
			MeshUtil.box(st, Vector3(0, -0.11, 0.3 + 0.75 * float(i)), Vector3(0.52, 0.08, 0.14), Color(0.24, 0.28, 0.34))
	)


## Velas de tela (null si el barco no lleva).
static func sail_mesh(kind: String, team: int) -> ArrayMesh:
	if not kind in ["pesquero", "trirreme", "galera", "galeon", "fragata"]:
		return null
	return MeshUtil.cached("ushs:%s:%d" % [kind, team], func(st: SurfaceTool):
		var tc := Materials.team_color(team)
		match kind:
			"pesquero":
				MeshUtil.prism(st, Vector3(0.0, 1.15, 0.45), Vector3(0.1, 1.2, 0.9), Color(0.85, 0.78, 0.62), 0.0)
			"trirreme":
				_square_sail(st, Vector3(0, 1.65, 0.28), 2.2, 1.65, tc, false)
				MeshUtil.shape(st, "lowsph", Vector3(0, 1.0, 0.3), Vector3(2.0, 0.18, 0.5), Color(0.95, 0.9, 0.75))   # franja inferior clara
			"galera":
				MeshUtil.prism(st, Vector3(0, 2.4, 0.9), Vector3(0.12, 2.2, 2.2), CLOTH, 0.0)
				MeshUtil.prism(st, Vector3(0, 1.95, -0.2), Vector3(0.1, 1.6, 1.6), CLOTH.darkened(0.04), 0.0)
				MeshUtil.shape(st, "lowsph", Vector3(0, 2.6, 0.55), Vector3(0.14, 0.5, 0.7), tc)
			"galeon":
				_square_sail(st, Vector3(0, 3.0, 0.2), 1.9, 1.3, tc, true)
				_square_sail(st, Vector3(0, 4.3, 0.2), 1.45, 0.9, tc, false)
				_square_sail(st, Vector3(0, 2.7, 1.5), 1.7, 1.1, tc, true)
				_square_sail(st, Vector3(0, 3.75, 1.5), 1.2, 0.75, tc, false)
				MeshUtil.prism(st, Vector3(0, 3.0, -1.9), Vector3(0.1, 1.5, 1.5), CLOTH, 0.0)   # mesana latina
				MeshUtil.prism(st, Vector3(0, 1.45, 3.1), Vector3(0.08, 0.8, 1.0), CLOTH.darkened(0.05), 0.0)   # foque
			"fragata":
				_square_sail(st, Vector3(0, 2.0, 1.9), 1.5, 1.0, tc, false)
				_square_sail(st, Vector3(0, 1.9, -2.0), 1.3, 0.9, tc, false)
				MeshUtil.shape(st, "lowsph", Vector3(0, 2.0, 1.9), Vector3(1.55, 0.14, 0.6), Color(0.93, 0.92, 0.88))
	)


## Remo o pala (apunta hacia +X desde el ojo del remo; la vista lo gira para el otro costado).
static func oar_mesh(kind: String) -> ArrayMesh:
	return MeshUtil.cached("ushw:oar:%s" % kind, func(st: SurfaceTool):
		var ln := 0.95 if kind == "piragua" else (1.5 if kind == "trirreme" else 1.35)
		var col := Color(0.55, 0.4, 0.24)
		UnitParts.rod(st, Vector3(-0.2, 0.12, 0), Vector3(ln, -0.3, 0), 0.035, col)
		MeshUtil.box(st, Vector3(ln + 0.12, -0.34, 0), Vector3(0.3, 0.025, 0.11), col.lightened(0.1), 0.0, Vector3(0, 0, -0.3))
	)


## Torreta de cañones del destructor o lanzador del crucero (gira hacia el objetivo).
static func turret_mesh(kind: String, team: int) -> ArrayMesh:
	return MeshUtil.cached("ushm:tur:%s:%d" % [kind, team], func(st: SurfaceTool):
		if kind == "destructor":
			MeshUtil.box(st, Vector3(0, 0.12, -0.05), Vector3(0.62, 0.3, 0.8), Color(0.55, 0.58, 0.62))
			MeshUtil.box(st, Vector3(0, 0.3, 0.1), Vector3(0.5, 0.14, 0.55), Color(0.52, 0.55, 0.59), 0.0, Vector3(-0.15, 0, 0))
			MeshUtil.box(st, Vector3(0, 0.05, 0.0), Vector3(0.7, 0.1, 0.9), Color(0.4, 0.42, 0.45))
		else:
			MeshUtil.box(st, Vector3(0, 0.1, 0.0), Vector3(0.9, 0.2, 1.0), Color(0.4, 0.42, 0.46))
			for i in 4:
				UnitParts.tube(st, Vector3(-0.3 + 0.2 * float(i), 0.3, -0.35), Vector3(-0.3 + 0.2 * float(i), 0.5, 0.4), 0.075, Color(0.72, 0.74, 0.76))
				UnitParts.spike(st, Vector3(-0.3 + 0.2 * float(i), 0.5, 0.4), Vector3(-0.3 + 0.2 * float(i), 0.57, 0.52), 0.07, Color(0.85, 0.2, 0.15))
	)


static func barrel_mesh() -> ArrayMesh:
	return MeshUtil.cached("ushm:barrel", func(st: SurfaceTool):
		UnitParts.tube(st, Vector3(-0.12, 0.0, 0.0), Vector3(-0.12, 0.0, 1.2), 0.065, Color(0.3, 0.32, 0.35))
		UnitParts.tube(st, Vector3(0.12, 0.0, 0.0), Vector3(0.12, 0.0, 1.2), 0.065, Color(0.3, 0.32, 0.35))
		MeshUtil.box(st, Vector3(0, 0.0, 0.05), Vector3(0.4, 0.16, 0.3), Color(0.5, 0.53, 0.57))
	)


# ---------------------------------------------------------------- Nodo animado

class Rig extends Node3D:
	var kind := ""
	var sp: Dictionary
	var hull_root: Node3D
	var wake: MeshInstance3D
	var oars: Array = []        # [nodo, lado (1 derecha, -1 izquierda), fase]
	var turrets: Array = []     # [nodo de la torreta, nodo del cañón o null]
	var flashes: Array = []     # [nodo, lado] destellos de andanada (lado 0: fijo)
	var _t := 0.0
	var _ph := 0.0
	var _wake_k := 0.0
	var _turret_yaw: Array = []
	var _bob := 0.05
	var _roll := 0.035
	var _pitch := 0.02
	var _smoke: CPUParticles3D
	var flyers: Array = []      # drones del portadrones: [nodo, fase]

	func setup(u) -> void:
		kind = u.kind
		sp = ShipModel.spec(kind)
		_ph = float(absi(hash(int(u.get_instance_id()))) % 628) * 0.01
		_t = _ph
		hull_root = Node3D.new()
		add_child(hull_root)
		var hull := MeshUtil.instance(ShipModel.hull_mesh(kind, u.team))
		hull_root.add_child(hull)
		var sm := ShipModel.sail_mesh(kind, u.team)
		if sm != null:
			var sails := MeshUtil.instance(sm)
			hull_root.add_child(sails)
		if kind == "submarino":
			_bob = 0.025
			_roll = 0.02
			_pitch = 0.012
		elif kind in ["destructor", "crucero", "fragata", "portadrones", "leviatan", "carguero"]:
			_bob = 0.035
			_roll = 0.022
			_pitch = 0.014
		_build_oars()
		_build_turrets(u)
		_build_flashes()
		_build_wake()
		if kind == "portadrones":
			for i in 3:
				var n := Node3D.new()
				n.add_child(MeshUtil.instance(UnitFuture.drone_mesh(u.team), false))
				add_child(n)
				flyers.append([n, float(i) * TAU / 3.0])
			_pose_flyers()
		if kind == "fragata":
			_smoke = FxView.smoke(hull_root, Vector3(0, 3.15, -0.25), 0.55, true)
		elif kind == "carguero":
			_smoke = FxView.smoke(hull_root, Vector3(0, 3.55, -3.98), 0.4, true)
		set_process(false)

	## Drones que patrullan sobre el portadrones.
	func _pose_flyers() -> void:
		for f in flyers:
			var a: float = float(f[1]) + _t * 0.55
			var n: Node3D = f[0]
			n.position = Vector3(cos(a) * 2.1, 3.0 + 0.3 * sin(_t * 1.3 + float(f[1])), sin(a) * 3.4)
			n.rotation = Vector3(0.1, atan2(-sin(a) * 2.1, cos(a) * 3.4), -0.2)

	func _build_oars() -> void:
		var cfg := {"piragua": [3, 0.4, 0.42, -0.75, 0.75], "trirreme": [8, 0.58, 0.55, -1.7, 1.5], "galera": [6, 0.75, 0.62, -1.2, 1.4]}
		if not cfg.has(kind):
			return
		var c: Array = cfg[kind]
		var mesh := ShipModel.oar_mesh(kind)
		for side in [1, -1]:
			for i in int(c[0]):
				var n := Node3D.new()
				var z: float = lerpf(float(c[3]), float(c[4]), float(i) / float(maxi(int(c[0]) - 1, 1)))
				n.position = Vector3(float(side) * float(c[1]), float(c[2]), z)
				n.add_child(MeshUtil.instance(mesh, false))
				hull_root.add_child(n)
				oars.append([n, side, float(i) * 0.55])

	func _build_turrets(u) -> void:
		if kind == "leviatan":
			var ln := Node3D.new()
			ln.position = Vector3(0, 0.66, 1.9)
			ln.add_child(MeshUtil.instance(ShipModel.rail_turret_mesh(u.team)))
			hull_root.add_child(ln)
			var lb := Node3D.new()
			lb.position = Vector3(0, 0.3, 0.2)
			lb.add_child(MeshUtil.instance(ShipModel.rail_barrel_mesh()))
			ln.add_child(lb)
			turrets.append([ln, lb])
			_turret_yaw.append(0.0)
			return
		var cfgs := {"destructor": [[Vector3(0, 0.78, 2.4), true], [Vector3(0, 0.78, -2.2), true]],
			"crucero": [[Vector3(0, 0.92, 0.2), false], [Vector3(0, 0.92, -1.45), false]]}
		if not cfgs.has(kind):
			return
		for c in cfgs[kind]:
			var tn := Node3D.new()
			tn.position = c[0]
			tn.add_child(MeshUtil.instance(ShipModel.turret_mesh(kind, u.team)))
			hull_root.add_child(tn)
			var bn: Node3D = null
			if c[1]:
				bn = Node3D.new()
				bn.position = Vector3(0, 0.3, 0.2)
				bn.add_child(MeshUtil.instance(ShipModel.barrel_mesh()))
				tn.add_child(bn)
			turrets.append([tn, bn])
			_turret_yaw.append(0.0)

	func _flash_node(parent: Node3D, pos: Vector3, sc: float) -> MeshInstance3D:
		var f := MeshInstance3D.new()
		f.mesh = UnitParts.flash_mesh()
		f.material_override = Materials.unlit(Color(0.45, 0.95, 1.0) if kind in ["portadrones", "leviatan"] else Color(1.0, 0.85, 0.4))
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.position = pos
		f.scale = Vector3(sc, sc, sc)
		f.visible = false
		f.set_meta("noflash", true)
		parent.add_child(f)
		return f

	func _build_flashes() -> void:
		if kind in ["galeon", "fragata"]:
			var w: float = float(sp["W"]) * 0.5
			for side in [-1.0, 1.0]:
				var f := _flash_node(hull_root, Vector3(side * (w + 0.35), 0.5, 0.4), 1.0)
				f.rotation.y = PI * 0.5 * side
				flashes.append([f, side])
		elif kind == "destructor":
			for t in turrets:
				flashes.append([_flash_node(t[1], Vector3(0, 0.0, 1.3), 0.8), 0.0])
		elif kind == "leviatan":
			flashes.append([_flash_node(turrets[0][1], Vector3(0, 0.0, 3.0), 1.2), 0.0])
		elif kind == "portadrones":
			flashes.append([_flash_node(hull_root, Vector3(-0.3, 1.45, 4.0), 1.0), 0.0])
		elif kind == "crucero":
			flashes.append([_flash_node(turrets[0][0], Vector3(0, 0.6, 0.6), 0.9), 0.0])
			flashes.append([_flash_node(turrets[1][0], Vector3(0, 0.6, 0.6), 0.9), 0.0])
			flashes.append([_flash_node(hull_root, Vector3(0, 1.0, 3.2), 1.1), 0.0])

	func _build_wake() -> void:
		wake = MeshInstance3D.new()
		wake.mesh = ShipModel.wake_mesh()
		wake.material_override = Materials.water_fx(1)
		wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wake.set_meta("noflash", true)
		var l := float(sp["L"])
		wake.position = Vector3(0, 0.05, l * 0.45 - l * 0.8)
		wake.visible = false
		add_child(wake)

	## Balanceo suave, remos, torretas, destellos y estela. Lo llama la vista cada fotograma si el barco se ve.
	func animate(u, delta: float) -> void:
		_t += delta
		var moving: bool = u.is_walking
		hull_root.position.y = sin(_t * 1.4 + _ph) * _bob
		hull_root.rotation.z = sin(_t * 0.95 + _ph * 1.3) * _roll
		hull_root.rotation.x = sin(_t * 1.2 + _ph * 0.7) * _pitch - (0.025 if moving else 0.0)
		if not flyers.is_empty():
			_pose_flyers()
		# Remos: bogan al avanzar; en reposo cuelgan quietos.
		for o in oars:
			var side: int = o[1]
			var sweep := sin(_t * 3.4 + float(o[2])) * 0.38 if moving else 0.1
			o[0].rotation.y = sweep if side == 1 else PI - sweep
		# Torretas: apuntan al objetivo mientras se ataca.
		var target_alive: bool = u.state == Unit.State.ATTACK and Entity.alive(u.target)
		for i in turrets.size():
			var want := 0.0
			if target_alive and is_inside_tree():
				var d: Vector2 = u.target.position - u.position
				if d.length_squared() > 1.0:
					want = angle_difference(global_rotation.y, atan2(d.x, d.y))
			_turret_yaw[i] = lerp_angle(_turret_yaw[i], want, 0.12)
			turrets[i][0].rotation.y = _turret_yaw[i]
		# Destellos: andanada por el costado que mira al objetivo, o boca de las torretas.
		var att: float = u.attack_anim
		var firing := att > 0.12
		if not flashes.is_empty():
			var side := 1.0
			if target_alive and is_inside_tree():
				var d2: Vector2 = u.target.position - u.position
				var loc := Vector3(d2.x, 0.0, d2.y).rotated(Vector3.UP, -global_rotation.y)
				side = 1.0 if loc.x >= 0.0 else -1.0
			for f in flashes:
				var fl: MeshInstance3D = f[0]
				var on: bool = firing and (f[1] == 0.0 or f[1] == side)
				fl.visible = on
				if on:
					var k := 1.0 + 0.3 * sin(_t * 90.0)
					fl.scale = Vector3(k, k, k) * (3.2 if kind in ["galeon", "fragata"] else 2.4)
		for t in turrets:
			if t[1] != null:
				t[1].position.z = 0.2 - 0.18 * clampf(att / 0.3, 0.0, 1.0)
		# Estela de espuma: crece al moverse y se apaga al parar.
		_wake_k = move_toward(_wake_k, 1.0 if moving else 0.0, delta * 1.5)
		wake.visible = _wake_k > 0.04
		if wake.visible:
			var l := float(sp["L"])
			wake.scale = Vector3(l * (0.55 + 0.35 * _wake_k) * (0.6 if kind == "submarino" else 1.0), 1.0, l * (0.5 + 1.1 * _wake_k))
			wake.position.z = l * 0.42 - wake.scale.z * 0.5
		if _smoke != null:
			_smoke.emitting = visible


static var _wake_m: PlaneMesh


static func wake_mesh() -> PlaneMesh:
	if _wake_m == null:
		_wake_m = PlaneMesh.new()
		_wake_m.size = Vector2(1.0, 1.0)
	return _wake_m


static func release() -> void:
	_wake_m = null
