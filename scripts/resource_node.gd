class_name ResourceNode
extends Node2D
## Fuente de recursos: árbol (madera), arbusto o granja (comida), piedra u oro.

var world
var res_type := "wood"
var amount := 100.0
var max_amount := 100.0
var radius := 12.0
var is_farm := false
var team := -1
var dead := false
var selected := false
var variant := 0
## Banco de peces (comida en el agua profunda): solo lo pescan los pesqueros.
var is_fish := false
## Identificador de red (ver scripts/net/).
var net_id := 0


func setup(w, type: String, amt: float, farm: bool = false, owner_team: int = -1) -> void:
	world = w
	res_type = type
	amount = amt
	max_amount = amt
	is_farm = farm
	team = owner_team
	variant = randi() % 3
	match type:
		"wood":
			radius = 12.0
		"food":
			radius = 11.0
		_:
			radius = 16.0
	if farm:
		radius = 28.0


func display_name() -> String:
	if is_farm:
		return "Granja"
	if is_fish:
		return "Banco de peces"
	match res_type:
		"wood":
			return "Árbol"
		"food":
			return "Arbusto de bayas"
		"stone":
			return "Cantera de piedra"
		"gold":
			return "Mina de oro"
	return "Recurso"


func set_selected(v: bool) -> void:
	selected = v


## Extrae hasta n unidades. Devuelve lo realmente extraído.
func take(n: float) -> float:
	if dead:
		return 0.0
	var t := minf(n, amount)
	amount -= t
	if amount <= 0.0:
		dead = true
		world.on_resource_depleted(self)
		queue_free()
	return t
