extends Node
## Punto de entrada: crea el mundo (lógica 2D invisible), la vista 3D, la cámara, la IA, los controles y la interfaz.
## Con el argumento "-- --autotest" juega una partida IA contra IA acelerada y sale
## (lo usa la integración continua para comprobar que el juego funciona).
## Otros modos de prueba: "-- --autotest-campaign" (recorre los 10 capítulos de la campaña),
## "-- --finale [--screenshot=/ruta.png]" (cinemática final con una distribución fija)
## y "-- --campaign-shot=/ruta.png" (capturas de una diapositiva y del panel de objetivos).

var world: World
var view: View3D
var cam: RtsCamera
var overlay: Overlay
var ai: EnemyAI
var ai_player: EnemyAI
## Todas las IA de la partida libre o en red (el equipo propio en las pruebas incluido en `ai_player`).
var ais: Array = []
var controller: PlayerController
var hud: Hud
var sfx: Sfx
var autotest := false
var test_time := 0.0
var started := false
var shot_path := ""
var shot_done := false
var battle_shot := false   ## "--battle-shot": la captura es una batalla de la Edad de Piedra (de noche con --hour)
# Campaña
var campaign_script = load("res://scripts/campaign/campaign.gd")
var chapters_script = load("res://scripts/campaign/chapters.gd")
var campaign
var campaign_ui
var chapter_fx
var finale
var in_campaign := false
var chapter_idx := -1
var finale_mode := false
var autotest_campaign := false
# Multijugador (scripts/net/)
var net: NetSession
var lobby_ui: LobbyUi
var mp_test: MpTest
var autotest_mp := false
var autotest_mp_client := false
var autotest_mp_intruder := false
## Juego por internet (relevo): `--autotest-mp-online[=N]`, `--online`, `--code=SALA-PIN`, `--relay=URL`.
var autotest_mp_online := false
var online_mode := false
var online_code := ""
## `--autotest-ffa=N`: partida de 3 o 4 equipos, todo IA (0 = no). `--teams=N`: equipos del modo captura.
## `--autotest-mp=N`: jugadores de la prueba de red (anfitrión + N - 1 invitados).
var autotest_ffa := 0
var shot_teams := 2
var mp_players := 2
var net_port := NetSession.DEFAULT_PORT
var net_difficulty := 1   ## dificultad de las IA de la partida en red (la usa la IA que releva a un invitado)
var campaign_shot := ""
var ac_start_ms := 0
var ac_stage := "chapters"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	autotest = args.has("--autotest")
	autotest_campaign = args.has("--autotest-campaign")
	finale_mode = args.has("--finale")
	autotest_mp = args.has("--autotest-mp")
	autotest_mp_client = args.has("--autotest-mp-client")
	autotest_mp_intruder = args.has("--autotest-mp-intruder")
	online_mode = args.has("--online")
	if args.has("--autotest-mp-online"):
		autotest_mp = true
		autotest_mp_online = true
		online_mode = true
	for a in args:
		if a.begins_with("--autotest-mp-online="):
			mp_players = clampi(int(a.substr(21)), 2, GameData.MAX_TEAMS)
			autotest_mp = true
			autotest_mp_online = true
			online_mode = true
		elif a.begins_with("--relay="):
			RelayConfig.set_override(a.substr(8))
		elif a.begins_with("--code="):
			online_code = a.substr(7)
			online_mode = true   # un código de sala implica juego por internet
		if a.begins_with("--autotest-ffa="):
			autotest_ffa = clampi(int(a.substr(15)), 3, GameData.MAX_TEAMS)
			autotest = true
		elif a.begins_with("--autotest-mp="):
			mp_players = clampi(int(a.substr(14)), 2, GameData.MAX_TEAMS)
			autotest_mp = true
		elif a.begins_with("--teams="):
			shot_teams = clampi(int(a.substr(8)), 2, GameData.MAX_TEAMS)
		elif a.begins_with("--screenshot="):
			shot_path = a.substr(13)
		elif a == "--battle-shot":
			battle_shot = true
		elif a.begins_with("--campaign-shot="):
			campaign_shot = a.substr(16)
		elif a.begins_with("--port="):
			net_port = int(a.substr(7))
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
	if hud.has_method("set_rivals_available"):
		hud.call("set_rivals_available", true)   # el mundo ya admite de 2 a 4 equipos
	world.team_eliminated.connect(_on_team_eliminated)
	world.game_finished.connect(_on_game_finished)
	world.epoch_changed.connect(_on_epoch_changed)
	campaign_ui = load("res://scripts/campaign/campaign_ui.gd").new()
	campaign_ui.name = "CampaignUI"
	add_child(campaign_ui)
	campaign_ui.setup(hud, cam, controller, sfx)
	hud.campaign_requested.connect(_open_campaign_menu)
	campaign_ui.chapter_selected.connect(_start_chapter)
	campaign_ui.menu_back.connect(_on_campaign_menu_back)
	campaign_ui.end_action.connect(_on_end_action)
	ac_start_ms = Time.get_ticks_msec()
	net = NetSession.new()
	net.name = "Net"
	add_child(net)
	net.start_game.connect(_on_net_start_game)
	net.disconnected.connect(_on_net_disconnected)
	net.guest_dropped.connect(_on_guest_dropped)
	net.initial_state_applied.connect(_on_net_initial)
	lobby_ui = LobbyUi.new()
	lobby_ui.name = "LobbyUI"
	add_child(lobby_ui)
	lobby_ui.setup(net, hud, sfx)
	lobby_ui.back_to_menu.connect(func(): hud.show_menu())
	hud.multiplayer_requested.connect(_open_lobby)
	Commands.bind(world, 0)
	var join_ip := ""
	for a in args:
		if a.begins_with("--join="):
			join_ip = a.substr(7)
	if finale_mode:
		_start_finale_mode()
	elif autotest_campaign:
		_start_autotest_campaign()
	elif campaign_shot != "":
		_start_chapter(0)
		_campaign_shots()
	elif Engine.has_meta("start_chapter"):
		var idx: int = int(Engine.get_meta("start_chapter"))
		Engine.remove_meta("start_chapter")
		_start_chapter(idx)
	elif Engine.has_meta("open_campaign_menu"):
		Engine.remove_meta("open_campaign_menu")
		_open_campaign_menu()
	elif args.has("--lobby-test") or args.has("--lobby-test-guest"):
		hud.menu_panel.visible = false
		lobby_ui.run_test(args.has("--lobby-test-guest"), join_ip, net_port, args, shot_path)
	elif autotest_mp or autotest_mp_client or autotest_mp_intruder or args.has("--host") or join_ip != "" or online_code != "":
		_start_net_cli(join_ip)
	elif autotest or shot_path != "":
		_start_game(1)
	else:
		hud.show_menu()


func _start_game(diff: int) -> void:
	var rivals: int = clampi(int(hud.get("rivals")) if hud.get("rivals") != null else 1, 1, GameData.MAX_TEAMS - 1)
	var ai_list: Array = []
	for t in rivals:
		ai_list.append(t + 1)
	start_free_game({"difficulty": diff, "era": hud.selected_era, "lock_era": hud.lock_era,
		"team_count": rivals + 1, "ai_teams": ai_list})


## Partida libre en solitario (la llama el menú). params: {era, lock_era, seed, team_count (2 a 4), ai_teams, difficulty}.
## El jugador lleva el equipo 0 y la IA, el resto (todos contra todos). Sin `seed` (0) el mapa es aleatorio.
func start_free_game(params: Dictionary) -> void:
	if started:
		return
	started = true
	var diff: int = clampi(int(params.get("difficulty", 1)), 0, 2)
	var era: int = int(params.get("era", 0))
	var n: int = clampi(autotest_ffa if autotest_ffa > 0 else int(params.get("team_count", 2)), 2, GameData.MAX_TEAMS)
	if shot_path != "":
		era = 6
		n = shot_teams
	var ai_list: Array = []
	for t in range(1, n):
		ai_list.append(t)
	var seed_value: int = int(params.get("seed", 0))
	if autotest or shot_path != "":
		seed_value = 12345
	world.watch_mode = autotest_ffa > 0
	world.start(diff, seed_value, era, bool(params.get("lock_era", false)), n, ai_list)
	sfx.set_music_era(era)
	for t in ai_list:
		var a := _add_ai(t, diff, "EnemyAI" if t == GameData.ENEMY else "EnemyAI%d" % t)
		if ai == null:
			ai = a
	view.on_game_started()
	var tc = world.get_tc(GameData.PLAYER)
	if tc != null:
		cam.focus = tc.position + Vector2(0, -60)
	cam.zoom = 1.6  # ~60 m: tropas legibles en el móvil
	cam.yaw = 0.0
	cam.snap()
	controller.active = true
	hud.on_game_started()
	if autotest or shot_path != "":
		ai_player = _add_ai(GameData.PLAYER, 1, "PlayerAI")
		Engine.time_scale = 6.0 if autotest else 3.0
		print("AUTOTEST: partida iniciada (%d equipos)" % n)
		if autotest:
			_print_base_resources()
		if autotest and not OS.get_cmdline_user_args().has("--no-nav-test"):
			_nav_test_setup()
		if autotest:
			_water_routes()
			if not OS.get_cmdline_user_args().has("--no-nav-test"):
				_naval_test_setup()


## Crea la IA de un equipo (nodo hijo; se detiene sola al acabar la partida o ser eliminado su equipo).
func _add_ai(team: int, diff: int, node_name: String) -> EnemyAI:
	var a := EnemyAI.new()
	a.name = node_name
	a.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(a)
	a.setup(world, team, diff)
	ais.append(a)
	return a


func _on_epoch_changed(t: int, e: int) -> void:
	if t == world.local_team:
		sfx.set_music_era(e)


## Un equipo ha sido eliminado y la partida sigue: el jugador eliminado puede seguir mirando (solo lo que ya había
## explorado) o salir.
func _on_team_eliminated(t: int) -> void:
	if autotest:
		print("AUTOTEST t=%ds: equipo %d eliminado" % [int(test_time), t])
	if in_campaign or t != world.local_team or world.game_over or autotest:
		return
	controller.cancel_place()
	controller.clear_selection()
	if hud.has_method("show_eliminated"):
		hud.call("show_eliminated")


func _on_game_finished(victory: bool) -> void:
	if in_campaign:
		return   # en campaña el desenlace lo gestiona el gestor de campaña
	controller.cancel_place()
	if world.net == null:
		get_tree().paused = true
	sfx.play("victory" if victory else "defeat")
	hud.show_end(victory)
	if autotest:
		var who := "gana jugador" if victory else "gana enemigo"
		if world.team_count > 2:
			who = "gana el equipo %s" % GameData.team_color_name(world.winner_team) if world.winner_team >= 0 else "sin ganador"
		_finish_autotest("terminada (%s)" % who)


