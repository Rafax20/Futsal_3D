class_name TouchControls
extends Control

## Módulo desacoplado de Controles Táctiles Dinámicos (Ataque vs. Defensa) y Gestos Swipe/Flick
## inspirado en FC Mobile y eFootball para Futsal_3D (Godot 4 Compatibility / GLES3).
##
## 1. Máquina de Estados de la UI conectada a `GestorPartido.posesion_cambiada`:
##    - MODO POSESIÓN (ATAQUE):
##      * Botón 1 (BotonPase):   PASE (Raso al pie / Swipe Up: Pase Elevado - Sombrerito)
##      * Botón 2 (BotonHueco):  HUECO (Pase filtrado con IA de conos de pase entre líneas)
##      * Botón 3 (BotonTiro):   TIRO (Normal potente / Swipe Down: Tiro Colocado Magnus / Swipe Up: Vaselina)
##      * Botón 4 (BotonSprint): ESPRINTAR (Aceleración en conducción)
##    - MODO SIN BALÓN (DEFENSA):
##      * Botón 1 (BotonPase):   CAMBIAR (Cambia al defensor más cercano al balón o línea de pase)
##      * Botón 2 (BotonHueco):  PRESIÓN 2° DEF (Ordena a un compañero IA presionar al portador)
##      * Botón 3 (BotonTiro):   ENTRADA / BARRIDA (Tackle defensivo o intercepción de pierna)
##      * Botón 4 (BotonSprint): ESPRINTAR + PRESIÓN (Carrera rápida de cierre hacia el balón)
##
## 2. Detección de Gestos Multitáctiles (`InputEventScreenTouch` y `InputEventScreenDrag`):
##    - Soporta deslizamiento vertical en BotonTiro (▲ Vaselina / ▼ Colocado) y BotonPase (▲ Elevado)
##      con indicadores de flechas sutiles y retroalimentación visual en tiempo real.

enum ModoHUD {
	ATAQUE = 0,
	DEFENSA = 1,
	SAQUE_PIE = 2,
	SAQUE_MANO = 3,
	TIRO_LIBRE = 4,
	CORNER = 5,
	PENAL_LANZADOR = 6,
	PENAL_PORTERO = 7
}

signal pase_solicitado(potencia: float, tipo_pase: int)
signal hueco_solicitado(potencia: float)
signal tiro_solicitado(potencia: float, tipo_tiro: int)
signal joystick_movido(direccion: Vector2)

@export var ruta_jugador: NodePath = ^"../../Jugadores/Local_Pivot"
@export var umbral_swipe_px: float = 28.0
@export var velocidad_carga_potencia: float = 1.65

# Referencias a nodos del Joystick Virtual
@onready var joystick_base: Control = $JoystickBase
@onready var joystick_pomo: Panel = $JoystickBase/Pomo

# Referencias al contenedor y a los 4 botones de acción contextuales
@onready var botones_accion: Control = get_node_or_null("BotonesAccion") as Control
@onready var btn_pase: Button = $BotonesAccion/BotonPase
@onready var btn_hueco: Button = $BotonesAccion/BotonHueco
@onready var btn_tiro: Button = $BotonesAccion/BotonTiro
@onready var btn_sprint: Button = $BotonesAccion/BotonSprint

# Referencias a Tiro Libre Swipe
@onready var contenedor_tiro_libre: Control = get_node_or_null("ContenedorTiroLibre")
@onready var btn_pase_corto: Button = get_node_or_null("ContenedorTiroLibre/BotonPaseCorto") as Button

# Indicadores sutiles de flechas Swipe (definidos en escena .tscn)
@onready var label_flecha_tiro_up: Label = get_node_or_null("BotonesAccion/BotonTiro/FlechaUpTiro") as Label
@onready var label_flecha_tiro_down: Label = get_node_or_null("BotonesAccion/BotonTiro/FlechaDownTiro") as Label
@onready var label_flecha_pase_up: Label = get_node_or_null("BotonesAccion/BotonPase/FlechaUpPase") as Label
@onready var label_gesto_activo: Label = get_node_or_null("BotonesAccion/LabelGestoActivo") as Label

# Barra de carga de potencia y gesto
@onready var barra_potencia: ProgressBar = $BarraPotencia

# Referencias de estado y partido
var _jugador_referencia: Jugador3D = null
var _gestor_partido: GestorPartido = null
var _modo_actual: int = -1
var _modo_defensivo_actual: bool = false

# Estado de Tiro Libre: Pantalla Dividida (Izquierda < 45% Paneo Cámara | Derecha >= 45% Swipe Disparo)
var _modo_tiro_libre_activo: bool = false
var _pan_touch_id: int = -1
var _pan_pos_previa: Vector2 = Vector2.ZERO
var _pan_pos_inicio: Vector2 = Vector2.ZERO
var _pan_tiempo_inicio: float = 0.0
var _capturando_swipe_tiro_libre: bool = false
var _swipe_touch_id: int = -1
var _swipe_puntos: PackedVector2Array = PackedVector2Array()
var _swipe_tiempo_inicio: float = 0.0
var _potencia_swipe_actual: float = 0.0
var _comba_swipe_actual: float = 0.0
var _swipe_pos_actual_tl: Vector2 = Vector2.ZERO
var _dir_salida_swipe_tl: Vector2 = Vector2.ZERO
var _vel_pico_inicial_swipe_tl: float = 0.0
var _puntos_arco_3d_tl: PackedVector3Array = PackedVector3Array()
var _intensidad_folha_pendiente_tl: float = 0.0
var _t_vuelo_estimado_pendiente_tl: float = 0.60
var _en_secuencia_carrera_tl: bool = false
var _tiempo_carrera_tl: float = 0.0
var _duracion_carrera_tl: float = 0.35
var _pos_inicio_carrera_tl: Vector3 = Vector3.ZERO
var _pos_impacto_carrera_tl: Vector3 = Vector3.ZERO
var _dir_tiro_pendiente_tl: Vector3 = Vector3(1.0, 0.0, 0.0)
var _impulso_pendiente_tl: Vector3 = Vector3.ZERO
var _comba_pendiente_tl: float = 0.0
var _es_cucharita_pendiente_tl: bool = false

# Estado específico de Tiro Libre en partido real (tarjetas blancas estilo eFootball)
var _vista_tactica_tl_partido: bool = false
var _contenedor_aux_tiro_libre: VBoxContainer = null
var _btn_tl_lanzador: Button = null
var _btn_tl_vista: Button = null

# Estado específico de Tiro de Esquina (Córner Izquierda/Derecha en partido y diana de caída ><)
var _modo_corner_activo: bool = false
var _vista_tactica_corner: bool = false
var _pos_diana_volta_corner: Vector3 = Vector3(14.6, 0.04, 0.0)
var _mostrar_diana_volta_corner: bool = true
var _punto_caida_pendiente_corner: Vector3 = Vector3.ZERO
var _t_vuelo_pendiente_corner: float = 0.72
var _marcador_caida_corner_activo: bool = false
var _punto_caida_corner_3d: Vector3 = Vector3.ZERO
var _t_marcador_caida_corner: float = 0.0
var _contenedor_aux_corner: VBoxContainer = null
var _btn_corner_vista: Button = null
var _btn_corner_estrategia: Button = null
var _btn_corner_corto: Button = null

# Estado específico de Penal (Lanzador y Portero en partido 5v5)
var _modo_penal_lanzador_activo: bool = false
var _modo_penal_portero_activo: bool = false
var _mostrar_guia_penal: bool = true
var _en_pausa_penal_tl: bool = false
var _t_pausa_penal_tl: float = 0.0
var _penal_keeper_dive_disparado: bool = false
var _penal_pos_arco_objetivo: Vector3 = Vector3(20.0, 0.0, 0.0)
var _penal_gk_touch_id: int = -1
var _penal_gk_inicio_swipe: Vector2 = Vector2.ZERO
var _penal_gk_accion_pendiente: Dictionary = {}
var _penal_gk_signo_elegido: float = 0.0
var _y_tiro_pendiente_penal: float = 0.85
var _contenedor_aux_penal: VBoxContainer = null
var _btn_penal_lanzador: Button = null
var _btn_penal_guia: Button = null
var _color_halo_swipe: Color = Color(0.18, 0.68, 1.0, 0.38)
var _color_linea_swipe: Color = Color(0.95, 0.98, 1.0, 0.95)
var _color_punta_swipe: Color = Color(1.0, 0.88, 0.25, 1.0)

# Guías tácticas proyectadas en cancha (Juego Abierto estilo eFootball, 0 Draw Calls 3D)
var _linea_ejecutada_tipo: String = ""
var _linea_ejecutada_origen: Vector3 = Vector3.ZERO
var _linea_ejecutada_destino: Vector3 = Vector3.ZERO
var _linea_ejecutada_receptor: Jugador3D = null
var _linea_ejecutada_es_elevado: bool = false
var _t_linea_ejecutada: float = 0.0
var _duracion_linea_ejecutada: float = 0.45

# Estado multitáctil del Joystick
var _tocando_joystick: bool = false
var _joystick_touch_id: int = -1
var _radio_maximo_joystick: float = 78.0
var _centro_joystick: Vector2 = Vector2.ZERO
var _direccion_joystick_actual: Vector2 = Vector2.ZERO
@export var margen_tactil_boton_px: float = 18.0

# Estado multitáctil y Swipe/Flick en botones de acción
var _tiro_touch_id: int = -1
var _tiro_pos_inicial: Vector2 = Vector2.ZERO
var _gesto_tiro_detectado: int = Jugador3D.TipoTiro.NORMAL
var _tiro_mouse_activo: bool = false
var _tiro_defensa_barrida_ejecutada: bool = false

var _pase_touch_id: int = -1
var _pase_pos_inicial: Vector2 = Vector2.ZERO
var _gesto_pase_detectado: int = Jugador3D.TipoPase.RASO
var _pase_mouse_activo: bool = false
var _pase_ignorando_hasta_soltar: bool = false
var _cambio_direccional_disparado: bool = false

var _hueco_touch_id: int = -1
var _hueco_pos_inicial: Vector2 = Vector2.ZERO
var _gesto_hueco_detectado: int = Jugador3D.TipoHueco.FILTRADO_RASO
var _hueco_mouse_activo: bool = false
var _hueco_tiempo_inicio_s: float = 0.0

var _sprint_touch_id: int = -1
var _sprint_pos_inicial: Vector2 = Vector2.ZERO
var _sprint_mouse_activo: bool = false
var _sprint_gesto_disparado: bool = false
var _ultimo_tap_sprint_s: float = -10.0

# Parada rápida (doble toque zona izquierda) y Toque certero (flick joystick en sprint)
var _ultimo_tap_izq_s: float = -10.0
var _ultimo_tap_izq_pos: Vector2 = Vector2.ZERO
var _joy_t_bajo_umbral_s: float = 0.0
var _joy_ultima_magnitud: float = 0.0
var _joy_flick_reciente_dir: Vector2 = Vector2.ZERO
var _joy_flick_reciente_s: float = -10.0
var _joy_prev_flick_dir: Vector2 = Vector2.ZERO
var _joy_prev_flick_s: float = -10.0
var _joy_dir_estable_previa: Vector2 = Vector2.ZERO
var _pasador_ventana_pared: Jugador3D = null
var _dir_pase_ventana_pared: Vector2 = Vector2.ZERO
var _tiempo_fin_ventana_pared_s: float = -10.0

# Carga de potencia progresiva
var _accion_cargando: String = "" # "TIRO", "PASE", "HUECO"
var _potencia_acumulada: float = 0.0
var _tecla_espacio_mantenida: bool = false
var _tecla_x_mantenida: bool = false
var _tecla_c_mantenida: bool = false

# Estado de soporte Gamepad / Mando físico
@export var modo_mando_nintendo: bool = false
var _gamepad_stick_activo: bool = false
var _joy_btn_a_down: bool = false
var _joy_btn_b_down: bool = false
var _joy_btn_x_down: bool = false
var _joy_btn_y_down: bool = false
var _joy_sprint_down: bool = false
var _joy_lb_down: bool = false
var _joy_lt_down: bool = false
var _joy_tl_tiro_cargando: bool = false
var _joy_pase_ignorar_release: bool = false

# Estilos dinámicos (StyleBoxFlat) para transición visual Ataque vs. Defensa
var _style_pase_ataque: StyleBoxFlat
var _style_pase_defensa: StyleBoxFlat
var _style_hueco_ataque: StyleBoxFlat
var _style_hueco_defensa: StyleBoxFlat
var _style_tiro_ataque: StyleBoxFlat
var _style_tiro_defensa: StyleBoxFlat
var _style_sprint_ataque: StyleBoxFlat
var _style_sprint_defensa: StyleBoxFlat


func _ready() -> void:
	add_to_group("touch_controls")
	_inicializar_estilos_botones()
	_conectar_botones_respaldo()
	_conectar_gestor_partido()
	
	if not Input.joy_connection_changed.is_connected(_on_joy_connection_changed):
		Input.joy_connection_changed.connect(_on_joy_connection_changed)
	_actualizar_tipo_mando_conectado()
	
	if btn_pase_corto and not btn_pase_corto.pressed.is_connected(_on_btn_pase_corto_pressed):
		btn_pase_corto.pressed.connect(_on_btn_pase_corto_pressed)
	
	if joystick_base:
		_centro_joystick = joystick_base.size * 0.5
		_resetear_joystick()
	if barra_potencia:
		barra_potencia.visible = false
	if label_gesto_activo:
		label_gesto_activo.visible = false
	if contenedor_tiro_libre:
		contenedor_tiro_libre.visible = false
	_asegurar_botones_aux_tiro_libre()
	_asegurar_botones_aux_corner()
	_asegurar_botones_aux_penal()
	
	_aplicar_modo_hud(ModoHUD.ATAQUE)


func activar_marcador_caida_corner(punto_caida: Vector3, duracion: float = 1.15) -> void:
	_punto_caida_corner_3d = Vector3(punto_caida.x, 0.08, punto_caida.z)
	_t_marcador_caida_corner = maxf(0.25, duracion)
	_marcador_caida_corner_activo = true
	queue_redraw()


func registrar_linea_accion_ejecutada(tipo: String, origen: Vector3, destino: Vector3, receptor: Jugador3D = null, es_elevado: bool = false) -> void:
	_linea_ejecutada_tipo = tipo
	_linea_ejecutada_origen = origen
	_linea_ejecutada_destino = destino
	_linea_ejecutada_receptor = receptor
	_linea_ejecutada_es_elevado = es_elevado
	var es_hueco_l: bool = (tipo == "HUECO" or tipo == "HUECO_IMPRESIONANTE")
	var es_pase_l: bool = (tipo == "PASE" or tipo == "PASE_IMPRESIONANTE")
	_duracion_linea_ejecutada = 0.90 if es_hueco_l else (0.78 if es_pase_l else 0.48)
	_t_linea_ejecutada = _duracion_linea_ejecutada
	queue_redraw()


func _draw() -> void:
	if _modo_penal_portero_activo:
		var cam_gk: CamaraTransmision = _obtener_camara_transmision()
		var jug_gk: Jugador3D = _obtener_portero_local_para_penal()
		if cam_gk != null and is_instance_valid(cam_gk) and jug_gk != null and is_instance_valid(jug_gk):
			if not jug_gk._arquero_en_compromiso_suelo():
				dibujar_guia_arquero_penal_2d(self, cam_gk, jug_gk, _penal_gk_signo_elegido)
			var pos_cab_gk: Vector3 = jug_gk.global_position + Vector3(0.0, 2.20, 0.0)
			if not cam_gk.is_position_behind(pos_cab_gk):
				_dibujar_cursor_triangulo_invertido(cam_gk.unproject_position(pos_cab_gk), Color(0.15, 0.94, 0.92, 0.96), 1.15)
		return

	if _modo_penal_lanzador_activo:
		if _mostrar_guia_penal and _puntos_arco_3d_tl.size() >= 2:
			var cam_pen: CamaraTransmision = _obtener_camara_transmision()
			if cam_pen != null and is_instance_valid(cam_pen):
				var u_lat_p: Vector3 = Vector3(cam_pen.global_transform.basis.x.x, 0.0, cam_pen.global_transform.basis.x.z)
				u_lat_p = u_lat_p.normalized() if u_lat_p.length_squared() > 0.001 else Vector3(0.0, 0.0, 1.0)
				dibujar_haz_penal_2d(self, cam_pen, _puntos_arco_3d_tl, u_lat_p)
		return

	if not _modo_tiro_libre_activo or _vista_tactica_corner or _vista_tactica_tl_partido:
		_dibujar_guias_juego_abierto()
		_dibujar_aros_y_muescas_efootball()
		return

	var view_size: Vector2 = get_viewport_rect().size
	var x_divisoria: float = view_size.x * 0.45

	# 1. Línea divisoria sutil de Pantalla Dividida (Izquierda < 45% Dirección/Altura | Derecha >= 45% Swipe & Hold)
	var y_top_div: float = 80.0
	var y_bot_div: float = view_size.y - 135.0
	var paso_guion: float = 18.0
	var y_cursor: float = y_top_div
	while y_cursor < y_bot_div:
		draw_line(
			Vector2(x_divisoria, y_cursor),
			Vector2(x_divisoria, minf(y_cursor + 8.0, y_bot_div)),
			Color(0.45, 0.78, 1.0, 0.24),
			1.5,
			true
		)
		y_cursor += paso_guion

	var camara: CamaraTransmision = _obtener_camara_transmision()
	var balon: Balon3D = obtener_balon()
	if camara != null and is_instance_valid(camara) and balon != null and is_instance_valid(balon):
		var pos_b_mundo: Vector3 = balon.global_position
		if not camara.is_position_behind(pos_b_mundo):
			var pos_balon_2d: Vector2 = camara.unproject_position(pos_b_mundo)

			# 2. Columna vertical cian variable según el ángulo vertical ajustado en la zona izquierda
			if _puntos_arco_3d_tl.size() < 2 and not _en_secuencia_carrera_tl:
				var dir_mira_tl: Vector3 = camara.obtener_direccion_apuntado_tl()
				var dist_mira_tl: float = 9.5 if _modo_corner_activo else (clampf((20.0 - pos_b_mundo.x) / maxf(0.2, dir_mira_tl.x), 3.0, 22.0) if dir_mira_tl.x > 0.1 else 10.0)
				var factor_alt_tl: float = camara.obtener_factor_altura_tl()
				var alt_tope_col: float = lerpf(0.78, 3.05, clampf(factor_alt_tl, 0.0, 1.0))
				var pos_tope_mira: Vector3 = pos_b_mundo + dir_mira_tl * minf(dist_mira_tl, 5.0) + Vector3(0.0, alt_tope_col, 0.0)
				if not camara.is_position_behind(pos_tope_mira):
					var pos_tope_2d: Vector2 = camara.unproject_position(pos_tope_mira)
					var dir_col_2d: Vector2 = pos_tope_2d - pos_balon_2d
					var perp_col: Vector2 = Vector2(-dir_col_2d.y, dir_col_2d.x).normalized() if dir_col_2d.length_squared() > 0.01 else Vector2.RIGHT
					var poly_col: PackedVector2Array = PackedVector2Array([
						pos_balon_2d - perp_col * 9.0,
						pos_balon_2d + perp_col * 9.0,
						pos_tope_2d + perp_col * 6.5,
						pos_tope_2d - perp_col * 6.5
					])
					draw_colored_polygon(poly_col, Color(0.14, 0.90, 0.88, 0.34))
					draw_line(pos_balon_2d, pos_tope_2d, Color(0.52, 0.98, 0.96, 0.58), 2.2, true)

			# 3. Barra horizontal de potencia bajo el balón
			var ancho_bh: float = 92.0
			var alto_bh: float = 7.0
			var rect_bh: Rect2 = Rect2(pos_balon_2d.x - ancho_bh * 0.5, pos_balon_2d.y + 20.0, ancho_bh, alto_bh)
			draw_rect(rect_bh, Color(0.05, 0.08, 0.12, 0.82), true)
			if _puntos_arco_3d_tl.size() >= 2:
				var pot_norm: float = clampf(_potencia_swipe_actual, 0.0, 1.0)
				var fill_w: float = ancho_bh * pot_norm
				var col_grad: Color = (
					Color(0.22, 0.90, 0.35, 0.95).lerp(Color(0.98, 0.85, 0.18, 0.96), pot_norm * 2.0)
					if pot_norm < 0.5
					else Color(0.98, 0.85, 0.18, 0.96).lerp(Color(0.98, 0.24, 0.18, 0.98), (pot_norm - 0.5) * 2.0)
				)
				draw_rect(Rect2(rect_bh.position.x, rect_bh.position.y, fill_w, alto_bh), col_grad, true)
			draw_rect(rect_bh, Color(0.75, 0.92, 1.0, 0.72), false, 1.2)

	# 4. Cinta balística 3D cian proyectada desde el balón hacia portería
	if _puntos_arco_3d_tl.size() < 2 or camara == null or not is_instance_valid(camara):
		return

	var pts_2d: PackedVector2Array = PackedVector2Array()
	for pt_3d: Vector3 in _puntos_arco_3d_tl:
		if not camara.is_position_behind(pt_3d):
			pts_2d.append(camara.unproject_position(pt_3d))

	if pts_2d.size() < 2:
		return

	var total_seg: int = pts_2d.size() - 1
	var col_cuerpo_3d: Color = Color(0.10, 0.88, 0.86, 0.48)
	for i: int in range(total_seg):
		var p_a: Vector2 = pts_2d[i]
		var p_b: Vector2 = pts_2d[i + 1]
		var dir_ab: Vector2 = p_b - p_a
		if dir_ab.length_squared() < 0.01:
			continue
		var perp_ab: Vector2 = Vector2(-dir_ab.y, dir_ab.x).normalized()
		var w_a: float = lerpf(9.0, 2.75, float(i) / float(total_seg))
		var w_b: float = lerpf(9.0, 2.75, float(i + 1) / float(total_seg))
		var trap: PackedVector2Array = PackedVector2Array([
			p_a - perp_ab * w_a,
			p_a + perp_ab * w_a,
			p_b + perp_ab * w_b,
			p_b - perp_ab * w_b
		])
		draw_colored_polygon(trap, col_cuerpo_3d)

	draw_polyline(pts_2d, Color(0.65, 0.99, 0.96, 0.88), 2.8, true)

	var pt_punta: Vector2 = pts_2d[-1]
	var pt_prev: Vector2 = pts_2d[maxi(0, pts_2d.size() - 2)]
	var dir_punta: Vector2 = (pt_punta - pt_prev).normalized()
	if dir_punta.length_squared() > 0.01:
		var perp_punta: Vector2 = Vector2(-dir_punta.y, dir_punta.x)
		var ala_izq: Vector2 = pt_punta - dir_punta * 13.0 + perp_punta * 7.5
		var ala_der: Vector2 = pt_punta - dir_punta * 13.0 - perp_punta * 7.5
		draw_colored_polygon(PackedVector2Array([pt_punta + dir_punta * 4.0, ala_izq, ala_der]), Color(0.75, 1.0, 0.98, 0.96))


func _dibujar_diana_caida_corner_2d(pos_2d: Vector2, alpha: float = 1.0) -> void:
	var col_ext: Color = Color(0.98, 0.98, 0.96, 0.92 * alpha)
	var col_int: Color = Color(1.0, 0.86, 0.18, 0.96 * alpha)
	draw_arc(pos_2d, 15.0, 0.0, TAU, 24, col_ext, 2.2, true)
	draw_arc(pos_2d, 9.0, 0.0, TAU, 20, col_int, 2.0, true)
	draw_polyline(PackedVector2Array([pos_2d + Vector2(-19.0, -7.0), pos_2d + Vector2(-8.0, 0.0), pos_2d + Vector2(-19.0, 7.0)]), col_int, 2.2, true)
	draw_polyline(PackedVector2Array([pos_2d + Vector2(19.0, -7.0), pos_2d + Vector2(8.0, 0.0), pos_2d + Vector2(19.0, 7.0)]), col_int, 2.2, true)


func _dibujar_cursor_triangulo_invertido(pos_2d: Vector2, color: Color, escala: float = 1.0) -> void:
	var half_w: float = 7.5 * escala
	var h: float = 10.5 * escala
	var pts: PackedVector2Array = PackedVector2Array([
		Vector2(pos_2d.x - half_w, pos_2d.y - h),
		Vector2(pos_2d.x + half_w, pos_2d.y - h),
		Vector2(pos_2d.x, pos_2d.y),
		Vector2(pos_2d.x - half_w, pos_2d.y - h)
	])
	draw_colored_polygon(PackedVector2Array([pts[0], pts[1], pts[2]]), Color(color.r, color.g, color.b, color.a * 0.22))
	draw_polyline(pts, color, 2.0, true)


func _dibujar_flecha_terreno_2d(p_orig: Vector2, p_dest: Vector2, col_cuerpo: Color, col_borde: Color, ancho_ini: float, ancho_fin: float, dibujar_punta: bool = true) -> void:
	var dir: Vector2 = p_dest - p_orig
	if dir.length_squared() < 4.0:
		return
	var u: Vector2 = dir.normalized()
	var perp: Vector2 = Vector2(-u.y, u.x)
	var poly: PackedVector2Array = PackedVector2Array([
		p_orig - perp * ancho_ini,
		p_orig + perp * ancho_ini,
		p_dest + perp * ancho_fin,
		p_dest - perp * ancho_fin
	])
	draw_colored_polygon(poly, col_cuerpo)
	draw_line(p_orig, p_dest, col_borde, maxf(1.8, ancho_fin * 0.85), true)
	if dibujar_punta:
		var escala_p: float = clampf(ancho_fin * 2.2, 6.0, 12.0)
		var ala_a: Vector2 = p_dest - u * (escala_p * 1.45) + perp * escala_p
		var ala_b: Vector2 = p_dest - u * (escala_p * 1.45) - perp * escala_p
		draw_colored_polygon(PackedVector2Array([p_dest + u * 4.0, ala_a, ala_b]), col_borde)


