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
	queue_redraw()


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
	elif is_farm or res_type != "wood":
		queue_redraw()
	return t


func _draw() -> void:
	if selected:
		draw_arc(Vector2.ZERO, radius + 5.0, 0.0, TAU, 32, Color(1, 1, 0.4), 2.0)
	if is_farm:
		_draw_farm()
		return
	match res_type:
		"wood":
			_draw_tree()
		"food":
			_draw_bush()
		"stone":
			_draw_rock(Color(0.55, 0.55, 0.58), Color(0.75, 0.75, 0.78))
		"gold":
			_draw_rock(Color(0.6, 0.5, 0.25), Color(1.0, 0.85, 0.25))


func _draw_tree() -> void:
	draw_circle(Vector2(2, 6), 11.0, Color(0, 0, 0, 0.22))
	draw_rect(Rect2(-2.5, -2, 5, 10), Color(0.4, 0.26, 0.12))
	var greens := [Color(0.13, 0.42, 0.15), Color(0.16, 0.5, 0.2), Color(0.1, 0.36, 0.14)]
	var g: Color = greens[variant]
	if variant == 2:
		# Conífera
		draw_colored_polygon(PackedVector2Array([Vector2(0, -26), Vector2(11, 0), Vector2(-11, 0)]), g)
		draw_colored_polygon(PackedVector2Array([Vector2(0, -32), Vector2(8, -14), Vector2(-8, -14)]), g.lightened(0.1))
	else:
		draw_circle(Vector2(0, -10), 11.0, g)
		draw_circle(Vector2(-5, -14), 7.0, g.lightened(0.12))
		draw_circle(Vector2(5, -7), 6.0, g.darkened(0.1))


func _draw_bush() -> void:
	draw_circle(Vector2(1, 4), 11.0, Color(0, 0, 0, 0.2))
	draw_circle(Vector2.ZERO, 11.0, Color(0.2, 0.45, 0.18))
	draw_circle(Vector2(-4, -3), 7.0, Color(0.25, 0.55, 0.22))
	var dots := int(ceil(6.0 * amount / max_amount))
	for i in dots:
		var a := float(i) * 1.1 + float(variant)
		draw_circle(Vector2(cos(a), sin(a)) * 6.0, 2.4, Color(0.85, 0.12, 0.2))


func _draw_rock(base: Color, shine: Color) -> void:
	var s := 0.6 + 0.4 * amount / max_amount
	draw_circle(Vector2(2, 6), 15.0 * s, Color(0, 0, 0, 0.22))
	var pts := PackedVector2Array([
		Vector2(-15, 6), Vector2(-11, -8), Vector2(-2, -14), Vector2(10, -10), Vector2(15, 2), Vector2(6, 9),
	])
	for i in pts.size():
		pts[i] = pts[i] * s
	draw_colored_polygon(pts, base)
	draw_colored_polygon(PackedVector2Array([Vector2(-7, -5) * s, Vector2(-1, -10) * s, Vector2(4, -4) * s]), shine)
	draw_circle(Vector2(6, -2) * s, 2.5 * s, shine)


func _draw_farm() -> void:
	var r := Rect2(-26, -20, 52, 40)
	draw_rect(r, Color(0.45, 0.32, 0.17))
	var growth := clampf(amount / max_amount, 0.0, 1.0)
	var crop := Color(0.55, 0.7, 0.2).lerp(Color(0.85, 0.75, 0.25), 1.0 - growth)
	for i in 5:
		var y := -16.0 + float(i) * 8.0
		draw_line(Vector2(-23, y), Vector2(23, y), crop, 3.0 * (0.4 + growth * 0.6))
	if team >= 0:
		var c: Color = GameData.TEAM_COLORS[team]
		draw_rect(r, c.darkened(0.2), false, 2.0)
	else:
		draw_rect(r, Color(0.3, 0.2, 0.1), false, 2.0)
