class_name BuildingFuture
extends RefCounted
## Edificios de las épocas Digital (estilo 6: vidrio, acero, paneles solares y líneas cian) e Inteligencia Artificial
## (estilo 7: cerámica blanca, curvas y vetas luminosas como raíces, en verde y dorado), además del centro de datos,
## el aeródromo, el silo y la antena. Los llama `BuildingModel`; la planta mira a +Z y `w` es la semianchura en metros.
## Cada pieza fija su textura (`MeshUtil.force_layer`) para no depender de las pistas de color de las épocas antiguas.

const KINDS := ["centro", "casa", "almacen", "cuartel", "templo", "fabrica", "torre", "establo", "taller", "puerto"]

const NONE := MeshUtil.L_NINGUNA
const METAL := MeshUtil.L_METAL
const CONC := MeshUtil.L_HORMIGON
const SOFT := MeshUtil.L_ESTUCO

# Edad Digital
const PANEL := Color(0.8, 0.83, 0.87)
const STEEL := Color(0.46, 0.51, 0.58)
const SLATE := Color(0.24, 0.27, 0.33)
const GLASS := Color(0.2, 0.46, 0.62)
const SOLAR := Color(0.07, 0.11, 0.3)
const CYAN := Color(0.25, 0.92, 1.0)
# Edad de la IA
const CER := Color(0.83, 0.84, 0.8)
const CER_D := Color(0.64, 0.69, 0.65)
const GREEN := Color(0.3, 0.52, 0.38)
const GOLD := Color(0.88, 0.72, 0.32)
const GLASS_G := Color(0.16, 0.42, 0.4)
const VEIN := Color(0.7, 0.95, 0.32)


# ---------------------------------------------------------------- Primitivas

static func _p(st: SurfaceTool, shape: String, pos: Vector3, size: Vector3, col: Color, layer: int = NONE,
		yaw: float = 0.0, tilt: Vector3 = Vector3.ZERO) -> void:
	MeshUtil.force_layer = layer
	MeshUtil.shape(st, shape, pos, size, col, yaw, tilt)
	MeshUtil.force_layer = -2


static func _b(st: SurfaceTool, pos: Vector3, size: Vector3, col: Color, layer: int = NONE, yaw: float = 0.0,
		tilt: Vector3 = Vector3.ZERO) -> void:
	_p(st, "box", pos, size, col, layer, yaw, tilt)


static func _c(st: SurfaceTool, pos: Vector3, r: float, h: float, col: Color, layer: int = NONE, tilt: Vector3 = Vector3.ZERO) -> void:
	_p(st, "cyl", pos, Vector3(r * 2.0, h, r * 2.0), col, layer, 0.0, tilt)


static func _s(st: SurfaceTool, pos: Vector3, size: Vector3, col: Color, layer: int = NONE) -> void:
	_p(st, "sph", pos, size, col, layer)


## Línea luminosa (o barra) entre dos puntos.
static func _line(st: SurfaceTool, a: Vector3, b: Vector3, thick: float, col: Color, glow: bool = true) -> void:
	MeshUtil.force_layer = NONE
	UnitParts.rod(st, a, b, thick, MeshUtil.glow(col) if glow else col)
	MeshUtil.force_layer = -2


static func _path(st: SurfaceTool, pts: Array, thick: float, col: Color, glow: bool = true) -> void:
	for i in pts.size() - 1:
		_line(st, pts[i], pts[i + 1], thick * (1.0 - 0.12 * float(i)), col, glow)


## Anillo horizontal de segmentos.
static func _ring(st: SurfaceTool, c: Vector3, r: float, thick: float, col: Color, glow: bool = true, n: int = 20) -> void:
	for i in n:
		var a := TAU * float(i) / float(n)
		var a2 := TAU * float(i + 1) / float(n)
		_line(st, c + Vector3(cos(a) * r, 0, sin(a) * r), c + Vector3(cos(a2) * r, 0, sin(a2) * r), thick, col, glow)


## Muro de vidrio con montantes y forjados luminosos. `c` es el centro de la base.
static func _glass_block(st: SurfaceTool, c: Vector3, size: Vector3, floors: int) -> void:
	_b(st, c + Vector3(0, size.y * 0.5, 0), size, GLASS, NONE)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_b(st, c + Vector3(sx * hx, size.y * 0.5, sz * hz), Vector3(0.14, size.y + 0.06, 0.14), PANEL, METAL)
	var n := maxi(2, int(size.x / 0.7))
	for i in range(1, n):
		var x := -hx + size.x * float(i) / float(n)
		for sz in [-1.0, 1.0]:
			_b(st, c + Vector3(x, size.y * 0.5, sz * (hz + 0.005)), Vector3(0.05, size.y, 0.03), STEEL, METAL)
	for k in range(1, floors + 1):
		var y := size.y * float(k) / float(floors)
		_b(st, c + Vector3(0, y, 0), Vector3(size.x + 0.14, 0.1, size.z + 0.14), PANEL, METAL)
		_b(st, c + Vector3(0, y - 0.085, 0), Vector3(size.x + 0.06, 0.035, size.z + 0.06), MeshUtil.glow(CYAN))


## Panel solar inclinado hacia +Z, sobre un soporte.
static func _solar(st: SurfaceTool, c: Vector3, sx: float, sz: float) -> void:
	var tilt := Vector3(0.36, 0, 0)
	var bs := Basis.from_euler(tilt)
	_b(st, c, Vector3(sx + 0.08, 0.06, sz + 0.08), PANEL, METAL, 0.0, tilt)
	_b(st, c + bs * Vector3(0, 0.035, 0), Vector3(sx, 0.03, sz), SOLAR, NONE, 0.0, tilt)
	for i in range(1, 4):
		var x := -sx * 0.5 + sx * float(i) / 4.0
		_b(st, c + bs * Vector3(x, 0.055, 0), Vector3(0.025, 0.012, sz), Color(0.45, 0.6, 0.85), NONE, 0.0, tilt)
	_b(st, c + bs * Vector3(0, 0.055, 0), Vector3(sx, 0.012, 0.025), Color(0.45, 0.6, 0.85), NONE, 0.0, tilt)
	_b(st, c + Vector3(0, -0.14, -sz * 0.1), Vector3(0.09, 0.28, 0.09), SLATE, METAL)


## Puerta automática con marco luminoso.
static func _door(st: SurfaceTool, z: float, w: float, h: float, x: float = 0.0, col: Color = CYAN) -> void:
	_b(st, Vector3(x, h * 0.5, z + 0.03), Vector3(w, h, 0.08), SLATE, NONE)
	_b(st, Vector3(x, h * 0.5, z + 0.075), Vector3(0.03, h * 0.9, 0.02), MeshUtil.glow(col))
	_b(st, Vector3(x, h + 0.04, z + 0.07), Vector3(w + 0.16, 0.07, 0.06), MeshUtil.glow(col))
	for sx in [-1.0, 1.0]:
		_b(st, Vector3(x + sx * (w * 0.5 + 0.05), h * 0.5, z + 0.06), Vector3(0.1, h, 0.1), PANEL, METAL)


## Losa de cimentación (baja por debajo del suelo para tapar el relieve).
static func _pad(st: SurfaceTool, w: float, d: float, col: Color) -> void:
	_b(st, Vector3(0, -0.22, 0), Vector3(w * 2.0 + 0.5, 0.76, d * 2.0 + 0.5), col, CONC)


static func _base_disc(st: SurfaceTool, r: float) -> void:
	_c(st, Vector3(0, -0.25, 0), r, 0.8, CER_D, SOFT)
	_ring(st, Vector3(0, 0.17, 0), r - 0.14, 0.06, VEIN, true, 28)


## Cúpula cerámica (media esfera que asienta en y).
static func _dome(st: SurfaceTool, c: Vector3, r: float, h: float, col: Color) -> void:
	_s(st, c, Vector3(r * 2.0, h * 2.0, r * 2.0), col, SOFT)


## Veta luminosa que sube como una raíz por una superficie de revolución de radio `r` (a la altura y entre y0 e y1).
static func _root_vein(st: SurfaceTool, c: Vector3, ang: float, r0: float, r1: float, y0: float, y1: float, thick: float) -> void:
	var pts: Array = []
	for i in 5:
		var f := float(i) / 4.0
		var a := ang + sin(f * 5.0 + ang * 3.0) * 0.16
		var r := lerpf(r0, r1, f) + 0.04
		pts.append(c + Vector3(cos(a) * r, lerpf(y0, y1, f), sin(a) * r))
	_path(st, pts, thick, VEIN)
	var mid: Vector3 = pts[2]
	var side := Vector3(cos(ang + 0.45) * (r0 + r1) * 0.5, mid.y - c.y + (y1 - y0) * 0.2, sin(ang + 0.45) * (r0 + r1) * 0.5)
	_line(st, mid, c + side, thick * 0.55, VEIN)


