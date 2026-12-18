shader_type spatial;
render_mode fog_disabled;   // la zona sin explorar debe verse negra, sin velo de distancia
// Terreno: color por vértice + variación fina + niebla de guerra (textura de Fog, canal alfa = oscuridad).

uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform bool fog_on = false;
uniform vec2 map_size_m = vec2(200.0, 200.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 c = pow(COLOR.rgb, vec3(2.2));  // los colores de vértice están en sRGB
	vec2 cell = floor(wpos.xz * 1.6);
	c *= 0.93 + 0.14 * hash(cell);
	if (fog_on) {
		vec2 uv = wpos.xz / map_size_m;
		// Fuera del mapa se extiende el estado del borde (el anillo se descubre desde los bordes).
		float f = texture(fog_tex, clamp(uv, vec2(0.0), vec2(1.0))).a;
		c = mix(c, vec3(0.0005, 0.001, 0.002), f);
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
