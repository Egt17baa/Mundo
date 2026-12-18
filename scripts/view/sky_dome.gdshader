shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, fog_disabled, shadows_disabled;
// Cúpula de cielo: HDRI (Poly Haven, CC0) con el tinte y el brillo del cielo actual, sol y luna, estrellas de noche
// y nubes que se oscurecen con el mal tiempo. Sigue a la cámara (la mueve `Atmosphere`).

uniform sampler2D hdri : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 tint = vec3(1.0);        // tinte según la hora (relativo al cielo de día)
uniform float energy = 1.0;           // brillo general (0 = noche cerrada)
uniform float night = 0.0;            // 0 día, 1 noche (estrellas)
uniform float overcast = 0.0;         // 0 despejado, 1 cubierto
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_col : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 haze_col : source_color = vec3(0.8, 0.82, 0.85);   // bruma del horizonte (también bajo el horizonte)
uniform float yaw = 0.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 dir = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
	vec2 uv = vec2(atan(dir.x, -dir.z) / TAU + 0.5 + yaw, acos(clamp(dir.y, -1.0, 1.0)) / PI);
	vec3 sky = min(textureLod(hdri, uv, 0.0).rgb, vec3(2.2));   // se recorta el sol del HDRI (el sol es el nuestro)
	float lum = dot(sky, vec3(0.2126, 0.7152, 0.0722));
	sky = mix(sky, vec3(lum) * vec3(0.72, 0.76, 0.82), overcast * 0.85);   // nubes grises
	sky *= tint * energy * (1.0 - 0.4 * overcast);

	// Halo del sol (cálido y ancho al amanecer y al atardecer).
	float sd = max(dot(dir, sun_dir), 0.0);
	float low = 1.0 - clamp(sun_dir.y * 2.5, 0.0, 1.0);
	sky += sun_col * (pow(sd, 8.0) * (0.12 + 0.5 * low) + pow(sd, 400.0) * 3.0 * (1.0 - overcast * 0.85)) * step(-0.05, sun_dir.y);
	// Disco del sol.
	sky += sun_col * 6.0 * smoothstep(0.99955, 0.99985, sd) * step(0.0, sun_dir.y) * (1.0 - overcast);
	// Luna y estrellas.
	float md = max(dot(dir, moon_dir), 0.0);
	sky += vec3(0.75, 0.82, 1.0) * (smoothstep(0.9993, 0.9996, md) * 2.2 + pow(md, 60.0) * 0.12) * night * (1.0 - overcast);
	vec3 sp = dir * 140.0;
	float star = step(0.9975, hash13(floor(sp))) * (0.5 + 0.5 * sin(TIME * 2.0 + hash13(floor(sp) + 7.0) * 40.0));
	sky += vec3(0.9, 0.95, 1.0) * star * night * (1.0 - overcast) * smoothstep(0.0, 0.25, dir.y);

	// Bajo el horizonte y en el borde: bruma.
	float below = smoothstep(0.06, -0.12, dir.y);
	float edge = smoothstep(0.22, 0.0, dir.y) * 0.6;
	vec3 haze = haze_col * energy;
	sky = mix(sky, haze, clamp(below + edge * (0.4 + 0.6 * overcast), 0.0, 1.0));
	ALBEDO = sky;
}