## Bóveda (túnel) de arcos a lo largo del eje Z.
static func _vault(st: SurfaceTool, c: Vector3, hw: float, hh: float, depth: float, col: Color, layer: int) -> void:
	var n := 9
	for i in n:
		var a := PI * float(i) / float(n)
		var a2 := PI * float(i + 1) / float(n)
		var p := Vector3(cos(a) * hw, sin(a) * hh, 0)
		var q := Vector3(cos(a2) * hw, sin(a2) * hh, 0)
		var d := q - p
		_b(st, c + (p + q) * 0.5, Vector3(d.length() + 0.08, 0.14, depth), col, layer, 0.0, Vector3(0, 0, atan2(d.y, d.x)))


static func _vault_edge(st: SurfaceTool, c: Vector3, hw: float, hh: float, col: Color, thick: float) -> void:
	for i in 9:
		var a := PI * float(i) / 9.0
		var a2 := PI * float(i + 1) / 9.0
		_line(st, c + Vector3(cos(a) * hw, sin(a) * hh, 0), c + Vector3(cos(a2) * hw, sin(a2) * hh, 0), thick, col)


## Árbol decorativo estilizado (jardines de la época IA).
static func _plant(st: SurfaceTool, p: Vector3, k: float) -> void:
	_c(st, p + Vector3(0, 0.25 * k, 0), 0.05 * k, 0.5 * k, GOLD, METAL)
	_s(st, p + Vector3(0, 0.66 * k, 0), Vector3(0.55, 0.55, 0.55) * k, GREEN.lightened(0.08), SOFT)
	_s(st, p + Vector3(0.14, 0.86, 0.04) * k, Vector3(0.3, 0.3, 0.3) * k, GREEN.lightened(0.22), SOFT)


static func body(st: SurfaceTool, kind: String, w: float, s: int, tc: Color) -> void:
	if s == 6:
		match kind:
			"centro": _d_centro(st, w, tc)
			"casa": _d_casa(st, w, tc)
			"almacen": _d_almacen(st, w, tc)
			"cuartel": _d_cuartel(st, w, tc)
			"templo": _d_templo(st, w, tc)
			"fabrica": _d_fabrica(st, w, tc)
			"torre": _d_torre(st, w, tc)
			"establo": _d_establo(st, w, tc)
			"taller": _d_taller(st, w, tc)
			"puerto": _puerto(st, w, 6, tc)
	else:
		match kind:
			"centro": _i_centro(st, w, tc)
			"casa": _i_casa(st, w, tc)
			"almacen": _i_almacen(st, w, tc)
			"cuartel": _i_cuartel(st, w, tc)
			"templo": _i_templo(st, w, tc)
			"fabrica": _i_fabrica(st, w, tc)
			"torre": _i_torre(st, w, tc)
			"establo": _i_hangar(st, w, tc, false)
			"taller": _i_hangar(st, w, tc, true)
			"puerto": _puerto(st, w, 7, tc)


# ---------------------------------------------------------------- Edad Digital

static func _d_centro(st: SurfaceTool, w: float, tc: Color) -> void:
	var d := w * 0.85
	_pad(st, w, d, SLATE)
	_glass_block(st, Vector3(0, 0.16, 0), Vector3(w * 2.0, 1.6, d * 2.0), 1)
	# Torre principal girada respecto al zócalo y ala lateral
	_glass_block(st, Vector3(-w * 0.28, 1.76, -d * 0.2), Vector3(w * 1.15, 3.4, d * 1.15), 4)
	_glass_block(st, Vector3(w * 0.55, 1.76, -d * 0.35), Vector3(w * 0.6, 1.5, d * 0.9), 2)
	_solar(st, Vector3(w * 0.55, 3.55, -d * 0.35), w * 0.55, d * 0.7)
	_b(st, Vector3(-w * 0.28, 5.24, -d * 0.2), Vector3(w * 1.3, 0.14, d * 1.3), PANEL, METAL)
	_c(st, Vector3(-w * 0.28, 5.33, -d * 0.2), w * 0.45, 0.05, SLATE, CONC)
	_ring(st, Vector3(-w * 0.28, 5.38, -d * 0.2), w * 0.36, 0.06, CYAN)
	_line(st, Vector3(-w * 0.78, 5.3, -d * 0.7), Vector3(-w * 0.78, 6.9, -d * 0.7), 0.07, STEEL, false)
	_s(st, Vector3(-w * 0.78, 6.95, -d * 0.7), Vector3(0.14, 0.14, 0.14), MeshUtil.glow(Color(1.0, 0.35, 0.25)))
	# Franja vertical y marquesina del equipo
	_b(st, Vector3(-w * 0.28, 3.45, d * 0.38 + 0.06), Vector3(w * 0.34, 3.2, 0.06), tc)
	_door(st, d, w * 0.5, 1.25)
	_b(st, Vector3(0, 1.6, d + 0.35), Vector3(w * 1.2, 0.12, 0.8), tc)
	_b(st, Vector3(0, 1.53, d + 0.74), Vector3(w * 1.2, 0.04, 0.03), MeshUtil.glow(CYAN))


static func _d_casa(st: SurfaceTool, w: float, tc: Color) -> void:
	var d := w * 0.9
	_pad(st, w, d, SLATE)
	_b(st, Vector3(-w * 0.2, 0.85, 0), Vector3(w * 1.6, 1.4, d * 2.0), PANEL, CONC)
	_glass_block(st, Vector3(w * 0.72, 0.16, d * 0.2), Vector3(w * 0.56, 1.3, d * 1.5), 1)
	_b(st, Vector3(w * 0.12, 1.95, -d * 0.1), Vector3(w * 1.75, 0.85, d * 1.55), SLATE, CONC)
	_b(st, Vector3(w * 0.12, 1.98, d * 0.68), Vector3(w * 1.45, 0.5, 0.04), GLASS)
	_b(st, Vector3(w * 0.12, 1.64, d * 0.69), Vector3(w * 1.6, 0.04, 0.04), MeshUtil.glow(CYAN))
	_b(st, Vector3(w * 0.12, 2.42, -d * 0.1), Vector3(w * 1.85, 0.1, d * 1.65), PANEL, METAL)
	_solar(st, Vector3(-w * 0.28, 2.72, -d * 0.1), w * 0.85, d * 1.1)
	_solar(st, Vector3(w * 0.66, 2.72, -d * 0.1), w * 0.6, d * 1.1)
	_door(st, d, 0.5, 1.1, -w * 0.45)
	_b(st, Vector3(w * 0.05, 0.9, d + 0.02), Vector3(w * 0.5, 0.45, 0.06), GLASS)
	_b(st, Vector3(-w * 1.0 - 0.02, 0.9, 0), Vector3(0.05, 0.2, d * 1.7), tc)
	_b(st, Vector3(-w * 0.45, 1.36, d + 0.06), Vector3(0.8, 0.14, 0.06), tc)


static func _d_almacen(st: SurfaceTool, w: float, tc: Color) -> void:
	var d := w * 0.8
	_pad(st, w, d, SLATE)
	_b(st, Vector3(0, 0.8, 0), Vector3(w * 2.0, 1.3, d * 2.0), PANEL, METAL)
	_vault(st, Vector3(0, 1.4, 0), w * 1.02, 1.0, d * 2.0 + 0.2, STEEL, METAL)
	for sz in [-1.0, 1.0]:
		_vault_edge(st, Vector3(0, 1.45, sz * (d + 0.12)), w * 1.04, 1.04, CYAN, 0.05)
		_p(st, "sph", Vector3(0, 1.4, sz * (d - 0.06)), Vector3(w * 1.9, 1.75, 0.12), SLATE, METAL)
	for i in 3:
		_solar(st, Vector3(0, 2.62, -d * 0.6 + d * 0.6 * float(i)), w * 0.8, d * 0.42)
	_door(st, d, w * 0.9, 1.3)
	# Contenedores y un robot de carga
	for c in [[Vector3(w * 0.85, 0.42, d + 0.75), tc], [Vector3(w * 0.85, 1.1, d + 0.75), STEEL], [Vector3(-w * 0.9, 0.42, d + 0.7), tc.darkened(0.2)]]:
		var p: Vector3 = c[0]
		_b(st, p, Vector3(0.95, 0.65, 0.65), c[1], METAL)
		for k in 4:
			_b(st, p + Vector3(-0.33 + 0.22 * float(k), 0, 0.33), Vector3(0.05, 0.55, 0.02), SLATE, METAL)
	_b(st, Vector3(-w * 0.2, 0.3, d + 0.9), Vector3(0.6, 0.25, 0.45), Color(0.95, 0.75, 0.2), METAL)
	_b(st, Vector3(-w * 0.2, 0.47, d + 1.13), Vector3(0.4, 0.05, 0.02), MeshUtil.glow(CYAN))


