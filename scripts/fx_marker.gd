class_name FxMarker
extends Node2D
## Efecto visual breve: círculo que se expande (órdenes) o explosión (muertes).

var color := Color.WHITE
var t := 0.0
var duration := 0.5
var max_r := 18.0


func setup(p: Vector2, c: Color, size: float = 18.0, dur: float = 0.5) -> void:
	position = p
	color = c
	max_r = size
	duration = dur


func _process(delta: float) -> void:
	t += delta
	if t >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := t / duration
	var c := color
	c.a = 1.0 - k
	draw_arc(Vector2.ZERO, max_r * (0.3 + k), 0.0, TAU, 28, c, 2.5)
