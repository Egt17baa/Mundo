// Servidor de relevo de «Raíces de Aldar» en Cloudflare (Worker + Durable Objects, plan gratuito).
// Protocolo: docs/RELEVO_PROTOCOLO.md (versión RDA-RELAY1). El relevo NO interpreta los datos del juego: solo reenvía.
//
// Rutas: /host (anfitrión) y /join/<SALA> (invitado), ambas por WebSocket. Cada sala es un Durable Object ("Sala")
// cuyo nombre es el código de sala de 6 caracteres.

const PROTO = "RDA-RELAY1";
const ALFABETO = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";
const RE_SALA = /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/;

// Tipos de mensaje
/** Tiempo entre el último mensaje (ERROR o rechazo) y el cierre del WebSocket. */
const DEMORA_CIERRE_MS = 500;

function cerrarLuego(ws, codigo, motivo) {
	setTimeout(() => { try { ws.close(codigo, motivo); } catch (_) { /* ya cerrada */ } }, DEMORA_CIERRE_MS);
}

const T = { HELLO_HOST: 1, HELLO_JOIN: 2, ROOM: 3, JOINED: 4, ERROR: 5, PEER_JOINED: 6, PEER_LEFT: 7, LOCK: 8, UNLOCK: 9, KICK: 10, DATA: 11 };

// Límites por sala
const HELLO_MS = 5000;               // tiempo para enviar el HELLO
const MAX_FALTAS = 5;
const MAX_CONTROL = 256;             // bytes de un mensaje que no es DATA
const MAX_GUEST_A_HOST = 65536;
const MAX_HOST_A_GUEST = 524288;
const BW_RATE = 300 * 1024;          // bytes/s por conexión
const BW_RAFAGA = 1024 * 1024;
const UNIONES_POR_MIN = 20;          // intentos de unión por minuto en cada sala
const MAX_SOCKETS = 16;              // conexiones abiertas por sala (anfitrión + invitados + las que aún no se han presentado)
const MAX_CONTROL_POR_S = 10;        // mensajes de control (no DATA) por segundo y conexión; más = falta

const enc = new TextEncoder();
const dec = new TextDecoder("utf-8", { fatal: true });

function codigoAleatorio() {
	const b = new Uint8Array(6);
	crypto.getRandomValues(b);
	let s = "";
	for (const x of b) s += ALFABETO[x % ALFABETO.length];
	return s;
}

/** Clave de límite y de origen: IPv4 completa, o el prefijo /64 en IPv6 (una casa suele tener un /64 entero). */
function claveIp(ip) {
	if (!ip) return "desconocida";
	if (!ip.includes(":")) return ip;
	const m4 = ip.match(/^::ffff:(\d+\.\d+\.\d+\.\d+)$/i);
	if (m4) return m4[1];
	const partes = ip.split("::");
	const izq = partes[0] ? partes[0].split(":") : [];
	const der = partes.length > 1 && partes[1] ? partes[1].split(":") : [];
	let h = izq;
	if (partes.length > 1) h = [...izq, ...Array(Math.max(0, 8 - izq.length - der.length)).fill("0"), ...der];
	return h.slice(0, 4).map((x) => (parseInt(x || "0", 16) || 0).toString(16)).join(":") + "::/64";
}

/** Acepta el WebSocket solo para decir el motivo y cerrarlo (sin pasar por la sala). */
function rechazarWs(motivo, ctx) {
	const par = new WebSocketPair();
	const [cliente, servidor] = Object.values(par);
	servidor.accept();
	try { servidor.send(msg(T.ERROR, campoStr(motivo, 64))); } catch (_) { /* cerrada */ }
	const cierre = new Promise((res) => setTimeout(() => { try { servidor.close(1000, motivo); } catch (_) { /* ya cerrada */ } res(); }, DEMORA_CIERRE_MS));
	if (ctx && ctx.waitUntil) ctx.waitUntil(cierre);
	return new Response(null, { status: 101, webSocket: cliente });
}