static func _d_cuartel(st: SurfaceTool, w: float, tc: Color) -> void:
	var d := w * 0.78
	_pad(st, w, d, SLATE)
	_b(st, Vector3(0, 1.1, -d * 0.1), Vector3(w * 2.0, 1.9, d * 1.8), STEEL, CONC)
	for sx in [-1.0, 1.0]:   # contrafuertes inclinados
		_b(st, Vector3(sx * w * 0.98, 0.9, -d * 0.1), Vector3(0.35, 1.9, d * 1.9), SLATE, CONC, 0.0, Vector3(0, 0, 0.22 * sx))
		_b(st, Vector3(sx * w * 0.56, 1.35, d * 0.8 + 0.04), Vector3(0.55, 1.2, 0.06), tc)
		_b(st, Vector3(sx * w * 0.56, 2.0, d * 0.8 + 0.06), Vector3(0.66, 0.05, 0.06), MeshUtil.glow(CYAN))
	_glass_block(st, Vector3(0, 2.05, -d * 0.3), Vector3(w * 1.3, 0.85, d * 1.1), 1)
	_b(st, Vector3(0, 3.05, -d * 0.3), Vector3(w * 1.5, 0.16, d * 1.3), SLATE, METAL)
	_b(st, Vector3(0, 3.16, -d * 0.3), Vector3(w * 0.9, 0.05, d * 0.7), tc)
	_door(st, d * 0.8, 0.95, 1.55)
	# Antena de radar y plataforma de drones
	_line(st, Vector3(-w * 0.55, 3.1, -d * 0.7), Vector3(-w * 0.55, 3.9, -d * 0.7), 0.08, STEEL, false)
	_p(st, "sph", Vector3(-w * 0.55, 3.95, -d * 0.7), Vector3(0.9, 0.7, 0.2), PANEL, METAL, 0.5, Vector3(-0.5, 0, 0))
	_c(st, Vector3(w * 1.3, 0.12, d * 0.7), 0.6, 0.12, SLATE, CONC)
	_ring(st, Vector3(w * 1.3, 0.2, d * 0.7), 0.46, 0.05, CYAN, true, 16)
	_b(st, Vector3(w * 1.3, 0.3, d * 0.7), Vector3(0.28, 0.1, 0.38), PANEL, METAL)
	for sx in [-1.0, 1.0]:
		_c(st, Vector3(w * 1.3 + 0.28 * sx, 0.36, d * 0.7), 0.17, 0.02, tc)


static func _d_templo(st: SurfaceTool, w: float, tc: Color) -> void:
	var d := w * 0.85
	_pad(st, w, d, SLATE)
	for i in 2:
		_b(st, Vector3(0, 0.26 + 0.2 * float(i), 0), Vector3(w * (2.0 - 0.25 * float(i)), 0.2, d * (2.0 - 0.25 * float(i))), PANEL, CONC)
	# Atrio piramidal de vidrio con aristas de luz
	_p(st, "pyr", Vector3(0, 2.1, 0), Vector3(w * 2.3, 3.0, w * 2.3), GLASS, NONE, PI * 0.25)
	var apex := Vector3(0, 3.62, 0)
	var k := w * 2.3 * 0.5 * 0.707
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_line(st, Vector3(sx * k, 0.62, sz * k), apex, 0.07, CYAN)
	for y in [1.35, 2.15]:
		var f: float = 1.0 - (float(y) - 0.6) / 3.0
		for sz in [-1.0, 1.0]:
			_line(st, Vector3(-k * f, y, sz * k * f), Vector3(k * f, y, sz * k * f), 0.05, PANEL, false)
			_line(st, Vector3(sz * k * f, y, -k * f), Vector3(sz * k * f, y, k * f), 0.05, PANEL, false)
	# Holograma: anillos y semilla flotante
	_ring(st, Vector3(0, 4.15, 0), w * 0.5, 0.045, CYAN)
	_ring(st, Vector3(0, 4.45, 0), w * 0.32, 0.04, Color(0.7, 1.0, 0.8))
	_s(st, Vector3(0, 4.75, 0), Vector3(0.42, 0.55, 0.42), MeshUtil.glow(Color(0.6, 1.0, 0.95)))
	for sx in [-1.0, 1.0]:
		_b(st, Vector3(sx * w * 0.9, 1.4, d * 0.9), Vector3(0.14, 2.4, 0.14), PANEL, METAL)
		_b(st, Vector3(sx * w * 0.9, 1.9, d * 0.9 + 0.09), Vector3(0.34, 1.0, 0.03), tc)
	_door(st, k + 0.1, 0.7, 1.2)


static func _d_fabrica(st: SurfaceTool, w: float, tc: Color) -> void:
	var d := w * 0.8
	_pad(st, w, d, SLATE)
	_b(st, Vector3(0, 1.8, 0), Vector3(w * 2.0, 3.3, d * 2.0), PANEL, METAL)
	_b(st, Vector3(0, 2.75, 0), Vector3(w * 2.0 + 0.06, 0.55, d * 2.0 + 0.06), GLASS)
	_b(st, Vector3(0, 3.06, 0), Vector3(w * 2.0 + 0.1, 0.05, d * 2.0 + 0.1), MeshUtil.glow(CYAN))
	_b(st, Vector3(0, 3.55, 0), Vector3(w * 2.0 + 0.2, 0.2, d * 2.0 + 0.2), SLATE, METAL)
	for i in 3:
		var x := (float(i) - 1.0) * w * 0.66
		_solar(st, Vector3(x, 4.05, d * 0.25), w * 0.55, d * 1.1)
	# Silos de refrigeración y brazo robótico
	for sx in [0.3, 0.78]:
		_c(st, Vector3(w * sx, 4.9, -d * 0.55), w * 0.21, 2.5, STEEL, METAL)
		_s(st, Vector3(w * sx, 6.15, -d * 0.55), Vector3(w * 0.42, w * 0.3, w * 0.42), PANEL, METAL)
		_ring(st, Vector3(w * sx, 5.5, -d * 0.55), w * 0.225, 0.07, CYAN, true, 14)
	_b(st, Vector3(0, 1.15, d + 0.02), Vector3(w * 0.95, 2.0, 0.08), SLATE, METAL)
	for k in 4:
		_b(st, Vector3(0, 0.45 + 0.45 * float(k), d + 0.07), Vector3(w * 0.9, 0.04, 0.02), STEEL, METAL)
	_b(st, Vector3(0, 2.3, d + 0.07), Vector3(w * 1.2, 0.2, 0.08), tc)
	_b(st, Vector3(-w * 0.75, 1.3, d + 0.05), Vector3(0.45, 1.5, 0.05), tc)
	_c(st, Vector3(w * 0.85, 0.4, d + 0.8), 0.28, 0.45, SLATE, METAL)
	_line(st, Vector3(w * 0.85, 0.6, d + 0.8), Vector3(w * 0.75, 1.7, d + 0.65), 0.16, Color(0.95, 0.66, 0.14), false)
	_line(st, Vector3(w * 0.75, 1.7, d + 0.65), Vector3(w * 0.4, 1.35, d + 0.9), 0.11, Color(0.95, 0.66, 0.14), false)
	_s(st, Vector3(w * 0.75, 1.7, d + 0.65), Vector3(0.24, 0.24, 0.24), SLATE, METAL)
	_s(st, Vector3(w * 0.4, 1.32, d + 0.9), Vector3(0.14, 0.14, 0.14), MeshUtil.glow(CYAN))


static func _d_torre(st: SurfaceTool, w: float, tc: Color) -> void:
	var r := w * 1.05
	_c(st, Vector3(0, -0.1, 0), r * 1.25, 0.8, SLATE, CONC)
	_p(st, "taper", Vector3(0, 2.8, 0), Vector3(r * 1.35, 5.2, r * 1.35), PANEL, METAL)
	for a in [0.0, TAU / 3.0, TAU * 2.0 / 3.0]:
		var ca := cos(a + 0.5)
		var sa := sin(a + 0.5)
		_line(st, Vector3(ca * r * 1.15, 0.3, sa * r * 1.15), Vector3(ca * r * 0.45, 4.4, sa * r * 0.45), 0.14, STEEL, false)
		_line(st, Vector3(ca * r * 0.69, 0.5, sa * r * 0.69), Vector3(ca * r * 0.47, 5.2, sa * r * 0.47), 0.05, CYAN)
	_c(st, Vector3(0, 5.55, 0), r * 0.95, 0.3, SLATE, METAL)
	_c(st, Vector3(0, 5.95, 0), r * 0.82, 0.55, GLASS)
	_c(st, Vector3(0, 6.3, 0), r * 1.0, 0.2, PANEL, METAL)
	_ring(st, Vector3(0, 5.72, 0), r * 0.97, 0.07, CYAN)
	_s(st, Vector3(0, 6.75, 0), Vector3(r * 0.8, r * 0.7, r * 0.8), SLATE, METAL)
	_s(st, Vector3(0, 6.75, r * 0.38), Vector3(0.22, 0.22, 0.14), MeshUtil.glow(Color(1.0, 0.4, 0.3)))
	_line(st, Vector3(0, 7.0, 0), Vector3(0, 7.9, 0), 0.05, STEEL, false)
	_b(st, Vector3(0, 3.0, r * 0.58), Vector3(r * 0.4, 1.4, 0.08), tc)
	_door(st, r * 0.66, 0.5, 1.1)


