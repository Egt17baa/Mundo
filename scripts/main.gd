extends Node
## Punto de entrada: crea el mundo (lógica 2D invisible), la vista 3D, la cámara, la IA, los controles y la interfaz.
## Con el argumento "-- --autotest" juega una partida IA contra IA acelerada y sale
## (lo usa la integración continua para comprobar que el juego funciona).

var world: World
var view: View3D
var cam: RtsCamera
var overlay: Overlay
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
	world.visible = false   # la simulación vive en 2D pero solo se dibuja en 3D
	add_child(world)
	view = View3D.new()
	view.name = "View3D"
	add_child(view)
	view.setup(world)
	cam = view.cam
	cam.focus = World.MAP_SIZE * 0.5
	cam.snap()
	controller = PlayerController.new()
	controller.name = "Controller"
	controller.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(controller)
	overlay = Overlay.new()
	overlay.name = "Overlay"
	add_child(overlay)
	overlay.setup(world, cam, controller)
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
	controller.setup(world, cam, hud, view)
	hud.setup(world, controller, cam)
	hud.start_requested.connect(_start_game)
	world.game_finished.connect(_on_game_finished)
	world.epoch_changed.connect(_on_epoch_changed)
	if autotest or shot_path != "":
		_start_game(1)
	else:
		hud.show_menu()


func _start_game(diff: int) -> void:
	if started:
		return
	started = true
	var era: int = hud.selected_era
	if shot_path != "":
		era = 6
	world.start(diff, 12345 if autotest else 0, era, hud.lock_era)
	sfx.set_music_era(era)
	ai = EnemyAI.new()
	ai.name = "EnemyAI"
	ai.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(ai)
	ai.setup(world, GameData.ENEMY, diff)
	view.on_game_started()
	var tc = world.get_tc(GameData.PLAYER)
	if tc != null:
		cam.focus = tc.position + Vector2(0, -60)
	cam.zoom = 1.0
	cam.yaw = 0.0
	cam.snap()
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


func _on_epoch_changed(t: int, e: int) -> void:
	if t == GameData.PLAYER:
		sfx.set_music_era(e)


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
## Coloca un templo y unidades de todas las épocas junto al centro urbano para verlas.
func _take_screenshots() -> void:
	Engine.time_scale = 1.0
	if ai_player != null:
		ai_player.queue_free()
		ai_player = null
	ai.set_process(false)
	var tc = world.get_tc(GameData.PLAYER)
	var base: Vector2 = tc.position if tc != null else World.MAP_SIZE * 0.5
	var show_at := base + Vector2(170, -210)
	world.spawn_building(GameData.PLAYER, "templo", show_at + Vector2(-60, -10), true)
	world.spawn_building(GameData.PLAYER, "fabrica", show_at + Vector2(-60, 120), true)
	var kinds := ["rodelero", "piquero", "arcabucero", "coracero", "canon", "predicador",
		"granadero", "fusilero", "husar", "artilleria", "misionero", "aldeano",
		"soldado", "ametrallador", "antitanque", "tanque", "obus", "capellan",
		"comando", "bazuca", "tanque_moderno", "lanzamisiles", "guia", "monje"]
	var shown: Array = []
	for i in kinds.size():
		var u = world.spawn_unit(GameData.PLAYER, kinds[i], show_at + Vector2(30 + (i % 6) * 40, 20 + (i / 6) * 46))
		u.scan_timer = 999.0
		shown.append(u)
	var enemy = world.spawn_unit(GameData.ENEMY, "garrotero", show_at + Vector2(300, 70))
	shown[22].order_attack(enemy)
	shown[1].hp = 40.0
	cam.focus = show_at + Vector2(120, 80)
	cam.zoom = 2.1
	cam.snap()
	controller.select([shown[15]])
	await get_tree().create_timer(2.5, true, false, true).timeout
	for idx in [2, 7, 12, 13, 15, 20, 21]:
		shown[idx].attack_anim = 0.3
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_path)
	print("CAPTURA guardada: ", shot_path)
	controller.clear_selection()
	cam.zoom = 0.5
	if tc != null:
		cam.focus = tc.position + Vector2(500, -350)
	cam.snap()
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
	_quit()


## Cierra el juego liberando antes la vista 3D y sus cachés estáticas (evita errores al apagar el renderizador).
func _quit() -> void:
	controller.active = false
	overlay.cam = null
	sfx.cam = null
	hud.cam = null
	view.free()
	View3D.release_caches()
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
	_quit()
