shader_type spatial;
render_mode cull_disabled, fog_disabled;
// Hierba y flores decorativas (MultiMesh): color por vértice, viento (ráfagas globales), lluvia, sombras de nubes y niebla de guerra.
#include "res://scripts/view/fog_common.gdshaderinc"
#include "res://scripts/view/weather_common.gdshaderinc"

varying vec3 wpos;
varying float cshade;
varying float hgt;   // altura de la brizna sobre el suelo (en el fragmento VERTEX está en espacio de vista)

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	cshade = wx_cloud_shade(MODEL_MATRIX[3].xz, TIME);
	hgt = max(VERTEX.y, 0.0);
	vec3 off = wx_wind(MODEL_MATRIX[3].xyz, max(VERTEX.y, 0.0) * 0.5, TIME);
	VERTEX += off + vec3(sin(TIME * 1.8 + wpos.x * 0.8 + wpos.z * 0.6) * 0.03 * max(VERTEX.y, 0.0), 0.0, 0.0);
}

void fragment() {
	float fv = fog_value(wpos.xz);
	if (fv > 0.6) {
		discard;
	}
	vec3 c = COLOR.rgb;   // MeshUtil ya guarda los colores en lineal
	c *= (0.8 + 0.4 * hgt / max(hgt + 1.0, 1.0)) * (1.0 - 0.3 * g_wet) * cshade;
	c = fog_explored(c, fv);
	float fa = wx_fog_amount(length(VERTEX));
	ALBEDO = c * (1.0 - fa);
	EMISSION = g_fog.rgb * fa;
	ROUGHNESS = mix(1.0, 0.5, g_wet);
	SPECULAR = 0.2;
}
