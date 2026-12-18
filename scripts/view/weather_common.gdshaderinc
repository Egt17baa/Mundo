// Utilidades de clima compartidas por los shaders (variables globales declaradas en project.godot):
//   g_wet    0-1  suelo y materiales mojados (lluvia)
//   g_cloud  0-1  cobertura de nubes (sombras móviles)
//   g_wind   viento (dirección x fuerza) para hierba y árboles
//   g_night  0-1  noche (enciende las emisiones de farolas y antorchas)
global uniform float g_wet;
global uniform float g_cloud;
global uniform vec2 g_wind;
global uniform float g_night;
global uniform vec4 g_fog;   // rgb = color de la niebla del entorno (lineal), a = densidad

float wx_hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float wx_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(wx_hash(i), wx_hash(i + vec2(1.0, 0.0)), f.x), mix(wx_hash(i + vec2(0.0, 1.0)), wx_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Sombra de las nubes (1 = sol directo): manchas grandes que derivan con el viento.
float wx_cloud_shade(vec2 xz, float t) {
	vec2 q = xz * 0.012 + g_wind * t * 0.004;
	float n = wx_noise(q) * 0.65 + wx_noise(q * 2.7 + 11.0) * 0.35;
	float cover = smoothstep(0.62 - g_cloud * 0.35, 0.9 - g_cloud * 0.2, n);
	return 1.0 - cover * (0.1 + 0.32 * g_cloud);
}

// Desplazamiento del viento para un punto del mundo `wp` y una altura `h` sobre el suelo.
vec3 wx_wind(vec3 wp, float h, float t) {
	float gust = sin(t * 1.3 + wp.x * 0.35 + wp.z * 0.25) * 0.6 + sin(t * 2.7 + wp.x * 0.9 - wp.z * 0.7) * 0.4;
	float k = (0.45 + length(g_wind)) * gust;
	return vec3(g_wind.x, 0.0, g_wind.y) * k * h;
}

// Niebla atmosférica a mano (los shaders con `fog_disabled`, como el terreno, no usan la del entorno): fracción de niebla.
float wx_fog_amount(float dist) {
	return clamp(1.0 - exp(-g_fog.a * dist), 0.0, 0.92);
}
