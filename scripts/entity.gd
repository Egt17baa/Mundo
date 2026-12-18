class_name Entity
extends Node2D
## Base común de unidades y edificios: equipo, vida, daño y dibujo de la barra de vida.

var world
var team := 0
var kind := ""
var def: Dictionary = {}
var hp := 1.0
var max_hp := 1.0
var radius := 10.0
var armor := 0.0
var cls := ""
var selected := false
var dead := false
var hit_flash := 0.0


static func alive(e) -> bool:
	return e != null and is_instance_valid(e) and not e.dead


func set_selected(v: bool) -> void:
	selected = v
	queue_redraw()


func display_name() -> String:
	return String(def.get("name", kind))


func take_damage(amount: float, attacker) -> void:
	if dead:
		return
	hp -= maxf(1.0, amount - armor)
	hit_flash = 0.12
	queue_redraw()
	if team == GameData.PLAYER and Entity.alive(attacker):
		world.notify_once("attacked", "¡Te están atacando!", 15.0, position)
	_on_damaged(attacker)
	if hp <= 0.0:
		die()


func _on_damaged(_attacker) -> void:
	pass


func die() -> void:
	if dead:
		return
	dead = true
	world.on_entity_died(self)
	queue_free()


func _draw_selection_ring() -> void:
	if selected:
		draw_arc(Vector2.ZERO, radius + 5.0, 0.0, TAU, 40, Color(0.35, 1.0, 0.35), 2.0)


func _draw_health(offset_y: float, width: float) -> void:
	if not selected and hp >= max_hp:
		return
	var p := Vector2(-width * 0.5, offset_y)
	draw_rect(Rect2(p - Vector2(1, 1), Vector2(width + 2, 6)), Color(0, 0, 0, 0.75))
	var col := Color(0.25, 0.9, 0.25) if team == GameData.PLAYER else Color(0.95, 0.3, 0.2)
	draw_rect(Rect2(p, Vector2(width * clampf(hp / max_hp, 0.0, 1.0), 4)), col)