static func _d_establo(st: SurfaceTool, w: float, tc: Color) -> void:
	var d := w * 0.7
	_pad(st, w, d, SLATE)
	_b(st, Vector3(0, 1.2, -d + 0.1), Vector3(w * 2.0, 2.2, 0.2), PANEL, METAL)
	for sx in [-1.0, 1.0]:
		_b(st, Vector3(sx * (w - 0.1), 1.2, 0), Vector3(0.2, 2.2, d * 2.0), PANEL, METAL)
		_b(st, Vector3(sx * (w + 0.02), 1.55, 0), Vector3(0.04, 0.4, d * 1.6), GLASS)
		_b(st, Vector3(sx * (w - 0.1), 1.2, d + 0.02), Vector3(0.16, 2.2, 0.05), MeshUtil.glow(CYAN))
	_b(st, Vector3(0, 2.45, 0), Vector3(w * 2.2, 0.2, d * 2.3), SLATE, METAL, 0.0, Vector3(0.08, 0, 0))
	_b(st, Vector3(0, 2.34, d * 1.16), Vector3(w * 2.2, 0.22, 0.06), tc)
	_solar(st, Vector3(-w * 0.5, 2.85, 0), w * 0.85, d * 1.4)
	_solar(st, Vector3(w * 0.5, 2.85, 0), w * 0.85, d * 1.4)
	# Vehículo ligero cargando en el interior y postes de recarga
	_b(st, Vector3(-w * 0.35, 0.55, 0), Vector3(w * 0.7, 0.4, d * 1.1), tc, METAL)
	_b(st, Vector3(-w * 0.35, 0.95, -d * 0.1), Vector3(w * 0.55, 0.4, d * 0.6), GLASS)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_c(st, Vector3(-w * 0.35 + sx * w * 0.36, 0.38, sz * d * 0.38), 0.24, 0.16, SLATE, METAL, Vector3(0, 0, PI * 0.5))
	for i in 3:
		var x := w * (0.2 + 0.3 * float(i))
		_b(st, Vector3(x, 0.5, d * 0.1), Vector3(0.16, 0.9, 0.16), SLATE, METAL)
		_b(st, Vector3(x, 0.8, d * 0.1 + 0.09), Vector3(0.1, 0.16, 0.02), MeshUtil.glow(Color(0.5, 1.0, 0.55)))


static func _d_taller(st: SurfaceTool, w: float, tc: Color) -> void:
	var d := w * 0.85
	_pad(st, w, d, SLATE)
	_glass_block(st, Vector3(-w * 0.55, 0.16, -d * 0.55), Vector3(w * 0.9, 2.2, d * 0.9), 2)
	# Pórtico grúa de acero
	for sx in [-1.0, 1.0]:
		for sz in [-0.75, 0.75]:
			_b(st, Vector3(sx * w, 2.0, sz * d), Vector3(0.22, 4.0, 0.22), STEEL, METAL)
		_b(st, Vector3(sx * w, 4.05, 0), Vector3(0.22, 0.22, d * 1.75), STEEL, METAL)
		_b(st, Vector3(sx * w, 3.9, 0), Vector3(0.05, 0.05, d * 1.6), MeshUtil.glow(CYAN))
	for sz in [-0.75, 0.75]:
		_b(st, Vector3(0, 4.05, sz * d), Vector3(w * 2.0, 0.22, 0.22), STEEL, METAL)
	_b(st, Vector3(0, 4.3, d * 0.2), Vector3(w * 2.1, 0.3, 0.4), Color(0.95, 0.68, 0.16), METAL)
	_b(st, Vector3(w * 0.25, 3.5, d * 0.2), Vector3(0.06, 1.4, 0.06), SLATE, METAL)
	_b(st, Vector3(w * 0.25, 2.75, d * 0.2), Vector3(0.45, 0.2, 0.45), SLATE, METAL)
	_b(st, Vector3(0, 4.05, d * 0.75 + 0.13), Vector3(w * 1.2, 0.34, 0.05), tc)
	# Lanzacohetes a medio montar
	_b(st, Vector3(w * 0.3, 0.7, d * 0.2), Vector3(w * 0.7, 0.35, d * 0.9), STEEL, METAL)
	_b(st, Vector3(w * 0.3, 1.25, d * 0.1), Vector3(w * 0.55, 0.45, d * 0.7), PANEL, METAL, 0.0, Vector3(-0.3, 0, 0))
	_b(st, Vector3(w * 0.3, 1.5, d * 0.1), Vector3(w * 0.5, 0.05, d * 0.6), tc, METAL, 0.0, Vector3(-0.3, 0, 0))
	for sx in [-1.0, 1.0]:
		for sz in [-0.3, 0.5]:
			_c(st, Vector3(w * 0.3 + sx * w * 0.37, 0.48, sz * d), 0.3, 0.16, SLATE, METAL, Vector3(0, 0, PI * 0.5))


# ---------------------------------------------------------------- Edad de la Inteligencia Artificial

static func _i_centro(st: SurfaceTool, w: float, tc: Color) -> void:
	_base_disc(st, w * 1.18)
	_dome(st, Vector3(0, 0.3, 0), w * 0.98, 1.9, CER)
	_p(st, "taper", Vector3(0, 3.1, 0), Vector3(w * 1.05, 3.2, w * 1.05), CER, SOFT)
	_s(st, Vector3(0, 4.9, 0), Vector3(w * 1.05, w * 0.72, w * 1.05), CER, SOFT)
	_c(st, Vector3(0, 4.55, 0), w * 0.45, 0.22, GLASS_G)
	_ring(st, Vector3(0, 5.55, 0), w * 0.62, 0.09, GOLD, false, 24)
	_ring(st, Vector3(0, 5.62, 0), w * 0.62, 0.035, VEIN, true, 24)
	_s(st, Vector3(0, 5.95, 0), Vector3(0.45, 0.6, 0.45), MeshUtil.glow(VEIN))
	for i in 7:
		var a := TAU * float(i) / 7.0 + 0.25
		_root_vein(st, Vector3.ZERO, a, w * 1.13, w * 0.5, 0.2, 2.2, 0.09)
		if i % 2 == 0:
			_root_vein(st, Vector3.ZERO, a + 0.3, w * 0.52, w * 0.36, 2.1, 4.5, 0.06)
	for sx in [-1.0, 1.0]:
		_p(st, "sph", Vector3(sx * w * 0.93, 1.1, w * 0.25), Vector3(w * 0.55, 2.4, w * 0.55), CER_D, SOFT)
		_ring(st, Vector3(sx * w * 0.93, 1.55, w * 0.25), w * 0.26, 0.05, VEIN, true, 14)
		_plant(st, Vector3(sx * w * 0.75, 0.15, w * 0.95), 1.0)
	# Pórtico y estandarte del equipo
	_vault(st, Vector3(0, 0.1, w * 0.98), w * 0.36, 1.45, 0.45, GOLD, METAL)
	_b(st, Vector3(0, 0.68, w * 0.93), Vector3(w * 0.55, 1.15, 0.14), GLASS_G)
	_b(st, Vector3(0, 1.85, w * 0.98), Vector3(w * 0.8, 0.45, 0.14), tc)
	_b(st, Vector3(0, 3.2, w * 0.49), Vector3(w * 0.3, 1.5, 0.08), tc)


static func _i_casa(st: SurfaceTool, w: float, tc: Color) -> void:
	_base_disc(st, w * 1.18)
	_dome(st, Vector3(-w * 0.12, 0.4, -w * 0.08), w * 0.92, 1.85, CER)
	_dome(st, Vector3(w * 0.62, 0.3, w * 0.22), w * 0.52, 1.15, CER_D)
	# Ventanal redondo y puerta
	_c(st, Vector3(-w * 0.12, 1.45, w * 0.7), w * 0.3, 0.2, GOLD, METAL, Vector3(PI * 0.5 - 0.55, 0, 0))
	_c(st, Vector3(-w * 0.12, 1.5, w * 0.77), w * 0.23, 0.14, MeshUtil.glow(Color(0.45, 0.85, 0.75)), NONE, Vector3(PI * 0.5 - 0.55, 0, 0))
	_b(st, Vector3(-w * 0.12, 0.62, w * 0.81), Vector3(w * 0.36, 0.95, 0.1), GLASS_G)
	_vault_edge(st, Vector3(-w * 0.12, 0.2, w * 0.88), w * 0.25, 1.1, VEIN, 0.06)
	_c(st, Vector3(-w * 0.12, 2.3, -w * 0.08), w * 0.34, 0.14, GREEN, SOFT)
	_plant(st, Vector3(-w * 0.12, 2.3, -w * 0.08), 0.75)
	_ring(st, Vector3(-w * 0.12, 1.05, -w * 0.08), w * 0.905, 0.05, tc, false, 24)
	_ring(st, Vector3(w * 0.62, 1.0, w * 0.22), w * 0.45, 0.05, VEIN, true, 16)
	_root_vein(st, Vector3(-w * 0.12, 0, -w * 0.08), 2.5, w * 0.98, w * 0.4, 0.25, 2.05, 0.07)
	_root_vein(st, Vector3(-w * 0.12, 0, -w * 0.08), 0.0, w * 0.96, w * 0.4, 0.6, 2.05, 0.06)
	_plant(st, Vector3(-w * 0.88, 0.15, w * 0.62), 0.9)


