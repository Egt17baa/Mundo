class_name Narrator
extends Node
## Narradora de la historia. Reproduce `res://assets/voice/<id>.ogg|.mp3` si existe; si no, usa el TTS del sistema
## (voz en español, algo lenta y grave) y, si tampoco hay TTS (headless, sin voces, desactivado), solo cuenta el
## tiempo estimado de lectura. En todos los casos emite `finished(id)` al terminar. Solo presentación.

signal finished(id: String)

const PREFS_PATH := "user://narracion.cfg"
const VOICE_DIR := "res://assets/voice/"
const CPS := 14.0
const BASE_SECS := 1.2
const TTS_RATE := 0.88
const TTS_PITCH := 0.8

var voice_on := true
var auto_on := true

var _player: AudioStreamPlayer
var _cur_id := ""
var _active := false
var _utt := 0            # id de la locución TTS en curso (para ignorar callbacks de locuciones canceladas)
var _utt_counter := 0
var _timer := 0.0        # cuenta atrás de la narración (temporizador o red de seguridad del TTS)
var _use_timer := false
var _tts_voice := ""
var _tts_checked := false
var _tts_ok := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)
	_player.finished.connect(_on_player_finished)
	load_prefs()


func load_prefs() -> void:
	var cf := ConfigFile.new()
	if cf.load(PREFS_PATH) == OK:
		voice_on = bool(cf.get_value("narracion", "voz", true))
		auto_on = bool(cf.get_value("narracion", "auto", true))


func save_prefs() -> void:
	var cf := ConfigFile.new()
	cf.set_value("narracion", "voz", voice_on)
	cf.set_value("narracion", "auto", auto_on)
	cf.save(PREFS_PATH)


## Duración estimada (s) de leer/decir un texto.
static func estimate(text: String) -> float:
	return float(text.length()) / CPS + BASE_SECS


func is_speaking() -> bool:
	return _active


func _voice_file(id: String) -> String:
	for ext in ["ogg", "mp3"]:
		var p := "%s%s.%s" % [VOICE_DIR, id, ext]
		if ResourceLoader.exists(p):
			return p
	return ""


func _check_tts() -> void:
	if _tts_checked:
		return
	_tts_checked = true
	# Sin `audio/general/text_to_speech=true` en project.godot, Godot da error al usar el TTS.
	if not bool(ProjectSettings.get_setting("audio/general/text_to_speech", false)):
		return
	if not DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH):
		return
	var best := ""
	var any_es := ""
	for v in DisplayServer.tts_get_voices():
		var lang := String(v.get("language", "")).replace("_", "-").to_lower()
		if lang.begins_with("es"):
			if any_es == "":
				any_es = String(v["id"])
			if lang.begins_with("es-es") and best == "":
				best = String(v["id"])
	if best == "":
		best = any_es
	if best == "":
		for vid in DisplayServer.tts_get_voices_for_language("es"):
			best = String(vid)
			break
	if best == "":
		return
	_tts_voice = best
	_tts_ok = true


## Narra `text`. `rate_mul` acelera o frena el TTS (1 = narradora anciana por defecto).
func speak(id: String, text: String, rate_mul: float = 1.0) -> void:
	stop()
	_cur_id = id
	_active = true
	_use_timer = true
	_timer = estimate(text)
	if voice_on:
		var f := _voice_file(id)
		if f != "":
			var st = load(f)
			if st is AudioStream:
				_player.stream = st
				_player.play()
				_use_timer = false
				return
		_check_tts()
		if _tts_ok:
			_utt_counter += 1
			_utt = _utt_counter
			DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, _on_tts_end)
			DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_CANCELED, _on_tts_end)
			DisplayServer.tts_speak(text, _tts_voice, 80, TTS_PITCH, TTS_RATE * rate_mul, _utt, true)
			# Red de seguridad por si el sistema nunca avisa del final.
			_timer = estimate(text) * 2.0 + 3.0


## Corta el audio o el TTS sin emitir `finished`.
func stop() -> void:
	_active = false
	_use_timer = false
	_utt = 0
	if _player != null and _player.playing:
		_player.stop()
	if _tts_ok:
		DisplayServer.tts_stop()


func _finish() -> void:
	if not _active:
		return
	_active = false
	_use_timer = false
	_utt = 0
	finished.emit(_cur_id)


func _on_player_finished() -> void:
	_finish()


func _on_tts_end(utterance_id: int) -> void:
	if _active and utterance_id == _utt and _utt != 0:
		_finish()


func _process(delta: float) -> void:
	if not _active:
		return
	# Con audio de fichero no hace falta temporizador; con TTS, `_timer` es solo la red de seguridad.
	if _player.playing:
		return
	_timer -= delta
	if _timer <= 0.0:
		if _tts_ok and not _use_timer:
			DisplayServer.tts_stop()
		_finish()


func _exit_tree() -> void:
	stop()