export default {
	async fetch(request, env, ctx) {
		const url = new URL(request.url);
		const partes = url.pathname.split("/").filter((p) => p !== "");
		const esHost = partes.length === 1 && partes[0] === "host";
		const esJoin = partes.length === 2 && partes[0] === "join";
		if (!esHost && !esJoin) return new Response("Raíces de Aldar: servidor de relevo. Ruta no válida.", { status: 404 });
		let sala = "";
		if (esJoin) {
			try { sala = decodeURIComponent(partes[1]).toUpperCase(); } catch (_) { return new Response("Sala no válida.", { status: 404 }); }
			if (!RE_SALA.test(sala)) return new Response("Sala no válida.", { status: 404 });
		}
		const esWs = request.headers.get("Upgrade") === "websocket";
		const ip = claveIp(request.headers.get("CF-Connecting-IP") || "");

		// Límite de conexiones nuevas por IP (/host y /join juntos), antes de tocar ningún Durable Object.
		// Si el binding no existe (p. ej. entorno sin él), se sigue sin límite.
		if (env.LIMITE_IP && typeof env.LIMITE_IP.limit === "function") {
			let ok = true;
			try { ok = (await env.LIMITE_IP.limit({ key: ip })).success !== false; } catch (_) { ok = true; }
			if (!ok) {
				if (esWs) return rechazarWs("Demasiados intentos; espera unos minutos", ctx);
				return new Response("Demasiados intentos; espera unos minutos.", { status: 429, headers: { "Retry-After": "60" } });
			}
		}
		if (!esWs) return new Response("Se necesita una conexión WebSocket.", { status: 426 });

		if (esJoin) return env.SALAS.get(env.SALAS.idFromName(sala)).fetch(nuevaPeticion(request, "join", sala, ip));
		// Anfitrión: si el código ya tiene anfitrión (muy improbable), se prueba con otro.
		for (let i = 0; i < 8; i++) {
			const cod = codigoAleatorio();
			const resp = await env.SALAS.get(env.SALAS.idFromName(cod)).fetch(nuevaPeticion(request, "host", cod, ip));
			if (resp.status !== 409) return resp;
		}
		return new Response("No se ha podido crear la sala.", { status: 503 });
	},
};

function nuevaPeticion(request, rol, sala, ip) {
	const h = new Headers(request.headers);
	h.set("X-Rol", rol);
	h.set("X-Sala", sala);
	h.set("X-Ip", ip);
	return new Request(request, { headers: h });
}

// ---------------------------------------------------------------- Utilidades de mensajes

function strBytes(s, max) {
	const b = enc.encode(s);
	return b.length > max ? b.slice(0, max) : b;
}

function msg(tipo, ...campos) {
	let n = 1;
	for (const c of campos) n += c.length;
	const out = new Uint8Array(n);
	out[0] = tipo;
	let o = 1;
	for (const c of campos) { out.set(c, o); o += c.length; }
	return out;
}

function campoStr(s, max = 32) {
	const b = strBytes(s, max);
	const out = new Uint8Array(1 + b.length);
	out[0] = b.length;
	out.set(b, 1);
	return out;
}

function campoU32(v) {
	const out = new Uint8Array(4);
	new DataView(out.buffer).setUint32(0, v, true);
	return out;
}

/** Lector con comprobación de límites: lanza si el mensaje es más corto de lo debido. */
class Lector {
	constructor(buf, inicio) { this.b = new Uint8Array(buf); this.dv = new DataView(buf); this.o = inicio; }
	u8() { if (this.o + 1 > this.b.length) throw new Error("corto"); return this.b[this.o++]; }
	u32() { if (this.o + 4 > this.b.length) throw new Error("corto"); const v = this.dv.getUint32(this.o, true); this.o += 4; return v; }
	str(max = 32) {
		const n = this.u8();
		if (n > max || this.o + n > this.b.length) throw new Error("corto");
		const s = dec.decode(this.b.subarray(this.o, this.o + n));
		this.o += n;
		return s;
	}
	fin() { if (this.o !== this.b.length) throw new Error("sobran bytes"); }
}

async function tokenDe(secreto, origen) {
	const key = await crypto.subtle.importKey("raw", enc.encode(secreto), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
	const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, enc.encode(origen)));
	return Array.from(mac.slice(0, 8), (x) => x.toString(16).padStart(2, "0")).join("");
}

// ---------------------------------------------------------------- Sala (Durable Object)
//
// Estado que debe sobrevivir a la hibernación: SOLO en los attachments de los WebSocket (no se usa storage, así no se gastan
// las 100 000 escrituras diarias del plan gratuito). El anfitrión guarda además la configuración de la sala (`cfg`) y las marcas
// de las uniones del último minuto (`uniones`). Los mapas en memoria (anfitrión, id -> invitado) se reconstruyen en el
// constructor al despertar; las cubetas de ancho de banda y los contadores de mensajes de control son efímeros.