static func _i_almacen(st: SurfaceTool, w: float, tc: Color) -> void:
	_pad(st, w, w * 0.85, CER_D)
	for sx in [-1.0, 1.0]:
		var c := Vector3(sx * w * 0.52, 0.2, -w * 0.05)
		_vault(st, c, w * 0.5, 1.9, w * 1.6, CER, SOFT)
		_p(st, "sph", c + Vector3(0, 0, -w * 0.76), Vector3(w * 0.96, 3.6, 0.18), CER_D, SOFT)
		_p(st, "sph", c + Vector3(0, 0, w * 0.72), Vector3(w * 0.92, 3.4, 0.14), GLASS_G)
		_vault_edge(st, c + Vector3(0, 0.02, w * 0.82), w * 0.5, 1.9, VEIN, 0.07)
		_vault_edge(st, c + Vector3(0, 0.02, 0), w * 0.575, 2.0, GOLD, 0.06)
	_b(st, Vector3(0, 2.3, -w * 0.05), Vector3(0.3, 0.14, w * 1.7), GOLD, METAL)
	_b(st, Vector3(0, 2.4, -w * 0.05), Vector3(0.08, 0.06, w * 1.7), MeshUtil.glow(VEIN))
	_b(st, Vector3(0, 1.55, w * 0.84), Vector3(w * 0.5, 0.65, 0.1), tc)
	for i in 3:
		var p := Vector3(-w * 0.55 + w * 0.4 * float(i), 0.45, w * 1.08 + 0.12 * float(i % 2))
		_s(st, p, Vector3(0.55, 0.55, 0.55), tc if i == 1 else CER, SOFT)
		_ring(st, p, 0.285, 0.04, VEIN, true, 12)


static func _i_cuartel(st: SurfaceTool, w: float, tc: Color) -> void:
	_pad(st, w, w * 0.85, CER_D)
	# Media luna de módulos curvos alrededor de un patio
	for i in 5:
		var a := PI + PI * float(i) / 4.0
		var p := Vector3(cos(a) * w * 0.78, 0.0, sin(a) * w * 0.62 + w * 0.05)
		var h := 2.2 + (0.9 if i == 2 else 0.0)
		_c(st, p + Vector3(0, h * 0.5, 0), w * 0.3, h, CER, SOFT)
		_dome(st, p + Vector3(0, h, 0), w * 0.3, 0.55, CER_D)
		_ring(st, p + Vector3(0, h * 0.68, 0), w * 0.31, 0.06, VEIN, true, 14)
		_ring(st, p + Vector3(0, h - 0.05, 0), w * 0.31, 0.09, tc, false, 14)
	_dome(st, Vector3(0, 2.6, -w * 0.55), w * 0.42, 1.1, CER)
	_s(st, Vector3(0, 3.95, -w * 0.55), Vector3(0.3, 0.42, 0.3), MeshUtil.glow(VEIN))
	_vault(st, Vector3(0, 0.1, w * 0.62), w * 0.42, 1.9, 0.35, GOLD, METAL)
	_vault_edge(st, Vector3(0, 0.1, w * 0.82), w * 0.42, 1.9, VEIN, 0.06)
	_b(st, Vector3(0, 2.45, w * 0.62), Vector3(w * 0.55, 0.5, 0.1), tc)
	for sx in [-1.0, 1.0]:
		_line(st, Vector3(sx * w * 0.42, 0.18, w * 0.75), Vector3(sx * w * 0.1, 0.18, -w * 0.2), 0.05, VEIN)
		_b(st, Vector3(sx * w * 0.9, 1.0, w * 0.55), Vector3(0.45, 1.4, 0.08), tc)
		_b(st, Vector3(sx * w * 0.9, 1.75, w * 0.55), Vector3(0.55, 0.08, 0.1), GOLD, METAL)


static func _i_templo(st: SurfaceTool, w: float, tc: Color) -> void:
	_base_disc(st, w * 1.2)
	_c(st, Vector3(0, 0.4, 0), w * 0.95, 0.4, CER, SOFT)
	_ring(st, Vector3(0, 0.62, 0), w * 0.8, 0.05, VEIN)
	# Pétalos cerámicos que se abren alrededor de una semilla de luz
	for i in 7:
		var a := TAU * float(i) / 7.0 + PI / 7.0 + PI * 0.5
		var dir := Vector3(cos(a), 0, sin(a))
		var pts := [dir * w * 0.62 + Vector3(0, 0.5, 0), dir * w * 1.02 + Vector3(0, 1.9, 0), dir * w * 0.9 + Vector3(0, 3.3, 0), dir * w * 0.5 + Vector3(0, 4.3, 0)]
		for k in 3:
			var p0: Vector3 = pts[k]
			var p1: Vector3 = pts[k + 1]
			MeshUtil.force_layer = SOFT
			UnitParts.rod(st, p0, p1, [0.75, 0.62, 0.34][k], CER if i % 2 == 0 else CER_D, 0.14)
			MeshUtil.force_layer = -2
			_line(st, p0 + dir * 0.09, p1 + dir * 0.09, 0.05, VEIN)
	_c(st, Vector3(0, 1.25, 0), 0.22, 1.4, GOLD, METAL)
	_s(st, Vector3(0, 2.6, 0), Vector3(w * 0.6, w * 0.78, w * 0.6), MeshUtil.glow(Color(0.62, 0.92, 0.55)))
	_ring(st, Vector3(0, 2.6, 0), w * 0.46, 0.06, GOLD, false, 24)
	_s(st, Vector3(0, 4.75, 0), Vector3(0.24, 0.34, 0.24), MeshUtil.glow(VEIN))
	for sx in [-1.0, 1.0]:
		_b(st, Vector3(sx * w * 0.45, 1.25, w * 1.05), Vector3(0.12, 2.1, 0.12), GOLD, METAL)
		_b(st, Vector3(sx * w * 0.45, 1.6, w * 1.05 + 0.07), Vector3(0.4, 1.0, 0.04), tc)


static func _i_fabrica(st: SurfaceTool, w: float, tc: Color) -> void:
	_pad(st, w, w * 0.85, CER_D)
	_dome(st, Vector3(-w * 0.2, 1.0, 0), w * 0.82, 3.2, CER)
	_c(st, Vector3(-w * 0.2, 0.65, 0), w * 0.84, 1.3, CER_D, SOFT)
	_ring(st, Vector3(-w * 0.2, 1.35, 0), w * 0.86, 0.12, tc, false, 28)
	_ring(st, Vector3(-w * 0.2, 2.9, 0), w * 0.68, 0.07, VEIN)
	_c(st, Vector3(-w * 0.2, 4.15, 0), w * 0.24, 0.3, GLASS_G)
	for i in 5:
		_root_vein(st, Vector3(-w * 0.2, 0, 0), 0.4 + TAU * float(i) / 5.0, w * 0.86, w * 0.26, 0.25, 4.05, 0.09)
	for c in [[Vector3(w * 0.72, 0, -w * 0.5), 6.2], [Vector3(w * 0.86, 0, w * 0.18), 4.6]]:
		var p: Vector3 = c[0]
		var h: float = c[1]
		_p(st, "taper", p + Vector3(0, h * 0.5, 0), Vector3(w * 0.45, h, w * 0.45), CER, SOFT)
		_s(st, p + Vector3(0, h + 0.2, 0), Vector3(w * 0.4, w * 0.3, w * 0.4), GOLD, METAL)
		_ring(st, p + Vector3(0, h * 0.6, 0), w * 0.2, 0.07, VEIN, true, 14)
		_ring(st, p + Vector3(0, h * 0.8, 0), w * 0.18, 0.05, VEIN, true, 14)
		_line(st, p + Vector3(0, h * 0.4, 0), Vector3(-w * 0.2, 2.8, 0), 0.09, GOLD, false)
	_vault(st, Vector3(-w * 0.2, 0.05, w * 0.84), w * 0.42, 1.8, 0.4, GOLD, METAL)
	_b(st, Vector3(-w * 0.2, 0.8, w * 0.82), Vector3(w * 0.66, 1.5, 0.1), SLATE, METAL)
	_b(st, Vector3(-w * 0.2, 1.68, w * 0.92), Vector3(w * 0.5, 0.06, 0.04), MeshUtil.glow(VEIN))


