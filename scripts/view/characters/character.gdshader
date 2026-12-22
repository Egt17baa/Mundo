shader_type spatial;
// Material de las personas (personajes con esqueleto). Un ShaderMaterial compartido por modelo y época.
// COLOR.a = 1: píxel del atlas del personaje (con tinte de época);
// COLOR.a < 0.75: color plano del vértice (casco, capa del equipo, arma); un valor intermedio marca metal y
// COLOR.a entre 0,5 y 0,75, una pieza luminosa (visores, circuitos).
// `synth` blanquea el atlas como cerámica (androide) y `pale` lo aclara (túnica del oráculo).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 tint = vec3(1.0);
uniform float saturation = 1.0;
uniform float rough = 0.7;
uniform sampler2D team_mask : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform vec3 team_col = vec3(0.5);
uniform float synth = 0.0;
uniform float pale = 0.0;
global uniform float g_night;

void fragment() {
	vec4 texel = texture(albedo_tex, UV);
	vec3 tex = texel.rgb;
	float l = dot(tex, vec3(0.299, 0.587, 0.114));
	tex = mix(vec3(l), tex, saturation) * tint;
	float flat_k = 1.0 - step(0.75, COLOR.a);
	float glow = flat_k * step(0.5, COLOR.a);
	float metal = flat_k * clamp(COLOR.a * 1.4, 0.0, 1.0) * (1.0 - glow);
	tex = mix(tex, vec3(0.42 + 0.3 * l), synth);
	tex = mix(tex, vec3(0.5 + 0.45 * l, 0.5 + 0.43 * l, 0.44 + 0.4 * l), pale);
	// Color del equipo en la prenda superior: el atlas guarda esa prenda en gris claro (con sus arrugas) y la máscara
	// indica cuánto se tiñe (0 = nada).
	float tm = texture(team_mask, UV).r * (1.0 - flat_k) * (1.0 - 0.65 * pale);
	vec3 team_cloth = team_col * clamp(l * 1.15, 0.0, 1.2);
	tex = mix(tex, team_cloth, tm);
	ALBEDO = mix(tex, COLOR.rgb, flat_k);
	// Pelo y cejas son tarjetas con transparencia dentro del atlas (solo cuenta el alfa del píxel del atlas)
	ALPHA = mix(texel.a, 1.0, flat_k);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	METALLIC = metal;
	ROUGHNESS = mix(rough, 0.45, metal);
	// Legibilidad: un poco de luz propia y un contorno frío (luz de borde) que crecen de noche, para que las
	// personas no se vuelvan siluetas negras sobre la hierba oscura.
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = ALBEDO * (0.05 + 0.2 * g_night + 1.3 * glow) + vec3(0.6, 0.7, 0.9) * rim * (0.08 + 0.24 * g_night);
}