export class Sala {
	constructor(ctx, env) {
		this.ctx = ctx;
		this.env = env;
		this.host = null;          // WebSocket del anfitrión (aunque aún no haya saludado)
		this.hostA = null;         // su attachment: {rol, sala, hello, t, f, gone, cfg: {version, max, locked, secreto}, uniones: [ms]}
		this.invitados = new Map(); // id -> WebSocket de invitados ya admitidos
		this.cache = new WeakMap(); // ws -> attachment
		this.cubetas = new Map();  // clave de conexión -> {fichas, t}
		this.control = new WeakMap(); // ws -> {t, n} (ventana de 1 s de mensajes de control)
		for (const ws of ctx.getWebSockets()) {
			const a = ws.deserializeAttachment();
			if (!a || a.gone) continue;
			this.cache.set(ws, a);
			if (a.rol === "host") { this.host = ws; this.hostA = a; }
			else if (a.rol === "join" && a.id > 0) this.invitados.set(a.id, ws);
		}
	}

	att(ws) {
		let a = this.cache.get(ws);
		if (a) return a;
		a = ws.deserializeAttachment() || {};
		if (a.rol === "host" && this.hostA && !this.hostA.gone) return this.hostA;   // misma sala, una sola copia del anfitrión
		this.cache.set(ws, a);
		return a;
	}

	guardar(ws, a) { try { ws.serializeAttachment(a); } catch (_) { /* ya cerrada */ } }
	hostListo() { return this.host && this.hostA && this.hostA.hello && !this.hostA.gone; }

	async fetch(request) {
		const rol = request.headers.get("X-Rol");
		const sala = request.headers.get("X-Sala");
		const ip = request.headers.get("X-Ip") || "";
		if (rol === "host" && this.host && this.hostA && !this.hostA.gone) return new Response("Sala ocupada", { status: 409 });
		// Demasiadas conexiones abiertas en la sala: se rechaza sin llegar a aceptarla como hibernable.
		if (this.ctx.getWebSockets().length > MAX_SOCKETS) return this.rechazar("La sala está llena");
		if (rol === "join" && !this.hostListo()) return this.rechazar("Sala no encontrada");
		const par = new WebSocketPair();
		const [cliente, servidor] = Object.values(par);
		this.ctx.acceptWebSocket(servidor);
		const a = { rol, sala, ip, hello: false, id: 0, f: 0, t: Date.now(), gone: false };
		servidor.serializeAttachment(a);
		this.cache.set(servidor, a);
		if (rol === "host") { this.host = servidor; this.hostA = a; }
		await this.programarAlarma(Date.now() + HELLO_MS);
		return new Response(null, { status: 101, webSocket: cliente });
	}

	/** Acepta (sin hibernación), envía ERROR y cierra con demora. */
	rechazar(motivo) {
		const par = new WebSocketPair();
		const [cliente, servidor] = Object.values(par);
		servidor.accept();
		try { servidor.send(msg(T.ERROR, campoStr(motivo, 64))); } catch (_) { /* cerrada */ }
		cerrarLuego(servidor, 1000, motivo);
		return new Response(null, { status: 101, webSocket: cliente });
	}

	/** Solo programa la alarma si no hay otra pendiente (cada setAlarm es una escritura del plan gratuito). */
	async programarAlarma(cuando) {
		const actual = await this.ctx.storage.getAlarm();
		if (actual === null) await this.ctx.storage.setAlarm(cuando);
	}

	/** Cierra a quien no haya enviado su HELLO a tiempo. */
	async alarm() {
		const ahora = Date.now();
		let proxima = 0;
		for (const ws of this.ctx.getWebSockets()) {
			const a = this.att(ws);
			if (a.hello || a.gone) continue;
			if (ahora - a.t >= HELLO_MS) this.cerrar(ws, 1008, "HELLO tardío");
			else proxima = proxima === 0 ? a.t + HELLO_MS : Math.min(proxima, a.t + HELLO_MS);
		}
		if (proxima > 0) await this.ctx.storage.setAlarm(proxima);
	}

	/** Da la conexión por terminada; con `demora` el cierre real espera para que lo ya enviado (ERROR, el rechazo del
	 *  anfitrión) llegue antes: el cliente de Godot descarta lo que llega junto con el cierre. */
	cerrar(ws, codigo, motivo, demora = false) {
		const a = this.att(ws);
		a.gone = true;
		this.guardar(ws, a);
		if (demora) cerrarLuego(ws, codigo, motivo);
		else { try { ws.close(codigo, motivo); } catch (_) { /* ya cerrada */ } }
		this.alSalir(ws, a);
	}