static func _i_torre(st: SurfaceTool, w: float, tc: Color) -> void:
	var r := w * 1.05
	_c(st, Vector3(0, -0.15, 0), r * 1.3, 0.8, CER_D, SOFT)
	_ring(st, Vector3(0, 0.27, 0), r * 1.18, 0.06, VEIN)
	_p(st, "taper", Vector3(0, 1.6, 0), Vector3(r * 2.0, 2.8, r * 2.0), CER, SOFT)
	_p(st, "taper", Vector3(0, 4.1, 0), Vector3(r * 1.3, 2.8, r * 1.3), CER, SOFT)
	_s(st, Vector3(0, 6.15, 0), Vector3(r * 1.9, 2.0, r * 1.9), CER, SOFT)
	_c(st, Vector3(0, 6.15, 0), r * 0.98, 0.3, GLASS_G)
	_ring(st, Vector3(0, 6.35, 0), r * 0.99, 0.08, tc, false, 24)
	_ring(st, Vector3(0, 5.95, 0), r * 0.99, 0.05, VEIN, true, 24)
	_s(st, Vector3(0, 7.35, 0), Vector3(0.34, 0.55, 0.34), MeshUtil.glow(VEIN))
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.6
		_root_vein(st, Vector3.ZERO, a, r * 1.25, r * 0.66, 0.3, 2.8, 0.08)
		_root_vein(st, Vector3.ZERO, a + 0.4, r * 0.65, r * 0.42, 2.9, 5.3, 0.05)
	_b(st, Vector3(0, 3.6, r * 0.62), Vector3(r * 0.4, 1.3, 0.08), tc)
	_b(st, Vector3(0, 0.95, r * 0.94), Vector3(0.45, 1.1, 0.1), GLASS_G)
	_vault_edge(st, Vector3(0, 0.4, r * 1.0), 0.32, 1.2, VEIN, 0.05)


## Establo y taller: hangar de arcos; el taller lleva dentro un caminante a medio armar y el establo, cápsulas.
static func _i_hangar(st: SurfaceTool, w: float, tc: Color, workshop: bool) -> void:
	var d := w * (0.85 if workshop else 0.72)
	var hh := 3.6 if workshop else 2.7
	_pad(st, w, d, CER_D)
	for i in 4:
		var z := -d + d * 2.0 * float(i) / 3.0
		_vault(st, Vector3(0, 0.15, z), w * 1.02, hh, d * 0.34, CER if i % 2 == 0 else CER_D, SOFT)
		_vault_edge(st, Vector3(0, 0.15, z + d * 0.18), w * 1.04, hh + 0.05, VEIN if i % 2 == 1 else GOLD, 0.05)
	_p(st, "sph", Vector3(0, 0.15, -d), Vector3(w * 1.95, hh * 1.9, 0.2), CER_D, SOFT)
	_b(st, Vector3(0, hh + 0.28, 0), Vector3(0.45, 0.14, d * 2.2), tc)
	_b(st, Vector3(0, hh + 0.02, d * 1.19), Vector3(w * 0.7, 0.42, 0.08), tc)
	for sx in [-1.0, 1.0]:
		_line(st, Vector3(sx * w * 0.45, 0.2, d * 1.2), Vector3(sx * w * 0.45, 0.2, -d * 0.4), 0.05, VEIN)
	if workshop:
		_s(st, Vector3(0, 1.7, d * 0.1), Vector3(w * 0.8, 0.8, w * 0.95), CER, SOFT)
		_b(st, Vector3(0, 2.1, d * 0.1), Vector3(w * 0.4, 0.3, w * 0.45), tc, METAL)
		for sx in [-1.0, 1.0]:
			for sz in [-0.3, 0.45]:
				var hip := Vector3(sx * w * 0.32, 1.65, d * sz)
				var knee := hip + Vector3(sx * 0.4, 0.3, 0)
				_line(st, hip, knee, 0.16, Color(0.36, 0.4, 0.47), false)
				_line(st, knee, Vector3(knee.x + sx * 0.1, 0.2, knee.z), 0.13, CER, false)
	else:
		for sx in [-1.0, 1.0]:
			var p := Vector3(sx * w * 0.42, 0.75, d * 0.2)
			_s(st, p, Vector3(w * 0.55, 0.75, d * 1.25), CER, SOFT)
			_s(st, p + Vector3(0, 0.2, d * 0.2), Vector3(w * 0.38, 0.5, d * 0.55), GLASS_G)
			_b(st, p + Vector3(0, -0.1, 0), Vector3(w * 0.58, 0.14, d * 0.8), tc, METAL)
			_ring(st, Vector3(p.x, 0.24, p.z), w * 0.24, 0.05, VEIN, true, 14)


# ---------------------------------------------------------------- Puerto (ambas épocas)

## Muelle sobre pilotes hacia +Z (la vista lo gira hacia el agua), con terminal y grúa.
static func _puerto(st: SurfaceTool, w: float, s: int, tc: Color) -> void:
	var d := w * 0.8
	var ia := s == 7
	var deck := CER_D if ia else STEEL.lightened(0.12)
	var trim := VEIN if ia else CYAN
	_pad(st, w, d, CER_D if ia else SLATE)
	if ia:
		_vault(st, Vector3(0, 0.15, 0), w * 1.0, 2.3, d * 2.0, CER, SOFT)
		_p(st, "sph", Vector3(0, 0.15, -d), Vector3(w * 1.9, 4.3, 0.2), CER_D, SOFT)
		_p(st, "sph", Vector3(0, 0.15, d * 0.9), Vector3(w * 1.8, 4.1, 0.16), GLASS_G)
		_vault_edge(st, Vector3(0, 0.15, d + 0.05), w * 1.02, 2.33, VEIN, 0.08)
		_b(st, Vector3(0, 2.55, 0), Vector3(0.4, 0.12, d * 2.0), tc)
	else:
		_glass_block(st, Vector3(0, 0.16, 0), Vector3(w * 1.9, 1.9, d * 1.9), 2)
		_solar(st, Vector3(0, 2.4, 0), w * 1.6, d * 1.4)
		_b(st, Vector3(0, 1.5, d + 0.02), Vector3(w * 1.6, 0.3, 0.08), tc)
	_door(st, d, 0.9, 1.15, 0.0, trim)
	var pl := 6.0
	var pw := 1.7
	var y := 0.32
	var z0 := d + 0.1
	_b(st, Vector3(0, y, z0 + pl * 0.5), Vector3(pw, 0.14, pl), deck, CONC)
	_b(st, Vector3(0, y, z0 + pl - 0.5), Vector3(3.6, 0.14, 1.3), deck.darkened(0.06), CONC)
	for sx in [-1.0, 1.0]:
		_b(st, Vector3(sx * pw * 0.5, y + 0.08, z0 + pl * 0.5), Vector3(0.05, 0.03, pl), MeshUtil.glow(trim))
		_b(st, Vector3(sx * 1.78, y + 0.08, z0 + pl - 0.5), Vector3(0.05, 0.03, 1.3), MeshUtil.glow(trim))
		for k in 4:
			_c(st, Vector3(sx * pw * 0.5, -1.6, z0 + 0.6 + float(k) * 1.5), 0.11, 4.0, CER_D if ia else STEEL, METAL)
		_c(st, Vector3(sx * 1.7, -1.6, z0 + pl - 0.5), 0.11, 4.0, CER_D if ia else STEEL, METAL)
	_b(st, Vector3(0.45, y + 0.36, z0 + 1.6), Vector3(0.55, 0.55, 0.7), tc, METAL)
	_b(st, Vector3(-0.4, y + 0.3, z0 + 2.7), Vector3(0.55, 0.45, 0.8), STEEL, METAL)
	var cx := -pw * 0.5 - 0.05
	var cz := z0 + pl * 0.45
	if ia:
		_path(st, [Vector3(cx - 0.3, 0.0, cz), Vector3(cx - 0.45, 1.8, cz), Vector3(cx + 0.2, 3.0, cz), Vector3(cx + 1.6, 3.1, cz)], 0.22, CER, false)
		_line(st, Vector3(cx + 1.6, 3.1, cz), Vector3(cx + 1.6, 2.0, cz), 0.04, VEIN)
		_s(st, Vector3(cx + 1.6, 1.9, cz), Vector3(0.34, 0.34, 0.34), MeshUtil.glow(VEIN))
	else:
		_b(st, Vector3(cx - 0.3, 1.6, cz), Vector3(0.18, 3.2, 0.18), Color(0.95, 0.68, 0.16), METAL)
		_b(st, Vector3(cx + 0.9, 3.15, cz), Vector3(2.6, 0.16, 0.16), Color(0.95, 0.68, 0.16), METAL)
		_b(st, Vector3(cx + 1.9, 2.5, cz), Vector3(0.04, 1.2, 0.04), SLATE, METAL)
		_b(st, Vector3(cx + 1.9, 1.85, cz), Vector3(0.5, 0.3, 0.4), tc, METAL)
	_b(st, Vector3(1.7, y + 0.8, z0 + pl - 0.1), Vector3(0.08, 1.4, 0.08), SLATE, METAL)
	_s(st, Vector3(1.7, y + 1.6, z0 + pl - 0.1), Vector3(0.24, 0.24, 0.24), MeshUtil.glow(trim))


