class_name Coords
extends RefCounted
## Conversión entre el plano lógico 2D (píxeles) y el mundo 3D (metros). Solo funciones estáticas.
## La simulación vive en 2D; la escena 3D solo la representa.

const PX_PER_M := 16.0
## Anchura del anillo decorativo (colinas y costa) alrededor del mapa jugable, en metros.
const RING_M := 60.0
const WATER_Y := -1.4

static var _relief: FastNoiseLite
static var _hills: FastNoiseLite
## Relieve del agua: fracción de agua y profundidad (m bajo WATER_Y) suavizadas, en una rejilla de _wn x _wn celdas.
static var _wn := 0
static var _wcell := 32.0
static var _wf := PackedFloat32Array()
static var _wd := PackedFloat32Array()


static func to3(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x / PX_PER_M, y, p.y / PX_PER_M)


static func to2(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z) * PX_PER_M


## Tamaño del mapa jugable en metros.
static func map_m() -> Vector2:
	return World.MAP_SIZE / PX_PER_M


## Distancia (en metros) desde un punto en metros al rectángulo jugable; 0 dentro.
static func dist_outside_m(mx: float, mz: float) -> float:
	var m := map_m()
	var dx := maxf(maxf(-mx, mx - m.x), 0.0)
	var dz := maxf(maxf(-mz, mz - m.y), 0.0)
	return sqrt(dx * dx + dz * dz)


static func _init_noise() -> void:
	if _relief != null:
		return
	_relief = FastNoiseLite.new()
	_relief.seed = 4242
	_relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_relief.frequency = 0.035
	_relief.fractal_octaves = 2
	_hills = FastNoiseLite.new()
	_hills.seed = 777
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.02
	_hills.fractal_octaves = 3


## Altura del terreno en metros para un punto en metros (determinista).
static func ground_height_m(mx: float, mz: float) -> float:
	_init_noise()
	var d := dist_outside_m(mx, mz)
	# Zona jugable: relieve suave de unos ±0,6 m que se apaga al salir del mapa.
	var h := _relief.get_noise_2d(mx, mz) * 0.6 * (1.0 - smoothstep(0.0, 8.0, d))
	if d == 0.0 and _wn > 0:
		h = _sink_water(mx, mz, h)
	if d > 0.0:
		var n := 0.5 + 0.5 * _hills.get_noise_2d(mx, mz)
		var up := smoothstep(2.0, 24.0, d) * (1.0 - smoothstep(34.0, 60.0, d))
		h += up * (6.0 + 16.0 * n) - smoothstep(30.0, RING_M, d) * 4.5
		if _wn > 0:
			h = _sink_water_out(mx, mz, h, d)
	return h


## Altura de la superficie visible (terreno o agua, la que quede más alta) en metros.
static func surface_height_m(mx: float, mz: float) -> float:
	return maxf(ground_height_m(mx, mz), WATER_Y)


## Altura de la superficie visible en un punto lógico (para barcos, proyectiles y el rayo de la cámara).
static func surface_height(p: Vector2) -> float:
	return surface_height_m(p.x / PX_PER_M, p.y / PX_PER_M)


## Altura del terreno en un punto lógico.
static func ground_height(p: Vector2) -> float:
	return ground_height_m(p.x / PX_PER_M, p.y / PX_PER_M)


## Copia la máscara de agua (0 tierra, 1 vado, 2 profunda; w x w celdas de `cell` px) para bajar el fondo:
## el vado queda ~0,6 m y el agua profunda ~3 m bajo WATER_Y, con orillas suaves. Se precalcula una rejilla
## suavizada, así que ground_height sigue siendo barata. Sin llamarla, el terreno no cambia.
static func set_water(mask: PackedByteArray, cell: float, w: int) -> void:
	_wn = w
	_wcell = cell
	var f := PackedFloat32Array()
	var d := PackedFloat32Array()
	f.resize(w * w)
	d.resize(w * w)
	for i in w * w:
		var m := mask[i]
		f[i] = 1.0 if m > 0 else 0.0
		d[i] = 3.0 if m == 2 else (0.6 if m == 1 else 0.0)
	for k in 2:
		f = _blur(f, w)
		d = _blur(d, w)
	_wf = f
	_wd = d


static func _blur(a: PackedFloat32Array, w: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * w)
	for y in w:
		for x in w:
			var acc := 0.0
			for dy in range(-1, 2):
				var yy := clampi(y + dy, 0, w - 1)
				for dx in range(-1, 2):
					acc += a[yy * w + clampi(x + dx, 0, w - 1)]
			out[y * w + x] = acc / 9.0
	return out


static func _bilinear(a: PackedFloat32Array, gx: float, gy: float) -> float:
	var x0 := clampi(int(floor(gx)), 0, _wn - 1)
	var y0 := clampi(int(floor(gy)), 0, _wn - 1)
	var x1 := mini(x0 + 1, _wn - 1)
	var y1 := mini(y0 + 1, _wn - 1)
	var fx := clampf(gx - float(x0), 0.0, 1.0)
	var fy := clampf(gy - float(y0), 0.0, 1.0)
	var top := lerpf(a[y0 * _wn + x0], a[y0 * _wn + x1], fx)
	var bot := lerpf(a[y1 * _wn + x0], a[y1 * _wn + x1], fx)
	return lerpf(top, bot, fy)


## Baja la altura h del terreno donde hay agua (mx, mz en metros, dentro del mapa).
static func _sink_water(mx: float, mz: float, h: float) -> float:
	var gx := mx * PX_PER_M / _wcell - 0.5
	var gy := mz * PX_PER_M / _wcell - 0.5
	var fw := _bilinear(_wf, gx, gy)
	if fw < 0.02:
		return h
	var depth := _bilinear(_wd, gx, gy) / fw
	return lerpf(h, WATER_Y - depth, smoothstep(0.15, 0.85, fw))


## Fuera del mapa: el río sigue hacia el mar exterior. Se toma el agua del punto más cercano del borde del mapa y se baja
## el anillo de colinas a lo largo de esa prolongación (un cauce que se ensancha y se funde con el agua exterior), así no
## queda un escalón donde el río toca el borde. Solo cambia el anillo decorativo, nunca el mapa jugable.
static func _sink_water_out(mx: float, mz: float, h: float, d: float) -> float:
	var m := map_m()
	var qx := clampf(mx, 0.0, m.x)
	var qz := clampf(mz, 0.0, m.y)
	var gx := qx * PX_PER_M / _wcell - 0.5
	var gy := qz * PX_PER_M / _wcell - 0.5
	var fw := _bilinear(_wf, gx, gy)
	if fw < 0.02:
		return h
	var depth := _bilinear(_wd, gx, gy) / fw
	var k := smoothstep(0.15, 0.85, fw) * (1.0 - smoothstep(52.0, 64.0, d))
	return lerpf(h, WATER_Y - depth, k)
