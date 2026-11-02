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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	autotest = OS.get_cmdline_user_args().has("--autotest")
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
	if autotest:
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
	if autotest:
		ai_player = EnemyAI.new()
		ai_player.name = "PlayerAI"
		ai_player.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(ai_player)
		ai_player.setup(world, GameData.PLAYER, 1)
		Engine.time_scale = 6.0
		print("AUTOTEST: partida iniciada")


func _on_game_finished(victory: bool) -> void:
	controller.cancel_place()
	get_tree().paused = true
	sfx.play("victory" if victory else "defeat")
	hud.show_end(victory)
	if autotest:
		_finish_autotest("terminada (%s)" % ("gana jugador" if victory else "gana enemigo"))


func _process(delta: float) -> void:
	if not autotest or not started:
		return
	test_time += delta
	if int(test_time) % 120 == 0 and int(test_time - delta) % 120 != 0:
		_print_status()
	if test_time >= 1500.0:
		_finish_autotest("tiempo límite")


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