# ---------------------------------------------------------------- Centro de datos, silo y antena

## Naves de servidores con hileras de luces y dos torres de refrigeración. `s` 7 = acabado de la IA.
static func datacenter(st: SurfaceTool, w: float, s: int, tc: Color) -> void:
	var ia := s >= 7
	var shell := CER if ia else PANEL
	var trim := VEIN if ia else CYAN
	_pad(st, w, w * 0.9, CER_D if ia else SLATE)
	for k in 2:
		var z := -w * 0.42 + w * 0.86 * float(k)
		var c := Vector3(-w * 0.26, 0.0, z)
		if ia:
			_vault(st, c + Vector3(0, 1.45, 0), w * 0.74, 0.6, w * 0.66, shell, SOFT)
		_b(st, c + Vector3(0, 0.85, 0), Vector3(w * 1.45, 1.4, w * 0.62), shell, SOFT if ia else METAL)
		_b(st, c + Vector3(0, 1.66, 0), Vector3(w * 1.5, 0.14, w * 0.68), SLATE if not ia else GOLD, METAL)
		# Frente de armarios con pilotos
		_b(st, c + Vector3(0, 0.85, w * 0.315), Vector3(w * 1.35, 1.1, 0.03), Color(0.09, 0.11, 0.15))
		for i in 9:
			var x := -w * 0.6 + w * 0.15 * float(i)
			_b(st, c + Vector3(x, 0.85, w * 0.335), Vector3(0.025, 1.05, 0.02), STEEL, METAL)
			for j in 4:
				var lit: Color = trim if (i * 7 + j * 3 + k) % 5 != 0 else Color(0.45, 1.0, 0.4)
				_b(st, c + Vector3(x + w * 0.07, 0.45 + 0.27 * float(j), w * 0.34), Vector3(w * 0.08, 0.05, 0.015), MeshUtil.glow(lit))
		for i in 3:
			_c(st, c + Vector3(-w * 0.42 + w * 0.42 * float(i), 2.12 if ia else 1.82, 0), w * 0.11, 0.18, SLATE, METAL)
	for k in 2:
		var p := Vector3(w * 0.74, 0.0, -w * 0.42 + w * 0.84 * float(k))
		_p(st, "taper", p + Vector3(0, 1.6, 0), Vector3(w * 0.66, 3.2, w * 0.66), shell, SOFT if ia else CONC)
		_c(st, p + Vector3(0, 3.45, 0), w * 0.215, 0.55, shell, SOFT if ia else CONC)
		_c(st, p + Vector3(0, 3.74, 0), w * 0.18, 0.05, Color(0.07, 0.08, 0.1))
		_ring(st, p + Vector3(0, 3.62, 0), w * 0.225, 0.08, tc, false, 16)
		_ring(st, p + Vector3(0, 2.3, 0), w * 0.25, 0.06, trim, true, 16)
	_b(st, Vector3(-w * 0.26, 1.95, w * 0.78), Vector3(w * 0.6, 0.4, 0.08), tc)
	_line(st, Vector3(-w * 1.02, 0.2, w * 0.86), Vector3(w * 0.45, 0.2, w * 0.86), 0.07, trim)


## Aeródromo (Digital e IA): pista corta a un lado, hangar curvo abierto con un reactor dentro, torre de control y
## manga de viento. El radar de la torre gira (lo añade `BuildingModel`). Más oscuro y con cian en la época 9.
static func aerodrome(st: SurfaceTool, w: float, s: int, tc: Color) -> void:
	var ia := s >= 7
	var ground := Color(0.2, 0.23, 0.29) if ia else Color(0.4, 0.43, 0.47)
	var asphalt := Color(0.07, 0.08, 0.11) if ia else Color(0.14, 0.15, 0.17)
	var shell := Color(0.23, 0.27, 0.36) if ia else STEEL
	var trim := Color(0.4, 0.45, 0.55) if ia else Color(0.66, 0.7, 0.74)
	var mark := MeshUtil.glow(CYAN) if ia else Color(0.95, 0.76, 0.16)
	_pad(st, w, w, ground)
	# Pista a la derecha, a lo largo de Z
	var rx := w * 0.56
	_b(st, Vector3(rx, 0.19, 0), Vector3(w * 0.82, 0.08, w * 2.12), asphalt)
	for i in 5:   # eje discontinuo
		_b(st, Vector3(rx, 0.235, -w * 0.5 + w * 0.26 * float(i)), Vector3(0.09, 0.012, w * 0.14), mark)
	for i in 4:   # umbrales
		var x := rx - w * 0.27 + w * 0.18 * float(i)
		for sz in [-1.0, 1.0]:
			_b(st, Vector3(x, 0.235, sz * w * 0.86), Vector3(0.11, 0.012, w * 0.2), mark)
	for sx in [-1.0, 1.0]:
		var x: float = rx + sx * w * 0.38
		_b(st, Vector3(x, 0.235, 0), Vector3(0.06, 0.012, w * 2.0), MeshUtil.glow(CYAN) if ia else trim)
		for i in 7:   # balizas
			_b(st, Vector3(x + sx * 0.1, 0.28, -w + w * 0.333 * float(i)), Vector3(0.09, 0.12, 0.09),
				MeshUtil.glow(CYAN if ia else Color(1.0, 0.66, 0.15)))
	# Hangar curvo, abierto hacia delante
	var hc := Vector3(-w * 0.47, 0.16, -w * 0.4)
	var hw := w * 0.52
	var hh := 1.75
	var depth := w * 1.14
	_b(st, hc + Vector3(0, 0.03, 0), Vector3(hw * 1.9, 0.06, depth), asphalt)
	_vault(st, hc, hw, hh, depth, shell, METAL)
	for i in 4:   # fondo cerrado
		var k := (float(i) + 0.5) / 4.0
		_b(st, hc + Vector3(0, hh * k, -depth * 0.47), Vector3(hw * 2.0 * sqrt(1.0 - k * k), hh * 0.26, 0.1), SLATE, METAL)
	for z in [-0.3, 0.14]:   # bandas del equipo sobre la cubierta
		_vault(st, hc + Vector3(0, 0.07, depth * z), hw, hh, depth * 0.22, tc, METAL)
	for z in [-0.5, 0.5]:
		var c := hc + Vector3(0, 0.02, depth * z)
		if ia:
			_vault_edge(st, c, hw + 0.03, hh + 0.05, CYAN, 0.09)
		else:
			_vault(st, c, hw + 0.04, hh + 0.04, 0.12, trim, METAL)
	# Reactor aparcado en la boca del hangar
	var jet := hc + Vector3(w * 0.14, 0.45, depth * 0.48)
	_b(st, jet, Vector3(0.3, 0.2, 1.5), trim, METAL)
	_p(st, "pyr", jet + Vector3(0, 0, 0.94), Vector3(0.3, 0.42, 0.22), trim, METAL, 0.0, Vector3(PI * 0.5, 0, 0))
	for sx in [-1.0, 1.0]:
		_b(st, jet + Vector3(sx * 0.4, -0.04, -0.28), Vector3(0.72, 0.06, 0.4), trim, METAL, -0.45 * sx)
		_b(st, jet + Vector3(sx * 0.13, 0.24, -0.6), Vector3(0.05, 0.3, 0.3), tc, METAL)
		_b(st, jet + Vector3(sx * 0.16, -0.24, 0), Vector3(0.07, 0.24, 0.1), SLATE, METAL)
	# Torre de control delante a la izquierda
	var tp := Vector3(-w * 0.8, 0.16, w * 0.66)
	_b(st, tp + Vector3(0, 0.18, 0), Vector3(w * 0.52, 0.36, w * 0.52), SLATE, CONC)
	_p(st, "taper", tp + Vector3(0, 1.55, 0), Vector3(w * 0.34, 2.6, w * 0.34), shell, METAL if ia else CONC)
	_p(st, "hex", tp + Vector3(0, 2.9, 0), Vector3(w * 0.52, 0.14, w * 0.52), tc, METAL)
	_p(st, "hex", tp + Vector3(0, 3.22, 0), Vector3(w * 0.46, 0.5, w * 0.46), MeshUtil.glow(Color(0.1, 0.5, 0.62) if ia else Color(0.95, 0.72, 0.3)))
	_p(st, "hex", tp + Vector3(0, 3.54, 0), Vector3(w * 0.58, 0.14, w * 0.58), SLATE, METAL)
	_p(st, "hex", tp + Vector3(0, 3.65, 0), Vector3(w * 0.34, 0.08, w * 0.34), tc, METAL)
	if ia:
		_ring(st, tp + Vector3(0, 2.3, 0), w * 0.17, 0.07, CYAN, true, 12)
		_line(st, tp + Vector3(0, 0.4, w * 0.165), tp + Vector3(0, 2.8, w * 0.115), 0.06, CYAN)
	# Manga de viento en la esquina delantera de la pista
	var mp := Vector3(w * 0.02, 0.16, w * 0.92)
	_c(st, mp + Vector3(0, 0.75, 0), 0.035, 1.5, trim, METAL)
	for i in 3:
		_c(st, mp + Vector3(-0.14 - 0.2 * float(i), 1.45 - 0.04 * float(i), 0), 0.13 - 0.03 * float(i), 0.2,
			Color(0.98, 0.45, 0.1) if i % 2 == 0 else SLATE, NONE, Vector3(0, 0, PI * 0.5 - 0.2))