func _dibujar_guias_juego_abierto() -> void:
	if _gestor_partido != null and (_gestor_partido._en_cinematica_falta or _gestor_partido.estado == GestorPartido.EstadoPartido.ENTRADA_EQUIPOS or _gestor_partido.estado == GestorPartido.EstadoPartido.GOL):
		return
	var camara: CamaraTransmision = _obtener_camara_transmision()
	var jugador: Jugador3D = obtener_jugador_activo()
	if camara == null or not is_instance_valid(camara) or jugador == null or not is_instance_valid(jugador):
		return
	if not jugador.is_inside_tree() or jugador.esta_expulsado:
		return

	var datos_linea: Dictionary = {}
	var pot_barra: float = 0.0
	var mostrar_barra: bool = false
	var es_barra_impresionante: bool = false
	var alpha_linea: float = 1.0

	if _accion_cargando != "" and not _modo_defensivo_actual:
		pot_barra = _potencia_acumulada
		mostrar_barra = true
		if _accion_cargando == "PASE":
			es_barra_impresionante = (_gesto_pase_detectado == Jugador3D.TipoPase.IMPRESIONANTE)
		elif _accion_cargando == "HUECO":
			es_barra_impresionante = (_gesto_hueco_detectado == Jugador3D.TipoHueco.IMPRESIONANTE)
		elif _accion_cargando == "TIRO":
			es_barra_impresionante = (_gesto_tiro_detectado == Jugador3D.TipoTiro.IMPRESIONANTE)
	elif jugador.tiene_windup_activo() and jugador._windup_es_impresionante and not _modo_defensivo_actual:
		pot_barra = jugador._windup_potencia
		mostrar_barra = true
		es_barra_impresionante = true
	elif jugador.tiene_buffer_primer_toque() and not _modo_defensivo_actual:
		var acc_b: String = jugador._buffer_accion_primer_toque
		var pot_b: float = jugador._buffer_potencia_primer_toque
		var sub_b: int = jugador._buffer_subtipo_primer_toque
		pot_barra = pot_b
		mostrar_barra = true
		if acc_b == "PASE":
			es_barra_impresionante = (sub_b == Jugador3D.TipoPase.IMPRESIONANTE)
		elif acc_b == "HUECO":
			es_barra_impresionante = (sub_b == Jugador3D.TipoHueco.IMPRESIONANTE)
		elif acc_b == "TIRO":
			es_barra_impresionante = (sub_b == Jugador3D.TipoTiro.IMPRESIONANTE)

	if _t_linea_ejecutada > 0.0 and _linea_ejecutada_tipo != "":
		var prog_vida: float = clampf(_t_linea_ejecutada / maxf(0.05, _duracion_linea_ejecutada), 0.0, 1.0)
		alpha_linea = clampf(prog_vida / 0.35, 0.0, 1.0)
		datos_linea = {
			"tipo": _linea_ejecutada_tipo,
			"origen": _linea_ejecutada_origen,
			"destino": _linea_ejecutada_destino,
			"receptor": _linea_ejecutada_receptor if (_linea_ejecutada_receptor != null and is_instance_valid(_linea_ejecutada_receptor)) else null,
			"es_elevado": _linea_ejecutada_es_elevado
		}

	var rec_marcado: bool = false
	if not datos_linea.is_empty():
		var tipo_l: String = str(datos_linea.get("tipo", ""))
		var orig_3d: Vector3 = datos_linea.get("origen", Vector3.ZERO) as Vector3
		var dest_3d: Vector3 = datos_linea.get("destino", Vector3.ZERO) as Vector3
		var rec_var: Variant = datos_linea.get("receptor", null)
		var rec_j: Jugador3D = rec_var as Jugador3D if (rec_var != null and is_instance_valid(rec_var) and rec_var is Jugador3D) else null
		var es_elevado: bool = bool(datos_linea.get("es_elevado", false))
		var es_imp_l: bool = tipo_l.ends_with("_IMPRESIONANTE")

		if tipo_l == "PASE" or tipo_l == "PASE_IMPRESIONANTE":
			var col_pase: Color = Color(0.76, 0.52, 0.98, 0.48 * alpha_linea) if es_imp_l else Color(0.855, 0.886, 0.894, 0.38 * alpha_linea)
			var col_cursor_p: Color = Color(0.86, 0.58, 1.0, 0.82 * alpha_linea) if es_imp_l else Color(0.86, 0.89, 0.90, 0.76 * alpha_linea)
			if es_elevado:
				var pts_elev: PackedVector2Array = PackedVector2Array()
				for idx_e: int in range(13):
					var u_e: float = float(idx_e) / 12.0
					var p_e: Vector3 = orig_3d.lerp(dest_3d, u_e)
					p_e.y += sin(u_e * PI) * 1.35
					if not camara.is_position_behind(p_e):
						pts_elev.append(camara.unproject_position(p_e))
				if pts_elev.size() >= 2:
					draw_polyline(pts_elev, col_pase, 2.2, true)
			elif not camara.is_position_behind(orig_3d) and not camara.is_position_behind(dest_3d):
				var p_o_pase: Vector2 = camara.unproject_position(orig_3d)
				var p_d_pase: Vector2 = camara.unproject_position(dest_3d)
				draw_line(p_o_pase, p_d_pase, col_pase, 2.8 if es_imp_l else 2.4, true)
			if rec_j != null:
				var pos_cab_p: Vector3 = rec_j.global_position + Vector3(0.0, 2.18, 0.0)
				if not camara.is_position_behind(pos_cab_p):
					_dibujar_cursor_triangulo_invertido(camara.unproject_position(pos_cab_p), col_cursor_p, 1.04 if es_imp_l else 0.95)
					rec_marcado = true
		elif tipo_l == "HUECO" or tipo_l == "HUECO_IMPRESIONANTE":
			var col_hueco: Color = Color(0.76, 0.52, 0.98, 0.48 * alpha_linea) if es_imp_l else Color(0.855, 0.886, 0.894, 0.38 * alpha_linea)
			var col_cursor_h: Color = Color(0.88, 0.60, 1.0, 0.84 * alpha_linea) if es_imp_l else Color(0.86, 0.89, 0.90, 0.76 * alpha_linea)
			if es_elevado:
				var pts_h_elev: PackedVector2Array = PackedVector2Array()
				for idx_he: int in range(13):
					var u_he: float = float(idx_he) / 12.0
					var p_he: Vector3 = orig_3d.lerp(dest_3d, u_he)
					p_he.y += sin(u_he * PI) * 1.45
					if not camara.is_position_behind(p_he):
						pts_h_elev.append(camara.unproject_position(p_he))
				if pts_h_elev.size() >= 2:
					draw_polyline(pts_h_elev, col_hueco, 2.2, true)
			elif not camara.is_position_behind(orig_3d) and not camara.is_position_behind(dest_3d):
				var p_o_hueco: Vector2 = camara.unproject_position(orig_3d)
				var p_d_hueco: Vector2 = camara.unproject_position(dest_3d)
				var dir_h: Vector2 = p_d_hueco - p_o_hueco
				if dir_h.length_squared() >= 4.0:
					var perp_h: Vector2 = Vector2(-dir_h.y, dir_h.x).normalized() * 2.1
					draw_line(p_o_hueco + perp_h, p_d_hueco + perp_h, col_hueco, 1.9, true)
					draw_line(p_o_hueco - perp_h, p_d_hueco - perp_h, col_hueco, 1.9, true)
			if rec_j != null:
				var pos_cab_h: Vector3 = rec_j.global_position + Vector3(0.0, 2.18, 0.0)
				if not camara.is_position_behind(pos_cab_h):
					_dibujar_cursor_triangulo_invertido(camara.unproject_position(pos_cab_h), col_cursor_h, 1.06 if es_imp_l else 0.98)
					rec_marcado = true
		elif tipo_l == "TIRO" or tipo_l == "TIRO_IMPRESIONANTE":
			if not camara.is_position_behind(orig_3d) and not camara.is_position_behind(dest_3d):
				var p_o_tiro: Vector2 = camara.unproject_position(orig_3d)
				var p_d_tiro: Vector2 = camara.unproject_position(dest_3d)
				var col_tiro: Color = Color(0.76, 0.52, 0.98, 0.50 * alpha_linea) if es_imp_l else Color(0.855, 0.886, 0.894, 0.42 * alpha_linea)
				draw_line(p_o_tiro, p_d_tiro, col_tiro, 3.0 if es_imp_l else 2.6, true)

	# Cursores huecos sobre próximo defensor (Defensa) o desmarque activo Pasa y Corre (Ataque)
	if _modo_defensivo_actual:
		var balon_def: Balon3D = obtener_balon()
		var pos_ref: Vector3 = balon_def.global_position if (balon_def != null and is_instance_valid(balon_def)) else jugador.global_position
		if balon_def != null and is_instance_valid(balon_def) and not balon_def.esta_siendo_conducido() and balon_def.linear_velocity.length() > 2.5:
			pos_ref += Vector3(balon_def.linear_velocity.x, 0.0, balon_def.linear_velocity.z) * 0.28
		var sig_def: Jugador3D = jugador.obtener_local_mas_cercano(pos_ref, jugador)
		if sig_def != null and is_instance_valid(sig_def):
			var pt_cab_def: Vector3 = sig_def.global_position + Vector3(0.0, 2.18, 0.0)
			if not camara.is_position_behind(pt_cab_def):
				_dibujar_cursor_triangulo_invertido(camara.unproject_position(pt_cab_def), Color(0.90, 0.96, 1.0, 0.78), 0.95)
	else:
		var locales: Array[Node] = get_tree().get_nodes_in_group("equipo_local")
		for n_loc: Node in locales:
			var comp_loc: Jugador3D = n_loc as Jugador3D
			if comp_loc != null and is_instance_valid(comp_loc) and comp_loc != jugador and not comp_loc.esta_expulsado and comp_loc.posicion_tactica != "PORTERO":
				if comp_loc._t_desmarque_ofensivo > 0.0:
					if rec_marcado and comp_loc == _linea_ejecutada_receptor:
						continue
					var pt_cab_dm: Vector3 = comp_loc.global_position + Vector3(0.0, 2.18, 0.0)
					if not camara.is_position_behind(pt_cab_dm):
						var col_dm: Color = Color(0.62, 0.96, 0.94, 0.88) if comp_loc._es_desmarque_quiebre_curvo else Color(0.86, 0.89, 0.90, 0.82)
						_dibujar_cursor_triangulo_invertido(camara.unproject_position(pt_cab_dm), col_dm, 0.94)
					break

	if _modo_corner_activo and _mostrar_diana_volta_corner:
		_dibujar_diana_volta_piso_2d(self, camara, _pos_diana_volta_corner)

	if _marcador_caida_corner_activo and _t_marcador_caida_corner > 0.0:
		if not camara.is_position_behind(_punto_caida_corner_3d):
			var p_diana_2d: Vector2 = camara.unproject_position(_punto_caida_corner_3d)
			_dibujar_diana_caida_corner_2d(p_diana_2d, clampf(_t_marcador_caida_corner / 0.35, 0.0, 1.0))

	# Barra horizontal compacta bajo los pies del jugador activo
	if mostrar_barra:
		var pos_pies_3d: Vector3 = jugador.global_position + Vector3(0.0, 0.04, 0.0)
		if not camara.is_position_behind(pos_pies_3d):
			var p2d: Vector2 = camara.unproject_position(pos_pies_3d)
			var ancho_b: float = 76.0
			var alto_b: float = 6.0
			var rect_b: Rect2 = Rect2(p2d.x - ancho_b * 0.5, p2d.y + 18.0, ancho_b, alto_b)
			draw_rect(rect_b, Color(0.05, 0.08, 0.12, 0.84), true)
			var pn: float = clampf(pot_barra, 0.0, 1.0)
			var col_g: Color
			if es_barra_impresionante:
				col_g = Color(0.54, 0.22, 0.96, 0.96).lerp(Color(0.88, 0.44, 1.0, 0.98), pn)
			else:
				col_g = (
					Color(0.20, 0.92, 0.42, 0.95).lerp(Color(0.98, 0.85, 0.18, 0.96), pn * 2.0)
					if pn < 0.5
					else Color(0.98, 0.85, 0.18, 0.96).lerp(Color(0.98, 0.24, 0.18, 0.98), (pn - 0.5) * 2.0)
				)
			draw_rect(Rect2(rect_b.position.x, rect_b.position.y, ancho_b * pn, alto_b), col_g, true)
			draw_rect(rect_b, Color(0.86, 0.94, 1.0, 0.75), false, 1.0)


func _dibujar_triangulo_bisel_boton(centro: Vector2, dir: Vector2, radio: float, color: Color) -> void:
	var u: Vector2 = dir.normalized()
	var perp: Vector2 = Vector2(-u.y, u.x)
	var base: Vector2 = centro + u * (radio - 0.5)
	var pts: PackedVector2Array = PackedVector2Array([
		base + u * 6.0,
		base - perp * 3.8,
		base + perp * 3.8
	])
	draw_colored_polygon(pts, color)


func _dibujar_aros_y_muescas_efootball() -> void:
	if botones_accion == null or not botones_accion.is_visible_in_tree():
		return
	var inv_xf: Transform2D = get_global_transform().affine_inverse()
	var col_aro: Color = Color(0.88, 0.96, 0.93, 0.36) if not _modo_defensivo_actual else Color(0.82, 0.93, 1.0, 0.36)
	var col_muesca: Color = Color(0.92, 0.98, 0.95, 0.45)

	for b: Button in [btn_tiro, btn_hueco, btn_pase, btn_sprint]:
		if b == null or not is_instance_valid(b) or not b.is_visible_in_tree():
			continue
		var grect: Rect2 = b.get_global_rect()
		var centro: Vector2 = inv_xf * grect.get_center()
		var radio_vis: float = (b.size.x * b.scale.x) * 0.5
		var radio_ext: float = radio_vis + 4.5
		draw_arc(centro, radio_ext, 0.0, TAU, 36, col_aro, 1.4, true)

		if b == btn_tiro:
			if not _modo_defensivo_actual:
				var col_up: Color = Color(1.0, 0.94, 0.28, 0.95) if (_accion_cargando == "TIRO" and _gesto_tiro_detectado == Jugador3D.TipoTiro.VASELINA) else col_muesca
				var col_dn: Color = Color(0.35, 0.95, 1.0, 0.95) if (_accion_cargando == "TIRO" and _gesto_tiro_detectado == Jugador3D.TipoTiro.COLOCADO) else col_muesca
				var col_imp: Color = Color(0.80, 0.50, 1.0, 0.98) if (_accion_cargando == "TIRO" and _gesto_tiro_detectado == Jugador3D.TipoTiro.IMPRESIONANTE) else col_muesca
				_dibujar_triangulo_bisel_boton(centro, Vector2.UP, radio_ext, col_up)
				_dibujar_triangulo_bisel_boton(centro, Vector2.DOWN, radio_ext, col_dn)
				_dibujar_triangulo_bisel_boton(centro, Vector2.LEFT, radio_ext, col_imp)
				_dibujar_triangulo_bisel_boton(centro, Vector2.RIGHT, radio_ext, col_imp)
			else:
				var col_bar: Color = Color(1.0, 0.65, 0.25, 0.95) if _tiro_defensa_barrida_ejecutada else col_muesca
				_dibujar_triangulo_bisel_boton(centro, Vector2.DOWN, radio_ext, col_bar)
		elif b == btn_hueco and not _modo_defensivo_actual:
			var col_h_up: Color = Color(0.45, 0.96, 1.0, 0.95) if (_accion_cargando == "HUECO" and _gesto_hueco_detectado == Jugador3D.TipoHueco.FILTRADO_ELEVADO) else col_muesca
			var col_h_imp: Color = Color(0.80, 0.50, 1.0, 0.98) if (_accion_cargando == "HUECO" and _gesto_hueco_detectado == Jugador3D.TipoHueco.IMPRESIONANTE) else col_muesca
			_dibujar_triangulo_bisel_boton(centro, Vector2.UP, radio_ext, col_h_up)
			_dibujar_triangulo_bisel_boton(centro, Vector2.LEFT, radio_ext, col_h_imp)
			_dibujar_triangulo_bisel_boton(centro, Vector2.RIGHT, radio_ext, col_h_imp)
		elif b == btn_pase:
			if not _modo_defensivo_actual:
				var col_p_up: Color = Color(1.0, 0.94, 0.28, 0.95) if (_accion_cargando == "PASE" and _gesto_pase_detectado == Jugador3D.TipoPase.ELEVADO) else col_muesca
				var col_p_imp: Color = Color(0.80, 0.50, 1.0, 0.98) if (_accion_cargando == "PASE" and _gesto_pase_detectado == Jugador3D.TipoPase.IMPRESIONANTE) else col_muesca
				_dibujar_triangulo_bisel_boton(centro, Vector2.UP, radio_ext, col_p_up)
				_dibujar_triangulo_bisel_boton(centro, Vector2.LEFT, radio_ext, col_p_imp)
				_dibujar_triangulo_bisel_boton(centro, Vector2.RIGHT, radio_ext, col_p_imp)
			else:
				var col_cam: Color = Color(0.35, 0.95, 1.0, 0.95) if _cambio_direccional_disparado else col_muesca
				_dibujar_triangulo_bisel_boton(centro, Vector2.LEFT, radio_ext, col_cam)
				_dibujar_triangulo_bisel_boton(centro, Vector2.RIGHT, radio_ext, col_cam)
		elif b == btn_sprint and _modo_defensivo_actual:
			var col_2d: Color = Color(0.35, 0.95, 1.0, 0.95) if _sprint_gesto_disparado else col_muesca
			_dibujar_triangulo_bisel_boton(centro, Vector2.UP, radio_ext, col_2d)
			_dibujar_triangulo_bisel_boton(centro, Vector2.DOWN, radio_ext, col_2d)


## Dibuja la retícula amarilla estilo Volta FC 26 en el piso para apuntar centros rasos/bombeados en córners
static func dibujar_diana_volta_piso_2d(canvas: Control, camara: Camera3D, pos_diana: Vector3) -> void:
	_dibujar_diana_volta_piso_2d(canvas, camara, pos_diana)


static func _dibujar_diana_volta_piso_2d(canvas: Control, camara: Camera3D, pos_diana: Vector3) -> void:
	if canvas == null or camara == null or not is_instance_valid(camara):
		return
	var p_centro: Vector3 = Vector3(pos_diana.x, 0.04, pos_diana.z)
	if camara.is_position_behind(p_centro):
		return
	var col_oro: Color = Color(1.0, 0.86, 0.16, 0.88)
	var col_suave: Color = Color(1.0, 0.90, 0.30, 0.38)
	for radio_m: float in [0.92, 0.44]:
		var pts: PackedVector2Array = PackedVector2Array()
		for i: int in range(25):
			var ang: float = (float(i) / 24.0) * TAU
			var pw: Vector3 = p_centro + Vector3(cos(ang) * radio_m, 0.0, sin(ang) * radio_m)
			if not camara.is_position_behind(pw):
				pts.append(camara.unproject_position(pw))
		if pts.size() >= 3:
			canvas.draw_polyline(pts, col_oro if radio_m > 0.6 else col_suave, 2.5 if radio_m > 0.6 else 1.8, true)
	var px_a: Vector3 = p_centro - Vector3(0.58, 0.0, 0.0)
	var px_b: Vector3 = p_centro + Vector3(0.58, 0.0, 0.0)
	var pz_a: Vector3 = p_centro - Vector3(0.0, 0.0, 0.58)
	var pz_b: Vector3 = p_centro + Vector3(0.0, 0.0, 0.58)
	if not camara.is_position_behind(px_a) and not camara.is_position_behind(px_b):
		canvas.draw_line(camara.unproject_position(px_a), camara.unproject_position(px_b), col_oro, 2.0, true)
	if not camara.is_position_behind(pz_a) and not camara.is_position_behind(pz_b):
		canvas.draw_line(camara.unproject_position(pz_a), camara.unproject_position(pz_b), col_oro, 2.0, true)


func _process(delta: float) -> void:
	_t_linea_ejecutada = maxf(0.0, _t_linea_ejecutada - delta)
	if _t_marcador_caida_corner > 0.0:
		_t_marcador_caida_corner = maxf(0.0, _t_marcador_caida_corner - delta)
		if _t_marcador_caida_corner <= 0.0:
			_marcador_caida_corner_activo = false
	_procesar_carga_potencia(delta)
	_procesar_input_teclado()
	_procesar_input_gamepad(delta)
	if _modo_corner_activo and visible and not _en_secuencia_carrera_tl:
		if _direccion_joystick_actual.length() > 0.14:
			var jug_c_d: Jugador3D = obtener_jugador_activo()
			var signo_ataque_x: float = 1.0 if (jug_c_d == null or jug_c_d.equipo == Jugador3D.Equipo.LOCAL) else -1.0
			var x_min_d: float = 2.5 if signo_ataque_x > 0.0 else -19.3
			var x_max_d: float = 19.3 if signo_ataque_x > 0.0 else -2.5
			_pos_diana_volta_corner.x = clampf(_pos_diana_volta_corner.x + _direccion_joystick_actual.x * 8.2 * delta, x_min_d, x_max_d)
			_pos_diana_volta_corner.z = clampf(_pos_diana_volta_corner.z + _direccion_joystick_actual.y * 8.2 * delta, -9.2, 9.2)
			if jug_c_d != null and is_instance_valid(jug_c_d):
				var v_d: Vector3 = Vector3(_pos_diana_volta_corner.x - jug_c_d.global_position.x, 0.0, _pos_diana_volta_corner.z - jug_c_d.global_position.z)
				if v_d.length_squared() > 0.01:
					var vn: Vector3 = v_d.normalized()
					jug_c_d._direccion_deseada = vn
					jug_c_d.direccion_virtual = Vector2(vn.x, vn.z)
					jug_c_d.rotation.y = lerp_angle(jug_c_d.rotation.y, atan2(-vn.x, -vn.z), clampf(14.0 * delta, 0.0, 1.0))
	if (not _modo_tiro_libre_activo or _vista_tactica_corner or _vista_tactica_tl_partido or _modo_penal_portero_activo or _modo_penal_lanzador_activo) and visible:
		queue_redraw()


func _physics_process(delta: float) -> void:
	if _en_pausa_penal_tl:
		_t_pausa_penal_tl += delta
		if _t_pausa_penal_tl >= 0.34:
			_en_pausa_penal_tl = false
			_en_secuencia_carrera_tl = true
			_tiempo_carrera_tl = 0.0
		return
	if _en_secuencia_carrera_tl:
		_procesar_secuencia_carrera_tiro_libre(delta)
		return
	if _tocando_joystick or _gamepad_stick_activo:
		var jug_joy: Jugador3D = obtener_jugador_activo()
		if jug_joy and is_instance_valid(jug_joy):
			jug_joy.establecer_direccion_virtual(_direccion_joystick_actual)
	_sincronizar_estado_contexto_hud()


# ==============================================================================
# 1. MÁQUINA DE ESTADOS DEL HUD TÁCTIL (ATAQUE VS. DEFENSA)
# ==============================================================================

func _conectar_gestor_partido() -> void:
	_gestor_partido = get_tree().get_first_node_in_group("gestor_partido") as GestorPartido
	if _gestor_partido and not _gestor_partido.posesion_cambiada.is_connected(_on_posesion_cambiada):
		_gestor_partido.posesion_cambiada.connect(_on_posesion_cambiada)


func _on_posesion_cambiada(en_ataque_local: bool, _equipo_poseedor: int) -> void:
	if _gestor_partido != null and _gestor_partido.es_penal_activo():
		if _gestor_partido.obtener_equipo_sacador() == 0:
			_aplicar_modo_hud(ModoHUD.PENAL_LANZADOR)
		else:
			_aplicar_modo_hud(ModoHUD.PENAL_PORTERO)
		return
	if _gestor_partido != null and _gestor_partido.es_tiro_libre_activo():
		if _gestor_partido.obtener_equipo_sacador() == 0:
			_aplicar_modo_hud(ModoHUD.TIRO_LIBRE)
			return
	if _gestor_partido != null and _gestor_partido.es_corner_activo():
		if _gestor_partido.obtener_equipo_sacador() == 0:
			_aplicar_modo_hud(ModoHUD.CORNER)
			return
	
	var jugador: Jugador3D = obtener_jugador_activo()
	var en_saque_centro: bool = (_gestor_partido != null and _gestor_partido.es_saque_centro_activo())
	
	if jugador and is_instance_valid(jugador) and jugador.tiene_balon_en_manos:
		_aplicar_modo_hud(ModoHUD.SAQUE_MANO)
	elif jugador and is_instance_valid(jugador) and (jugador._en_posicion_saque or en_saque_centro):
		_aplicar_modo_hud(ModoHUD.SAQUE_PIE)
	elif en_ataque_local:
		_aplicar_modo_hud(ModoHUD.ATAQUE)
	else:
		_aplicar_modo_hud(ModoHUD.DEFENSA)


func _sincronizar_estado_contexto_hud() -> void:
	if _gestor_partido == null:
		_conectar_gestor_partido()
	
	if _gestor_partido != null and _gestor_partido.es_penal_activo():
		if _gestor_partido.obtener_equipo_sacador() == 0:
			_aplicar_modo_hud(ModoHUD.PENAL_LANZADOR)
		else:
			_aplicar_modo_hud(ModoHUD.PENAL_PORTERO)
		return
	if _gestor_partido != null and _gestor_partido.es_tiro_libre_activo():
		if _gestor_partido.obtener_equipo_sacador() == 0:
			_aplicar_modo_hud(ModoHUD.TIRO_LIBRE)
			return
	if _gestor_partido != null and _gestor_partido.es_corner_activo():
		if _gestor_partido.obtener_equipo_sacador() == 0:
			_aplicar_modo_hud(ModoHUD.CORNER)
			return
	
	var jugador: Jugador3D = obtener_jugador_activo()
	var en_saque_centro: bool = (_gestor_partido != null and _gestor_partido.es_saque_centro_activo())
	
	if jugador and is_instance_valid(jugador) and jugador.tiene_balon_en_manos:
		_aplicar_modo_hud(ModoHUD.SAQUE_MANO)
		return
	if jugador and is_instance_valid(jugador) and (jugador._en_posicion_saque or en_saque_centro):
		_aplicar_modo_hud(ModoHUD.SAQUE_PIE)
		return
	
	var en_ataque: bool = true
	if _gestor_partido != null:
		en_ataque = _gestor_partido.es_ataque_local()
	else:
		var balones: Array[Node] = get_tree().get_nodes_in_group("balon")
		if not balones.is_empty():
			var balon: Balon3D = balones[0] as Balon3D
			if balon and is_instance_valid(balon):
				if balon.esta_siendo_conducido() and balon.portador_actual != null:
					var portador: Jugador3D = balon.portador_actual as Jugador3D
					if portador and portador.equipo == Jugador3D.Equipo.VISITANTE:
						en_ataque = false
				elif jugador and jugador.global_position.distance_to(balon.global_position) > 2.6:
					en_ataque = false
	
	_aplicar_modo_hud(ModoHUD.ATAQUE if en_ataque else ModoHUD.DEFENSA)
	_actualizar_texto_boton_pase_contextual(jugador)