	falta(ws, a) {
		a.f = (a.f || 0) + 1;
		if (a.f >= MAX_FALTAS) { this.cerrar(ws, 1008, "Demasiadas faltas"); return; }
		this.guardar(ws, a);
	}

	error(ws, motivo) {
		try { ws.send(msg(T.ERROR, campoStr(motivo, 64))); } catch (_) { /* cerrada */ }
		this.cerrar(ws, 1000, motivo, true);
	}

	/** Efectos de que una conexión se haya ido (una sola vez por conexión). */
	alSalir(ws, a) {
		if (a.salida) return;
		a.salida = true;
		this.guardar(ws, a);
		this.cubetas.delete(a.rol === "host" ? "h" : a.id || 0);
		if (a.rol === "host") {
			if (this.hostA === a) { this.host = null; this.hostA = null; }
			if (!a.hello) return;
			// La sala se cierra: todos los invitados reciben el motivo y se desconectan.
			const gs = Array.from(this.invitados.values());
			this.invitados.clear();
			for (const g of gs) { if (!this.att(g).gone) this.error(g, "El anfitrión ha cerrado la partida"); }
		} else if (a.rol === "join" && a.id > 0) {
			this.invitados.delete(a.id);
			if (!a.kick && this.hostListo()) {
				try { this.host.send(msg(T.PEER_LEFT, campoU32(a.id))); } catch (_) { /* cerrada */ }
			}
		}
	}

	async webSocketClose(ws, codigo, motivo, limpio) {
		const a = this.att(ws);
		a.gone = true;
		this.guardar(ws, a);
		try { ws.close(codigo, motivo); } catch (_) { /* nada */ }
		this.alSalir(ws, a);
	}

	async webSocketError(ws) { await this.webSocketClose(ws, 1011, "error", false); }

	async webSocketMessage(ws, mensaje) {
		const a = this.att(ws);
		if (a.gone) return;
		if (typeof mensaje === "string") { this.falta(ws, a); return; }
		const largo = mensaje.byteLength;
		if (largo < 1) { this.falta(ws, a); return; }
		const tipo = new Uint8Array(mensaje, 0, 1)[0];
		const esHost = a.rol === "host";

		if (tipo === T.DATA) {
			if (!a.hello) { this.falta(ws, a); return; }
			if (largo > (esHost ? MAX_HOST_A_GUEST : MAX_GUEST_A_HOST)) { this.cerrar(ws, 1009, "Mensaje demasiado grande"); return; }
			this.reenviar(ws, a, mensaje);
			return;
		}
		// Mensajes de control: más de MAX_CONTROL_POR_S por segundo es una falta.
		const ahora = Date.now();
		let c = this.control.get(ws);
		if (!c || ahora - c.t >= 1000) { c = { t: ahora, n: 0 }; this.control.set(ws, c); }
		if (++c.n > MAX_CONTROL_POR_S) { this.falta(ws, a); return; }
		if (largo > MAX_CONTROL) { this.falta(ws, a); return; }
		try {
			await this.tratarControl(ws, a, tipo, mensaje, esHost);
		} catch (e) {
			this.falta(ws, a);
		}
	}

