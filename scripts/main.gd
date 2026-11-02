extends Node2D
## Punto de entrada: crea el mundo, la cámara, la IA, los controles y la interfaz.
## Con el argumento "-- --autotest" juega una partida IA contra IA acelerada y sale
## (lo usa la integración continua para comprobar que el juego funciona).

var world: World
var cam: Camera2D
var ai: EnemyAI
var ai_player: EnemyAI
var controller: PlayerController
var hud: Hud
var sfx: Sfx
var autotest := false
var test_time := 0.0
var started := false
var shot_path := ""
var shot_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	autotest = OS.get_cmdline_user_args().has("--autotest")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--screenshot="):
			shot_path = a.substr(13)
	world = World.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	cam = Camera2D.new()
	cam.name = "Camera"
	add_child(cam)
	cam.make_current()
	cam.position = World.MAP_SIZE * 0.5
	controller = PlayerController.new()
	controller.name = "Controller"
	controller.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(controller)
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	sfx.cam = cam
	sfx.world = world
	world.sfx = sfx
	hud = Hud.new()
	hud.name = "Hud"
	hud.sfx = sfx
	add_child(hud)
	controller.setup(world, cam, hud)
	hud.setup(world, controller, cam)
	hud.start_requested.connect(_start_game)
	world.game_finished.connect(_on_game_finished)
	if autotest or shot_path != "":
		_start_game(1)
	else:
		hud.show_menu()


func _start_game(diff: int) -> void:
	if started:
		return
	started = true
	world.start(diff, 12345 if autotest else 0)
	ai = EnemyAI.new()
	ai.name = "EnemyAI"
	ai.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(ai)
	ai.setup(world, GameData.ENEMY, diff)
	var tc = world.get_tc(GameData.PLAYER)
	if tc != null:
		cam.position = tc.position + Vector2(0, -60)
	cam.zoom = Vector2(1.0, 1.0)
	controller.active = true
	hud.on_game_started()
	if autotest or shot_path != "":
		ai_player = EnemyAI.new()
		ai_player.name = "PlayerAI"
		ai_player.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(ai_player)
		ai_player.setup(world, GameData.PLAYER, 1)
		Engine.time_scale = 6.0 if autotest else 3.0
		print("AUTOTEST: partida iniciada")


func _on_game_finished(victory: bool) -> void:
	controller.cancel_place()
	get_tree().paused = true
	sfx.play("victory" if victory else "defeat")
	hud.show_end(victory)
	if autotest:
		_finish_autotest("terminada (%s)" % ("gana jugador" if victory else "gana enemigo"))


func _process(delta: float) -> void:
	if not started:
		return
	if shot_path != "":
		test_time += delta
		if not shot_done and test_time >= 50.0:
			shot_done = true
			_take_screenshots()
		return
	if not autotest:
		return
	test_time += delta
	if int(test_time) % 120 == 0 and int(test_time - delta) % 120 != 0:
		_print_status()
	if test_time >= 1500.0:
		_finish_autotest("tiempo límite")


## Modo captura (CI): guarda imágenes del juego para comprobar cómo se ve.
func _take_screenshots() -> void:
	Engine.time_scale = 1.0
	var tc = world.get_tc(GameData.PLAYER)
	if tc != null:
		cam.position = tc.position + Vector2(120, -20)
	cam.zoom = Vector2(1.7, 1.7)
	for u in world.team_units(GameData.PLAYER):
		if u.is_villager():
			controller.select([u])
			break
	await get_tree().create_timer(1.0, true, false, true).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_path)
	print("CAPTURA guardada: ", shot_path)
	controller.clear_selection()
	cam.zoom = Vector2(0.5, 0.5)
	if tc != null:
		cam.position = tc.position + Vector2(500, -350)
	await get_tree().create_timer(0.5, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var p2 := shot_path.replace(".png", "_mapa.png")
	get_viewport().get_texture().get_image().save_png(p2)
	print("CAPTURA guardada: ", p2)
	hud._set_paused(true)
	await get_tree().create_timer(0.3, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var p3 := shot_path.replace(".png", "_pausa.png")
	get_viewport().get_texture().get_image().save_png(p3)
	print("CAPTURA guardada: ", p3)
	get_tree().quit(0)


func _print_status() -> void:
	for t in 2:
		print("AUTOTEST t=%ds equipo=%d epoca=%d pob=%d/%d edificios=%d comida=%d madera=%d oro=%d piedra=%d" % [
			int(test_time), t, world.epoch(t), world.pop(t), world.pop_cap(t), world.team_buildings(t).size(),
			int(world.res(t, "food")), int(world.res(t, "wood")), int(world.res(t, "gold")), int(world.res(t, "stone"))])


func _finish_autotest(reason: String) -> void:
	_print_status()
	var max_epoch := maxi(world.epoch(0), world.epoch(1))
	print("AUTOTEST OK: %s, tiempo de juego %ds, época máxima %d" % [reason, int(test_time), max_epoch])
	Engine.time_scale = 1.0
	get_tree().quit(0)