## En modo Ataque con el balón suelto y lejos del jugador activo, el botón PASE actúa como CAMBIAR:
## `Jugador3D.accion_pase_presionada` ya delega en `cambiar_a_mas_cercano_al_balon()` en ese caso.
func _actualizar_texto_boton_pase_contextual(jugador: Jugador3D) -> void:
	if _modo_actual != ModoHUD.ATAQUE or btn_pase == null:
		return
	var balon: Balon3D = obtener_balon()
	var puede_pasar: bool = true
	if jugador != null and is_instance_valid(jugador) and balon != null and is_instance_valid(balon):
		var sobre_balon: bool = jugador.tiene_posesion or jugador._en_posicion_saque or (balon.sacador_autorizado == jugador) or jugador.esta_recibiendo_pase_propio()
		var cerca_balon_libre: bool = (not balon.esta_siendo_conducido()) and jugador.global_position.distance_to(balon.global_position) < 2.5
		puede_pasar = sobre_balon or cerca_balon_libre
	btn_pase.text = "Pase" if puede_pasar else "Cambiar"


func _aplicar_modo_hud(nuevo_modo: int) -> void:
	if nuevo_modo == _modo_actual:
		return
	
	_modo_actual = nuevo_modo
	_modo_defensivo_actual = (nuevo_modo == ModoHUD.DEFENSA)
	
	if not _modo_defensivo_actual:
		var jug_limpiar_apr: Jugador3D = obtener_jugador_activo()
		if jug_limpiar_apr != null and is_instance_valid(jug_limpiar_apr):
			jug_limpiar_apr.establecer_apretar_defensivo(false)
	
	# Si cambiamos a defensa o tiro libre, cancelar cargas y gestos táctiles previos
	if (_modo_defensivo_actual or nuevo_modo == ModoHUD.TIRO_LIBRE) and _accion_cargando != "":
		_accion_cargando = ""
		_potencia_acumulada = 0.0
		if barra_potencia:
			barra_potencia.visible = false
	_pase_ignorando_hasta_soltar = false
	_cambio_direccional_disparado = false
	_tiro_defensa_barrida_ejecutada = false
	_sprint_gesto_disparado = false
	_tiro_touch_id = -1
	_pase_touch_id = -1
	_hueco_touch_id = -1
	_sprint_touch_id = -1
	_tiro_mouse_activo = false
	_pase_mouse_activo = false
	_hueco_mouse_activo = false
	_sprint_mouse_activo = false
	_animar_boton_presionado(btn_pase, false)
	_animar_boton_presionado(btn_hueco, false)
	_animar_boton_presionado(btn_tiro, false)
	_animar_boton_presionado(btn_sprint, false)
	
	var mostrar_flechas_swipe: bool = (nuevo_modo == ModoHUD.ATAQUE or nuevo_modo == ModoHUD.SAQUE_PIE)
	if label_flecha_tiro_up:
		label_flecha_tiro_up.visible = (nuevo_modo == ModoHUD.ATAQUE)
	if label_flecha_tiro_down:
		label_flecha_tiro_down.visible = (nuevo_modo == ModoHUD.ATAQUE)
	if label_flecha_pase_up:
		label_flecha_pase_up.visible = mostrar_flechas_swipe
	
	match nuevo_modo:
		ModoHUD.ATAQUE:
			# Modo Posesión (Ataque) estilo eFootball
			btn_pase.text = "Pase"
			btn_hueco.text = "Pase pr."
			btn_tiro.text = "Disparo"
			btn_sprint.text = "Esprintar"
			_asignar_estilo_boton(btn_pase, _style_pase_ataque)
			_asignar_estilo_boton(btn_hueco, _style_hueco_ataque)
			_asignar_estilo_boton(btn_tiro, _style_tiro_ataque)
			_asignar_estilo_boton(btn_sprint, _style_sprint_ataque)
		
		ModoHUD.DEFENSA:
			# Modo Sin Balón (Defensa) estilo eFootball
			btn_pase.text = "Cambiar"
			btn_hueco.text = "Apretar"
			btn_tiro.text = "Entrada"
			btn_sprint.text = "Esprintar\nY Presión"
			_asignar_estilo_boton(btn_pase, _style_pase_defensa)
			_asignar_estilo_boton(btn_hueco, _style_hueco_defensa)
			_asignar_estilo_boton(btn_tiro, _style_tiro_defensa)
			_asignar_estilo_boton(btn_sprint, _style_sprint_defensa)
		
		ModoHUD.SAQUE_PIE:
			var en_saque_centro: bool = (_gestor_partido != null and _gestor_partido.es_saque_centro_activo())
			btn_pase.text = "Pase"
			btn_hueco.text = "Pase pr."
			btn_tiro.text = "Pase corto" if en_saque_centro else "Disparo"
			btn_sprint.text = "Fijo"
			_asignar_estilo_boton(btn_pase, _style_pase_ataque)
			_asignar_estilo_boton(btn_hueco, _style_hueco_ataque)
			_asignar_estilo_boton(btn_tiro, _style_tiro_ataque)
			_asignar_estilo_boton(btn_sprint, _style_sprint_ataque)
		
		ModoHUD.SAQUE_MANO:
			btn_pase.text = "Saque mano"
			btn_hueco.text = "Mano hueco"
			btn_tiro.text = "Largo mano"
			btn_sprint.text = "Área"
			_asignar_estilo_boton(btn_pase, _style_pase_ataque)
			_asignar_estilo_boton(btn_hueco, _style_hueco_ataque)
			_asignar_estilo_boton(btn_tiro, _style_tiro_ataque)
			_asignar_estilo_boton(btn_sprint, _style_sprint_ataque)
		
		ModoHUD.TIRO_LIBRE:
			_asegurar_botones_aux_tiro_libre()
			_modo_penal_lanzador_activo = false
			_modo_penal_portero_activo = false
			_modo_corner_activo = false
			_vista_tactica_corner = false
			_vista_tactica_tl_partido = false
			_modo_tiro_libre_activo = true
			_swipe_pos_actual_tl = Vector2.ZERO
			_dir_salida_swipe_tl = Vector2.ZERO
			_vel_pico_inicial_swipe_tl = 0.0
			_puntos_arco_3d_tl.clear()
			if joystick_base: joystick_base.visible = false
			if btn_pase: btn_pase.visible = false
			if btn_hueco: btn_hueco.visible = false
			if btn_tiro: btn_tiro.visible = false
			if btn_sprint: btn_sprint.visible = false
			if barra_potencia: barra_potencia.visible = false
			if label_gesto_activo: label_gesto_activo.visible = false
			if label_flecha_tiro_up: label_flecha_tiro_up.visible = false
			if label_flecha_tiro_down: label_flecha_tiro_down.visible = false
			if label_flecha_pase_up: label_flecha_pase_up.visible = false
			if _contenedor_aux_corner: _contenedor_aux_corner.visible = false
			if _contenedor_aux_penal: _contenedor_aux_penal.visible = false
			if _contenedor_aux_tiro_libre: _contenedor_aux_tiro_libre.visible = true
			if contenedor_tiro_libre: contenedor_tiro_libre.visible = true
			_actualizar_textos_aux_tiro_libre()
			queue_redraw()
		
		ModoHUD.CORNER:
			_asegurar_botones_aux_corner()
			_modo_penal_lanzador_activo = false
			_modo_penal_portero_activo = false
			_modo_corner_activo = true
			_vista_tactica_corner = true
			_vista_tactica_tl_partido = false
			_modo_tiro_libre_activo = false
			_pos_diana_volta_corner = Vector3(14.6, 0.04, 0.0)
			_swipe_pos_actual_tl = Vector2.ZERO
			_dir_salida_swipe_tl = Vector2.ZERO
			_vel_pico_inicial_swipe_tl = 0.0
			_puntos_arco_3d_tl.clear()
			if joystick_base: joystick_base.visible = true
			if btn_pase: btn_pase.visible = true
			if btn_hueco: btn_hueco.visible = true
			if btn_tiro: btn_tiro.visible = true
			if btn_sprint: btn_sprint.visible = true
			if barra_potencia: barra_potencia.visible = false
			if label_gesto_activo: label_gesto_activo.visible = false
			if label_flecha_tiro_up: label_flecha_tiro_up.visible = false
			if label_flecha_tiro_down: label_flecha_tiro_down.visible = false
			if label_flecha_pase_up: label_flecha_pase_up.visible = true
			btn_pase.text = "Pase"
			btn_hueco.text = "Pase pr."
			btn_tiro.text = "Disparo"
			btn_sprint.text = "Fijo"
			_asignar_estilo_boton(btn_pase, _style_pase_ataque)
			_asignar_estilo_boton(btn_hueco, _style_hueco_ataque)
			_asignar_estilo_boton(btn_tiro, _style_tiro_ataque)
			_asignar_estilo_boton(btn_sprint, _style_sprint_ataque)
			if _contenedor_aux_penal: _contenedor_aux_penal.visible = false
			if _contenedor_aux_tiro_libre: _contenedor_aux_tiro_libre.visible = false
			if contenedor_tiro_libre: contenedor_tiro_libre.visible = false
			if _contenedor_aux_corner: _contenedor_aux_corner.visible = true
			_actualizar_textos_aux_corner()
			queue_redraw()
		
		ModoHUD.PENAL_LANZADOR:
			_asegurar_botones_aux_penal()
			_modo_penal_lanzador_activo = true
			_modo_penal_portero_activo = false
			_modo_corner_activo = false
			_vista_tactica_corner = false
			_modo_tiro_libre_activo = false
			_en_pausa_penal_tl = false
			_en_secuencia_carrera_tl = false
			_capturando_swipe_tiro_libre = false
			_swipe_puntos.clear()
			_puntos_arco_3d_tl.clear()
			_penal_pos_arco_objetivo = Vector3(20.0, 0.0, 0.0)
			if joystick_base: joystick_base.visible = false
			if btn_pase: btn_pase.visible = false
			if btn_hueco: btn_hueco.visible = false
			if btn_tiro: btn_tiro.visible = false
			if btn_sprint: btn_sprint.visible = false
			if barra_potencia: barra_potencia.visible = false
			if label_gesto_activo: label_gesto_activo.visible = false
			if label_flecha_tiro_up: label_flecha_tiro_up.visible = false
			if label_flecha_tiro_down: label_flecha_tiro_down.visible = false
			if label_flecha_pase_up: label_flecha_pase_up.visible = false
			if _contenedor_aux_corner: _contenedor_aux_corner.visible = false
			if _contenedor_aux_tiro_libre: _contenedor_aux_tiro_libre.visible = false
			if contenedor_tiro_libre: contenedor_tiro_libre.visible = false
			if _contenedor_aux_penal: _contenedor_aux_penal.visible = true
			_actualizar_textos_aux_penal()
			queue_redraw()
		
		ModoHUD.PENAL_PORTERO:
			_modo_penal_lanzador_activo = false
			_modo_penal_portero_activo = true
			_modo_corner_activo = false
			_vista_tactica_corner = false
			_vista_tactica_tl_partido = false
			_modo_tiro_libre_activo = false
			_en_pausa_penal_tl = false
			_en_secuencia_carrera_tl = false
			_penal_gk_touch_id = -1
			_penal_gk_accion_pendiente.clear()
			_penal_gk_signo_elegido = 0.0
			_puntos_arco_3d_tl.clear()
			if joystick_base: joystick_base.visible = false
			if btn_pase: btn_pase.visible = false
			if btn_hueco: btn_hueco.visible = false
			if btn_tiro: btn_tiro.visible = false
			if btn_sprint: btn_sprint.visible = false
			if barra_potencia: barra_potencia.visible = false
			if label_gesto_activo: label_gesto_activo.visible = false
			if label_flecha_tiro_up: label_flecha_tiro_up.visible = false
			if label_flecha_tiro_down: label_flecha_tiro_down.visible = false
			if label_flecha_pase_up: label_flecha_pase_up.visible = false
			if _contenedor_aux_corner: _contenedor_aux_corner.visible = false
			if _contenedor_aux_penal: _contenedor_aux_penal.visible = false
			if _contenedor_aux_tiro_libre: _contenedor_aux_tiro_libre.visible = false
			if contenedor_tiro_libre: contenedor_tiro_libre.visible = false
			queue_redraw()
	
	if nuevo_modo != ModoHUD.TIRO_LIBRE and nuevo_modo != ModoHUD.CORNER and nuevo_modo != ModoHUD.PENAL_LANZADOR and nuevo_modo != ModoHUD.PENAL_PORTERO:
		_modo_penal_lanzador_activo = false
		_modo_penal_portero_activo = false
		_penal_gk_accion_pendiente.clear()
		_penal_gk_touch_id = -1
		_modo_corner_activo = false
		_vista_tactica_corner = false
		_vista_tactica_tl_partido = false
		_modo_tiro_libre_activo = false
		_capturando_swipe_tiro_libre = false
		_swipe_puntos.clear()
		_swipe_pos_actual_tl = Vector2.ZERO
		_dir_salida_swipe_tl = Vector2.ZERO
		_vel_pico_inicial_swipe_tl = 0.0
		_puntos_arco_3d_tl.clear()
		queue_redraw()
		if _contenedor_aux_corner: _contenedor_aux_corner.visible = false
		if _contenedor_aux_penal: _contenedor_aux_penal.visible = false
		if _contenedor_aux_tiro_libre: _contenedor_aux_tiro_libre.visible = false
		if contenedor_tiro_libre: contenedor_tiro_libre.visible = false
		if joystick_base: joystick_base.visible = true
		if btn_pase: btn_pase.visible = true
		if btn_hueco: btn_hueco.visible = true
		if btn_tiro: btn_tiro.visible = true
		if btn_sprint: btn_sprint.visible = true


func _asegurar_botones_aux_tiro_libre() -> void:
	if _contenedor_aux_tiro_libre != null and is_instance_valid(_contenedor_aux_tiro_libre):
		return
	_contenedor_aux_tiro_libre = VBoxContainer.new()
	_contenedor_aux_tiro_libre.name = "ContenedorAuxTiroLibre"
	_contenedor_aux_tiro_libre.visible = false
	_contenedor_aux_tiro_libre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_contenedor_aux_tiro_libre.anchors_preset = Control.PRESET_TOP_RIGHT
	_contenedor_aux_tiro_libre.anchor_left = 1.0
	_contenedor_aux_tiro_libre.anchor_right = 1.0
	_contenedor_aux_tiro_libre.offset_left = -256.0
	_contenedor_aux_tiro_libre.offset_top = 124.0
	_contenedor_aux_tiro_libre.offset_right = -36.0
	_contenedor_aux_tiro_libre.offset_bottom = 228.0
	_contenedor_aux_tiro_libre.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_contenedor_aux_tiro_libre.add_theme_constant_override("separation", 12)

	var estilo_blanco: StyleBoxFlat = StyleBoxFlat.new()
	estilo_blanco.bg_color = Color(0.98, 0.99, 1.0, 0.96)
	estilo_blanco.border_width_left = 1
	estilo_blanco.border_width_top = 1
	estilo_blanco.border_width_right = 1
	estilo_blanco.border_width_bottom = 1
	estilo_blanco.border_color = Color(0.84, 0.89, 0.95, 0.95)
	estilo_blanco.corner_radius_top_left = 8
	estilo_blanco.corner_radius_top_right = 8
	estilo_blanco.corner_radius_bottom_right = 8
	estilo_blanco.corner_radius_bottom_left = 8
	estilo_blanco.content_margin_left = 16.0
	estilo_blanco.content_margin_top = 8.0
	estilo_blanco.content_margin_right = 16.0
	estilo_blanco.content_margin_bottom = 8.0
	estilo_blanco.shadow_color = Color(0.0, 0.04, 0.10, 0.26)
	estilo_blanco.shadow_size = 5

	_btn_tl_lanzador = Button.new()
	_btn_tl_lanzador.custom_minimum_size = Vector2(220.0, 44.0)
	_btn_tl_lanzador.focus_mode = Control.FOCUS_NONE
	_btn_tl_lanzador.add_theme_font_size_override("font_size", 14)
	_btn_tl_lanzador.add_theme_color_override("font_color", Color(0.04, 0.43, 0.74, 1.0))
	_btn_tl_lanzador.add_theme_color_override("font_hover_color", Color(0.02, 0.34, 0.62, 1.0))
	_btn_tl_lanzador.add_theme_color_override("font_pressed_color", Color(0.02, 0.28, 0.54, 1.0))
	_btn_tl_lanzador.add_theme_stylebox_override("normal", estilo_blanco)
	_btn_tl_lanzador.add_theme_stylebox_override("hover", estilo_blanco)
	_btn_tl_lanzador.add_theme_stylebox_override("pressed", estilo_blanco)
	_btn_tl_lanzador.text = "Elegir lanzador"
	_btn_tl_lanzador.pressed.connect(_on_tl_lanzador_pressed)
	_contenedor_aux_tiro_libre.add_child(_btn_tl_lanzador)

	_btn_tl_vista = Button.new()
	_btn_tl_vista.custom_minimum_size = Vector2(220.0, 44.0)
	_btn_tl_vista.focus_mode = Control.FOCUS_NONE
	_btn_tl_vista.add_theme_font_size_override("font_size", 14)
	_btn_tl_vista.add_theme_color_override("font_color", Color(0.04, 0.43, 0.74, 1.0))
	_btn_tl_vista.add_theme_color_override("font_hover_color", Color(0.02, 0.34, 0.62, 1.0))
	_btn_tl_vista.add_theme_color_override("font_pressed_color", Color(0.02, 0.28, 0.54, 1.0))
	_btn_tl_vista.add_theme_stylebox_override("normal", estilo_blanco)
	_btn_tl_vista.add_theme_stylebox_override("hover", estilo_blanco)
	_btn_tl_vista.add_theme_stylebox_override("pressed", estilo_blanco)
	_btn_tl_vista.text = "Cambiar vista"
	_btn_tl_vista.pressed.connect(_on_tl_vista_pressed)
	_contenedor_aux_tiro_libre.add_child(_btn_tl_vista)

	add_child(_contenedor_aux_tiro_libre)


func _actualizar_textos_aux_tiro_libre() -> void:
	if _btn_tl_lanzador != null:
		_btn_tl_lanzador.text = "Elegir lanzador"
	if _btn_tl_vista != null:
		_btn_tl_vista.text = "Vista disparo" if _vista_tactica_tl_partido else "Cambiar vista"


func _on_tl_lanzador_pressed() -> void:
	if not _modo_tiro_libre_activo or _en_secuencia_carrera_tl or _gestor_partido == null:
		return
	if _gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta:
		return
	if _gestor_partido.has_method("cambiar_lanzador_tiro_libre"):
		_gestor_partido.cambiar_lanzador_tiro_libre()
	var cam_tl: CamaraTransmision = _obtener_camara_transmision()
	if cam_tl != null and not _vista_tactica_tl_partido:
		cam_tl._sincronizar_etiquetas_ots_jugadores(true)


func _on_tl_vista_pressed() -> void:
	if not _modo_tiro_libre_activo or _en_secuencia_carrera_tl or _gestor_partido == null:
		return
	_vista_tactica_tl_partido = not _vista_tactica_tl_partido
	conmutar_vista_tiro_libre(_vista_tactica_tl_partido)
	var cam_v: CamaraTransmision = _obtener_camara_transmision()
	if cam_v != null:
		if _vista_tactica_tl_partido:
			cam_v.regresar_a_broadcast(0.22)
		else:
			var pos_b_v: Vector3 = _gestor_partido.obtener_pos_saque()
			var pos_arco_v: Vector3 = Vector3(20.0 if _gestor_partido.obtener_equipo_sacador() == 0 else -20.0, 0.0, 0.0)
			cam_v.activar_camara_tiro_libre(pos_b_v, pos_arco_v, _gestor_partido.distancia_barrera_futsal, 0.0, Vector3.ZERO, false)
	_actualizar_textos_aux_tiro_libre()


func _es_posicion_en_ui_tiro_libre(pos_pantalla: Vector2) -> bool:
	for b_tl: Button in [_btn_tl_lanzador, _btn_tl_vista]:
		if b_tl != null and is_instance_valid(b_tl) and b_tl.is_visible_in_tree():
			if b_tl.get_global_rect().has_point(pos_pantalla):
				return true
	return false


func _asegurar_botones_aux_corner() -> void:
	if _contenedor_aux_corner != null and is_instance_valid(_contenedor_aux_corner):
		return
	_contenedor_aux_corner = VBoxContainer.new()
	_contenedor_aux_corner.name = "ContenedorAuxCorner"
	_contenedor_aux_corner.visible = false
	_contenedor_aux_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_contenedor_aux_corner.anchors_preset = Control.PRESET_TOP_RIGHT
	_contenedor_aux_corner.anchor_left = 1.0
	_contenedor_aux_corner.anchor_right = 1.0
	_contenedor_aux_corner.offset_left = -224.0
	_contenedor_aux_corner.offset_top = 66.0
	_contenedor_aux_corner.offset_right = -16.0
	_contenedor_aux_corner.offset_bottom = 224.0
	_contenedor_aux_corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_contenedor_aux_corner.add_theme_constant_override("separation", 8)

	var estilo_aux: StyleBoxFlat = StyleBoxFlat.new()
	estilo_aux.bg_color = Color(0.09, 0.14, 0.24, 0.90)
	estilo_aux.border_width_left = 1
	estilo_aux.border_width_top = 1
	estilo_aux.border_width_right = 1
	estilo_aux.border_width_bottom = 1
	estilo_aux.border_color = Color(0.35, 0.65, 0.95, 0.85)
	estilo_aux.corner_radius_top_left = 10
	estilo_aux.corner_radius_top_right = 10
	estilo_aux.corner_radius_bottom_right = 10
	estilo_aux.corner_radius_bottom_left = 10
	estilo_aux.content_margin_left = 12.0
	estilo_aux.content_margin_top = 6.0
	estilo_aux.content_margin_right = 12.0
	estilo_aux.content_margin_bottom = 6.0

	_btn_corner_vista = Button.new()
	_btn_corner_vista.custom_minimum_size = Vector2(204.0, 38.0)
	_btn_corner_vista.focus_mode = Control.FOCUS_NONE
	_btn_corner_vista.add_theme_font_size_override("font_size", 12)
	_btn_corner_vista.add_theme_stylebox_override("normal", estilo_aux)
	_btn_corner_vista.add_theme_stylebox_override("hover", estilo_aux)
	_btn_corner_vista.add_theme_stylebox_override("pressed", estilo_aux)
	_btn_corner_vista.text = "🎯 DIANA PISO: ON"
	_btn_corner_vista.pressed.connect(_on_corner_vista_pressed)
	_contenedor_aux_corner.add_child(_btn_corner_vista)

	_btn_corner_estrategia = Button.new()
	_btn_corner_estrategia.custom_minimum_size = Vector2(204.0, 38.0)
	_btn_corner_estrategia.focus_mode = Control.FOCUS_NONE
	_btn_corner_estrategia.add_theme_font_size_override("font_size", 12)
	_btn_corner_estrategia.add_theme_stylebox_override("normal", estilo_aux)
	_btn_corner_estrategia.add_theme_stylebox_override("hover", estilo_aux)
	_btn_corner_estrategia.add_theme_stylebox_override("pressed", estilo_aux)
	_btn_corner_estrategia.text = "📋 ESTRATEGIA: 2° PALO"
	_btn_corner_estrategia.pressed.connect(_on_corner_estrategia_pressed)
	_contenedor_aux_corner.add_child(_btn_corner_estrategia)

	_btn_corner_corto = Button.new()
	_btn_corner_corto.custom_minimum_size = Vector2(204.0, 38.0)
	_btn_corner_corto.focus_mode = Control.FOCUS_NONE
	_btn_corner_corto.add_theme_font_size_override("font_size", 12)
	_btn_corner_corto.add_theme_stylebox_override("normal", estilo_aux)
	_btn_corner_corto.add_theme_stylebox_override("hover", estilo_aux)
	_btn_corner_corto.add_theme_stylebox_override("pressed", estilo_aux)
	_btn_corner_corto.text = "👟 CÓRNER CORTO"
	_btn_corner_corto.pressed.connect(_on_corner_corto_pressed)
	_contenedor_aux_corner.add_child(_btn_corner_corto)

	add_child(_contenedor_aux_corner)


func _actualizar_textos_aux_corner() -> void:
	if _btn_corner_vista != null:
		_btn_corner_vista.text = "🎯 DIANA PISO: ON" if _mostrar_diana_volta_corner else "🎯 DIANA PISO: OFF"
	if _btn_corner_estrategia != null and _gestor_partido != null and _gestor_partido.has_method("obtener_nombre_rutina_corner"):
		_btn_corner_estrategia.text = "📋 JUGADA: %s" % _gestor_partido.obtener_nombre_rutina_corner()
	if _btn_corner_corto != null and _gestor_partido != null and "_corner_corto_activo" in _gestor_partido:
		_btn_corner_corto.text = "👟 CÓRNER LARGO" if _gestor_partido._corner_corto_activo else "👟 CÓRNER CORTO"


func _on_corner_vista_pressed() -> void:
	if not _modo_corner_activo or _en_secuencia_carrera_tl:
		return
	_mostrar_diana_volta_corner = not _mostrar_diana_volta_corner
	_actualizar_textos_aux_corner()
	queue_redraw()


func _on_corner_estrategia_pressed() -> void:
	if not _modo_corner_activo or _en_secuencia_carrera_tl or _gestor_partido == null:
		return
	if _gestor_partido.has_method("ciclar_rutina_corner"):
		_gestor_partido.ciclar_rutina_corner()
	_actualizar_textos_aux_corner()


func _on_corner_corto_pressed() -> void:
	if not _modo_corner_activo or _en_secuencia_carrera_tl or _gestor_partido == null:
		return
	if _gestor_partido.has_method("alternar_corner_corto"):
		_gestor_partido.alternar_corner_corto()
	_actualizar_textos_aux_corner()


func _es_posicion_en_ui_corner(pos_pantalla: Vector2) -> bool:
	for b_c: Button in [_btn_corner_vista, _btn_corner_estrategia, _btn_corner_corto]:
		if b_c != null and is_instance_valid(b_c) and b_c.is_visible_in_tree():
			if b_c.get_global_rect().has_point(pos_pantalla):
				return true
	return false


