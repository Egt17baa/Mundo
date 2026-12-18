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
## arrow, stone, bullet, shell, missile
var style := "arrow"


func setup(src, tgt, dmg: float, is_siege: bool) -> void:
	source = src
	target = tgt
	damage = dmg
	siege = is_siege
	style = "stone" if siege else "arrow"
	var tier := 0
	if src is Unit:
		tier = src.epoch_tier
	elif src is Building and src.world != null:
		tier = src.world.epoch(src.team)
	if tier >= 4:
		style = "bullet"
		if siege or (src is Unit and (src.cls == "cavalry" or src.cls == "spear")):
			style = "shell"
		if tier >= 7 and (siege or (src is Unit and src.cls == "spear")):
			style = "missile"
	match style:
		"bullet":
			speed = 1100.0
		"shell":
			speed = 560.0
			siege = true
		"missile":
			speed = 420.0
			siege = true
		"stone":
			speed = 260.0
		_:
			speed = 460.0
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
	if style == "bullet":
		draw_line(Vector2(-6, 0), Vector2(2, 0), Color(1.0, 0.95, 0.6, 0.9), 1.6)
		return
	if style == "shell":
		draw_circle(Vector2.ZERO, 2.6, Color(0.2, 0.2, 0.2))
		draw_line(Vector2(-8, 0), Vector2(-2, 0), Color(0.8, 0.8, 0.8, 0.4), 2.0)
		return
	if style == "missile":
		draw_line(Vector2(-6, 0), Vector2(5, 0), Color(0.9, 0.9, 0.88), 2.6)
		draw_colored_polygon(PackedVector2Array([Vector2(-6, 0), Vector2(-12, -2.5), Vector2(-12, 2.5)]), Color(1.0, 0.6, 0.15))
		draw_circle(Vector2(-16, 0), 2.5, Color(0.7, 0.7, 0.7, 0.5))
		return
	if siege:
		draw_circle(Vector2.ZERO, 5.0, Color(0.35, 0.3, 0.25))
	else:
		draw_line(Vector2(-8, 0), Vector2(5, 0), Color(0.95, 0.9, 0.7), 2.0)
		draw_line(Vector2(5, 0), Vector2(2, -2), Color(0.8, 0.8, 0.8), 1.5)
		draw_line(Vector2(5, 0), Vector2(2, 2), Color(0.8, 0.8, 0.8), 1.5)
