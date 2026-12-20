class_name RelayConfig
extends RefCounted
## Dirección del relevo de partidas por internet (ver docs/RELEVO_PROTOCOLO.md y docs/ARQUITECTURA.md §8b).

## URL del relevo de producción, p. ej. "wss://raices-relevo.xxx.workers.dev". Vacía = sin juego por internet todavía.
const URL := ""
## Puerto del relevo local de Godot (pruebas o alojado en un PC).
const LOCAL_PORT := 7780

static var _override := ""
## ¿La URL la ha pedido el usuario en la línea de órdenes (`--relay=`)? Las pruebas automáticas solo respetan esa y, si no,
## lanzan siempre su relevo local (nunca el de producción).
static var explicit := false


## Fija otra URL (línea de órdenes `--relay=URL`; las pruebas usan ws://127.0.0.1:7790).
static func set_override(url: String, from_cli: bool = true) -> void:
	_override = url.strip_edges()
	explicit = from_cli and _override != ""


static func url() -> String:
	return _override if _override != "" else URL


static func available() -> bool:
	return url() != ""


## ¿Es una URL permitida? wss:// siempre; ws:// (sin cifrar) solo hacia esta misma máquina (host exactamente 127.0.0.1 o
## localhost). Se rechazan '@' (confusión de host), espacios y caracteres de control.
static func url_allowed(u: String) -> bool:
	if u.contains("@"):
		return false
	for i in u.length():
		var c := u.unicode_at(i)
		if c <= 32 or c == 127:
			return false
	if u.begins_with("wss://"):
		return u.length() > 6
	if u.begins_with("ws://"):
		var h := u.substr(5).split("/")[0].split("?")[0].split("#")[0]
		if h.begins_with("["):
			return false
		h = h.split(":")[0]
		return h == "127.0.0.1" or h == "localhost"
	return false