func _asegurar_botones_aux_penal() -> void:
	if _contenedor_aux_penal != null and is_instance_valid(_contenedor_aux_penal):
		return
	_contenedor_aux_penal = VBoxContainer.new()
	_contenedor_aux_penal.name = "ContenedorAuxPenal"
	_contenedor_aux_penal.visible = false
	_contenedor_aux_penal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_contenedor_aux_penal.anchors_preset = Control.PRESET_TOP_RIGHT
	_contenedor_aux_penal.anchor_left = 1.0
	_contenedor_aux_penal.anchor_right = 1.0
	_contenedor_aux_penal.offset_left = -224.0
	_contenedor_aux_penal.offset_top = 66.0
	_contenedor_aux_penal.offset_right = -16.0
	_contenedor_aux_penal.offset_bottom = 166.0
	_contenedor_aux_penal.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_contenedor_aux_penal.add_theme_constant_override("separation", 8)

	var estilo_aux_p: StyleBoxFlat = StyleBoxFlat.new()
	estilo_aux_p.bg_color = Color(0.09, 0.14, 0.24, 0.90)
	estilo_aux_p.border_width_left = 1
	estilo_aux_p.border_width_top = 1
	estilo_aux_p.border_width_right = 1
	estilo_aux_p.border_width_bottom = 1
	estilo_aux_p.border_color = Color(0.18, 0.90, 0.78, 0.85)
	estilo_aux_p.corner_radius_top_left = 10
	estilo_aux_p.corner_radius_top_right = 10
	estilo_aux_p.corner_radius_bottom_right = 10
	estilo_aux_p.corner_radius_bottom_left = 10
	estilo_aux_p.content_margin_left = 12.0
	estilo_aux_p.content_margin_top = 6.0
	estilo_aux_p.content_margin_right = 12.0
	estilo_aux_p.content_margin_bottom = 6.0

	_btn_penal_lanzador = Button.new()
	_btn_penal_lanzador.custom_minimum_size = Vector2(204.0, 38.0)
	_btn_penal_lanzador.focus_mode = Control.FOCUS_NONE
	_btn_penal_lanzador.add_theme_font_size_override("font_size", 12)
	_btn_penal_lanzador.add_theme_stylebox_override("normal", estilo_aux_p)
	_btn_penal_lanzador.add_theme_stylebox_override("hover", estilo_aux_p)
	_btn_penal_lanzador.add_theme_stylebox_override("pressed", estilo_aux_p)
	_btn_penal_lanzador.text = "👤 ELEGIR LANZADOR"
	_btn_penal_lanzador.pressed.connect(_on_penal_lanzador_pressed)
	_contenedor_aux_penal.add_child(_btn_penal_lanzador)

	_btn_penal_guia = Button.new()
	_btn_penal_guia.custom_minimum_size = Vector2(204.0, 38.0)
	_btn_penal_guia.focus_mode = Control.FOCUS_NONE
	_btn_penal_guia.add_theme_font_size_override("font_size", 12)
	_btn_penal_guia.add_theme_stylebox_override("normal", estilo_aux_p)
	_btn_penal_guia.add_theme_stylebox_override("hover", estilo_aux_p)
	_btn_penal_guia.add_theme_stylebox_override("pressed", estilo_aux_p)
	_btn_penal_guia.text = "🎯 GUÍA CIAN: ON"
	_btn_penal_guia.pressed.connect(_on_penal_guia_pressed)
	_contenedor_aux_penal.add_child(_btn_penal_guia)

	add_child(_contenedor_aux_penal)


func _actualizar_textos_aux_penal() -> void:
	if _btn_penal_lanzador != null:
		var sac_p: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido != null else obtener_jugador_activo()
		if sac_p != null and is_instance_valid(sac_p):
			var n_p: String = sac_p.nombre_jugador if sac_p.nombre_jugador != "" else sac_p.posicion_tactica
			_btn_penal_lanzador.text = "👤 #%d %s" % [sac_p.dorsal, n_p]
		else:
			_btn_penal_lanzador.text = "👤 ELEGIR LANZADOR"
	if _btn_penal_guia != null:
		_btn_penal_guia.text = "🎯 GUÍA CIAN: ON" if _mostrar_guia_penal else "🎯 GUÍA CIAN: OFF"


func _on_penal_lanzador_pressed() -> void:
	if not _modo_penal_lanzador_activo or _en_secuencia_carrera_tl or _en_pausa_penal_tl or _gestor_partido == null:
		return
	if _gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta:
		return
	if _gestor_partido.has_method("cambiar_lanzador_penal"):
		_gestor_partido.cambiar_lanzador_penal()
	_actualizar_textos_aux_penal()


func _on_penal_guia_pressed() -> void:
	if not _modo_penal_lanzador_activo:
		return
	_mostrar_guia_penal = not _mostrar_guia_penal
	_actualizar_textos_aux_penal()
	queue_redraw()


func _es_posicion_en_ui_penal(pos_pantalla: Vector2) -> bool:
	for b_p: Button in [_btn_penal_lanzador, _btn_penal_guia]:
		if b_p != null and is_instance_valid(b_p) and b_p.is_visible_in_tree():
			if b_p.get_global_rect().has_point(pos_pantalla):
				return true
	return false


func _obtener_portero_local_para_penal() -> Jugador3D:
	if get_tree() == null:
		return null
	for n: Node in get_tree().get_nodes_in_group("equipo_local"):
		var j: Jugador3D = n as Jugador3D
		if j != null and is_instance_valid(j) and (j.es_arquero or j.posicion_tactica == "PORTERO"):
			return j
	return null


func _obtener_portero_rival_para_penal() -> Jugador3D:
	if get_tree() == null:
		return null
	for n: Node in get_tree().get_nodes_in_group("equipo_visitante"):
		var j: Jugador3D = n as Jugador3D
		if j != null and is_instance_valid(j) and (j.es_arquero or j.posicion_tactica == "PORTERO"):
			return j
	return null


func notificar_pie_apoyo_penal_rival(y_tiro_ia: float = -1.0) -> void:
	if not _modo_penal_portero_activo:
		return
	var jug_gk: Jugador3D = _obtener_portero_local_para_penal()
	if jug_gk != null and is_instance_valid(jug_gk) and not _penal_gk_accion_pendiente.is_empty():
		var dir_z: float = float(_penal_gk_accion_pendiente.get("dir_z_mundo", 0.0))
		var nivel_h: int = int(_penal_gk_accion_pendiente.get("nivel_altura", 1))
		jug_gk.ejecutar_estirada_penal(dir_z, nivel_h, 1.0, y_tiro_ia)
		_penal_gk_accion_pendiente.clear()
		_penal_gk_signo_elegido = 0.0


## Conmuta de forma adaptativa la UI en tiros libres y córners (Vista táctica vs Vista OTS con swipe)
func conmutar_vista_tiro_libre(es_tactica: bool) -> void:
	if not _modo_tiro_libre_activo:
		return
	if es_tactica:
		_capturando_swipe_tiro_libre = false
		_swipe_puntos.clear()
		_swipe_pos_actual_tl = Vector2.ZERO
		_dir_salida_swipe_tl = Vector2.ZERO
		_vel_pico_inicial_swipe_tl = 0.0
		_puntos_arco_3d_tl.clear()
		queue_redraw()
		if contenedor_tiro_libre: contenedor_tiro_libre.visible = false
		if joystick_base: joystick_base.visible = true
		if btn_pase:
			btn_pase.visible = true
			btn_pase.text = "Pase"
			_asignar_estilo_boton(btn_pase, _style_pase_ataque)
		if btn_hueco:
			btn_hueco.visible = true
			btn_hueco.text = "Pase pr."
			_asignar_estilo_boton(btn_hueco, _style_hueco_ataque)
		if btn_tiro:
			btn_tiro.visible = true
			btn_tiro.text = "Disparo"
			_asignar_estilo_boton(btn_tiro, _style_tiro_ataque)
		if btn_sprint:
			btn_sprint.visible = true
			btn_sprint.text = "Esprintar"
			_asignar_estilo_boton(btn_sprint, _style_sprint_ataque)
	else:
		if contenedor_tiro_libre: contenedor_tiro_libre.visible = true
		if joystick_base: joystick_base.visible = false
		if btn_pase: btn_pase.visible = false
		if btn_hueco: btn_hueco.visible = false
		if btn_tiro: btn_tiro.visible = false
		if btn_sprint: btn_sprint.visible = false


func _inicializar_estilos_botones() -> void:
	# Estilos de Ataque estilo eFootball (círculos verde esmeralda oscuro traslúcido + doble aro luminoso)
	var bg_atq: Color = Color(0.04, 0.21, 0.14, 0.68)
	var borde_atq: Color = Color(0.78, 0.95, 0.88, 0.84)
	_style_pase_ataque = _crear_estilo_circular(bg_atq, borde_atq, 56)
	_style_hueco_ataque = _crear_estilo_circular(bg_atq, borde_atq, 55)
	_style_tiro_ataque = _crear_estilo_circular(bg_atq, borde_atq, 56)
	_style_sprint_ataque = _crear_estilo_circular(bg_atq, borde_atq, 61)
	
	# Estilos de Defensa estilo eFootball (círculos verde-azulado pizarra traslúcido + doble aro hielo)
	var bg_def: Color = Color(0.05, 0.18, 0.22, 0.70)
	var borde_def: Color = Color(0.78, 0.91, 0.98, 0.84)
	_style_pase_defensa = _crear_estilo_circular(bg_def, borde_def, 56)
	_style_hueco_defensa = _crear_estilo_circular(bg_def, borde_def, 55)
	_style_tiro_defensa = _crear_estilo_circular(bg_def, borde_def, 56)
	_style_sprint_defensa = _crear_estilo_circular(bg_def, borde_def, 61)


func _crear_estilo_circular(bg: Color, borde: Color, radio: int) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = borde
	sb.corner_radius_top_left = radio
	sb.corner_radius_top_right = radio
	sb.corner_radius_bottom_right = radio
	sb.corner_radius_bottom_left = radio
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.28)
	sb.shadow_size = 4
	return sb


func _asignar_estilo_boton(boton: Button, estilo: StyleBoxFlat) -> void:
	if boton == null or estilo == null:
		return
	boton.add_theme_stylebox_override("normal", estilo)
	boton.add_theme_stylebox_override("hover", estilo)
	boton.add_theme_stylebox_override("pressed", estilo)


func _animar_boton_presionado(boton: Button, presionado: bool) -> void:
	if boton == null or not is_instance_valid(boton):
		return
	boton.pivot_offset = boton.size * 0.5
	if presionado:
		boton.scale = Vector2(0.88, 0.88)
		boton.modulate = Color(1.35, 1.35, 1.35, 1.0)
	else:
		boton.scale = Vector2(1.0, 1.0)
		boton.modulate = Color(1.0, 1.0, 1.0, 1.0)


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	_actualizar_tipo_mando_conectado()


func _actualizar_tipo_mando_conectado() -> void:
	var hay_nintendo: bool = false
	for dev: int in Input.get_connected_joypads():
		var nom: String = Input.get_joy_name(dev).to_lower()
		print("[Futsal3D Gamepad] Mando detectado (ID %d): '%s'" % [dev, Input.get_joy_name(dev)])
		if nom.contains("switch") or nom.contains("nintendo") or nom.contains("pro controller") or nom.contains("joy-con"):
			hay_nintendo = true
	modo_mando_nintendo = hay_nintendo
	if modo_mando_nintendo:
		print("[Futsal3D Gamepad] Configurado Modo Nintendo: A=Pase, B=Tiro, X=Corto/Elevado, Y=Hueco.")
	else:
		print("[Futsal3D Gamepad] Configurado Modo Estándar/Xbox: A=Pase, B=Tiro, X=Corto/Elevado, Y=Hueco.")


# ==============================================================================
# 2. DETECCIÓN DE GESTOS SWIPE / FLICK Y JOYSTICK MULTITÁCTIL
# ==============================================================================

func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED:
		if is_inside_tree() and not is_visible_in_tree():
			_soltar_joystick()
			_accion_cargando = ""
			_potencia_acumulada = 0.0
			_tiro_touch_id = -1
			_pase_touch_id = -1
			_hueco_touch_id = -1
			_sprint_touch_id = -1
			_tiro_mouse_activo = false
			_pase_mouse_activo = false
			_hueco_mouse_activo = false
			_sprint_mouse_activo = false
			_pase_ignorando_hasta_soltar = false
			_penal_gk_touch_id = -1
			_penal_gk_accion_pendiente.clear()
			_en_pausa_penal_tl = false
			var jug: Jugador3D = obtener_jugador_activo()
			if jug and is_instance_valid(jug):
				jug.direccion_virtual = Vector2.ZERO
				jug.establecer_apretar_defensivo(false)


func _evaluar_doble_toque_parada_rapida(pos_pantalla: Vector2) -> void:
	if _modo_defensivo_actual or _modo_tiro_libre_activo:
		return
	var view_w: float = get_viewport_rect().size.x
	if pos_pantalla.x >= view_w * 0.45 or pos_pantalla.y <= 90.0:
		return
	var ahora_s: float = float(Time.get_ticks_msec()) * 0.001
	var es_segundo_tap: bool = (
		(ahora_s - _ultimo_tap_izq_s) <= 0.30
		and pos_pantalla.distance_to(_ultimo_tap_izq_pos) <= 48.0
		and _direccion_joystick_actual.length() < 0.25
	)
	if es_segundo_tap:
		var jug_parada: Jugador3D = obtener_jugador_activo()
		if jug_parada != null and is_instance_valid(jug_parada):
			if jug_parada.tiene_posesion and not jug_parada.tiene_balon_en_manos and not jug_parada._en_posicion_saque:
				jug_parada.ejecutar_parada_rapida()
				_ultimo_tap_izq_s = -10.0
				return
			elif jug_parada.esta_recibiendo_pase_propio():
				jug_parada.pre_cargar_pisada_control()
				_ultimo_tap_izq_s = -10.0
				return
	_ultimo_tap_izq_s = ahora_s
	_ultimo_tap_izq_pos = pos_pantalla


func _input(event: InputEvent) -> void:
	if not visible or not is_processing_input():
		return
	
	if event is InputEventJoypadButton:
		_procesar_evento_boton_gamepad(event as InputEventJoypadButton)
		return
	
	# Si está activo el modo Penal (Lanzador o Portero), gestionar gestos específicos sin joystick/botones
	if _modo_penal_lanzador_activo:
		_manejar_input_swipe_penal_lanzador(event)
		return
	if _modo_penal_portero_activo:
		_manejar_input_swipe_penal_portero(event)
		return

	# Si está activo el modo Tiro Libre o Córner en vista OTS, capturar trazo táctil y botones auxiliares
	if _modo_tiro_libre_activo and not _vista_tactica_corner and not _vista_tactica_tl_partido:
		_manejar_input_swipe_tiro_libre(event)
		return
	if _vista_tactica_corner or _vista_tactica_tl_partido:
		if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed and (_es_posicion_en_ui_corner((event as InputEventScreenTouch).position) or _es_posicion_en_ui_tiro_libre((event as InputEventScreenTouch).position)):
			return
		if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (_es_posicion_en_ui_corner((event as InputEventMouseButton).position) or _es_posicion_en_ui_tiro_libre((event as InputEventMouseButton).position)):
			return
	
	# Si el árbitro pitó falta o está en cinemática/pre-pitazo, bloquear acciones de juego abierto
	if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
		return
	
	# A. Eventos Táctiles Nativos (Android / Pantallas Multitouch)
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			var boton_tocado: Button = _detectar_boton_tocado(touch.position)
			if boton_tocado == btn_tiro:
				_iniciar_toque_tiro(touch.index, touch.position)
				return
			elif boton_tocado == btn_pase:
				_iniciar_toque_pase(touch.index, touch.position)
				return
			elif boton_tocado == btn_hueco:
				_iniciar_toque_hueco(touch.index, touch.position)
				return
			elif boton_tocado == btn_sprint:
				_iniciar_toque_sprint(touch.index, touch.position)
				return
			
			_evaluar_doble_toque_parada_rapida(touch.position)
			
			# ¿Tocó el Joystick Virtual?
			if joystick_base:
				var pos_local_joy: Vector2 = joystick_base.get_global_transform().affine_inverse() * touch.position
				if pos_local_joy.distance_to(_centro_joystick) <= _radio_maximo_joystick * 1.55:
					_tocando_joystick = true
					_joystick_touch_id = touch.index
					_actualizar_pomo(pos_local_joy)
					return
		else:
			# Liberación de dedo según su índice multitáctil
			if touch.index == _joystick_touch_id:
				_soltar_joystick()
			elif touch.index == _tiro_touch_id:
				_finalizar_toque_tiro()
			elif touch.index == _pase_touch_id:
				_finalizar_toque_pase()
			elif touch.index == _hueco_touch_id:
				_finalizar_toque_hueco()
			elif touch.index == _sprint_touch_id:
				_finalizar_toque_sprint()
	
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if _tocando_joystick and drag.index == _joystick_touch_id:
			var pos_local_joy: Vector2 = joystick_base.get_global_transform().affine_inverse() * drag.position
			_actualizar_pomo(pos_local_joy)
		elif drag.index == _tiro_touch_id:
			_actualizar_swipe_tiro(drag.position)
		elif drag.index == _pase_touch_id:
			_actualizar_swipe_pase(drag.position)
		elif drag.index == _hueco_touch_id:
			_actualizar_swipe_hueco(drag.position)
		elif drag.index == _sprint_touch_id:
			_actualizar_swipe_sprint(drag.position)
	
	# B. Soporte Mouse para pruebas en Editor / PC
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var boton_mouse: Button = _detectar_boton_tocado(mb.position)
				if _tiro_touch_id == -1 and boton_mouse == btn_tiro:
					_tiro_mouse_activo = true
					_iniciar_toque_tiro(-10, mb.position)
					return
				elif _pase_touch_id == -1 and boton_mouse == btn_pase:
					_pase_mouse_activo = true
					_iniciar_toque_pase(-11, mb.position)
					return
				elif _hueco_touch_id == -1 and boton_mouse == btn_hueco:
					_hueco_mouse_activo = true
					_iniciar_toque_hueco(-12, mb.position)
					return
				elif _sprint_touch_id == -1 and boton_mouse == btn_sprint:
					_sprint_mouse_activo = true
					_iniciar_toque_sprint(-13, mb.position)
					return
				_evaluar_doble_toque_parada_rapida(mb.position)
				if joystick_base:
					var pos_local_joy: Vector2 = joystick_base.get_global_transform().affine_inverse() * mb.position
					if pos_local_joy.distance_to(_centro_joystick) <= _radio_maximo_joystick * 1.55:
						_tocando_joystick = true
						_actualizar_pomo(pos_local_joy)
						return
			else:
				if _tocando_joystick and _joystick_touch_id == -1:
					_soltar_joystick()
				if _tiro_mouse_activo:
					_tiro_mouse_activo = false
					_finalizar_toque_tiro()
				if _pase_mouse_activo:
					_pase_mouse_activo = false
					_finalizar_toque_pase()
				if _hueco_mouse_activo:
					_hueco_mouse_activo = false
					_finalizar_toque_hueco()
				if _sprint_mouse_activo:
					_sprint_mouse_activo = false
					_finalizar_toque_sprint()
	
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _tocando_joystick and _joystick_touch_id == -1:
			var pos_local_joy: Vector2 = joystick_base.get_global_transform().affine_inverse() * mm.position
			_actualizar_pomo(pos_local_joy)
		elif _tiro_mouse_activo:
			_actualizar_swipe_tiro(mm.position)
		elif _pase_mouse_activo:
			_actualizar_swipe_pase(mm.position)
		elif _hueco_mouse_activo:
			_actualizar_swipe_hueco(mm.position)
		elif _sprint_mouse_activo:
			_actualizar_swipe_sprint(mm.position)


## Detecta qué botón fue presionado usando un área circular ampliada (+margen_tactil_boton_px)
## y priorizando el centro más cercano para evitar toques erróneos en pantallas táctiles densas.
func _detectar_boton_tocado(pos_global: Vector2) -> Button:
	var botones: Array[Button] = [btn_tiro, btn_pase, btn_hueco, btn_sprint]
	var mejor_boton: Button = null
	var menor_dist_norm: float = 999.0
	
	for b: Button in botones:
		if b == null or not b.visible:
			continue
		var rect: Rect2 = b.get_global_rect()
		var centro: Vector2 = rect.get_center()
		var radio_efectivo: float = (maxf(rect.size.x, rect.size.y) * 0.5) + margen_tactil_boton_px
		var dist: float = pos_global.distance_to(centro)
		if dist <= radio_efectivo:
			var dist_norm: float = dist / maxf(1.0, radio_efectivo)
			if dist_norm < menor_dist_norm:
				menor_dist_norm = dist_norm
				mejor_boton = b
	
	return mejor_boton


func _punto_en_boton(boton: Button, pos_global: Vector2) -> bool:
	return _detectar_boton_tocado(pos_global) == boton


func _intentar_finta_tiro_desde_pase() -> bool:
	var jug: Jugador3D = obtener_jugador_activo()
	var en_carga_tiro: bool = (_accion_cargando == "TIRO")
	var en_windup_tiro: bool = (jug != null and is_instance_valid(jug) and jug.tiene_windup_activo() and jug._windup_tipo_accion == "TIRO")
	if not en_carga_tiro and not en_windup_tiro:
		return false
	if jug == null or not is_instance_valid(jug) or not jug.tiene_posesion:
		return false
	_accion_cargando = ""
	_potencia_acumulada = 0.0
	_gesto_tiro_detectado = Jugador3D.TipoTiro.NORMAL
	_tiro_touch_id = -1
	_tiro_mouse_activo = false
	_resaltar_indicadores_swipe_tiro(Jugador3D.TipoTiro.NORMAL)
	if barra_potencia:
		barra_potencia.visible = false
	jug.ejecutar_finta_tiro()
	return true


## Inicia toque en Botón TIRO (Ataque: carga potencia y Swipe ▲ Vaselina / ▼ Colocado / ◀▶ Impresionante | Defensa: Entrada / ▼ Barrida)
func _iniciar_toque_tiro(touch_idx: int, pos_inicial: Vector2) -> void:
	_tiro_touch_id = touch_idx
	_tiro_pos_inicial = pos_inicial
	_gesto_tiro_detectado = Jugador3D.TipoTiro.NORMAL
	_tiro_defensa_barrida_ejecutada = false
	_animar_boton_presionado(btn_tiro, true)
	_resaltar_indicadores_swipe_tiro(Jugador3D.TipoTiro.NORMAL)
	
	if _modo_defensivo_actual:
		return
	
	_accion_cargando = "TIRO"
	_potencia_acumulada = 0.18


func _actualizar_swipe_tiro(pos_actual: Vector2) -> void:
	if _modo_defensivo_actual:
		if not _tiro_defensa_barrida_ejecutada and (pos_actual.y - _tiro_pos_inicial.y) >= umbral_swipe_px:
			_tiro_defensa_barrida_ejecutada = true
			var jug_b: Jugador3D = obtener_jugador_activo()
			if jug_b and is_instance_valid(jug_b):
				jug_b.accion_principal_presionada(1.0, Jugador3D.TipoTiro.NORMAL, true)
			if label_gesto_activo:
				label_gesto_activo.text = "▼ BARRIDA DESLIZANTE"
				label_gesto_activo.visible = true
		return
	if _accion_cargando != "TIRO":
		return
	
	var delta_x: float = pos_actual.x - _tiro_pos_inicial.x
	var delta_y: float = pos_actual.y - _tiro_pos_inicial.y
	if absf(delta_x) >= umbral_swipe_px and absf(delta_x) >= absf(delta_y):
		_gesto_tiro_detectado = Jugador3D.TipoTiro.IMPRESIONANTE
	elif delta_y <= -umbral_swipe_px:
		_gesto_tiro_detectado = Jugador3D.TipoTiro.VASELINA
	elif delta_y >= umbral_swipe_px:
		_gesto_tiro_detectado = Jugador3D.TipoTiro.COLOCADO
	else:
		_gesto_tiro_detectado = Jugador3D.TipoTiro.NORMAL
	
	_resaltar_indicadores_swipe_tiro(_gesto_tiro_detectado)


func _finalizar_toque_tiro() -> void:
	_tiro_touch_id = -1
	_animar_boton_presionado(btn_tiro, false)
	_resaltar_indicadores_swipe_tiro(Jugador3D.TipoTiro.NORMAL)
	if label_gesto_activo:
		label_gesto_activo.visible = false
	
	if _modo_defensivo_actual:
		if not _tiro_defensa_barrida_ejecutada:
			var jug_ent: Jugador3D = obtener_jugador_activo()
			if jug_ent and is_instance_valid(jug_ent):
				jug_ent.accion_principal_presionada(1.0, Jugador3D.TipoTiro.NORMAL, false)
		_tiro_defensa_barrida_ejecutada = false
		return
	
	if _accion_cargando == "TIRO":
		var pot: float = _potencia_acumulada
		var tipo_tiro_final: int = _gesto_tiro_detectado
		_accion_cargando = ""
		_potencia_acumulada = 0.0
		_gesto_tiro_detectado = Jugador3D.TipoTiro.NORMAL
		
		var jugador: Jugador3D = obtener_jugador_activo()
		if jugador and is_instance_valid(jugador):
			jugador.accion_principal_presionada(pot, tipo_tiro_final)
		tiro_solicitado.emit(pot, tipo_tiro_final)


## Inicia toque en Botón PASE (Ataque: Finta si cargaba tiro, si no carga Pase | Defensa: Cambiar cercano / direccional)
func _iniciar_toque_pase(touch_idx: int, pos_inicial: Vector2) -> void:
	_pase_touch_id = touch_idx
	_pase_pos_inicial = pos_inicial
	_gesto_pase_detectado = Jugador3D.TipoPase.RASO
	_pase_ignorando_hasta_soltar = false
	_cambio_direccional_disparado = false
	_animar_boton_presionado(btn_pase, true)
	
	if not _modo_defensivo_actual and _intentar_finta_tiro_desde_pase():
		_pase_ignorando_hasta_soltar = true
		return
	
	_resaltar_indicadores_swipe_pase(Jugador3D.TipoPase.RASO)
	if _modo_defensivo_actual:
		return
	
	_accion_cargando = "PASE"
	_potencia_acumulada = 0.12


