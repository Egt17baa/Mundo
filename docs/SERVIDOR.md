# Servidor de relevo (jugar por internet), gratis

Guía paso a paso, sin necesidad de saber de redes ni de programación.

## Por qué hace falta

Para jugar con un amigo que está lejos, los dos móviles tienen que encontrarse por internet. Pero las operadoras de datos móviles
(y muchos routers) no dejan que nadie de fuera llame a tu móvil: solo se puede llamar hacia fuera (eso se llama CGNAT).
Por eso ningún móvil puede ser «la casa» a la que se conectan los demás. La solución es un **relevo**: un pequeño programa siempre
encendido en internet al que todos se conectan y que pasa los mensajes de uno a otro. Cada partida tiene un **código**
(por ejemplo `K7P4QX-123456`) que el anfitrión da a sus amigos.

## Es gratis

El relevo vive en **Cloudflare** (Workers), en su **plan gratuito**: no pide tarjeta y no se cobra nada. El plan gratuito permite unas 100 000 peticiones al día para toda la cuenta. Cada jugador conectado gasta peticiones mientras
juega: con 4 jugadores son unas 13 000 peticiones por hora, así que el día da para unas **7 horas de partida a 4**. Es de sobra
para partidas entre amigos. Si os quedáis sin cuota ese día, el juego avisa de que el servidor no está disponible y al día
siguiente vuelve solo, sin cobrar nada.

## Opción A: con un botón en GitHub (lo más fácil; la clave nunca sale de GitHub)

1. Crea una cuenta gratuita en <https://dash.cloudflare.com/sign-up> (solo correo y contraseña; no pide tarjeta). Confirma el correo.
2. Crea un **token de API**: en el panel, arriba a la derecha, tu perfil, **My Profile**, **API Tokens**, **Create Token**; en la
   plantilla **«Edit Cloudflare Workers»** pulsa **Use template**, déjalo todo como está y pulsa **Continue to summary**, **Create Token**.
   Copia el token (solo se ve una vez).
3. Guárdalo en GitHub, en tu repositorio: **Settings**, **Secrets and variables**, **Actions**, **New repository secret**.
   Nombre: `CLOUDFLARE_API_TOKEN`; valor: el token. Pulsa **Add secret**. Queda cifrado: nadie (ni Claude) puede leerlo.
4. Pestaña **Actions**, **Publicar servidor** (a la izquierda), **Run workflow**, **Run workflow**. En un par de minutos sale en
   verde y el resumen muestra la **dirección para el juego** (`wss://raices-relevo.….workers.dev`).
5. Dile a Claude que ya está: la pone en el juego (`RelayConfig.URL`) y sale una versión nueva del APK con «Por internet».

Para actualizar el relevo más adelante, vuelve a pulsar **Run workflow**.

## Opción B: hacerlo tú a mano

1. Instala Node.js (<https://nodejs.org>, versión LTS).
2. En una terminal, dentro de la carpeta `server/cloudflare` del proyecto:

```
npm install
npx wrangler login      # se abre el navegador: acepta
npx wrangler deploy
```

3. Al terminar, Wrangler muestra una dirección como `https://raices-relevo.TU-CUENTA.workers.dev`. En el juego se configura como
   `wss://raices-relevo.TU-CUENTA.workers.dev` (constante `URL` de `scripts/net/relay_config.gd`); hay que generar la APK de nuevo.
   Para actualizar el relevo, repite `npx wrangler deploy`.

Para probarlo sin desplegar: `npm run dev` abre un relevo local (`ws://127.0.0.1:8787`).

## Comprobar que funciona

Abre en el navegador la dirección `https://raices-relevo.TU-CUENTA.workers.dev`: debe decir «Raíces de Aldar: servidor de relevo.
Ruta no válida.». En el panel de Cloudflare, **Workers & Pages**, **raices-relevo**, **Logs/Metrics** se ven las conexiones.

## Seguridad, en claro

- **Todo va cifrado** entre cada móvil y el servidor (`wss`, el mismo cifrado de las webs seguras; lo da Cloudflare).
- **El servidor no guarda nada de las partidas** y no entiende el juego: solo pasa mensajes. Tampoco conoce el PIN: se comprueba
  directamente entre el anfitrión y su amigo, sin que el servidor lo vea.
- **Límites contra abusos**: máximo de invitados por sala, tamaño máximo de los mensajes, velocidad máxima por conexión, 20 intentos
  de unión por minuto en cada sala, 20 conexiones nuevas por minuto desde cada conexión a internet (IP), máximo 16 conexiones por sala, tiempo máximo de 5 segundos para presentarse y expulsión de quien se comporta mal. La sala se
  cierra sola cuando se va el anfitrión. Los códigos de sala son aleatorios; entrar además exige el PIN.
- La IP de cada jugador no se enseña a nadie: el anfitrión solo recibe una marca irreconocible para contar intentos fallidos.
- Detalle técnico en `docs/ARQUITECTURA.md` §8b y `docs/RELEVO_PROTOCOLO.md`.
