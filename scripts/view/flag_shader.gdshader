shader_type spatial;
render_mode cull_disabled, unshaded;
// Bandera del equipo que ondea: el movimiento crece hacia el borde libre (x local > 0).
uniform vec4 flag_color : source_color = vec4(0.2, 0.4, 1.0, 1.0);

void vertex() {
	float k = clamp(VERTEX.x + 0.55, 0.0, 2.0);   // la tela mide 1,1 m y está centrada
	VERTEX.z += sin(VERTEX.x * 5.0 - TIME * 6.0) * 0.1 * k;
	VERTEX.y += sin(VERTEX.x * 3.0 - TIME * 4.0) * 0.04 * k;
}

void fragment() {
	// Ligero degradado para dar relieve a la tela.
	float s = 0.85 + 0.15 * sin(UV.x * 12.0 - TIME * 6.0);
	ALBEDO = flag_color.rgb * s;
}
