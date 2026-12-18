shader_type spatial;
render_mode fog_disabled;   // el velo del entorno taparía el borde de la niebla de guerra
// Terreno PBR: cuatro capas reales (hierba, tierra, roca, arena) mezcladas según la pendiente, la altura, el ruido
// y la cercanía a las bases (UV2.x = tierra pisada, UV2.y = arena de orilla, calculadas en View3D). El color por
// vértice conserva la paleta del mapa; las texturas aportan el detalle. Antirrepetición: dos escalas mezcladas con
// un ruido de baja frecuencia. Lluvia = suelo oscuro y brillante. Sombras móviles de las nubes. Niebla de guerra.
#include "res://scripts/view/fog_common.gdshaderinc"
#include "res://scripts/view/weather_common.gdshaderinc"

uniform sampler2DArray t_alb : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2DArray t_nrm : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray t_rgh : filter_linear_mipmap, repeat_enable;
// Color medio lineal de cada textura del terreno (hierba, tierra, roca, arena).
const vec3 T_AVG[4] = vec3[](
	vec3(0.3095, 0.2270, 0.0999),
	vec3(0.1714, 0.1022, 0.0482),
	vec3(0.3813, 0.3231, 0.2582),
	vec3(0.2195, 0.1683, 0.1046)
);
uniform int quality = 2;   // 0: una escala, sin normales
uniform float water_y = -1.4;

varying vec3 wpos;
varying vec3 wnorm;
varying vec2 masks;

const float SC[4] = float[](0.5, 0.42, 0.3, 0.4);       // teselas por metro de cada capa
const float CHROMA[4] = float[](0.55, 0.45, 1.0, 0.5);

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = NORMAL;
	masks = UV2;
}

// Muestra una capa con dos escalas para romper la repetición.
vec4 layer_alb(int l, vec2 p, float mixk) {
	float s = SC[l];
	vec4 a = texture(t_alb, vec3(p * s, float(l)));
	if (quality > 0) {
		// Segunda escala girada (sin repetición apreciable).
		vec2 q = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) * s * 0.23;
		vec4 b = texture(t_alb, vec3(q, float(l)));
		a = mix(a, b, mixk);
	}
	return a;
}

vec3 layer_nrm(int l, vec2 p, float mixk) {
	float s = SC[l];
	vec3 a = texture(t_nrm, vec3(p * s, float(l))).xyz * 2.0 - 1.0;
	vec2 q = vec2(p.x * 0.8 - p.y * 0.6, p.x * 0.6 + p.y * 0.8) * s * 0.23;
	vec3 b = texture(t_nrm, vec3(q, float(l))).xyz * 2.0 - 1.0;
	return mix(a, b, mixk * 0.6);
}

float layer_rgh(int l, vec2 p) {
	return texture(t_rgh, vec3(p * SC[l], float(l))).r;
}

vec3 detail(vec3 tex, int l) {
	vec3 avg = T_AVG[l];
	float lt = dot(tex, vec3(0.2126, 0.7152, 0.0722));
	float la = dot(avg, vec3(0.2126, 0.7152, 0.0722));
	return pow(clamp(mix(vec3(lt / la), tex / max(avg, vec3(0.01)), CHROMA[l]), vec3(0.3), vec3(2.4)), vec3(1.7));
}