func _actualizar_swipe_pase(pos_actual: Vector2) -> void:
	if _pase_ignorando_hasta_soltar:
		return
	if _modo_defensivo_actual:
		if not _cambio_direccional_disparado:
			var delta_cam: Vector2 = pos_actual - _pase_pos_inicial
			if delta_cam.length() >= 24.0:
				_cambio_direccional_disparado = true
				var jug_dir: Jugador3D = obtener_jugador_activo()
				if jug_dir and is_instance_valid(jug_dir):
					jug_dir.accion_pase_presionada(1.0, Jugador3D.TipoPase.RASO, delta_cam.normalized())
				if label_gesto_activo:
					label_gesto_activo.text = "◀▶ CAMBIO DIRECCIONAL"
					label_gesto_activo.visible = true
		return
	if _accion_cargando != "PASE":
		return
	
	var delta_x: float = pos_actual.x - _pase_pos_inicial.x
	var delta_y: float = pos_actual.y - _pase_pos_inicial.y
	if absf(delta_x) >= umbral_swipe_px and absf(delta_x) >= absf(delta_y):
		_gesto_pase_detectado = Jugador3D.TipoPase.IMPRESIONANTE
	elif delta_y <= -umbral_swipe_px:
		_gesto_pase_detectado = Jugador3D.TipoPase.ELEVADO
	else:
		_gesto_pase_detectado = Jugador3D.TipoPase.RASO
	
	_resaltar_indicadores_swipe_pase(_gesto_pase_detectado)


func _activar_pase_y_corre(pasador: Jugador3D, dir_2d: Vector2, es_quiebre: bool) -> void:
	if pasador == null or not is_instance_valid(pasador) or pasador.posicion_tactica == "PORTERO":
		return
	var dir_3d: Vector3 = Vector3(dir_2d.x, 0.0, dir_2d.y)
	pasador.iniciar_pasa_y_corre(dir_3d, es_quiebre)
	pasador._emitir_anuncio_hud("¡PASE Y CARRERA (QUIEBRE)!" if es_quiebre else "¡PASE Y CORRE (PARED)!")
	_pasador_ventana_pared = null
	_tiempo_fin_ventana_pared_s = -10.0


func _finalizar_toque_pase() -> void:
	_pase_touch_id = -1
	_animar_boton_presionado(btn_pase, false)
	_resaltar_indicadores_swipe_pase(Jugador3D.TipoPase.RASO)
	if label_gesto_activo:
		label_gesto_activo.visible = false
	if _pase_ignorando_hasta_soltar:
		_pase_ignorando_hasta_soltar = false
		return
	
	if _modo_defensivo_actual:
		if not _cambio_direccional_disparado:
			var jug_c: Jugador3D = obtener_jugador_activo()
			if jug_c and is_instance_valid(jug_c):
				jug_c.accion_pase_presionada(1.0, Jugador3D.TipoPase.RASO)
		_cambio_direccional_disparado = false
		return
	
	if _accion_cargando == "PASE":
		var pot: float = _potencia_acumulada
		var tipo_pase_final: int = _gesto_pase_detectado
		_accion_cargando = ""
		_potencia_acumulada = 0.0
		_gesto_pase_detectado = Jugador3D.TipoPase.RASO
		
		if _modo_corner_activo and tipo_pase_final == Jugador3D.TipoPase.ELEVADO:
			_ejecutar_lob_volta_corner(_pos_diana_volta_corner)
			pase_solicitado.emit(pot, tipo_pase_final)
			return
		var jugador: Jugador3D = obtener_jugador_activo()
		var tenia_posesion_al_soltar: bool = (jugador != null and is_instance_valid(jugador) and (jugador.tiene_posesion or jugador._en_posicion_saque))
		var dir_pase_2d: Vector2 = _direccion_joystick_actual.normalized() if _direccion_joystick_actual.length_squared() > 0.04 else Vector2(1.0, 0.0)
		if jugador and is_instance_valid(jugador):
			jugador.accion_pase_presionada(pot, tipo_pase_final)
		pase_solicitado.emit(pot, tipo_pase_final)
		if tenia_posesion_al_soltar and jugador != null and is_instance_valid(jugador) and not jugador.tiene_posesion and jugador.posicion_tactica != "PORTERO":
			var ahora_s_pase: float = float(Time.get_ticks_msec()) * 0.001
			if _joy_lb_down:
				_activar_pase_y_corre(jugador, dir_pase_2d, absf(dir_pase_2d.y) > 0.35)
			elif (ahora_s_pase - _joy_flick_reciente_s) <= 0.28:
				var es_quiebre_pre: bool = (_joy_flick_reciente_s - _joy_prev_flick_s) <= 0.35 and _joy_flick_reciente_dir.dot(_joy_prev_flick_dir) < 0.78
				_activar_pase_y_corre(jugador, _joy_flick_reciente_dir if es_quiebre_pre else dir_pase_2d, es_quiebre_pre)
			else:
				_pasador_ventana_pared = jugador
				_dir_pase_ventana_pared = dir_pase_2d
				_tiempo_fin_ventana_pared_s = ahora_s_pase + 0.32


func _iniciar_toque_hueco(touch_idx: int, pos_inicial: Vector2) -> void:
	_hueco_touch_id = touch_idx
	_hueco_pos_inicial = pos_inicial
	_gesto_hueco_detectado = Jugador3D.TipoHueco.FILTRADO_RASO
	_hueco_tiempo_inicio_s = float(Time.get_ticks_msec()) * 0.001
	_animar_boton_presionado(btn_hueco, true)
	if _modo_defensivo_actual:
		var jug_apr: Jugador3D = obtener_jugador_activo()
		if jug_apr and is_instance_valid(jug_apr):
			jug_apr.establecer_apretar_defensivo(true)
		if label_gesto_activo:
			label_gesto_activo.text = "APRETAR / INTERCEPTAR"
			label_gesto_activo.visible = true
		return
	_accion_cargando = "HUECO"
	_potencia_acumulada = 0.12
	_resaltar_indicadores_swipe_hueco(_gesto_hueco_detectado)


func _actualizar_swipe_hueco(pos_actual: Vector2) -> void:
	if _modo_defensivo_actual or _accion_cargando != "HUECO":
		return
	var delta_x: float = pos_actual.x - _hueco_pos_inicial.x
	var delta_y: float = pos_actual.y - _hueco_pos_inicial.y
	if absf(delta_x) >= umbral_swipe_px and absf(delta_x) >= absf(delta_y):
		_gesto_hueco_detectado = Jugador3D.TipoHueco.IMPRESIONANTE
	elif delta_y <= -umbral_swipe_px:
		_gesto_hueco_detectado = Jugador3D.TipoHueco.FILTRADO_ELEVADO
	else:
		_gesto_hueco_detectado = Jugador3D.TipoHueco.FILTRADO_RASO
	_resaltar_indicadores_swipe_hueco(_gesto_hueco_detectado)


func _finalizar_toque_hueco() -> void:
	_hueco_touch_id = -1
	_animar_boton_presionado(btn_hueco, false)
	_resaltar_indicadores_swipe_hueco(Jugador3D.TipoHueco.FILTRADO_RASO)
	if label_gesto_activo:
		label_gesto_activo.visible = false
	if _modo_defensivo_actual:
		var jug_def: Jugador3D = obtener_jugador_activo()
		if jug_def and is_instance_valid(jug_def):
			jug_def.establecer_apretar_defensivo(false)
			var dur_tap: float = (float(Time.get_ticks_msec()) * 0.001) - _hueco_tiempo_inicio_s
			if dur_tap < 0.18:
				jug_def.ordenar_presion_equipo()
		return
	if _accion_cargando == "HUECO":
		var pot: float = _potencia_acumulada
		var tipo_hueco_final: int = _gesto_hueco_detectado
		_accion_cargando = ""
		_potencia_acumulada = 0.0
		_gesto_hueco_detectado = Jugador3D.TipoHueco.FILTRADO_RASO
		if _modo_corner_activo and tipo_hueco_final == Jugador3D.TipoHueco.FILTRADO_ELEVADO:
			_ejecutar_lob_volta_corner(_pos_diana_volta_corner)
			hueco_solicitado.emit(pot)
			return
		var jugador: Jugador3D = obtener_jugador_activo()
		var tenia_posesion_al_soltar: bool = (jugador != null and is_instance_valid(jugador) and (jugador.tiene_posesion or jugador._en_posicion_saque))
		var dir_hueco_2d: Vector2 = _direccion_joystick_actual.normalized() if _direccion_joystick_actual.length_squared() > 0.04 else Vector2(1.0, 0.0)
		if jugador and is_instance_valid(jugador):
			jugador.accion_hueco_presionada(pot, tipo_hueco_final)
		hueco_solicitado.emit(pot)
		if tenia_posesion_al_soltar and jugador != null and is_instance_valid(jugador) and not jugador.tiene_posesion and jugador.posicion_tactica != "PORTERO":
			var ahora_s_hueco: float = float(Time.get_ticks_msec()) * 0.001
			if (ahora_s_hueco - _joy_flick_reciente_s) <= 0.28:
				var es_quiebre_pre_h: bool = (_joy_flick_reciente_s - _joy_prev_flick_s) <= 0.35 and _joy_flick_reciente_dir.dot(_joy_prev_flick_dir) < 0.78
				_activar_pase_y_corre(jugador, _joy_flick_reciente_dir if es_quiebre_pre_h else dir_hueco_2d, es_quiebre_pre_h)
			else:
				_pasador_ventana_pared = jugador
				_dir_pase_ventana_pared = dir_hueco_2d
				_tiempo_fin_ventana_pared_s = ahora_s_hueco + 0.32


func _ejecutar_lob_volta_corner(pos_diana: Vector3) -> void:
	var balon: Balon3D = obtener_balon()
	if balon == null or not is_instance_valid(balon):
		return
	var sacador: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
	var pos_b: Vector3 = balon.global_position
	var d_horiz: float = Vector2(pos_diana.x - pos_b.x, pos_diana.z - pos_b.z).length()
	var t_vuelo: float = clampf(d_horiz / 15.5, 0.52, 1.05)
	var vx: float = (pos_diana.x - pos_b.x) / t_vuelo
	var vz: float = (pos_diana.z - pos_b.z) / t_vuelo
	var vy: float = (0.143 - pos_b.y) / t_vuelo + 0.5 * 9.8 * t_vuelo
	var masa_b: float = balon.mass if balon.mass > 0.05 else 0.43
	var impulso: Vector3 = Vector3(vx, vy, vz) * masa_b
	var dir_flat: Vector3 = Vector3(vx, 0.0, vz).normalized()
	if sacador != null and is_instance_valid(sacador):
		sacador._en_posicion_saque = false
		sacador.fijar_en_saque(false)
		sacador.soltar_posesion()
		sacador._t_anim_patada = 0.28
		sacador.velocity = Vector3.ZERO
		if dir_flat.length_squared() > 0.01:
			sacador.rotation.y = atan2(-dir_flat.x, -dir_flat.z)
	balon.sacador_autorizado = null
	balon.liberar(impulso, 0, false)
	activar_marcador_caida_corner(pos_diana, t_vuelo + 0.30)
	_aplicar_modo_hud(ModoHUD.ATAQUE)
	if get_tree() != null:
		var rematador: Jugador3D = null
		var min_dist: float = INF
		for n: Node in get_tree().get_nodes_in_group("equipo_local"):
			var comp: Jugador3D = n as Jugador3D
			if comp == null or not is_instance_valid(comp) or comp == sacador or comp.posicion_tactica == "PORTERO" or comp.esta_expulsado:
				continue
			var d_c: float = comp.global_position.distance_to(pos_diana)
			if d_c < min_dist:
				min_dist = d_c
				rematador = comp
		if rematador != null:
			rematador.correr_al_espacio(pos_diana, t_vuelo + 0.55)
			rematador._asignar_control_a_este_jugador()


func _iniciar_toque_sprint(touch_idx: int, pos_inicial: Vector2) -> void:
	_sprint_touch_id = touch_idx
	_sprint_pos_inicial = pos_inicial
	_sprint_gesto_disparado = false
	_animar_boton_presionado(btn_sprint, true)
	var ahora_s: float = float(Time.get_ticks_msec()) * 0.001
	var jugador: Jugador3D = obtener_jugador_activo()
	if not _modo_defensivo_actual and (ahora_s - _ultimo_tap_sprint_s) <= 0.32:
		if jugador and is_instance_valid(jugador):
			var dir_joy_3d: Vector3 = Vector3(_direccion_joystick_actual.x, 0.0, _direccion_joystick_actual.y)
			if jugador.tiene_posesion:
				if jugador.hay_rival_cercano_regate(2.65) != null:
					jugador.ejecutar_regate_quiebre(dir_joy_3d)
				else:
					jugador.ejecutar_toque_certero(dir_joy_3d)
			elif jugador.esta_recibiendo_pase_propio():
				jugador.activar_amago_dejar_correr()
	_ultimo_tap_sprint_s = ahora_s
	if jugador and is_instance_valid(jugador):
		jugador.establecer_sprint_y_presion(true, _modo_defensivo_actual)


func _actualizar_swipe_sprint(pos_actual: Vector2) -> void:
	if _sprint_gesto_disparado or not _modo_defensivo_actual:
		return
	var delta_y: float = pos_actual.y - _sprint_pos_inicial.y
	var jug_s: Jugador3D = obtener_jugador_activo()
	if delta_y <= -umbral_swipe_px:
		_sprint_gesto_disparado = true
		if jug_s and is_instance_valid(jug_s):
			jug_s.ordenar_presion_equipo()
		if label_gesto_activo:
			label_gesto_activo.text = "▲ PRESIÓN 2° DEFENSOR"
			label_gesto_activo.visible = true
	elif delta_y >= umbral_swipe_px:
		_sprint_gesto_disparado = true
		if jug_s and is_instance_valid(jug_s):
			jug_s.cancelar_presion_equipo()
		if label_gesto_activo:
			label_gesto_activo.text = "▼ CANCELAR PRESIÓN"
			label_gesto_activo.visible = true


func _finalizar_toque_sprint() -> void:
	_sprint_touch_id = -1
	_sprint_gesto_disparado = false
	_animar_boton_presionado(btn_sprint, false)
	if label_gesto_activo:
		label_gesto_activo.visible = false
	var jugador: Jugador3D = obtener_jugador_activo()
	if jugador and is_instance_valid(jugador):
		jugador.establecer_sprint_y_presion(false, false)


func _resaltar_indicadores_swipe_tiro(tipo_tiro: int) -> void:
	if label_flecha_tiro_up:
		label_flecha_tiro_up.modulate = Color(1.0, 0.95, 0.25, 1.0) if tipo_tiro == Jugador3D.TipoTiro.VASELINA else Color(1.0, 1.0, 1.0, 0.65)
	if label_flecha_tiro_down:
		label_flecha_tiro_down.modulate = Color(0.45, 0.95, 1.0, 1.0) if tipo_tiro == Jugador3D.TipoTiro.COLOCADO else Color(1.0, 1.0, 1.0, 0.65)
	
	if label_gesto_activo:
		if tipo_tiro == Jugador3D.TipoTiro.VASELINA:
			label_gesto_activo.text = "▲ VASELINA / PICADITA"
			label_gesto_activo.visible = true
		elif tipo_tiro == Jugador3D.TipoTiro.COLOCADO:
			label_gesto_activo.text = "▼ TIRO COLOCADO (CURVA)"
			label_gesto_activo.visible = true
		elif tipo_tiro == Jugador3D.TipoTiro.IMPRESIONANTE:
			label_gesto_activo.text = "◀▶ DISPARO IMPRESIONANTE"
			label_gesto_activo.visible = true
		else:
			label_gesto_activo.visible = false


func _resaltar_indicadores_swipe_pase(tipo_pase: int) -> void:
	if label_flecha_pase_up:
		label_flecha_pase_up.modulate = Color(1.0, 0.95, 0.25, 1.0) if tipo_pase == Jugador3D.TipoPase.ELEVADO else Color(1.0, 1.0, 1.0, 0.65)
	
	if label_gesto_activo:
		if tipo_pase == Jugador3D.TipoPase.ELEVADO:
			label_gesto_activo.text = "▲ PASE ELEVADO / SOMBRERITO"
			label_gesto_activo.visible = true
		elif tipo_pase == Jugador3D.TipoPase.IMPRESIONANTE:
			label_gesto_activo.text = "◀▶ PASE IMPRESIONANTE"
			label_gesto_activo.visible = true
		else:
			label_gesto_activo.visible = false


func _resaltar_indicadores_swipe_hueco(tipo_hueco: int) -> void:
	if label_gesto_activo:
		if tipo_hueco == Jugador3D.TipoHueco.FILTRADO_ELEVADO:
			label_gesto_activo.text = "▲ HUECO ELEVADO"
			label_gesto_activo.visible = true
		elif tipo_hueco == Jugador3D.TipoHueco.IMPRESIONANTE:
			label_gesto_activo.text = "◀▶ HUECO IMPRESIONANTE"
			label_gesto_activo.visible = true
		else:
			label_gesto_activo.visible = false


# ==============================================================================
# 3. BOTONES HUECO, SPRINT Y CARGA DE POTENCIA / TECLADO
# ==============================================================================

func _conectar_botones_respaldo() -> void:
	# btn_pase, btn_hueco, btn_tiro y btn_sprint se procesan unificados en _input() (táctil y mouse)
	pass


func _on_hueco_down() -> void:
	_iniciar_toque_hueco(-40, Vector2.ZERO)


func _on_hueco_up() -> void:
	_finalizar_toque_hueco()


func _on_sprint_down() -> void:
	_iniciar_toque_sprint(-41, Vector2.ZERO)


func _on_sprint_up() -> void:
	_finalizar_toque_sprint()


func _procesar_carga_potencia(delta: float) -> void:
	if _accion_cargando != "":
		_potencia_acumulada = clampf(_potencia_acumulada + delta * velocidad_carga_potencia, 0.0, 1.0)
		if barra_potencia:
			var cam_activa: CamaraTransmision = _obtener_camara_transmision()
			if cam_activa != null and is_instance_valid(cam_activa):
				barra_potencia.visible = false
			else:
				barra_potencia.visible = true
				barra_potencia.value = _potencia_acumulada
	else:
		if barra_potencia and barra_potencia.visible:
			barra_potencia.visible = false
			barra_potencia.value = 0.0


func _procesar_input_teclado() -> void:
	if _modo_tiro_libre_activo:
		return
	
	var espacio_presionado: bool = Input.is_key_pressed(KEY_SPACE)
	var x_presionado: bool = Input.is_key_pressed(KEY_X)
	var c_presionado: bool = Input.is_key_pressed(KEY_C)
	
	if espacio_presionado and not _tecla_espacio_mantenida:
		_tecla_espacio_mantenida = true
		_iniciar_toque_tiro(-20, Vector2.ZERO)
	elif not espacio_presionado and _tecla_espacio_mantenida:
		_tecla_espacio_mantenida = false
		_finalizar_toque_tiro()
	
	if x_presionado and not _tecla_x_mantenida:
		_tecla_x_mantenida = true
		_iniciar_toque_pase(-21, Vector2.ZERO)
	elif not x_presionado and _tecla_x_mantenida:
		_tecla_x_mantenida = false
		_finalizar_toque_pase()
	
	if c_presionado and not _tecla_c_mantenida:
		_tecla_c_mantenida = true
		_on_hueco_down()
	elif not c_presionado and _tecla_c_mantenida:
		_tecla_c_mantenida = false
		_on_hueco_up()


func _procesar_evento_boton_gamepad(jb: InputEventJoypadButton) -> void:
	print("[Futsal3D Gamepad] Dispositivo %d ('%s') | Botón %d | %s" % [
		jb.device,
		Input.get_joy_name(jb.device),
		jb.button_index,
		"PRESIONADO" if jb.pressed else "SOLTADO"
	])
	
	# Si está en cinemática arbitral de falta y se presiona un botón de acción o Start, omitir cinemática
	if _gestor_partido and _gestor_partido._en_cinematica_falta:
		if jb.pressed and (jb.button_index == JOY_BUTTON_A or jb.button_index == JOY_BUTTON_B or jb.button_index == JOY_BUTTON_X or jb.button_index == JOY_BUTTON_Y or jb.button_index == JOY_BUTTON_START):
			var hud: HUDPartido = get_tree().get_first_node_in_group("hud_partido") as HUDPartido
			if hud and hud.has_method("_on_boton_omitir_pressed"):
				hud._on_boton_omitir_pressed()
		return

	# Determinar acción según el mapeo (Nintendo Switch vs Estándar / Xbox)
	var es_pase: bool = false
	var es_tiro: bool = false
	var es_hueco: bool = false
	var es_corto_elevado: bool = false
	
	if modo_mando_nintendo:
		# Mando Nintendo Switch (Letras impresas en el mando):
		# Botón A (físico DERECHA = JOY_BUTTON_B / Index 1): PASE
		# Botón B (físico ABAJO = JOY_BUTTON_A / Index 0): TIRO
		# Botón X (físico ARRIBA = JOY_BUTTON_Y / Index 3): PASE CORTO / BOMBEADO
		# Botón Y (físico IZQUIERDA = JOY_BUTTON_X / Index 2): HUECO
		if jb.button_index == JOY_BUTTON_B: es_pase = true
		elif jb.button_index == JOY_BUTTON_A: es_tiro = true
		elif jb.button_index == JOY_BUTTON_Y: es_corto_elevado = true
		elif jb.button_index == JOY_BUTTON_X: es_hueco = true
	else:
		# Mando Estándar / Xbox (Posición física):
		# Botón A (ABAJO = JOY_BUTTON_A / Index 0): PASE
		# Botón B (DERECHA = JOY_BUTTON_B / Index 1): TIRO
		# Botón Y (ARRIBA = JOY_BUTTON_Y / Index 3): HUECO
		# Botón X (IZQUIERDA = JOY_BUTTON_X / Index 2): PASE CORTO / ELEVADO
		if jb.button_index == JOY_BUTTON_A: es_pase = true
		elif jb.button_index == JOY_BUTTON_B: es_tiro = true
		elif jb.button_index == JOY_BUTTON_Y: es_hueco = true
		elif jb.button_index == JOY_BUTTON_X: es_corto_elevado = true

	# LB / L1 (Left Shoulder)
	if jb.button_index == JOY_BUTTON_LEFT_SHOULDER:
		_joy_lb_down = jb.pressed
		if jb.pressed and _modo_defensivo_actual:
			var jug_lb: Jugador3D = obtener_jugador_activo()
			if jug_lb and is_instance_valid(jug_lb):
				jug_lb.cambiar_a_mas_cercano_al_balon()
		return

	# RB / R1 (Right Shoulder) - Sprint
	if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
		if jb.pressed and not _joy_sprint_down:
			_joy_sprint_down = true
			_animar_boton_presionado(btn_sprint, true)
			_on_sprint_down()
		elif not jb.pressed and _joy_sprint_down:
			_joy_sprint_down = false
			_animar_boton_presionado(btn_sprint, false)
			_on_sprint_up()
		return

	# 1. ACCIÓN: PASE
	if es_pase:
		if jb.pressed:
			_joy_btn_a_down = true
			_animar_boton_presionado(btn_pase, true)
			if _modo_tiro_libre_activo:
				_on_btn_pase_corto_pressed()
			elif not _modo_defensivo_actual and _intentar_finta_tiro_desde_pase():
				_joy_pase_ignorar_release = true
			else:
				_joy_pase_ignorar_release = false
				var lt_pase: bool = Input.get_joy_axis(jb.device, JOY_AXIS_TRIGGER_LEFT) > 0.25
				var rb_o_rt_pase: bool = _joy_sprint_down or Input.is_joy_button_pressed(jb.device, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(jb.device, JOY_AXIS_TRIGGER_RIGHT) > 0.25
				if rb_o_rt_pase and lt_pase:
					_gesto_pase_detectado = Jugador3D.TipoPase.IMPRESIONANTE
				elif _joy_lb_down:
					_gesto_pase_detectado = Jugador3D.TipoPase.ELEVADO
				else:
					_gesto_pase_detectado = Jugador3D.TipoPase.RASO
				_iniciar_toque_pase(-30, Vector2.ZERO)
				_resaltar_indicadores_swipe_pase(_gesto_pase_detectado)
		else:
			_joy_btn_a_down = false
			_animar_boton_presionado(btn_pase, false)
			if _joy_pase_ignorar_release:
				_joy_pase_ignorar_release = false
			elif not _modo_tiro_libre_activo:
				_finalizar_toque_pase()
		return

	# 2. ACCIÓN: TIRO
	if es_tiro:
		if jb.pressed:
			_joy_btn_b_down = true
			_animar_boton_presionado(btn_tiro, true)
			if _modo_tiro_libre_activo:
				_iniciar_tiro_libre_gamepad()
			elif _modo_defensivo_actual:
				var jug_def_b: Jugador3D = obtener_jugador_activo()
				if jug_def_b and is_instance_valid(jug_def_b):
					jug_def_b.accion_principal_presionada(1.0, Jugador3D.TipoTiro.NORMAL, _joy_lb_down)
			else:
				var ry_mod: float = Input.get_joy_axis(jb.device, JOY_AXIS_RIGHT_Y)
				var lt_mod: bool = Input.get_joy_axis(jb.device, JOY_AXIS_TRIGGER_LEFT) > 0.25
				var rb_o_rt_tiro: bool = _joy_sprint_down or Input.is_joy_button_pressed(jb.device, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(jb.device, JOY_AXIS_TRIGGER_RIGHT) > 0.25
				if rb_o_rt_tiro and lt_mod:
					_gesto_tiro_detectado = Jugador3D.TipoTiro.IMPRESIONANTE
				elif _joy_lb_down or ry_mod < -0.45:
					_gesto_tiro_detectado = Jugador3D.TipoTiro.VASELINA
				elif lt_mod or ry_mod > 0.45:
					_gesto_tiro_detectado = Jugador3D.TipoTiro.COLOCADO
				else:
					_gesto_tiro_detectado = Jugador3D.TipoTiro.NORMAL
				
				_iniciar_toque_tiro(-31, Vector2.ZERO)
				_resaltar_indicadores_swipe_tiro(_gesto_tiro_detectado)
		else:
			_joy_btn_b_down = false
			_animar_boton_presionado(btn_tiro, false)
			if _modo_tiro_libre_activo:
				_ejecutar_tiro_libre_gamepad()
			elif not _modo_defensivo_actual:
				_finalizar_toque_tiro()
		return

	# 3. ACCIÓN: HUECO
	if es_hueco:
		if jb.pressed:
			_joy_btn_y_down = true
			_animar_boton_presionado(btn_hueco, true)
			var lt_h: bool = Input.get_joy_axis(jb.device, JOY_AXIS_TRIGGER_LEFT) > 0.25
			var rb_o_rt_h: bool = _joy_sprint_down or Input.is_joy_button_pressed(jb.device, JOY_BUTTON_RIGHT_SHOULDER) or Input.get_joy_axis(jb.device, JOY_AXIS_TRIGGER_RIGHT) > 0.25
			_on_hueco_down()
			if not _modo_defensivo_actual:
				if rb_o_rt_h and lt_h:
					_gesto_hueco_detectado = Jugador3D.TipoHueco.IMPRESIONANTE
				elif _joy_lb_down:
					_gesto_hueco_detectado = Jugador3D.TipoHueco.FILTRADO_ELEVADO
				else:
					_gesto_hueco_detectado = Jugador3D.TipoHueco.FILTRADO_RASO
				_resaltar_indicadores_swipe_hueco(_gesto_hueco_detectado)
		else:
			_joy_btn_y_down = false
			_animar_boton_presionado(btn_hueco, false)
			_on_hueco_up()
		return

	# 4. ACCIÓN: CORTO / ELEVADO
	if es_corto_elevado:
		if jb.pressed:
			_joy_btn_x_down = true
			var jugador_x: Jugador3D = obtener_jugador_activo()
			var en_saque_centro: bool = (_gestor_partido != null and _gestor_partido.es_saque_centro_activo())
			var en_pos_saque: bool = (jugador_x != null and is_instance_valid(jugador_x) and (jugador_x._en_posicion_saque or en_saque_centro))
			
			if _modo_tiro_libre_activo or en_pos_saque or _modo_actual == ModoHUD.SAQUE_PIE:
				_animar_boton_presionado(btn_pase_corto, true)
				_animar_boton_presionado(btn_tiro, true)
				_on_btn_pase_corto_pressed()
			elif _modo_defensivo_actual:
				_animar_boton_presionado(btn_tiro, true)
				if jugador_x and is_instance_valid(jugador_x):
					jugador_x.accion_principal_presionada(1.0, Jugador3D.TipoTiro.NORMAL)
			else:
				_animar_boton_presionado(btn_pase, true)
				_gesto_pase_detectado = Jugador3D.TipoPase.ELEVADO
				_iniciar_toque_pase(-32, Vector2.ZERO)
		else:
			_joy_btn_x_down = false
			_animar_boton_presionado(btn_pase_corto, false)
			_animar_boton_presionado(btn_tiro, false)
			_animar_boton_presionado(btn_pase, false)
			if _accion_cargando == "PASE" and _pase_touch_id == -32:
				_finalizar_toque_pase()
		return


func _procesar_input_gamepad(delta: float) -> void:
	if _gestor_partido and _gestor_partido._en_cinematica_falta:
		return
	
	var dispositivos: Array[int] = Input.get_connected_joypads()
	if dispositivos.is_empty():
		dispositivos = [0]
	
	# 1. LECTURA DEL STICK ANALÓGICO IZQUIERDO Y D-PAD (DIRECCIÓN / MOVIMIENTO 360°)
	var stick_input: Vector2 = Vector2.ZERO
	for dev: int in dispositivos:
		var sx: float = Input.get_joy_axis(dev, JOY_AXIS_LEFT_X)
		var sy: float = Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
		var s_vec: Vector2 = Vector2(sx, sy)
		if s_vec.length() > 0.15:
			stick_input = s_vec
			break
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_LEFT): stick_input.x -= 1.0
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_RIGHT): stick_input.x += 1.0
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_UP): stick_input.y -= 1.0
		if Input.is_joy_button_pressed(dev, JOY_BUTTON_DPAD_DOWN): stick_input.y += 1.0
		if stick_input.length_squared() > 0.01:
			break
	
	if stick_input.length() > 1.0:
		stick_input = stick_input.normalized()
	
	# 2. PROCESAMIENTO DIRECCIONAL (TIRO LIBRE VS JUEGO ABIERTO)
	if _modo_tiro_libre_activo:
		if _joy_tl_tiro_cargando:
			# Si está cargando tiro libre, el stick izquierdo añade comba / curvatura lateral
			_potencia_swipe_actual = clampf(_potencia_swipe_actual + delta * velocidad_carga_potencia, 0.20, 1.0)
			if barra_potencia:
				barra_potencia.value = _potencia_swipe_actual
			if absf(stick_input.x) > 0.20:
				_comba_swipe_actual = clampf(stick_input.x, -1.0, 1.0)
		else:
			# En tiro libre, el stick izquierdo o derecho realiza paneo horizontal y ajuste vertical de altura
			var pan_x: float = 0.0
			var pan_y: float = 0.0
			for dev: int in dispositivos:
				var rx: float = Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X)
				var ry: float = Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
				if absf(rx) > 0.15:
					pan_x = rx
				if absf(ry) > 0.15:
					pan_y = ry
				if absf(rx) > 0.15 or absf(ry) > 0.15:
					break
			if absf(pan_x) < 0.15 and absf(stick_input.x) > 0.15:
				pan_x = stick_input.x
			if absf(pan_y) < 0.15 and absf(stick_input.y) > 0.15:
				pan_y = stick_input.y
			if absf(pan_x) > 0.15:
				_ajustar_paneo_camara_por_angulo(-pan_x * delta * 1.6)
			if absf(pan_y) > 0.15:
				var camara_gp: CamaraTransmision = _obtener_camara_transmision()
				if camara_gp != null:
					camara_gp.ajustar_altura_tiro_libre(-pan_y * delta * 1.35)
			if absf(pan_x) > 0.15 or absf(pan_y) > 0.15:
				queue_redraw()
	else:
		if stick_input.length() > 0.15:
			if not _tocando_joystick:
				_gamepad_stick_activo = true
				_actualizar_pomo(_centro_joystick + stick_input * _radio_maximo_joystick)
		else:
			if _gamepad_stick_activo and not _tocando_joystick:
				_gamepad_stick_activo = false
				_soltar_joystick()
	
	# 3. SPRINT ANALÓGICO POR GATILLO RT Y APRETAR / MATCH-UP POR GATILLO LT
	var rt_activo: bool = false
	var lt_activo: bool = false
	for dev: int in dispositivos:
		if Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT) > 0.25:
			rt_activo = true
		if Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT) > 0.25:
			lt_activo = true
	
	if rt_activo and not _joy_sprint_down:
		_joy_sprint_down = true
		_animar_boton_presionado(btn_sprint, true)
		_on_sprint_down()
	elif not rt_activo and _joy_sprint_down and not Input.is_joy_button_pressed(dispositivos[0], JOY_BUTTON_RIGHT_SHOULDER):
		_joy_sprint_down = false
		_animar_boton_presionado(btn_sprint, false)
		_on_sprint_up()
	
	if lt_activo != _joy_lt_down:
		_joy_lt_down = lt_activo
		if _modo_defensivo_actual:
			var jug_lt: Jugador3D = obtener_jugador_activo()
			if jug_lt and is_instance_valid(jug_lt):
				jug_lt.establecer_apretar_defensivo(lt_activo)
			_animar_boton_presionado(btn_hueco, lt_activo)


