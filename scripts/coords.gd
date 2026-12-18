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
	if d > 0.0:
		var n := 0.5 + 0.5 * _hills.get_noise_2d(mx, mz)
		var up := smoothstep(2.0, 24.0, d) * (1.0 - smoothstep(34.0, 60.0, d))
		h += up * (6.0 + 16.0 * n) - smoothstep(30.0, RING_M, d) * 4.5
	return h


## Altura del terreno en un punto lógico.
static func ground_height(p: Vector2) -> float:
	return ground_height_m(p.x / PX_PER_M, p.y / PX_PER_M)
