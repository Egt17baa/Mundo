# Protocolo del relevo (WebSocket) — versión `RDA-RELAY1`

Lo implementan: el cliente del juego (`scripts/net/relay_peer.gd`, `relay_protocol.gd`), el relevo local de Godot
(`scripts/net/relay_server.gd`) y el Worker de Cloudflare (`server/cloudflare/`). Los tres deben ser idénticos.
El relevo **no interpreta** el contenido de los DATA: solo reenvía.

## 1. Transporte y rutas
- WebSocket, **mensajes binarios** (un mensaje WS = un mensaje del protocolo). Los mensajes de texto son una falta.
- `wss://` en producción; `ws://` solo en pruebas locales (127.0.0.1 / localhost).
- Anfitrión: `GET <URL>/host`. Invitado: `GET <URL>/join/<SALA>` (SALA = 6 caracteres; el relevo la pasa a mayúsculas).
  La sala va en la ruta para que Cloudflare pueda enrutar al objeto de la sala antes de leer ningún mensaje.
  Cualquier otra ruta: respuesta HTTP 404 (sin WebSocket). Sala con formato inválido: HTTP 404.
- Tras conectar, cada parte envía su `HELLO_*` en **5 s** o el relevo cierra (código WS 1008).
- Cierre tras un ERROR: el relevo envía `ERROR` y cierra con código 1000. Cierre por abuso: 1008. Mensaje demasiado grande: 1009.

## 2. Convenciones
- Little endian. `u8`, `u32` sin signo.
- `str`: `u8 longitud` + bytes UTF-8. Máximo **32 bytes** (en `ERROR`, **64**). Más largo o truncado = mensaje inválido.
- Un mensaje con bytes sobrantes tras sus campos, o más corto de lo necesario, es inválido.
- Código de sala: 6 caracteres del alfabeto `ABCDEFGHJKMNPQRSTUVWXYZ23456789`, aleatorios, único entre las salas abiertas.
- Ids de invitado: aleatorios en [2, 2147483647], únicos en la sala. El anfitrión es siempre el id 1.

## 3. Mensajes (el primer byte es el tipo)
| Tipo | Valor | Sentido | Contenido tras el tipo |
|---|---|---|---|
| HELLO_HOST | 1 | C→S | `str proto` ("RDA-RELAY1"), `str versión`, `u8 max_guests` (1..3) |
| HELLO_JOIN | 2 | C→S | `str proto`, `str versión`, `str sala` (debe coincidir con la de la ruta) |
| ROOM | 3 | S→anfitrión | `str sala` |
| JOINED | 4 | S→invitado | `u32 peer_id` |
| ERROR | 5 | S→C | `str motivo` (hasta 64 bytes) |
| PEER_JOINED | 6 | S→anfitrión | `u32 peer_id`, `str token` |
| PEER_LEFT | 7 | S→anfitrión | `u32 peer_id` |
| LOCK | 8 | anfitrión→S | (nada) |
| UNLOCK | 9 | anfitrión→S | (nada) |
| KICK | 10 | anfitrión→S | `u32 peer_id` |
| DATA | 11 | ambos | ver abajo |

**DATA** (cabecera de 7 bytes + carga): `u8 11`, `u32 peer`, `u8 canal`, `u8 modo`, carga (≥ 1 byte).
- C→S: `peer` = destino. El invitado siempre pone 1; el anfitrión, el id de un invitado de su sala.
- S→C: el relevo reescribe `peer` = **origen** (1 si viene del anfitrión; el id del invitado si viene de un invitado) y
  reenvía el resto tal cual (canal, modo, carga). El relevo no mira la carga.
- `canal`: 0..5 (canal de transferencia de MultiplayerPeer). `modo`: 0 sin fiabilidad, 1 sin fiabilidad ordenado, 2 fiable
  (solo informativo: todo viaja fiable y ordenado por TCP). Valores fuera de rango = falta.
- Un invitado solo puede enviar DATA a 1; el anfitrión solo a invitados de su sala. Si no, falta (el paquete se descarta).

**token** (PEER_JOINED): 16 caracteres hexadecimales en minúsculas = los 8 primeros bytes de
`HMAC-SHA256(secreto_del_servidor, ip_del_invitado)`. Identifica el origen sin revelar la IP; el anfitrión lo usa para
contar intentos fallidos por origen.

## 4. Comportamiento del relevo
- `HELLO_HOST`: crea la sala y responde `ROOM`. Errores: `Servidor lleno` (sala/ conexiones al máximo),
  `Demasiadas salas abiertas` (límite por IP), `Versiones distintas del juego` (proto distinto de `RDA-RELAY1`).
