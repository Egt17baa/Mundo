class_name Projectile
extends Node2D
## Flecha, piedra de honda o proyectil de catapulta que persigue a su objetivo.

var world
var target
var source
var damage := 0.0
var speed := 460.0
var siege := false
## Bombas de aviación: equipo que la soltó (la onda no daña a los suyos).
var splash_team := -1
var splash_damage := 0.0
const BOMB_FALL := 0.8
## Avance de la caída de la bomba (0 a 1) y último punto conocido del objetivo.
var fall := 0.0
var aim := Vector2.INF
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
	if k in ["bombardero", "espectro"]:
		style = "missile"
		look = "bomb"
		splash_team = src.team
		splash_damage = src.atk * 0.5
	elif k == "helicoptero":
		style = "missile"
		look = "guided"
	elif k == "caza":
		style = "bullet"
	elif k == "nodriza":
		style = "shell"
		look = "plasma"
	elif k in ["riel", "leviatan"]:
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


## Bomba: cae siempre en BOMB_FALL segundos y estalla aunque su objetivo haya muerto entretanto.
func _drop(delta: float) -> void:
	var alive: bool = Entity.alive(target)
	if alive:
		aim = target.position
	elif aim.x == INF:
		queue_free()
		return
	var left := 1.0 - fall
	fall = minf(1.0, fall + delta / BOMB_FALL)
	var to := aim - position
	position += to * clampf(delta / BOMB_FALL / maxf(left, 0.001), 0.0, 1.0)
	if to.length_squared() > 1.0:
		rotation = to.angle()
	if fall < 1.0:
		return
	if world != null and not world.replica:
		var src = source if Entity.alive(source) else null
		world.sound_at("boom", aim)
		# La onda hace la mitad del daño base: no depende de la bonificación del objetivo principal.
		world.bomb_splash(aim, splash_damage, splash_team, src, target if alive else null)
		if alive:
			target.take_damage(damage, src)
	queue_free()


func _process(delta: float) -> void:
	if look == "bomb":
		_drop(delta)
		return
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
