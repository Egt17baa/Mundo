// Prueba manual del Worker en local. Requiere Node 22+ (WebSocket global).
//   Terminal 1:  cd server/cloudflare && npx wrangler dev --port 8787 --ip 127.0.0.1
//   Terminal 2:  node prueba_local.mjs [ws://127.0.0.1:8787]
// Comprueba: crear sala (/host -> ROOM), unir invitado (JOINED / PEER_JOINED), DATA en ambos sentidos,
// sala inexistente (ERROR "Sala no encontrada") y el límite por IP (ERROR "Demasiados intentos").
// Ojo: la última prueba agota el límite de la IP; espera 1 minuto para repetir el script.
const BASE = process.argv[2] || "ws://127.0.0.1:8787";
const enc = new TextEncoder(), dec = new TextDecoder();
const str = (s) => { const b = enc.encode(s); return [b.length, ...b]; };
const T = { HELLO_HOST: 1, HELLO_JOIN: 2, ROOM: 3, JOINED: 4, ERROR: 5, PEER_JOINED: 6, PEER_LEFT: 7, DATA: 11 };
let fallos = 0;
const ok = (c, m) => { console.log((c ? "OK    " : "FALLO ") + m); if (!c) fallos++; };

function conectar(ruta) {
	return new Promise((res, rej) => {
		const ws = new WebSocket(BASE + ruta);
		ws.binaryType = "arraybuffer";
		ws.cola = []; ws.esperas = []; ws.cerrado = null;
		ws.onmessage = (e) => { const m = new Uint8Array(e.data); const w = ws.esperas.shift(); if (w) w(m); else ws.cola.push(m); };
		ws.onclose = (e) => { ws.cerrado = e.code; ws.esperas.splice(0).forEach((w) => w(null)); };
		ws.onopen = () => res(ws);
		ws.onerror = () => rej(new Error("no conecta " + ruta));
	});
}
const siguiente = (ws, ms = 3000) => new Promise((res) => {
	if (ws.cola.length) return res(ws.cola.shift());
	if (ws.cerrado !== null) return res(null);
	const t = setTimeout(() => res(undefined), ms);
	ws.esperas.push((m) => { clearTimeout(t); res(m); });
});
const motivo = (m) => (m && m[0] === T.ERROR ? dec.decode(m.subarray(2, 2 + m[1])) : null);

// 1. Anfitrión
const h = await conectar("/host");
h.send(new Uint8Array([T.HELLO_HOST, ...str("RDA-RELAY1"), ...str("prueba"), 2]));
let m = await siguiente(h);
ok(m && m[0] === T.ROOM, "ROOM recibido");
const sala = dec.decode(m.subarray(2, 2 + m[1]));
ok(/^[A-Z2-9]{6}$/.test(sala), "código de sala " + sala);

// 2. Invitado
const g = await conectar("/join/" + sala.toLowerCase());
g.send(new Uint8Array([T.HELLO_JOIN, ...str("RDA-RELAY1"), ...str("prueba"), ...str(sala)]));
m = await siguiente(g);
ok(m && m[0] === T.JOINED, "JOINED recibido");
const id = new DataView(m.buffer, m.byteOffset).getUint32(1, true);
m = await siguiente(h);
ok(m && m[0] === T.PEER_JOINED && new DataView(m.buffer, m.byteOffset).getUint32(1, true) === id, "PEER_JOINED con el mismo id");
ok(m && m[5] === 16, "token de 16 caracteres");

// 3. DATA invitado -> anfitrión y al revés
g.send(new Uint8Array([T.DATA, 1, 0, 0, 0, 0, 2, 9, 9]));
m = await siguiente(h);
ok(m && m[0] === T.DATA && new DataView(m.buffer, m.byteOffset).getUint32(1, true) === id && m[7] === 9, "DATA invitado -> anfitrión (origen reescrito)");
const dst = new Uint8Array([T.DATA, 0, 0, 0, 0, 0, 2, 7]); new DataView(dst.buffer).setUint32(1, id, true);
h.send(dst);
m = await siguiente(g);
ok(m && m[0] === T.DATA && new DataView(m.buffer, m.byteOffset).getUint32(1, true) === 1, "DATA anfitrión -> invitado (origen 1)");

// 4. Sala inexistente
// (NOEXIS tiene letras fuera del alfabeto -> HTTP 404; un código válido pero sin sala -> ERROR)
let dura404 = false;
try { await conectar("/join/NOEXIS"); } catch (_) { dura404 = true; }
ok(dura404, "código con formato inválido -> 404 (sin WebSocket)");
const x = await conectar("/join/ZZZZZZ");
x.send(new Uint8Array([T.HELLO_JOIN, ...str("RDA-RELAY1"), ...str("prueba"), ...str("ZZZZZZ")]));
m = await siguiente(x);
ok(motivo(m) === "Sala no encontrada", 'sala inexistente -> ERROR "' + motivo(m) + '"');

// 5. Anfitrión se va -> el invitado recibe el aviso
h.close();
m = await siguiente(g);
ok(motivo(m) === "El anfitrión ha cerrado la partida", 'cierre del anfitrión -> "' + motivo(m) + '"');

// 6. Límite por IP: 25 conexiones rápidas
let limitadas = 0;
const abiertas = [];
for (let i = 0; i < 25; i++) {
	try {
		const w = await conectar("/join/ABCDEF");
		abiertas.push(w);
	} catch (_) { /* rechazo HTTP 429 u otro */ }
}
for (const w of abiertas) { const r = await siguiente(w, 1500); if (motivo(r) && motivo(r).startsWith("Demasiados intentos")) limitadas++; }
ok(limitadas > 0, `límite por IP: ${limitadas} de 25 conexiones recibieron "Demasiados intentos" (si es 0, wrangler dev no simula el rate limiting)`);

console.log(fallos === 0 ? "TODO OK" : fallos + " FALLOS");
process.exit(fallos === 0 ? 0 : 1);
