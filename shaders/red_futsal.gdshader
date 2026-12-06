shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 color_hilo : source_color = vec4(0.93, 0.95, 0.97, 0.86);
uniform float tamano_celda_m : hint_range(0.04, 0.25) = 0.10;
uniform float grosor_hilo : hint_range(0.04, 0.30) = 0.12;
uniform float ancho_panel : hint_range(0.2, 4.0) = 3.16;
uniform float alto_panel : hint_range(0.2, 3.0) = 2.08;

uniform vec3 impacto_pos_local = vec3(0.85, 1.0, 0.0);
uniform vec3 impacto_dir_local = vec3(1.0, 0.0, 0.0);
uniform float impacto_intensidad : hint_range(0.0, 2.0) = 0.0;
uniform float impacto_tiempo : hint_range(0.0, 100.0) = 99.0;
uniform mat4 porteria_world = mat4(1.0);
uniform mat4 inv_porteria_world = mat4(1.0);

varying float v_tension_onda;

void vertex() {
	v_tension_onda = 0.0;
	if (impacto_intensidad > 0.001 && impacto_tiempo < 1.25) {
		vec3 pos_mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 pos_arco = (inv_porteria_world * vec4(pos_mundo, 1.0)).xyz;

		float pin_frente = smoothstep(0.04, 0.32, pos_arco.x);
		float pin_suelo = smoothstep(0.02, 0.18, pos_arco.y);
		float pin = pin_frente * pin_suelo;

		float dist = distance(pos_arco, impacto_pos_local);
		float radio_bolsillo = 0.95;
		float perfil_bolsillo = exp(-(dist * dist) / (radio_bolsillo * radio_bolsillo));
		float env_tiempo = exp(-4.1 * impacto_tiempo);
		float empuje_principal = sin(min(impacto_tiempo * 10.2, 3.14159265)) * exp(-2.1 * impacto_tiempo);
		float onda_secundaria = sin(dist * 7.2 - impacto_tiempo * 21.0) * exp(-dist * 1.35) * env_tiempo * 0.24;
		float magnitud = impacto_intensidad * (perfil_bolsillo * max(0.0, empuje_principal) * 0.56 + onda_secundaria) * pin;

		vec3 dir_empuje = normalize(impacto_dir_local + vec3(0.35, -0.06, 0.0));
		vec3 delta_arco = dir_empuje * magnitud;
		vec3 delta_mundo = mat3(porteria_world) * delta_arco;
		vec3 bx = MODEL_MATRIX[0].xyz;
		vec3 by = MODEL_MATRIX[1].xyz;
		vec3 bz = MODEL_MATRIX[2].xyz;
		VERTEX += vec3(dot(delta_mundo, bx), dot(delta_mundo, by), dot(delta_mundo, bz));
		v_tension_onda = clamp(abs(magnitud) * 1.85, 0.0, 1.0);
	}
}

void fragment() {
	vec2 pos_m = UV * vec2(ancho_panel, alto_panel);
	vec2 celda = fract(pos_m / max(tamano_celda_m, 0.01));
	vec2 dist_borde = min(celda, 1.0 - celda);
	float umbral = grosor_hilo * 0.5;
	float hilo_u = 1.0 - smoothstep(umbral * 0.65, umbral * 1.15, dist_borde.x);
	float hilo_v = 1.0 - smoothstep(umbral * 0.65, umbral * 1.15, dist_borde.y);
	float malla = max(hilo_u, hilo_v);
	if (malla < 0.05) {
		discard;
	}
	ALBEDO = mix(color_hilo.rgb, vec3(1.0), v_tension_onda * 0.25);
	ALPHA = clamp(malla * color_hilo.a, 0.0, 1.0);
}
