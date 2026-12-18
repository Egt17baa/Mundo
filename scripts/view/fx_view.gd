class_name FxView
extends Node3D
## Vista 3D de un marcador de órdenes o de una explosión: anillo en el suelo que se expande y se desvanece.

var marker
var _mat: StandardMaterial3D
var _col := Color.WHITE
var _ring: MeshInstance3D

static var _torus: TorusMesh


static func release() -> void:
	_torus = null


func bind(m) -> void:
	marker = m
	_col = m.color
	if _torus == null:
		_torus = TorusMesh.new()
		_torus.inner_radius = 0.92
		_torus.outer_radius = 1.0
		_torus.rings = 28
		_torus.ring_segments = 4
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = _col
	_ring = MeshInstance3D.new()
	_ring.mesh = _torus
	_ring.material_override = _mat
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	var p: Vector2 = m.position
	position = Coords.to3(p, Coords.ground_height(p) + 0.12)
	_update()


func _process(_delta: float) -> void:
	if marker == null or not is_instance_valid(marker):
		queue_free()
		return
	_update()


func _update() -> void:
	var k: float = clampf(marker.t / marker.duration, 0.0, 1.0)
	var r: float = marker.max_r / Coords.PX_PER_M * (0.3 + k)
	_ring.scale = Vector3(r, 1.0, r)
	var c := _col
	c.a = 1.0 - k
	_mat.albedo_color = c