# ==============================================================================
# 4. JOYSTICK VIRTUAL Y REFERENCIA AL JUGADOR ACTIVO
# ==============================================================================

func _actualizar_pomo(pos_local: Vector2) -> void:
	_centro_joystick = joystick_base.size * 0.5
	var vector_desplazamiento: Vector2 = pos_local - _centro_joystick
	var distancia: float = vector_desplazamiento.length()
	
	if distancia > _radio_maximo_joystick:
		vector_desplazamiento = vector_desplazamiento.normalized() * _radio_maximo_joystick
	
	joystick_pomo.position = _centro_joystick + vector_desplazamiento - (joystick_pomo.size * 0.5)
	
	var direccion_normalizada: Vector2 = vector_desplazamiento / _radio_maximo_joystick
	var mag_actual: float = direccion_normalizada.length()
	var ahora_s: float = float(Time.get_ticks_msec()) * 0.001
	if mag_actual < 0.42:
		_joy_t_bajo_umbral_s = ahora_s
	else:
		var dir_norm_flick: Vector2 = direccion_normalizada.normalized()
		var hubo_flick_centro: bool = (_joy_ultima_magnitud < 0.42 and mag_actual >= 0.82 and (ahora_s - _joy_t_bajo_umbral_s) <= 0.18)
		var hubo_flick_angular: bool = (mag_actual >= 0.84 and _joy_dir_estable_previa.length_squared() > 0.5 and dir_norm_flick.dot(_joy_dir_estable_previa) < 0.35)
		if hubo_flick_centro:
			_joy_prev_flick_dir = _joy_flick_reciente_dir
			_joy_prev_flick_s = _joy_flick_reciente_s
			_joy_flick_reciente_dir = dir_norm_flick
			_joy_flick_reciente_s = ahora_s
			if ahora_s <= _tiempo_fin_ventana_pared_s and _pasador_ventana_pared != null and is_instance_valid(_pasador_ventana_pared):
				var dot_pase: float = dir_norm_flick.dot(_dir_pase_ventana_pared) if _dir_pase_ventana_pared.length_squared() > 0.01 else 1.0
				_activar_pase_y_corre(_pasador_ventana_pared, dir_norm_flick, dot_pase < 0.78)
		if (hubo_flick_centro or hubo_flick_angular) and not _modo_defensivo_actual:
			var jug_tc: Jugador3D = obtener_jugador_activo()
			if jug_tc != null and is_instance_valid(jug_tc) and jug_tc.tiene_posesion and jug_tc.sprint_activo:
				var dir_quiebre_3d: Vector3 = Vector3(dir_norm_flick.x, 0.0, dir_norm_flick.y)
				if hubo_flick_angular and jug_tc.hay_rival_cercano_regate(2.5) != null:
					jug_tc.ejecutar_regate_quiebre(dir_quiebre_3d)
				elif hubo_flick_centro:
					jug_tc.ejecutar_toque_certero(dir_quiebre_3d)
		if mag_actual >= 0.72:
			_joy_dir_estable_previa = _joy_dir_estable_previa.lerp(dir_norm_flick, 0.25).normalized() if _joy_dir_estable_previa.length_squared() > 0.1 else dir_norm_flick
	_joy_ultima_magnitud = mag_actual
	
	_direccion_joystick_actual = direccion_normalizada
	joystick_movido.emit(direccion_normalizada)
	var jugador: Jugador3D = obtener_jugador_activo()
	if jugador and is_instance_valid(jugador):
		jugador.establecer_direccion_virtual(direccion_normalizada)


func _soltar_joystick() -> void:
	_tocando_joystick = false
	_joystick_touch_id = -1
	_joy_ultima_magnitud = 0.0
	_joy_dir_estable_previa = Vector2.ZERO
	_joy_t_bajo_umbral_s = float(Time.get_ticks_msec()) * 0.001
	_direccion_joystick_actual = Vector2.ZERO
	joystick_movido.emit(Vector2.ZERO)
	_resetear_joystick()
	var jugador: Jugador3D = obtener_jugador_activo()
	if jugador and is_instance_valid(jugador):
		jugador.establecer_direccion_virtual(Vector2.ZERO)


## Retorna el vector de dirección normalizado actual del joystick virtual
func obtener_direccion_joystick() -> Vector2:
	return _direccion_joystick_actual


func _resetear_joystick() -> void:
	if joystick_base == null or joystick_pomo == null:
		return
	_centro_joystick = joystick_base.size * 0.5
	joystick_pomo.position = _centro_joystick - (joystick_pomo.size * 0.5)


func obtener_jugador_activo() -> Jugador3D:
	if not is_inside_tree():
		return null
	if _jugador_referencia != null and is_instance_valid(_jugador_referencia) and _jugador_referencia.es_controlado:
		return _jugador_referencia
	
	var activos: Array[Node] = get_tree().get_nodes_in_group("jugador_activo")
	if not activos.is_empty():
		_jugador_referencia = activos[0] as Jugador3D
		return _jugador_referencia
	
	if has_node(ruta_jugador):
		var j_ruta: Jugador3D = get_node(ruta_jugador) as Jugador3D
		if j_ruta and j_ruta.es_controlado:
			_jugador_referencia = j_ruta
			return _jugador_referencia
	
	var locales: Array[Node] = get_tree().get_nodes_in_group("equipo_local")
	for jug_nodo: Node in locales:
		var j: Jugador3D = jug_nodo as Jugador3D
		if j and j.posicion_tactica != "PORTERO":
			_jugador_referencia = j
			return _jugador_referencia
	
	return null


## Asigna explícitamente el jugador receptor o activo a ser comandado por este HUD táctil
func asignar_jugador_referencia(jugador: Jugador3D) -> void:
	if _jugador_referencia != null and is_instance_valid(_jugador_referencia) and _jugador_referencia != jugador:
		_jugador_referencia.es_controlado = false
	_jugador_referencia = jugador
	if jugador != null and is_instance_valid(jugador):
		jugador.es_controlado = true


## Obtiene el balón activo del partido o la escena de entrenamiento
func obtener_balon() -> Balon3D:
	if _gestor_partido != null:
		return _gestor_partido.obtener_balon()
	var b_nodo: Node = get_tree().get_first_node_in_group("balon")
	if b_nodo is Balon3D:
		return b_nodo as Balon3D
	return null


# ==============================================================================
# 5. PANTALLA DIVIDIDA EN TIRO LIBRE (PANEO IZQ 45% + SWIPE DER 55%) Y CARRERA PREVIA
# ==============================================================================

func _manejar_input_swipe_tiro_libre(event: InputEvent) -> void:
	if _en_secuencia_carrera_tl:
		return

	var view_w: float = get_viewport_rect().size.x
	var limite_x_paneo: float = view_w * 0.45

	# A. Eventos ScreenTouch (Android / Pantallas Táctiles)
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _es_posicion_en_ui_corner(touch.position) or _es_posicion_en_ui_tiro_libre(touch.position):
				return
			if _es_posicion_en_boton_pase_corto(touch.position):
				if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
					return
				_on_btn_pase_corto_pressed()
				return
			if touch.position.x < limite_x_paneo:
				_iniciar_paneo_camara_tl(touch.index, touch.position)
			else:
				if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
					return
				_iniciar_swipe_tiro_libre(touch.index, touch.position)
		else:
			if touch.index == _pan_touch_id:
				_finalizar_paneo_camara_tl(touch.position)
			elif touch.index == _swipe_touch_id:
				_finalizar_swipe_tiro_libre(touch.position)

	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _pan_touch_id:
			_actualizar_paneo_camara_tl(drag.position)
		elif drag.index == _swipe_touch_id:
			_actualizar_swipe_tiro_libre(drag.position)

	# B. Eventos de Mouse (Pruebas en Editor / PC)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _es_posicion_en_ui_corner(mb.position) or _es_posicion_en_ui_tiro_libre(mb.position):
					return
				if _es_posicion_en_boton_pase_corto(mb.position):
					if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
						return
					_on_btn_pase_corto_pressed()
					return
				if mb.position.x < limite_x_paneo:
					_iniciar_paneo_camara_tl(-98, mb.position)
				else:
					if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
						return
					_iniciar_swipe_tiro_libre(-99, mb.position)
			else:
				if _pan_touch_id == -98:
					_finalizar_paneo_camara_tl(mb.position)
				if _swipe_touch_id == -99:
					_finalizar_swipe_tiro_libre(mb.position)

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _pan_touch_id == -98:
			_actualizar_paneo_camara_tl(mm.position)
		elif _swipe_touch_id == -99 and _capturando_swipe_tiro_libre:
			_actualizar_swipe_tiro_libre(mm.position)


func _es_posicion_en_boton_pase_corto(pos_pantalla: Vector2) -> bool:
	if btn_pase_corto and btn_pase_corto.is_visible_in_tree():
		return btn_pase_corto.get_global_rect().has_point(pos_pantalla)
	return false


func _obtener_camara_transmision() -> CamaraTransmision:
	if get_viewport() and get_viewport().get_camera_3d() is CamaraTransmision:
		return get_viewport().get_camera_3d() as CamaraTransmision
	return null


func _iniciar_paneo_camara_tl(touch_id: int, pos: Vector2) -> void:
	_pan_touch_id = touch_id
	_pan_pos_previa = pos
	_pan_pos_inicio = pos
	_pan_tiempo_inicio = Time.get_ticks_msec() / 1000.0


func _ajustar_paneo_camara_por_angulo(delta_angulo: float) -> void:
	var camara: CamaraTransmision = _obtener_camara_transmision()
	if camara != null:
		camara.ajustar_paneo_tiro_libre(delta_angulo)
		var dir_apuntado: Vector3 = camara.obtener_direccion_apuntado_tl()
		var sacador: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
		var balon: Balon3D = obtener_balon()
		if sacador != null and is_instance_valid(sacador) and balon != null and is_instance_valid(balon):
			var vec_der: Vector3 = Vector3(-dir_apuntado.z, 0.0, dir_apuntado.x).normalized()
			var dist_atras: float = 0.86 if _modo_corner_activo else 1.45
			var dist_lat: float = 0.24 if _modo_corner_activo else 0.48
			var pos_lanzador: Vector3 = balon.global_position - dir_apuntado * dist_atras - vec_der * dist_lat
			pos_lanzador.y = 0.0
			if _modo_corner_activo:
				pos_lanzador.x = clampf(pos_lanzador.x, -20.25, 20.25)
				pos_lanzador.z = clampf(pos_lanzador.z, -10.25, 10.25)
			sacador.fijar_en_saque(true, pos_lanzador)
			sacador.rotation.y = atan2(-dir_apuntado.x, -dir_apuntado.z)


func _actualizar_paneo_camara_tl(pos: Vector2) -> void:
	var delta_x: float = pos.x - _pan_pos_previa.x
	var delta_y: float = pos.y - _pan_pos_previa.y
	_pan_pos_previa = pos
	_ajustar_paneo_camara_por_angulo(-delta_x * 0.0022)
	var camara: CamaraTransmision = _obtener_camara_transmision()
	if camara != null:
		var view_h: float = maxf(360.0, get_viewport_rect().size.y)
		camara.ajustar_altura_tiro_libre(-delta_y / (view_h * 0.34))
	if _capturando_swipe_tiro_libre:
		_recalcular_metricas_swipe_en_vivo()
	queue_redraw()


func _iniciar_tiro_libre_gamepad() -> void:
	if _en_secuencia_carrera_tl:
		return
	if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
		return
	_joy_tl_tiro_cargando = true
	_potencia_swipe_actual = 0.20
	_comba_swipe_actual = 0.0
	if barra_potencia:
		barra_potencia.visible = true
		barra_potencia.value = _potencia_swipe_actual


func _ejecutar_tiro_libre_gamepad() -> void:
	if not _joy_tl_tiro_cargando:
		return
	_joy_tl_tiro_cargando = false
	var pot_norm: float = clampf(_potencia_swipe_actual, 0.35, 1.0)
	var rapidez_base: float = lerpf(14.5, 27.5, pot_norm)
	
	var camara: Camera3D = _obtener_camara_transmision()
	if camara == null and get_viewport() != null:
		camara = get_viewport().get_camera_3d()
	var vector_frontal: Vector3 = Vector3(1.0, 0.0, 0.0)
	var vector_lateral: Vector3 = Vector3(0.0, 0.0, 1.0)
	if camara != null and is_instance_valid(camara):
		var frente_cam: Vector3 = -camara.global_transform.basis.z
		frente_cam.y = 0.0
		if frente_cam.length_squared() > 0.001:
			vector_frontal = frente_cam.normalized()
		var lat_cam: Vector3 = camara.global_transform.basis.x
		lat_cam.y = 0.0
		if lat_cam.length_squared() > 0.001:
			vector_lateral = lat_cam.normalized()
	
	var cam_tl: CamaraTransmision = _obtener_camara_transmision()
	var factor_alt_gp: float = cam_tl.obtener_factor_altura_tl() if cam_tl != null else 0.58
	var comp_vertical_y: float = lerpf(0.05, 0.25, clampf(pot_norm * 0.45 + factor_alt_gp * 0.55, 0.05, 1.0))
	var dir_horiz: Vector3 = (vector_frontal - vector_lateral * (_comba_swipe_actual * 0.20)).normalized()
	var dir_tiro_3d: Vector3 = Vector3(dir_horiz.x, comp_vertical_y, dir_horiz.z).normalized()

	_iniciar_secuencia_carrera_tiro_libre(dir_tiro_3d, rapidez_base, _comba_swipe_actual, false, 0.0, 0.60)
	
	if barra_potencia:
		barra_potencia.visible = false


func _finalizar_paneo_camara_tl(pos: Vector2 = Vector2.ZERO) -> void:
	if _pan_touch_id != -1 and pos != Vector2.ZERO:
		var duracion: float = (Time.get_ticks_msec() / 1000.0) - _pan_tiempo_inicio
		var dist_recorrida: float = pos.distance_to(_pan_pos_inicio)
		if dist_recorrida < 25.0 and duracion < 0.40:
			if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
				_pan_touch_id = -1
				return
			_intentar_pase_tactil_tl(pos)
	_pan_touch_id = -1


func _iniciar_swipe_tiro_libre(touch_id: int, pos: Vector2) -> void:
	_swipe_touch_id = touch_id
	_capturando_swipe_tiro_libre = true
	_swipe_puntos.clear()
	_swipe_puntos.append(pos)
	_swipe_pos_actual_tl = pos
	_dir_salida_swipe_tl = Vector2.ZERO
	_vel_pico_inicial_swipe_tl = 0.0
	_puntos_arco_3d_tl.clear()
	_swipe_tiempo_inicio = Time.get_ticks_msec() / 1000.0
	_potencia_swipe_actual = 0.15
	_comba_swipe_actual = 0.0
	if barra_potencia:
		barra_potencia.visible = false
		barra_potencia.value = _potencia_swipe_actual
	queue_redraw()


func _actualizar_swipe_tiro_libre(pos: Vector2) -> void:
	if not _capturando_swipe_tiro_libre:
		return
	if _swipe_puntos.is_empty():
		_swipe_puntos.append(pos)
		_swipe_pos_actual_tl = pos
	if pos.distance_to(_swipe_pos_actual_tl) >= 1.5:
		_swipe_pos_actual_tl = pos
		if _swipe_puntos.size() < 24 and pos.distance_to(_swipe_puntos[-1]) >= 4.0:
			_swipe_puntos.append(pos)
		_recalcular_metricas_swipe_en_vivo()
		queue_redraw()


