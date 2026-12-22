class_name Entity
extends Node2D
## Base común de unidades y edificios: equipo, vida y daño (la presentación vive en scripts/view/).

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
## Retirada del mapa sin morir (el carguero que llega a puerto): la vista la quita sin animación de muerte.
var withdrawn := false
var hit_flash := 0.0
## Identificador de red (lo asigna el World del anfitrión; 0 = sin asignar). Ver scripts/net/.
var net_id := 0
## Equipo del último atacante que le hizo daño (-1 = desconocido, -2 = no se atribuye a nadie: retirada al ser eliminado).
var killer_team := -1


static func alive(e) -> bool:
	return e != null and is_instance_valid(e) and not e.dead


func set_selected(v: bool) -> void:
	selected = v


func display_name() -> String:
	return String(def.get("name", kind))


func take_damage(amount: float, attacker) -> void:
	if dead or bool(def.get("invulnerable", false)):
		return
	hp -= maxf(1.0, amount - armor)
	hit_flash = 0.12
	if is_instance_valid(attacker) and attacker is Entity:
		killer_team = attacker.team
	if world.is_human(team) and Entity.alive(attacker):
		world.notify_once("attacked", "¡Te están atacando!", 15.0, position, team)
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
