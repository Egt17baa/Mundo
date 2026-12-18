shader_type spatial;
render_mode shadows_disabled;
// Farol o antorcha: casi apagado de día y muy luminoso de noche (g_night).
#include "res://scripts/view/weather_common.gdshaderinc"
uniform vec3 glow : source_color = vec3(1.0, 0.6, 0.22);

void fragment() {
	ALBEDO = glow * 0.35;
	EMISSION = glow * (0.12 + 3.2 * g_night);
	ROUGHNESS = 0.6;
}
