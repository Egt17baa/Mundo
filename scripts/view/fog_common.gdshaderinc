// Utilidades compartidas por los shaders del terreno, el agua y la vegetación decorativa:
// ruido de valor y niebla de guerra suave (textura de Fog, canal alfa = oscuridad).
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform bool fog_on = false;
uniform vec2 map_size_m = vec2(200.0, 200.0);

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

// Oscuridad de la niebla (0 visible, ~0,6 explorado, 1 sin explorar) difuminada con 9 muestras.
float fog_value(vec2 xz) {
	vec2 uv = clamp(xz / map_size_m, vec2(0.0), vec2(1.0));
	vec2 px = 1.35 / vec2(textureSize(fog_tex, 0));
	float s = texture(fog_tex, uv).a * 4.0;
	s += texture(fog_tex, uv + vec2(px.x, 0.0)).a * 2.0;
	s += texture(fog_tex, uv - vec2(px.x, 0.0)).a * 2.0;
	s += texture(fog_tex, uv + vec2(0.0, px.y)).a * 2.0;
	s += texture(fog_tex, uv - vec2(0.0, px.y)).a * 2.0;
	s += texture(fog_tex, uv + px).a;
	s += texture(fog_tex, uv - px).a;
	s += texture(fog_tex, uv + vec2(px.x, -px.y)).a;
	s += texture(fog_tex, uv + vec2(-px.x, px.y)).a;
	float f = s / 16.0;
	// Borde orgánico: el contorno se deforma con un ruido lento.
	f += (fx_noise(xz * 0.35) - 0.5) * 0.14;
	return f;
}

// Cantidad de zona sin explorar (0-1) y su color: azul muy oscuro con un leve patrón.
float fog_unexplored(vec3 wp) {
	return fog_on ? smoothstep(0.68, 0.92, fog_value(wp.xz)) : 0.0;
}

vec3 fog_dark_color(vec3 wp) {
	float diag = sin((wp.x + wp.z) * 1.7 + fx_noise(wp.xz * 0.5) * 5.0);
	float pat = smoothstep(0.82, 1.0, diag) * 0.5 + fx_noise(wp.xz * 0.9) * 0.5;
	return (vec3(0.02, 0.036, 0.085) + vec3(0.012, 0.022, 0.05) * pat) * 0.6;
}

// Zona explorada pero sin visión: desaturada y oscura (0 = visible, 1 = sin visión).
vec3 fog_explored(vec3 c, vec3 wp) {
	if (!fog_on) {
		return c;
	}
	float e = smoothstep(0.18, 0.5, fog_value(wp.xz));
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 dim = mix(c, vec3(l) * vec3(0.78, 0.88, 1.0), 0.7) * 0.5;
	return mix(c, dim, e);
}

// Aplica toda la niebla al color (para materiales que no usan emisión).
vec3 fog_apply(vec3 c, vec3 wp) {
	return mix(fog_explored(c, wp), fog_dark_color(wp), fog_unexplored(wp));
}