	async tratarControl(ws, a, tipo, mensaje, esHost) {
		const r = new Lector(mensaje, 1);
		switch (tipo) {
			case T.HELLO_HOST: {
				if (!esHost || a.hello) throw new Error("hello");
				const proto = r.str(); const version = r.str(); const max = r.u8(); r.fin();
				if (proto !== PROTO) { this.error(ws, "Versiones distintas del juego"); return; }
				if (max < 1 || max > 3) throw new Error("max");
				const secreto = Array.from(crypto.getRandomValues(new Uint8Array(32)), (x) => x.toString(16).padStart(2, "0")).join("");
				a.cfg = { version, max, locked: false, secreto };
				a.uniones = [];
				a.hello = true;
				this.guardar(ws, a);
				ws.send(msg(T.ROOM, campoStr(a.sala)));
				return;
			}
			case T.HELLO_JOIN: {
				if (esHost || a.hello) throw new Error("hello");
				const proto = r.str(); const version = r.str(); const sala = r.str(); r.fin();
				if (proto !== PROTO) { this.error(ws, "Versiones distintas del juego"); return; }
				if (sala.toUpperCase() !== a.sala) throw new Error("sala");
				if (!this.hostListo()) { this.error(ws, "Sala no encontrada"); return; }
				const h = this.hostA;
				// Límite de intentos de unión por minuto en esta sala (marcas guardadas en el attachment del anfitrión)
				const ahora = Date.now();
				h.uniones = (h.uniones || []).filter((t) => ahora - t < 60000);
				if (h.uniones.length >= UNIONES_POR_MIN) { this.error(ws, "Demasiados intentos; espera unos minutos"); return; }
				h.uniones.push(ahora);
				this.guardar(this.host, h);
				if (version !== h.cfg.version) { this.error(ws, "Versiones distintas del juego"); return; }
				if (this.invitados.size >= h.cfg.max) { this.error(ws, "La sala está llena"); return; }
				if (h.cfg.locked) { this.error(ws, "La partida ya ha empezado"); return; }
				// Id único y token del origen (HMAC de la IPv4 o del /64 en IPv6)
				let id;
				do { id = 2 + (crypto.getRandomValues(new Uint32Array(1))[0] % 2147483646); } while (this.invitados.has(id));
				a.hello = true;
				a.id = id;
				a.token = await tokenDe(h.cfg.secreto, a.ip || "");
				if (!this.hostListo()) { this.error(ws, "Sala no encontrada"); return; }   // el anfitrión se fue durante el await
				this.invitados.set(id, ws);
				this.guardar(ws, a);
				ws.send(msg(T.JOINED, campoU32(id)));
				this.host.send(msg(T.PEER_JOINED, campoU32(id), campoStr(a.token, 16)));
				return;
			}
			case T.LOCK:
			case T.UNLOCK: {
				if (!esHost || !a.hello) throw new Error("rol");
				r.fin();
				a.cfg.locked = tipo === T.LOCK;
				this.guardar(ws, a);
				return;
			}
			case T.KICK: {
				if (!esHost || !a.hello) throw new Error("rol");
				const id = r.u32(); r.fin();
				const g = this.invitados.get(id);
				if (!g) throw new Error("kick");
				const ga = this.att(g);
				ga.kick = true;
				this.guardar(g, ga);   // antes de cerrar: así alSalir no envía un PEER_LEFT duplicado
				try { ws.send(msg(T.PEER_LEFT, campoU32(id))); } catch (_) { /* cerrada */ }
				this.cerrar(g, 1000, "Expulsado", true);
				return;
			}
			default:
				throw new Error("tipo");
		}
	}

	/** DATA: cabecera u8 tipo, u32 peer, u8 canal, u8 modo, carga (>= 1 byte). */
	reenviar(ws, a, mensaje) {
		if (mensaje.byteLength < 8) { this.falta(ws, a); return; }
		const dv = new DataView(mensaje);
		const destino = dv.getUint32(1, true);
		const canal = dv.getUint8(5);
		const modo = dv.getUint8(6);
		if (canal > 5 || modo > 2) { this.falta(ws, a); return; }
		let objetivo;
		let origen;
		if (a.rol === "join") {
			if (destino !== 1 || !a.id) { this.falta(ws, a); return; }
			objetivo = this.hostListo() ? this.host : null;
			origen = a.id;
		} else {
			objetivo = this.invitados.get(destino);
			origen = 1;
			if (!objetivo) { this.falta(ws, a); return; }
		}
		if (!objetivo) return;
		// Cubeta por conexión de origen; la del anfitrión es `max` veces mayor (reparte a todos los invitados).
		const mult = a.rol === "host" ? (a.cfg ? a.cfg.max : 1) : 1;
		if (!this.fichas(a.rol === "host" ? "h" : a.id, mensaje.byteLength, mult)) {
			// Un mensaje fiable nunca se descarta en silencio (rompería el flujo): se corta la conexión.
			if (modo === 2) this.error(ws, "Demasiado tráfico; conexión cerrada");   // igual que el relevo local
			return;
		}
		const copia = new Uint8Array(mensaje.byteLength);
		copia.set(new Uint8Array(mensaje));
		new DataView(copia.buffer).setUint32(1, origen, true);
		try { objetivo.send(copia); } catch (_) { /* cerrada */ }
	}

	/** Cubeta de fichas: 300 KB/s con ráfaga de 1 MB por conexión (multiplicados por `mult`). */
	fichas(clave, bytes, mult) {
		const ahora = Date.now();
		const tope = BW_RAFAGA * mult;
		let c = this.cubetas.get(clave);
		if (!c) { c = { fichas: tope, t: ahora }; this.cubetas.set(clave, c); }
		c.fichas = Math.min(tope, c.fichas + ((ahora - c.t) / 1000) * BW_RATE * mult);
		c.t = ahora;
		if (c.fichas < bytes) return false;
		c.fichas -= bytes;
		return true;
	}
}