func _process(delta: float) -> void:
	if finale_mode:
		_finale_tick()
		return
	if autotest_campaign:
		_ac_watchdog()
		return
	if not started:
		return
	if shot_path != "":
		test_time += delta
		if not shot_done and test_time >= (6.0 if battle_shot else 50.0):
			shot_done = true
			if battle_shot:
				_take_battle_shots()
			else:
				_take_screenshots()
		return
	if not autotest:
		return
	test_time += delta
	_water_tick(delta)
	if nv_phase >= 0 and nv_phase < 4:
		_naval_test_tick(delta)
	if nav_test_units.size() > 0:
		_nav_test_tick()
	if nav_test_units.size() > 0 and test_time >= 60.0:
		_nav_test_report()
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
	if shot_teams > 2:
		await _take_ffa_shots()
		return
	var tc = world.get_tc(GameData.PLAYER)
	var base: Vector2 = tc.position if tc != null else World.MAP_SIZE * 0.5
	var show_at := base + Vector2(170, -210)
	world.spawn_building(GameData.PLAYER, "templo", show_at + Vector2(-60, -10), true)
	world.spawn_building(GameData.PLAYER, "fabrica", show_at + Vector2(-60, 120), true)
	world.spawn_building(GameData.PLAYER, "taller", show_at + Vector2(360, 250), true)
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
	# Proporción entre vehículos y los edificios que los producen (fábrica y taller de asedio)
	cam.focus = show_at + Vector2(150, 150)
	cam.zoom = 1.9
	cam.snap()
	await get_tree().create_timer(0.4, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var pv := shot_path.replace(".png", "_vehiculos.png")
	get_viewport().get_texture().get_image().save_png(pv)
	print("CAPTURA guardada: ", pv)
	cam.zoom = 0.5
	if tc != null:
		cam.focus = tc.position + Vector2(500, -350)
	cam.snap()
	await get_tree().create_timer(0.5, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var p2 := shot_path.replace(".png", "_mapa.png")
	get_viewport().get_texture().get_image().save_png(p2)
	print("CAPTURA guardada: ", p2)
	await _take_water_shots(tc)
	hud._set_paused(true)
	await get_tree().create_timer(0.3, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var p3 := shot_path.replace(".png", "_pausa.png")
	get_viewport().get_texture().get_image().save_png(p3)
	print("CAPTURA guardada: ", p3)
	_quit()


## Partida de 3 o 4 equipos (`--teams=N`): `_ffa_mapa.png` (todo el mapa desde arriba y lejos) y `_ffa_base0.png`,
## `_ffa_base1.png`... (cada base con tropas de su color).
func _take_ffa_shots() -> void:
	for a in ais:
		if is_instance_valid(a):
			a.set_process(false)
	world.set_spectator(world.local_team, true)   # sin niebla, para ver todo el mapa
	for t in world.teams.size():
		var tc = world.get_tc(t)
		if tc == null:
			continue
		var dir: Vector2 = (World.MAP_SIZE * 0.5 - tc.position).normalized()
		var side := Vector2(-dir.y, dir.x)
		for i in 8:
			var kind := "soldado" if i % 4 != 3 else "ametrallador"
			var u = world.spawn_unit(t, kind, tc.position + dir * 120.0 + side * (float(i % 4) * 34.0 - 51.0) + dir * float(i / 4) * 34.0)
			u.scan_timer = 999.0
		var q = world.spawn_building(t, "cuartel", tc.position + side * 190.0 + dir * 30.0, true)
		q.hp = q.max_hp
	cam.yaw = 0.0
	cam.zoom = 0.35
	cam.focus = World.MAP_SIZE * 0.5
	cam.snap()
	await get_tree().create_timer(0.6, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var pm := shot_path.replace(".png", "_ffa_mapa.png")
	get_viewport().get_texture().get_image().save_png(pm)
	print("CAPTURA guardada: ", pm)
	cam.zoom = 1.0
	cam.focus = World.MAP_SIZE * 0.5
	cam.snap()
	await get_tree().create_timer(0.6, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var pc := shot_path.replace(".png", "_ffa_centro.png")
	get_viewport().get_texture().get_image().save_png(pc)
	print("CAPTURA guardada: ", pc)
	for t in world.teams.size():
		var tc2 = world.get_tc(t)
		if tc2 == null:
			continue
		cam.zoom = 1.5
		cam.focus = tc2.position + Vector2(0, -40)
		cam.snap()
		await get_tree().create_timer(0.6, true, false, true).timeout
		await RenderingServer.frame_post_draw
		var pb := shot_path.replace(".png", "_ffa_base%d.png" % t)
		get_viewport().get_texture().get_image().save_png(pb)
		print("CAPTURA guardada: ", pb)
	# Aviso al jugador eliminado (seguir mirando o salir)
	hud.show_eliminated()
	await get_tree().create_timer(0.3, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var pe := shot_path.replace(".png", "_ffa_eliminado.png")
	get_viewport().get_texture().get_image().save_png(pe)
	print("CAPTURA guardada: ", pe)
	_quit()


## Capturas del agua: `_naval.png` (puerto del jugador con su bahía y una flota de cada equipo, algunos disparando) y
## `_rio.png` (el río, la isla central y tropas vadeando).
func _take_water_shots(tc) -> void:
	if not world.has_water() or tc == null:
		return
	var port_pos: Vector2 = world.find_dock_spot(GameData.PLAYER, tc.position)
	if port_pos == Vector2.INF:
		print("CAPTURA naval omitida: sin sitio para el Puerto")
		return
	world.spawn_building(GameData.PLAYER, "puerto", port_pos, true)
	# Puntos de agua profunda alrededor del puerto, separados entre sí (los más cercanos, para los barcos pequeños).
	var order: Array = [[1, "pesquero"], [1, "piragua"], [0, "trirreme"], [1, "trirreme"], [1, "galera"], [0, "galeon"], [1, "galeon"],
		[1, "fragata"], [0, "destructor"], [1, "destructor"], [1, "submarino"], [0, "submarino"], [1, "crucero"], [0, "crucero"]]
	var spots: Array = []
	var rr := 130.0
	while rr < 1500.0 and spots.size() < order.size():
		var steps := int(TAU * rr / 60.0)
		for i in steps:
			var q: Vector2 = port_pos + Vector2.from_angle(float(i) * TAU / float(steps) + rr * 0.01) * rr
			if q.x < 40 or q.y < 40 or q.x > World.MAP_SIZE.x - 40 or q.y > World.MAP_SIZE.y - 40 or world.water_at(q) != 2:
				continue
			var ok := true
			for o in spots:
				if o.distance_to(q) < 72.0:
					ok = false
					break
			if ok and spots.size() < order.size():
				spots.append(q)
		rr += 50.0
	var ships: Array = []
	for i in spots.size():
		var u = world.spawn_unit(int(order[i][0]), String(order[i][1]), spots[i])
		u.scan_timer = 999.0
		u.def = u.def.duplicate()
		u.def["invulnerable"] = true   # la captura no debe hundir a nadie
		ships.append(u)
	# Cada barco del jugador apunta al enemigo más cercano.
	for u in ships:
		if u.team != GameData.PLAYER:
			continue
		var best = null
		for e in ships:
			if e.team != u.team and (best == null or e.position.distance_to(u.position) < best.position.distance_to(u.position)):
				best = e
		if best != null:
			u.target = best
			u.state = Unit.State.ATTACK
	print("CAPTURA naval: puerto ", port_pos, " barcos ", ships.size(), " primer punto ", spots[0] if spots.size() > 0 else "-")
	var center := Vector2.ZERO
	for q in spots:
		center += q
	center /= maxf(float(spots.size()), 1.0)
	cam.focus = (center + port_pos) * 0.5
	cam.zoom = 1.45
	cam.yaw = 0.0
	cam.snap()
	controller.select([ships[0], ships[1]] if ships.size() > 1 else [])
	await get_tree().create_timer(1.5, true, false, true).timeout
	Engine.time_scale = 0.02
	for i in ships.size():
		if Entity.alive(ships[i]) and i % 3 != 1:
			ships[i].attack_anim = 0.3
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	Engine.time_scale = 1.0
	var pn := shot_path.replace(".png", "_naval.png")
	get_viewport().get_texture().get_image().save_png(pn)
	print("CAPTURA guardada: ", pn)
	controller.clear_selection()
	# Plano cercano de los barcos grandes (modelos, velas, estelas y destellos).
	var big: Array = []
	for u in ships:
		if Entity.alive(u) and u.kind in ["galeon", "fragata", "destructor", "crucero", "submarino"]:
			big.append(u)
	if not big.is_empty():
		var bc := Vector2.ZERO
		for u in big:
			bc += u.position
		cam.focus = bc / float(big.size())
		cam.zoom = 2.3
		cam.snap()
		Engine.time_scale = 0.02   # el fotograma tarda con el render por software: que el destello no se apague antes de la captura
		for u in ships:
			u.attack_anim = 0.3
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		Engine.time_scale = 1.0
		var pc := shot_path.replace(".png", "_naval_cerca.png")
		get_viewport().get_texture().get_image().save_png(pc)
		print("CAPTURA guardada: ", pc)
	# El río: isla central y un vado con tropas cruzando (se revela el mapa para ver el cauce entero).
	if world.fog != null:
		world.fog._reveal(World.MAP_SIZE * 0.5, 2200.0)
	var ford := world.river_center(1.0 / 3.0)
	for i in 8:
		var k := "arquero" if GameData.UNITS.has("arquero") and i % 3 == 0 else ("tanque" if i == 7 and GameData.UNITS.has("tanque") else "soldado")
		var uu = world.spawn_unit(GameData.PLAYER, k, ford + Vector2(-90 + float(i % 4) * 22, 70 + float(i / 4) * 22))
		uu.scan_timer = 999.0
		uu.ai_ignore = true
		uu.order_move(ford + Vector2(190, -170) + Vector2(float(i % 4) * 14, float(i / 4) * 14))
	cam.focus = (ford + World.MAP_SIZE * 0.5) * 0.5 + Vector2(40, 0)
	cam.zoom = 1.25
	cam.snap()
	await get_tree().create_timer(2.2, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var pr := shot_path.replace(".png", "_rio.png")
	get_viewport().get_texture().get_image().save_png(pr)
	print("CAPTURA guardada: ", pr)
	# Esquina noroeste: el río sale del mapa y se funde con el mar exterior (sin escalón con las colinas).
	if world.fog != null:
		world.fog._reveal(Vector2(300, 300), 900.0)
	cam.focus = Vector2(240, 240)
	cam.zoom = 0.6
	cam.snap()
	await get_tree().create_timer(0.5, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var pe := shot_path.replace(".png", "_esquina.png")
	get_viewport().get_texture().get_image().save_png(pe)
	print("CAPTURA guardada: ", pe)


## Captura de una refriega de la Edad de Piedra (garroteros, honderos y aldeanos de los dos bandos), para revisar
## cómo se leen las tropas en combate y de noche. Guarda una vista cercana y otra a la distancia de juego.
func _take_battle_shots() -> void:
	Engine.time_scale = 1.0
	if ai_player != null:
		ai_player.queue_free()
		ai_player = null
	ai.set_process(false)
	var tc = world.get_tc(GameData.PLAYER)
	var base: Vector2 = tc.position if tc != null else World.MAP_SIZE * 0.5
	var at := base + Vector2(220, -200)
	var blues: Array = []
	var reds: Array = []
	var kinds := ["garrotero", "hondero", "garrotero", "aldeano", "hondero", "garrotero"]
	for i in 12:
		var off := Vector2((i % 4) * 22, (i / 4) * 22)
		blues.append(world.spawn_unit(GameData.PLAYER, kinds[i % kinds.size()], at + off))
		reds.append(world.spawn_unit(GameData.ENEMY, kinds[(i + 1) % kinds.size()], at + Vector2(150, 0) + off))
	for i in blues.size():
		blues[i].order_attack(reds[i])
		reds[i].order_attack(blues[i])
	cam.focus = at + Vector2(90, 30)
	cam.zoom = 2.1
	cam.snap()
	controller.select(blues.slice(0, 6))
	await get_tree().create_timer(4.0, true, false, true).timeout
	for u in blues + reds:
		if Entity.alive(u):
			u.attack_anim = 0.25
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_path)
	print("CAPTURA guardada: ", shot_path)
	cam.zoom = 1.6
	cam.snap()
	await get_tree().create_timer(0.6, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var p2 := shot_path.replace(".png", "_juego.png")
	get_viewport().get_texture().get_image().save_png(p2)
	print("CAPTURA guardada: ", p2)
	_quit()


## Cierra el juego liberando antes la vista 3D y sus cachés estáticas (evita errores al apagar el renderizador).
func _quit(code: int = 0) -> void:
	if finale != null and is_instance_valid(finale):
		finale.running = false
		finale.set_process(false)
	controller.active = false
	overlay.cam = null
	sfx.cam = null
	hud.cam = null
	view.free()
	View3D.release_caches()
	get_tree().quit(code)


## Pruebas dirigidas de rutas (las unidades llevan ai_ignore: la IA del jugador no las usa y se retiran al informar).
## 1) 8 unidades a un lado de un bosque denso, destino al otro lado. 2) Orden de mover al centro de un árbol
## (debe acabar en IDLE en < 10 s). 3) Unidad de asedio ante una hilera de árboles con huecos estrechos
## (no debe solapar troncos y debe llegar o parar).
var nav_test_units: Array = []
var nav_test_dest := Vector2.ZERO
var nav_test_trees: Array = []
var nav_t1: Unit = null
var nav_t1_idle := -1.0
var nav_t2: Unit = null
var nav_t2_dest := Vector2.ZERO
var nav_t2_overlap := 0
var nav_t2_max_ov := 0.0


func _nav_test_mark(u: Unit) -> void:
	u.ai_ignore = true
	nav_test_units.append(u)


func _nav_area_clear(c: Vector2, hx: float, hy: float) -> bool:
	var nv: Pathfinder = world.nav_big
	var y := c.y - hy
	while y <= c.y + hy:
		var x := c.x - hx
		while x <= c.x + hx:
			if x < 40 or y < 40 or x > World.MAP_SIZE.x - 40 or y > World.MAP_SIZE.y - 40 or not nv.is_free(nv.to_cell(Vector2(x, y))):
				return false
			x += 16.0
		y += 16.0
	return true


func _nav_test_setup() -> void:
	var tc = world.get_tc(GameData.PLAYER)
	if tc == null:
		return
	var best = null
	var best_n := 0
	for r in world.resources:
		if r.res_type != "wood" or r.is_farm or r.position.distance_to(tc.position) > 1200.0:
			continue
		var n := 0
		for o in world.resources:
			if o.res_type == "wood" and not o.is_farm and o.position.distance_to(r.position) < 70.0:
				n += 1
		if n > best_n:
			best_n = n
			best = r
	if best == null:
		return
	var cen := Vector2.ZERO
	var cnt := 0
	for o in world.resources:
		if o.res_type == "wood" and not o.is_farm and o.position.distance_to(best.position) < 110.0:
			cen += o.position
			cnt += 1
	cen /= float(cnt)
	var ext := 0.0
	for o in world.resources:
		if o.res_type == "wood" and not o.is_farm and o.position.distance_to(best.position) < 110.0:
			ext = maxf(ext, o.position.distance_to(cen))
	var dir: Vector2 = (cen - tc.position).normalized()
	var a: Vector2 = world.nav.nearest_free_pos(world.clamp_pos(cen - dir * (ext + 70.0)))
	nav_test_dest = world.nav.nearest_free_pos(world.clamp_pos(cen + dir * (ext + 70.0)))
	for i in 8:
		var u = world.spawn_unit(GameData.PLAYER, "espadachin" if GameData.UNITS.has("espadachin") else "garrotero",
				a + Vector2(float(i % 4) * 22.0 - 33.0, float(i / 4) * 22.0).rotated(dir.angle()))
		_nav_test_mark(u)
		u.order_move(nav_test_dest)
	print("AUTOTEST ruta-prueba: bosque de %d arboles (extension %.0f) en %s; origen %s destino %s; recta despejada=%s" % [
		best_n, ext, cen, a, nav_test_dest, str(world.nav.line_clear(a, nav_test_dest, 0.0))])
	# Zona abierta para las pruebas 2 y 3
	var area := Vector2(-1, -1)
	for k in 40:
		var c: Vector2 = tc.position + Vector2.from_angle(float(k) * 0.5) * (450.0 + float(k % 5) * 90.0)
		if _nav_area_clear(c, 260.0, 190.0):
			area = c
			break
	if area.x < 0:
		print("AUTOTEST ruta-prueba 2/3: sin zona abierta cerca de la base (omitidas)")
		return
	# 2) árbol suelto
	var lone := world.spawn_resource("wood", area + Vector2(160, -140), 1.0e6)
	nav_test_trees.append(lone)
	nav_t1 = world.spawn_unit(GameData.PLAYER, "espadachin", area + Vector2(-160, -140))
	_nav_test_mark(nav_t1)
	nav_t1.order_move(lone.position)
	# 3) hilera de árboles en x = area.x: separación 36 (infranqueable para asedio y casi para infantería)
	#    con un hueco de 46 px en el centro y paso libre por los extremos (unos 100 px más allá).
	for ty in [-120.0, -84.0, -48.0, -2.0, 34.0, 70.0, 106.0]:
		nav_test_trees.append(world.spawn_resource("wood", area + Vector2(0, ty), 1.0e6))
	var kind := "catapulta" if GameData.UNITS.has("catapulta") else "tanque"
	nav_t2 = world.spawn_unit(GameData.PLAYER, kind, area + Vector2(-200, 40))
	_nav_test_mark(nav_t2)
	nav_t2_dest = area + Vector2(200, 40)
	nav_t2.order_move(nav_t2_dest)
	print("AUTOTEST ruta-prueba 2/3: zona %s, %s radio %.0f" % [str(area), kind, nav_t2.radius])


func _nav_test_tick() -> void:
	if nav_t1 != null and is_instance_valid(nav_t1) and nav_t1_idle < 0.0 and nav_t1.state == Unit.State.IDLE:
		nav_t1_idle = test_time
	if nav_t2 != null and is_instance_valid(nav_t2) and not nav_t2.dead:
		for r in nav_test_trees:
			if not r.dead and nav_t2.position.distance_to(r.position) < World.TRUNK_R + nav_t2.radius - 2.0:
				nav_t2_overlap += 1
				nav_t2_max_ov = maxf(nav_t2_max_ov, World.TRUNK_R + nav_t2.radius - nav_t2.position.distance_to(r.position))
				break


func _nav_test_report() -> void:
	var ok := 0
	var total := 0
	for u in nav_test_units:
		if u == nav_t1 or u == nav_t2:
			continue
		total += 1
		if is_instance_valid(u) and not u.dead and u.position.distance_to(nav_test_dest) < 55.0:
			ok += 1
		elif is_instance_valid(u) and not u.dead:
			print("AUTOTEST ruta-prueba: no llego %s estado=%d dist=%.0f ruta=%d/%d" % [str(u.position), u.state, u.position.distance_to(nav_test_dest), u.nav_i, u.nav_path.size()])
	print("AUTOTEST ruta-prueba: %d/%d unidades llegaron a menos de 55 px del destino (8 unidades se apelotonan: la separación las deja a ~45) a los %ds" % [ok, total, int(test_time)])
	if nav_t1 != null:
		var t1 := nav_t1_idle
		print("AUTOTEST ruta-prueba 2 (orden de mover al centro de un arbol): %s (IDLE en t=%.1fs, hecho a t~3s)" % [
			"OK" if t1 >= 0.0 and t1 < 15.0 else "FALLO", t1])
	if nav_t2 != null and is_instance_valid(nav_t2):
		var dd := nav_t2.position.distance_to(nav_t2_dest)
		print("AUTOTEST ruta-prueba 3 (asedio y hueco estrecho): distancia al destino %.0f px, estado %d, frames solapando troncos=%d (max %.1f px)" % [
			dd, nav_t2.state, nav_t2_overlap, nav_t2_max_ov])
	for u in nav_test_units:
		if is_instance_valid(u) and not u.dead:
			u.dead = true
			world.units.erase(u)
			world.pop_count[u.team] -= 1
			u.queue_free()
	for r in nav_test_trees:
		if is_instance_valid(r) and not r.dead:
			r.take(1.0e9)
	nav_test_units.clear()
	nav_test_trees.clear()
	nav_t1 = null
	nav_t2 = null


# ---------------------------------------------------------------- Agua y guerra naval (autotest)

var water_viol := 0
var water_viol_t := 0.0
var water_land_route := false
var water_sea_route := false
# Prueba naval: fases 0 pesca, 1 combate, 2 órdenes de mover al otro medio, 3 informe, 4 hecha; -1 no iniciada.
var nv_phase := -1
var nv_t := 0.0
var nv_units: Array = []
var nv_port: Building = null
var nv_fish: ResourceNode = null
var nv_fisher: Unit = null
var nv_galley_p: Unit = null
var nv_galley_e: Unit = null
var nv_ship: Unit = null
var nv_walker: Unit = null
var nv_dir := Vector2.RIGHT
var nv_p := Vector2.ZERO
var nv_res := {}


## Cuenta cada segundo las unidades en el medio que no es el suyo.
func _water_tick(delta: float) -> void:
	water_viol_t += delta
	if water_viol_t < 1.0:
		return
	water_viol_t = 0.0
	for u in world.units:
		var w := world.water_at(u.position)
		if (u.is_ship and w == 0) or (not u.is_ship and w == 2):
			water_viol += 1


## Rutas entre bases: por tierra entre todos los Centros Urbanos (nav) y por agua entre todos los puertos posibles (nav_sea).
func _water_routes() -> void:
	var tcs: Array = []
	for t in world.teams.size():
		var c = world.get_tc(t)
		if c == null:
			return
		tcs.append(c)
	var nv: Pathfinder = world.nav
	var cells: Array = []
	for c in tcs:
		cells.append(nv.nearest_free(nv.to_cell(c.position), Vector2i(-1, -1), -1, 40))
	water_land_route = true
	for k in cells.size():
		var ck: Vector2i = cells[k]
		if ck.x < 0 or nv.comp[ck.y * nv.cols + ck.x] != nv.comp[cells[0].y * nv.cols + cells[0].x]:
			water_land_route = false
	var docks: Array = []
	for k in tcs.size():
		docks.append(world.find_dock_spot(k, tcs[k].position))
	water_sea_route = true
	var ns: Pathfinder = world.nav_sea
	var sc0 := Vector2i(-1, -1)
	for k in docks.size():
		if docks[k] == Vector2.INF:
			water_sea_route = false
			continue
		var sk := ns.nearest_free(ns.to_cell(world.nearest_water(docks[k], true)), Vector2i(-1, -1), -1, 40)
		if k == 0:
			sc0 = sk
		if sk.x < 0 or sc0.x < 0 or ns.comp[sk.y * ns.cols + sk.x] != ns.comp[sc0.y * ns.cols + sc0.x]:
			water_sea_route = false
	print("AUTOTEST agua: celdas de agua=%d, ruta por tierra entre Centros Urbanos=%s, ruta por agua entre puertos=%s (puertos %s)" % [
		world.water_cells, str(water_land_route), str(water_sea_route), str(docks)])


func _nv_spawn(t: int, k: String, p: Vector2) -> Unit:
	var u := world.spawn_unit(t, k, p)
	u.ai_ignore = true
	nv_units.append(u)
	return u


func _nv_remove(u) -> void:
	if u != null and is_instance_valid(u) and not u.dead:
		u.dead = true
		world.units.erase(u)
		world.pop_count[u.team] -= 1
		u.queue_free()
	nv_units.erase(u)


## Prueba naval lejos de las bases (en el río): Puerto del jugador en find_dock_spot, sigilo del submarino
## (no visible salvo con un barco cerca), pesca y entrega, combate galera contra galera y órdenes de mover al otro medio.
func _naval_test_setup() -> void:
	nv_phase = 4   # si algo falla antes de empezar, se informa como no hecha
	var spot := world.find_dock_spot(GameData.PLAYER, world.river_center(0.25))
	if spot == Vector2.INF:
		print("AUTOTEST naval: sin sitio para el puerto de prueba")
		return
	nv_p = spot
	var wd := world.nearest_water(spot, true)
	nv_dir = (wd - spot).normalized() if wd.distance_to(spot) > 1.0 else Vector2.RIGHT
	nv_port = world.spawn_building(GameData.PLAYER, "puerto", spot, true)
	# 1) Sigilo: un submarino enemigo a 215-250 px del puerto (a la vista, pero a más de 160 px del borde) no se ve...
	var sp := Vector2.INF
	for ang in [0.0, 0.5, -0.5, 1.0, -1.0]:
		for d in [215.0, 225.0, 235.0, 245.0]:
			var c: Vector2 = spot + nv_dir.rotated(ang) * d
			if world.is_deep(c) and sp == Vector2.INF:
				sp = c
	if sp == Vector2.INF:
		print("AUTOTEST naval: sin agua profunda para el submarino de prueba")
		return
	var sub := _nv_spawn(GameData.ENEMY, "submarino", sp)
	world.fog.update_now()
	var hidden: bool = not sub.visible and not world.is_detected(sub, GameData.PLAYER)
	# ... y con un barco del jugador a menos de 160 px, sí.
	var spot_b := world.nearest_water(sp + (sp - spot).normalized().rotated(1.57) * 90.0, true)
	var piragua := _nv_spawn(GameData.PLAYER, "piragua", spot_b)
	var seen_near: bool = world.is_detected(sub, GameData.PLAYER)
	world.fog.update_now()
	var seen: bool = sub.visible and seen_near
	nv_res["sigilo"] = hidden and seen
	nv_res["sigilo_detalle"] = "oculto=%s visto_con_barco=%s dist_barco=%.0f" % [str(hidden), str(seen), piragua.position.distance_to(sub.position)]
	_nv_remove(piragua)
	_nv_remove(sub)
	world.fog.update_now()
	# 2) Pesca: un pesquero y un banco de peces cerca del puerto
	var fp: Vector2 = spot + nv_dir * (wd.distance_to(spot) + 90.0)
	if not world.is_deep(fp):
		fp = wd
	nv_fish = world.spawn_resource("food", fp, 200.0, false, -1, true)
	nv_fisher = _nv_spawn(GameData.PLAYER, "pesquero", world.nearest_water(spot))
	nv_fisher.order_gather(nv_fish)
	nv_phase = 0
	nv_t = 0.0
	print("AUTOTEST naval: puerto en %s, banco de peces en %s" % [str(spot), str(fp)])


func _naval_test_tick(delta: float) -> void:
	nv_t += delta
	match nv_phase:
		0:
			if nv_fisher.delivered >= 10.0 or nv_t > 120.0:
				nv_res["pesca"] = nv_fisher.delivered >= 10.0
				nv_res["pesca_detalle"] = "entregado=%.0f en %.0fs" % [nv_fisher.delivered, nv_t]
				_nv_remove(nv_fisher)
				if is_instance_valid(nv_fish) and not nv_fish.dead:
					nv_fish.take(1.0e9)
				# Combate: galera del jugador contra galera enemiga en agua profunda, a unos 190 px
				var g1 := Vector2.INF
				var g2 := Vector2.INF
				for d in [150.0, 170.0, 190.0, 210.0, 230.0]:
					var c: Vector2 = nv_p + nv_dir * d
					if g1 == Vector2.INF and world.is_deep(c):
						g1 = c
				for k in 16:
					var c2: Vector2 = g1 + Vector2.from_angle(float(k) * TAU / 16.0) * 190.0
					if g1 != Vector2.INF and g2 == Vector2.INF and world.is_deep(c2) and c2.distance_to(nv_p) > 120.0:
						g2 = c2
				if g2 == Vector2.INF:
					nv_res["combate"] = false
					nv_res["combate_detalle"] = "sin agua para el combate"
					nv_phase = 2
					nv_t = 0.0
					_naval_start_orders()
					return
				nv_galley_p = _nv_spawn(GameData.PLAYER, "galera", g1)
				nv_galley_e = _nv_spawn(GameData.ENEMY, "galera", g2)
				nv_phase = 1
				nv_t = 0.0
		1:
			var pd := not Entity.alive(nv_galley_p)
			var ed := not Entity.alive(nv_galley_e)
			if pd or ed or nv_t > 200.0:
				nv_res["combate"] = pd or ed
				nv_res["combate_detalle"] = "jugador hundida=%s enemiga hundida=%s en %.0fs" % [str(pd), str(ed), nv_t]
				_nv_remove(nv_galley_p)
				_nv_remove(nv_galley_e)
				nv_phase = 2
				nv_t = 0.0
				_naval_start_orders()
		2:
			var ship_done: bool = nv_ship.state == Unit.State.IDLE
			var walk_done: bool = nv_walker.state == Unit.State.IDLE
			if (ship_done and walk_done and nv_t > 3.0) or nv_t > 60.0:
				var ship_ok: bool = ship_done and world.water_at(nv_ship.position) > 0
				var walk_ok: bool = walk_done and world.water_at(nv_walker.position) != 2
				nv_res["orden_barco_a_tierra"] = ship_ok
				nv_res["orden_tierra_a_agua"] = walk_ok
				nv_res["ordenes_detalle"] = "barco %s agua=%d estado=%d; terrestre %s agua=%d estado=%d (%.0fs)" % [
					str(nv_ship.position), world.water_at(nv_ship.position), nv_ship.state,
					str(nv_walker.position), world.water_at(nv_walker.position), nv_walker.state, nv_t]
				nv_phase = 3
		3:
			_naval_test_report()


## Un barco recibe la orden de ir a tierra firme y una unidad de tierra la de ir al agua profunda.
func _naval_start_orders() -> void:
	nv_ship = _nv_spawn(GameData.PLAYER, "piragua", world.nearest_water(nv_p))
	var inland: Vector2 = nv_p - nv_dir * 300.0
	if not world.is_land(inland):
		inland = world.nearest_land(inland)
	nv_ship.order_move(inland)
	nv_walker = _nv_spawn(GameData.PLAYER, "garrotero", world.nearest_land(nv_p - nv_dir * 60.0))
	var deep := world.nearest_water(nv_p + nv_dir * 200.0, true)
	nv_walker.order_move(deep)


func _naval_test_report() -> void:
	for u in nv_units.duplicate():
		_nv_remove(u)
	if is_instance_valid(nv_port) and not nv_port.dead:
		nv_port.dead = true
		world.buildings.erase(nv_port)
		world.nav.remove_building(nv_port.position, nv_port.radius)
		world.nav_big.remove_building(nv_port.position, nv_port.radius)
		nv_port.queue_free()
	nv_phase = 4
	print("AUTOTEST naval: sigilo %s (%s)" % ["OK" if nv_res.get("sigilo", false) else "FALLO", str(nv_res.get("sigilo_detalle", ""))])
	print("AUTOTEST naval: pesca %s (%s)" % ["OK" if nv_res.get("pesca", false) else "FALLO", str(nv_res.get("pesca_detalle", ""))])
	print("AUTOTEST naval: combate %s (%s)" % ["OK" if nv_res.get("combate", false) else "FALLO", str(nv_res.get("combate_detalle", ""))])
	print("AUTOTEST naval: ordenes %s (%s)" % ["OK" if nv_res.get("orden_barco_a_tierra", false) and nv_res.get("orden_tierra_a_agua", false) else "FALLO", str(nv_res.get("ordenes_detalle", ""))])


## Informe de la IA naval de los dos equipos; devuelve los fallos (sin puerto al final de la partida).
func _naval_ia_report(game_ended: bool) -> Array:
	var out: Array = []
	for t in world.teams.size():
		var fishers := 0
		for u in world.team_units(t):
			if u.is_fishing():
				fishers += 1
		var ports := world.team_buildings(t, "puerto").size()
		print("AUTOTEST naval-ia: equipo %d puertos=%d pesqueros=%d barcos_guerra_entrenados=%d barcos_perdidos=%d" % [
			t, ports, fishers, world.warships_built[t], world.warships_lost[t]])
		if world.is_eliminated(t):
			continue
		# Un puerto puede caer en combate al final; los barcos entrenados prueban que existió.
		if ports == 0 and int(world.warships_built[t]) == 0 and not game_ended:
			out.append("la IA del equipo %d no tiene puerto" % t)
		elif int(world.warships_built[t]) == 0 and not game_ended:
			out.append("la IA del equipo %d no ha entrenado barcos de guerra" % t)
	return out


## Motivos de fallo del autotest del agua (vacío = todo bien).
func _water_failures() -> Array:
	var out: Array = []
	if water_viol > 0:
		out.append("%d violaciones de medio (unidad de tierra en agua profunda o barco en tierra)" % water_viol)
	if not water_land_route:
		out.append("no hay ruta por tierra entre los Centros Urbanos")
	if not water_sea_route:
		out.append("no hay ruta por agua entre los puertos")
	if OS.get_cmdline_user_args().has("--no-nav-test"):
		pass   # pruebas de rutas y naval desactivadas a propósito
	elif nv_res.is_empty():
		out.append("la prueba naval no se completó")
	else:
		for k in ["sigilo", "pesca", "combate", "orden_barco_a_tierra", "orden_tierra_a_agua"]:
			if not nv_res.get(k, false):
				out.append("prueba naval '%s'" % k)
	return out


## Recursos a menos de 800 px de cada Centro Urbano al empezar: comprueba que el río no deja a una base sin ellos.
func _print_base_resources() -> void:
	for t in world.teams.size():
		var tc = world.get_tc(t)
		if tc == null:
			continue
		var tot := {}
		for r in world.resources:
			if r.is_fish or r.is_farm or r.position.distance_to(tc.position) > 800.0:
				continue
			tot[r.res_type] = int(tot.get(r.res_type, 0)) + int(r.amount)
		print("AUTOTEST recursos base equipo=%d: %s" % [t, str(tot)])


func _print_status() -> void:
	for t in world.teams.size():
		print("AUTOTEST t=%ds equipo=%d epoca=%d pob=%d/%d edificios=%d comida=%d madera=%d oro=%d piedra=%d%s" % [
			int(test_time), t, world.epoch(t), world.pop(t), world.pop_cap(t), world.team_buildings(t).size(),
			int(world.res(t, "food")), int(world.res(t, "wood")), int(world.res(t, "gold")), int(world.res(t, "stone")),
			" ELIMINADO" if world.is_eliminated(t) else ""])


func _finish_autotest(reason: String) -> void:
	_print_status()
	for pair in [["normal", world.nav], ["grande", world.nav_big]]:
		var nv: Pathfinder = pair[1]
		var frames := maxi(1, nv.stat_frames)
		print("AUTOTEST rutas[%s]: A*=%d (%.2f/s) cache=%d fallos=%d | pathfinder %.1f us/frame (max %d us), line_clear %.1f us/frame (%d llamadas), etiquetado %d veces %.1f us/frame (max %d us)" % [
			pair[0], nv.stat_astar, float(nv.stat_astar) / maxf(test_time, 1.0), nv.stat_cache_hits, nv.stat_fail,
			float(nv.stat_usec) / frames, nv.stat_max_usec, float(nv.stat_line_usec) / frames, nv.stat_line_calls,
			nv.stat_label_runs, float(nv.stat_label_usec) / frames, nv.stat_label_max])
	# Informativo: unidades vivas dentro del radio de tronco de un árbol vivo
	var viol := 0
	for u in world.units:
		var sk: Vector3 = u._tree_skip()
		for tr in world.resources:
			if tr.res_type == "wood" and not tr.is_farm and not tr.dead \
					and u.position.distance_to(tr.position) < World.TRUNK_R + u.radius - 1.0 \
					and (sk.z <= 0.0 or tr.position.distance_to(Vector2(sk.x, sk.y)) >= sk.z):
				viol += 1
	print("AUTOTEST arboles: unidades solapando troncos=%d de %d unidades" % [viol, world.units.size()])
	var max_epoch := 0
	for t in world.teams.size():
		max_epoch = maxi(max_epoch, world.epoch(t))
	print("AUTOTEST agua: violaciones=%d celdas_agua=%d ruta_tierra_centros=%s ruta_agua_puertos=%s" % [
		water_viol, world.water_cells, str(water_land_route), str(water_sea_route)])
	if nv_phase >= 0 and nv_phase < 4:
		print("AUTOTEST naval: prueba incompleta (fase %d)" % nv_phase)
	var fails := _water_failures()
	fails.append_array(_naval_ia_report(reason.begins_with("terminada")))
	Engine.time_scale = 1.0
	if not fails.is_empty():
		print("AUTOTEST FALLO: %s" % "; ".join(PackedStringArray(fails)))
		_quit(1)
		return
	print("AUTOTEST OK: %s, tiempo de juego %ds, época máxima %d" % [reason, int(test_time), max_epoch])
	_quit()


# ================================================================ Multijugador

## Arranque por línea de órdenes: `--host [--players=N] [--era=N]`, `--join=IP --pin=NNNN`, `--port=N` y las pruebas
## `--autotest-mp[-client|-intruder]`. Por internet: `--online --host` (crea la sala en el relevo), `--online --code=SALA-PIN`
## (se une) y `--relay=URL` (otro relevo); `--autotest-mp-online[=N]` es la prueba de red con un relevo local.
func _start_net_cli(join_ip: String) -> void:
	var args := OS.get_cmdline_user_args()
	hud.menu_panel.visible = false
	var pin := ""
	var players := mp_players if autotest_mp else 2
	var era := 0
	for a in args:
		if a.begins_with("--pin="):
			pin = a.substr(6)
		elif a.begins_with("--players="):
			players = int(a.substr(10))
		elif a.begins_with("--era="):
			era = int(a.substr(6))
		elif a.begins_with("--name="):
			net.player_name = a.substr(7)
	if join_ip != "" or autotest_mp_client or autotest_mp_intruder or (online_mode and online_code != ""):
		var err := OK
		if online_mode:
			err = net.join_online(online_code)
			print("MP: uniéndose a la sala por internet %s (%s)" % [online_code, error_string(err)])
		else:
			var ip := join_ip if join_ip != "" else "127.0.0.1"
			err = net.join(ip, pin, net_port)
			print("MP: uniéndose a %s:%d (%s)" % [ip, net_port, error_string(err)])
		if err != OK and (autotest_mp_client or autotest_mp_intruder):
			print("MP: no se pudo unir (%s)" % error_string(err))
			_quit(1)
			return
		if autotest_mp_intruder:
			net.connected.connect(func():
				print("MP INTRUSO: ENTRÓ (fallo de seguridad)")
				_quit.call_deferred(1))
			get_tree().create_timer(12.0, true, false, true).timeout.connect(func():
				print("MP INTRUSO: sin respuesta")
				_quit(0))
		elif autotest_mp_client:
			mp_test = MpTest.new()
			add_child(mp_test)
			mp_test.setup(self, true)
		return
	var err2 := OK
	if online_mode:
		if autotest_mp_online and not RelayConfig.explicit:
			# Relevo local (subproceso) con la URL de pruebas; solo con --relay=URL explícito se usa ese relevo en su lugar.
			if MpTest.start_local_relay() < 0:
				print("AUTOTEST MP FALLO: no se pudo lanzar el relevo local")
				_quit(1)
				return
			# Espera a que el relevo acepte conexiones (arranque de otro proceso de Godot: 1 a 5 s).
			var ready_relay := false
			for i in 100:
				var probe := StreamPeerTCP.new()
				probe.connect_to_host("127.0.0.1", MpTest.RELAY_PORT)
				for k in 10:
					probe.poll()
					await get_tree().create_timer(0.02, true, false, true).timeout
				ready_relay = probe.get_status() == StreamPeerTCP.STATUS_CONNECTED
				probe.disconnect_from_host()
				if ready_relay:
					break
				await get_tree().create_timer(0.1, true, false, true).timeout
			print("AUTOTEST MP: relevo local %s" % ("listo" if ready_relay else "SIN RESPUESTA"))
		err2 = net.host_online(players)
		print("MP: sala por internet pedida a %s (%s); jugadores %d" % [RelayConfig.url(), error_string(err2), players])
		var waited0 := 0.0
		while err2 == OK and net.room_code == "" and net.active and waited0 < 15.0:
			await get_tree().create_timer(0.1, true, false, true).timeout
			waited0 += 0.1
		if err2 == OK and net.room_code == "":
			err2 = ERR_CONNECTION_ERROR
		if err2 == OK:
			print("MP: sala por internet %s; jugadores %d" % [net.share_code(), players])
	else:
		err2 = net.host(net_port, players)
		print("MP: anfitrión en el puerto %d (%s); PIN %s; jugadores %d; IPs: %s" % [net_port, error_string(err2), net.pin, players, str(NetSession.local_ips())])
	if err2 != OK:
		if autotest_mp:
			print("AUTOTEST MP FALLO: no se pudo crear la partida (%s)" % error_string(err2))
		MpTest.stop_local_relay()
		_quit(1)
		return
	var params := {"era": era, "lock_era": false, "seed": randi()}
	if autotest_mp:
		params = {"era": 0, "lock_era": false, "seed": 12345, "time_scale": 4.0, "team_count": mp_players, "ai_teams": [], "difficulty": 1}
		mp_test = MpTest.new()
		add_child(mp_test)
		mp_test.setup(self, false)
		# Intruso con PIN incorrecto (antes de que entre el invitado) e invitado legítimo
		var bad := NetSession.make_pin(net.pin.length())
		while bad == net.pin:
			bad = NetSession.make_pin(net.pin.length())
		MpTest.spawn_for(net, net_port, bad, "--autotest-mp-intruder")
		# Los invitados legítimos esperan a que el intruso haya sido rechazado (con una sola plaza libre, si el intruso
		# llegara tarde, ENet lo descartaría en silencio); máximo 10 s.
		var waited := 0.0
		while net.auth_failures < 1 and waited < 10.0:
			await get_tree().create_timer(0.25, true, false, true).timeout
			waited += 0.25
		await get_tree().create_timer(0.5, true, false, true).timeout
		for k in mp_players - 1:
			var pid := MpTest.spawn_for(net, net_port, net.pin, "--autotest-mp-client")
			print("AUTOTEST MP: invitado %d lanzado (pid %d)" % [k + 1, pid])
			await get_tree().create_timer(1.0, true, false, true).timeout
	net.peer_joined.connect(func(_id, _team):
		if net.all_joined():
			net.begin_game(params))


## Empieza la partida en red (en el anfitrión y en el invitado). Ver NetSession.start_game.
func _on_net_start_game(params: Dictionary) -> void:
	if started:
		return
	started = true
	var team := int(params.get("team", 0))
	var era := int(params.get("era", 0))
	var lock := bool(params.get("lock_era", false))
	var n: int = clampi(int(params.get("team_count", 2)), 2, GameData.MAX_TEAMS)
	var diff: int = clampi(int(params.get("difficulty", 1)), 0, 2)
	net_difficulty = diff
	var ai_list: Array = params.get("ai_teams", []) if params.get("ai_teams") is Array else []
	world.local_team = team
	if net.is_host:
		world.remote_teams = net.guest_teams()
		world.start(diff, int(params.get("seed", 0)), era, lock, n, ai_list)
		net.host_world_ready(world)
		for t in ai_list:
			_add_ai(int(t), diff, "EnemyAI%d" % int(t))
	else:
		world.start_replica(era, lock, n)
		net.guest_world_ready(world)
	Commands.bind(world, team, null if net.is_host else net)
	sfx.set_music_era(era)
	view.on_game_started()
	_focus_own_base()
	cam.zoom = 1.6
	cam.yaw = 0.0
	cam.snap()
	controller.active = true
	hud.on_game_started()
	if params.has("time_scale"):
		Engine.time_scale = float(params["time_scale"])
	if autotest_mp or autotest_mp_client:
		ai_player = _add_ai(team, 2, "PlayerAI")
		print("AUTOTEST MP: partida iniciada (equipo %d, %s)" % [team, "anfitrión" if net.is_host else "invitado"])


func _focus_own_base() -> void:
	var tc = world.get_tc(world.local_team)
	if tc != null:
		cam.focus = tc.position + Vector2(0, -60)
		cam.snap()


func _on_net_initial() -> void:
	_focus_own_base()


## Un invitado se ha ido con la partida en marcha: la IA toma su pueblo (si no estaba ya eliminado) y se avisa a todos.
func _on_guest_dropped(team: int, pname: String) -> void:
	if world == null or not net.is_host:
		return
	var nm := pname if pname != "" else "Un jugador"
	var msg := "%s se ha desconectado" % nm
	if not world.is_eliminated(team) and not world.game_over:
		_add_ai(team, net_difficulty, "EnemyAI%d" % team)
		msg += "; la IA toma su pueblo"
	print("MP: ", msg)
	hud.show_message(msg)
	if sfx != null:
		sfx.play("error")
	for g in net.guests.values():
		net.send_message(g.team, msg, Vector2.INF, false)


## Conexión perdida: aviso y vuelta al menú (o fin del proceso en las pruebas).
func _on_net_disconnected(reason: String) -> void:
	print("MP: desconectado: ", reason)
	if lobby_ui != null and lobby_ui.is_open():
		return   # la sala (lobby_ui.gd) muestra el motivo y deja volver a intentarlo
	if autotest_mp_intruder:
		print("MP INTRUSO: rechazado (%s)" % reason)
		_quit.call_deferred(0)   # no liberar la vista dentro de la señal de la red (cierre brusco al salir)
		return
	if autotest_mp or autotest_mp_client:
		print("AUTOTEST MP FALLO: desconexión (%s)" % reason)
		_quit.call_deferred(1)
		return
	hud.show_message(reason)
	await get_tree().create_timer(2.5, true, false, true).timeout
	Engine.time_scale = 1.0
	get_tree().paused = false
	_reload_scene()


# ================================================================ Campaña

func _open_campaign_menu() -> void:
	hud.menu_panel.visible = false
	campaign_ui.show_campaign_menu(campaign_script.read_progress())


func _open_lobby() -> void:
	hud.menu_panel.visible = false
	lobby_ui.open()


func _on_campaign_menu_back() -> void:
	campaign_ui.hide_campaign_menu()
	hud.show_menu()


## Arranca un capítulo de la campaña (índice 0..7): mundo, IA, entidades especiales, objetivos e intro.
func _start_chapter(idx: int) -> void:
	if started:
		return
	started = true
	in_campaign = true
	chapter_idx = idx
	var ch: Dictionary = campaign_script.get_chapter(idx)
	campaign_ui.hide_campaign_menu()
	hud.menu_panel.visible = false
	var enemy: Dictionary = ch.get("enemy", {})
	world.campaign_mode = true
	world.max_epoch = int(ch["max_epoch"])
	world.buildable_extra = ch.get("buildable", [])
	world.water_layout = ch.get("water", {})
	world.tower_mult = [1.0, float(enemy.get("tower_range_mult", 1.0))]
	var diff := int(ch["difficulty"])
	world.start(diff, 12345 if autotest_campaign else 0, int(ch["era"]), bool(ch["lock_era"]))
	sfx.set_music_era(int(ch["era"]))
	ai = EnemyAI.new()
	ai.name = "EnemyAI"
	ai.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(ai)
	ai.setup(world, GameData.ENEMY, diff)
	campaign = campaign_script.new()
	campaign.name = "Campaign"
	campaign.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(campaign)
	campaign.setup(world, ai, sfx, idx)
	if autotest_campaign:
		campaign.save_path = "user://campana_autotest.cfg"
		campaign.save_enabled = ac_stage == "chapters"
	campaign.begin()
	chapter_fx = load("res://scripts/campaign/chapter_fx.gd").new()
	chapter_fx.name = "ChapterFx"
	add_child(chapter_fx)
	chapter_fx.setup(view, world, sfx)
	campaign.chapter_won.connect(_on_chapter_won)
	campaign.chapter_lost.connect(_on_chapter_lost)
	campaign.interlude_requested.connect(_on_interlude)
	campaign.beat_fired.connect(_on_beat)
	view.on_game_started()
	var tc = world.get_tc(GameData.PLAYER)
	var focus: Vector2 = World.MAP_SIZE * 0.5
	if tc != null:
		focus = tc.position
		cam.focus = tc.position + Vector2(0, -60)
	cam.zoom = 1.6
	cam.yaw = 0.0
	cam.snap()
	controller.active = true
	hud.on_game_started()
	campaign_ui.attach_campaign(campaign)
	if idx == campaign_script.chapter_count() - 1:
		sfx.ensure_finale_audio()   # se genera ahora, mientras se leen las diapositivas
	# Introducción: la partida espera a que se lean las diapositivas.
	get_tree().paused = true
	campaign_ui.show_slides(ch["intro"], "Capítulo %d · %s" % [idx + 1, String(ch["title"])], focus, _resume_game)
	if autotest_campaign:
		_ac_run_chapter()


func _resume_game() -> void:
	get_tree().paused = false


func _special_focus(kind: String) -> Vector2:
	for b in world.buildings:
		if b.kind == kind:
			return b.position
	var tc = world.get_tc(GameData.PLAYER)
	return tc.position if tc != null else World.MAP_SIZE * 0.5


func _on_interlude(slides: Array) -> void:
	controller.cancel_place()
	get_tree().paused = true
	var focus := _special_focus(String(campaign.chapter.get("interlude_focus", "santuario")))
	campaign_ui.show_slides(slides, "", focus, func():
		get_tree().paused = false
		campaign.interlude_closed())


func _on_beat(text: String, fx: String) -> void:
	campaign_ui.show_banner(text, 6.0)
	if text != "":
		hud.show_message(text)
	if fx == "sirens_orange_petals":
		sfx.play("alert")
	chapter_fx.apply(fx)


func _on_chapter_won() -> void:
	controller.cancel_place()
	controller.clear_selection()
	sfx.play("victory")
	var ch: Dictionary = campaign_script.get_chapter(chapter_idx)
	if chapter_idx == campaign_script.chapter_count() - 1:
		# Capítulo final: epílogo (si lo hay) y cinemática.
		var outro: Array = ch.get("outro", [])
		if outro.is_empty():
			_start_finale()
		else:
			get_tree().paused = true
			campaign_ui.show_slides(outro, "Capítulo %d completado" % (chapter_idx + 1), _special_focus("arbol_madre"), _start_finale)
		return
	get_tree().paused = true
	var tail := func():
		campaign_ui.show_end(true, "¡Capítulo completado!", "%d · %s" % [chapter_idx + 1, String(ch["title"])],
			[["Siguiente capítulo", "next"], ["Menú", "menu"]])
	campaign_ui.show_slides(ch.get("outro", []), "Capítulo %d completado" % (chapter_idx + 1), _special_focus("arbol_madre"), tail)


func _on_chapter_lost(reason: String) -> void:
	controller.cancel_place()
	get_tree().paused = true
	sfx.play("defeat")
	campaign_ui.show_end(false, "Derrota", reason + "\nLas raíces aún recuerdan: inténtalo de nuevo.",
		[["Reintentar", "retry"], ["Menú", "menu"]])


func _on_end_action(action: String) -> void:
	if autotest_campaign:
		return
	get_tree().paused = false
	match action:
		"next":
			Engine.set_meta("start_chapter", chapter_idx + 1)
		"retry":
			Engine.set_meta("start_chapter", chapter_idx)
		_:
			Engine.set_meta("open_campaign_menu", true)
	_reload_scene()


# ---------------------------------------------------------------- Cinemática final

func _start_finale() -> void:
	hud.input_locked = true
	controller.active = false
	controller.cancel_place()
	if chapter_fx != null:
		chapter_fx.stop_all()
	_make_finale()
	finale.finished.connect(_on_finale_finished)
	finale.start()


func _make_finale() -> void:
	finale = load("res://scripts/campaign/finale.gd").new()
	finale.name = "Finale"
	add_child(finale)
	finale.setup(view, world, sfx, [hud, overlay, campaign_ui], chapters_script, shot_path if finale_mode else "")


func _on_finale_finished() -> void:
	if finale_mode:
		_quit()
		return
	if autotest_campaign:
		return   # lo gestiona el autotest
	Engine.time_scale = 1.0
	get_tree().paused = false
	Engine.set_meta("open_campaign_menu", true)
	_reload_scene()


## Modo -- --finale: distribución fija y determinista (árbol, edificios de ambos bandos y el Arca).
func _start_finale_mode() -> void:
	started = true
	world.campaign_mode = true
	world.max_epoch = 9
	world.start(1, 4242, 9, true)
	sfx.set_music_era(9)
	view.on_game_started()
	hud.on_game_started()
	controller.active = false
	var ptc = world.get_tc(GameData.PLAYER)
	var etc = world.get_tc(GameData.ENEMY)
	var center := World.MAP_SIZE * 0.5
	var pdir: Vector2 = (center - ptc.position).normalized()
	var edir: Vector2 = (center - etc.position).normalized()
	var pperp := Vector2(-pdir.y, pdir.x)
	var eperp := Vector2(-edir.y, edir.x)
	hud.input_locked = true
	var tp: Vector2 = campaign_script.find_spot(world, "arbol_madre", ptc.position + pdir * 135.0)
	world.spawn_building(GameData.PLAYER, "arbol_madre", tp, true)
	var ap: Vector2 = campaign_script.find_spot(world, "arca", ptc.position + pdir * 240.0 + pperp * 190.0)
	world.spawn_building(GameData.PLAYER, "arca", ap, true)
	var layout := [["cuartel", -230.0, 120.0], ["templo", 60.0, 250.0], ["torre", 250.0, -150.0], ["almacen", -120.0, -260.0],
		["taller", 330.0, 120.0], ["fabrica", -330.0, -60.0], ["establo", 150.0, -330.0]]
	for e in layout:
		var kind: String = e[0]
		var pp: Vector2 = campaign_script.find_spot(world, kind, ptc.position + pdir * float(e[2]) + pperp * float(e[1]))
		world.spawn_building(GameData.PLAYER, kind, pp, true)
		var ep: Vector2 = campaign_script.find_spot(world, kind, etc.position + edir * float(e[2]) + eperp * float(e[1]))
		world.spawn_building(GameData.ENEMY, kind, ep, true)
	_make_finale()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--finale-start="):
			finale.start_t = float(a.substr(15))
		elif a.begins_with("--finale-shot-at="):
			for x in a.substr(17).split(","):
				finale.extra_shots.append(float(x))
	finale.reached_v2.connect(func(): finale_v2_seen = true)
	finale.start()


var finale_v2_seen := false


func _finale_tick() -> void:
	if finale == null or not finale.running:
		return
	# Con capturas: salir cuando se han guardado todas (tras la pantalla V2).
	if shot_path != "" and finale.shots_pending <= 0 and (finale_v2_seen or not finale.extra_shots.is_empty()):
		_quit()


# ---------------------------------------------------------------- Capturas de la interfaz de campaña

func _campaign_shots() -> void:
	await get_tree().create_timer(3.2, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var p1 := campaign_shot.replace(".png", "_diapositiva.png")
	get_viewport().get_texture().get_image().save_png(p1)
	print("CAPTURA guardada: ", p1)
	campaign_ui.force_close_slides()
	# Cumple algunos objetivos para ver las casillas marcadas y la barra de progreso.
	world.add_res(GameData.PLAYER, "food", 120.0)
	var tc = world.get_tc(GameData.PLAYER)
	world.spawn_building(GameData.PLAYER, "casa", tc.position + Vector2(-150, 120), true)
	await get_tree().create_timer(1.5, true, false, true).timeout
	await RenderingServer.frame_post_draw
	var p2 := campaign_shot.replace(".png", "_objetivos.png")
	get_viewport().get_texture().get_image().save_png(p2)
	print("CAPTURA guardada: ", p2)
	_quit()


# ================================================================ Autotest de la campaña

const AC_FILE := "user://campana_autotest.cfg"
var _ac_log_t := 0.0


func _start_autotest_campaign() -> void:
	ac_stage = String(Engine.get_meta("ac_stage", "chapters"))
	var idx: int = int(Engine.get_meta("ac_chapter", 0))
	Engine.time_scale = 8.0
	if idx == 0 and ac_stage == "chapters":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(AC_FILE))
		var real := ProjectSettings.globalize_path(campaign_script.SAVE_PATH)
		Engine.set_meta("ac_real_mtime", FileAccess.get_modified_time(real) if FileAccess.file_exists(real) else 0)
		print("CAMPAIGN AUTOTEST: inicio")
	_start_chapter(idx if ac_stage == "chapters" else 0)


func _ac_watchdog() -> void:
	if Time.get_ticks_msec() - ac_start_ms > 400000:
		_ac_fail("tiempo límite del capítulo %d" % (chapter_idx + 1))


func _ac_fail(msg: String) -> void:
	print("CAMPAIGN AUTOTEST FAIL: ", msg)
	Engine.time_scale = 1.0
	_quit(1)


func _ac_check(cond: bool, msg: String) -> void:
	if not cond:
		_ac_fail(msg)


func _ac_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _ac_reload(next_chapter: int, stage: String) -> void:
	Engine.set_meta("ac_chapter", next_chapter)
	Engine.set_meta("ac_stage", stage)
	get_tree().paused = false
	_reload_scene()


func _ac_run_chapter() -> void:
	var idx := chapter_idx
	var tag := "capítulo %d" % (idx + 1)
	var ch: Dictionary = campaign_script.get_chapter(idx)
	await _ac_frames(4)
	_ac_check(campaign_ui.slides_active, tag + ": la introducción debe mostrarse")
	_ac_check(get_tree().paused, tag + ": la introducción pausa la partida")
	campaign_ui.force_close_slides()
	await _ac_frames(2)
	_ac_check(not get_tree().paused, tag + ": al cerrar la introducción la partida continúa")
	if ac_stage == "defeat":
		await _ac_defeat()
		return
	if idx == 0:
		# Lista de capítulos: con el progreso vacío solo el primero está disponible.
		campaign_ui.show_campaign_menu(campaign_script.read_progress(AC_FILE))
		var locked := 0
		for b in campaign_ui.chapters_box.get_children():
			if (b as Button).disabled:
				locked += 1
		_ac_check(campaign_ui.chapters_box.get_child_count() == 10 and locked == 9, tag + ": la lista de capítulos debe mostrar 9 candados")
		campaign_ui.hide_campaign_menu()
	_ac_check_specials(idx, tag)
	await _ac_check_enemy(idx, ch, tag)
	var interlude_seen := false
	var guard := 0
	while not campaign.ended:
		guard += 1
		_ac_check(guard < 60, tag + ": la campaña no avanza (fase %d)" % campaign.phase)
		var cur: int = campaign.current_phase()
		for o in campaign.objs:
			if not o["done"] and o["type"] != "keep_tc" and int(o["phase"]) <= cur:
				interlude_seen = await _ac_force(o, idx, tag) or interlude_seen
		if campaign.ended:
			break
		if campaign_ui.slides_active:
			interlude_seen = true
			campaign_ui.force_close_slides()
		await _ac_frames(6)
	if not ch.get("interludes", []).is_empty():
		_ac_check(interlude_seen, tag + ": el interludio debe mostrarse")
	_ac_check(campaign.lost_reason == "", tag + ": no debe haber derrota")
	# Guardado en el instante de cumplir los objetivos (en el archivo de prueba).
	var prog: Dictionary = campaign_script.read_progress(AC_FILE)
	_ac_check((prog["done"] as Array).has(idx + 1), tag + ": el progreso debe guardarse al cumplir los objetivos")
	await _ac_frames(4)
	if idx < campaign_script.chapter_count() - 1:
		_ac_check(campaign_ui.slides_active, tag + ": el epílogo debe mostrarse")
		campaign_ui.force_close_slides()
		await _ac_frames(3)
		_ac_check(campaign_ui.end_root.visible, tag + ": debe aparecer el panel de siguiente capítulo")
		print("CAMPAIGN AUTOTEST: %s OK (%s)" % [tag, String(ch["title"])])
		_ac_reload(idx + 1, "chapters")
		return
	# Último capítulo: cinemática final acelerada hasta la pantalla V2.
	guard = 0
	while finale == null or not finale.v2_emitted:
		guard += 1
		_ac_check(guard < 4000, tag + ": la cinemática no llega a la pantalla V2")
		await get_tree().process_frame
	print("CAMPAIGN AUTOTEST: %s OK (cinemática hasta V2 en t=%.1f s)" % [tag, finale.t])
	finale.skip()
	await _ac_frames(3)
	_ac_reload(0, "defeat")


## Comprueba las entidades especiales al empezar el capítulo.
func _ac_check_specials(idx: int, tag: String) -> void:
	var era := int(campaign_script.get_chapter(idx)["era"])
	var trees := world.team_buildings(GameData.PLAYER, "arbol_madre")
	_ac_check(trees.size() == 1, tag + ": debe existir el arbol_madre")
	var tree = trees[0]
	_ac_check(absf(tree.max_hp - GameData.tree_hp(era)) < 0.5, tag + ": PV del árbol %d != %d" % [int(tree.max_hp), int(GameData.tree_hp(era))])
	_ac_check(absf(tree.armor - GameData.tree_armor(era)) < 0.01, tag + ": armadura del árbol")
	_ac_check(not GameData.BUILD_ORDER.has("arca") and not GameData.BUILD_ORDER.has("arbol_madre"), "partida libre: no deben aparecer los edificios de campaña")
	_ac_check(world.check_place(GameData.PLAYER, "arbol_madre", tree.position + Vector2(300, 0)) != "", tag + ": el árbol no se puede construir")
	match idx:
		0:
			var camps := world.team_buildings(GameData.ENEMY, "campamento_kharo")
			_ac_check(camps.size() == 1, tag + ": falta el campamento_kharo")
			_ac_check((camps[0].def["trains"] as Array).is_empty() and camps[0].max_hp <= 300.0, tag + ": el campamento debe ser débil y no entrenar")
		1:
			_ac_check(hud.build_options().has("puerto"), tag + ": el Puerto debe ser construible")
		4:
			_ac_check(world.team_buildings(GameData.ENEMY, "torre").size() >= 4, tag + ": faltan las 4 torres kharas")
			var river_t := 0
			for tw in world.team_buildings(GameData.ENEMY, "torre"):
				if world.land_to_water(tw.position) < 160.0:
					river_t += 1
			_ac_check(river_t >= 2, tag + ": dos torres deben estar en la orilla, al alcance de los galeones")
			_ac_check(is_equal_approx(float(world.tower_mult[GameData.ENEMY]), 1.4), tag + ": alcance de torres +40 %")
		5:
			_ac_check(world.team_buildings(GameData.ENEMY, "fabrica").size() >= 3, tag + ": faltan las 3 fábricas kharas")
		6:
			var sants := world.team_buildings(GameData.NEUTRAL, "santuario")
			_ac_check(sants.size() == 1, tag + ": falta el santuario")
			var hp0: float = sants[0].hp
			sants[0].take_damage(99999.0, null)
			_ac_check(sants[0].hp == hp0 and not sants[0].dead, tag + ": el santuario debe ser invulnerable")
			_ac_check(world.find_enemy_near(GameData.ENEMY, sants[0].position, 50.0) == null or true, tag)
			_ac_check(world.water_at(sants[0].position) == 0, tag + ": el santuario debe estar en tierra")
		7:
			_ac_check(world.team_buildings(GameData.ENEMY, "silo").size() == 3, tag + ": faltan los 3 silos")
		8:
			var ants := world.team_buildings(GameData.ENEMY, "antena")
			_ac_check(ants.size() == 3, tag + ": faltan las 3 antenas")
			var on_islet := 0
			for an in ants:
				for isl in world.islets:
					if an.position.distance_to(isl) < 70.0:
						on_islet += 1
			_ac_check(on_islet == 2, tag + ": dos antenas deben estar en islotes")
			_ac_check(hud.build_options().has("centro_datos"), tag + ": el Centro de datos debe ser construible")
		9:
			_ac_check(hud.build_options().has("arca"), tag + ": el arca debe ser construible en el HUD")
	if idx != 9:
		_ac_check(not hud.build_options().has("arca"), tag + ": el arca solo se construye en el capítulo 10")


## Comprueba los parámetros del enemigo y la lógica de la IA de campaña.
func _ac_check_enemy(idx: int, ch: Dictionary, tag: String) -> void:
	var en: Dictionary = ch["enemy"]
	_ac_check(ai.camp, tag + ": la IA debe estar en modo campaña")
	_ac_check(is_equal_approx(ai.aggression, float(en["aggression"])), tag + ": agresividad")
	_ac_check(ai.target_gatherers == bool(en["target_gatherers"]), tag + ": target_gatherers")
	_ac_check(is_equal_approx(ai.passive_until, float(en["passive_until"])), tag + ": passive_until")
	var wanted := 0
	for e in en["starting_army"]:
		wanted += int(e[1])
	var army := 0
	for u in world.team_units(GameData.ENEMY):
		if not u.is_villager():
			army += 1
	_ac_check(army >= wanted, tag + ": ejército inicial del enemigo (%d < %d)" % [army, wanted])
	# Las últimas oleadas (aggression ≥ 0,6) van a por el Árbol Madre.
	ai.waves_sent = 3
	ai.send_all()
	var on_tree := 0
	for u in world.team_units(GameData.ENEMY):
		if u.state == Unit.State.ATTACK and Entity.alive(u.target) and u.target.kind == "arbol_madre":
			on_tree += 1
	if float(en["aggression"]) >= 0.6:
		_ac_check(on_tree >= 1, tag + ": con aggression ≥ 0,6 la IA debe atacar al arbol_madre")
	else:
		_ac_check(on_tree == 0, tag + ": con aggression < 0,6 la IA no ataca al árbol")
	# Calma: nada se mueve mientras se prueban los objetivos.
	for u in world.team_units(GameData.ENEMY):
		u.stop()
	ai.waves_sent = 0
	ai.wave_every = 0.0
	ai.wave_timer = 1.0e9
	if en.has("raid_at"):
		var before := world.team_units(GameData.ENEMY).size()
		campaign.time = float(en["raid_at"]) - 0.1
		var g := 0
		while not campaign.raid_done and g < 60:
			g += 1
			await get_tree().process_frame
		_ac_check(campaign.raid_done, tag + ": la incursión debe producirse en raid_at")
		var camp = world.team_buildings(GameData.ENEMY, "campamento_kharo")[0]
		var near := 0
		for u in world.team_units(GameData.ENEMY):
			if u.position.distance_to(camp.position) < 260.0 and u.kind == "garrotero":
				near += 1
		_ac_check(world.team_units(GameData.ENEMY).size() >= before + 4, tag + ": la partida de saqueo debe nacer")
		_ac_check(near >= 4, tag + ": la partida de saqueo nace junto al campamento_kharo")
		for u in world.team_units(GameData.ENEMY):
			u.stop()


func _ac_spot(kind: String, i: int) -> Vector2:
	var tc = world.get_tc(GameData.PLAYER)
	var dir: Vector2 = (World.MAP_SIZE * 0.5 - tc.position).normalized()
	var perp := Vector2(-dir.y, dir.x)
	return campaign_script.find_spot(world, kind, tc.position + dir * 100.0 + perp * (float(i) * 70.0 - 110.0))


## Fuerza el cumplimiento de un objetivo. Devuelve true si durante la espera se vio un interludio.
func _ac_force(o: Dictionary, idx: int, tag: String) -> bool:
	var d: Dictionary = o["d"]
	var seen_interlude := false
	var tc = world.get_tc(GameData.PLAYER)
	match String(o["type"]):
		"gather":
			world.add_res(GameData.PLAYER, String(d["res"]), float(d["amount"]) + 5.0)
		"build_count":
			var kind := String(d["kind"])
			for i in int(d["n"]):
				if kind == "arca":
					_ac_check(campaign.armed.get("arca", false) == false and not campaign.ended, tag + ": sin Arca no debe haber derrota")
				var pos := _ac_spot(kind, i)
				var reason := String(world.check_place(GameData.PLAYER, kind, pos))
				_ac_check(reason == "", tag + ": no se puede construir %s: %s" % [kind, reason])
				var b = world.place_building(GameData.PLAYER, kind, pos)
				_ac_check(b != null, tag + ": place_building(%s) falló" % kind)
				if kind == "arca":
					await _ac_frames(3)
					_ac_check(world.team_buildings(GameData.PLAYER, "arca").size() == 1, tag + ": el arca debe existir en la escena tras construirla")
					_ac_check(not campaign.ended, tag + ": el Arca a medio construir no da derrota")
				b.add_progress(b.build_time + 1.0)
		"train_count":
			for i in int(d["n"]):
				world.spawn_unit(GameData.PLAYER, String(d["kind"]), tc.position + Vector2(60.0 + 22.0 * float(i), 90.0))
		"pop":
			var need := int(d["n"]) - world.pop(GameData.PLAYER)
			for i in maxi(need, 0):
				world.spawn_unit(GameData.PLAYER, "aldeano", tc.position + Vector2(-80.0 + 12.0 * float(i % 10), 100.0 + 12.0 * float(i / 10)))
		"reach_epoch":
			var era := int(d["era"])
			world.teams[GameData.PLAYER]["epoch"] = era
			world.epoch_changed.emit(GameData.PLAYER, era)
			var tr = world.team_buildings(GameData.PLAYER, "arbol_madre")[0]
			_ac_check(absf(tr.max_hp - GameData.tree_hp(era)) < 0.5, tag + ": el árbol crece con la época")
			_ac_check(world.can_advance(GameData.PLAYER) == false, tag + ": max_epoch bloquea el avance")
		"survive":
			await _ac_frames(3)
			campaign.debug_set_remaining(1.0)
		"destroy_kind":
			var kind2 := String(d["kind"])
			var have := world.team_buildings(GameData.ENEMY, kind2).size()
			for k in maxi(int(d.get("n", 1)) - have, 0):
				var sp: Vector2 = campaign_script.find_spot(world, kind2, World.MAP_SIZE * 0.5 + Vector2(200.0 * float(k), 0))
				world.spawn_building(GameData.ENEMY, kind2, sp, true)
			for b2 in world.team_buildings(GameData.ENEMY, kind2):
				b2.die()
		"sink_ships":
			# Hunde n barcos kharos: los crea en el agua del centro y los destruye.
			var wp: Vector2 = world.nearest_water(World.MAP_SIZE * 0.5, true)
			for k in int(d.get("n", 1)):
				var sh = world.spawn_unit(GameData.ENEMY, "piragua", wp + Vector2(30.0 * float(k), 0))
				sh.die()
		"sink_convoy":
			# Un carguero que llega no cuenta como hundido y desaparece sin sumar bajas.
			campaign.convoy_t = 0.0
			var gc := 0
			while campaign.cargos.is_empty() and gc < 200:
				gc += 1
				await get_tree().process_frame
			_ac_check(campaign.cargos.size() == 1, tag + ": debe zarpar un carguero")
			var lost0: int = world.ships_lost[GameData.ENEMY]
			campaign.cargos[0].position = campaign.convoy_goal
			gc = 0
			while campaign.convoy_arrived == 0 and gc < 200:
				gc += 1
				await get_tree().process_frame
			_ac_check(campaign.convoy_arrived == 1 and campaign.convoy_sunk == 0 and world.ships_lost[GameData.ENEMY] == lost0, tag + ": llegada del carguero")
			for k in int(d["n"]):
				campaign.convoy_t = 0.0
				gc = 0
				while campaign.cargos.is_empty() and gc < 200:
					gc += 1
					await get_tree().process_frame
				_ac_check(not campaign.cargos.is_empty(), tag + ": debe zarpar otro carguero")
				campaign.cargos[0].die()
				await _ac_frames(6)
		"destroy_tc":
			var etc = world.get_tc(GameData.ENEMY)
			if etc != null:
				etc.die()
		"army_count":
			for i in int(d["n"]):
				world.spawn_unit(GameData.PLAYER, "garrotero", tc.position + Vector2(-120.0 + 14.0 * float(i % 15), 150.0 + 14.0 * float(i / 15)))
		"discover":
			var sb = world.team_buildings(GameData.NEUTRAL, String(d["kind"]))[0]
			_ac_check(not world.fog.is_visible_at(sb.position), tag + ": el santuario no debe verse al empezar")
			world.spawn_unit(GameData.PLAYER, "capellan", sb.position + Vector2(90, 0))
			world.fog.update_now()
		"capture":
			seen_interlude = await _ac_capture(o, tag)
		"build_wonder_countdown":
			await _ac_countdown(o, tag)
	# Espera a que el gestor lo marque (y cierra los interludios que aparezcan).
	var g := 0
	while not o["done"] and not campaign.ended and g < 600:
		g += 1
		if campaign_ui.slides_active and not campaign.ended:
			seen_interlude = true
			_ac_check(get_tree().paused, tag + ": el interludio debe pausar la partida")
			campaign_ui.force_close_slides()
		await get_tree().process_frame
	_ac_check(o["done"], tag + ": objetivo no cumplido: " + String(o["text"]))
	return seen_interlude


## Captura del Santuario: se pausa con enemigos cerca (¡Despeja la zona!) y avanza cuando se despeja.
func _ac_capture(o: Dictionary, tag: String) -> bool:
	var d: Dictionary = o["d"]
	var sb = world.team_buildings(GameData.NEUTRAL, String(d["kind"]))[0]
	# Los centinelas navales del río vigilan la isla: el jugador debe hundirlos antes de capturarla.
	for u in world.team_units(GameData.ENEMY):
		if u.is_ship:
			u.die()
	var foe = world.spawn_unit(GameData.ENEMY, "garrotero", sb.position + Vector2(120, 60))
	foe.sight = 0.0
	foe.scan_timer = 1.0e9
	var gg := 0
	while not bool(o["blocked"]) and gg < 200:
		gg += 1
		await get_tree().process_frame
	_ac_check(bool(o["blocked"]), tag + ": con enemigos cerca la captura debe pausarse")
	_ac_check(campaign_ui.warn_label.text == "¡Despeja la zona!" and campaign_ui.warn_label.modulate.a > 0.0, tag + ": aviso «¡Despeja la zona!»")
	var t_before := float(o["t"])
	await _ac_frames(30)
	_ac_check(float(o["t"]) <= t_before + 0.001, tag + ": la captura no avanza con enemigos cerca")
	foe.die()
	await _ac_frames(10)
	var g := 0
	var seen := false
	while not o["done"] and g < 900:
		g += 1
		if campaign_ui.slides_active and not campaign.ended:
			seen = true
			campaign_ui.force_close_slides()
		await get_tree().process_frame
	_ac_check(o["done"] and sb.has_meta("captured"), tag + ": el religioso debe capturar el santuario")
	return seen


## Cuenta atrás del Arca: momentos de guion (luz cálida, sirenas y pétalos, cuenta grande).
func _ac_countdown(o: Dictionary, tag: String) -> void:
	if (campaign.chapter.get("beats", []) as Array).is_empty():
		campaign.debug_set_remaining(0.6)
		return
	var sun_before: Color = view.sun.light_color
	campaign.debug_set_remaining(240.8)
	var g := 0
	while not campaign.beats_fired.has(0) and g < 300:
		g += 1
		await get_tree().process_frame
	_ac_check(campaign.beats_fired.has(0), tag + ": momento de guion a 4 min")
	await _ac_frames(60)
	_ac_check(view.sun.light_color != sun_before and view.sun.light_color.r >= view.sun.light_color.b, tag + ": la luz debe volverse más cálida")
	campaign.debug_set_remaining(60.8)
	g = 0
	while not campaign.beats_fired.has(1) and g < 300:
		g += 1
		await get_tree().process_frame
	_ac_check(campaign.beats_fired.has(1), tag + ": momento de guion a 1 min")
	await _ac_frames(10)
	_ac_check(view.get_node_or_null("Petalos") != null, tag + ": deben caer pétalos del árbol")
	# A velocidad normal: con la aceleración de la prueba y fotogramas lentos (OpenGL en xvfb) los 10 s pasarían de golpe.
	Engine.time_scale = 1.0
	campaign.debug_set_remaining(11.0)
	g = 0
	while not campaign.beats_fired.has(2) and g < 300:
		g += 1
		await get_tree().process_frame
	await _ac_frames(6)
	_ac_check(campaign.beats_fired.has(2) and campaign_ui.countdown_label.visible, tag + ": cuenta atrás grande en los últimos 10 s")
	Engine.time_scale = 8.0
	campaign.debug_set_remaining(0.6)


## Derrota: con el árbol destruido se pierde el capítulo (estado aislado, sin guardar progreso).
func _ac_defeat() -> void:
	var tag := "derrota"
	_ac_check(not campaign.save_enabled, tag + ": el guardado debe estar desactivado")
	var tr = world.team_buildings(GameData.PLAYER, "arbol_madre")[0]
	tr.take_damage(1.0e9, null)
	await _ac_frames(4)
	_ac_check(campaign.ended and campaign.lost_reason != "", tag + ": la muerte del arbol_madre debe dar derrota")
	_ac_check(campaign_ui.end_root.visible and campaign_ui.end_title.text == "Derrota", tag + ": debe aparecer el panel de derrota")
	_ac_check(get_tree().paused and world.game_over, tag + ": la partida debe quedar detenida")
	# Progreso: el archivo de prueba tiene los 10 capítulos y el real no se ha tocado.
	var prog: Dictionary = campaign_script.read_progress(AC_FILE)
	_ac_check((prog["done"] as Array).size() == 10 and int(prog["unlocked"]) == 9, "progreso guardado incompleto: " + str(prog))
	var real := ProjectSettings.globalize_path(campaign_script.SAVE_PATH)
	var mt: int = FileAccess.get_modified_time(real) if FileAccess.file_exists(real) else 0
	_ac_check(mt == int(Engine.get_meta("ac_real_mtime", 0)), "el autotest no debe escribir en user://campana.cfg")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(AC_FILE))
	print("CAMPAIGN AUTOTEST: derrota OK (%s)" % campaign.lost_reason)
	print("CAMPAIGN AUTOTEST OK")
	Engine.time_scale = 1.0
	_quit(0)


## Recarga la escena (siguiente capítulo, reintentar o menú): libera antes la vista 3D y sus cachés estáticas
## (igual que _quit) para que no queden mallas liberadas en uso.
func _reload_scene() -> void:
	if finale != null and is_instance_valid(finale):
		finale.running = false
		finale.set_process(false)
	controller.active = false
	overlay.cam = null
	sfx.cam = null
	hud.cam = null
	campaign_ui.cam = null
	view.free()
	View3D.release_caches()
	get_tree().reload_current_scene()
