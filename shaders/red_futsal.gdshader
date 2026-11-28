shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec4 color_hilo : source_color = vec4(0.93, 0.95, 0.97, 0.86);
uniform float tamano_celda_m : hint_range(0.04, 0.25) = 0.10;
uniform float grosor_hilo : hint_range(0.04, 0.30) = 0.12;
uniform float ancho_panel : hint_range(0.2, 4.0) = 3.16;
uniform float alto_panel : hint_range(0.2, 3.0) = 2.08;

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
	ALBEDO = color_hilo.rgb;
	ALPHA = clamp(malla * color_hilo.a, 0.0, 1.0);
}