- `HELLO_JOIN`: comprueba (por este orden) sala existe (`Sala no encontrada`), versión igual a la del anfitrión
  (`Versiones distintas del juego`), sala llena (`La sala está llena`), sala bloqueada (`La partida ya ha empezado`).
  Si todo va bien: `JOINED(id)` al invitado y `PEER_JOINED(id, token)` al anfitrión.
- `LOCK`/`UNLOCK`: el anfitrión bloquea/desbloquea nuevas uniones.
- `KICK(id)`: el relevo cierra la conexión de ese invitado (sin ERROR) y envía `PEER_LEFT(id)` al anfitrión en el acto.
- Si un invitado se va: `PEER_LEFT(id)` al anfitrión. Si el anfitrión se va: la sala se cierra y cada invitado recibe
  `ERROR "El anfitrión ha cerrado la partida"` y se cierra su conexión.
- Motivos de `ERROR` literales (con tildes): `Sala no encontrada`, `La sala está llena`, `La partida ya ha empezado`,
  `Versiones distintas del juego`, `Demasiados intentos; espera unos minutos`, `Servidor lleno`,
  `Demasiadas salas abiertas`, `El anfitrión ha cerrado la partida`.
- Un `HELLO_*` repetido, un tipo desconocido o enviado en sentido contrario, o un mensaje inválido = falta.

## 5. Límites (constantes del servidor)
- **Worker de Cloudflare (producción):** no puede aplicar límites globales ni por IP entre salas (una sala por Durable
  Object). En su lugar: como mucho **20 conexiones nuevas por minuto por IP** (IPv4 o prefijo /64 en IPv6; binding de
  Rate Limiting, antes de llegar a la sala; el exceso recibe `ERROR "Demasiados intentos; espera unos minutos"`), 16 sockets
  por sala, 20 uniones por minuto por sala y 10 mensajes de control por segundo por conexión (el exceso es falta). El resto de
  esta sección (faltas, tamaños, cubetas) es igual en los dos relevos.
- **Relevo local de Godot:** máx. 500 salas y 200 conexiones en total. Por IP: 8 conexiones simultáneas, 3 salas abiertas, 20 `HELLO_JOIN` por minuto (el exceso: ERROR
  `Demasiados intentos; espera unos minutos`), y 10 códigos de sala erróneos (`Sala no encontrada`) bloquean la IP 10 min
  (toda conexión nueva de esa IP recibe ese mismo ERROR).
- Mensaje de control (todo lo que no sea DATA) > 256 bytes o inválido = falta; **5 faltas** = cierre 1008.
- DATA invitado→anfitrión: mensaje completo ≤ 65 536 bytes; anfitrión→invitado ≤ 524 288 bytes. Más grande = cierre 1009 inmediato.
- Ancho de banda por conexión: cubeta de fichas de 300 KB/s con ráfaga de 1 MB, medida en bytes del mensaje DATA recibido.
  La del **anfitrión** se multiplica por su `max_guests` (envía a todos). Lo que exceda: si el DATA es de modo 0 o 1 (sin
  fiabilidad) se descarta (no es falta) y se cuenta; si es de modo 2 (fiable) **nunca se descarta en silencio**: el relevo
  envía `ERROR "Demasiado tráfico; conexión cerrada"` y cierra esa conexión (1000).

## 5b. Señal de vida (cliente; el relevo no cambia)
- Cada extremo conectado envía cada 5 s un DATA de **1 byte de carga (0)** en el canal reservado **5**, modo 0 (el anfitrión,
  uno por invitado). El relevo lo trata como cualquier DATA; el receptor (`RelayPeer`) lo descarta sin entregarlo al juego.
  El canal 5 queda reservado: el juego solo usa canales 0..4.
- Vigilante: si pasan más de **15 s** sin recibir nada, el invitado da por perdido al anfitrión («Se ha perdido la conexión
  con el anfitrión») y el anfitrión da por perdido a ese invitado (emite la baja y envía `KICK`).
- No requiere cambios en el Worker (solo debe reenviar DATA del canal 5, como ya hace con 0..5).

## 6. Notas de implementación
- El relevo local de Godot no puede responder HTTP 404 antes del WebSocket (el handshake lo hace `WebSocketPeer`): ante una
  ruta inválida acepta la conexión y la cierra con código 1008. El Worker puede devolver 404 directamente; el cliente trata
  ambos como «No se ha podido conectar con el servidor».
- El cliente del juego envía el HELLO en cuanto el WebSocket se abre y da 12 s para recibir `ROOM`/`JOINED`.
- Tras `KICK`, un invitado expulsado no recibe ERROR: solo se cierra su conexión (el motivo lo da el anfitrión por otro canal).
