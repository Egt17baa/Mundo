class_name RtsCamera
extends Node3D
## Cámara RTS inclinada. Trabaja en coordenadas lógicas (píxeles del plano 2D).
## `focus`, `zoom` y `yaw` son los valores objetivo; la cámara real se acerca a ellos suavemente.
## Gestos: arrastrar desplaza, pellizcar hace zoom, girar con dos dedos cambia el yaw;
## en PC, rueda = zoom, Q/E = girar, WASD o botón central = desplazar (lo lee PlayerController).

const ZOOM_MIN := 0.35
const ZOOM_MAX := 2.2
const PITCH := deg_to_rad(55.0)
const FOV := 50.0
const DIST_FAR := 140.0
const DIST_NEAR := 22.0
const SMOOTH := 14.0

var focus := Vector2(1600, 1600)
var zoom := 1.0:
	set(v):
		zoom = clampf(v, ZOOM_MIN, ZOOM_MAX)
var yaw := 0.0

var camera: Camera3D
var _focus := Vector2(1600, 1600)
var _zoom := 1.0
var _yaw := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = FOV
	camera.far = 900.0
	add_child(camera)
	camera.make_current()
	snap()


## Salta al objetivo sin suavizado.
func snap() -> void:
	_focus = focus
	_zoom = zoom
	_yaw = yaw
	_apply()


func _process(delta: float) -> void:
	var k := 1.0 - exp(-SMOOTH * delta)
	_focus = _focus.lerp(focus, k)
	_zoom = lerpf(_zoom, zoom, k)
	_yaw = lerp_angle(_yaw, yaw, k)
	if _focus.distance_squared_to(focus) < 0.01:
		_focus = focus
	_apply()


func clamp_to_map() -> void:
	focus = Vector2(clampf(focus.x, 0.0, World.MAP_SIZE.x), clampf(focus.y, 0.0, World.MAP_SIZE.y))


# ---------------------------------------------------------------- Geometría

static func distance_for(z: float) -> float:
	var t := clampf((z - ZOOM_MIN) / (ZOOM_MAX - ZOOM_MIN), 0.0, 1.0)
	return lerpf(DIST_FAR, DIST_NEAR, t)


static func transform_for(f: Vector2, z: float, yw: float) -> Transform3D:
	var basis := Basis(Vector3.UP, yw) * Basis(Vector3.RIGHT, -PITCH)
	var target := Coords.to3(f, Coords.surface_height(f))
	return Transform3D(basis, target + basis * Vector3(0, 0, distance_for(z)))


func _apply() -> void:
	if camera == null:
		return
	var xf := transform_for(_focus, _zoom, _yaw)
	camera.transform = xf
	camera.near = maxf(0.5, distance_for(_zoom) * 0.08)


func _viewport_size() -> Vector2:
	if not is_inside_tree():
		return Vector2(1280, 720)
	return get_viewport().get_visible_rect().size


## Rayo desde la pantalla (con la cámara dada) cortado con el terreno.
func _ground_hit(screen: Vector2, xf: Transform3D) -> Vector2:
	var vs := _viewport_size()
	var th := tan(deg_to_rad(FOV) * 0.5)
	var dir_cam := Vector3((screen.x / vs.x * 2.0 - 1.0) * th * vs.x / vs.y,
		-(screen.y / vs.y * 2.0 - 1.0) * th, -1.0)
	var dir := (xf.basis * dir_cam).normalized()
	var o := xf.origin
	var h := 0.0
	var hit := Vector3.ZERO
	for i in 3:
		var t := (h - o.y) / minf(dir.y, -0.001)
		hit = o + dir * t
		h = Coords.surface_height_m(hit.x, hit.z)
	return Coords.to2(hit)


func screen_to_world(screen: Vector2) -> Vector2:
	return _ground_hit(screen, transform_for(_focus, _zoom, _yaw))


## Igual que screen_to_world pero con los valores objetivo (para gestos coherentes).
func screen_to_world_target(screen: Vector2) -> Vector2:
	return _ground_hit(screen, transform_for(focus, zoom, yaw))


func world_to_screen(p: Vector2, y: float = 0.0) -> Vector2:
	var xf := transform_for(_focus, _zoom, _yaw)
	var v := xf.affine_inverse() * Coords.to3(p, Coords.surface_height(p) + y)
	if v.z > -0.05:
		return Vector2(-100000.0, -100000.0)
	var vs := _viewport_size()
	var th := tan(deg_to_rad(FOV) * 0.5)
	var nx := v.x / (-v.z) / (th * vs.x / vs.y)
	var ny := v.y / (-v.z) / th
	return Vector2((nx * 0.5 + 0.5) * vs.x, (0.5 - ny * 0.5) * vs.y)


func is_on_screen(p: Vector2, margin: float = 0.0) -> bool:
	var s := world_to_screen(p, 1.0)
	var vs := _viewport_size()
	return s.x >= -margin and s.y >= -margin and s.x <= vs.x + margin and s.y <= vs.y + margin


## Las cuatro esquinas de la pantalla proyectadas al suelo (trapecio de visión).
func visible_world_polygon() -> PackedVector2Array:
	var vs := _viewport_size()
	return PackedVector2Array([
		screen_to_world(Vector2(0, 0)), screen_to_world(Vector2(vs.x, 0)),
		screen_to_world(vs), screen_to_world(Vector2(0, vs.y))])


## Rectángulo que envuelve el trapecio de visión.
func visible_world_rect() -> Rect2:
	var poly := visible_world_polygon()
	var r := Rect2(poly[0], Vector2.ZERO)
	for i in range(1, poly.size()):
		r = r.expand(poly[i])
	return r


# ---------------------------------------------------------------- Gestos

## Desplaza la vista como si se arrastrase el suelo `rel` píxeles de pantalla.
func pan_screen(rel: Vector2) -> void:
	var vs := _viewport_size()
	var c := vs * 0.5
	focus += screen_to_world_target(c) - screen_to_world_target(c + rel)
	clamp_to_map()


## Cambia el zoom manteniendo fijo el punto del suelo bajo `screen`.
func zoom_at(new_zoom: float, screen: Vector2) -> void:
	var before := screen_to_world_target(screen)
	zoom = new_zoom
	var after := screen_to_world_target(screen)
	focus += before - after
	clamp_to_map()


func rotate_by(dyaw: float) -> void:
	yaw = wrapf(yaw + dyaw, -PI, PI)


## Mueve el foco en el plano lógico según la orientación de la cámara (arriba = hacia donde mira).
func move_relative(dir: Vector2) -> void:
	focus += dir.rotated(-yaw)
	clamp_to_map()
