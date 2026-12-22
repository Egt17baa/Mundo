class_name Sfx
extends Node
## Sonido generado por código (sin archivos de audio): efectos y música de fondo.
## Los efectos del mundo solo suenan si ocurren en pantalla y fuera de la niebla.

const RATE := 22050
const MUSIC_RATE := 16000
const SETTINGS_PATH := "user://ajustes.cfg"
const MUSIC_DB := -9.0
const COOLDOWN := {
	"chop": 0.12, "mine": 0.12, "gather": 0.3, "hammer": 0.15, "hit": 0.06, "bow": 0.08,
	"death": 0.08, "select": 0.05, "ack": 0.1, "click": 0.04, "boom": 0.1, "catapult": 0.15,
	"shot": 0.05, "cannon": 0.12, "club": 0.06, "clang_bronze": 0.06, "clang": 0.06, "sabre": 0.06,
	"sling": 0.08, "crossbow": 0.08, "musket": 0.08, "rifle": 0.06, "rifle_bolt": 0.06, "mg": 0.05,
	"assault": 0.05, "rocket": 0.1, "tank_gun": 0.12, "tank_gun2": 0.12, "fieldgun": 0.12,
	"howitzer": 0.15, "missile": 0.15, "smartrifle": 0.07, "laser": 0.06, "plasma": 0.14, "rail": 0.2,
	"swarm": 0.3, "guided": 0.15, "rotor_gun": 0.25, "jet_gun": 0.18, "bomb_drop": 0.4, "drone_buzz": 1.6, "walker_step": 0.45,
	"collapse": 0.2, "alert": 1.0, "error": 0.2,
}
# Formas de onda
const SINE := 0
const SQUARE := 1
const TRIANGLE := 2
const SAW := 3

var sounds := {}
var players: Array = []
var music_player: AudioStreamPlayer
var music_cache := {}
var music_task := -1
var task_era := -1
var task_result: AudioStreamWAV
var wanted_era := 0
var playing_era := -1
var fade_tween: Tween
var last_play := {}
var sound_on := true
var music_on := true
var world
var cam: RtsCamera
var _amb_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	music_player = AudioStreamPlayer.new()
	music_player.volume_db = MUSIC_DB
	add_child(music_player)
	_generate_effects()


func _process(delta: float) -> void:
	_ambient(delta)
	# Termina la generación en segundo plano
	if music_task >= 0 and WorkerThreadPool.is_task_completed(music_task):
		WorkerThreadPool.wait_for_task_completion(music_task)
		music_task = -1
		music_cache[task_era] = task_result
		task_result = null
	# Pide la música de la época que toca si aún no existe
	if music_task < 0 and not music_cache.has(wanted_era):
		task_era = wanted_era
		music_task = WorkerThreadPool.add_task(_generate_music.bind(task_era))
	# Cambia de pista con un fundido
	if playing_era != wanted_era and music_cache.has(wanted_era):
		_switch_music(wanted_era)


## Ambientes de las máquinas nuevas: zumbido de los drones y pisadas del coloso al moverse en pantalla.
func _ambient(delta: float) -> void:
	_amb_t -= delta
	if _amb_t > 0.0 or not sound_on or world == null or not is_instance_valid(world) or cam == null:
		return
	_amb_t = 0.5
	for u in world.units:
		if not u.dead and u.is_walking:
			if u.kind == "dron" or u.kind == "enjambre":
				play_at("drone_buzz", u.position)
			elif u.kind == "coloso":
				play_at("walker_step", u.position)


func _exit_tree() -> void:
	if music_task >= 0:
		WorkerThreadPool.wait_for_task_completion(music_task)
		music_task = -1


## Cambia la música a la de la época indicada (se genera la primera vez).
func set_music_era(era: int) -> void:
	wanted_era = clampi(era, 0, MUSIC_STYLES.size() - 1)


func _switch_music(era: int) -> void:
	playing_era = era
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	fade_tween = create_tween()
	if music_player.playing:
		fade_tween.tween_property(music_player, "volume_db", -40.0, 1.2)
	fade_tween.tween_callback(_start_track.bind(era))
	fade_tween.tween_property(music_player, "volume_db", MUSIC_DB, 1.5)


func _start_track(era: int) -> void:
	music_player.stream = music_cache[era]
	music_player.volume_db = -40.0
	if music_on:
		music_player.play()


# ---------------------------------------------------------------- Reproducción

func play(sound_name: String, vol_db: float = 0.0) -> void:
	if not sound_on or not sounds.has(sound_name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var cd: float = COOLDOWN.get(sound_name, 0.03)
	if now - float(last_play.get(sound_name, -10.0)) < cd:
		return
	last_play[sound_name] = now
	for p in players:
		if not p.playing:
			p.stream = sounds[sound_name]
			p.volume_db = vol_db
			p.pitch_scale = randf_range(0.94, 1.06)
			p.play()
			return


## Sonido situado en el mundo: solo si se ve en pantalla y no está bajo la niebla.
func play_at(sound_name: String, pos: Vector2) -> void:
	if not sound_on or cam == null or world == null:
		return
	if world.fog != null and not world.fog.is_visible_at(pos):
		return
	if not cam.is_on_screen(pos, 60.0):
		return
	play(sound_name, clampf(-5.0 + (cam.zoom - 1.0) * 5.0, -14.0, 0.0))


func set_sound(on: bool) -> void:
	sound_on = on
	_save_settings()


func set_music(on: bool) -> void:
	music_on = on
	if on and music_player.stream != null:
		music_player.volume_db = MUSIC_DB
		music_player.play()
	else:
		music_player.stop()
	_save_settings()


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		sound_on = bool(cfg.get_value("audio", "sonido", true))
		music_on = bool(cfg.get_value("audio", "musica", true))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "sonido", sound_on)
	cfg.set_value("audio", "musica", music_on)
	cfg.save(SETTINGS_PATH)


# ---------------------------------------------------------------- Síntesis