## Posición del radar giratorio sobre la torre de control del aeródromo.
static func radar_pos(w: float) -> Vector3:
	return Vector3(-w * 0.8, 3.85, w * 0.66)


static func radar_mesh(s: int, tc: Color) -> ArrayMesh:
	return MeshUtil.cached("bfradar:%d:%s" % [s, tc.to_html(false)], func(st: SurfaceTool):
		_c(st, Vector3(0, 0.03, 0), 0.05, 0.3, SLATE, METAL)
		_b(st, Vector3(0, 0.3, 0), Vector3(1.35, 0.36, 0.08), Color(0.4, 0.45, 0.55), METAL)
		_b(st, Vector3(0, 0.3, -0.05), Vector3(1.05, 0.24, 0.04), tc, METAL)
		_b(st, Vector3(0, 0.3, 0.05), Vector3(0.95, 0.06, 0.02), MeshUtil.glow(CYAN if s >= 7 else Color(1.0, 0.45, 0.2))))


## Silo de misiles: collar de hormigón con la compuerta entreabierta, franjas de peligro y el misil asomando.
static func silo(st: SurfaceTool, w: float, tc: Color) -> void:
	var concrete := Color(0.55, 0.54, 0.5)
	var yellow := Color(0.96, 0.76, 0.1)
	var black := Color(0.08, 0.08, 0.08)
	_p(st, "hex", Vector3(0, -0.05, 0), Vector3(w * 2.5, 0.8, w * 2.5), concrete.darkened(0.2), CONC)
	_c(st, Vector3(0, 0.55, 0), w * 0.92, 0.6, concrete, CONC)
	_c(st, Vector3(0, 0.87, 0), w * 0.68, 0.1, black)
	for i in 24:   # franjas de peligro en el borde
		var a := TAU * float(i) / 24.0
		_b(st, Vector3(cos(a) * w * 0.82, 0.88, sin(a) * w * 0.82), Vector3(w * 0.23, 0.09, w * 0.2), yellow if i % 2 == 0 else black, NONE, -a)
	# Cabeza del misil en el pozo
	_c(st, Vector3(0, 0.95, -w * 0.05), w * 0.27, 0.6, Color(0.86, 0.87, 0.88), METAL)
	_p(st, "cone", Vector3(0, 1.72, -w * 0.05), Vector3(w * 0.54, 0.95, w * 0.54), Color(0.8, 0.16, 0.12), METAL)
	_c(st, Vector3(0, 1.16, -w * 0.05), w * 0.28, 0.08, black)
	# Compuerta levantada, con su bisagra atrás
	var tilt := Vector3(-0.95, 0, 0)
	var lid := Vector3(0, 1.5, -w * 1.02)
	var bs := Basis.from_euler(tilt)
	_c(st, lid, w * 0.72, 0.22, concrete.lightened(0.05), CONC, tilt)
	_c(st, lid + bs * Vector3(0, 0.12, 0), w * 0.5, 0.05, concrete.darkened(0.15), CONC, tilt)
	for i in 5:
		_b(st, lid + bs * Vector3(w * (-0.36 + 0.18 * float(i)), 0.17, 0), Vector3(w * 0.09, 0.03, w * 0.75), yellow if i % 2 == 0 else black, NONE, 0.0, tilt)
	for sx in [-1.0, 1.0]:
		_line(st, Vector3(sx * w * 0.45, 0.85, -w * 0.45), lid + bs * Vector3(sx * w * 0.45, -0.1, w * 0.2), 0.12, Color(0.6, 0.62, 0.66), false)
	# Búnker de control con la marca del equipo y conductos
	_b(st, Vector3(w * 0.98, 0.55, w * 0.55), Vector3(w * 0.5, 0.9, w * 0.6), concrete.darkened(0.1), CONC)
	_b(st, Vector3(w * 0.98, 1.05, w * 0.55), Vector3(w * 0.56, 0.12, w * 0.66), tc, METAL)
	_b(st, Vector3(w * 0.98, 0.65, w * 0.86), Vector3(w * 0.34, 0.16, 0.03), MeshUtil.glow(Color(1.0, 0.35, 0.2)))
	_line(st, Vector3(w * 0.95, 0.4, w * 0.25), Vector3(w * 0.7, 0.4, -w * 0.45), 0.14, Color(0.4, 0.4, 0.42), false)
	_b(st, Vector3(-w * 1.0, 0.95, w * 0.55), Vector3(0.12, 1.6, 0.12), black)


## Luces rojas del silo y de la antena (malla aparte para que parpadeen).
static func beacon_mesh(kind: String, w: float) -> ArrayMesh:
	return MeshUtil.cached("bfx:beacon:%s" % kind, func(st: SurfaceTool):
		if kind == "silo":
			MeshUtil.sph(st, Vector3(-w * 1.0, 1.85, w * 0.55), Vector3(0.2, 0.2, 0.2), Color.WHITE)
			MeshUtil.sph(st, Vector3(w * 0.98, 1.22, w * 0.55), Vector3(0.11, 0.11, 0.11), Color.WHITE)
		else:
			MeshUtil.sph(st, Vector3(0, 11.0, 0), Vector3(0.22, 0.22, 0.22), Color.WHITE)
			MeshUtil.sph(st, Vector3(0, 6.3, 0.72), Vector3(0.1, 0.1, 0.1), Color.WHITE))


## Antena de celosía con parábolas y su caseta de emisión.
static func antenna(st: SurfaceTool, w: float, tc: Color) -> void:
	var steel := Color(0.62, 0.64, 0.68)
	var red := Color(0.72, 0.2, 0.16)
	var concrete := Color(0.5, 0.49, 0.46)
	_b(st, Vector3(0, -0.2, 0), Vector3(w * 2.3, 0.75, w * 2.3), concrete, CONC)
	var levels := 7
	var top := 10.4
	var half := func(y: float) -> float: return lerpf(w * 0.82, 0.16, y / top)
	for i in levels:
		var y0 := top * float(i) / float(levels)
		var y1 := top * float(i + 1) / float(levels)
		var h0: float = half.call(y0)
		var h1: float = half.call(y1)
		var col := red if i % 2 == 0 else Color(0.86, 0.86, 0.84)
		var c0 := [Vector3(-h0, y0, -h0), Vector3(h0, y0, -h0), Vector3(h0, y0, h0), Vector3(-h0, y0, h0)]
		var c1 := [Vector3(-h1, y1, -h1), Vector3(h1, y1, -h1), Vector3(h1, y1, h1), Vector3(-h1, y1, h1)]
		for k in 4:
			var k2 := (k + 1) % 4
			_line(st, c0[k], c1[k], 0.12, col, false)
			_line(st, c1[k], c1[k2], 0.06, col, false)
			_line(st, c0[k], c1[k2], 0.05, steel, false)
	_line(st, Vector3(0, top, 0), Vector3(0, 10.95, 0), 0.07, steel, false)
	for dish in [[7.6, 0.4, 1.5], [6.2, 2.6, 1.2], [8.9, -1.7, 0.95]]:
		var y: float = dish[0]
		var a: float = dish[1]
		var r: float = dish[2]
		var dir := Vector3(sin(a), 0, cos(a))
		var p: Vector3 = dir * (float(half.call(y)) + 0.32) + Vector3(0, y, 0)
		_line(st, Vector3(0, y, 0), p, 0.09, steel, false)
		_p(st, "sph", p, Vector3(r, r, r * 0.3), CER, METAL, a)
		_line(st, p + dir * 0.1, p + dir * (r * 0.45), 0.04, steel, false)
		_s(st, p + dir * (r * 0.47), Vector3(0.13, 0.13, 0.13), MeshUtil.glow(Color(1.0, 0.4, 0.3)))
	_b(st, Vector3(w * 0.72, 0.65, w * 0.72), Vector3(w * 0.65, 1.0, w * 0.6), concrete.darkened(0.15), CONC)
	_b(st, Vector3(w * 0.72, 1.2, w * 0.72), Vector3(w * 0.72, 0.12, w * 0.66), tc, METAL)
	_b(st, Vector3(w * 0.72, 0.7, w * 1.03), Vector3(w * 0.45, 0.3, 0.03), MeshUtil.glow(Color(1.0, 0.45, 0.25)))
	_b(st, Vector3(-w * 0.55, 2.2, w * 0.66), Vector3(0.55, 1.1, 0.06), tc)
