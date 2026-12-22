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
## Aspecto de las épocas Digital e IA ("" = el de `style`): laser, plasma, rail o guided. No viaja por la red:
## el invitado lo deduce en `setup` igual que el anfitrión.
var look := ""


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
	if tier >= 8:
		_future_look(src, tier)
	apply_style(style)
	var start: Vector2 = src.position
	position = start + Vector2(0, -12)


func _future_look(src, tier: int) -> void:
	var k: String = src.kind if src is Unit else ""
	if k in ["riel", "leviatan"]:
		style = "shell"
		look = "rail"
	elif k in ["lanzacohetes", "portadrones", "dron"]:
		style = "missile"
		look = "guided"
	elif k in ["blindado_digital", "coloso"]:
		style = "shell"
		look = "plasma"
	elif k == "enjambre":
		style = "bullet"
		siege = false
		look = "laser"
	elif style == "bullet" and tier >= 8:
		look = "laser"


## Velocidad y bandera de asedio según el estilo (también lo usa el invitado al recrear el proyectil).
func apply_style(st: String) -> void:
	style = st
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
	if look == "rail":
		speed = 2000.0


func _process(delta: float) -> void:
	life -= delta
	if not Entity.alive(target) or life <= 0.0:
		queue_free()
		return
	var replica: bool = world != null and world.replica
	var tpos: Vector2 = target.position
	var to := tpos + Vector2(0, -6) - position
	var d := to.length()
	var step := speed * delta
	if d <= step + 4.0:
		if replica:
			queue_free()   # el invitado solo dibuja: el daño lo aplica el anfitrión
			return
		var src = source if Entity.alive(source) else null
		if siege and world != null:
			world.sound_at("boom", tpos)
		target.take_damage(damage, src)
		queue_free()
		return
	position += to / d * step
	rotation = to.angle()
