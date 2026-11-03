class_name Sfx
extends Node
## Sonido generado por código (sin archivos de audio): efectos y música de fondo.
## Los efectos del mundo solo suenan si ocurren en pantalla y fuera de la niebla.

const RATE := 22050
const MUSIC_RATE := 16000
const SETTINGS_PATH := "user://ajustes.cfg"
const COOLDOWN := {
	"chop": 0.12, "mine": 0.12, "gather": 0.3, "hammer": 0.15, "hit": 0.06, "bow": 0.08,
	"death": 0.08, "select": 0.05, "ack": 0.1, "click": 0.04, "boom": 0.1, "catapult": 0.15,
	"shot": 0.05, "cannon": 0.12,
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
var music_stream: AudioStreamWAV
var music_task := -1
var last_play := {}
var sound_on := true
var music_on := true
var world
var cam: Camera2D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_settings()
	for i in 14:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	music_player = AudioStreamPlayer.new()
	music_player.volume_db = -9.0
	add_child(music_player)
	_generate_effects()
	music_task = WorkerThreadPool.add_task(_generate_music)


func _process(_delta: float) -> void:
	if music_task >= 0 and WorkerThreadPool.is_task_completed(music_task):
		WorkerThreadPool.wait_for_task_completion(music_task)
		music_task = -1
		music_player.stream = music_stream
		if music_on:
			music_player.play()


func _exit_tree() -> void:
	if music_task >= 0:
		WorkerThreadPool.wait_for_task_completion(music_task)
		music_task = -1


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
	var vs: Vector2 = get_viewport().get_visible_rect().size / cam.zoom.x
	var rect := Rect2(cam.position - vs * 0.5, vs).grow(60.0)
	if not rect.has_point(pos):
		return
	play(sound_name, clampf(-5.0 + (cam.zoom.x - 1.0) * 5.0, -14.0, 0.0))


func set_sound(on: bool) -> void:
	sound_on = on
	_save_settings()


func set_music(on: bool) -> void:
	music_on = on
	if on and music_player.stream != null:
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
	sounds["defeat"] = _to_wav(_notes([392.0, 311.0, 262.0, 196.0], 0.3, 0.6, TRIANGLE, 0.25))


## Música: ostinato tribal en pentatónica menor con bajo, melodía y tambor (≈21 s en bucle).
## Se genera en un hilo aparte para no congelar el arranque.
func _generate_music() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var beat := 60.0 / 88.0
	var beats := 32
	var total := beat * beats
	var buf := PackedFloat32Array()
	buf.resize(int(total * MUSIC_RATE) + MUSIC_RATE)
	# Bajo: A2, F2, C3, G2 (cada 8 tiempos)
	var bass := [110.0, 87.31, 130.81, 98.0]
	for i in 4:
		var f: float = bass[i]
		buf = _mix(buf, _synth(beat * 8.0, f, f, SINE, 0.0, 0.0, 0.4, 0.6, 0.22, MUSIC_RATE), beat * 8.0 * i, MUSIC_RATE)
		buf = _mix(buf, _synth(beat * 8.0, f * 2.0, f * 2.0, TRIANGLE, 0.0, 0.0, 0.8, 0.8, 0.05, MUSIC_RATE), beat * 8.0 * i, MUSIC_RATE)
	# Melodía pentatónica (A C D E G) en algunos tiempos
	var scale := [220.0, 261.63, 293.66, 329.63, 392.0, 440.0, 523.25]
	var idx := 3
	for b in beats:
		if b % 8 == 7 or rng.randf() < 0.3:
			continue
		idx = clampi(idx + rng.randi_range(-2, 2), 0, scale.size() - 1)
		var mf: float = scale[idx]
		var d := beat * (2.0 if rng.randf() < 0.25 else 1.0)
		buf = _mix(buf, _synth(d, mf, mf, TRIANGLE, 0.0, 0.0, 0.01, 2.2, 0.12, MUSIC_RATE), beat * b, MUSIC_RATE)
	# Tambor en los tiempos 1 y 3, y uno suave en el 4
	for b2 in beats:
		var m := b2 % 4
		if m == 0 or m == 2:
			buf = _mix(buf, _synth(0.25, 95, 45, SINE, 0.15, 0.2, 0.002, 2.5, 0.35, MUSIC_RATE, rng), beat * b2, MUSIC_RATE)
		elif m == 3:
			buf = _mix(buf, _synth(0.12, 0, 0, SINE, 1.0, 0.3, 0.002, 3.0, 0.12, MUSIC_RATE, rng), beat * b2 + beat * 0.5, MUSIC_RATE)
	# Recorta al bucle exacto y funde la cola sobrante al principio
	var loop_n := int(total * MUSIC_RATE)
	for i in range(loop_n, buf.size()):
		buf[i - loop_n] += buf[i]
	buf.resize(loop_n)
	music_stream = _to_wav(buf, MUSIC_RATE, true)
