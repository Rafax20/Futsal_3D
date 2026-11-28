shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 color_blanco : source_color = vec4(0.95, 0.96, 0.97, 1.0);
uniform vec4 color_rojo : source_color = vec4(0.84, 0.12, 0.12, 1.0);
uniform float ancho_franja : hint_range(0.05, 0.5) = 0.20;
uniform float aspereza : hint_range(0.0, 1.0) = 0.28;
uniform float metalico : hint_range(0.0, 1.0) = 0.12;

// 0 = poste vertical (franjas en Y), 1 = travesano horizontal (franjas en Z)
instance uniform int eje_franja = 0;

varying vec3 pos_local;

void vertex() {
	pos_local = VERTEX;
}

void fragment() {
	float coord: float = eje_franja == 0 ? (pos_local.y + 1.0005) : (pos_local.z + 1.5805);
	float indice: float = floor(coord / max(ancho_franja, 0.01));
	float paridad: float = mod(abs(indice), 2.0);
	vec3 albedo_final: vec3 = mix(color_rojo.rgb, color_blanco.rgb, step(0.5, paridad));
	ALBEDO = albedo_final;
	ROUGHNESS = aspereza;
	METALLIC = metalico;
	SPECULAR = 0.55;
}