## Genera un sonido: barrido de frecuencia f0→f1, mezcla de ruido filtrado y envolvente.
func _synth(dur: float, f0: float, f1: float, wave: int, noise_mix: float, bright: float,
		attack: float, decay_pow: float, vol: float, rate: int = RATE, rng: RandomNumberGenerator = null) -> PackedFloat32Array:
	var n := int(dur * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var lp := 0.0
	for i in n:
		var t := float(i) / float(n)
		var f := lerpf(f0, f1, t)
		phase = fmod(phase + f / float(rate), 1.0)
		var s := 0.0
		if wave == SINE:
			s = sin(phase * TAU)
		elif wave == SQUARE:
			s = 1.0 if phase < 0.5 else -1.0
		elif wave == TRIANGLE:
			s = 4.0 * absf(phase - 0.5) - 1.0
		else:
			s = 2.0 * phase - 1.0
		if noise_mix > 0.0:
			var nz := (rng.randf() if rng != null else randf()) * 2.0 - 1.0
			lp += (nz - lp) * bright
			s = s * (1.0 - noise_mix) + lp * noise_mix * 1.6
		var env := 1.0
		var tt := t * dur
		if attack > 0.0 and tt < attack:
			env = tt / attack
		env *= pow(1.0 - t, decay_pow)
		buf[i] = s * env * vol
	return buf


## Suma b dentro de a a partir de offset segundos (alarga a si hace falta).
func _mix(a: PackedFloat32Array, b: PackedFloat32Array, offset: float, rate: int = RATE) -> PackedFloat32Array:
	var start := int(offset * rate)
	if a.size() < start + b.size():
		a.resize(start + b.size())
	for i in b.size():
		a[start + i] += b[i]
	return a


func _notes(freqs: Array, step: float, note_dur: float, wave: int, vol: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in freqs.size():
		var f: float = freqs[i]
		out = _mix(out, _synth(note_dur, f, f, wave, 0.0, 0.0, 0.01, 1.5, vol), step * i)
	return out


func _to_wav(buf: PackedFloat32Array, rate: int = RATE, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w


func _generate_effects() -> void:
	sounds["click"] = _to_wav(_synth(0.04, 1300, 900, SINE, 0.0, 0.0, 0.002, 2.0, 0.3))
	sounds["select"] = _to_wav(_synth(0.08, 620, 880, TRIANGLE, 0.0, 0.0, 0.005, 1.5, 0.3))
	sounds["ack"] = _to_wav(_notes([523.0, 784.0], 0.06, 0.08, TRIANGLE, 0.28))
	sounds["error"] = _to_wav(_synth(0.2, 220, 170, SQUARE, 0.0, 0.0, 0.005, 1.0, 0.13))
	sounds["chop"] = _to_wav(_mix(_synth(0.09, 0, 0, SINE, 1.0, 0.55, 0.002, 3.0, 0.45),
		_synth(0.07, 200, 120, SINE, 0.0, 0.0, 0.002, 2.0, 0.4), 0.0))
	sounds["mine"] = _to_wav(_mix(_synth(0.14, 1500, 1350, TRIANGLE, 0.0, 0.0, 0.001, 3.0, 0.25),
		_synth(0.04, 0, 0, SINE, 1.0, 0.9, 0.001, 2.0, 0.35), 0.0))
	sounds["gather"] = _to_wav(_synth(0.12, 0, 0, SINE, 1.0, 0.12, 0.02, 1.5, 0.3))
	sounds["hammer"] = _to_wav(_mix(_synth(0.07, 320, 200, SINE, 0.0, 0.0, 0.001, 2.5, 0.4),
		_synth(0.05, 0, 0, SINE, 1.0, 0.6, 0.001, 2.0, 0.3), 0.0))
	sounds["hit"] = _to_wav(_mix(_synth(0.09, 0, 0, SINE, 1.0, 0.45, 0.001, 2.5, 0.4),
		_synth(0.08, 150, 80, SQUARE, 0.0, 0.0, 0.001, 2.0, 0.15), 0.0))
	sounds["bow"] = _to_wav(_mix(_synth(0.16, 0, 0, SINE, 1.0, 0.85, 0.03, 2.0, 0.22),
		_synth(0.08, 900, 400, TRIANGLE, 0.0, 0.0, 0.001, 2.0, 0.12), 0.0))
	sounds["catapult"] = _to_wav(_mix(_synth(0.35, 110, 50, SINE, 0.0, 0.0, 0.005, 2.0, 0.5),
		_synth(0.2, 0, 0, SINE, 1.0, 0.3, 0.01, 2.0, 0.3), 0.0))
	sounds["shot"] = _to_wav(_mix(_synth(0.14, 0, 0, SINE, 1.0, 0.85, 0.001, 4.0, 0.5),
		_synth(0.07, 160, 60, SINE, 0.0, 0.0, 0.001, 2.0, 0.35), 0.0))
	sounds["cannon"] = _to_wav(_mix(_synth(0.45, 0, 0, SINE, 1.0, 0.35, 0.001, 2.0, 0.55),
		_synth(0.35, 100, 38, SINE, 0.0, 0.0, 0.001, 1.6, 0.55), 0.0))
	sounds["boom"] = _to_wav(_mix(_synth(0.6, 0, 0, SINE, 1.0, 0.22, 0.002, 1.5, 0.55),
		_synth(0.5, 80, 35, SINE, 0.0, 0.0, 0.002, 1.5, 0.5), 0.0))
	sounds["death"] = _to_wav(_mix(_synth(0.25, 320, 110, SAW, 0.0, 0.0, 0.005, 1.5, 0.12),
		_synth(0.12, 0, 0, SINE, 1.0, 0.4, 0.001, 2.0, 0.25), 0.0))
	sounds["collapse"] = _to_wav(_mix(_synth(0.9, 0, 0, SINE, 1.0, 0.18, 0.01, 1.2, 0.55),
		_synth(0.7, 70, 30, SINE, 0.0, 0.0, 0.01, 1.5, 0.4), 0.0))
	sounds["ready"] = _to_wav(_notes([523.0, 659.0], 0.09, 0.14, TRIANGLE, 0.28))
	sounds["complete"] = _to_wav(_notes([392.0, 523.0, 659.0], 0.1, 0.22, TRIANGLE, 0.28))
	var fan := _notes([392.0, 523.0, 659.0, 784.0], 0.16, 0.25, SQUARE, 0.1)
	for f in [523.0, 659.0, 784.0]:
		fan = _mix(fan, _synth(0.9, f, f, TRIANGLE, 0.0, 0.0, 0.01, 1.2, 0.18), 0.64)
	sounds["fanfare"] = _to_wav(fan)
	sounds["alert"] = _to_wav(_notes([880.0, 660.0, 880.0, 660.0], 0.13, 0.12, SQUARE, 0.12))
	var win := _notes([523.0, 659.0, 784.0, 1047.0], 0.14, 0.3, TRIANGLE, 0.25)
	for f2 in [523.0, 659.0, 784.0, 1047.0]:
		win = _mix(win, _synth(1.4, f2, f2, TRIANGLE, 0.0, 0.0, 0.02, 1.2, 0.14), 0.56)
	sounds["victory"] = _to_wav(win)
	_generate_era_effects()
	sounds["defeat"] = _to_wav(_notes([392.0, 311.0, 262.0, 196.0], 0.3, 0.6, TRIANGLE, 0.25))


# ---------------------------------------------------------------- Cinemática final y momentos de guion

var finale_ready := false
var _loops := {}


## Genera (una sola vez) los sonidos de la sirena y de la cinemática final: sirena, rugido del Arca,
## explosión, caída a tono menor y los acordes sostenidos (mayor → menor → una sola nota).
func ensure_finale_audio() -> void:
	if finale_ready:
		return
	finale_ready = true
	# Sirena: barrido arriba y abajo.
	var up := _synth(0.8, 520, 880, TRIANGLE, 0.0, 0.0, 0.05, 0.0, 0.3)
	var down := _synth(0.8, 880, 520, TRIANGLE, 0.0, 0.0, 0.0, 0.5, 0.3)
	sounds["siren"] = _to_wav(_mix(up, down, 0.8))
	# Rugido de motores: ruido grave sostenido con un zumbido de 45 Hz.
	var roar := _synth(6.0, 0, 0, SINE, 1.0, 0.07, 0.4, 0.5, 0.7)
	roar = _mix(roar, _synth(6.0, 48, 40, SINE, 0.0, 0.0, 0.3, 0.4, 0.5), 0.0)
	roar = _mix(roar, _synth(6.0, 0, 0, SINE, 1.0, 0.35, 0.5, 1.0, 0.18), 0.0)
	sounds["f_roar"] = _to_wav(roar)
	# Estruendo grave del impacto.
	var boom := _synth(3.6, 0, 0, SINE, 1.0, 0.1, 0.002, 1.3, 0.9)
	boom = _mix(boom, _synth(3.2, 70, 24, SINE, 0.0, 0.0, 0.002, 1.1, 0.8), 0.0)
	boom = _mix(boom, _synth(1.4, 0, 0, SINE, 1.0, 0.5, 0.001, 2.5, 0.5), 0.0)
	sounds["f_boom"] = _to_wav(boom)
	# Caída de tono: del acorde mayor a la nota grave.
	var fall := _synth(3.5, 440, 98, TRIANGLE, 0.0, 0.0, 0.05, 1.0, 0.3)
	fall = _mix(fall, _synth(3.5, 330, 73, SINE, 0.0, 0.0, 0.05, 1.0, 0.25), 0.0)
	sounds["f_fall"] = _to_wav(fall)
	# Silo: golpe seco y rechinar.
	sounds["f_silo"] = _to_wav(_mix(_synth(0.9, 0, 0, SINE, 1.0, 0.12, 0.02, 1.4, 0.45),
		_synth(0.6, 90, 55, SQUARE, 0.0, 0.0, 0.01, 1.5, 0.12), 0.0))
	# Lanzamiento de misil.
	sounds["f_missile"] = _to_wav(_mix(_synth(1.4, 0, 0, SINE, 1.0, 0.3, 0.1, 1.2, 0.4),
		_synth(1.2, 140, 700, SAW, 0.0, 0.0, 0.05, 1.3, 0.06), 0.0))
	# Acordes sostenidos con ciclos enteros en 4 s (bucle perfecto).
	var rate := 8000
	var major := PackedFloat32Array()
	for f in [110.0, 220.0, 165.0, 275.0, 330.0]:
		major = _mix(major, _voice(4.0, f, TRIANGLE, 0.0, 0.0, 0.16, 0.5, 0.0, rate), 0.0, rate)
	sounds["f_pad_major"] = _to_wav(major, rate, true)
	var minor := PackedFloat32Array()
	for f2 in [110.0, 220.0, 165.0, 264.0, 330.0]:
		minor = _mix(minor, _voice(4.0, f2, TRIANGLE, 0.0, 0.0, 0.16, 0.5, 0.0, rate), 0.0, rate)
	sounds["f_pad_minor"] = _to_wav(minor, rate, true)
	var note := _voice(4.0, 110.0, SINE, 0.0, 0.0, 0.34, 0.6, 0.0, rate)
	note = _mix(note, _voice(4.0, 55.0, SINE, 0.0, 0.0, 0.2, 0.6, 0.0, rate), 0.0, rate)
	sounds["f_note"] = _to_wav(note, rate, true)


## Reproduce un sonido una vez con su propio reproductor (para sonidos largos); se libera solo.
func play_oneshot(sound_name: String, vol_db: float = 0.0) -> void:
	if not sound_on or not sounds.has(sound_name):
		return
	var p := AudioStreamPlayer.new()
	p.stream = sounds[sound_name]
	p.volume_db = vol_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


## Bucle sostenido con nombre (acordes de la cinemática). El volumen se funde en `fade` segundos.
func loop_start(sound_name: String, vol_db: float, fade: float = 0.0) -> void:
	if not sounds.has(sound_name):
		return
	var p: AudioStreamPlayer = _loops.get(sound_name)
	if p == null or not is_instance_valid(p):
		p = AudioStreamPlayer.new()
		p.stream = sounds[sound_name]
		p.volume_db = -60.0 if fade > 0.0 else vol_db
		add_child(p)
		_loops[sound_name] = p
		if sound_on:
			p.play()
	loop_volume(sound_name, vol_db, fade)


func loop_volume(sound_name: String, vol_db: float, fade: float) -> void:
	var p: AudioStreamPlayer = _loops.get(sound_name)
	if p == null or not is_instance_valid(p):
		return
	if fade <= 0.0:
		p.volume_db = vol_db
	else:
		create_tween().tween_property(p, "volume_db", vol_db, fade)


func loop_stop(sound_name: String, fade: float = 0.5) -> void:
	var p: AudioStreamPlayer = _loops.get(sound_name)
	if p == null or not is_instance_valid(p):
		return
	_loops.erase(sound_name)
	var tw := create_tween()
	tw.tween_property(p, "volume_db", -60.0, maxf(fade, 0.01))
	tw.tween_callback(p.queue_free)


## Apaga la música de la época con un fundido.
func music_fade_out(fade: float = 1.5) -> void:
	if fade_tween != null and fade_tween.is_valid():
		fade_tween.kill()
	wanted_era = playing_era if playing_era >= 0 else wanted_era
	fade_tween = create_tween()
	fade_tween.tween_property(music_player, "volume_db", -60.0, fade)
	fade_tween.tween_callback(music_player.stop)


# ---------------------------------------------------------------- Efectos por época

func _generate_era_effects() -> void:
	# Cuerpo a cuerpo: garrote de madera, bronce, acero y sable
	sounds["club"] = _to_wav(_synth(0.13, 150, 70, SINE, 0.5, 0.25, 0.001, 3.0, 0.55))
	var cb := _synth(0.3, 620, 600, TRIANGLE, 0.0, 0.0, 0.001, 2.5, 0.18)
	cb = _mix(cb, _synth(0.25, 935, 920, TRIANGLE, 0.0, 0.0, 0.001, 2.8, 0.12), 0.0)
	cb = _mix(cb, _synth(0.03, 0, 0, SINE, 1.0, 0.9, 0.001, 2.0, 0.3), 0.0)
	sounds["clang_bronze"] = _to_wav(cb)
	var cs := _synth(0.35, 1150, 1140, TRIANGLE, 0.0, 0.0, 0.001, 2.2, 0.16)
	cs = _mix(cs, _synth(0.3, 1720, 1700, TRIANGLE, 0.0, 0.0, 0.001, 2.6, 0.1), 0.0)
	cs = _mix(cs, _synth(0.2, 2950, 2900, SINE, 0.0, 0.0, 0.001, 3.0, 0.06), 0.0)
	cs = _mix(cs, _synth(0.03, 0, 0, SINE, 1.0, 0.95, 0.001, 2.0, 0.3), 0.0)
	sounds["clang"] = _to_wav(cs)
	sounds["sabre"] = _to_wav(_mix(_synth(0.14, 0, 0, SINE, 1.0, 0.9, 0.05, 2.0, 0.25),
		_synth(0.18, 1900, 1850, TRIANGLE, 0.0, 0.0, 0.001, 3.0, 0.1), 0.08))
	# A distancia
	sounds["sling"] = _to_wav(_mix(_synth(0.2, 0, 0, SINE, 1.0, 0.45, 0.08, 1.5, 0.22),
		_synth(0.15, 500, 250, SINE, 0.0, 0.0, 0.05, 2.0, 0.08), 0.0))
	sounds["crossbow"] = _to_wav(_mix(_synth(0.09, 230, 120, SINE, 0.3, 0.5, 0.001, 2.5, 0.45),
		_synth(0.14, 310, 300, TRIANGLE, 0.0, 0.0, 0.001, 3.0, 0.15), 0.0))
	sounds["musket"] = _to_wav(_mix(_synth(0.55, 0, 0, SINE, 1.0, 0.45, 0.001, 2.2, 0.55),
		_synth(0.22, 120, 50, SINE, 0.0, 0.0, 0.001, 2.0, 0.45), 0.0))
	sounds["rifle"] = _to_wav(_mix(_synth(0.28, 0, 0, SINE, 1.0, 0.7, 0.001, 3.0, 0.5),
		_synth(0.09, 180, 70, SINE, 0.0, 0.0, 0.001, 2.0, 0.35), 0.0))
	var rb := _mix(_synth(0.22, 0, 0, SINE, 1.0, 0.9, 0.001, 4.0, 0.55),
		_synth(0.07, 200, 80, SINE, 0.0, 0.0, 0.001, 2.0, 0.3), 0.0)
	rb = _mix(rb, _synth(0.015, 2200, 2200, SQUARE, 0.0, 0.0, 0.001, 1.0, 0.08), 0.2)
	rb = _mix(rb, _synth(0.015, 1800, 1800, SQUARE, 0.0, 0.0, 0.001, 1.0, 0.08), 0.26)
	sounds["rifle_bolt"] = _to_wav(rb)
	var mg := PackedFloat32Array()
	for k in 3:
		mg = _mix(mg, _synth(0.06, 0, 0, SINE, 1.0, 0.85, 0.001, 4.0, 0.42), 0.07 * k)
		mg = _mix(mg, _synth(0.04, 150, 80, SINE, 0.0, 0.0, 0.001, 2.0, 0.2), 0.07 * k)
	sounds["mg"] = _to_wav(mg)
	sounds["assault"] = _to_wav(_mix(_synth(0.12, 0, 0, SINE, 1.0, 0.95, 0.001, 5.0, 0.5),
		_synth(0.35, 0, 0, SINE, 1.0, 0.3, 0.02, 2.0, 0.12), 0.05))
	# Armas pesadas
	var rk := _mix(_synth(0.35, 0, 0, SINE, 1.0, 0.6, 0.08, 1.5, 0.3), _synth(0.35, 200, 650, SAW, 0.0, 0.0, 0.05, 1.5, 0.05), 0.0)
	sounds["rocket"] = _to_wav(_mix(rk, _synth(0.12, 0, 0, SINE, 1.0, 0.7, 0.001, 3.0, 0.35), 0.0))
	sounds["tank_gun"] = _to_wav(_mix(_synth(0.6, 0, 0, SINE, 1.0, 0.3, 0.001, 1.8, 0.55),
		_synth(0.5, 80, 30, SINE, 0.0, 0.0, 0.001, 1.6, 0.6), 0.0))
	sounds["tank_gun2"] = _to_wav(_mix(_synth(0.45, 0, 0, SINE, 1.0, 0.5, 0.001, 2.5, 0.55),
		_synth(0.4, 120, 40, SINE, 0.0, 0.0, 0.001, 1.8, 0.55), 0.0))
	sounds["fieldgun"] = _to_wav(_mix(_synth(0.45, 0, 0, SINE, 1.0, 0.5, 0.001, 2.0, 0.55),
		_synth(0.35, 120, 45, SINE, 0.0, 0.0, 0.001, 1.8, 0.5), 0.0))
	sounds["howitzer"] = _to_wav(_mix(_synth(0.85, 0, 0, SINE, 1.0, 0.2, 0.001, 1.5, 0.55),
		_synth(0.7, 70, 28, SINE, 0.0, 0.0, 0.001, 1.5, 0.6), 0.0))
	sounds["missile"] = _to_wav(_mix(_synth(0.7, 0, 0, SINE, 1.0, 0.5, 0.05, 1.2, 0.35),
		_synth(0.6, 150, 900, SAW, 0.0, 0.0, 0.02, 1.2, 0.07), 0.0))
	_generate_future_effects()
	# Fanfarria distinta al llegar a cada época
	var fan_notes := [392.0, 523.25, 659.25, 783.99]
	for era in MUSIC_STYLES.size():
		var st: Dictionary = MUSIC_STYLES[era]
		var inst: String = st["lead"]
		var fb := PackedFloat32Array()
		if era == 8:
			# Digital: arpegio limpio que asciende y un acorde con pulso.
			for n in 8:
				var semis: int = [0, 4, 7, 11, 12, 16, 19, 23][n]
				fb = _mix(fb, _instrument("glass", 0.5, 523.25 * pow(2.0, float(semis) / 12.0), 0.22, RATE), 0.075 * n)
			for f4 in [261.63, 329.63, 392.0]:
				fb = _mix(fb, _instrument("soft", 1.3, f4, 0.14, RATE), 0.6)
			fb = _mix(fb, _drum("kick", RATE, null), 0.6)
			fb = _mix(fb, _drum("kick", RATE, null), 0.95)
		elif era == 9:
			# IA: coro sintético que se abre sobre el motivo del Árbol.
			var off := 0.0
			for note in TREE_MOTIF:
				fb = _mix(fb, _instrument("glass", 0.8, 440.0 * pow(2.0, float(note[0]) / 12.0), 0.2, RATE), off)
				off += 0.2 * float(note[1])
			for f5 in [110.0, 220.0, 261.63, 329.63]:
				fb = _mix(fb, _instrument("choir", 2.6, f5, 0.11, RATE), 0.3)
		elif era == 0:
			for d in 6:
				fb = _mix(fb, _drum("tom", RATE, null), 0.1 * d)
			fb = _mix(fb, _instrument("flute", 0.9, 440.0, 0.3, RATE), 0.6)
			fb = _mix(fb, _instrument("flute", 1.0, 587.33, 0.3, RATE), 1.0)
		else:
			var lead_inst := "horn" if era <= 3 else inst
			for n in fan_notes.size():
				fb = _mix(fb, _instrument(lead_inst, 0.3, float(fan_notes[n]) * (0.5 if era == 6 else 1.0) * 2.0 / 2.0, 0.32, RATE), 0.15 * n)
			for f3 in [523.25, 659.25, 783.99]:
				fb = _mix(fb, _instrument(lead_inst, 1.0, f3, 0.16, RATE), 0.62)
			if era >= 5:
				fb = _mix(fb, _drum("snare" if era < 7 else "kick", RATE, null), 0.62)
		sounds["fanfare%d" % era] = _to_wav(fb)


## Sonido de ataque según la unidad y su época.
static func attack_sound(u_kind: String, u_cls: String, tier: int, ranged: bool) -> String:
	match u_kind:
		"hondero":
			return "sling"
		"ballestero":
			return "crossbow"
		"ametrallador":
			return "mg"
		"operador":
			return "smartrifle"
		"androide":
			return "laser"
		"dron", "lanzacohetes", "portadrones":
			return "guided"
		"enjambre":
			return "swarm"
		"blindado_digital", "coloso":
			return "plasma"
		"riel", "leviatan":
			return "rail"
		"helicoptero":
			return "rotor_gun"
		"caza", "halcon":
			return "jet_gun"
		"bombardero", "espectro":
			return "bomb_drop"
		"nodriza":
			return "plasma"
	if tier >= 8:
		return "laser" if ranged else "clang"
	if u_cls == "siege":
		return ["catapult", "catapult", "catapult", "catapult", "cannon", "fieldgun", "howitzer", "missile"][clampi(tier, 0, 7)]
	if ranged:
		if u_cls == "cavalry":
			return "tank_gun" if tier <= 6 else "tank_gun2"
		if u_cls == "spear":
			return "rocket"
		return ["bow", "bow", "bow", "bow", "musket", "rifle", "rifle_bolt", "assault"][clampi(tier, 0, 7)]
	return ["club", "clang_bronze", "clang", "clang", "sabre", "sabre", "clang", "clang"][clampi(tier, 0, 7)]


## Disparos y ambientes de las épocas Digital e IA.
func _generate_future_effects() -> void:
	sounds["smartrifle"] = _to_wav(_mix(_synth(0.1, 0, 0, SINE, 1.0, 0.9, 0.001, 4.0, 0.45),
		_synth(0.12, 1500, 500, TRIANGLE, 0.0, 0.0, 0.001, 2.5, 0.18), 0.0))
	sounds["laser"] = _to_wav(_mix(_synth(0.16, 1900, 340, SAW, 0.0, 0.0, 0.001, 2.0, 0.13),
		_synth(0.14, 950, 170, SINE, 0.0, 0.0, 0.001, 2.0, 0.28), 0.0))
	var pl := _mix(_synth(0.45, 620, 70, SINE, 0.0, 0.0, 0.004, 1.6, 0.45), _synth(0.3, 0, 0, SINE, 1.0, 0.25, 0.001, 2.0, 0.35), 0.0)
	sounds["plasma"] = _to_wav(_mix(pl, _synth(0.25, 1300, 500, SQUARE, 0.0, 0.0, 0.002, 2.0, 0.05), 0.0))
	# Riel: carga que sube, chasquido seco y retumbo.
	var rl := _synth(0.18, 200, 2400, SAW, 0.0, 0.0, 0.1, 0.3, 0.07)
	rl = _mix(rl, _synth(0.12, 0, 0, SINE, 1.0, 0.95, 0.001, 4.0, 0.65), 0.17)
	rl = _mix(rl, _synth(0.7, 95, 28, SINE, 0.15, 0.2, 0.001, 1.5, 0.6), 0.18)
	sounds["rail"] = _to_wav(_mix(rl, _synth(0.4, 2900, 2500, SINE, 0.0, 0.0, 0.001, 2.0, 0.07), 0.18))
	var sw := PackedFloat32Array()
	for k in 5:
		sw = _mix(sw, _synth(0.09, 1400.0 + 180.0 * float(k % 3), 700, SQUARE, 0.2, 0.6, 0.005, 2.0, 0.08), 0.045 * k)
	sounds["swarm"] = _to_wav(sw)
	var gd := _mix(_synth(0.6, 0, 0, SINE, 1.0, 0.45, 0.05, 1.2, 0.32), _synth(0.55, 240, 1100, SAW, 0.0, 0.0, 0.02, 1.2, 0.05), 0.0)
	gd = _mix(gd, _synth(0.04, 1760, 1760, SINE, 0.0, 0.0, 0.002, 1.0, 0.2), 0.0)
	sounds["guided"] = _to_wav(_mix(gd, _synth(0.04, 2349, 2349, SINE, 0.0, 0.0, 0.002, 1.0, 0.2), 0.07))
	var bz := _synth(0.9, 176, 188, SAW, 0.12, 0.3, 0.25, 0.8, 0.07)
	sounds["drone_buzz"] = _to_wav(_mix(bz, _synth(0.9, 263, 252, SAW, 0.0, 0.0, 0.3, 0.8, 0.045), 0.0))
	var ws := _mix(_synth(0.2, 85, 40, SINE, 0.25, 0.15, 0.001, 2.0, 0.45), _synth(0.16, 300, 520, TRIANGLE, 0.0, 0.0, 0.03, 1.5, 0.07), 0.08)
	sounds["walker_step"] = _to_wav(ws)
	# Aviación: ráfaga grave sobre el batido del rotor, cañón rápido de reactor y silbido de bomba.
	var rg := _synth(0.45, 90, 80, TRIANGLE, 0.5, 0.08, 0.02, 1.0, 0.16)
	for k in 5:
		rg = _mix(rg, _synth(0.05, 0, 0, SINE, 1.0, 0.7, 0.001, 4.0, 0.36), 0.065 * k)
		rg = _mix(rg, _synth(0.04, 130, 70, SINE, 0.0, 0.0, 0.001, 2.0, 0.22), 0.065 * k)
	sounds["rotor_gun"] = _to_wav(rg)
	var jg := _synth(0.45, 0, 0, SINE, 1.0, 0.18, 0.1, 1.4, 0.16)
	for k in 8:
		jg = _mix(jg, _synth(0.03, 320, 150, SQUARE, 0.7, 0.85, 0.001, 3.0, 0.22), 0.028 * k)
	sounds["jet_gun"] = _to_wav(jg)
	var bd := _mix(_synth(0.55, 1750, 520, SINE, 0.0, 0.0, 0.06, 0.6, 0.16), _synth(0.55, 1762, 528, TRIANGLE, 0.0, 0.0, 0.08, 0.6, 0.05), 0.0)
	sounds["bomb_drop"] = _to_wav(_mix(bd, _synth(0.12, 120, 60, SINE, 0.3, 0.2, 0.001, 2.0, 0.3), 0.0))


# ---------------------------------------------------------------- Música por época

## Estilo musical de cada época: tempo, nota base, escala (semitonos), progresión del bajo,
## instrumento principal, bajo, percusión y si lleva arpegio.
const MUSIC_STYLES := [
	{"bpm": 84, "root": 220.0, "scale": [0, 3, 5, 7, 10], "prog": [0, -2, 3, -4], "lead": "flute", "bass": "drone", "drums": "tribal", "arp": false},
	{"bpm": 92, "root": 293.66, "scale": [0, 1, 4, 5, 7, 8, 10], "prog": [0, 1, 0, -2], "lead": "lyre", "bass": "drone", "drums": "frame", "arp": false},
	{"bpm": 96, "root": 329.63, "scale": [0, 2, 3, 5, 7, 9, 10], "prog": [0, -2, -4, -5], "lead": "harp", "bass": "soft", "drums": "frame", "arp": true},
	{"bpm": 100, "root": 293.66, "scale": [0, 2, 3, 5, 7, 9, 10], "prog": [0, 0, -2, -5], "lead": "recorder", "bass": "bagpipe", "drums": "tabor", "arp": false},
	{"bpm": 108, "root": 261.63, "scale": [0, 2, 4, 5, 7, 9, 11], "prog": [0, -3, 5, -5], "lead": "harpsichord", "bass": "pluck", "drums": "none", "arp": true},
	{"bpm": 116, "root": 233.08, "scale": [0, 2, 4, 5, 7, 9, 11], "prog": [0, 5, -5, 0], "lead": "brass", "bass": "tuba", "drums": "march", "arp": false},
	{"bpm": 104, "root": 220.0, "scale": [0, 2, 3, 5, 7, 8, 10], "prog": [0, -4, -2, -5], "lead": "horn", "bass": "soft", "drums": "military", "arp": false},
	{"bpm": 124, "root": 220.0, "scale": [0, 3, 5, 7, 10], "prog": [0, -4, 3, -2], "lead": "synth", "bass": "synthbass", "drums": "electro", "arp": true},
	# 8 Digital: electrónica serena, arpegios de cristal y un pulso suave.
	{"bpm": 96, "root": 261.63, "scale": [0, 2, 4, 7, 9, 11], "prog": [0, -3, 5, -5], "lead": "glass", "bass": "soft", "drums": "pulse", "arp": true},
	# 9 Inteligencia Artificial: coral sintética, tenue e inquietante, con el motivo del Árbol.
	{"bpm": 66, "root": 220.0, "scale": [0, 2, 3, 5, 7, 8, 11], "prog": [0, -4, 1, -5], "lead": "choir", "bass": "drone", "drums": "heart", "arp": false},
]

## Motivo del Árbol Madre: [semitonos sobre la tónica, duración en tiempos].
const TREE_MOTIF := [[0, 1], [7, 1], [12, 2], [10, 1], [7, 3]]


## Voz de instrumento: onda + armónico, vibrato, filtro paso bajo y envolvente.
func _voice(dur: float, f: float, wave: int, attack: float, decay_pow: float, vol: float,
		lp: float, vib: float, rate: int) -> PackedFloat32Array:
	var n := int(dur * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var phase := 0.0
	var y := 0.0
	for i in n:
		var t := float(i) / float(n)
		var tt := float(i) / float(rate)
		var fi := f * (1.0 + vib * sin(tt * TAU * 5.0))
		phase = fmod(phase + fi / float(rate), 1.0)
		var s := 0.0
		if wave == SINE:
			s = sin(phase * TAU) + 0.18 * sin(phase * TAU * 2.0)
		elif wave == SQUARE:
			s = 1.0 if phase < 0.5 else -1.0
		elif wave == TRIANGLE:
			s = 4.0 * absf(phase - 0.5) - 1.0
		else:
			s = 2.0 * phase - 1.0
		y += (s - y) * lp
		var env := 1.0
		if attack > 0.0 and tt < attack:
			env = tt / attack
		env *= pow(1.0 - t, decay_pow)
		buf[i] = y * env * vol
	return buf


func _instrument(inst: String, dur: float, f: float, vol: float, rate: int) -> PackedFloat32Array:
	match inst:
		"flute":
			return _voice(dur, f, SINE, 0.06, 0.8, vol, 0.6, 0.006, rate)
		"lyre":
			return _voice(dur, f, SAW, 0.003, 3.0, vol * 0.8, 0.25, 0.0, rate)
		"harp":
			return _voice(dur, f, TRIANGLE, 0.003, 2.5, vol, 0.5, 0.0, rate)
		"recorder":
			return _voice(dur, f, SQUARE, 0.03, 0.7, vol * 0.5, 0.12, 0.004, rate)
		"harpsichord":
			return _voice(dur, f, SQUARE, 0.002, 4.0, vol * 0.55, 0.35, 0.0, rate)
		"brass":
			return _voice(dur, f, SAW, 0.04, 0.6, vol * 0.6, 0.1, 0.003, rate)
		"horn":
			return _voice(dur, f, SAW, 0.08, 0.6, vol * 0.65, 0.06, 0.004, rate)
		"synth":
			return _voice(dur, f, SQUARE, 0.005, 1.6, vol * 0.45, 0.3, 0.002, rate)
		"drone":
			return _voice(dur, f, SINE, 0.5, 0.4, vol, 0.5, 0.0, rate)
		"soft":
			return _voice(dur, f, TRIANGLE, 0.2, 0.8, vol, 0.3, 0.0, rate)
		"bagpipe":
			return _voice(dur, f, SAW, 0.3, 0.2, vol * 0.45, 0.05, 0.0, rate)
		"pluck":
			return _voice(dur, f, TRIANGLE, 0.003, 2.0, vol, 0.4, 0.0, rate)
		"tuba":
			return _voice(dur, f, SQUARE, 0.02, 1.5, vol * 0.6, 0.06, 0.0, rate)
		"synthbass":
			return _voice(dur, f, SAW, 0.005, 1.4, vol * 0.7, 0.08, 0.0, rate)
		"glass":
			return _mix(_voice(dur, f, SINE, 0.008, 2.2, vol * 0.8, 0.8, 0.0, rate),
				_voice(dur, f * 3.0, SINE, 0.004, 5.0, vol * 0.18, 1.0, 0.0, rate), 0.0, rate)
		"choir":
			# Tres voces ligeramente desafinadas con ataque lento.
			var c := _voice(dur, f, TRIANGLE, dur * 0.35, 0.7, vol * 0.55, 0.2, 0.004, rate)
			c = _mix(c, _voice(dur, f * 1.006, SAW, dur * 0.4, 0.7, vol * 0.3, 0.07, 0.005, rate), 0.0, rate)
			return _mix(c, _voice(dur, f * 0.994, SINE, dur * 0.3, 0.7, vol * 0.45, 1.0, 0.006, rate), 0.0, rate)
	return _voice(dur, f, SINE, 0.01, 1.0, vol, 1.0, 0.0, rate)


func _drum(kind: String, rate: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	match kind:
		"tom":
			return _synth(0.28, 120, 55, SINE, 0.1, 0.2, 0.002, 2.5, 0.42, rate, rng)
		"frame":
			return _synth(0.18, 180, 120, SINE, 0.45, 0.35, 0.002, 3.0, 0.32, rate, rng)
		"tabor":
			return _synth(0.12, 220, 160, SINE, 0.6, 0.5, 0.001, 3.5, 0.3, rate, rng)
		"snare":
			return _synth(0.16, 200, 170, SINE, 0.8, 0.85, 0.001, 3.0, 0.32, rate, rng)
		"roll":
			return _synth(0.07, 200, 180, SINE, 0.85, 0.9, 0.001, 2.5, 0.16, rate, rng)
		"bass":
			return _synth(0.25, 90, 45, SINE, 0.05, 0.2, 0.001, 2.0, 0.45, rate, rng)
		"timpani":
			return _synth(0.5, 92, 80, SINE, 0.1, 0.2, 0.004, 1.8, 0.38, rate, rng)
		"kick":
			return _synth(0.2, 140, 40, SINE, 0.0, 0.0, 0.001, 2.5, 0.55, rate, rng)
		"pulse":
			return _synth(0.22, 110, 48, SINE, 0.0, 0.0, 0.004, 2.5, 0.34, rate, rng)
		"tick":
			return _synth(0.025, 2600, 2400, SINE, 0.3, 0.9, 0.001, 3.0, 0.08, rate, rng)
		"hat":
			return _synth(0.04, 0, 0, SINE, 1.0, 0.98, 0.001, 3.0, 0.14, rate, rng)
	return PackedFloat32Array()


## Patrón de percusión de 4 tiempos: [tiempo dentro del compás, sonido].
func _drum_pattern(style: String) -> Array:
	match style:
		"tribal":
			return [[0.0, "tom"], [1.5, "tom"], [2.0, "tom"], [3.0, "frame"], [3.5, "frame"]]
		"frame":
			return [[0.0, "frame"], [1.0, "tabor"], [2.0, "frame"], [2.5, "frame"], [3.0, "tabor"]]
		"tabor":
			return [[0.0, "tabor"], [1.0, "tabor"], [1.5, "tabor"], [2.0, "tabor"], [3.0, "frame"]]
		"march":
			return [[0.0, "bass"], [1.0, "snare"], [2.0, "bass"], [3.0, "snare"], [3.5, "roll"], [3.75, "roll"]]
		"military":
			return [[0.0, "timpani"], [1.0, "snare"], [1.5, "roll"], [2.0, "snare"], [2.75, "roll"], [3.0, "snare"]]
		"pulse":
			return [[0.0, "pulse"], [0.5, "tick"], [1.5, "tick"], [2.0, "pulse"], [2.5, "tick"], [3.5, "tick"]]
		"heart":
			return [[0.0, "pulse"], [0.35, "pulse"], [3.0, "tick"]]
		"electro":
			return [[0.0, "kick"], [0.5, "hat"], [1.0, "kick"], [1.5, "hat"], [2.0, "kick"], [2.5, "hat"],
				[3.0, "kick"], [3.25, "hat"], [3.5, "hat"]]
	return []


## Genera la pista de una época (≈20 s en bucle). Se ejecuta en un hilo aparte.
func _generate_music(era: int) -> void:
	var st: Dictionary = MUSIC_STYLES[era]
	var rate := MUSIC_RATE
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + era * 77
	var beat := 60.0 / float(st["bpm"])
	var beats := 32
	var total := beat * beats
	var buf := PackedFloat32Array()
	buf.resize(int(total * rate) + rate * 2)
	var root: float = st["root"]
	var scale: Array = st["scale"]
	var prog: Array = st["prog"]
	# Bajo: un acorde cada 8 tiempos
	for c in 4:
		var bf := root * 0.5 * pow(2.0, float(prog[c]) / 12.0)
		var bass_inst: String = st["bass"]
		if bass_inst in ["pluck", "tuba", "synthbass"]:
			# Bajo rítmico: nota en cada tiempo (alternando fundamental y quinta)
			for b in 8:
				var f2 := bf * (1.5 if b % 2 == 1 and bass_inst != "synthbass" else 1.0) * 0.5
				buf = _mix(buf, _instrument(bass_inst, beat * 0.9, f2, 0.3, rate), beat * (c * 8 + b), rate)
		else:
			buf = _mix(buf, _instrument(bass_inst, beat * 8.0, bf * 0.5, 0.22, rate), beat * 8.0 * c, rate)
			buf = _mix(buf, _instrument("soft", beat * 8.0, bf, 0.06, rate), beat * 8.0 * c, rate)
	# Arpegio (harpa, clave o sintetizador)
	if st["arp"]:
		var arp_inst: String = "synth" if era == 7 else ("glass" if era == 8 else ("harpsichord" if era == 4 else "harp"))
		var step := 0.25 if era == 7 else 0.5
		var n_steps := int(float(beats) / step)
		for i in n_steps:
			var c2 := int(float(i) * step / 8.0)
			var cf := root * pow(2.0, float(prog[c2]) / 12.0)
			var chord := [0, 4 if 4 in scale else 3, 7, 12]
			var semis: int = chord[i % 4]
			buf = _mix(buf, _instrument(arp_inst, beat * step * 1.6, cf * pow(2.0, float(semis) / 12.0), 0.09, rate),
				beat * step * i, rate)
	if era == 9:
		# Coro: un acorde abierto y frágil por cada tramo de 8 tiempos, y el motivo del Árbol dos veces.
		for c3 in 4:
			var cf3 := root * pow(2.0, float(prog[c3]) / 12.0)
			for semi3 in [0, 3, 7, 14]:
				buf = _mix(buf, _instrument("choir", beat * 8.5, cf3 * pow(2.0, float(semi3) / 12.0), 0.045, rate), beat * 8.0 * c3, rate)
		for start in [4.0, 20.0]:
			var at: float = start
			for note in TREE_MOTIF:
				buf = _mix(buf, _instrument("glass", beat * float(note[1]) * 1.6, root * 2.0 * pow(2.0, float(note[0]) / 12.0), 0.1, rate),
					beat * at, rate)
				at += float(note[1])
	# Melodía
	var lead: String = st["lead"]
	var idx := 2
	var b3 := 0
	while b3 < beats:
		var len_beats := 1 if rng.randf() < 0.6 else 2
		if b3 % 8 == 7 or rng.randf() < (0.6 if era == 9 else 0.22):
			b3 += 1
			continue
		idx = clampi(idx + rng.randi_range(-2, 2), 0, scale.size() + 2)
		var oct := 1.0 if idx < scale.size() else 2.0
		var semi: int = scale[idx % scale.size()]
		var mf := root * oct * pow(2.0, float(semi) / 12.0)
		buf = _mix(buf, _instrument(lead, beat * float(len_beats) * 1.1, mf, 0.13 if era != 9 else 0.07, rate), beat * b3, rate)
		b3 += len_beats
	# Percusión
	var pattern := _drum_pattern(st["drums"])
	for bar in beats / 4:
		for hit in pattern:
			buf = _mix(buf, _drum(hit[1], rate, rng), beat * (bar * 4 + float(hit[0])), rate)
	# Bucle exacto: la cola sobrante se suma al principio
	var loop_n := int(total * rate)
	for i in range(loop_n, buf.size()):
		buf[i - loop_n] += buf[i]
	buf.resize(loop_n)
	task_result = _to_wav(buf, rate, true)