void fragment() {
	vec2 p = wpos.xz;
	vec3 n = normalize(wnorm);
	vec3 vc = pow(COLOR.rgb, vec3(2.2));   // paleta del mapa (los colores de vértice están en sRGB)
	vc = mix(vec3(dot(vc, vec3(0.299, 0.587, 0.114))), vc, 0.85) * vec3(0.66, 0.74, 0.6);
	float lum_vc = dot(vc, vec3(0.2126, 0.7152, 0.0722));

	// Máscaras.
	float macro = wx_noise(p * 0.05) * 0.6 + wx_noise(p * 0.13 + 5.0) * 0.4;
	float slope = 1.0 - clamp(n.y, 0.0, 1.0);
	float w_rock = smoothstep(0.2, 0.42, slope + (wx_noise(p * 0.7) - 0.5) * 0.08) + smoothstep(9.0, 14.0, wpos.y) * 0.8;
	w_rock = clamp(w_rock, 0.0, 1.0);
	float w_dirt = clamp(masks.x + smoothstep(0.66, 0.8, macro) * 0.28, 0.0, 1.0);
	float w_sand = clamp(masks.y, 0.0, 1.0);
	float w_grass = clamp(1.0 - max(max(w_dirt, w_rock), w_sand), 0.0, 1.0);
	float mixk = smoothstep(0.35, 0.65, wx_noise(p * 0.035 + 3.0));

	vec3 col = vec3(0.0);
	float rough = 0.0;
	vec3 tn = vec3(0.0);   // normal en tangente (mezcla, plano XZ)
	float tw = 0.0;
	float total = w_grass + w_dirt * (1.0 - w_rock) + w_rock + w_sand * (1.0 - w_rock);
	float wg = w_grass / total;
	float wd = w_dirt * (1.0 - w_rock) / total;
	float wr = w_rock / total;
	float ws = w_sand * (1.0 - w_rock) / total;

	if (wg > 0.01) {
		vec3 a = layer_alb(0, p, mixk).rgb;
		col += vc * detail(a, 0) * wg;
		rough += layer_rgh(0, p) * wg;
		if (quality > 0) { tn += layer_nrm(0, p, mixk) * wg; }
	}
	if (wd > 0.01) {
		vec3 a = layer_alb(1, p, mixk).rgb;
		col += vc * detail(a, 1) * 1.05 * wd;
		rough += layer_rgh(1, p) * wd;
		if (quality > 0) { tn += layer_nrm(1, p, mixk) * wd; }
	}
	if (ws > 0.01) {
		vec3 a = layer_alb(3, p, mixk).rgb;
		col += vc * detail(a, 3) * ws;
		rough += layer_rgh(3, p) * ws;
		if (quality > 0) { tn += layer_nrm(3, p, mixk) * ws; }
	}
	if (wr > 0.01) {
		// Roca: proyección triplanar para que los acantilados no se estiren.
		vec3 w = pow(abs(n), vec3(4.0));
		w /= (w.x + w.y + w.z);
		vec3 a = layer_alb(2, wpos.zy, mixk).rgb * w.x + layer_alb(2, p, mixk).rgb * w.y + layer_alb(2, wpos.xy, mixk).rgb * w.z;
		vec3 base = mix(vec3(lum_vc), vc, 0.3) * detail(a, 2) * 1.15;
		col += base * wr;
		rough += 0.9 * wr;
		if (quality > 0) { tn += layer_nrm(2, p, mixk) * wr; }
	}
	vec3 nn = n;
	if (quality > 0) {
		vec3 t = normalize(tn + vec3(0.0, 0.0, 0.0001));
		// Whiteout sobre la normal geométrica (el plano de proyección es XZ).
		nn = normalize(vec3(n.x + t.x * 0.9, n.y, n.z - t.y * 0.9));
	}
	// Orilla húmeda: más oscura y lisa cerca del agua.
	float shore = 1.0 - smoothstep(water_y + 0.05, water_y + 0.7, wpos.y);
	col *= 1.0 - 0.35 * shore;
	rough = mix(rough, 0.25, shore * 0.7);
	// Macro variación de brillo.
	col *= 0.9 + 0.2 * macro;
	// Lluvia y nubes.
	col *= 1.0 - 0.3 * g_wet;
	rough = mix(rough, 0.3, g_wet * 0.7);
	col *= wx_cloud_shade(p, TIME);
	// Niebla de guerra.
	float u = fog_unexplored(wpos);
	col = fog_explored(col, wpos);
	float fa = wx_fog_amount(length(VERTEX)) * (1.0 - u);
	ALBEDO = col * (1.0 - u) * (1.0 - fa);
	EMISSION = fog_dark_color(wpos) * u + g_fog.rgb * fa;
	ROUGHNESS = mix(clamp(rough, 0.2, 1.0), 1.0, u);
	SPECULAR = 0.3 * (1.0 - u);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