func _recalcular_metricas_swipe_en_vivo() -> void:
	if _swipe_puntos.is_empty():
		return
	var p0: Vector2 = _swipe_puntos[0]
	var p1: Vector2 = _swipe_pos_actual_tl
	var delta_vec: Vector2 = p1 - p0
	var cuerda_len: float = delta_vec.length()
	var t_retenido: float = maxf(0.02, (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio)

	if t_retenido <= 0.18 and cuerda_len > 12.0:
		_vel_pico_inicial_swipe_tl = maxf(_vel_pico_inicial_swipe_tl, cuerda_len / t_retenido)

	if cuerda_len < 18.0:
		_dir_salida_swipe_tl = Vector2.ZERO
	elif _dir_salida_swipe_tl == Vector2.ZERO and cuerda_len >= 26.0:
		var dir_cand: Vector2 = delta_vec.normalized()
		if dir_cand.y > -0.20:
			dir_cand = Vector2(dir_cand.x, -0.25).normalized()
		_dir_salida_swipe_tl = dir_cand

	var view_rect: Rect2 = get_viewport_rect()
	var factor_pos: float = clampf(cuerda_len / maxf(180.0, view_rect.size.y * 0.43), 0.12, 1.0)
	var factor_vel_ini: float = clampf((_vel_pico_inicial_swipe_tl - 320.0) / 1850.0, 0.12, 1.0)
	var peso_hold: float = smoothstep(0.16, 0.34, t_retenido)
	_potencia_swipe_actual = clampf(lerpf(factor_pos * 0.65 + factor_vel_ini * 0.35, factor_pos, peso_hold), 0.12, 1.0)
	if barra_potencia:
		barra_potencia.visible = false
		barra_potencia.value = _potencia_swipe_actual

	if cuerda_len >= 26.0 and _dir_salida_swipe_tl.length_squared() > 0.1:
		var perp_der: Vector2 = Vector2(-_dir_salida_swipe_tl.y, _dir_salida_swipe_tl.x).normalized()
		var desvio_perp_px: float = delta_vec.dot(perp_der)
		var escala_curva_px: float = maxf(78.0, cuerda_len * 0.62)
		var ratio_curva: float = desvio_perp_px / escala_curva_px
		_comba_swipe_actual = clampf(ratio_curva * 1.55, -1.0, 1.0) if absf(ratio_curva) > 0.03 else 0.0
	else:
		_comba_swipe_actual = 0.0

	if cuerda_len >= 28.0:
		if _modo_corner_activo:
			var cam_c: CamaraTransmision = _obtener_camara_transmision()
			var balon_c: Balon3D = obtener_balon()
			var sac_c: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
			var pos_bc: Vector3 = balon_c.global_position if (balon_c != null and is_instance_valid(balon_c)) else Vector3(19.55, 0.143, -9.55)
			var dir_c: Vector3 = cam_c.obtener_direccion_apuntado_tl() if cam_c != null else Vector3(-0.7, 0.0, 0.7).normalized()
			var lat_c: Vector3 = cam_c.global_transform.basis.x if cam_c != null else Vector3(-dir_c.z, 0.0, dir_c.x)
			var fact_alt_c: float = cam_c.obtener_factor_altura_tl() if cam_c != null else 0.62
			var eval_c: Dictionary = evaluar_balistica_swipe_corner(
				pos_bc,
				dir_c,
				lat_c,
				view_rect.size,
				delta_vec,
				_potencia_swipe_actual,
				_comba_swipe_actual,
				fact_alt_c,
				balon_c,
				sac_c
			)
			_puntos_arco_3d_tl = eval_c["puntos_3d"] as PackedVector3Array
			_punto_caida_pendiente_corner = eval_c["punto_caida"] as Vector3
			_t_vuelo_pendiente_corner = float(eval_c["t_vuelo"])
		else:
			var eval_vivo: Dictionary = _evaluar_balistica_swipe_tl_partido(delta_vec, _potencia_swipe_actual, _comba_swipe_actual)
			_puntos_arco_3d_tl = eval_vivo["puntos_3d"] as PackedVector3Array
	else:
		_puntos_arco_3d_tl.clear()


func _finalizar_swipe_tiro_libre(pos_final: Vector2 = Vector2.ZERO) -> void:
	if not _capturando_swipe_tiro_libre:
		return
	_capturando_swipe_tiro_libre = false
	_swipe_touch_id = -1

	if _swipe_puntos.is_empty():
		return

	if pos_final != Vector2.ZERO:
		_swipe_pos_actual_tl = pos_final

	var p0: Vector2 = _swipe_puntos[0]
	var p1: Vector2 = _swipe_pos_actual_tl
	var delta_vec: Vector2 = p1 - p0
	var t_retenido_fin: float = (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio

	# Umbral mínimo de trazo (32px): si es menor en toque rápido (< 0.38s), se procesa como Tap para pase; si mantuvo largo, cancela limpiamente
	if delta_vec.length() < 32.0:
		_swipe_puntos.clear()
		_swipe_pos_actual_tl = Vector2.ZERO
		_dir_salida_swipe_tl = Vector2.ZERO
		_vel_pico_inicial_swipe_tl = 0.0
		_puntos_arco_3d_tl.clear()
		if barra_potencia:
			barra_potencia.visible = false
		queue_redraw()
		if t_retenido_fin < 0.38:
			_intentar_pase_tactil_tl(p0)
		return

	_recalcular_metricas_swipe_en_vivo()
	_procesar_calculo_disparo_swipe(p0, p1, delta_vec)


## Detecta si un toque corto (Tap) sobre la pantalla apuntó a un compañero de equipo en vista de tiro libre
func _detectar_companero_tocado_tl(pos_pantalla: Vector2) -> Jugador3D:
	var camara: CamaraTransmision = _obtener_camara_transmision()
	if camara == null or get_viewport() == null:
		return null
	var ray_origin: Vector3 = camara.project_ray_origin(pos_pantalla)
	var ray_dir: Vector3 = camara.project_ray_normal(pos_pantalla)

	var space_state: PhysicsDirectSpaceState3D = get_viewport().get_world_3d().direct_space_state
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * 50.0)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit: Dictionary = space_state.intersect_ray(query)
	if not hit.is_empty():
		var col: Object = hit.get("collider")
		if col is Jugador3D and (col as Jugador3D).equipo == Jugador3D.Equipo.LOCAL:
			return col as Jugador3D

	var companeros: Array[Node] = get_tree().get_nodes_in_group("equipo_local")
	var candidato: Jugador3D = null
	var menor_dist: float = 1.35
	for n: Node in companeros:
		var j: Jugador3D = n as Jugador3D
		if j == null or not is_instance_valid(j):
			continue
		var pos_torso: Vector3 = j.global_position + Vector3(0.0, 0.9, 0.0)
		var proy: float = (pos_torso - ray_origin).dot(ray_dir)
		if proy > 0.5:
			var pt_cercano: Vector3 = ray_origin + ray_dir * proy
			var dist: float = pt_cercano.distance_to(pos_torso)
			if dist < menor_dist:
				menor_dist = dist
				candidato = j
	return candidato


const VEL_PASE_AL_PIE_TL: float = 8.5
const VEL_PASE_AL_HUECO_TL: float = 11.5


## Ejecuta un pase al pie o pase al hueco en profundidad mediante Tap táctil en tiro libre
func _intentar_pase_tactil_tl(pos_pantalla: Vector2) -> bool:
	var nodo_entrenamiento: Node = get_tree().get_first_node_in_group("entrenamiento_tiro_libre")
	if nodo_entrenamiento == null and get_tree().current_scene and get_tree().current_scene.has_method("_procesar_toque_tactil_pase"):
		nodo_entrenamiento = get_tree().current_scene
	if nodo_entrenamiento != null and nodo_entrenamiento.has_method("_procesar_toque_tactil_pase"):
		return bool(nodo_entrenamiento.call("_procesar_toque_tactil_pase", pos_pantalla))

	var sacador: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
	var balon: Balon3D = obtener_balon()
	if balon == null:
		var balones: Array[Node] = get_tree().get_nodes_in_group("balon")
		if not balones.is_empty():
			balon = balones[0] as Balon3D
	if sacador == null or not is_instance_valid(sacador) or balon == null:
		return false

	var camara: Camera3D = _obtener_camara_transmision()
	if camara == null and get_viewport() != null:
		camara = get_viewport().get_camera_3d()
	if camara == null:
		return false

	# 1. Probar colisión directa con compañero de equipo (Pase al Pie)
	var receptor: Jugador3D = _detectar_companero_tocado_tl(pos_pantalla)
	if receptor != null and receptor != sacador:
		return _ejecutar_pase_al_pie_tl(sacador, balon, receptor)

	# 2. Probar proyección sobre el suelo libre Plane(Vector3.UP, 0.0) (Pase al Hueco en Profundidad)
	var ray_origin: Vector3 = camara.project_ray_origin(pos_pantalla)
	var ray_dir: Vector3 = camara.project_ray_normal(pos_pantalla)
	var plano_suelo: Plane = Plane(Vector3.UP, 0.0)
	var hit_suelo = plano_suelo.intersects_ray(ray_origin, ray_dir)
	if hit_suelo != null:
		var punto_suelo: Vector3 = hit_suelo
		if _es_espacio_libre_viable_tl(punto_suelo, balon.global_position):
			var comp_hueco: Jugador3D = _buscar_companero_mejor_perfilado_tl(punto_suelo, sacador)
			if comp_hueco != null:
				return _ejecutar_pase_al_hueco_tl(sacador, balon, comp_hueco, punto_suelo)

	return false


func _es_espacio_libre_viable_tl(punto: Vector3, pos_balon: Vector3) -> bool:
	if punto.x < -18.5 or punto.x > 19.5 or absf(punto.z) > 9.5:
		return false
	if punto.x < pos_balon.x - 1.0:
		return false
	var d: float = pos_balon.distance_to(punto)
	return d >= 2.0 and d <= 25.0


func _buscar_companero_mejor_perfilado_tl(punto: Vector3, sacador: Jugador3D) -> Jugador3D:
	var companeros: Array[Node] = get_tree().get_nodes_in_group("equipo_local")
	var mejor: Jugador3D = null
	var menor_dist: float = 999.0
	for n: Node in companeros:
		var j: Jugador3D = n as Jugador3D
		if j == null or not is_instance_valid(j) or j == sacador or j.es_arquero or j.posicion_tactica == "PORTERO":
			continue
		var d: float = j.global_position.distance_to(punto)
		if d < menor_dist:
			menor_dist = d
			mejor = j
	return mejor


func _ejecutar_pase_al_pie_tl(sacador: Jugador3D, balon: Balon3D, receptor: Jugador3D) -> bool:
	var pos_b: Vector3 = balon.global_position
	var dir_pase: Vector3 = (receptor.global_position - pos_b).normalized()
	dir_pase.y = 0.0
	if dir_pase.length_squared() > 0.01:
		dir_pase = dir_pase.normalized()
		sacador.look_at(sacador.global_position + dir_pase * 5.0, Vector3.UP)
		sacador.rotation.x = 0.0
		sacador.rotation.z = 0.0
	sacador._t_anim_patada = 0.28
	sacador.soltar_posesion()

	receptor.orientar_y_preparar_recepcion(pos_b)

	var impulso: Vector3 = dir_pase * (VEL_PASE_AL_PIE_TL * balon.mass)
	balon.sacador_autorizado = null
	if balon.has_method("liberar_pase_raso"):
		balon.liberar_pase_raso(impulso, 0)
	else:
		balon.linear_damp = 0.3
		balon.angular_damp = 1.3
		balon.liberar(impulso, 0, true)

	_aplicar_modo_hud(ModoHUD.ATAQUE)
	return true


func _ejecutar_pase_al_hueco_tl(sacador: Jugador3D, balon: Balon3D, receptor: Jugador3D, punto_suelo: Vector3) -> bool:
	var pos_b: Vector3 = balon.global_position
	var punto_destino: Vector3 = Vector3(punto_suelo.x, 0.0, punto_suelo.z)
	var dir_pase: Vector3 = (punto_destino - pos_b).normalized()
	dir_pase.y = 0.0
	if dir_pase.length_squared() > 0.01:
		dir_pase = dir_pase.normalized()
		sacador.look_at(sacador.global_position + dir_pase * 5.0, Vector3.UP)
		sacador.rotation.x = 0.0
		sacador.rotation.z = 0.0
	sacador._t_anim_patada = 0.28
	sacador.soltar_posesion()

	receptor.correr_al_espacio(punto_destino, 2.5)

	var impulso: Vector3 = dir_pase * (VEL_PASE_AL_HUECO_TL * balon.mass)
	balon.sacador_autorizado = null
	if balon.has_method("liberar_al_hueco"):
		balon.liberar_al_hueco(impulso, punto_destino, 0, true)
	else:
		balon.linear_damp = 0.3
		balon.liberar(impulso, 0, true)

	_aplicar_modo_hud(ModoHUD.ATAQUE)
	return true


## Calcula la balística 3D completa para tiros libres en partido 5v5 (altura izq + Swipe & Hold der + arco 3D)
func _evaluar_balistica_swipe_tl_partido(delta_vec: Vector2, pot_raw: float, comba_raw: float) -> Dictionary:
	var pot_norm: float = clampf(pot_raw, 0.20, 1.0)
	var sacador: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
	var f_pot: float = sacador.factor_stat(sacador.potencia_tiro) if (sacador and "potencia_tiro" in sacador and sacador.has_method("factor_stat")) else 0.68
	var f_efecto: float = sacador.factor_stat(sacador.efecto) if (sacador and "efecto" in sacador and sacador.has_method("factor_stat")) else 0.65
	var f_bp: float = sacador.factor_stat(sacador.balon_parado) if (sacador and "balon_parado" in sacador and sacador.has_method("factor_stat")) else 0.65
	var comba_ajustada: float = comba_raw * lerpf(0.85, 1.28, f_efecto * 0.6 + f_bp * 0.4)

	var cam_tl: CamaraTransmision = _obtener_camara_transmision()
	var camara: Camera3D = cam_tl if cam_tl != null else (get_viewport().get_camera_3d() if get_viewport() else null)
	var factor_alt_izq: float = cam_tl.obtener_factor_altura_tl() if cam_tl != null else 0.58

	var view_rect: Rect2 = get_viewport_rect()
	var desvio_x_norm: float = clampf(delta_vec.x / maxf(180.0, view_rect.size.x * 0.34), -1.0, 1.0)
	var dist_vertical_px: float = maxf(14.0, -delta_vec.y)
	var altura_swipe_norm: float = clampf(dist_vertical_px / maxf(160.0, view_rect.size.y * 0.42), 0.04, 1.0)
	var altura_norm: float = clampf(
		altura_swipe_norm * lerpf(0.32, 1.22, factor_alt_izq) + (factor_alt_izq - 0.58) * 0.38,
		0.03,
		1.0
	)

	var balon: Balon3D = obtener_balon()
	var pos_b: Vector3 = balon.global_position if (balon != null and is_instance_valid(balon)) else Vector3(10.0, 0.143, 0.0)
	var delta_x: float = maxf(1.5, 20.0 - pos_b.x)

	var vector_frontal: Vector3 = cam_tl.obtener_direccion_apuntado_tl() if cam_tl != null else Vector3(1.0, 0.0, 0.0)
	if cam_tl == null and camara != null and is_instance_valid(camara):
		var frente_cam: Vector3 = -camara.global_transform.basis.z
		frente_cam.y = 0.0
		if frente_cam.length_squared() > 0.001:
			vector_frontal = frente_cam.normalized()

	var vector_lateral: Vector3 = Vector3(-vector_frontal.z, 0.0, vector_frontal.x).normalized()
	if camara != null and is_instance_valid(camara):
		var lat_c: Vector3 = camara.global_transform.basis.x
		lat_c.y = 0.0
		if lat_c.length_squared() > 0.001:
			vector_lateral = lat_c.normalized()

	var z_apuntado_cam: float = pos_b.z
	if vector_frontal.x > 0.15:
		z_apuntado_cam = clampf(pos_b.z + vector_frontal.z * (delta_x / vector_frontal.x), -2.8, 2.8)
	var target_z_final: float = clampf(z_apuntado_cam + desvio_x_norm * 1.45, -2.55, 2.55)
	var target_y: float = clampf(lerpf(0.18, 1.90, altura_norm), 0.16, 1.94)

	var peso_arco_alto: float = smoothstep(0.40, 0.88, altura_norm)
	var rapidez_raso: float = lerpf(18.5, 24.8, pot_norm * 0.65 + f_pot * 0.35)
	var rapidez_folha: float = lerpf(15.4, 19.2, pot_norm * 0.60 + f_pot * 0.40)
	var rapidez_frontal: float = lerpf(rapidez_raso, rapidez_folha, peso_arco_alto)
	var es_cucharita: bool = (altura_norm >= 0.90 and absf(desvio_x_norm) < 0.32 and pot_norm < 0.65 and factor_alt_izq > 0.72)

	var t_vuelo: float = delta_x / rapidez_frontal
	var intensidad_folha: float = clampf(peso_arco_alto * lerpf(0.75, 1.15, pot_norm) + absf(comba_ajustada) * 0.28, 0.0, 1.25)
	var acel_folha_balon: float = balon.aceleracion_folha_seca if (balon != null) else 9.2
	var caida_extra_folha: float = 0.25 * acel_folha_balon * intensidad_folha * t_vuelo * t_vuelo

	var masa_b: float = balon.mass if (balon != null and balon.mass > 0.05) else 0.43
	var spin_b: float = balon.factor_spin if balon != null else 3.85
	var lambda_b: float = balon.lambda_decaimiento_magnus if (balon != null and balon.lambda_decaimiento_magnus > 0.1) else 2.85
	var a0_lat: float = (spin_b / masa_b) * comba_ajustada
	var deflexion_magnus_z: float = a0_lat * ((t_vuelo / lambda_b) - ((1.0 - exp(-lambda_b * t_vuelo)) / (lambda_b * lambda_b)))
	var target_z_salida: float = target_z_final - deflexion_magnus_z * 0.85

	var g_val: float = 9.8
	var vy: float = (target_y - pos_b.y + caida_extra_folha) / t_vuelo + 0.5 * g_val * t_vuelo
	var vz: float = (target_z_salida - pos_b.z) / t_vuelo
	var vel_vector: Vector3 = Vector3(rapidez_frontal, vy, vz)

	var puntos_3d: PackedVector3Array = PackedVector3Array()
	var num_muestras: int = 18
	for i: int in range(num_muestras + 1):
		var u: float = float(i) / float(num_muestras)
		var t_m: float = t_vuelo * u
		var def_m: float = a0_lat * ((t_m / lambda_b) - ((1.0 - exp(-lambda_b * t_m)) / (lambda_b * lambda_b))) * 0.85
		var y_m: float = maxf(0.14, pos_b.y + vy * t_m - 0.5 * g_val * t_m * t_m - caida_extra_folha * (u * u * u))
		var pt_base: Vector3 = Vector3(pos_b.x + rapidez_frontal * t_m, y_m, pos_b.z + vz * t_m)
		puntos_3d.append(pt_base + vector_lateral * def_m)

	return {
		"dir_tiro_3d": vel_vector.normalized(),
		"rapidez_efectiva": vel_vector.length(),
		"comba_ajustada": comba_ajustada,
		"es_cucharita": es_cucharita,
		"intensidad_folha": intensidad_folha,
		"t_vuelo": t_vuelo,
		"puntos_3d": puntos_3d
	}


## Balística 3D compartida de Tiro de Esquina (ambos lados) con cinta curva cian y punto exacto de caída
static func evaluar_balistica_swipe_corner(
	pos_balon: Vector3,
	dir_apuntado_cam: Vector3,
	vec_lat_cam: Vector3,
	viewport_size: Vector2,
	delta_vec: Vector2,
	pot_raw: float,
	comba_raw: float,
	factor_altura_izq: float,
	balon_ref: Balon3D,
	ejecutor_ref: Jugador3D
) -> Dictionary:
	var pot_norm: float = clampf(pot_raw, 0.22, 1.0)
	var f_efecto: float = ejecutor_ref.factor_stat(ejecutor_ref.efecto) if (ejecutor_ref and "efecto" in ejecutor_ref and ejecutor_ref.has_method("factor_stat")) else 0.68
	var f_bp: float = ejecutor_ref.factor_stat(ejecutor_ref.balon_parado) if (ejecutor_ref and "balon_parado" in ejecutor_ref and ejecutor_ref.has_method("factor_stat")) else 0.68
	var comba_ajustada: float = clampf(comba_raw * lerpf(0.88, 1.32, f_efecto * 0.6 + f_bp * 0.4), -1.35, 1.35)

	var desvio_x_norm: float = clampf(delta_vec.x / maxf(180.0, viewport_size.x * 0.34), -1.0, 1.0)
	var dist_vertical_px: float = maxf(14.0, -delta_vec.y)
	var altura_swipe_norm: float = clampf(dist_vertical_px / maxf(150.0, viewport_size.y * 0.40), 0.05, 1.0)
	var factor_alt: float = clampf(factor_altura_izq, 0.0, 1.0)
	var altura_norm: float = clampf(altura_swipe_norm * lerpf(0.35, 1.25, factor_alt) + (factor_alt - 0.62) * 0.42, 0.06, 1.0)

	var u_frente: Vector3 = Vector3(dir_apuntado_cam.x, 0.0, dir_apuntado_cam.z)
	if u_frente.length_squared() < 0.001:
		u_frente = Vector3(-signf(pos_balon.x) if absf(pos_balon.x) > 0.1 else -1.0, 0.0, -signf(pos_balon.z) if absf(pos_balon.z) > 0.1 else 1.0)
	u_frente = u_frente.normalized()

	var u_der: Vector3 = Vector3(-u_frente.z, 0.0, u_frente.x).normalized()
	var u_lat_cam: Vector3 = Vector3(vec_lat_cam.x, 0.0, vec_lat_cam.z)
	u_lat_cam = u_lat_cam.normalized() if u_lat_cam.length_squared() > 0.001 else u_der

	var dist_objetivo: float = lerpf(4.8, 13.8, pot_norm)
	var desvio_lat_m: float = desvio_x_norm * 3.8
	var punto_caida: Vector3 = Vector3(pos_balon.x, 0.0, pos_balon.z) + u_frente * dist_objetivo + u_der * desvio_lat_m
	punto_caida.x = clampf(punto_caida.x, -19.6, 19.85)
	punto_caida.z = clampf(punto_caida.z, -9.4, 9.4)
	punto_caida.y = 0.143

	var altura_pico: float = clampf(lerpf(0.55, 3.85, altura_norm), 0.45, 4.10)
	var g_val: float = 9.8
	var t_subida: float = sqrt(2.0 * maxf(0.25, altura_pico - pos_balon.y) / g_val)
	var t_bajada: float = sqrt(2.0 * maxf(0.25, altura_pico - punto_caida.y) / g_val)
	var t_vuelo: float = clampf((t_subida + t_bajada) * lerpf(0.76, 1.02, altura_norm), 0.46, 1.38)

	var masa_b: float = balon_ref.mass if (balon_ref != null and balon_ref.mass > 0.05) else 0.43
	var spin_b: float = balon_ref.factor_spin if balon_ref != null else 3.85
	var lambda_b: float = balon_ref.lambda_decaimiento_magnus if (balon_ref != null and balon_ref.lambda_decaimiento_magnus > 0.1) else 2.85
	var a0_lat: float = (spin_b / masa_b) * comba_ajustada
	var deflexion_magnus_lat: float = a0_lat * ((t_vuelo / lambda_b) - ((1.0 - exp(-lambda_b * t_vuelo)) / (lambda_b * lambda_b)))
	var punto_salida: Vector3 = punto_caida - u_lat_cam * (deflexion_magnus_lat * 0.85)

	var vx: float = (punto_salida.x - pos_balon.x) / t_vuelo
	var vz: float = (punto_salida.z - pos_balon.z) / t_vuelo
	var vy: float = (punto_caida.y - pos_balon.y) / t_vuelo + 0.5 * g_val * t_vuelo
	var vel_vector: Vector3 = Vector3(vx, vy, vz)

	var puntos_3d: PackedVector3Array = PackedVector3Array()
	var num_muestras: int = 18
	for i: int in range(num_muestras + 1):
		var u: float = float(i) / float(num_muestras)
		var t_m: float = t_vuelo * u
		var def_m: float = a0_lat * ((t_m / lambda_b) - ((1.0 - exp(-lambda_b * t_m)) / (lambda_b * lambda_b))) * 0.85
		var y_m: float = maxf(0.14, pos_balon.y + vy * t_m - 0.5 * g_val * t_m * t_m)
		var pt_base: Vector3 = Vector3(pos_balon.x + vx * t_m, y_m, pos_balon.z + vz * t_m)
		puntos_3d.append(pt_base + u_lat_cam * def_m)

	return {
		"vel_vector": vel_vector,
		"dir_tiro_3d": vel_vector.normalized(),
		"rapidez_efectiva": vel_vector.length(),
		"comba_ajustada": comba_ajustada,
		"punto_caida": punto_caida,
		"t_vuelo": t_vuelo,
		"puntos_3d": puntos_3d
	}


## Transforma el vector del trazo 2D al espacio del mundo 3D alineado con la cámara OTS y ejecuta la secuencia de carrera
func _procesar_calculo_disparo_swipe(_p0: Vector2, _p1: Vector2, delta_vec: Vector2) -> void:
	if _modo_corner_activo:
		var cam_c: CamaraTransmision = _obtener_camara_transmision()
		var balon_c: Balon3D = obtener_balon()
		var sac_c: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
		var pos_bc: Vector3 = balon_c.global_position if (balon_c != null and is_instance_valid(balon_c)) else Vector3(19.55, 0.143, -9.55)
		var dir_c: Vector3 = cam_c.obtener_direccion_apuntado_tl() if cam_c != null else Vector3(-0.7, 0.0, 0.7).normalized()
		var lat_c: Vector3 = cam_c.global_transform.basis.x if cam_c != null else Vector3(-dir_c.z, 0.0, dir_c.x)
		var fact_alt_c: float = cam_c.obtener_factor_altura_tl() if cam_c != null else 0.62
		var eval_c: Dictionary = evaluar_balistica_swipe_corner(
			pos_bc,
			dir_c,
			lat_c,
			get_viewport_rect().size,
			delta_vec,
			_potencia_swipe_actual,
			_comba_swipe_actual,
			fact_alt_c,
			balon_c,
			sac_c
		)
		_puntos_arco_3d_tl = eval_c["puntos_3d"] as PackedVector3Array
		_punto_caida_pendiente_corner = eval_c["punto_caida"] as Vector3
		_t_vuelo_pendiente_corner = float(eval_c["t_vuelo"])
		queue_redraw()
		_iniciar_secuencia_carrera_tiro_libre(
			eval_c["dir_tiro_3d"] as Vector3,
			float(eval_c["rapidez_efectiva"]),
			float(eval_c["comba_ajustada"]),
			false,
			0.0,
			_t_vuelo_pendiente_corner
		)
		return

	var eval: Dictionary = _evaluar_balistica_swipe_tl_partido(delta_vec, _potencia_swipe_actual, _comba_swipe_actual)
	_puntos_arco_3d_tl = eval["puntos_3d"] as PackedVector3Array
	queue_redraw()

	_iniciar_secuencia_carrera_tiro_libre(
		eval["dir_tiro_3d"] as Vector3,
		float(eval["rapidez_efectiva"]),
		float(eval["comba_ajustada"]),
		bool(eval["es_cucharita"]),
		float(eval["intensidad_folha"]),
		float(eval["t_vuelo"])
	)


func _iniciar_secuencia_carrera_tiro_libre(
	dir_tiro: Vector3,
	rapidez_tiro: float,
	comba: float,
	es_cucharita: bool = false,
	intensidad_folha: float = 0.0,
	t_vuelo_estimado: float = 0.60
) -> void:
	var balon: Balon3D = obtener_balon()
	if balon == null:
		var balones: Array[Node] = get_tree().get_nodes_in_group("balon")
		if not balones.is_empty():
			balon = balones[0] as Balon3D
	if balon == null:
		return
	if _contenedor_aux_corner != null:
		_contenedor_aux_corner.visible = false
	if _contenedor_aux_penal != null:
		_contenedor_aux_penal.visible = false
	if _contenedor_aux_tiro_libre != null:
		_contenedor_aux_tiro_libre.visible = false

	var sacador: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
	var pos_b: Vector3 = balon.global_position

	_dir_tiro_pendiente_tl = dir_tiro
	_impulso_pendiente_tl = dir_tiro * (rapidez_tiro * balon.mass)
	_comba_pendiente_tl = comba
	_es_cucharita_pendiente_tl = es_cucharita
	_intensidad_folha_pendiente_tl = intensidad_folha
	_t_vuelo_estimado_pendiente_tl = t_vuelo_estimado
	_tiempo_carrera_tl = 0.0
	_duracion_carrera_tl = 0.64 if _modo_penal_lanzador_activo else (0.44 if _modo_corner_activo else 0.35)
	_penal_keeper_dive_disparado = false
	_en_secuencia_carrera_tl = not _modo_penal_lanzador_activo
	if _modo_penal_lanzador_activo:
		_en_pausa_penal_tl = true
		_t_pausa_penal_tl = 0.0

	if sacador and is_instance_valid(sacador):
		_pos_inicio_carrera_tl = sacador.global_position
		var dir_plana: Vector3 = Vector3(dir_tiro.x, 0.0, dir_tiro.z).normalized()
		var vec_der: Vector3 = Vector3(-dir_plana.z, 0.0, dir_plana.x).normalized()
		_pos_impacto_carrera_tl = Vector3(pos_b.x, 0.0, pos_b.z) - dir_plana * 0.38 - vec_der * 0.16
		sacador._en_carrera_tiro_libre = not _modo_penal_lanzador_activo
		var dir_aprox: Vector3 = (_pos_impacto_carrera_tl - _pos_inicio_carrera_tl).normalized()
		if dir_aprox.length_squared() > 0.01:
			sacador.rotation.y = atan2(-dir_aprox.x, -dir_aprox.z)


func _procesar_secuencia_carrera_tiro_libre(delta: float) -> void:
	_tiempo_carrera_tl += delta
	var progreso: float = clampf(_tiempo_carrera_tl / _duracion_carrera_tl, 0.0, 1.0)
	if _modo_corner_activo or _modo_penal_lanzador_activo:
		var cam_d: CamaraTransmision = _obtener_camara_transmision()
		if cam_d != null and (not _vista_tactica_corner or _modo_penal_lanzador_activo):
			cam_d.actualizar_dolly_carrera_tl(progreso)

	var sacador: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
	if sacador and is_instance_valid(sacador):
		if _modo_penal_lanzador_activo and not sacador._en_carrera_tiro_libre:
			sacador._en_carrera_tiro_libre = true
		var curva_lat: Vector3 = Vector3.ZERO
		if _modo_penal_lanzador_activo:
			var d_base_c: Vector3 = (_pos_impacto_carrera_tl - _pos_inicio_carrera_tl)
			d_base_c.y = 0.0
			if d_base_c.length_squared() > 0.01:
				var d_n: Vector3 = d_base_c.normalized()
				var perp_lat: Vector3 = Vector3(-d_n.z, 0.0, d_n.x)
				curva_lat = -perp_lat * sin(progreso * PI) * 0.24
		var pos_interp: Vector3 = _pos_inicio_carrera_tl.lerp(_pos_impacto_carrera_tl, progreso) + curva_lat
		sacador._pos_anclaje_saque = pos_interp
		sacador.global_position = pos_interp
		var mira_carrera: Vector3 = _pos_impacto_carrera_tl - pos_interp
		mira_carrera.y = 0.0
		if mira_carrera.length_squared() > 0.002 and progreso < 0.80:
			sacador.rotation.y = lerp_angle(sacador.rotation.y, atan2(-mira_carrera.x, -mira_carrera.z), clampf(delta * 10.0, 0.0, 1.0))
		if _modo_penal_lanzador_activo and not _penal_keeper_dive_disparado and progreso >= 0.82:
			_penal_keeper_dive_disparado = true
			var gk_riv: Jugador3D = _obtener_portero_rival_para_penal()
			if gk_riv != null and is_instance_valid(gk_riv):
				var lee_dir: bool = randf() < 0.56
				var dir_z_gk: float = signf(_dir_tiro_pendiente_tl.z) if (lee_dir and absf(_dir_tiro_pendiente_tl.z) > 0.04) else (-1.0 if randf() < 0.5 else 1.0)
				if randf() < 0.14:
					dir_z_gk = 0.0
				var lvl_h: int = 2 if _dir_tiro_pendiente_tl.y > 0.11 else (1 if randf() < 0.5 else 0)
				gk_riv.ejecutar_estirada_penal(dir_z_gk, lvl_h, randf_range(0.78, 1.0), _y_tiro_pendiente_penal)
		if progreso >= 0.72 and sacador._t_anim_patada <= 0.0:
			sacador._en_carrera_tiro_libre = false
			sacador._t_anim_patada = 0.28

	if progreso >= 1.0:
		_en_secuencia_carrera_tl = false
		_aplicar_impacto_post_carrera_tl()


func _aplicar_impacto_post_carrera_tl() -> void:
	var era_penal: bool = _modo_penal_lanzador_activo
	var era_corner: bool = _modo_corner_activo
	var p_caida_corner: Vector3 = _punto_caida_pendiente_corner
	var t_vuelo_corner: float = _t_vuelo_pendiente_corner

	var balon: Balon3D = obtener_balon()
	if balon == null:
		var balones: Array[Node] = get_tree().get_nodes_in_group("balon")
		if not balones.is_empty():
			balon = balones[0] as Balon3D
	if balon == null:
		_aplicar_modo_hud(ModoHUD.ATAQUE)
		return

	var sacador: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
	if sacador and is_instance_valid(sacador):
		sacador._en_carrera_tiro_libre = false
		sacador._en_posicion_saque = false
		sacador._t_anim_patada = 0.28
		sacador.soltar_posesion()
		sacador.rotation.y = atan2(-_dir_tiro_pendiente_tl.x, -_dir_tiro_pendiente_tl.z)
		sacador.velocity = Vector3.ZERO

	_puntos_arco_3d_tl.clear()
	queue_redraw()

	var camara: CamaraTransmision = _obtener_camara_transmision()
	if camara != null:
		if era_penal:
			camara.notificar_impacto_penal()
		else:
			camara.notificar_impacto_tiro_libre()

	var cam_activa: Camera3D = camara if camara != null else (get_viewport().get_camera_3d() if get_viewport() else null)
	if absf(_comba_pendiente_tl) > 0.04 or _es_cucharita_pendiente_tl or _intensidad_folha_pendiente_tl > 0.02:
		balon.liberar_tiro_libre_swipe(
			_impulso_pendiente_tl,
			_comba_pendiente_tl,
			0,
			cam_activa,
			_es_cucharita_pendiente_tl,
			_intensidad_folha_pendiente_tl,
			_t_vuelo_estimado_pendiente_tl
		)
	else:
		balon.liberar(_impulso_pendiente_tl, 0, false)

	_aplicar_modo_hud(ModoHUD.ATAQUE)

	if era_corner:
		activar_marcador_caida_corner(p_caida_corner, clampf(t_vuelo_corner + 0.35, 0.65, 1.55))
		var rematador: Jugador3D = null
		var min_dist: float = 999.0
		for n_c: Node in get_tree().get_nodes_in_group("equipo_local"):
			var comp: Jugador3D = n_c as Jugador3D
			if comp == null or not is_instance_valid(comp) or comp == sacador or comp.posicion_tactica == "PORTERO" or comp.esta_expulsado:
				continue
			var d_c: float = comp.global_position.distance_to(p_caida_corner)
			if d_c < min_dist:
				min_dist = d_c
				rematador = comp
		if rematador != null:
			rematador.correr_al_espacio(p_caida_corner, t_vuelo_corner + 0.65)
			rematador._asignar_control_a_este_jugador()


func _on_btn_pase_corto_pressed() -> void:
	if not _modo_tiro_libre_activo or _en_secuencia_carrera_tl:
		return
	if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
		return

	var sacador: Jugador3D = null
	if _gestor_partido:
		sacador = _gestor_partido.obtener_sacador_actual()
	if sacador == null:
		sacador = obtener_jugador_activo()

	if sacador and is_instance_valid(sacador):
		sacador.accion_pase_presionada(0.50, Jugador3D.TipoPase.RASO)

	_aplicar_modo_hud(ModoHUD.ATAQUE)


# ==============================================================================
# 6. PENALES (PATEADOR, ARQUERO Y BALÍSTICA 3D COMPARTIDA #20E8C8)
# ==============================================================================

func _manejar_input_swipe_penal_lanzador(event: InputEvent) -> void:
	if _en_secuencia_carrera_tl or _en_pausa_penal_tl:
		return
	if _gestor_partido and (_gestor_partido.esperando_pitazo_arbitro or _gestor_partido._en_cinematica_falta):
		return

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _es_posicion_en_ui_penal(touch.position):
				return
			_iniciar_swipe_penal_partido(touch.index, touch.position)
		elif touch.index == _swipe_touch_id:
			_finalizar_swipe_penal_partido(touch.position)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _swipe_touch_id:
			_actualizar_swipe_penal_partido(drag.position)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if _es_posicion_en_ui_penal(mb.position):
					return
				_iniciar_swipe_penal_partido(-99, mb.position)
			elif _swipe_touch_id == -99:
				_finalizar_swipe_penal_partido(mb.position)
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _swipe_touch_id == -99 and _capturando_swipe_tiro_libre:
			_actualizar_swipe_penal_partido(mm.position)


func _iniciar_swipe_penal_partido(touch_id: int, pos: Vector2) -> void:
	_swipe_touch_id = touch_id
	_capturando_swipe_tiro_libre = true
	_swipe_puntos.clear()
	_swipe_puntos.append(pos)
	_swipe_pos_actual_tl = pos
	_swipe_tiempo_inicio = Time.get_ticks_msec() / 1000.0
	_puntos_arco_3d_tl.clear()
	_comba_swipe_actual = 0.0
	queue_redraw()


func _actualizar_swipe_penal_partido(pos: Vector2) -> void:
	if not _capturando_swipe_tiro_libre or _swipe_puntos.is_empty():
		return
	_swipe_pos_actual_tl = pos
	if pos.distance_to(_swipe_puntos[-1]) >= 4.0 and _swipe_puntos.size() < 24:
		_swipe_puntos.append(pos)
	var p0: Vector2 = _swipe_puntos[0]
	var delta_v: Vector2 = _swipe_pos_actual_tl - p0
	if delta_v.length() >= 24.0:
		var dur_s: float = maxf(0.06, (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio)
		var cam_p: Camera3D = _obtener_camara_transmision()
		var balon_p: Balon3D = obtener_balon()
		var sac_p: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
		var pos_bp: Vector3 = balon_p.global_position if (balon_p != null and is_instance_valid(balon_p)) else Vector3(14.0, 0.143, 0.0)
		var eval_p: Dictionary = evaluar_balistica_swipe_penal(
			pos_bp,
			_penal_pos_arco_objetivo,
			cam_p,
			get_viewport_rect().size,
			p0,
			_swipe_pos_actual_tl,
			dur_s,
			0.0,
			balon_p,
			sac_p
		)
		_puntos_arco_3d_tl = eval_p["puntos_3d"] as PackedVector3Array
	else:
		_puntos_arco_3d_tl.clear()
	queue_redraw()


func _finalizar_swipe_penal_partido(pos_final: Vector2) -> void:
	if not _capturando_swipe_tiro_libre:
		return
	_capturando_swipe_tiro_libre = false
	_swipe_touch_id = -1
	if _swipe_puntos.is_empty():
		return
	if pos_final != Vector2.ZERO:
		_swipe_pos_actual_tl = pos_final
	var p0: Vector2 = _swipe_puntos[0]
	var delta_v: Vector2 = _swipe_pos_actual_tl - p0
	if delta_v.length() < 30.0:
		_swipe_puntos.clear()
		_puntos_arco_3d_tl.clear()
		queue_redraw()
		return
	var dur_s: float = maxf(0.06, (Time.get_ticks_msec() / 1000.0) - _swipe_tiempo_inicio)
	var cam_p: Camera3D = _obtener_camara_transmision()
	var balon_p: Balon3D = obtener_balon()
	var sac_p: Jugador3D = _gestor_partido.obtener_sacador_actual() if _gestor_partido else obtener_jugador_activo()
	var pos_bp: Vector3 = balon_p.global_position if (balon_p != null and is_instance_valid(balon_p)) else Vector3(14.0, 0.143, 0.0)
	var eval_preview: Dictionary = evaluar_balistica_swipe_penal(
		pos_bp,
		_penal_pos_arco_objetivo,
		cam_p,
		get_viewport_rect().size,
		p0,
		_swipe_pos_actual_tl,
		dur_s,
		0.0,
		balon_p,
		sac_p,
		false
	)
	var eval_p: Dictionary = evaluar_balistica_swipe_penal(
		pos_bp,
		_penal_pos_arco_objetivo,
		cam_p,
		get_viewport_rect().size,
		p0,
		_swipe_pos_actual_tl,
		dur_s,
		0.0,
		balon_p,
		sac_p,
		true
	)
	_puntos_arco_3d_tl = eval_preview["puntos_3d"] as PackedVector3Array
	_y_tiro_pendiente_penal = float(eval_p["y_objetivo"])
	queue_redraw()
	_iniciar_secuencia_carrera_tiro_libre(
		eval_p["dir_tiro_3d"] as Vector3,
		float(eval_p["rapidez_efectiva"]),
		float(eval_p["comba_ajustada"]),
		false,
		0.0,
		float(eval_p["t_vuelo"])
	)


func _manejar_input_swipe_penal_portero(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		if touch.pressed:
			if _penal_gk_touch_id == -1:
				_penal_gk_touch_id = touch.index
				_penal_gk_inicio_swipe = touch.position
		elif touch.index == _penal_gk_touch_id:
			_finalizar_swipe_penal_portero(touch.position)
			_penal_gk_touch_id = -1
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		if drag.index == _penal_gk_touch_id and drag.position.distance_to(_penal_gk_inicio_swipe) >= 34.0:
			_registrar_orden_swipe_penal_portero(drag.position - _penal_gk_inicio_swipe)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_penal_gk_touch_id = -99
				_penal_gk_inicio_swipe = mb.position
			elif _penal_gk_touch_id == -99:
				_finalizar_swipe_penal_portero(mb.position)
				_penal_gk_touch_id = -1
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _penal_gk_touch_id == -99 and mm.position.distance_to(_penal_gk_inicio_swipe) >= 34.0:
			_registrar_orden_swipe_penal_portero(mm.position - _penal_gk_inicio_swipe)


func _registrar_orden_swipe_penal_portero(delta_2d: Vector2) -> void:
	if delta_2d.length() < 24.0:
		return
	var cam_gk: Camera3D = _obtener_camara_transmision()
	var u_lat: Vector3 = Vector3(0.0, 0.0, -1.0)
	if cam_gk != null and is_instance_valid(cam_gk):
		var lat_c: Vector3 = cam_gk.global_transform.basis.x
		lat_c.y = 0.0
		if lat_c.length_squared() > 0.001:
			u_lat = lat_c.normalized()
	_penal_gk_signo_elegido = signf(delta_2d.x) if absf(delta_2d.x) >= 26.0 else 0.0
	_penal_gk_accion_pendiente = evaluar_swipe_arquero_penal(delta_2d, u_lat)


func _finalizar_swipe_penal_portero(pos_fin: Vector2) -> void:
	var delta_2d: Vector2 = pos_fin - _penal_gk_inicio_swipe
	_registrar_orden_swipe_penal_portero(delta_2d)
	if _gestor_partido != null and "_penal_ia_pie_apoyo_notificado" in _gestor_partido and bool(_gestor_partido._penal_ia_pie_apoyo_notificado):
		var y_ia_val: float = float(_gestor_partido._y_penal_ia) if "_y_penal_ia" in _gestor_partido else -1.0
		notificar_pie_apoyo_penal_rival(y_ia_val)


## Balística lineal recta en 6 zonas hacia el arco oficial FIFA Futsal (3.00m x 2.00m) con dispersión por fatiga/stats
static func evaluar_balistica_swipe_penal(
	pos_balon: Vector3,
	pos_centro_arco: Vector3,
	camara: Camera3D,
	tam_viewport: Vector2,
	p_inicio_2d: Vector2,
	p_actual_2d: Vector2,
	duracion_swipe_s: float,
	_curvatura_norm: float = 0.0,
	_balon_ref: Balon3D = null,
	ejecutor_ref: Jugador3D = null,
	aplicar_dispersion_real: bool = false
) -> Dictionary:
	var u_lat_cam: Vector3 = Vector3(0.0, 0.0, 1.0)
	if camara != null and is_instance_valid(camara):
		var lat_raw: Vector3 = camara.global_transform.basis.x
		lat_raw.y = 0.0
		if lat_raw.length_squared() > 0.001:
			u_lat_cam = lat_raw.normalized()

	var semiancho_arco_px: float = maxf(68.0, tam_viewport.x * 0.14)
	var alto_swipe_max_px: float = maxf(105.0, tam_viewport.y * 0.28)
	if camara != null and is_instance_valid(camara):
		var pos_tope_arco: Vector3 = pos_centro_arco + Vector3(0.0, 1.92, 0.0)
		var pos_lat_arco: Vector3 = pos_centro_arco + u_lat_cam * 1.48 + Vector3(0.0, 0.5, 0.0)
		if not camara.is_position_behind(pos_balon) and not camara.is_position_behind(pos_centro_arco) and not camara.is_position_behind(pos_tope_arco) and not camara.is_position_behind(pos_lat_arco):
			var p_ball_2d: Vector2 = camara.unproject_position(pos_balon)
			var p_arco_base_2d: Vector2 = camara.unproject_position(pos_centro_arco)
			var p_arco_tope_2d: Vector2 = camara.unproject_position(pos_tope_arco)
			var p_arco_lat_2d: Vector2 = camara.unproject_position(pos_lat_arco)
			semiancho_arco_px = maxf(68.0, absf(p_arco_lat_2d.x - p_arco_base_2d.x))
			alto_swipe_max_px = maxf(105.0, p_ball_2d.y - p_arco_tope_2d.y)

	var delta_2d: Vector2 = p_actual_2d - p_inicio_2d
	var avance_up_px: float = maxf(0.0, -delta_2d.y)
	var ratio_lat: float = clampf(delta_2d.x / (semiancho_arco_px * 0.90), -1.10, 1.10)
	var offset_lat_m: float = 0.0
	var col_txt: String = "CENTRO"
	if absf(ratio_lat) < 0.26:
		offset_lat_m = ratio_lat * 0.65
		col_txt = "CENTRO"
	else:
		var signo_col: float = signf(ratio_lat)
		var t_col: float = clampf((absf(ratio_lat) - 0.26) / 0.74, 0.0, 1.0)
		offset_lat_m = signo_col * lerpf(0.96, 1.30, t_col)
		col_txt = "IZQUIERDA" if delta_2d.x < 0.0 else "DERECHA"

	var ratio_alt: float = clampf((avance_up_px - 20.0) / (alto_swipe_max_px * 0.80), 0.0, 1.0)
	var y_obj: float = 0.40
	var fila_txt: String = "ABAJO"
	if ratio_alt >= 0.44:
		y_obj = lerpf(1.38, 1.78, clampf((ratio_alt - 0.44) / 0.56, 0.0, 1.0))
		fila_txt = "ARRIBA"
	else:
		y_obj = lerpf(0.20, 0.58, clampf(ratio_alt / 0.44, 0.0, 1.0))
		fila_txt = "ABAJO"
	var nombre_zona: String = col_txt + " " + fila_txt

	if aplicar_dispersion_real:
		var f_fin: float = ejecutor_ref.factor_stat(ejecutor_ref.finalizacion) if (ejecutor_ref != null and "finalizacion" in ejecutor_ref and ejecutor_ref.has_method("factor_stat")) else 0.72
		var f_bp: float = ejecutor_ref.factor_stat(ejecutor_ref.balon_parado) if (ejecutor_ref != null and "balon_parado" in ejecutor_ref and ejecutor_ref.has_method("factor_stat")) else 0.70
		var f_res: float = ejecutor_ref.factor_stat(ejecutor_ref.resistencia) if (ejecutor_ref != null and "resistencia" in ejecutor_ref and ejecutor_ref.has_method("factor_stat")) else 0.74
		var fatiga: float = ejecutor_ref.obtener_factor_fatiga() if (ejecutor_ref != null and ejecutor_ref.has_method("obtener_factor_fatiga")) else 0.0
		var err_base: float = (1.0 - (f_fin * 0.55 + f_bp * 0.45)) * 0.16
		var err_fatiga: float = fatiga * lerpf(0.46, 0.20, f_res)
		var sigma_z: float = err_base + err_fatiga
		var sigma_y: float = (err_base + err_fatiga) * 0.72
		offset_lat_m += randf_range(-sigma_z, sigma_z)
		y_obj = maxf(0.14, y_obj + randf_range(-sigma_y * 0.50, sigma_y))

	var vel_swipe_px_s: float = delta_2d.length() / maxf(0.06, duracion_swipe_s)
	var vel_norm: float = clampf((vel_swipe_px_s - 180.0) / 1450.0, 0.0, 1.0)
	var f_pot: float = ejecutor_ref.factor_stat(ejecutor_ref.potencia_tiro) if (ejecutor_ref != null and "potencia_tiro" in ejecutor_ref and ejecutor_ref.has_method("factor_stat")) else 0.72
	var rapidez: float = clampf(lerpf(17.8, 26.8, clampf(0.55 * clampf(ratio_alt, 0.0, 1.0) + 0.45 * vel_norm, 0.0, 1.0)) * lerpf(0.92, 1.06, f_pot), 17.0, 27.5)

	var punto_objetivo: Vector3 = pos_centro_arco + u_lat_cam * offset_lat_m + Vector3(0.0, y_obj, 0.0)
	var dist_horiz: float = Vector2(punto_objetivo.x - pos_balon.x, punto_objetivo.z - pos_balon.z).length()
	var t_vuelo: float = clampf(dist_horiz / maxf(1.0, rapidez), 0.22, 0.65)

	var comba_ajustada: float = 0.0
	var vx: float = (punto_objetivo.x - pos_balon.x) / t_vuelo
	var vz: float = (punto_objetivo.z - pos_balon.z) / t_vuelo
	var g_val: float = 9.8
	var vy: float = (punto_objetivo.y - pos_balon.y) / t_vuelo + 0.5 * g_val * t_vuelo
	var vel_vector: Vector3 = Vector3(vx, vy, vz)

	var puntos_3d: PackedVector3Array = PackedVector3Array()
	var num_muestras: int = 16
	for i: int in range(num_muestras + 1):
		var u: float = float(i) / float(num_muestras)
		var t_m: float = t_vuelo * u
		var y_m: float = maxf(0.14, pos_balon.y + vy * t_m - 0.5 * g_val * t_m * t_m)
		puntos_3d.append(Vector3(pos_balon.x + vx * t_m, y_m, pos_balon.z + vz * t_m))

	return {
		"vel_vector": vel_vector,
		"dir_tiro_3d": vel_vector.normalized(),
		"rapidez_efectiva": vel_vector.length(),
		"comba_ajustada": comba_ajustada,
		"punto_objetivo": punto_objetivo,
		"y_objetivo": y_obj,
		"z_objetivo": punto_objetivo.z,
		"t_vuelo": t_vuelo,
		"nombre_zona": nombre_zona,
		"puntos_3d": puntos_3d
	}


## Renderiza cinta plana turquesa-menta #16E0AF que se estrecha y desvanece hacia la punta
static func dibujar_haz_penal_2d(canvas: Control, camara: Camera3D, puntos_3d: PackedVector3Array, u_lat_cam: Vector3) -> void:
	if canvas == null or camara == null or not is_instance_valid(camara) or puntos_3d.size() < 2:
		return
	var pts_centro: PackedVector2Array = PackedVector2Array()
	var pts_izq: PackedVector2Array = PackedVector2Array()
	var pts_der: PackedVector2Array = PackedVector2Array()
	var ratios_u: Array[float] = []
	var n_pts: int = puntos_3d.size()
	for i: int in range(n_pts):
		var pt: Vector3 = puntos_3d[i]
		var u: float = float(i) / float(n_pts - 1)
		var ancho_m: float = lerpf(0.092, 0.016, u)
		var pt_l: Vector3 = pt - u_lat_cam * ancho_m
		var pt_r: Vector3 = pt + u_lat_cam * ancho_m
		if camara.is_position_behind(pt) or camara.is_position_behind(pt_l) or camara.is_position_behind(pt_r):
			continue
		pts_centro.append(camara.unproject_position(pt))
		pts_izq.append(camara.unproject_position(pt_l))
		pts_der.append(camara.unproject_position(pt_r))
		ratios_u.append(u)

	if pts_centro.size() < 2:
		return

	for i: int in range(pts_centro.size() - 1):
		var u_mid: float = (ratios_u[i] + ratios_u[i + 1]) * 0.5
		var alpha_seg: float = 0.78 * (1.0 - pow(u_mid, 1.65))
		var alpha_espina: float = 0.60 * (1.0 - pow(u_mid, 1.85))
		var col_haz: Color = Color(0.086, 0.878, 0.686, clampf(alpha_seg, 0.0, 1.0))
		var col_espina: Color = Color(0.68, 1.0, 0.92, clampf(alpha_espina, 0.0, 1.0))
		var trap: PackedVector2Array = PackedVector2Array([
			pts_izq[i],
			pts_der[i],
			pts_der[i + 1],
			pts_izq[i + 1]
		])
		canvas.draw_colored_polygon(trap, col_haz)
		canvas.draw_line(pts_centro[i], pts_centro[i + 1], col_espina, lerpf(2.8, 1.0, u_mid), true)


## Dibuja guía horizontal blanca traslúcida ◄──► ante los pies del arquero durante el penal
static func dibujar_guia_arquero_penal_2d(canvas: Control, camara: Camera3D, portero: Jugador3D, signo_pantalla: float) -> void:
	if canvas == null or camara == null or not is_instance_valid(camara) or portero == null or not is_instance_valid(portero):
		return
	var u_lat: Vector3 = Vector3(0.0, 0.0, 1.0)
	var lat_c: Vector3 = camara.global_transform.basis.x
	lat_c.y = 0.0
	if lat_c.length_squared() > 0.001:
		u_lat = lat_c.normalized()
	var p_centro: Vector3 = portero.global_position + Vector3(0.0, 0.16, 0.0)
	var p_izq: Vector3 = p_centro - u_lat * 1.18
	var p_der: Vector3 = p_centro + u_lat * 1.18
	if camara.is_position_behind(p_centro) or camara.is_position_behind(p_izq) or camara.is_position_behind(p_der):
		return
	var c_2d: Vector2 = camara.unproject_position(p_centro)
	var l_2d: Vector2 = camara.unproject_position(p_izq)
	var r_2d: Vector2 = camara.unproject_position(p_der)
	var col_base: Color = Color(0.94, 0.97, 1.0, 0.44)
	var col_act: Color = Color(0.75, 1.0, 0.94, 0.92)
	var col_izq: Color = col_act if signo_pantalla < -0.1 else col_base
	var col_der: Color = col_act if signo_pantalla > 0.1 else col_base
	canvas.draw_line(l_2d, c_2d, col_izq, 3.2 if signo_pantalla < -0.1 else 2.2, true)
	canvas.draw_line(c_2d, r_2d, col_der, 3.2 if signo_pantalla > 0.1 else 2.2, true)
	var dir_lr: Vector2 = (r_2d - l_2d).normalized()
	var perp: Vector2 = Vector2(-dir_lr.y, dir_lr.x)
	canvas.draw_polyline(PackedVector2Array([l_2d + dir_lr * 10.0 - perp * 7.0, l_2d, l_2d + dir_lr * 10.0 + perp * 7.0]), col_izq, 2.4, true)
	canvas.draw_polyline(PackedVector2Array([r_2d - dir_lr * 10.0 - perp * 7.0, r_2d, r_2d - dir_lr * 10.0 + perp * 7.0]), col_der, 2.4, true)


## Mapeo 1:1 WYSIWYG del swipe de pantalla del usuario a dirección Z y altura de estirada del arquero
static func evaluar_swipe_arquero_penal(delta_2d: Vector2, u_lat_cam: Vector3) -> Dictionary:
	var dir_z_mundo: float = 0.0
	if absf(delta_2d.x) >= 26.0:
		var signo_pantalla: float = signf(delta_2d.x)
		var vec_mundo: Vector3 = u_lat_cam * signo_pantalla
		dir_z_mundo = signf(vec_mundo.z) if absf(vec_mundo.z) > 0.05 else signo_pantalla
	var nivel_altura: int = 2 if delta_2d.y < -32.0 else (0 if delta_2d.y > 26.0 else 1)
	return {
		"dir_z_mundo": dir_z_mundo,
		"nivel_altura": nivel_altura
	}

