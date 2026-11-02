class_name Projectile
extends Node2D
## Flecha, piedra de honda o proyectil de catapulta que persigue a su objetivo.

var world
var target
var source
var damage := 0.0
var speed := 460.0
var siege := false
var life := 3.0


func setup(src, tgt, dmg: float, is_siege: bool) -> void:
	source = src
	target = tgt
	damage = dmg
	siege = is_siege
	speed = 260.0 if siege else 460.0
	var start: Vector2 = src.position
	position = start + Vector2(0, -12)


func _process(delta: float) -> void:
	life -= delta
	if not Entity.alive(target) or life <= 0.0:
		queue_free()
		return
	var tpos: Vector2 = target.position
	var to := tpos + Vector2(0, -6) - position
	var d := to.length()
	var step := speed * delta
	if d <= step + 4.0:
		var src = source if Entity.alive(source) else null
		if siege and world != null:
			world.sound_at("boom", tpos)
		target.take_damage(damage, src)
		queue_free()
		return
	position += to / d * step
	rotation = to.angle()


func _draw() -> void:
	if siege:
		draw_circle(Vector2.ZERO, 5.0, Color(0.35, 0.3, 0.25))
	else:
		draw_line(Vector2(-8, 0), Vector2(5, 0), Color(0.95, 0.9, 0.7), 2.0)
		draw_line(Vector2(5, 0), Vector2(2, -2), Color(0.8, 0.8, 0.8), 1.5)
		draw_line(Vector2(5, 0), Vector2(2, 2), Color(0.8, 0.8, 0.8), 1.5)
