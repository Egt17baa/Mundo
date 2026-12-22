// Utilidades compartidas por los shaders del terreno, el agua y la vegetación decorativa:
// ruido de valor y niebla de guerra suave (textura de Fog, canal alfa = oscuridad).
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform bool fog_on = false;
uniform vec2 map_size_m = vec2(240.0, 240.0);

float fx_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float fx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fx_hash(i);
	float b = fx_hash(i + vec2(1.0, 0.0));
	float c = fx_hash(i + vec2(0.0, 1.0));
	float d = fx_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Oscuridad de la niebla de guerra (0 visible, ~0,6 explorado, 1 sin explorar): una sola lectura bilineal de la
// textura (celdas de 2 m) y un borde orgánico leve. Los umbrales de abajo son estrechos: el contorno sale nítido.
float fog_value(vec2 xz) {
	if (!fog_on) {
		return 0.0;
	}
	vec2 uv = clamp(xz / map_size_m, vec2(0.0), vec2(1.0));
	float f = texture(fog_tex, uv).a;
	f += (fx_noise(xz * 0.45) - 0.5) * 0.08;
	// Fuera del mapa jugable la vista se cierra enseguida: sin esto, el borde de la textura se estira en franjas rectas.
	vec2 o = max(max(-xz, xz - map_size_m), vec2(0.0));
	f = mix(f, 1.0, smoothstep(0.5, 5.0, length(o) + (fx_noise(xz * 0.35) - 0.5) * 2.0));
	return f;
}

// Cantidad de zona sin explorar (0-1): azul muy oscuro con un leve patrón.
float fog_unexplored(float f) {
	return fog_on ? smoothstep(0.77, 0.83, f) : 0.0;
}

vec3 fog_dark_color(vec3 wp) {
	float diag = sin((wp.x + wp.z) * 1.7 + fx_noise(wp.xz * 0.5) * 5.0);
	float pat = smoothstep(0.82, 1.0, diag) * 0.5 + fx_noise(wp.xz * 0.9) * 0.5;
	return (vec3(0.02, 0.036, 0.085) + vec3(0.012, 0.022, 0.05) * pat) * 0.5;
}

// Zona explorada pero sin visión: oscura y fría, sin velo gris.
vec3 fog_explored(vec3 c, float f) {
	if (!fog_on) {
		return c;
	}
	float e = smoothstep(0.26, 0.34, f);
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 dim = mix(c, vec3(l) * vec3(0.7, 0.84, 1.0), 0.6) * 0.42;
	return mix(c, dim, e);
}

// Aplica toda la niebla de guerra al color (para materiales que no usan emisión).
vec3 fog_apply(vec3 c, vec3 wp) {
	float f = fog_value(wp.xz);
	return mix(fog_explored(c, f), fog_dark_color(wp), fog_unexplored(f));
}
